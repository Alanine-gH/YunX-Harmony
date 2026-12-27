import { promptAction } from '@kit.ArkUI';
import { ClipboardHelper } from '../common/ClipboardHelper';
import { ThemeManager, ThemeMode } from '../common/ThemeManager';
import { StorageService } from '../data/StorageService';
import { AppSettings, createDefaultSettings } from '../model/ShareModels';

const GITHUB_MIRRORS: string[] = [
  'https://ghfast.top/',
  'https://gh-proxy.com/',
  ''
];

@Component
export struct SettingsTab {
  onAccountsChanged: () => void = () => {};
  @State settings: AppSettings = createDefaultSettings();
  @State backupPassword: string = '';
  @State backupCipherInput: string = '';
  @State showBackupOverlay: boolean = false;
  @State backupBusy: boolean = false;

  aboutToAppear(): void {
    this.settings = StorageService.getInstance().getSettings();
  }

  private toast(msg: string): void {
    try {
      promptAction.showToast({ message: msg, duration: 2200 });
    } catch {
      // ignore
    }
  }

  private async updateSettings(next: AppSettings): Promise<void> {
    this.settings = next;
    await StorageService.getInstance().saveSettings(next);
  }

  private copySettings(
    themeMode: ThemeMode = this.settings.themeMode,
    defaultThreads: number = this.settings.defaultThreads,
    maxConcurrentTasks: number = this.settings.maxConcurrentTasks,
    clipboardAutoDetect: boolean = this.settings.clipboardAutoDetect,
    githubMirror: string = this.settings.githubMirror
  ): AppSettings {
    return {
      themeMode: themeMode,
      defaultThreads: defaultThreads,
      maxConcurrentTasks: maxConcurrentTasks,
      clipboardAutoDetect: clipboardAutoDetect,
      githubMirror: githubMirror,
      alipanPreferResourceDrive: this.settings.alipanPreferResourceDrive
    };
  }

  private async exportBackup(): Promise<void> {
    if (this.backupPassword.trim().length < 4) {
      this.toast('请设置至少 4 位备份加密密码');
      return;
    }
    this.backupBusy = true;
    try {
      const cipher = await StorageService.getInstance().exportEncryptedBackup(this.backupPassword.trim());
      await ClipboardHelper.copyText(cipher);
      this.toast('AES-256-GCM 加密备份已复制到剪贴板');
    } catch (e) {
      this.toast((e as Error).message || '导出备份失败');
    } finally {
      this.backupBusy = false;
    }
  }

  private async importBackup(): Promise<void> {
    if (this.backupPassword.trim().length < 4 || this.backupCipherInput.trim().length === 0) {
      this.toast('请输入备份密码并粘贴密文');
      return;
    }
    this.backupBusy = true;
    try {
      const count = await StorageService.getInstance().importEncryptedBackup(this.backupCipherInput.trim(), this.backupPassword.trim());
      this.showBackupOverlay = false;
      this.backupCipherInput = '';
      this.onAccountsChanged();
      this.toast(`成功恢复 ${count} 个网盘账号`);
    } catch (e) {
      this.toast('解密失败：请核对密码和备份内容是否完整');
    } finally {
      this.backupBusy = false;
    }
  }

