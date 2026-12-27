import { promptAction, router } from '@kit.ArkUI';
import { webview } from '@kit.ArkWeb';
import { common } from '@kit.AbilityKit';
import { APP_STORAGE_BOTTOM_AVOID_VP, APP_STORAGE_TOP_AVOID_VP } from '../common/BreakpointSystem';
import { ClipboardHelper } from '../common/ClipboardHelper';
import { HarmonyFeatureService } from '../common/HarmonyFeatureService';
import { HttpClient } from '../common/HttpClient';
import { AppQuickLoginHelper, InstalledAppStatus } from '../protocol/AppQuickLoginHelper';
import { CloudServiceRegistry } from '../protocol/CloudServiceRegistry';
import { SharePlatform, getPlatformMeta } from '../model/ShareModels';

const MOBILE_WEB_UA = 'Mozilla/5.0 (Linux; Android 14; HarmonyOS; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36';

interface LoginParams {
  platform?: SharePlatform;
}

@Entry
@Component
struct WebLoginPage {
  @StorageProp(APP_STORAGE_TOP_AVOID_VP) topAvoidVp: number = 0;
  @StorageProp(APP_STORAGE_BOTTOM_AVOID_VP) bottomAvoidVp: number = 0;
  @State platform: SharePlatform = SharePlatform.ALIPAN;
  @State mode: number = 0; // 0 = ArkWeb, 1 = Manual Paste, 2 = Password Login (123Pan)
  @State mobileMode: boolean = true; // Default: Mobile Browser UA + Viewport
  @State manualInput: string = '';
  @State accountInput: string = '';
  @State passwordInput: string = '';
  @State verifying: boolean = false;
  @State errorMsg: string = '';
  @State statusTip: string = '';
  @State webLoading: boolean = true;
  @State appStatus: InstalledAppStatus | null = null;
  @State waitingAppReturn: boolean = false;
  private webController: webview.WebviewController = new webview.WebviewController();

  aboutToAppear(): void {
    const params = router.getParams() as LoginParams | undefined;
    if (params && params.platform) {
      this.platform = params.platform;
    }
    this.appStatus = AppQuickLoginHelper.detectInstalledApp(this.platform);
  }

  onPageShow(): void {
    if (this.waitingAppReturn) {
      this.waitingAppReturn = false;
      this.tryCaptureOnAppReturn();
    }
  }

  private toast(msg: string): void {
    try {
      promptAction.showToast({ message: msg, duration: 2200 });
    } catch {
      // ignore
    }
  }

  private currentLoginUrl(): string {
    if (!this.mobileMode) {
      if (this.platform === SharePlatform.BAIDU) {
        return 'https://pan.baidu.com/disk/main';
      }
      if (this.platform === SharePlatform.C139) {
        return 'https://yun.139.com/w/#/';
      }
      if (this.platform === SharePlatform.PAN115) {
        return 'https://115.com/';
      }
      if (this.platform === SharePlatform.ALIPAN) {
        return 'https://www.alipan.com/drive/file/all';
      }
    }
    return getPlatformMeta(this.platform).loginUrl;
  }

  private toggleUaMode(): void {
    this.mobileMode = !this.mobileMode;
    const targetUa = this.mobileMode ? MOBILE_WEB_UA : HttpClient.DEFAULT_UA;
    try {
      this.webController.setCustomUserAgent(targetUa);
      this.webController.loadUrl(this.currentLoginUrl());
      this.toast(this.mobileMode ? '已切换为手机端网页' : '已切换为电脑端网页');
    } catch {
      // ignore
    }
  }

  private ensureMobileViewport(): void {
    if (!this.mobileMode) {
      return;
    }
    const js = "(function(){var m=document.querySelector('meta[name=viewport]');if(!m){m=document.createElement('meta');m.name='viewport';m.content='width=device-width,initial-scale=1.0,maximum-scale=2.0';document.head&&document.head.appendChild(m);}})();";
    try {
      this.webController.runJavaScript(js).catch(() => {});
    } catch {
      // ignore
    }
  }

