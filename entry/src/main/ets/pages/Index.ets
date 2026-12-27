import {
  APP_STORAGE_BOTTOM_AVOID_VP,
  APP_STORAGE_BREAKPOINT,
  APP_STORAGE_TOP_AVOID_VP,
  BreakpointSystem,
  BreakpointType
} from '../common/BreakpointSystem';
import { ClipboardHelper } from '../common/ClipboardHelper';
import { StorageService } from '../data/StorageService';
import { DownloadEngine, DownloadListener } from '../download/DownloadEngine';
import { ShareLinkParser } from '../protocol/parser/ShareLinkParser';
import { DownloadStatus, DownloadTaskRecord, getPlatformName } from '../model/ShareModels';
import { ResolveTab } from '../components/ResolveTab';
import { DriveTab } from '../components/DriveTab';
import { DownloadTab } from '../components/DownloadTab';
import { SettingsTab } from '../components/SettingsTab';

interface NavTabItem {
  index: number;
  label: string;
  icon: string;
}

const NAV_TABS: NavTabItem[] = [
  { index: 0, label: '解析', icon: '🔗' },
  { index: 1, label: '网盘', icon: '☁️' },
  { index: 2, label: '下载', icon: '⬇️' },
  { index: 3, label: '设置', icon: '⚙️' }
];

@Entry
@Component
struct Index {
  @StorageProp(APP_STORAGE_BREAKPOINT) breakpoint: BreakpointType = 'sm';
  @StorageProp(APP_STORAGE_TOP_AVOID_VP) topAvoidVp: number = 0;
  @StorageProp(APP_STORAGE_BOTTOM_AVOID_VP) bottomAvoidVp: number = 0;

  @State currentTab: number = 0;
  @State activeDownloadCount: number = 0;
  @State driveRefreshTick: number = 0;
  @State pendingResolveLink: string = '';
  @State detectedClipText: string = '';
  @State detectedClipLabel: string = '';
  private lastClipChecked: string = '';

  private dlListener: DownloadListener = (tasks: DownloadTaskRecord[]) => {
    let active = 0;
    for (let i = 0; i < tasks.length; i++) {
      if (tasks[i].status === DownloadStatus.DOWNLOADING || tasks[i].status === DownloadStatus.PENDING) {
        active++;
      }
    }
    this.activeDownloadCount = active;
  };

  aboutToAppear(): void {
    DownloadEngine.getInstance().subscribe(this.dlListener);
  }

  aboutToDisappear(): void {
    DownloadEngine.getInstance().unsubscribe(this.dlListener);
  }

  onPageShow(): void {
    this.driveRefreshTick++;
    this.checkClipboard();
  }

