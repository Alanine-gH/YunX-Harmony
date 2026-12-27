import { promptAction } from '@kit.ArkUI';
import { ClipboardHelper } from '../common/ClipboardHelper';
import { CryptoUtils } from '../common/CryptoUtils';
import { FileBackupService } from '../common/FileBackupService';
import { HarmonyFeatureService } from '../common/HarmonyFeatureService';
import { HttpClient } from '../common/HttpClient';
import { APP_STORAGE_ACCENT_HEX, THEME_COLOR_PRESETS, ThemeColorPreset, ThemeManager, ThemeMode } from '../common/ThemeManager';
import { StorageService } from '../data/StorageService';
import {
  AccountRecord,
  AppLanguageMode,
  AppSettings,
  BaiduDownloadMode,
  CLOUD_PLATFORMS,
  PlatformMeta,
  ProxyMode,
  SharePlatform,
  createDefaultSettings
} from '../model/ShareModels';

interface SettingsNavRowParam {
  title: string;
  desc: string;
  trailing: string;
  onTap: () => void;
  topRadius: number;
  bottomRadius: number;
}

interface SettingsSwitchRowParam {
  title: string;
  desc: string;
  checked: boolean;
  onChange: (v: boolean) => void;
  topRadius: number;
  bottomRadius: number;
}

type SettingsSheetKind = 'none' | 'threads' | 'download_adv' | 'theme' | 'network' | 'link_open' | 'diagnostic' | 'about';

interface LinkOpenEntry {
  key: string;
  label: string;
}

const LINK_OPEN_ENTRIES: LinkOpenEntry[] = [
  { key: 'alipan', label: '阿里云盘（alipan.com / aliyundrive.com）' },
  { key: 'quark', label: '夸克网盘（pan.quark.cn）' },
  { key: 'uc', label: 'UC 网盘（drive.uc.cn）' },
  { key: 'baidu', label: '百度网盘（pan.baidu.com）' },
  { key: 'pan123', label: '123 云盘（123pan / 123865 / 123684）' },
  { key: 'xunlei', label: '迅雷网盘（pan.xunlei.com）' },
  { key: 'c139', label: '139 网盘（yun.139.com）' },
  { key: 'pan115', label: '115 网盘（115.com / 115cdn）' },
  { key: 'guangya', label: '光鸭云盘（guangyapan.com）' },
  { key: 'lanzou', label: '蓝奏云（lanzou*）' },
  { key: 'ilanzou', label: '蓝奏云优享版（ilanzou.com）' },
  { key: 'github', label: 'GitHub 仓库 / Releases' },
  { key: 'video', label: '7 大视频与图文平台（B站/抖音/小红书等）' }
];

const GITHUB_MIRRORS: string[] = [
  '',
  'https://ghfast.top/',
  'https://gh-proxy.com/',
  'https://mirror.ghproxy.com/'
];

const THREAD_STEPS: number[] = [1, 2, 4, 8, 16, 32, 64];
const SPEED_LIMIT_PRESETS: number[] = [0, 512, 1024, 2048, 5120, 10240];

@Component
export struct SettingsTab {
  @StorageProp(APP_STORAGE_ACCENT_HEX) accentHex: string = '#2563EB';
  @State settings: AppSettings = createDefaultSettings();
  @State activeSheet: SettingsSheetKind = 'none';
  @State selectedThreadPlatform: string = 'generic';
  @State backupPassword: string = '';
  @State importPayload: string = '';
  @State busyBackup: boolean = false;
  @State checkingUpdate: boolean = false;
  @State latestReleaseInfo: string = '';
  @State accountCount: number = 0;
  @State lastSavedAt: string = '';

  aboutToAppear(): void {
    this.reload();
  }

  private reload(): void {
    const st = StorageService.getInstance();
    this.settings = st.getSettings();
    this.accountCount = st.getAllAccounts().length;
  }

  private toast(msg: string): void {
    try {
      promptAction.showToast({ message: msg, duration: 2200 });
    } catch {
      // ignore
    }
  }

  private async saveAndApply(mutator: (draft: AppSettings) => void): Promise<void> {
    const draft = StorageService.mergeSettings(this.settings);
    mutator(draft);
    this.settings = draft;
    await StorageService.getInstance().saveSettings(draft);
    ThemeManager.apply(draft.themeMode, draft.themeSeedHex, draft.reduceMotion);
    this.lastSavedAt = `已保存 · ${new Date().toLocaleTimeString()}`;
  }

  private getPlatformThreadCount(key: string): number {
    if (key === 'xunlei') {
      return 8;
    }
    if (key === 'generic') {
      return this.settings.defaultThreads;
    }
    const v = this.settings.platformThreads[key];
    return v !== undefined && v >= 1 ? v : this.settings.defaultThreads;
  }

  private async setPlatformThreadCount(key: string, count: number): Promise<void> {
    if (key === 'xunlei') {
      this.toast('迅雷网盘固定使用 8 线程，避免触发服务端限流');
      return;
    }
    await this.saveAndApply((d: AppSettings) => {
      if (key === 'generic') {
        d.defaultThreads = count;
      } else {
        d.platformThreads[key] = count;
      }
    });
    this.toast(`已将线程数设为 ${count}`);
  }

  private themeModeLabel(): string {
    if (this.settings.themeMode === 'light') {
      return '浅色模式';
    }
    if (this.settings.themeMode === 'dark') {
      return '深色模式';
    }
    return '跟随系统';
  }

  private languageLabel(): string {
    if (this.settings.appLanguage === 'zh-CN') {
      return '简体中文';
    }
    if (this.settings.appLanguage === 'en-US') {
      return 'English';
    }
    return '跟随系统';
  }

  private speedLimitLabel(kbps: number): string {
    if (kbps <= 0) {
      return '不限速';
    }
    if (kbps >= 1024) {
      return `${Math.round(kbps / 1024)} MB/s`;
    }
    return `${kbps} KB/s`;
  }