  private async launchInstalledApp(customUri?: string): Promise<void> {
    const ctx = getContext(this) as common.UIAbilityContext;
    const uri = customUri && customUri.length > 0
      ? customUri
      : (this.appStatus !== null ? this.appStatus.launchUri : '');
    if (uri.length === 0) {
      this.toast('未找到可拉起的客户端协议');
      return;
    }
    this.waitingAppReturn = true;
    this.statusTip = `已跳转「${this.appStatus ? this.appStatus.appName : '官方客户端'}」，授权完成后切回云析将自动尝试捕获登录态`;
    HarmonyFeatureService.getInstance().triggerHaptic('light');
    const ok = await AppQuickLoginHelper.launchApp(ctx, uri);
    if (!ok) {
      this.waitingAppReturn = false;
      this.toast('未能拉起目标应用，请确认应用权限或使用下方网页登录');
    }
  }

  private async tryCaptureOnAppReturn(): Promise<void> {
    if (this.mode === 0) {
      const webCred = await this.readCurrentWebCredential();
      if (webCred.length > 0) {
        await this.verifyAndSaveCredential(webCred, '已自动捕获网页授权登录态');
        return;
      }
    }
    const clip = await ClipboardHelper.readText();
    if (clip.trim().length > 0 && AppQuickLoginHelper.looksLikeCredential(this.platform, clip)) {
      this.manualInput = clip.trim();
      await this.verifyAndSaveCredential(clip.trim(), '已从切回凭据自动完成登录');
      return;
    }
    this.statusTip = '已从官方客户端返回：若已完成网页授权请点「捕获凭据」，或点击「粘贴凭据」一键导入';
  }

  private mergeCookies(urls: string[]): string {
    const kvMap = new Map<string, string>();
    for (let u = 0; u < urls.length; u++) {
      try {
        const raw = webview.WebCookieManager.fetchCookieSync(urls[u]);
        if (raw && raw.trim().length > 0) {
          const segs = raw.split(';');
          for (let i = 0; i < segs.length; i++) {
            const part = segs[i].trim();
            const eq = part.indexOf('=');
            if (eq > 0) {
              kvMap.set(part.slice(0, eq).trim(), part.slice(eq + 1).trim());
            }
          }
        }
      } catch {
        // ignore domain fetch error
      }
    }
    const out: string[] = [];
    kvMap.forEach((v: string, k: string) => {
      out.push(`${k}=${v}`);
    });
    return out.join('; ');
  }

