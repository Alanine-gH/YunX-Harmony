import { promptAction, router } from '@kit.ArkUI';
import { webview } from '@kit.ArkWeb';
import { APP_STORAGE_TOP_AVOID_VP } from '../common/BreakpointSystem';
import { ClipboardHelper } from '../common/ClipboardHelper';
import { HttpClient } from '../common/HttpClient';
import { CloudServiceRegistry } from '../protocol/CloudServiceRegistry';
import { SharePlatform, getPlatformMeta } from '../model/ShareModels';

interface LoginParams {
  platform?: SharePlatform;
}

@Entry
@Component
struct WebLoginPage {
  @StorageProp(APP_STORAGE_TOP_AVOID_VP) topAvoidVp: number = 0;
  @State platform: SharePlatform = SharePlatform.ALIPAN;
  @State mode: number = 0; // 0 = ArkWeb, 1 = Manual Paste, 2 = Password Login (123Pan)
  @State manualInput: string = '';
  @State accountInput: string = '';
  @State passwordInput: string = '';
  @State verifying: boolean = false;
  @State errorMsg: string = '';
  @State webLoading: boolean = true;
  private webController: webview.WebviewController = new webview.WebviewController();

  aboutToAppear(): void {
    const params = router.getParams() as LoginParams | undefined;
    if (params && params.platform) {
      this.platform = params.platform;
    }
  }

  private toast(msg: string): void {
    try {
      promptAction.showToast({ message: msg, duration: 2200 });
    } catch {
      // ignore
    }
  }

  private async captureWebSession(): Promise<void> {
    this.verifying = true;
    this.errorMsg = '';
    try {
      let captured = '';
      if (this.platform === SharePlatform.ALIPAN) {
        const rawJs = await this.webController.runJavaScript("window.localStorage.getItem('token') || ''");
        const unwrapped = this.unwrapJsString(rawJs);
        if (unwrapped.length > 10 && unwrapped.includes('access_token')) {
          captured = unwrapped;
        }
      } else if (this.platform === SharePlatform.PAN123) {
        const rawJs = await this.webController.runJavaScript("window.localStorage.getItem('authorToken') || ''");
        captured = this.unwrapJsString(rawJs);
      } else if (this.platform === SharePlatform.GUANGYA) {
        const rawJs = await this.webController.runJavaScript("window.localStorage.getItem('access_token') || window.localStorage.getItem('token') || ''");
        captured = this.unwrapJsString(rawJs);
      } else if (this.platform === SharePlatform.XUNLEI) {
        const rawJs = await this.webController.runJavaScript("(function(){for(var i=0;i<localStorage.length;i++){var k=localStorage.key(i);if(k&&k.indexOf('credentials_')===0){return localStorage.getItem(k)||'';}}return '';})()");
        captured = this.unwrapJsString(rawJs);
      } else if (this.platform === SharePlatform.ILANZOU) {
        const rawJs = await this.webController.runJavaScript("window.localStorage.getItem('appToken') || window.localStorage.getItem('token') || ''");
        captured = this.unwrapJsString(rawJs);
      } else {
        const meta = getPlatformMeta(this.platform);
        captured = webview.WebCookieManager.fetchCookieSync(meta.loginUrl);
      }
      if (captured.trim().length === 0) {
        this.errorMsg = '尚未检测到登录态，请先在网页中完成登录，或切换「粘贴凭据」手动登录';
        return;
      }
      const acc = await CloudServiceRegistry.getInstance().loginWithCredential(this.platform, captured);
      this.toast(`登录成功：${acc.nickname}`);
      router.back();
    } catch (e) {
      this.errorMsg = (e as Error).message || '校验登录态失败，请确认已在网页中完成登录';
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
    this.verifying = true;
    this.errorMsg = '';
    try {
      const acc = await CloudServiceRegistry.getInstance().loginWithCredential(this.platform, this.manualInput.trim());
      this.toast(`登录成功：${acc.nickname}`);
      router.back();
    } catch (e) {
      this.errorMsg = (e as Error).message || '凭据无效或已过期';
    } finally {
      this.verifying = false;
    }
  }

  build() {
    Column() {
      // Header
      Row({ space: 10 }) {
        Button('←')
          .width(38)
          .height(38)
          .fontSize(16)
          .backgroundColor($r('app.color.card_bg'))
          .fontColor($r('app.color.text_primary'))
          .borderRadius(10)
          .onClick(() => { router.back(); })

        Text(`登录 ${getPlatformMeta(this.platform).name}`)
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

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

        Button('粘贴凭据')
          .height(32)
          .fontSize(12)
          .backgroundColor(this.mode === 1 ? $r('app.color.brand_primary') : $r('app.color.card_bg'))
          .fontColor(this.mode === 1 ? '#FFFFFF' : $r('app.color.text_primary'))
          .onClick(() => { this.mode = 1; this.errorMsg = ''; })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: Math.max(12, this.topAvoidVp), bottom: 10 })
      .backgroundColor($r('app.color.page_bg'))

      if (this.errorMsg.length > 0) {
        Text(this.errorMsg)
          .fontSize(12)
          .fontColor($r('app.color.status_danger'))
          .width('100%')
          .padding({ left: 16, right: 16, bottom: 8 })
      }

      if (this.mode === 0) {
        Stack({ alignContent: Alignment.Bottom }) {
          Web({ src: getPlatformMeta(this.platform).loginUrl, controller: this.webController })
            .javaScriptAccess(true)
            .domStorageAccess(true)
            .userAgent(HttpClient.DEFAULT_UA)
            .onPageBegin(() => { this.webLoading = true; })
            .onPageEnd(() => { this.webLoading = false; })
            .width('100%')
            .height('100%')

          Row({ space: 10 }) {
            Text(this.webLoading ? '网页加载中…' : '在网页完成登录后点击右侧按钮捕获登录态')
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
              .layoutWeight(1)
            Button(this.verifying ? '校验中…' : '我已登录 · 捕获凭据')
              .height(38)
              .fontSize(13)
              .backgroundColor($r('app.color.brand_primary'))
              .fontColor('#FFFFFF')
              .borderRadius(10)
              .enabled(!this.verifying)
              .onClick(() => { this.captureWebSession(); })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 10, bottom: 14 })
          .backgroundColor($r('app.color.card_bg'))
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
            Button('从剪贴板粘贴')
              .layoutWeight(1)
              .height(42)
              .backgroundColor($r('app.color.card_bg'))
              .fontColor($r('app.color.text_primary'))
              .borderRadius(10)
              .onClick(async () => {
                const clip = await ClipboardHelper.readText();
                if (clip.trim().length > 0) {
                  this.manualInput = clip;
                }
              })
            Button(this.verifying ? '校验中…' : '校验并保存')
              .layoutWeight(1)
              .height(42)
              .backgroundColor($r('app.color.brand_primary'))
              .fontColor('#FFFFFF')
              .borderRadius(10)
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