  private async checkGitHubUpdate(): Promise<void> {
    this.checkingUpdate = true;
    try {
      const url = this.settings.acceptPrereleaseUpdate
        ? 'https://api.github.com/repos/Alanine-gH/YunX-Harmony/releases?per_page=1'
        : 'https://api.github.com/repos/Alanine-gH/YunX-Harmony/releases/latest';
      const resp = await HttpClient.get(url);
      if (resp.statusCode === 200) {
        const raw = JSON.parse(resp.body) as Object;
        let tag = '';
        if (Array.isArray(raw) && raw.length > 0) {
          const first = raw[0] as Record<string, Object>;
          tag = String(first['tag_name'] ?? '');
        } else {
          const obj = raw as Record<string, Object>;
          tag = String(obj['tag_name'] ?? '');
        }
        this.latestReleaseInfo = tag.length > 0 ? `远端最新版本：${tag}` : '当前已是最新开发版（v1.3.5-harmony-api26）';
      } else {
        this.latestReleaseInfo = '当前为最新开发版 v1.3.5-harmony（尚未发布正式 Release）';
      }
      this.toast(this.latestReleaseInfo);
    } catch {
      this.toast('检查更新失败，请检查网络或开启 GitHub 镜像/代理');
    } finally {
      this.checkingUpdate = false;
    }
  }

  private async exportEncryptedBackup(): Promise<void> {
    if (this.backupPassword.trim().length < 4) {
      this.toast('请设置至少 4 位备份加密密码');
      return;
    }
    const authOk = await HarmonyFeatureService.getInstance().authenticateBiometric('验证身份以导出加密账号备份');
    if (!authOk) {
      this.toast('身份验证未通过，已取消导出');
      return;
    }
    this.busyBackup = true;
    try {
      const accounts = StorageService.getInstance().getAllAccounts();
      const plainObj: Record<string, Object> = {
        'exportedAt': Date.now(),
        'app': 'YunX-Harmony-API26',
        'accounts': accounts,
        'settings': this.settings
      };
      const encrypted = await CryptoUtils.encryptAesGcm(JSON.stringify(plainObj), this.backupPassword.trim());
      await ClipboardHelper.copyText(encrypted);
      HarmonyFeatureService.getInstance().triggerHaptic('success');
      this.toast(`已加密导出 ${accounts.length} 个账号与全量设置到剪贴板`);
    } catch (e) {
      this.toast((e as Error).message || '加密导出失败');
    } finally {
      this.busyBackup = false;
    }
  }

  /** 加密备份写入系统文件（DocumentViewPicker，鸿蒙原生文件选择器） */
  private async exportToSystemFile(): Promise<void> {
    if (this.backupPassword.trim().length < 4) {
      this.toast('请先设置至少 4 位备份加密密码');
      return;
    }
    const authOk = await HarmonyFeatureService.getInstance().authenticateBiometric('验证身份以导出加密账号备份');
    if (!authOk) {
      this.toast('身份验证未通过，已取消导出');
      return;
    }
    this.busyBackup = true;
    try {
      const accounts = StorageService.getInstance().getAllAccounts();
      const plainObj: Record<string, Object> = {
        'exportedAt': Date.now(),
        'app': 'YunX-Harmony-API26',
        'accounts': accounts,
        'settings': this.settings
      };
      const encrypted = await CryptoUtils.encryptAesGcm(JSON.stringify(plainObj), this.backupPassword.trim());
      const ctx = HarmonyFeatureService.getInstance().getContext();
      if (ctx === null) {
        this.toast('当前上下文不可用，请稍后再试');
        return;
      }
      const stamp = new Date().toISOString().replace(/[:.]/g, '-');
      const uri = await FileBackupService.getInstance().exportText(ctx, `yunx-backup-${stamp}.yunx`, encrypted);
      if (uri.length === 0) {
        this.toast('已取消保存');
        return;
      }
      this.toast(`已保存 ${accounts.length} 个账号与全量设置到系统文件`);
    } catch (e) {
      this.toast((e as Error).message || '导出到系统文件失败');
    } finally {
      this.busyBackup = false;
    }
  }

  /** 从系统文件导入加密备份 */
  private async importFromSystemFile(): Promise<void> {
    if (this.backupPassword.trim().length < 4) {
      this.toast('请先输入备份加密密码');
      return;
    }
    const ctx = HarmonyFeatureService.getInstance().getContext();
    if (ctx === null) {
      this.toast('当前上下文不可用，请稍后再试');
      return;
    }
    this.busyBackup = true;
    try {
      const payload = (await FileBackupService.getInstance().importText(ctx)).trim();
      if (payload.length === 0) {
        this.toast('已取消导入');
        return;
      }
      this.importPayload = payload;
      await this.importEncryptedBackup();
    } catch (e) {
      this.toast((e as Error).message || '从系统文件导入失败');
    } finally {
      this.busyBackup = false;
    }
  }

  private async importEncryptedBackup(): Promise<void> {
    if (this.backupPassword.trim().length < 4 || this.importPayload.trim().length === 0) {
      this.toast('请填写解密密码并粘贴密文');
      return;
    }
    this.busyBackup = true;
    try {
      const plain = await CryptoUtils.decryptAesGcm(this.importPayload.trim(), this.backupPassword.trim());
      const parsed = JSON.parse(plain) as Record<string, Object>;
      const list = (parsed['accounts'] as AccountRecord[]) ?? [];
      const st = StorageService.getInstance();
      for (let i = 0; i < list.length; i++) {
        st.upsertAccount(list[i]);
      }
      if (parsed['settings'] !== undefined) {
        const restored = StorageService.mergeSettings(parsed['settings'] as Partial<AppSettings>);
        await st.saveSettings(restored);
        ThemeManager.apply(restored.themeMode, restored.themeSeedHex, restored.reduceMotion);
      }
      this.importPayload = '';
      this.reload();
      HarmonyFeatureService.getInstance().triggerHaptic('success');
      this.toast(`成功恢复 ${list.length} 个云盘账号与配置`);
    } catch {
      this.toast('解密失败：密码错误或密文已损坏');
    } finally {
      this.busyBackup = false;
    }
  }

