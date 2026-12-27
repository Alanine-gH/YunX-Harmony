import { promptAction } from '@kit.ArkUI';
import { uniformTypeDescriptor, unifiedDataChannel } from '@kit.ArkData';
import { APP_STORAGE_ACTIVE_LINK, APP_STORAGE_ACTIVE_PWD, HarmonyFeatureService } from '../common/HarmonyFeatureService';
import { ClipboardHelper } from '../common/ClipboardHelper';
import { FormatUtils } from '../common/FormatUtils';
import { StorageService } from '../data/StorageService';
import { DownloadEngine } from '../download/DownloadEngine';
import { CloudServiceRegistry } from '../protocol/CloudServiceRegistry';
import { platformRootDir } from '../protocol/other/OtherDrivesApi';
import { VideoMediaItem, VideoResolveApi, VideoWorkResult } from '../protocol/video/VideoResolveApi';
import { ShareLinkParser } from '../protocol/parser/ShareLinkParser';
import { LinkInputRouter } from '../protocol/parser/LinkInputRouter';
import {
  BookmarkItem,
  InputTarget,
  LinkHistoryItem,
  ShareFile,
  SharePlatform,
  ShareSession,
  getPlatformMeta,
  getPlatformName
} from '../model/ShareModels';
import { PlatformAvatar } from './PlatformAvatar';

interface CrumbNode {
  fid: string;
  name: string;
}

@Component
export struct ResolveTab {
  @Prop @Watch('onExternalLinkChange') pendingLink: string = '';
  @Prop @Watch('onOverlayTrigger') overlayTrigger: string = '';
  onJumpToDownloads: () => void = () => {};
  onJumpToDrives: () => void = () => {};
  onExternalLinkConsumed: () => void = () => {};

  @State inputLink: string = '';
  @State inputPwd: string = '';
  @State resolving: boolean = false;
  @State operating: boolean = false;
  @State errorMsg: string = '';
  @State session: ShareSession | null = null;
  @State videoWork: VideoWorkResult | null = null;
  @State files: ShareFile[] = [];
  private videoApi: VideoResolveApi = new VideoResolveApi();
  @State crumbs: CrumbNode[] = [];
  @State filterKeyword: string = '';
  @State multiSelect: boolean = false;
  @State selectedFids: string[] = [];
  @State idleTab: number = 0;
  @State historyList: LinkHistoryItem[] = [];
  @State bookmarkList: BookmarkItem[] = [];
  @State isBookmarked: boolean = false;

  // Save to cloud modal state
  @State showSaveSheet: boolean = false;
  @State saveTargets: ShareFile[] = [];
  @State saveDirs: ShareFile[] = [];
  @State saveCrumbs: CrumbNode[] = [];
  @State saveLoading: boolean = false;
  @State saveAlipanBackup: boolean = false;

  aboutToAppear(): void {
    this.refreshLists();
    if (this.pendingLink.length > 0) {
      this.onExternalLinkChange();
    }
  }

  private syncPwdFromInput(text: string): void {
    const parsed = ShareLinkParser.parse(text);
    if (parsed !== null && parsed.pwd.length > 0) {
      this.inputPwd = parsed.pwd;
    }
  }

  onExternalLinkChange(): void {
    if (this.pendingLink.trim().length > 0) {
      this.inputLink = this.pendingLink;
      this.syncPwdFromInput(this.pendingLink);
      this.onExternalLinkConsumed();
      this.startResolve();
    }
  }

  onOverlayTrigger(): void {
    if (this.overlayTrigger.startsWith('history_')) {
      this.session = null;
      this.videoWork = null;
      this.idleTab = 0;
      this.refreshLists();
    } else if (this.overlayTrigger.startsWith('bookmark_')) {
      this.session = null;
      this.videoWork = null;
      this.idleTab = 1;
      this.refreshLists();
    }
  }

  private handleDroppedText(dragEvent: DragEvent): void {
    try {
      const data = dragEvent.getData();
      if (!data) {
        return;
      }
      const records = data.getRecords();
      for (let i = 0; i < records.length; i++) {
        const rec = records[i] as unifiedDataChannel.PlainText;
        const text = rec.textContent ?? '';
        if (text.trim().length > 0) {
          this.inputLink = text.trim();
          const parsed = ShareLinkParser.parse(this.inputLink);
          if (parsed !== null && parsed.pwd.length > 0) {
            this.inputPwd = parsed.pwd;
          }
          HarmonyFeatureService.getInstance().triggerHaptic('light');
          this.toast('已接收拖入链接，开始解析…');
          this.startResolve();
          return;
        }
      }
    } catch {
      // ignore unsupported drop payload
    }
  }