  private async readCurrentWebCredential(): Promise<string> {
    try {
      if (this.platform === SharePlatform.ALIPAN) {
        const rawJs = await this.webController.runJavaScript("window.localStorage.getItem('token') || ''");
        const unwrapped = this.unwrapJsString(rawJs);
        return (unwrapped.length > 10 && unwrapped.includes('access_token')) ? unwrapped : '';
      }
      if (this.platform === SharePlatform.PAN123) {
        const rawJs = await this.webController.runJavaScript("window.localStorage.getItem('authorToken') || ''");
        return this.unwrapJsString(rawJs);
      }
      if (this.platform === SharePlatform.GUANGYA) {
        const rawJs = await this.webController.runJavaScript("window.localStorage.getItem('access_token') || window.localStorage.getItem('token') || ''");
        return this.unwrapJsString(rawJs);
      }
      if (this.platform === SharePlatform.XUNLEI) {
        // 凭据可能带子账号后缀；同时补上 deviceid Cookie（云盘接口必传 X-Device-Id）与网页 captcha token
        const rawJs = await this.webController.runJavaScript("(function(){try{var prefix='credentials_';var sub=localStorage.getItem('current_sub');var raw=sub?localStorage.getItem(prefix+sub):'';if(!raw){for(var i=0;i<localStorage.length;i++){var k=localStorage.key(i);if(k&&k.indexOf('credentials_')===0){raw=localStorage.getItem(k)||'';break;}}}if(!raw)return '';var data=JSON.parse(raw);if(!data||typeof data!=='object')return '';try{var ck=document.cookie.split(';');for(var j=0;j<ck.length;j++){var s=ck[j].trim();if(s.indexOf('deviceid=')!==0)continue;var d=decodeURIComponent(s.slice(9));data.device_id=(d.indexOf('.')>-1&&d.length>32)?d.split('.')[1].slice(0,32):d;break;}}catch(e1){}try{var c=JSON.parse(localStorage.getItem('captcha_Xqp0kJBXWhwaTpB6')||'{}');if(c&&c.token&&Date.parse(c.expires_at)>Date.now())data.captcha_token=c.token;}catch(e2){}return encodeURIComponent(JSON.stringify(data));}catch(e){return ''}})()");
        const wrapped = this.unwrapJsString(rawJs);
        try {
          return decodeURIComponent(wrapped);
        } catch {
          return wrapped;
        }
      }
      if (this.platform === SharePlatform.ILANZOU) {
        const rawJs = await this.webController.runJavaScript("window.localStorage.getItem('appToken') || window.localStorage.getItem('token') || ''");
        return this.unwrapJsString(rawJs);
      }
      if (this.platform === SharePlatform.BAIDU) {
        return this.mergeCookies(['https://pan.baidu.com', 'https://baidu.com']);
      }
      if (this.platform === SharePlatform.C139) {
        return this.mergeCookies(['https://yun.139.com', 'https://mail.10086.cn']);
      }
      if (this.platform === SharePlatform.PAN115) {
        return this.mergeCookies(['https://115.com', 'https://m.115.com']);
      }
      const meta = getPlatformMeta(this.platform);
      return this.mergeCookies([meta.loginUrl]);
    } catch {
      return '';
    }
  }

  private async verifyAndSaveCredential(cred: string, prefixMsg: string = '登录成功'): Promise<void> {
    this.verifying = true;
    this.errorMsg = '';
    try {
      const acc = await CloudServiceRegistry.getInstance().loginWithCredential(this.platform, cred);
      HarmonyFeatureService.getInstance().triggerHaptic('success');
      this.toast(`${prefixMsg}：${acc.nickname}`);
      router.back();
    } catch (e) {
      this.errorMsg = (e as Error).message || '凭据无效或已过期，请重新登录';
    } finally {
      this.verifying = false;
    }
  }

  private async captureWebSession(): Promise<void> {
    this.verifying = true;
    this.errorMsg = '';
    try {
      const captured = await this.readCurrentWebCredential();
      if (captured.trim().length === 0) {
        this.errorMsg = '尚未检测到登录态，请先在网页或已安装 App 中完成登录，或切换「粘贴凭据」手动登录';
        return;
      }
      await this.verifyAndSaveCredential(captured, '登录成功');
    } finally {
      this.verifying = false;
    }
  }

  private unwrapJsString(raw: string): string {
    const trimmed = raw.trim();
    if (trimmed.length === 0 || trimmed === 'null' || trimmed === '""') {
      return '';
    }
    try {
      const parsed = JSON.parse(trimmed) as Object;
      return typeof parsed === 'string' ? parsed : JSON.stringify(parsed);
    } catch {
      return trimmed;
    }
  }

  private async submitPasswordLogin(): Promise<void> {
    if (this.accountInput.trim().length === 0 || this.passwordInput.length === 0) {
      this.errorMsg = '请输入手机号/账号和密码';
      return;
    }
    this.verifying = true;
    this.errorMsg = '';
    try {
      const acc = await CloudServiceRegistry.getInstance().login123WithPassword(this.accountInput.trim(), this.passwordInput);
      HarmonyFeatureService.getInstance().triggerHaptic('success');
      this.toast(`登录成功：${acc.nickname}`);
      router.back();
    } catch (e) {
      this.errorMsg = (e as Error).message || '账号密码登录失败';
    } finally {
      this.verifying = false;
    }
  }

  private async submitManual(): Promise<void> {
    if (this.manualInput.trim().length === 0) {
      this.errorMsg = '请先粘贴 Cookie 或 Token';
      return;
    }
    await this.verifyAndSaveCredential(this.manualInput.trim(), '登录成功');
  }

