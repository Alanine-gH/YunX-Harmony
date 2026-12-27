import { promptAction, router } from '@kit.ArkUI';
import { BreakpointSystem, BreakpointType, APP_STORAGE_BREAKPOINT } from '../common/BreakpointSystem';
import { ClipboardHelper } from '../common/ClipboardHelper';
import { FormatUtils } from '../common/FormatUtils';
import { StorageService } from '../data/StorageService';
import { AppQuickLoginHelper, InstalledAppStatus } from '../protocol/AppQuickLoginHelper';
import { CloudServiceRegistry } from '../protocol/CloudServiceRegistry';
import {
  AccountRecord,
  CLOUD_PLATFORMS,
  PlatformMeta,
  QuotaInfo,
  SharePlatform,
  getPlatformName
} from '../model/ShareModels';
import { PlatformAvatar } from './PlatformAvatar';

@Component
export struct DriveTab {
  @StorageProp(APP_STORAGE_BREAKPOINT) breakpoint: BreakpointType = 'sm';
  @Prop @Watch('onRefreshTrigger') refreshTick: number = 0;
  @Prop hideUnlogged: boolean = false;

  @State accountsMap: Map<SharePlatform, AccountRecord[]> = new Map<SharePlatform, AccountRecord[]>();
  @State installedApps: Map<SharePlatform, InstalledAppStatus> = new Map<SharePlatform, InstalledAppStatus>();
  @State quotaMap: Map<SharePlatform, QuotaInfo> = new Map<SharePlatform, QuotaInfo>();
  @State loadingQuotas: boolean = false;
  @State managingPlatform: SharePlatform | null = null;
  @State remarkInput: string = '';
  @State editingRemarkId: string = '';

  aboutToAppear(): void {
    this.reloadAll(true);
  }

  onRefreshTrigger(): void {
    this.reloadAll(true);
  }

  private reloadAll(fetchQuotas: boolean): void {
    const st = StorageService.getInstance();
    const nextAcc = new Map<SharePlatform, AccountRecord[]>();
    for (let i = 0; i < CLOUD_PLATFORMS.length; i++) {
      const p = CLOUD_PLATFORMS[i].platform;
      nextAcc.set(p, st.getAccountsByPlatform(p));
    }
    this.accountsMap = nextAcc;
    this.installedApps = AppQuickLoginHelper.detectAllInstalledApps();
    if (fetchQuotas) {
      this.loadQuotas();
    }
  }

  private async loadQuotas(): Promise<void> {
    this.loadingQuotas = true;
    const registry = CloudServiceRegistry.getInstance();
    const nextQuota = new Map<SharePlatform, QuotaInfo>();
    const tasks: Promise<void>[] = [];
    for (let i = 0; i < CLOUD_PLATFORMS.length; i++) {
      const p = CLOUD_PLATFORMS[i].platform;
      const accs = this.accountsMap.get(p) ?? [];
      if (accs.length > 0) {
        tasks.push(
          registry.fetchQuota(p).then((q: QuotaInfo | null) => {
            if (q !== null) {
              nextQuota.set(p, q);
            }
          }).catch(() => {})
        );
      }
    }
    await Promise.all(tasks);
    this.quotaMap = nextQuota;
    this.loadingQuotas = false;
  }

  private visiblePlatforms(): PlatformMeta[] {
    if (!this.hideUnlogged) {
      return CLOUD_PLATFORMS;
    }
    const filtered = CLOUD_PLATFORMS.filter((m: PlatformMeta) => (this.accountsMap.get(m.platform)?.length ?? 0) > 0);
    return filtered.length > 0 ? filtered : CLOUD_PLATFORMS;
  }

  private primaryOf(platform: SharePlatform): AccountRecord | null {
    const list = this.accountsMap.get(platform) ?? [];
    return list.length > 0 ? list[0] : null;
  }

  private totalQuotaSummary(): string {
    let used = 0;
    let total = 0;
    let count = 0;
    this.quotaMap.forEach((q: QuotaInfo) => {
      used += q.used;
      total += q.total;
      count++;
    });
    if (count === 0) {
      return '登录任意网盘后即可自动汇总空间容量';
    }
    return `已汇总 ${count} 个网盘：已用 ${FormatUtils.formatBytes(used)} / 总计 ${FormatUtils.formatBytes(total)}`;
  }

  private openLogin(platform: SharePlatform): void {
    router.pushUrl({
      url: 'pages/WebLoginPage',
      params: { platform: platform }
    });
  }

