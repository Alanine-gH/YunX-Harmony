import { promptAction } from '@kit.ArkUI';
import {
  APP_STORAGE_BOTTOM_AVOID_VP,
  APP_STORAGE_BREAKPOINT,
  APP_STORAGE_TOP_AVOID_VP,
  BreakpointSystem,
  BreakpointType
} from '../common/BreakpointSystem';
import { APP_STORAGE_ACCENT_HEX } from '../common/ThemeManager';
import {
  APP_STORAGE_ACTIVE_TAB,
  APP_STORAGE_PENDING_AUTH_JSON,
  APP_STORAGE_PENDING_LINK,
  APP_STORAGE_PENDING_TAB,
  HarmonyFeatureService
} from '../common/HarmonyFeatureService';
import { ClipboardHelper } from '../common/ClipboardHelper';
import { StorageService } from '../data/StorageService';
import { DownloadEngine, DownloadListener } from '../download/DownloadEngine';
import { CloudServiceRegistry } from '../protocol/CloudServiceRegistry';
import { ShareLinkParser } from '../protocol/parser/ShareLinkParser';
import { LinkInputRouter } from '../protocol/parser/LinkInputRouter';
import { DownloadStatus, DownloadTaskRecord, InputTarget, SharePlatform, getPlatformName } from '../model/ShareModels';
import { ResolveTab } from '../components/ResolveTab';
import { DriveTab } from '../components/DriveTab';
import { DownloadTab } from '../components/DownloadTab';
import { SettingsTab } from '../components/SettingsTab';

interface NavTabItem {
  index: number;
  label: string;
  topTitle: string;
  icon: string;
}

const NAV_TABS: NavTabItem[] = [
  { index: 0, label: '解析', topTitle: '云析 · 解析', icon: '🔗' },
  { index: 1, label: '账号', topTitle: '云析 · 网盘账号', icon: '☁️' },
  { index: 2, label: '下载', topTitle: '云析 · 下载管理', icon: '⬇️' },
  { index: 3, label: '设置', topTitle: '云析 · 设置', icon: '⚙️' }
];

@Entry
@Component
struct Index {
  @StorageProp(APP_STORAGE_BREAKPOINT) breakpoint: BreakpointType = 'sm';
  @StorageProp(APP_STORAGE_TOP_AVOID_VP) topAvoidVp: number = 0;
  @StorageProp(APP_STORAGE_BOTTOM_AVOID_VP) bottomAvoidVp: number = 0;
  @StorageProp(APP_STORAGE_ACCENT_HEX) accentHex: string = '#2563EB';
  @StorageLink(APP_STORAGE_PENDING_LINK) @Watch('onIncomingLink') incomingLink: string = '';
  @StorageLink(APP_STORAGE_PENDING_TAB) @Watch('onIncomingTab') incomingTab: number = -1;
  @StorageLink(APP_STORAGE_PENDING_AUTH_JSON) @Watch('onIncomingAuth') incomingAuthJson: string = '';