  private refreshLists(): void {
    const st = StorageService.getInstance();
    this.historyList = st.getHistory();
    this.bookmarkList = st.getBookmarks();
    if (this.session !== null) {
      const rawUrl = this.session.rawUrl;
      this.isBookmarked = this.bookmarkList.some((b: BookmarkItem) => b.url === rawUrl);
    }
  }

  private toast(msg: string): void {
    try {
      promptAction.showToast({ message: msg, duration: 2000 });
    } catch {
      // ignore toast errors
    }
  }

  private filteredFiles(): ShareFile[] {
    const kw = this.filterKeyword.trim().toLowerCase();
    if (kw.length === 0) {
      return this.files;
    }
    return this.files.filter((f: ShareFile) => f.fname.toLowerCase().includes(kw));
  }

  private async pasteFromClipboard(): Promise<void> {
    const clip = await ClipboardHelper.readText();
    if (clip.trim().length === 0) {
      this.toast('剪贴板为空');
      return;
    }
    this.inputLink = clip;
    const parsed = ShareLinkParser.parse(clip);
    if (parsed !== null && parsed.pwd.length > 0) {
      this.inputPwd = parsed.pwd;
    }
  }

  /** 调起系统分享面板，把当前解析链接分享到其他应用（鸿蒙原生 sendData 通道） */
  private async shareCurrentLink(): Promise<void> {
    const raw = this.inputLink.trim().length > 0 ? this.inputLink.trim() : (this.session !== null ? this.session.rawUrl : '');
    if (raw.length === 0) {
      this.errorMsg = '当前没有可分享的链接';
      return;
    }
    const pwd = this.inputPwd.trim();
    const payload = pwd.length > 0 ? `${raw}\n提取码：${pwd}` : raw;
    const ok = await HarmonyFeatureService.getInstance().shareText(payload, '云析 · 分享链接', '来自云析鸿蒙版');
    if (ok) {
      HarmonyFeatureService.getInstance().triggerHaptic('success');
      this.errorMsg = '';
    } else {
      this.errorMsg = '未能唤起系统分享，请重试';
    }
  }

  private async startResolve(): Promise<void> {
    const raw = this.inputLink.trim();
    if (raw.length === 0) {
      this.toast('请先粘贴分享链接或直链地址');
      return;
    }
    const target = LinkInputRouter.targetOf(raw);
    if (target === InputTarget.P2P) {
      this.errorMsg = '当前鸿蒙版本暂未内置 BT/磁力下载引擎，请使用网盘离线转存后解析下载。';
      return;
    }
    AppStorage.setOrCreate<string>(APP_STORAGE_ACTIVE_LINK, raw);
    AppStorage.setOrCreate<string>(APP_STORAGE_ACTIVE_PWD, this.inputPwd.trim());
    HarmonyFeatureService.getInstance().triggerHaptic('light');
    this.resolving = true;
    this.errorMsg = '';
    this.multiSelect = false;
    this.selectedFids = [];
    try {
      if (target === InputTarget.VIDEO) {
        const work = await this.videoApi.resolve(raw);
        this.videoWork = work;
        this.session = null;
        this.files = [];
        StorageService.getInstance().recordHistory({
          id: `hist_${Date.now()}`,
          title: `[${work.platformName}] ${work.title}`,
          url: work.sourceUrl,
          pwd: '',
          platform: SharePlatform.DIRECT,
          visitedAt: Date.now()
        });
        this.refreshLists();
        return;
      }
      this.videoWork = null;
      const registry = CloudServiceRegistry.getInstance();
      const parsed = ShareLinkParser.parse(raw);
      if (parsed !== null) {
        if (this.inputPwd.trim().length === 0 && parsed.pwd.length > 0) {
          this.inputPwd = parsed.pwd;
        }
        const res = await registry.resolveShare(parsed, this.inputPwd);
        this.session = res.session;
        this.files = res.files;
        this.crumbs = [{ fid: res.session.rootDirFid, name: res.session.title }];
        this.filterKeyword = '';
        StorageService.getInstance().recordHistory({
          id: `hist_${Date.now()}`,
          title: res.session.title,
          url: res.session.rawUrl,
          pwd: res.session.pwd,
          platform: res.session.platform,
          visitedAt: Date.now()
        });
        this.refreshLists();
      } else {
        const url = ShareLinkParser.extractUrl(raw);
        if (url.length === 0) {
          throw new Error('未能识别有效链接，请确认输入了完整的分享链接或 HTTP(S) 直链');
        }
        const res = await registry.resolveDirectUrl(url);
        this.session = res.session;
        this.files = res.files;
        this.crumbs = [{ fid: '', name: '直链文件' }];
        StorageService.getInstance().recordHistory({
          id: `hist_${Date.now()}`,
          title: res.session.title,
          url: url,
          pwd: '',
          platform: SharePlatform.DIRECT,
          visitedAt: Date.now()
        });
        this.refreshLists();
      }
    } catch (e) {
      this.errorMsg = (e as Error).message || '解析失败，请稍后重试';
    } finally {
      this.resolving = false;
    }
  }