  build() {
    Stack() {
      Scroll() {
        Column({ space: 14 }) {
          Row() {
            Text('设置项修改后立即生效并持久化到本地')
              .fontSize(11)
              .fontColor($r('app.color.text_tertiary'))
              .layoutWeight(1)
            Text(this.lastSavedAt)
              .fontSize(11)
              .fontColor(this.accentHex)
          }
          .width('100%')
          .padding({ left: 6, bottom: 2 })

          // 1. 下载分组（对齐安卓 section_download）
          this.sectionHeader('下载')
          Column({ space: 2 }) {
            this.navRow({ title: '下载引擎', desc: '鸿蒙原生 Range 多线程分片直写引擎（HTTP/1.1 + 断点续传）', trailing: '内置引擎', onTap: () => {
              this.activeSheet = 'download_adv';
            }, topRadius: 16, bottomRadius: 4 })
            this.navRow({ title: '下载线程数（按平台独立）', desc: `默认 ${this.settings.defaultThreads} 线程 · 迅雷固定 8 线程 · 支持 1~64 档`, trailing: `${this.settings.defaultThreads} 路 ›`, onTap: () => {
              this.activeSheet = 'threads';
            }, topRadius: 4, bottomRadius: 4 })
            this.switchRow({ title: '批量下载按文件夹归类', desc: '整夹递归下载时按目录归档导出', checked: this.settings.batchDownloadFolderEnabled, onChange: (v: boolean) => {
              this.saveAndApply((d: AppSettings) => { d.batchDownloadFolderEnabled = v; });
            }, topRadius: 4, bottomRadius: 4 })
            this.navRow({ title: '高级下载设置', desc: `并发 ${this.settings.maxConcurrentTasks} 任务 · ${this.speedLimitLabel(this.settings.downloadSpeedLimitKbps)} · 百度 ${this.settings.baiduDownloadMode.toUpperCase()} · 重试 ${this.settings.downloadRetryCount} 次`, trailing: '配置 ›', onTap: () => {
              this.activeSheet = 'download_adv';
            }, topRadius: 4, bottomRadius: 16 })
          }
          .width('100%')

          // 2. 外观分组（对齐安卓 section_appearance）
          this.sectionHeader('外观与布局')
          Column({ space: 2 }) {
            this.navRow({ title: '主题与外观', desc: `${this.themeModeLabel()} · 强调色 ${this.settings.themeSeedHex}${this.settings.fileNameMultiLine ? ' · 多行文件名' : ''}`, trailing: '定制 ›', onTap: () => {
              this.activeSheet = 'theme';
            }, topRadius: 16, bottomRadius: 4 })
            this.navRow({ title: '界面语言', desc: '对齐安卓版多语言偏好设置', trailing: `${this.languageLabel()} ›`, onTap: () => {
              const nextLang: AppLanguageMode = this.settings.appLanguage === 'system' ? 'zh-CN' : (this.settings.appLanguage === 'zh-CN' ? 'en-US' : 'system');
              this.saveAndApply((d: AppSettings) => { d.appLanguage = nextLang; });
              this.toast(`语言偏好已切换为：${nextLang}`);
            }, topRadius: 4, bottomRadius: 16 })
          }
          .width('100%')

          // 3. 鸿蒙原生特性分组（HarmonyOS API 26 Exclusive）
          this.sectionHeader('鸿蒙原生特性（API 26）')
          Column({ space: 2 }) {
            this.switchRow({ title: '实况进度通知 & 后台保活', desc: '下载时申请 DATA_TRANSFER 长时任务并推送进度通知', checked: this.settings.harmonyLiveNotification, onChange: async (v: boolean) => {
              if (v) {
                await HarmonyFeatureService.getInstance().ensureNotificationPermission();
              }
              await this.saveAndApply((d: AppSettings) => { d.harmonyLiveNotification = v; d.keepDownloadWhenLocked = v; });
            }, topRadius: 16, bottomRadius: 4 })
            this.switchRow({ title: 'HarmonyOS 跨端接续（流转）', desc: '允许在鸿蒙手机 / 平板 / 2in1 之间无缝接续当前解析链接', checked: this.settings.harmonyContinuationEnabled, onChange: (v: boolean) => {
              this.saveAndApply((d: AppSettings) => { d.harmonyContinuationEnabled = v; });
            }, topRadius: 4, bottomRadius: 4 })
            this.switchRow({ title: '凭据生物识别安全锁', desc: '导出账号备份前通过系统人脸 / 指纹验证身份', checked: this.settings.biometricLockEnabled, onChange: (v: boolean) => {
              this.saveAndApply((d: AppSettings) => { d.biometricLockEnabled = v; });
            }, topRadius: 4, bottomRadius: 4 })
            this.switchRow({ title: '系统触感反馈（Haptics）', desc: '解析、登录、下载完成触发鸿蒙细腻振动反馈', checked: this.settings.hapticsEnabled, onChange: (v: boolean) => {
              this.saveAndApply((d: AppSettings) => { d.hapticsEnabled = v; });
              if (v) {
                HarmonyFeatureService.getInstance().triggerHaptic('light');
              }
            }, topRadius: 4, bottomRadius: 16 })
          }
          .width('100%')

          // 4. 通用与网络分组（对齐安卓 section_general）
          this.sectionHeader('通用与网络')
          Column({ space: 2 }) {
            this.switchRow({ title: '剪贴板链接自动检测', desc: '切回应用时自动识别网盘分享与视频链接并提示解析', checked: this.settings.clipboardAutoDetect, onChange: (v: boolean) => {
              this.saveAndApply((d: AppSettings) => { d.clipboardAutoDetect = v; });
            }, topRadius: 16, bottomRadius: 4 })
            this.switchRow({ title: '云盘文件缩略图显示', desc: '个人云盘与视频作品列表展示封面与预览图', checked: this.settings.cloudThumbnails, onChange: (v: boolean) => {
              this.saveAndApply((d: AppSettings) => { d.cloudThumbnails = v; });
            }, topRadius: 4, bottomRadius: 4 })
            this.navRow({ title: '网络与更新设置', desc: `GitHub 镜像: ${this.settings.githubMirror.length > 0 ? this.settings.githubMirror : '直连'} · 代理: ${this.settings.proxyMode}`, trailing: '配置 ›', onTap: () => {
              this.activeSheet = 'network';
            }, topRadius: 4, bottomRadius: 4 })
            this.navRow({ title: '检查更新', desc: this.latestReleaseInfo.length > 0 ? this.latestReleaseInfo : '查询 GitHub Releases 最新版本', trailing: this.checkingUpdate ? '检查中…' : '检查 ›', onTap: () => {
              if (!this.checkingUpdate) {
                this.checkGitHubUpdate();
              }
            }, topRadius: 4, bottomRadius: 4 })
            this.navRow({ title: '诊断与开发调试', desc: `诊断模式: ${this.settings.diagnosticMode ? '开' : '关'} · 下载调试: ${this.settings.downloadDebug ? '开' : '关'} · 全量 SHA-256: ${this.settings.fullFileSha256 ? '开' : '关'}`, trailing: '进入 ›', onTap: () => {
              this.activeSheet = 'diagnostic';
            }, topRadius: 4, bottomRadius: 16 })
          }
          .width('100%')

          // 5. 账号与认证备份（对齐安卓 section_auth_backup）
          this.sectionHeader(`账号与认证备份（当前 ${this.accountCount} 个账号）`)
          Column({ space: 10 }) {
            Text('使用 @kit.CryptoArchitectureKit AES-256-GCM 加密打包全部网盘账号与设置，安全迁移不落明文。')
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
              .width('100%')
            TextInput({ placeholder: '设置或输入备份加密密码（至少 4 位）', text: this.backupPassword })
              .type(InputType.Password)
              .height(40)
              .fontSize(13)
              .backgroundColor($r('app.color.card_bg_elevated'))
              .onChange((v: string) => { this.backupPassword = v; })
            Row({ space: 10 }) {
              Button(this.busyBackup ? '处理中…' : '加密导出到剪贴板')
                .layoutWeight(1)
                .height(38)
                .fontSize(13)
                .backgroundColor(this.accentHex)
                .fontColor('#FFFFFF')
                .borderRadius(10)
                .enabled(!this.busyBackup)
                .onClick(() => { this.exportEncryptedBackup(); })
              Button('粘贴导入密文')
                .height(38)
                .fontSize(13)
                .backgroundColor($r('app.color.card_bg_elevated'))
                .fontColor($r('app.color.text_primary'))
                .borderRadius(10)
                .onClick(async () => {
                  const clip = await ClipboardHelper.readText();
                  if (clip.trim().length > 0) {
                    this.importPayload = clip;
                    this.toast('已填入剪贴板密文');
                  }
                })
            }.width('100%')
            Row({ space: 10 }) {
              Button('导出到系统文件')
                .layoutWeight(1)
                .height(38)
                .fontSize(13)
                .backgroundColor($r('app.color.card_bg_elevated'))
                .fontColor($r('app.color.text_primary'))
                .borderRadius(10)
                .onClick(() => { this.exportToSystemFile(); })
              Button('从系统文件导入')
                .layoutWeight(1)
                .height(38)
                .fontSize(13)
                .backgroundColor($r('app.color.card_bg_elevated'))
                .fontColor($r('app.color.text_primary'))
                .borderRadius(10)
                .onClick(() => { this.importFromSystemFile(); })
            }.width('100%')
            if (this.importPayload.length > 0) {
              Button(this.busyBackup ? '解密中…' : '确认解密并恢复备份')
                .width('100%')
                .height(38)
                .fontSize(13)
                .backgroundColor($r('app.color.status_success'))
                .fontColor('#FFFFFF')
                .borderRadius(10)
                .enabled(!this.busyBackup)
                .onClick(() => { this.importEncryptedBackup(); })
            }
          }
          .width('100%')
          .padding(14)
          .borderRadius(16)
          .backgroundColor($r('app.color.card_bg'))

          // 6. 链接唤起（对齐安卓 section_link_open）
          this.sectionHeader('链接唤起')
          Column({ space: 2 }) {
            this.navRow({ title: '深链与外部链接接管', desc: '按平台逐个开关 yunx:// 与各网盘/视频链接自动唤起', trailing: '管理 ›', onTap: () => {
              this.activeSheet = 'link_open';
            }, topRadius: 16, bottomRadius: 16 })
          }
          .width('100%')

          // 7. 关于（对齐安卓 section_about）
          this.sectionHeader('关于云析')
          Column({ space: 2 }) {
            this.navRow({ title: '关于云析鸿蒙版（YunX-Harmony）', desc: 'API 26 原生 ArkTS · 开源协议 AGPL-3.0 · 含上游致谢', trailing: 'v1.3.5 ›', onTap: () => {
              this.activeSheet = 'about';
            }, topRadius: 16, bottomRadius: 4 })
            this.navRow({ title: 'QQ 交流群', desc: '635207650（点击复制群号）', trailing: '复制 ›', onTap: async () => {
              await ClipboardHelper.copyText('635207650');
              this.toast('已复制 QQ 交流群号：635207650');
            }, topRadius: 4, bottomRadius: 4 })
            this.navRow({ title: 'GitHub 开源仓库', desc: 'github.com/Alanine-gH/YunX-Harmony（点击复制链接）', trailing: '复制 ›', onTap: async () => {
              await ClipboardHelper.copyText('https://github.com/Alanine-gH/YunX-Harmony');
              this.toast('已复制开源仓库链接');
            }, topRadius: 4, bottomRadius: 16 })
          }
          .width('100%')
          .margin({ bottom: 24 })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 8, bottom: 16 })
      }
      .width('100%')
      .height('100%')

      if (this.activeSheet !== 'none') {
        this.buildSettingsSheetOverlay()
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  sectionHeader(title: string) {
    Text(title)
      .fontSize(12)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.accentHex)
      .width('100%')
      .padding({ left: 6, top: 2 })
  }

  @Builder
  navRow($: SettingsNavRowParam) {
    Row({ space: 10 }) {
      Column({ space: 2 }) {
        Text($.title).fontSize(14).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
        Text($.desc).fontSize(11).fontColor($r('app.color.text_tertiary')).maxLines(2)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      Text($.trailing).fontSize(12).fontColor($r('app.color.text_secondary'))
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .borderRadius({ topLeft: $.topRadius, topRight: $.topRadius, bottomLeft: $.bottomRadius, bottomRight: $.bottomRadius })
    .backgroundColor($r('app.color.card_bg'))
    .onClick(() => { $.onTap(); })
  }

  @Builder
  switchRow($: SettingsSwitchRowParam) {
    Row({ space: 10 }) {
      Column({ space: 2 }) {
        Text($.title).fontSize(14).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
        Text($.desc).fontSize(11).fontColor($r('app.color.text_tertiary')).maxLines(2)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      Toggle({ type: ToggleType.Switch, isOn: $.checked })
        .selectedColor(this.accentHex)
        .onChange((v: boolean) => { $.onChange(v); })
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 10, bottom: 10 })
    .borderRadius({ topLeft: $.topRadius, topRight: $.topRadius, bottomLeft: $.bottomRadius, bottomRight: $.bottomRadius })
    .backgroundColor($r('app.color.card_bg'))
  }

  @Builder
  buildSettingsSheetOverlay() {
    Column() {
      Column({ space: 12 }) {
        Row() {
          Text(this.sheetTitle())
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
            .layoutWeight(1)
          Button('完成')
            .height(30)
            .fontSize(12)
            .backgroundColor(this.accentHex)
            .fontColor('#FFFFFF')
            .borderRadius(15)
            .onClick(() => { this.activeSheet = 'none'; })
        }.width('100%')

        Scroll() {
          Column({ space: 12 }) {
            if (this.activeSheet === 'threads') {
              this.buildThreadsSheetBody()
            } else if (this.activeSheet === 'download_adv') {
              this.buildDownloadAdvSheetBody()
            } else if (this.activeSheet === 'theme') {
              this.buildThemeSheetBody()
            } else if (this.activeSheet === 'network') {
              this.buildNetworkSheetBody()
            } else if (this.activeSheet === 'link_open') {
              this.buildLinkOpenSheetBody()
            } else if (this.activeSheet === 'diagnostic') {
              this.buildDiagnosticSheetBody()
            } else if (this.activeSheet === 'about') {
              this.buildAboutSheetBody()
            }
          }.width('100%')
        }
        .constraintSize({ maxHeight: 460 })
        .width('100%')
      }
      .width('92%')
      .constraintSize({ maxWidth: 500 })
      .padding(16)
      .borderRadius(20)
      .backgroundColor($r('app.color.page_bg'))
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#80000000')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  private sheetTitle(): string {
    if (this.activeSheet === 'threads') {
      return '按平台下载线程数';
    }
    if (this.activeSheet === 'download_adv') {
      return '高级下载策略与平台参数';
    }
    if (this.activeSheet === 'theme') {
      return '主题外观与列表显示';
    }
    if (this.activeSheet === 'network') {
      return '网络代理、GitHub 镜像与更新';
    }
    if (this.activeSheet === 'link_open') {
      return '链接唤起接管开关';
    }
    if (this.activeSheet === 'diagnostic') {
      return '诊断日志与开发调试';
    }
    return '关于云析鸿蒙版';
  }

  @Builder
  buildThreadsSheetBody() {
    Text('选择要配置的网盘（对齐安卓/桌面端分平台独立线程数，迅雷固定 8 线程）：')
      .fontSize(12).fontColor($r('app.color.text_secondary')).width('100%')
    Flex({ wrap: FlexWrap.Wrap }) {
      Button('全局默认')
        .height(30).fontSize(11).margin({ right: 6, bottom: 6 })
        .backgroundColor(this.selectedThreadPlatform === 'generic' ? this.accentHex : $r('app.color.card_bg'))
        .fontColor(this.selectedThreadPlatform === 'generic' ? '#FFFFFF' : $r('app.color.text_primary'))
        .onClick(() => { this.selectedThreadPlatform = 'generic'; })
      ForEach(CLOUD_PLATFORMS, (m: PlatformMeta) => {
        Button(m.name)
          .height(30).fontSize(11).margin({ right: 6, bottom: 6 })
          .backgroundColor(this.selectedThreadPlatform === m.platform ? this.accentHex : $r('app.color.card_bg'))
          .fontColor(this.selectedThreadPlatform === m.platform ? '#FFFFFF' : $r('app.color.text_primary'))
          .onClick(() => { this.selectedThreadPlatform = m.platform; })
      }, (m: PlatformMeta) => `th_${m.platform}`)
    }.width('100%')

    Text(`当前档位：${this.getPlatformThreadCount(this.selectedThreadPlatform)} 线程`)
      .fontSize(14).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary')).width('100%')

    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(THREAD_STEPS, (n: number) => {
        Button(`${n} 线程`)
          .height(34).fontSize(12).margin({ right: 8, bottom: 8 })
          .backgroundColor(this.getPlatformThreadCount(this.selectedThreadPlatform) === n ? this.accentHex : $r('app.color.card_bg'))
          .fontColor(this.getPlatformThreadCount(this.selectedThreadPlatform) === n ? '#FFFFFF' : $r('app.color.text_primary'))
          .onClick(() => { this.setPlatformThreadCount(this.selectedThreadPlatform, n); })
      }, (n: number) => `step_${n}`)
    }.width('100%')
  }

  @Builder
  buildDownloadAdvSheetBody() {
    // Max concurrent downloads
    Column({ space: 6 }) {
      Text(`最大同时下载任务数：${this.settings.maxConcurrentTasks}`).fontSize(13).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary')).width('100%')
      Row({ space: 6 }) {
        ForEach([1, 2, 3, 5, 8, 10], (n: number) => {
          Button(`${n}`)
            .layoutWeight(1).height(32).fontSize(12)
            .backgroundColor(this.settings.maxConcurrentTasks === n ? this.accentHex : $r('app.color.card_bg'))
            .fontColor(this.settings.maxConcurrentTasks === n ? '#FFFFFF' : $r('app.color.text_primary'))
            .onClick(() => { this.saveAndApply((d: AppSettings) => { d.maxConcurrentTasks = n; }); })
        }, (n: number) => `mc_${n}`)
      }.width('100%')
    }.width('100%')

    // Speed limit
    Column({ space: 6 }) {
      Text(`下载速度限制：${this.speedLimitLabel(this.settings.downloadSpeedLimitKbps)}`).fontSize(13).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary')).width('100%')
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(SPEED_LIMIT_PRESETS, (kbps: number) => {
          Button(this.speedLimitLabel(kbps))
            .height(30).fontSize(11).margin({ right: 6, bottom: 6 })
            .backgroundColor(this.settings.downloadSpeedLimitKbps === kbps ? this.accentHex : $r('app.color.card_bg'))
            .fontColor(this.settings.downloadSpeedLimitKbps === kbps ? '#FFFFFF' : $r('app.color.text_primary'))
            .onClick(() => { this.saveAndApply((d: AppSettings) => { d.downloadSpeedLimitKbps = kbps; }); })
        }, (kbps: number) => `sp_${kbps}`)
      }.width('100%')
    }.width('100%')

    // Retry count
    Column({ space: 6 }) {
      Text(`失败自动重试次数：${this.settings.downloadRetryCount} 次`).fontSize(13).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary')).width('100%')
      Row({ space: 6 }) {
        ForEach([0, 1, 3, 5, 10], (r: number) => {
          Button(`${r}次`)
            .layoutWeight(1).height(32).fontSize(12)
            .backgroundColor(this.settings.downloadRetryCount === r ? this.accentHex : $r('app.color.card_bg'))
            .fontColor(this.settings.downloadRetryCount === r ? '#FFFFFF' : $r('app.color.text_primary'))
            .onClick(() => { this.saveAndApply((d: AppSettings) => { d.downloadRetryCount = r; }); })
        }, (r: number) => `rt_${r}`)
      }.width('100%')
    }.width('100%')

    // Baidu mode
    Column({ space: 6 }) {
      Text(`百度网盘下载模式：${this.settings.baiduDownloadMode === 'p2p' ? 'P2P 加速策略' : 'CDN 直链（推荐）'}`)
        .fontSize(13).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary')).width('100%')
      Row({ space: 8 }) {
        Button('CDN 直链')
          .layoutWeight(1).height(34).fontSize(12)
          .backgroundColor(this.settings.baiduDownloadMode === 'cdn' ? this.accentHex : $r('app.color.card_bg'))
          .fontColor(this.settings.baiduDownloadMode === 'cdn' ? '#FFFFFF' : $r('app.color.text_primary'))
          .onClick(() => { this.saveAndApply((d: AppSettings) => { d.baiduDownloadMode = 'cdn' as BaiduDownloadMode; }); })
        Button('P2P 并发策略')
          .layoutWeight(1).height(34).fontSize(12)
          .backgroundColor(this.settings.baiduDownloadMode === 'p2p' ? this.accentHex : $r('app.color.card_bg'))
          .fontColor(this.settings.baiduDownloadMode === 'p2p' ? '#FFFFFF' : $r('app.color.text_primary'))
          .onClick(() => { this.saveAndApply((d: AppSettings) => { d.baiduDownloadMode = 'p2p' as BaiduDownloadMode; }); })
      }.width('100%')
    }.width('100%')

    Column({ space: 2 }) {
      this.switchRow({ title: '通知栏显示实时网速', desc: '进度通知中展示即时速率', checked: this.settings.notificationShowSpeed, onChange: (v: boolean) => {
        this.saveAndApply((d: AppSettings) => { d.notificationShowSpeed = v; });
      }, topRadius: 12, bottomRadius: 4 })
      this.switchRow({ title: '夸克免转存直接下载', desc: '优先尝试不转存个人盘直接取链', checked: this.settings.quarkNoSaveDownload, onChange: (v: boolean) => {
        this.saveAndApply((d: AppSettings) => { d.quarkNoSaveDownload = v; });
      }, topRadius: 4, bottomRadius: 4 })
      this.switchRow({ title: '阿里云盘优先使用资源库', desc: '个人盘浏览与转存默认进入资源库（支持一键切备份盘）', checked: this.settings.alipanPreferResourceDrive, onChange: (v: boolean) => {
        this.saveAndApply((d: AppSettings) => { d.alipanPreferResourceDrive = v; });
      }, topRadius: 4, bottomRadius: 4 })
      this.switchRow({ title: '多账号轮询下载', desc: '同平台登录多账号时协同分担取链频次', checked: this.settings.multiAccountDownload, onChange: (v: boolean) => {
        this.saveAndApply((d: AppSettings) => { d.multiAccountDownload = v; });
      }, topRadius: 4, bottomRadius: 4 })
      this.switchRow({ title: '视频/图集详细命名', desc: '文件名附加作者与作品 ID 避免同名覆盖', checked: this.settings.mediaNamingDetailed, onChange: (v: boolean) => {
        this.saveAndApply((d: AppSettings) => { d.mediaNamingDetailed = v; });
      }, topRadius: 4, bottomRadius: 12 })
    }.width('100%')
  }

  @Builder
  buildThemeSheetBody() {
    Text('深浅色模式').fontSize(13).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary')).width('100%')
    Row({ space: 8 }) {
      this.themeBtn('跟随系统', 'system')
      this.themeBtn('浅色', 'light')
      this.themeBtn('深色', 'dark')
    }.width('100%')

    Text('动态主题强调色（种子色）').fontSize(13).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary')).width('100%')
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(THEME_COLOR_PRESETS, (preset: ThemeColorPreset) => {
        Button(preset.name)
          .height(32).fontSize(12).margin({ right: 8, bottom: 8 })
          .backgroundColor(preset.hex)
          .fontColor('#FFFFFF')
          .border({ width: this.settings.themeSeedHex === preset.hex ? 2.5 : 0, color: $r('app.color.text_primary') })
          .onClick(() => { this.saveAndApply((d: AppSettings) => { d.themeSeedHex = preset.hex; }); })
      }, (preset: ThemeColorPreset) => preset.hex)
    }.width('100%')

    Column({ space: 2 }) {
      this.switchRow({ title: '减少动画效果', desc: '关闭非必要过渡动画与触感，提升省电与响应', checked: this.settings.reduceMotion, onChange: (v: boolean) => {
        this.saveAndApply((d: AppSettings) => { d.reduceMotion = v; });
      }, topRadius: 12, bottomRadius: 4 })
      this.switchRow({ title: '文件名多行完整显示', desc: '长文件名不再单行截断省略', checked: this.settings.fileNameMultiLine, onChange: (v: boolean) => {
        this.saveAndApply((d: AppSettings) => { d.fileNameMultiLine = v; });
      }, topRadius: 4, bottomRadius: 4 })
      this.switchRow({ title: '隐藏未登录网盘卡片', desc: '账号页仅展示已登录的网盘', checked: this.settings.hideUnloggedDrives, onChange: (v: boolean) => {
        this.saveAndApply((d: AppSettings) => { d.hideUnloggedDrives = v; });
      }, topRadius: 4, bottomRadius: 4 })
      this.switchRow({ title: '图集连续滑动浏览', desc: '视频与图集详情支持顺畅滚动查看', checked: this.settings.videoImageInfiniteScroll, onChange: (v: boolean) => {
        this.saveAndApply((d: AppSettings) => { d.videoImageInfiniteScroll = v; });
      }, topRadius: 4, bottomRadius: 12 })
    }.width('100%')
  }

  @Builder
  themeBtn(label: string, mode: ThemeMode) {
    Button(label)
      .layoutWeight(1).height(36).fontSize(13)
      .backgroundColor(this.settings.themeMode === mode ? this.accentHex : $r('app.color.card_bg'))
      .fontColor(this.settings.themeMode === mode ? '#FFFFFF' : $r('app.color.text_primary'))
      .onClick(() => { this.saveAndApply((d: AppSettings) => { d.themeMode = mode; }); })
  }

  @Builder
  buildNetworkSheetBody() {
    Text('GitHub Releases 加速镜像前缀').fontSize(13).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary')).width('100%')
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(GITHUB_MIRRORS, (m: string) => {
        Button(m.length === 0 ? '直连 GitHub' : m.replace('https://', '').replace('/', ''))
          .height(30).fontSize(11).margin({ right: 6, bottom: 6 })
          .backgroundColor(this.settings.githubMirror === m ? this.accentHex : $r('app.color.card_bg'))
          .fontColor(this.settings.githubMirror === m ? '#FFFFFF' : $r('app.color.text_primary'))
          .onClick(() => { this.saveAndApply((d: AppSettings) => { d.githubMirror = m; }); })
      }, (m: string) => `gm_${m}`)
    }.width('100%')
    TextInput({ placeholder: '自定义镜像前缀（留空直连）', text: this.settings.githubMirror })
      .height(38).fontSize(13).backgroundColor($r('app.color.card_bg'))
      .onChange((v: string) => { this.saveAndApply((d: AppSettings) => { d.githubMirror = v.trim(); }); })

    Text('网络代理模式').fontSize(13).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary')).width('100%')
    Row({ space: 8 }) {
      ForEach(['direct', 'system', 'http'], (pm: string) => {
        Button(pm === 'direct' ? '直连' : (pm === 'system' ? '跟随系统' : '自定义 HTTP'))
          .layoutWeight(1).height(34).fontSize(12)
          .backgroundColor(this.settings.proxyMode === pm ? this.accentHex : $r('app.color.card_bg'))
          .fontColor(this.settings.proxyMode === pm ? '#FFFFFF' : $r('app.color.text_primary'))
          .onClick(() => { this.saveAndApply((d: AppSettings) => { d.proxyMode = pm as ProxyMode; }); })
      }, (pm: string) => `pm_${pm}`)
    }.width('100%')

    if (this.settings.proxyMode === 'http') {
      Row({ space: 8 }) {
        TextInput({ placeholder: '代理主机 127.0.0.1', text: this.settings.proxyHost })
          .layoutWeight(2).height(38).fontSize(13).backgroundColor($r('app.color.card_bg'))
          .onChange((v: string) => { this.saveAndApply((d: AppSettings) => { d.proxyHost = v.trim(); }); })
        TextInput({ placeholder: '端口 7890', text: `${this.settings.proxyPort}` })
          .layoutWeight(1).height(38).fontSize(13).backgroundColor($r('app.color.card_bg'))
          .onChange((v: string) => {
            const port = Number(v.trim());
            if (port > 0 && port <= 65535) {
              this.saveAndApply((d: AppSettings) => { d.proxyPort = port; });
            }
          })
      }.width('100%')
    }

    Column({ space: 2 }) {
      this.switchRow({ title: '接收预发布测试版更新', desc: '检查更新时包含 GitHub Pre-release 版本', checked: this.settings.acceptPrereleaseUpdate, onChange: (v: boolean) => {
        this.saveAndApply((d: AppSettings) => { d.acceptPrereleaseUpdate = v; });
      }, topRadius: 12, bottomRadius: 4 })
      this.switchRow({ title: '忽略 SSL 证书校验', desc: '仅限自建抓包/代理调试场景，日常请保持关闭', checked: this.settings.ignoreSslCert, onChange: (v: boolean) => {
        this.saveAndApply((d: AppSettings) => { d.ignoreSslCert = v; });
      }, topRadius: 4, bottomRadius: 12 })
    }.width('100%')
  }