  private async checkClipboard(): Promise<void> {
    if (!StorageService.getInstance().getSettings().clipboardAutoDetect) {
      return;
    }
    const clip = (await ClipboardHelper.readText()).trim();
    if (clip.length === 0 || clip === this.lastClipChecked) {
      return;
    }
    const parsed = ShareLinkParser.parse(clip);
    if (parsed !== null) {
      this.lastClipChecked = clip;
      this.detectedClipText = clip;
      this.detectedClipLabel = `检测到 ${getPlatformName(parsed.platform)} 分享链接`;
    }
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      if (BreakpointSystem.isWideLayout(this.breakpoint)) {
        // Tablet / HarmonyOS PC (2in1): Left Navigation Rail + Content
        Row() {
          Column({ space: 8 }) {
            Row({ space: 8 }) {
              Image($r('app.media.app_icon')).width(30).height(30).borderRadius(8)
              Text('云析').fontSize(18).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
            }
            .width('100%')
            .padding({ left: 14, right: 14, top: Math.max(20, this.topAvoidVp), bottom: 16 })

            ForEach(NAV_TABS, (item: NavTabItem) => {
              Row({ space: 10 }) {
                Text(item.icon).fontSize(16)
                Text(item.label)
                  .fontSize(14)
                  .fontWeight(this.currentTab === item.index ? FontWeight.Bold : FontWeight.Normal)
                  .fontColor(this.currentTab === item.index ? $r('app.color.brand_primary') : $r('app.color.text_secondary'))
                  .layoutWeight(1)
                if (item.index === 2 && this.activeDownloadCount > 0) {
                  Text(`${this.activeDownloadCount}`)
                    .fontSize(11)
                    .fontColor('#FFFFFF')
                    .backgroundColor($r('app.color.brand_primary'))
                    .padding({ left: 6, right: 6, top: 1, bottom: 1 })
                    .borderRadius(10)
                }
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 11, bottom: 11 })
              .borderRadius(12)
              .backgroundColor(this.currentTab === item.index ? $r('app.color.brand_primary_soft') : Color.Transparent)
              .onClick(() => { this.currentTab = item.index; })
            }, (item: NavTabItem) => `${item.index}`)
          }
          .width(188)
          .height('100%')
          .padding({ left: 10, right: 10 })
          .backgroundColor($r('app.color.card_bg'))

          Column() {
            this.buildActiveTabContent()
          }
          .layoutWeight(1)
          .height('100%')
          .padding({ top: this.topAvoidVp })
          .alignItems(HorizontalAlign.Center)
        }
        .width('100%')
        .height('100%')
      } else {
        // Phone layout: Content + Bottom Navigation Bar
        Column() {
          Column() {
            this.buildActiveTabContent()
          }
          .layoutWeight(1)
          .width('100%')
          .padding({ top: this.topAvoidVp })

          Row() {
            ForEach(NAV_TABS, (item: NavTabItem) => {
              Column({ space: 3 }) {
                Text(item.icon).fontSize(18)
                Row({ space: 3 }) {
                  Text(item.label)
                    .fontSize(11)
                    .fontWeight(this.currentTab === item.index ? FontWeight.Bold : FontWeight.Normal)
                    .fontColor(this.currentTab === item.index ? $r('app.color.brand_primary') : $r('app.color.text_secondary'))
                  if (item.index === 2 && this.activeDownloadCount > 0) {
                    Text(`${this.activeDownloadCount}`)
                      .fontSize(9)
                      .fontColor('#FFFFFF')
                      .backgroundColor($r('app.color.brand_primary'))
                      .padding({ left: 4, right: 4 })
                      .borderRadius(8)
                  }
                }
              }
              .layoutWeight(1)
              .padding({ top: 8, bottom: Math.max(10, this.bottomAvoidVp) })
              .onClick(() => { this.currentTab = item.index; })
            }, (item: NavTabItem) => `m_${item.index}`)
          }
          .width('100%')
          .backgroundColor($r('app.color.card_bg'))
          .border({ width: { top: 0.5 }, color: $r('app.color.divider') })
        }
        .width('100%')
        .height('100%')
      }

      // Clipboard link floating banner
      if (this.detectedClipText.length > 0) {
        Row({ space: 10 }) {
          Column({ space: 2 }) {
            Text(this.detectedClipLabel).fontSize(13).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
            Text(this.detectedClipText).fontSize(11).fontColor($r('app.color.text_tertiary')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)
          Button('忽略').height(30).fontSize(11).backgroundColor($r('app.color.card_bg_elevated')).fontColor($r('app.color.text_secondary')).onClick(() => { this.detectedClipText = ''; })
          Button('解析').height(30).fontSize(11).backgroundColor($r('app.color.brand_primary')).fontColor('#FFFFFF').onClick(() => {
            const link = this.detectedClipText;
            this.detectedClipText = '';
            this.currentTab = 0;
            this.pendingResolveLink = link;
          })
        }
        .width('92%')
        .constraintSize({ maxWidth: 560 })
        .padding(12)
        .margin({ bottom: BreakpointSystem.isWideLayout(this.breakpoint) ? 20 : 72 })
        .borderRadius(14)
        .backgroundColor($r('app.color.card_bg'))
        .shadow({ radius: 14, color: '#26000000', offsetY: 4 })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_bg'))
  }

  @Builder
  buildActiveTabContent() {
    Column() {
      if (this.currentTab === 0) {
        ResolveTab({
          pendingLink: this.pendingResolveLink,
          onJumpToDownloads: () => { this.currentTab = 2; },
          onJumpToDrives: () => { this.currentTab = 1; },
          onExternalLinkConsumed: () => { this.pendingResolveLink = ''; }
        })
      } else if (this.currentTab === 1) {
        DriveTab({ refreshTick: this.driveRefreshTick })
      } else if (this.currentTab === 2) {
        DownloadTab()
      } else {
        SettingsTab({ onAccountsChanged: () => { this.driveRefreshTick++; } })
      }
    }
    .width('100%')
    .height('100%')
    .constraintSize({ maxWidth: BreakpointSystem.getContentMaxWidth(this.breakpoint) })
  }
}