  private async enterFolder(folder: ShareFile): Promise<void> {
    if (this.session === null) {
      return;
    }
    this.resolving = true;
    this.errorMsg = '';
    try {
      const list = await CloudServiceRegistry.getInstance().listShareSubDir(this.session, folder.fid);
      this.files = list;
      this.crumbs = [...this.crumbs, { fid: folder.fid, name: folder.fname }];
      this.selectedFids = [];
    } catch (e) {
      this.toast((e as Error).message || '打开目录失败');
    } finally {
      this.resolving = false;
    }
  }

  private async navigateCrumb(index: number): Promise<void> {
    if (this.session === null || index < 0 || index >= this.crumbs.length) {
      return;
    }
    const node = this.crumbs[index];
    this.resolving = true;
    try {
      const list = await CloudServiceRegistry.getInstance().listShareSubDir(this.session, node.fid);
      this.files = list;
      this.crumbs = this.crumbs.slice(0, index + 1);
      this.selectedFids = [];
    } catch (e) {
      this.toast((e as Error).message || '切换目录失败');
    } finally {
      this.resolving = false;
    }
  }

  private downloadVideoItems(items: VideoMediaItem[]): void {
    if (items.length === 0 || this.videoWork === null) {
      return;
    }
    const engine = DownloadEngine.getInstance();
    for (let i = 0; i < items.length; i++) {
      const link = VideoResolveApi.toDownloadLink(items[i]);
      engine.enqueue(link, SharePlatform.DIRECT, this.videoWork.sourceUrl);
    }
    this.toast(`已加入下载队列 (${items.length} 项)`);
    this.onJumpToDownloads();
  }

  private async downloadFiles(targets: ShareFile[]): Promise<void> {
    if (this.session === null || targets.length === 0) {
      return;
    }
    this.operating = true;
    let ok = 0;
    let lastErr = '';
    const registry = CloudServiceRegistry.getInstance();
    const engine = DownloadEngine.getInstance();
    const hasDir = targets.some((f: ShareFile) => f.isdir);
    let resolvedFiles: ShareFile[] = targets;
    if (hasDir) {
      this.toast('正在扫描文件夹内文件…');
      resolvedFiles = await registry.collectRecursiveShareFiles(this.session, targets);
    }
    const onlyFiles = resolvedFiles.filter((f: ShareFile) => !f.isdir);
    if (onlyFiles.length === 0) {
      this.operating = false;
      this.toast('所选目录中未找到可下载的文件');
      return;
    }
    for (let i = 0; i < onlyFiles.length; i++) {
      try {
        const link = await registry.getShareDownloadLink(this.session, onlyFiles[i]);
        engine.enqueue(link, this.session.platform, this.session.rawUrl);
        ok++;
      } catch (e) {
        lastErr = (e as Error).message || '取链失败';
      }
    }
    this.operating = false;
    this.multiSelect = false;
    this.selectedFids = [];
    if (ok > 0) {
      this.toast(`已加入下载队列 (${ok} 项)`);
      this.onJumpToDownloads();
    } else if (lastErr.length > 0) {
      this.toast(lastErr);
    }
  }

  private async openSaveDialog(targets: ShareFile[]): Promise<void> {
    if (this.session === null || targets.length === 0) {
      return;
    }
    const platform = this.session.platform;
    if (StorageService.getInstance().getPrimaryAccount(platform) === null) {
      this.toast(`转存需要先登录${getPlatformName(platform)}`);
      this.onJumpToDrives();
      return;
    }
    this.saveTargets = targets;
    this.saveAlipanBackup = false;
    const rootFid = platformRootDir(platform);
    this.saveCrumbs = [{ fid: rootFid, name: `${getPlatformName(platform)}根目录` }];
    this.showSaveSheet = true;
    await this.loadSaveDirs(rootFid);
  }