  @Builder
  buildLinkOpenSheetBody() {
    Text('控制哪些平台的分享链接允许通过深链 / 剪贴板自动唤起云析解析（对齐安卓 LinkOpenScreen）：')
      .fontSize(12).fontColor($r('app.color.text_secondary')).width('100%')
    Column({ space: 2 }) {
      ForEach(LINK_OPEN_ENTRIES, (entry: LinkOpenEntry, idx: number) => {
        this.switchRow({ title: entry.label, desc: `平台键: ${entry.key}`, checked: this.settings.linkOpenMap[entry.key] !== false, onChange: (v: boolean) => {
            this.saveAndApply((d: AppSettings) => { d.linkOpenMap[entry.key] = v; });
          }, topRadius: idx === 0 ? 12 : 4, bottomRadius: idx === LINK_OPEN_ENTRIES.length - 1 ? 12 : 4 })
      }, (entry: LinkOpenEntry) => entry.key)
    }.width('100%')
  }

  @Builder
  buildDiagnosticSheetBody() {
    Column({ space: 2 }) {
      this.switchRow({ title: '诊断模式', desc: '记录协议解析与账号请求状态便于问题排查（不含明文 Token）', checked: this.settings.diagnosticMode, onChange: (v: boolean) => {
        this.saveAndApply((d: AppSettings) => { d.diagnosticMode = v; });
      }, topRadius: 12, bottomRadius: 4 })
      this.switchRow({ title: '下载调试日志', desc: '记录每个分片下载关键节点与错误详情', checked: this.settings.downloadDebug, onChange: (v: boolean) => {
        this.saveAndApply((d: AppSettings) => { d.downloadDebug = v; });
      }, topRadius: 4, bottomRadius: 4 })
      this.switchRow({ title: '下载完成全量 SHA-256 校验', desc: '大文件下载完毕后计算完整摘要并写入日志', checked: this.settings.fullFileSha256, onChange: (v: boolean) => {
        this.saveAndApply((d: AppSettings) => { d.fullFileSha256 = v; });
      }, topRadius: 4, bottomRadius: 12 })
    }.width('100%')

    Row({ space: 10 }) {
      Button('复制诊断报告')
        .layoutWeight(1).height(38).fontSize(13)
        .backgroundColor(this.accentHex).fontColor('#FFFFFF').borderRadius(10)
        .onClick(async () => {
          const report = StorageService.getInstance().getDiagnosticReport();
          await ClipboardHelper.copyText(report);
          this.toast('已复制诊断报告到剪贴板');
        })
      Button('清空日志')
        .height(38).fontSize(13)
        .backgroundColor($r('app.color.card_bg')).fontColor($r('app.color.text_primary')).borderRadius(10)
        .onClick(() => {
          StorageService.getInstance().clearDiagnosticLogs();
          this.toast('已清空诊断日志');
        })
    }.width('100%')
  }