  private openCloudDrive(meta: PlatformMeta): void {
    if (!meta.supportsPersonalDrive) {
      this.managingPlatform = meta.platform;
      return;
    }
    router.pushUrl({
      url: 'pages/CloudDrivePage',
      params: { platform: meta.platform }
    });
  }

  private toast(msg: string): void {
    try {
      promptAction.showToast({ message: msg, duration: 2000 });
    } catch {
      // ignore
    }
  }

  build() {
    Stack() {
      Scroll() {
        Column({ space: 14 }) {
          Row() {
            Column({ space: 3 }) {
              Text('网盘管理')
                .fontSize(26)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.text_primary'))
              Text(this.totalQuotaSummary())
                .fontSize(12)
                .fontColor($r('app.color.text_secondary'))
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            Button(this.loadingQuotas ? '刷新中…' : '刷新容量')
              .height(34)
              .fontSize(12)
              .backgroundColor($r('app.color.card_bg'))
              .fontColor($r('app.color.brand_primary'))
              .borderRadius(10)
              .onClick(() => { this.reloadAll(true); })
          }
          .width('100%')

          GridRow({ columns: BreakpointSystem.getDriveGridColumns(this.breakpoint), gutter: 12 }) {
            ForEach(this.visiblePlatforms(), (meta: PlatformMeta) => {
              GridCol() {
                this.buildDriveCard(meta)
              }
            }, (meta: PlatformMeta) => meta.platform)
          }
          .width('100%')
        }
        .width('100%')
        .padding(16)
      }
      .width('100%')
      .height('100%')

      if (this.managingPlatform !== null) {
        this.buildAccountManageOverlay(this.managingPlatform)
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  buildDriveCard(meta: PlatformMeta) {
    Column({ space: 10 }) {
      Row({ space: 12 }) {
        PlatformAvatar({ platform: meta.platform, avatarSize: 42 })
        Column({ space: 2 }) {
          Row({ space: 6 }) {
            Text(meta.name)
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
            if ((this.accountsMap.get(meta.platform)?.length ?? 0) > 1) {
              Text(`${this.accountsMap.get(meta.platform)!.length} 账号`)
                .fontSize(10)
                .fontColor($r('app.color.brand_primary'))
                .backgroundColor($r('app.color.brand_primary_soft'))
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .borderRadius(6)
            }
            if (this.primaryOf(meta.platform) === null && (this.installedApps.get(meta.platform)?.installed ?? false)) {
              Text('已装App·快登')
                .fontSize(10)
                .fontColor($r('app.color.status_success'))
                .backgroundColor('#1A059669')
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .borderRadius(6)
            }
          }
          Text(this.primaryOf(meta.platform) !== null
            ? FormatUtils.maskAccountText(this.primaryOf(meta.platform)!.nickname)
            : '点击登录，支持解析与云盘管理')
            .fontSize(12)
            .fontColor(this.primaryOf(meta.platform) !== null ? $r('app.color.status_success') : $r('app.color.text_tertiary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        if (this.primaryOf(meta.platform) !== null) {
          Button('管理')
            .height(30)
            .fontSize(12)
            .backgroundColor($r('app.color.card_bg_elevated'))
            .fontColor($r('app.color.text_secondary'))
            .borderRadius(8)
            .onClick(() => { this.managingPlatform = meta.platform; })
        } else {
          Button('登录')
            .height(30)
            .fontSize(12)
            .backgroundColor($r('app.color.brand_primary_soft'))
            .fontColor($r('app.color.brand_primary'))
            .borderRadius(8)
            .onClick(() => { this.openLogin(meta.platform); })
        }
      }
      .width('100%')

      if (this.quotaMap.get(meta.platform) !== undefined) {
        Column({ space: 4 }) {
          Progress({
            value: this.quotaMap.get(meta.platform)!.used,
            total: Math.max(1, this.quotaMap.get(meta.platform)!.total),
            type: ProgressType.Linear
          })
            .width('100%')
            .color($r('app.color.brand_primary'))
          Text(`${FormatUtils.formatBytes(this.quotaMap.get(meta.platform)!.used)} / ${FormatUtils.formatBytes(this.quotaMap.get(meta.platform)!.total)}`)
            .fontSize(11)
            .fontColor($r('app.color.text_tertiary'))
            .width('100%')
            .textAlign(TextAlign.End)
        }
        .width('100%')
      }
    }
    .width('100%')
    .padding(14)
    .borderRadius(14)
    .backgroundColor($r('app.color.card_bg'))
    .onClick(() => {
      if (this.primaryOf(meta.platform) !== null) {
        this.openCloudDrive(meta);
      } else {
        this.openLogin(meta.platform);
      }
    })
  }

  @Builder
  buildAccountManageOverlay(platform: SharePlatform) {
    Column() {
      Column({ space: 12 }) {
        Row() {
          Text(`${getPlatformName(platform)} · 多账号管理`)
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
            .layoutWeight(1)
          Text('关闭')
            .fontSize(14)
            .fontColor($r('app.color.text_secondary'))
            .onClick(() => {
              this.managingPlatform = null;
              this.editingRemarkId = '';
            })
        }
        .width('100%')

        List({ space: 8 }) {
          ForEach(this.accountsMap.get(platform) ?? [], (acc: AccountRecord) => {
            ListItem() {
              Column({ space: 8 }) {
                Row({ space: 8 }) {
                  Column({ space: 2 }) {
                    Row({ space: 6 }) {
                      Text(acc.remark.length > 0 ? `${acc.nickname} (${acc.remark})` : acc.nickname)
                        .fontSize(14)
                        .fontWeight(FontWeight.Medium)
                        .fontColor($r('app.color.text_primary'))
                      if (acc.isPrimary) {
                        Text('主账号')
                          .fontSize(10)
                          .fontColor('#FFFFFF')
                          .backgroundColor($r('app.color.brand_primary'))
                          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                          .borderRadius(6)
                      }
                    }
                    Text(`更新于 ${FormatUtils.formatTimestamp(acc.updatedAt)}`)
                      .fontSize(11)
                      .fontColor($r('app.color.text_tertiary'))
                  }
                  .layoutWeight(1)
                  .alignItems(HorizontalAlign.Start)
                }
                Row({ space: 8 }) {
                  if (!acc.isPrimary) {
                    Button('设为主账号')
                      .height(28)
                      .fontSize(11)
                      .backgroundColor($r('app.color.brand_primary_soft'))
                      .fontColor($r('app.color.brand_primary'))
                      .onClick(() => {
                        StorageService.getInstance().setPrimaryAccount(platform, acc.id);
                        this.reloadAll(true);
                        this.toast('已切换主账号');
                      })
                  }
                  Button('复制凭据')
                    .height(28)
                    .fontSize(11)
                    .backgroundColor($r('app.color.card_bg'))
                    .fontColor($r('app.color.text_primary'))
                    .onClick(() => {
                      ClipboardHelper.copyText(acc.refreshToken.length > 0 ? acc.refreshToken : acc.credential);
                      this.toast('凭据已复制到剪贴板');
                    })
                  Button('备注')
                    .height(28)
                    .fontSize(11)
                    .backgroundColor($r('app.color.card_bg'))
                    .fontColor($r('app.color.text_primary'))
                    .onClick(() => {
                      this.editingRemarkId = acc.id;
                      this.remarkInput = acc.remark;
                    })
                  Button('退出')
                    .height(28)
                    .fontSize(11)
                    .backgroundColor('#20DC2626')
                    .fontColor($r('app.color.status_danger'))
                    .onClick(() => {
                      StorageService.getInstance().removeAccount(acc.id);
                      this.reloadAll(true);
                      this.toast('已移除账号');
                    })
                }
                if (this.editingRemarkId === acc.id) {
                  Row({ space: 8 }) {
                    TextInput({ placeholder: '输入账号备注', text: this.remarkInput })
                      .layoutWeight(1)
                      .height(34)
                      .fontSize(12)
                      .onChange((v: string) => { this.remarkInput = v; })
                    Button('保存')
                      .height(34)
                      .fontSize(12)
                      .onClick(() => {
                        StorageService.getInstance().renameAccountRemark(acc.id, this.remarkInput);
                        this.editingRemarkId = '';
                        this.reloadAll(false);
                      })
                  }
                }
              }
              .width('100%')
              .padding(12)
              .borderRadius(12)
              .backgroundColor($r('app.color.card_bg_elevated'))
            }
          }, (acc: AccountRecord) => acc.id)
        }
        .constraintSize({ maxHeight: 280 })
        .width('100%')

        Button('+ 添加另一个账号')
          .width('100%')
          .height(40)
          .backgroundColor($r('app.color.brand_primary'))
          .fontColor('#FFFFFF')
          .borderRadius(10)
          .onClick(() => {
            const target = platform;
            this.managingPlatform = null;
            this.openLogin(target);
          })
      }
      .width('92%')
      .constraintSize({ maxWidth: 480 })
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