  private async loadSaveDirs(parentFid: string): Promise<void> {
    if (this.session === null) {
      return;
    }
    this.saveLoading = true;
    try {
      const list = await CloudServiceRegistry.getInstance().listPersonalFiles(this.session.platform, parentFid, this.saveAlipanBackup);
      this.saveDirs = list.filter((f: ShareFile) => f.isdir);
    } catch (e) {
      this.toast((e as Error).message || '加载目标目录失败');
      this.saveDirs = [];
    } finally {
      this.saveLoading = false;
    }
  }

  private async confirmSaveToCurrentDir(): Promise<void> {
    if (this.session === null || this.saveCrumbs.length === 0 || this.saveTargets.length === 0) {
      return;
    }
    const dest = this.saveCrumbs[this.saveCrumbs.length - 1];
    this.operating = true;
    try {
      await CloudServiceRegistry.getInstance().saveShareFiles(this.session, this.saveTargets, dest.fid, this.saveAlipanBackup);
      this.showSaveSheet = false;
      this.multiSelect = false;
      this.selectedFids = [];
      this.toast(`已成功转存 ${this.saveTargets.length} 项到「${dest.name}」`);
    } catch (e) {
      this.toast((e as Error).message || '转存失败');
    } finally {
      this.operating = false;
    }
  }

  private toggleBookmark(): void {
    if (this.session === null) {
      return;
    }
    const st = StorageService.getInstance();
    if (this.isBookmarked) {
      const target = this.bookmarkList.find((b: BookmarkItem) => b.url === this.session!.rawUrl);
      if (target) {
        st.removeBookmark(target.id);
      }
      this.toast('已取消收藏');
    } else {
      st.addBookmark({
        id: `bm_${Date.now()}`,
        title: this.session.title,
        url: this.session.rawUrl,
        pwd: this.session.pwd,
        platform: this.session.platform,
        category: '默认',
        createdAt: Date.now()
      });
      this.toast('已加入收藏');
    }
    this.refreshLists();
  }