  @Builder
  buildAboutSheetBody() {
    Column({ space: 8 }) {
      Row({ space: 12 }) {
        Image($r('app.media.app_icon')).width(48).height(48).borderRadius(12)
        Column({ space: 2 }) {
          Text('云析鸿蒙版 · YunX-Harmony').fontSize(16).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
          Text('HarmonyOS NEXT API 26 (26.0.0) · Stage 模式').fontSize(12).fontColor($r('app.color.text_secondary'))
        }.alignItems(HorizontalAlign.Start)
      }.width('100%')
      Text('开源协议：GNU AGPL-3.0（免费开源，谨防二次打包诈骗）')
        .fontSize(12).fontColor($r('app.color.text_primary')).width('100%')
      Text('上游致谢：\n• 安卓原版：github.com/CYQawa/YunX\n• Windows 桌面版：github.com/tidain/YunX-Desktop（v1.3.5）\n• 阿里云盘扩展：PR #171')
        .fontSize(12).fontColor($r('app.color.text_secondary')).width('100%')
      Text('鸿蒙原生特性：已安装 App 检测便携跳转登录、ArkWeb OAuth 拦截、安全剪贴板 PasteButton、系统拖拽解析、跨端接续 onContinue、桌面长按快捷方式、DATA_TRANSFER 后台保活与进度通知、生物识别凭据锁。')
        .fontSize(12).fontColor($r('app.color.text_tertiary')).width('100%')
    }
    .width('100%')
    .padding(12)
    .borderRadius(14)
    .backgroundColor($r('app.color.card_bg'))
  }
}