  @State currentTab: number = 0;
  @State activeDownloadCount: number = 0;
  @State driveRefreshTick: number = 0;
  @State pendingResolveLink: string = '';
  @State resolveOverlayTrigger: string = '';
  @State driveSortTrigger: number = 0;
  @State driveHideUnlogged: boolean = false;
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
    this.driveHideUnlogged = StorageService.getInstance().getSettings().hideUnloggedDrives;
    this.onIncomingTab();
    this.onIncomingLink();
    this.onIncomingAuth();
  }

  aboutToDisappear(): void {
    DownloadEngine.getInstance().unsubscribe(this.dlListener);
  }

  onPageShow(): void {
    this.driveRefreshTick++;
    this.driveHideUnlogged = StorageService.getInstance().getSettings().hideUnloggedDrives;
    this.checkClipboard();
  }

  private selectTab(tabIndex: number): void {
    this.currentTab = tabIndex;
    AppStorage.setOrCreate<number>(APP_STORAGE_ACTIVE_TAB, tabIndex);
    HarmonyFeatureService.getInstance().triggerHaptic('light');
  }

  onIncomingTab(): void {
    if (this.incomingTab >= 0 && this.incomingTab <= 3) {
      const target = this.incomingTab;
      this.incomingTab = -1;
      this.selectTab(target);
    }
  }

  onIncomingLink(): void {
    const raw = this.incomingLink.trim();
    if (raw.length === 0) {
      return;
    }
    this.incomingLink = '';
    if (raw === '__CLIPBOARD__') {
      this.resolveFromClipboardShortcut();
      return;
    }
    this.pendingResolveLink = raw;
    this.selectTab(0);
  }

  private async resolveFromClipboardShortcut(): Promise<void> {
    const clip = await ClipboardHelper.readText();
    if (clip.trim().length > 0) {
      this.pendingResolveLink = clip.trim();
      this.selectTab(0);
    } else {
      this.toast('剪贴板为空，请先复制分享链接');
    }
  }

  onIncomingAuth(): void {
    const raw = this.incomingAuthJson.trim();
    if (raw.length === 0) {
      return;
    }
    this.incomingAuthJson = '';
    this.handleAuthCallbackPayload(raw);
  }

  private async handleAuthCallbackPayload(rawJson: string): Promise<void> {
    try {
      const obj = JSON.parse(rawJson) as Record<string, string>;
      const platform = obj['platform'] as SharePlatform;
      const cred = obj['credential'] ?? '';
      if (cred.length > 0) {
        const acc = await CloudServiceRegistry.getInstance().loginWithCredential(platform, cred);
        HarmonyFeatureService.getInstance().triggerHaptic('success');
        this.driveRefreshTick++;
        this.toast(`便携登录成功：${getPlatformName(platform)} · ${acc.nickname}`);
      }
    } catch (e) {
      this.toast((e as Error).message || '便携登录回调校验失败');
    }
  }

  private toast(msg: string): void {
    try {
      promptAction.showToast({ message: msg, duration: 2200 });
    } catch {
      // ignore
    }
  }

  private async checkClipboard(): Promise<void> {
    if (!StorageService.getInstance().getSettings().clipboardAutoDetect) {
      return;
    }
    const clip = await ClipboardHelper.readText();
    const trimmed = clip.trim();
    if (trimmed.length === 0 || trimmed === this.lastClipChecked) {
      return;
    }
    this.lastClipChecked = trimmed;
    const linkMap = StorageService.getInstance().getSettings().linkOpenMap;
    const parsed = ShareLinkParser.parse(trimmed);
    if (parsed !== null) {
      if (linkMap[parsed.platform] === false) {
        return;
      }
      this.detectedClipText = trimmed;
      this.detectedClipLabel = `检测到 ${getPlatformName(parsed.platform)} 分享链接`;
      return;
    }
    if (LinkInputRouter.targetOf(trimmed) === InputTarget.VIDEO && linkMap['video'] !== false) {
      this.detectedClipText = trimmed;
      this.detectedClipLabel = '检测到视频 / 图文作品链接';
    }
  }

  private toggleHideUnlogged(): void {
    const st = StorageService.getInstance();
    const cur = st.getSettings();
    cur.hideUnloggedDrives = !cur.hideUnloggedDrives;
    this.driveHideUnlogged = cur.hideUnloggedDrives;
    st.saveSettings(cur);
    this.driveRefreshTick++;
    this.toast(this.driveHideUnlogged ? '已隐藏未登录网盘' : '已显示全部网盘');
  }

  build() {
    if (BreakpointSystem.isWideLayout(this.breakpoint)) {
      Row() {
        this.buildNavigationRail()
        Column() {
          this.buildTopAppBar()
          this.buildClipboardBanner()
          this.buildMainContent()
        }
        .layoutWeight(1)
        .height('100%')
        .padding({ top: Math.max(8, this.topAvoidVp) })
      }
      .width('100%')
      .height('100%')
      .backgroundColor($r('app.color.page_bg'))
    } else {
      Column() {
        this.buildTopAppBar()
        this.buildClipboardBanner()
        this.buildMainContent()
        this.buildBottomNavigationBar()
      }
      .width('100%')
      .height('100%')
      .padding({ top: Math.max(8, this.topAvoidVp) })
      .backgroundColor($r('app.color.page_bg'))
    }
  }

  // Android CYQawa/YunX MediumFlexibleTopAppBar equivalent
  @Builder
  buildTopAppBar() {
    Row({ space: 8 }) {
      Text(NAV_TABS[this.currentTab].topTitle)
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary'))
        .layoutWeight(1)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })

      if (this.currentTab === 0) {
        Button('🕘 历史')
          .height(32)
          .fontSize(12)
          .backgroundColor($r('app.color.card_bg'))
          .fontColor($r('app.color.text_primary'))
          .borderRadius(16)
          .onClick(() => { this.resolveOverlayTrigger = `history_${Date.now()}`; })
        Button('⭐ 书签')
          .height(32)
          .fontSize(12)
          .backgroundColor($r('app.color.card_bg'))
          .fontColor($r('app.color.text_primary'))
          .borderRadius(16)
          .onClick(() => { this.resolveOverlayTrigger = `bookmark_${Date.now()}`; })
      } else if (this.currentTab === 1) {
        Button('排序')
          .height(32)
          .fontSize(12)
          .backgroundColor($r('app.color.card_bg'))
          .fontColor($r('app.color.text_primary'))
          .borderRadius(16)
          .onClick(() => { this.driveSortTrigger++; })
        Button(this.driveHideUnlogged ? '显示全部' : '仅看已登录')
          .height(32)
          .fontSize(12)
          .backgroundColor(this.driveHideUnlogged ? this.accentHex : $r('app.color.card_bg'))
          .fontColor(this.driveHideUnlogged ? '#FFFFFF' : $r('app.color.text_primary'))
          .borderRadius(16)
          .onClick(() => { this.toggleHideUnlogged(); })
        Button('刷新')
          .height(32)
          .fontSize(12)
          .backgroundColor($r('app.color.card_bg'))
          .fontColor(this.accentHex)
          .borderRadius(16)
          .onClick(() => { this.driveRefreshTick++; })
      } else if (this.currentTab === 2 && this.activeDownloadCount > 0) {
        Text(`${this.activeDownloadCount} 任务进行中`)
          .fontSize(12)
          .fontColor(this.accentHex)
          .padding({ left: 10, right: 10, top: 5, bottom: 5 })
          .borderRadius(14)
          .backgroundColor($r('app.color.brand_primary_soft'))
      } else if (this.currentTab === 3) {
        Text('API 26')
          .fontSize(11)
          .fontColor(this.accentHex)
          .padding({ left: 8, right: 8, top: 4, bottom: 4 })
          .borderRadius(10)
          .backgroundColor($r('app.color.brand_primary_soft'))
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 8, bottom: 6 })
  }

  @Builder
  buildClipboardBanner() {
    if (this.detectedClipText.length > 0) {
      Row({ space: 8 }) {
        Text(this.detectedClipLabel)
          .fontSize(12)
          .fontColor(this.accentHex)
          .fontWeight(FontWeight.Medium)
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Button('立即解析')
          .height(28)
          .fontSize(12)
          .backgroundColor(this.accentHex)
          .fontColor('#FFFFFF')
          .borderRadius(14)
          .onClick(() => {
            this.pendingResolveLink = this.detectedClipText;
            this.detectedClipText = '';
            this.selectTab(0);
          })
        Button('忽略')
          .height(28)
          .fontSize(12)
          .backgroundColor($r('app.color.card_bg'))
          .fontColor($r('app.color.text_secondary'))
          .borderRadius(14)
          .onClick(() => { this.detectedClipText = ''; })
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 8, bottom: 8 })
      .backgroundColor($r('app.color.brand_primary_soft'))
    }
  }

  @Builder
  buildMainContent() {
    Column() {
      Column() {
        if (this.currentTab === 0) {
          ResolveTab({
            pendingLink: this.pendingResolveLink,
            overlayTrigger: this.resolveOverlayTrigger,
            onJumpToDownloads: () => { this.selectTab(2); },
            onJumpToDrives: () => { this.selectTab(1); },
            onExternalLinkConsumed: () => { this.pendingResolveLink = ''; }
          })
        } else if (this.currentTab === 1) {
          DriveTab({ refreshTick: this.driveRefreshTick, hideUnlogged: this.driveHideUnlogged, sortTrigger: this.driveSortTrigger })
        } else if (this.currentTab === 2) {
          DownloadTab()
        } else {
          SettingsTab()
        }
      }
      .width('100%')
      .constraintSize({ maxWidth: BreakpointSystem.getContentMaxWidth(this.breakpoint) })
      .height('100%')
    }
    .layoutWeight(1)
    .width('100%')
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  buildBottomNavigationBar() {
    Row() {
      ForEach(NAV_TABS, (tab: NavTabItem) => {
        Column({ space: 3 }) {
          Stack({ alignContent: Alignment.TopEnd }) {
            Row() {
              Text(tab.icon).fontSize(18)
            }
            .width(56)
            .height(30)
            .borderRadius(15)
            .justifyContent(FlexAlign.Center)
            .backgroundColor(this.currentTab === tab.index ? $r('app.color.brand_primary_soft') : Color.Transparent)

            if (tab.index === 2 && this.activeDownloadCount > 0) {
              Text(`${this.activeDownloadCount}`)
                .fontSize(9)
                .fontColor('#FFFFFF')
                .backgroundColor(this.accentHex)
                .padding({ left: 5, right: 5, top: 1, bottom: 1 })
                .borderRadius(8)
            }
          }
          Text(tab.label)
            .fontSize(11)
            .fontWeight(this.currentTab === tab.index ? FontWeight.Bold : FontWeight.Normal)
            .fontColor(this.currentTab === tab.index ? this.accentHex : $r('app.color.text_secondary'))
        }
        .layoutWeight(1)
        .height(58)
        .justifyContent(FlexAlign.Center)
        .onClick(() => { this.selectTab(tab.index); })
      }, (tab: NavTabItem) => `nav_${tab.index}`)
    }
    .width('100%')
    .padding({ top: 4, bottom: Math.max(8, this.bottomAvoidVp) })
    .backgroundColor($r('app.color.card_bg'))
    .border({ width: { top: 0.5 }, color: $r('app.color.divider') })
  }

  @Builder
  buildNavigationRail() {
    Column({ space: 10 }) {
      Column({ space: 4 }) {
        Image($r('app.media.app_icon'))
          .width(40)
          .height(40)
          .borderRadius(10)
        Text('云析')
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
      }
      .padding({ top: Math.max(16, this.topAvoidVp), bottom: 12 })

      ForEach(NAV_TABS, (tab: NavTabItem) => {
        Column({ space: 4 }) {
          Text(tab.icon).fontSize(20)
          Text(tab.label)
            .fontSize(12)
            .fontWeight(this.currentTab === tab.index ? FontWeight.Medium : FontWeight.Normal)
            .fontColor(this.currentTab === tab.index ? this.accentHex : $r('app.color.text_secondary'))
        }
        .width(68)
        .height(58)
        .borderRadius(16)
        .justifyContent(FlexAlign.Center)
        .backgroundColor(this.currentTab === tab.index ? $r('app.color.brand_primary_soft') : Color.Transparent)
        .onClick(() => { this.selectTab(tab.index); })
      }, (tab: NavTabItem) => `rail_${tab.index}`)

      Blank()
      Text('API 26')
        .fontSize(10)
        .fontColor($r('app.color.text_tertiary'))
        .padding({ bottom: 16 })
    }
    .width(88)
    .height('100%')
    .backgroundColor($r('app.color.card_bg'))
    .border({ width: { right: 0.5 }, color: $r('app.color.divider') })
  }
}