  private toggleSelect(fid: string): void {
    if (this.selectedFids.includes(fid)) {
      this.selectedFids = this.selectedFids.filter((id: string) => id !== fid);
    } else {
      this.selectedFids = [...this.selectedFids, fid];
    }
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      if (this.videoWork !== null) {
        this.buildVideoResultView()
      } else if (this.session === null) {
        this.buildInputView()
      } else {
        this.buildShareBrowserView()
      }

      if (this.showSaveSheet) {
        this.buildSaveOverlay()
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  buildInputView() {
    Scroll() {
      Column({ space: 16 }) {
        Column({ space: 4 }) {
          Text('云析 · 分享解析')
            .fontSize(26)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
          Text('支持 10 大网盘（阿里/夸克/UC/百度/123/115/迅雷/139/光鸭/蓝奏）、7 大视频图文平台、GitHub 及 HTTP(S) 直链')
            .fontSize(13)
            .fontColor($r('app.color.text_secondary'))
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)

        // Link input card (supports HarmonyOS PasteButton + system Drag & Drop!)
        Column({ space: 12 }) {
          TextArea({ placeholder: '粘贴或拖入网盘分享链接（含提取码文案）、视频图文链接或 HTTP(S) 直链…', text: this.inputLink })
            .allowDrop([uniformTypeDescriptor.UniformDataType.PLAIN_TEXT])
            .onDrop((event?: DragEvent) => {
              if (event) {
                this.handleDroppedText(event);
              }
            })
            .height(96)
            .fontSize(14)
            .borderRadius(12)
            .backgroundColor($r('app.color.card_bg_elevated'))
            .fontColor($r('app.color.text_primary'))
            .onChange((val: string) => {
              this.inputLink = val;
              this.syncPwdFromInput(val);
              this.errorMsg = '';
            })

          Row({ space: 10 }) {
            TextInput({ placeholder: '提取码(可选)', text: this.inputPwd })
              .layoutWeight(1)
              .height(42)
              .fontSize(14)
              .borderRadius(10)
              .backgroundColor($r('app.color.card_bg_elevated'))
              .onChange((v: string) => { this.inputPwd = v; })

            PasteButton({ icon: PasteIconStyle.LINES, text: PasteDescription.PASTE, buttonType: ButtonType.Normal })
              .height(42)
              .borderRadius(10)
              .onClick((_event: ClickEvent, result: PasteButtonOnClickResult) => {
                if (result === PasteButtonOnClickResult.SUCCESS) {
                  this.pasteFromClipboard();
                }
              })

            Button(this.resolving ? '解析中…' : '立即解析')
              .height(42)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .backgroundColor($r('app.color.brand_primary'))
              .fontColor('#FFFFFF')
              .borderRadius(10)
              .enabled(!this.resolving)
              .onClick(() => { this.startResolve(); })
          }
          .width('100%')

          if (this.errorMsg.length > 0) {
            Text(this.errorMsg)
              .fontSize(13)
              .fontColor($r('app.color.status_danger'))
              .width('100%')
          }
        }
        .width('100%')
        .padding(16)
        .borderRadius(16)
        .backgroundColor($r('app.color.card_bg'))

        // History / Bookmarks card
        Column({ space: 12 }) {
          Row({ space: 12 }) {
            Button(`最近解析 (${this.historyList.length})`)
              .height(34)
              .fontSize(13)
              .backgroundColor(this.idleTab === 0 ? $r('app.color.brand_primary_soft') : Color.Transparent)
              .fontColor(this.idleTab === 0 ? $r('app.color.brand_primary') : $r('app.color.text_secondary'))
              .onClick(() => { this.idleTab = 0; })

            Button(`我的收藏 (${this.bookmarkList.length})`)
              .height(34)
              .fontSize(13)
              .backgroundColor(this.idleTab === 1 ? $r('app.color.brand_primary_soft') : Color.Transparent)
              .fontColor(this.idleTab === 1 ? $r('app.color.brand_primary') : $r('app.color.text_secondary'))
              .onClick(() => { this.idleTab = 1; })

            Blank()

            if (this.idleTab === 0 && this.historyList.length > 0) {
              Text('清空')
                .fontSize(12)
                .fontColor($r('app.color.text_tertiary'))
                .onClick(() => {
                  StorageService.getInstance().clearHistory();
                  this.refreshLists();
                })
            }
          }
          .width('100%')

          if (this.idleTab === 0) {
            if (this.historyList.length === 0) {
              Text('暂无解析历史，粘贴链接即可快速解析')
                .fontSize(13)
                .fontColor($r('app.color.text_tertiary'))
                .padding({ top: 16, bottom: 16 })
            } else {
              ForEach(this.historyList.slice(0, 12), (item: LinkHistoryItem) => {
                Row({ space: 10 }) {
                  PlatformAvatar({ platform: item.platform, avatarSize: 34 })
                  Column({ space: 2 }) {
                    Text(item.title)
                      .fontSize(14)
                      .fontWeight(FontWeight.Medium)
                      .fontColor($r('app.color.text_primary'))
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                    Text(`${getPlatformName(item.platform)} · ${FormatUtils.formatTimestamp(item.visitedAt)}`)
                      .fontSize(12)
                      .fontColor($r('app.color.text_tertiary'))
                  }
                  .layoutWeight(1)
                  .alignItems(HorizontalAlign.Start)
                }
                .width('100%')
                .padding({ top: 8, bottom: 8 })
                .onClick(() => {
                  this.inputLink = item.url;
                  this.inputPwd = item.pwd;
                  this.startResolve();
                })
              }, (item: LinkHistoryItem) => item.id)
            }
          } else {
            if (this.bookmarkList.length === 0) {
              Text('暂无收藏链接，在解析结果页点星标即可收藏')
                .fontSize(13)
                .fontColor($r('app.color.text_tertiary'))
                .padding({ top: 16, bottom: 16 })
            } else {
              ForEach(this.bookmarkList, (item: BookmarkItem) => {
                Row({ space: 10 }) {
                  PlatformAvatar({ platform: item.platform, avatarSize: 34 })
                  Column({ space: 2 }) {
                    Text(item.title)
                      .fontSize(14)
                      .fontWeight(FontWeight.Medium)
                      .fontColor($r('app.color.text_primary'))
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                    Text(item.url)
                      .fontSize(11)
                      .fontColor($r('app.color.text_tertiary'))
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                  }
                  .layoutWeight(1)
                  .alignItems(HorizontalAlign.Start)
                  Text('移除')
                    .fontSize(12)
                    .fontColor($r('app.color.status_danger'))
                    .onClick(() => {
                      StorageService.getInstance().removeBookmark(item.id);
                      this.refreshLists();
                    })
                }
                .width('100%')
                .padding({ top: 8, bottom: 8 })
                .onClick(() => {
                  this.inputLink = item.url;
                  this.inputPwd = item.pwd;
                  this.startResolve();
                })
              }, (item: BookmarkItem) => item.id)
            }
          }
        }
        .width('100%')
        .padding(16)
        .borderRadius(16)
        .backgroundColor($r('app.color.card_bg'))
      }
      .width('100%')
      .padding(16)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  buildVideoResultView() {
    Column({ space: 12 }) {
      Row({ space: 10 }) {
        Button('← 返回')
          .height(34)
          .fontSize(13)
          .backgroundColor($r('app.color.card_bg'))
          .fontColor($r('app.color.text_primary'))
          .borderRadius(10)
          .onClick(() => { this.videoWork = null; })

        Column({ space: 2 }) {
          Text(this.videoWork !== null ? this.videoWork.title : '')
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.videoWork !== null ? `${this.videoWork.platformName}${this.videoWork.author.length > 0 ? ' · ' + this.videoWork.author : ''} · ${this.videoWork.items.length} 个媒体资源` : '')
            .fontSize(12)
            .fontColor($r('app.color.text_secondary'))
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Button('分享')
          .height(34)
          .fontSize(12)
          .backgroundColor($r('app.color.card_bg_elevated'))
          .fontColor($r('app.color.text_primary'))
          .borderRadius(10)
          .onClick(() => { this.shareCurrentLink(); })

        if (this.videoWork !== null && this.videoWork.items.length > 1) {
          Button('全部下载')
            .height(34)
            .fontSize(12)
            .backgroundColor($r('app.color.brand_primary'))
            .fontColor('#FFFFFF')
            .borderRadius(10)
            .onClick(() => {
              if (this.videoWork !== null) {
                this.downloadVideoItems(this.videoWork.items);
              }
            })
        }
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12 })

      if (this.videoWork !== null && this.videoWork.coverUrl.length > 0 && StorageService.getInstance().getSettings().cloudThumbnails) {
        Image(this.videoWork.coverUrl)
          .width('100%')
          .height(180)
          .objectFit(ImageFit.Cover)
          .borderRadius(14)
          .margin({ left: 16, right: 16 })
      }

      List({ space: 8 }) {
        ForEach(this.videoWork !== null ? this.videoWork.items : [], (item: VideoMediaItem) => {
          ListItem() {
            Row({ space: 10 }) {
              Text(item.kind === 'video' ? '🎬' : (item.kind === 'audio' ? '🎵' : '🖼️'))
                .fontSize(22)
              Column({ space: 3 }) {
                Text(item.label)
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.text_primary'))
                Text(`${item.fileName}${item.size > 0 ? ' · ' + FormatUtils.formatBytes(item.size) : ''}`)
                  .fontSize(11)
                  .fontColor($r('app.color.text_tertiary'))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Button('下载')
                .height(32)
                .fontSize(12)
                .backgroundColor($r('app.color.brand_primary'))
                .fontColor('#FFFFFF')
                .borderRadius(8)
                .onClick(() => { this.downloadVideoItems([item]); })
            }
            .width('100%')
            .padding(12)
            .borderRadius(12)
            .backgroundColor($r('app.color.card_bg'))
          }
        }, (item: VideoMediaItem) => item.id)
      }
      .layoutWeight(1)
      .width('100%')
      .padding({ left: 16, right: 16, bottom: 16 })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  buildShareBrowserView() {
    Column({ space: 10 }) {
      // Top bar
      Row({ space: 10 }) {
        Button('←')
          .width(38)
          .height(38)
          .fontSize(16)
          .backgroundColor($r('app.color.card_bg'))
          .fontColor($r('app.color.text_primary'))
          .borderRadius(10)
          .onClick(() => {
            if (this.multiSelect) {
              this.multiSelect = false;
              this.selectedFids = [];
            } else if (this.crumbs.length > 1) {
              this.navigateCrumb(this.crumbs.length - 2);
            } else {
              this.session = null;
              this.files = [];
              this.crumbs = [];
            }
          })

        if (this.session !== null) {
          PlatformAvatar({ platform: this.session.platform, avatarSize: 34 })
          Column({ space: 2 }) {
            Text(this.session.title)
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_primary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(`${getPlatformName(this.session.platform)} · 共 ${this.filteredFiles().length} 项`)
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
        }

        Button(this.isBookmarked ? '★' : '☆')
          .width(38)
          .height(38)
          .fontSize(16)
          .backgroundColor($r('app.color.card_bg'))
          .fontColor(this.isBookmarked ? $r('app.color.status_warning') : $r('app.color.text_secondary'))
          .borderRadius(10)
          .onClick(() => { this.toggleBookmark(); })

        Button(this.multiSelect ? '完成' : '多选')
          .height(38)
          .fontSize(13)
          .backgroundColor(this.multiSelect ? $r('app.color.brand_primary') : $r('app.color.card_bg'))
          .fontColor(this.multiSelect ? '#FFFFFF' : $r('app.color.text_primary'))
          .borderRadius(10)
          .onClick(() => {
            this.multiSelect = !this.multiSelect;
            this.selectedFids = [];
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12 })

      // Breadcrumb + filter
      Scroll() {
        Row({ space: 6 }) {
          ForEach(this.crumbs, (c: CrumbNode, idx: number) => {
            Text(idx === 0 ? c.name : `> ${c.name}`)
              .fontSize(12)
              .fontColor(idx === this.crumbs.length - 1 ? $r('app.color.brand_primary') : $r('app.color.text_secondary'))
              .fontWeight(idx === this.crumbs.length - 1 ? FontWeight.Medium : FontWeight.Normal)
              .onClick(() => { this.navigateCrumb(idx); })
          }, (c: CrumbNode, idx: number) => `${idx}_${c.fid}`)
        }
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
      .padding({ left: 16, right: 16 })

      TextInput({ placeholder: '在当前目录中筛选文件名…', text: this.filterKeyword })
        .height(38)
        .fontSize(13)
        .borderRadius(10)
        .backgroundColor($r('app.color.card_bg'))
        .margin({ left: 16, right: 16 })
        .onChange((v: string) => { this.filterKeyword = v; })

      // File list
      if (this.resolving) {
        Column() {
          LoadingProgress().width(36).height(36)
          Text('正在加载文件列表…').fontSize(13).fontColor($r('app.color.text_secondary')).margin({ top: 8 })
        }
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        List({ space: 8 }) {
          ForEach(this.filteredFiles(), (file: ShareFile) => {
            ListItem() {
              Row({ space: 10 }) {
                if (this.multiSelect) {
                  Checkbox()
                    .select(this.selectedFids.includes(file.fid))
                    .onChange(() => { this.toggleSelect(file.fid); })
                }
                Text(file.isdir ? '📁' : '📄')
                  .fontSize(22)
                Column({ space: 3 }) {
                  Text(file.fname)
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.text_primary'))
                    .maxLines(StorageService.getInstance().getSettings().fileNameMultiLine ? 3 : 1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(file.isdir ? '文件夹' : `${FormatUtils.formatBytes(file.fsize)}${file.modifyTime.length > 0 ? ' · ' + FormatUtils.formatTimestamp(file.modifyTime) : ''}`)
                    .fontSize(12)
                    .fontColor($r('app.color.text_tertiary'))
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .layoutWeight(1)
                .constraintSize({ minWidth: 96 })
                .alignItems(HorizontalAlign.Start)
                .onClick(() => {
                  if (this.multiSelect) {
                    this.toggleSelect(file.fid);
                  } else if (file.isdir) {
                    this.enterFolder(file);
                  }
                })

                if (!this.multiSelect) {
                  if (this.session !== null && getPlatformMeta(this.session.platform).supportsSave) {
                    Button('转存')
                      .height(30)
                      .fontSize(12)
                      .backgroundColor($r('app.color.brand_primary_soft'))
                      .fontColor($r('app.color.brand_primary'))
                      .borderRadius(8)
                      .onClick(() => { this.openSaveDialog([file]); })
                  }
                  Button(file.isdir ? '整夹下' : '下载')
                    .height(30)
                    .fontSize(12)
                    .backgroundColor($r('app.color.brand_primary'))
                    .fontColor('#FFFFFF')
                    .borderRadius(8)
                    .enabled(!this.operating)
                    .onClick(() => { this.downloadFiles([file]); })
                }
              }
              .width('100%')
              .padding(12)
              .borderRadius(12)
              .backgroundColor($r('app.color.card_bg'))
            }
          }, (file: ShareFile) => file.fid)
        }
        .layoutWeight(1)
        .width('100%')
        .padding({ left: 16, right: 16, bottom: this.multiSelect ? 76 : 16 })
      }

      if (this.multiSelect) {
        Row({ space: 10 }) {
          Text(`已选 ${this.selectedFids.length} 项`)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .layoutWeight(1)
          Button('全选')
            .height(34)
            .fontSize(12)
            .backgroundColor($r('app.color.card_bg_elevated'))
            .fontColor($r('app.color.text_primary'))
            .onClick(() => {
              const all = this.filteredFiles();
              this.selectedFids = this.selectedFids.length === all.length ? [] : all.map((f: ShareFile) => f.fid);
            })
          if (this.session !== null && getPlatformMeta(this.session.platform).supportsSave) {
            Button('批量转存')
              .height(34)
              .fontSize(12)
              .backgroundColor($r('app.color.brand_primary_soft'))
              .fontColor($r('app.color.brand_primary'))
              .enabled(this.selectedFids.length > 0 && !this.operating)
              .onClick(() => {
                const picked = this.files.filter((f: ShareFile) => this.selectedFids.includes(f.fid));
                this.openSaveDialog(picked);
              })
          }
          Button('批量下载')
            .height(34)
            .fontSize(12)
            .backgroundColor($r('app.color.brand_primary'))
            .fontColor('#FFFFFF')
            .enabled(this.selectedFids.length > 0 && !this.operating)
            .onClick(() => {
              const picked = this.files.filter((f: ShareFile) => this.selectedFids.includes(f.fid));
              this.downloadFiles(picked);
            })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 10, bottom: 10 })
        .backgroundColor($r('app.color.card_bg'))
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  buildSaveOverlay() {
    Column() {
      Column({ space: 12 }) {
        Row() {
          Text(`转存 ${this.saveTargets.length} 项到个人云盘`)
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
            .layoutWeight(1)
          Text('关闭')
            .fontSize(14)
            .fontColor($r('app.color.text_secondary'))
            .onClick(() => { this.showSaveSheet = false; })
        }
        .width('100%')

        if (this.session !== null && this.session.platform === SharePlatform.ALIPAN) {
          Row({ space: 8 }) {
            Button('资源库')
              .height(32)
              .fontSize(12)
              .backgroundColor(!this.saveAlipanBackup ? $r('app.color.brand_primary') : $r('app.color.card_bg_elevated'))
              .fontColor(!this.saveAlipanBackup ? '#FFFFFF' : $r('app.color.text_primary'))
              .onClick(() => {
                this.saveAlipanBackup = false;
                this.saveCrumbs = [{ fid: 'root', name: '资源库根目录' }];
                this.loadSaveDirs('root');
              })
            Button('备份盘')
              .height(32)
              .fontSize(12)
              .backgroundColor(this.saveAlipanBackup ? $r('app.color.brand_primary') : $r('app.color.card_bg_elevated'))
              .fontColor(this.saveAlipanBackup ? '#FFFFFF' : $r('app.color.text_primary'))
              .onClick(() => {
                this.saveAlipanBackup = true;
                this.saveCrumbs = [{ fid: 'root', name: '备份盘根目录' }];
                this.loadSaveDirs('root');
              })
          }
          .width('100%')
        }

        Row({ space: 6 }) {
          ForEach(this.saveCrumbs, (c: CrumbNode, idx: number) => {
            Text(idx === 0 ? c.name : `> ${c.name}`)
              .fontSize(12)
              .fontColor(idx === this.saveCrumbs.length - 1 ? $r('app.color.brand_primary') : $r('app.color.text_secondary'))
              .onClick(() => {
                this.saveCrumbs = this.saveCrumbs.slice(0, idx + 1);
                this.loadSaveDirs(c.fid);
              })
          }, (c: CrumbNode, idx: number) => `save_${idx}_${c.fid}`)
        }
        .width('100%')

        if (this.saveLoading) {
          LoadingProgress().width(32).height(32).margin({ top: 20, bottom: 20 })
        } else {
          List({ space: 6 }) {
            ForEach(this.saveDirs, (dir: ShareFile) => {
              ListItem() {
                Row({ space: 8 }) {
                  Text('📁').fontSize(18)
                  Text(dir.fname).fontSize(14).fontColor($r('app.color.text_primary')).layoutWeight(1)
                  Text('进入').fontSize(12).fontColor($r('app.color.brand_primary'))
                }
                .width('100%')
                .padding(10)
                .borderRadius(10)
                .backgroundColor($r('app.color.card_bg_elevated'))
                .onClick(() => {
                  this.saveCrumbs = [...this.saveCrumbs, { fid: dir.fid, name: dir.fname }];
                  this.loadSaveDirs(dir.fid);
                })
              }
            }, (dir: ShareFile) => dir.fid)
          }
          .height(220)
          .width('100%')
        }

        Button(this.operating ? '正在转存…' : '保存到当前目录')
          .width('100%')
          .height(42)
          .backgroundColor($r('app.color.brand_primary'))
          .fontColor('#FFFFFF')
          .borderRadius(10)
          .enabled(!this.operating)
          .onClick(() => { this.confirmSaveToCurrentDir(); })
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