  build() {
    Stack() {
      Scroll() {
        Column({ space: 14 }) {
          Text('设置')
            .fontSize(26)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
            .width('100%')

          // Appearance
          Column({ space: 10 }) {
            Text('外观与主题').fontSize(14).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary')).width('100%')
            Row({ space: 8 }) {
              this.themeBtn('跟随系统', 'system')
              this.themeBtn('浅色模式', 'light')
              this.themeBtn('深色模式', 'dark')
            }
            .width('100%')
          }
          .width('100%')
          .padding(16)
          .borderRadius(14)
          .backgroundColor($r('app.color.card_bg'))

          // Download engine
          Column({ space: 12 }) {
            Text('多线程下载引擎').fontSize(14).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary')).width('100%')
            Row() {
              Column({ space: 2 }) {
                Text('单任务分片线程数').fontSize(14).fontColor($r('app.color.text_primary'))
                Text('支持 Range 的文件自动切分并发直写').fontSize(11).fontColor($r('app.color.text_tertiary'))
              }.layoutWeight(1).alignItems(HorizontalAlign.Start)
              Row({ space: 8 }) {
                Button('-').width(32).height(32).onClick(() => {
                  const v = Math.max(1, this.settings.defaultThreads - 1);
                  this.updateSettings(this.copySettings(this.settings.themeMode, v));
                })
                Text(`${this.settings.defaultThreads}`).fontSize(14).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary')).width(24).textAlign(TextAlign.Center)
                Button('+').width(32).height(32).onClick(() => {
                  const v = Math.min(16, this.settings.defaultThreads + 1);
                  this.updateSettings(this.copySettings(this.settings.themeMode, v));
                })
              }
            }.width('100%')

            Row() {
              Column({ space: 2 }) {
                Text('最大同时下载任务数').fontSize(14).fontColor($r('app.color.text_primary'))
                Text('超出上限的任务自动排队等待').fontSize(11).fontColor($r('app.color.text_tertiary'))
              }.layoutWeight(1).alignItems(HorizontalAlign.Start)
              Row({ space: 8 }) {
                Button('-').width(32).height(32).onClick(() => {
                  const v = Math.max(1, this.settings.maxConcurrentTasks - 1);
                  this.updateSettings(this.copySettings(this.settings.themeMode, this.settings.defaultThreads, v));
                })
                Text(`${this.settings.maxConcurrentTasks}`).fontSize(14).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary')).width(24).textAlign(TextAlign.Center)
                Button('+').width(32).height(32).onClick(() => {
                  const v = Math.min(6, this.settings.maxConcurrentTasks + 1);
                  this.updateSettings(this.copySettings(this.settings.themeMode, this.settings.defaultThreads, v));
                })
              }
            }.width('100%')

            Row() {
              Column({ space: 2 }) {
                Text('剪贴板链接自动识别').fontSize(14).fontColor($r('app.color.text_primary'))
                Text('回到前台时自动提示剪贴板中的网盘分享链接').fontSize(11).fontColor($r('app.color.text_tertiary'))
              }.layoutWeight(1).alignItems(HorizontalAlign.Start)
              Toggle({ type: ToggleType.Switch, isOn: this.settings.clipboardAutoDetect })
                .onChange((isOn: boolean) => {
                  this.updateSettings(this.copySettings(this.settings.themeMode, this.settings.defaultThreads, this.settings.maxConcurrentTasks, isOn));
                })
            }.width('100%')
          }
          .width('100%')
          .padding(16)
          .borderRadius(14)
          .backgroundColor($r('app.color.card_bg'))

          // GitHub Mirror & Security Backup
          Column({ space: 10 }) {
            Text('GitHub 加速镜像').fontSize(14).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary')).width('100%')
            Row({ space: 8 }) {
              ForEach(GITHUB_MIRRORS, (m: string) => {
                Button(m.length === 0 ? '直连' : m.replace('https://', '').replace('/', ''))
                  .layoutWeight(1)
                  .height(34)
                  .fontSize(12)
                  .backgroundColor(this.settings.githubMirror === m ? $r('app.color.brand_primary') : $r('app.color.card_bg_elevated'))
                  .fontColor(this.settings.githubMirror === m ? '#FFFFFF' : $r('app.color.text_primary'))
                  .onClick(() => { this.updateSettings(this.copySettings(this.settings.themeMode, this.settings.defaultThreads, this.settings.maxConcurrentTasks, this.settings.clipboardAutoDetect, m)); })
              }, (m: string) => m)
            }.width('100%')

            Divider().color($r('app.color.divider')).margin({ top: 4, bottom: 4 })

            Row() {
              Column({ space: 2 }) {
                Text('账号凭据加密备份与恢复').fontSize(14).fontColor($r('app.color.text_primary'))
                Text('使用 CryptoArchitectureKit AES-256-GCM 加密导出').fontSize(11).fontColor($r('app.color.text_tertiary'))
              }.layoutWeight(1).alignItems(HorizontalAlign.Start)
              Button('打开')
                .height(32)
                .fontSize(12)
                .backgroundColor($r('app.color.brand_primary_soft'))
                .fontColor($r('app.color.brand_primary'))
                .onClick(() => { this.showBackupOverlay = true; })
            }.width('100%')
          }
          .width('100%')
          .padding(16)
          .borderRadius(14)
          .backgroundColor($r('app.color.card_bg'))

          // About Card
          Column({ space: 6 }) {
            Row({ space: 12 }) {
              Image($r('app.media.app_icon')).width(44).height(44).borderRadius(10)
              Column({ space: 2 }) {
                Text('云析 YunX Harmony').fontSize(16).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
                Text('版本 1.3.5 · 适配 HarmonyOS API 26 (Stage 模式)').fontSize(12).fontColor($r('app.color.text_secondary'))
              }.alignItems(HorizontalAlign.Start)
            }.width('100%')
            Text('支持手机、平板与鸿蒙 PC (2in1) 多端自适应布局，集成阿里云盘、夸克、UC、百度、123、115、光鸭、GitHub 等全平台解析与原生分片下载。')
              .fontSize(12)
              .fontColor($r('app.color.text_tertiary'))
              .margin({ top: 4 })
          }
          .width('100%')
          .padding(16)
          .borderRadius(14)
          .backgroundColor($r('app.color.card_bg'))
        }
        .width('100%')
        .padding(16)
      }
      .width('100%')
      .height('100%')

      if (this.showBackupOverlay) {
        Column() {
          Column({ space: 12 }) {
            Row() {
              Text('AES-256-GCM 凭据加密备份').fontSize(16).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary')).layoutWeight(1)
              Text('关闭').fontSize(14).fontColor($r('app.color.text_secondary')).onClick(() => { this.showBackupOverlay = false; })
            }.width('100%')
            TextInput({ placeholder: '输入加密/解密密码（至少 4 位）', text: this.backupPassword })
              .type(InputType.Password)
              .height(40)
              .backgroundColor($r('app.color.card_bg_elevated'))
              .onChange((v: string) => { this.backupPassword = v; })
            Button(this.backupBusy ? '处理中…' : '加密导出到剪贴板')
              .width('100%')
              .height(40)
              .backgroundColor($r('app.color.brand_primary'))
              .fontColor('#FFFFFF')
              .enabled(!this.backupBusy)
              .onClick(() => { this.exportBackup(); })
            TextArea({ placeholder: '恢复时粘贴加密备份 JSON 到此处', text: this.backupCipherInput })
              .height(84)
              .fontSize(12)
              .backgroundColor($r('app.color.card_bg_elevated'))
              .onChange((v: string) => { this.backupCipherInput = v; })
            Button(this.backupBusy ? '恢复中…' : '解密并导入账号')
              .width('100%')
              .height(40)
              .backgroundColor($r('app.color.brand_primary_soft'))
              .fontColor($r('app.color.brand_primary'))
              .enabled(!this.backupBusy)
              .onClick(() => { this.importBackup(); })
          }
          .width('92%')
          .constraintSize({ maxWidth: 460 })
          .padding(16)
          .borderRadius(16)
          .backgroundColor($r('app.color.card_bg'))
        }
        .width('100%')
        .height('100%')
        .backgroundColor('#80000000')
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  themeBtn(label: string, mode: ThemeMode) {
    Button(label)
      .layoutWeight(1)
      .height(36)
      .fontSize(13)
      .backgroundColor(this.settings.themeMode === mode ? $r('app.color.brand_primary') : $r('app.color.card_bg_elevated'))
      .fontColor(this.settings.themeMode === mode ? '#FFFFFF' : $r('app.color.text_primary'))
      .onClick(() => {
        ThemeManager.apply(mode);
        this.updateSettings(this.copySettings(mode));
      })
  }
}