  build() {
    Column() {
      // Header
      Row({ space: 8 }) {
        Button('←')
          .width(36)
          .height(36)
          .fontSize(16)
          .backgroundColor($r('app.color.card_bg'))
          .fontColor($r('app.color.text_primary'))
          .borderRadius(10)
          .onClick(() => { router.back(); })

        Text(`登录 ${getPlatformMeta(this.platform).name}`)
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Button('网页')
          .height(32)
          .fontSize(12)
          .backgroundColor(this.mode === 0 ? $r('app.color.brand_primary') : $r('app.color.card_bg'))
          .fontColor(this.mode === 0 ? '#FFFFFF' : $r('app.color.text_primary'))
          .onClick(() => { this.mode = 0; this.errorMsg = ''; })

        if (this.platform === SharePlatform.PAN123) {
          Button('账密')
            .height(32)
            .fontSize(12)
            .backgroundColor(this.mode === 2 ? $r('app.color.brand_primary') : $r('app.color.card_bg'))
            .fontColor(this.mode === 2 ? '#FFFFFF' : $r('app.color.text_primary'))
            .onClick(() => { this.mode = 2; this.errorMsg = ''; })
        }

        Button('凭据')
          .height(32)
          .fontSize(12)
          .backgroundColor(this.mode === 1 ? $r('app.color.brand_primary') : $r('app.color.card_bg'))
          .fontColor(this.mode === 1 ? '#FFFFFF' : $r('app.color.text_primary'))
          .onClick(() => { this.mode = 1; this.errorMsg = ''; })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: Math.max(12, this.topAvoidVp), bottom: 10 })
      .backgroundColor($r('app.color.page_bg'))

      // Installed App Quick Login Banner
      if (this.appStatus !== null && this.appStatus.installed && this.platform !== SharePlatform.XUNLEI) {
        Row({ space: 10 }) {
          Column({ space: 2 }) {
            Text(`已检测到本机安装「${this.appStatus.appName}」App`)
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.brand_primary'))
            Text(this.appStatus.guideText)
              .fontSize(11)
              .fontColor($r('app.color.text_secondary'))
              .maxLines(2)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Button('跳转快登')
            .height(34)
            .fontSize(12)
            .backgroundColor($r('app.color.brand_primary'))
            .fontColor('#FFFFFF')
            .borderRadius(10)
            .onClick(() => { this.launchInstalledApp(); })
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 10, bottom: 10 })
        .margin({ left: 16, right: 16, bottom: 8 })
        .borderRadius(14)
        .backgroundColor($r('app.color.brand_primary_soft'))
      }

      if (this.statusTip.length > 0) {
        Text(this.statusTip)
          .fontSize(12)
          .fontColor($r('app.color.status_success'))
          .width('100%')
          .padding({ left: 16, right: 16, bottom: 6 })
      }

      if (this.errorMsg.length > 0) {
        Text(this.errorMsg)
          .fontSize(12)
          .fontColor($r('app.color.status_danger'))
          .width('100%')
          .padding({ left: 16, right: 16, bottom: 8 })
      }

      if (this.mode === 0) {
        Column() {
          Web({ src: this.currentLoginUrl(), controller: this.webController })
            .javaScriptAccess(true)
            .domStorageAccess(true)
            .metaViewport(true)
            .overviewModeAccess(false)
            .zoomAccess(true)
            .userAgent(MOBILE_WEB_UA)
            .onLoadIntercept((event) => {
              const reqUrl = event.data.getRequestUrl();
              // 迅雷 App 授权无回调通道，跳走只会「没反应」；保持网页登录，靠 localStorage 捕获凭据
              if (this.platform !== SharePlatform.XUNLEI && AppQuickLoginHelper.isExternalAppAuthScheme(reqUrl)) {
                this.launchInstalledApp(reqUrl);
                return true;
              }
              return false;
            })
            .onPageBegin(() => { this.webLoading = true; })
            .onPageEnd(() => {
              this.webLoading = false;
              this.ensureMobileViewport();
            })
            .layoutWeight(1)
            .width('100%')

          Row({ space: 8 }) {
            Button(this.mobileMode ? '手机版' : '电脑版')
              .height(36)
              .fontSize(12)
              .backgroundColor($r('app.color.card_bg_elevated'))
              .fontColor($r('app.color.text_primary'))
              .borderRadius(10)
              .onClick(() => { this.toggleUaMode(); })

            Text(this.webLoading ? '加载中…' : '登录完成后点右侧捕获')
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
              .layoutWeight(1)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })

            Button(this.verifying ? '校验中…' : '我已登录 · 捕获')
              .height(38)
              .fontSize(13)
              .backgroundColor($r('app.color.brand_primary'))
              .fontColor('#FFFFFF')
              .borderRadius(10)
              .enabled(!this.verifying)
              .onClick(() => { this.captureWebSession(); })
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 10, bottom: Math.max(14, this.bottomAvoidVp) })
          .backgroundColor($r('app.color.card_bg'))
          .border({ width: { top: 0.5 }, color: $r('app.color.divider') })
        }
        .layoutWeight(1)
        .width('100%')
      } else if (this.mode === 2 && this.platform === SharePlatform.PAN123) {
        Column({ space: 12 }) {
          Text('使用 123 云盘手机号 / 账号和密码直接登录（官方 sign_in 接口，自动保存 Bearer Token）')
            .fontSize(13)
            .fontColor($r('app.color.text_secondary'))
            .width('100%')
          TextInput({ placeholder: '手机号或邮箱账号', text: this.accountInput })
            .height(44)
            .fontSize(14)
            .borderRadius(10)
            .backgroundColor($r('app.color.card_bg'))
            .onChange((v: string) => { this.accountInput = v; this.errorMsg = ''; })
          TextInput({ placeholder: '登录密码', text: this.passwordInput })
            .type(InputType.Password)
            .height(44)
            .fontSize(14)
            .borderRadius(10)
            .backgroundColor($r('app.color.card_bg'))
            .onChange((v: string) => { this.passwordInput = v; this.errorMsg = ''; })
          Button(this.verifying ? '登录中…' : '立即登录')
            .width('100%')
            .height(44)
            .fontSize(14)
            .backgroundColor($r('app.color.brand_primary'))
            .fontColor('#FFFFFF')
            .borderRadius(10)
            .enabled(!this.verifying)
            .onClick(() => { this.submitPasswordLogin(); })
        }
        .layoutWeight(1)
        .width('100%')
        .padding(16)
      } else {
        Column({ space: 12 }) {
          Text(getPlatformMeta(this.platform).credentialHint)
            .fontSize(13)
            .fontColor($r('app.color.text_secondary'))
            .width('100%')

          TextArea({ placeholder: '在此粘贴完整的 Cookie / refresh_token / access_token / JSON', text: this.manualInput })
            .height(160)
            .fontSize(13)
            .borderRadius(12)
            .backgroundColor($r('app.color.card_bg'))
            .onChange((v: string) => { this.manualInput = v; this.errorMsg = ''; })

          Row({ space: 10 }) {
            PasteButton({ icon: PasteIconStyle.LINES, text: PasteDescription.PASTE, buttonType: ButtonType.Capsule })
              .height(42)
              .onClick(async (_event: ClickEvent, result: PasteButtonOnClickResult) => {
                if (result === PasteButtonOnClickResult.SUCCESS) {
                  const clip = await ClipboardHelper.readText();
                  if (clip.trim().length > 0) {
                    this.manualInput = clip;
                    this.toast('已通过鸿蒙安全控件粘贴');
                  }
                }
              })
            Button(this.verifying ? '校验中…' : '校验并保存')
              .layoutWeight(1)
              .height(42)
              .backgroundColor($r('app.color.brand_primary'))
              .fontColor('#FFFFFF')
              .borderRadius(21)
              .enabled(!this.verifying)
              .onClick(() => { this.submitManual(); })
          }
          .width('100%')
        }
        .layoutWeight(1)
        .width('100%')
        .padding(16)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_bg'))
  }
}
