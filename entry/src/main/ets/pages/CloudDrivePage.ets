import { promptAction, router } from '@kit.ArkUI';
import { APP_STORAGE_TOP_AVOID_VP } from '../common/BreakpointSystem';
import { ClipboardHelper } from '../common/ClipboardHelper';
import { FormatUtils } from '../common/FormatUtils';
import { DownloadEngine } from '../download/DownloadEngine';
import { StorageService } from '../data/StorageService';
import { CloudServiceRegistry } from '../protocol/CloudServiceRegistry';
import { platformRootDir } from '../protocol/other/OtherDrivesApi';
import {
  QuotaInfo,
  ShareExpire,
  ShareExpireHelper,
  ShareFile,
  ShareInfo,
  SharePlatform,
  getPlatformName
} from '../model/ShareModels';

interface CloudParams {
  platform?: SharePlatform;
}

interface DirCrumb {
  fid: string;
  name: string;
}

@Entry
@Component
struct CloudDrivePage {
  @StorageProp(APP_STORAGE_TOP_AVOID_VP) topAvoidVp: number = 0;
  @State platform: SharePlatform = SharePlatform.ALIPAN;
  @State alipanUseBackup: boolean = false;
  @State files: ShareFile[] = [];
  @State crumbs: DirCrumb[] = [];
  @State quota: QuotaInfo | null = null;
  @State loading: boolean = true;
  @State operating: boolean = false;
  @State errorMsg: string = '';
  @State showSearch: boolean = false;
  @State searchKeyword: string = '';
  @State multiSelect: boolean = false;
  @State selectedFids: string[] = [];

  // Dialog states
  @State showMkdir: boolean = false;
  @State mkdirName: string = '';
  @State renameTarget: ShareFile | null = null;
  @State renameInput: string = '';
  @State shareTargets: ShareFile[] = [];
  @State showShareDialog: boolean = false;
  @State shareExpire: ShareExpire = ShareExpire.SEVEN_DAYS;
  @State sharePasscode: string = '';
  @State createdShare: ShareInfo | null = null;
  // Move file/folder picker state
  @State showMoveSheet: boolean = false;
  @State moveTargets: ShareFile[] = [];
  @State moveDirs: ShareFile[] = [];
  @State moveCrumbs: DirCrumb[] = [];
  @State moveLoading: boolean = false;

  aboutToAppear(): void {
    const params = router.getParams() as CloudParams | undefined;
    if (params && params.platform) {
      this.platform = params.platform;
    }
    this.resetAndLoad();
  }

  private toast(msg: string): void {
    try {
      promptAction.showToast({ message: msg, duration: 2000 });
    } catch {
      // ignore
    }
  }

  private rootLabel(): string {
    if (this.platform === SharePlatform.ALIPAN) {
      return this.alipanUseBackup ? '阿里云盘（备份盘）' : '阿里云盘（资源库）';
    }
    return getPlatformName(this.platform);
  }

  private currentDirFid(): string {
    if (this.crumbs.length === 0) {
      return platformRootDir(this.platform);
    }
    return this.crumbs[this.crumbs.length - 1].fid;
  }

  private async resetAndLoad(): Promise<void> {
    const rootFid = platformRootDir(this.platform);
    this.crumbs = [{ fid: rootFid, name: this.rootLabel() }];
    this.files = [];
    this.multiSelect = false;
    this.selectedFids = [];
    await Promise.all([this.loadDir(rootFid), this.loadQuota()]);
  }

  private async loadQuota(): Promise<void> {
    try {
      this.quota = await CloudServiceRegistry.getInstance().fetchQuota(this.platform);
    } catch {
      // ignore
    }
  }

  private async loadDir(dirFid: string): Promise<void> {
    this.loading = true;
    this.errorMsg = '';
    try {
      this.files = await CloudServiceRegistry.getInstance().listPersonalFiles(this.platform, dirFid, this.alipanUseBackup);
    } catch (e) {
      this.errorMsg = (e as Error).message || '加载目录失败';
    } finally {
      this.loading = false;
    }
  }

  private async doSearch(): Promise<void> {
    const kw = this.searchKeyword.trim();
    if (kw.length === 0) {
      await this.loadDir(this.currentDirFid());
      return;
    }
    this.loading = true;
    this.errorMsg = '';
    try {
      this.files = await CloudServiceRegistry.getInstance().searchPersonalFiles(this.platform, kw, this.alipanUseBackup);
    } catch (e) {
      this.toast((e as Error).message || '搜索失败');
    } finally {
      this.loading = false;
    }
  }

  private async doMkdir(): Promise<void> {
    const name = this.mkdirName.trim();
    if (name.length === 0) {
      return;
    }
    this.operating = true;
    try {
      await CloudServiceRegistry.getInstance().createPersonalFolder(this.platform, this.currentDirFid(), name, this.alipanUseBackup);
      this.showMkdir = false;
      this.mkdirName = '';
      this.toast('文件夹已创建');
      await this.loadDir(this.currentDirFid());
    } catch (e) {
      this.toast((e as Error).message || '创建文件夹失败');
    } finally {
      this.operating = false;
    }
  }

  private async doRename(): Promise<void> {
    if (this.renameTarget === null || this.renameInput.trim().length === 0) {
      return;
    }
    this.operating = true;
    try {
      await CloudServiceRegistry.getInstance().renamePersonalFile(this.platform, this.renameTarget.fid, this.renameInput.trim(), this.alipanUseBackup);
      this.renameTarget = null;
      this.toast('重命名成功');
      await this.loadDir(this.currentDirFid());
    } catch (e) {
      this.toast((e as Error).message || '重命名失败');
    } finally {
      this.operating = false;
    }
  }

  private async doDelete(targets: ShareFile[]): Promise<void> {
    if (targets.length === 0) {
      return;
    }
    this.operating = true;
    try {
      const fids = targets.map((f: ShareFile) => f.fid);
      await CloudServiceRegistry.getInstance().deletePersonalFiles(this.platform, fids, this.currentDirFid(), this.alipanUseBackup);
      this.multiSelect = false;
      this.selectedFids = [];
      this.toast(`已删除 ${targets.length} 项`);
      await this.loadDir(this.currentDirFid());
    } catch (e) {
      this.toast((e as Error).message || '删除失败');
    } finally {
      this.operating = false;
    }
  }

  private async doCreateShare(): Promise<void> {
    if (this.shareTargets.length === 0) {
      return;
    }
    this.operating = true;
    try {
      const title = this.shareTargets[0].fname;
      this.createdShare = await CloudServiceRegistry.getInstance().createPersonalShare(
        this.platform,
        this.shareTargets,
        title,
        this.shareExpire,
        this.sharePasscode,
        this.alipanUseBackup
      );
      this.showShareDialog = false;
      this.multiSelect = false;
      this.selectedFids = [];
    } catch (e) {
      this.toast((e as Error).message || '创建分享失败');
    } finally {
      this.operating = false;
    }
  }

  private async openMoveSheet(targets: ShareFile[]): Promise<void> {
    if (targets.length === 0) {
      return;
    }
    this.moveTargets = targets;
    const rootFid = platformRootDir(this.platform);
    this.moveCrumbs = [{ fid: rootFid, name: this.rootLabel() }];
    this.showMoveSheet = true;
    await this.loadMoveDirs(rootFid);
  }

  private async loadMoveDirs(parentFid: string): Promise<void> {
    this.moveLoading = true;
    try {
      const list = await CloudServiceRegistry.getInstance().listPersonalFiles(this.platform, parentFid, this.alipanUseBackup);
      const excluded = this.moveTargets.map((f: ShareFile) => f.fid);
      this.moveDirs = list.filter((f: ShareFile) => f.isdir && !excluded.includes(f.fid));
    } catch (e) {
      this.toast((e as Error).message || '加载目标目录失败');
      this.moveDirs = [];
    } finally {
      this.moveLoading = false;
    }
  }

  private async confirmMoveToCurrentDir(): Promise<void> {
    if (this.moveTargets.length === 0 || this.moveCrumbs.length === 0) {
      return;
    }
    const dest = this.moveCrumbs[this.moveCrumbs.length - 1];
    this.operating = true;
    try {
      const fids = this.moveTargets.map((f: ShareFile) => f.fid);
      await CloudServiceRegistry.getInstance().movePersonalFiles(this.platform, fids, dest.fid, this.alipanUseBackup);
      this.showMoveSheet = false;
      this.multiSelect = false;
      this.selectedFids = [];
      this.toast(`已移动 ${this.moveTargets.length} 项到「${dest.name}」`);
      await this.loadDir(this.currentDirFid());
    } catch (e) {
      this.toast((e as Error).message || '移动失败');
    } finally {
      this.operating = false;
    }
  }

  private async doDownload(targets: ShareFile[]): Promise<void> {
    if (targets.length === 0) {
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
      resolvedFiles = await registry.collectRecursivePersonalFiles(this.platform, targets, this.alipanUseBackup);
    }
    const onlyFiles = resolvedFiles.filter((f: ShareFile) => !f.isdir);
    if (onlyFiles.length === 0) {
      this.operating = false;
      this.toast('所选目录中没有可下载的文件');
      return;
    }
    for (let i = 0; i < onlyFiles.length; i++) {
      try {
        const link = await registry.getPersonalDownloadLink(this.platform, onlyFiles[i], this.alipanUseBackup);
        engine.enqueue(link, this.platform, '');
        ok++;
      } catch (e) {
        lastErr = (e as Error).message || '获取直链失败';
      }
    }
    this.operating = false;
    this.multiSelect = false;
    this.selectedFids = [];
    if (ok > 0) {
      this.toast(`已加入下载队列 (${ok} 项)，可在「下载」页查看`);
    } else if (lastErr.length > 0) {
      this.toast(lastErr);
    }
  }

  private toggleSelect(fid: string): void {
    if (this.selectedFids.includes(fid)) {
      this.selectedFids = this.selectedFids.filter((id: string) => id !== fid);
    } else {
      this.selectedFids = [...this.selectedFids, fid];
    }
  }

  build() {
    Stack() {
      Column({ space: 10 }) {
        // Header
        Row({ space: 8 }) {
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
                const next = this.crumbs.slice(0, this.crumbs.length - 1);
                this.crumbs = next;
                this.loadDir(next[next.length - 1].fid);
              } else {
                router.back();
              }
            })

          Column({ space: 2 }) {
            Text(getPlatformName(this.platform))
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_primary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(this.quota !== null
              ? `共 ${this.files.length} 项 · ${FormatUtils.formatBytes(this.quota.used)} / ${FormatUtils.formatBytes(this.quota.total)}`
              : `共 ${this.files.length} 项`)
              .fontSize(11)
              .fontColor($r('app.color.text_secondary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Button('搜索')
            .height(34)
            .fontSize(12)
            .backgroundColor($r('app.color.card_bg'))
            .fontColor($r('app.color.text_primary'))
            .onClick(() => { this.showSearch = !this.showSearch; })

          Button(this.multiSelect ? '完成' : '多选')
            .height(34)
            .fontSize(12)
            .backgroundColor(this.multiSelect ? $r('app.color.brand_primary') : $r('app.color.card_bg'))
            .fontColor(this.multiSelect ? '#FFFFFF' : $r('app.color.text_primary'))
            .onClick(() => { this.multiSelect = !this.multiSelect; this.selectedFids = []; })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: Math.max(12, this.topAvoidVp) })

        // 操作区：新建目录 / 刷新 /（阿里云盘）资源库-备份盘切换
        Row({ space: 8 }) {
          Button('+ 新建目录')
            .height(32)
            .fontSize(12)
            .backgroundColor($r('app.color.card_bg'))
            .fontColor($r('app.color.brand_primary'))
            .onClick(() => { this.mkdirName = ''; this.showMkdir = true; })

          Button('刷新')
            .height(32)
            .fontSize(12)
            .backgroundColor($r('app.color.card_bg'))
            .fontColor($r('app.color.text_secondary'))
            .onClick(() => { this.loadDir(this.currentDirFid()); })

          if (this.platform === SharePlatform.ALIPAN) {
            Blank()
            Button('资源库')
              .height(32)
              .fontSize(12)
              .backgroundColor(!this.alipanUseBackup ? $r('app.color.brand_primary') : $r('app.color.card_bg'))
              .fontColor(!this.alipanUseBackup ? '#FFFFFF' : $r('app.color.text_primary'))
              .onClick(() => {
                if (this.alipanUseBackup) {
                  this.alipanUseBackup = false;
                  this.resetAndLoad();
                }
              })
            Button('备份盘')
              .height(32)
              .fontSize(12)
              .backgroundColor(this.alipanUseBackup ? $r('app.color.brand_primary') : $r('app.color.card_bg'))
              .fontColor(this.alipanUseBackup ? '#FFFFFF' : $r('app.color.text_primary'))
              .onClick(() => {
                if (!this.alipanUseBackup) {
                  this.alipanUseBackup = true;
                  this.resetAndLoad();
                }
              })
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16 })

        if (this.showSearch) {
          Row({ space: 8 }) {
            TextInput({ placeholder: '搜索云盘文件名…', text: this.searchKeyword })
              .layoutWeight(1)
              .height(38)
              .fontSize(13)
              .backgroundColor($r('app.color.card_bg'))
              .onChange((v: string) => { this.searchKeyword = v; })
            Button('搜索')
              .height(38)
              .fontSize(12)
              .backgroundColor($r('app.color.brand_primary'))
              .fontColor('#FFFFFF')
              .onClick(() => { this.doSearch(); })
          }
          .width('100%')
          .padding({ left: 16, right: 16 })
        }

        // Breadcrumb
        Scroll() {
          Row({ space: 6 }) {
            ForEach(this.crumbs, (c: DirCrumb, idx: number) => {
              Text(idx === 0 ? c.name : `> ${c.name}`)
                .fontSize(12)
                .fontColor(idx === this.crumbs.length - 1 ? $r('app.color.brand_primary') : $r('app.color.text_secondary'))
                .onClick(() => {
                  this.crumbs = this.crumbs.slice(0, idx + 1);
                  this.loadDir(c.fid);
                })
            }, (c: DirCrumb, idx: number) => `cd_${idx}_${c.fid}`)
          }
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
        .padding({ left: 16, right: 16 })

        // Content
        if (this.loading) {
          Column() {
            LoadingProgress().width(36).height(36)
          }
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else if (this.errorMsg.length > 0 && this.files.length === 0) {
          Column({ space: 12 }) {
            Text(this.errorMsg).fontSize(13).fontColor($r('app.color.status_danger')).textAlign(TextAlign.Center)
            Button('重试').onClick(() => { this.loadDir(this.currentDirFid()); })
          }
          .layoutWeight(1)
          .padding(24)
          .justifyContent(FlexAlign.Center)
        } else if (this.files.length === 0) {
          Column() {
            Text('此目录为空').fontSize(14).fontColor($r('app.color.text_tertiary'))
          }
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else {
          List({ space: 8 }) {
            ForEach(this.files, (file: ShareFile) => {
              ListItem() {
                Column({ space: 10 }) {
                Row({ space: 10 }) {
                  if (this.multiSelect) {
                    Checkbox()
                      .select(this.selectedFids.includes(file.fid))
                      .onChange(() => { this.toggleSelect(file.fid); })
                  }
                  Text(file.isdir ? '📁' : '📄').fontSize(22)
                  Column({ space: 2 }) {
                    Text(file.fname)
                      .fontSize(14)
                      .fontWeight(FontWeight.Medium)
                      .fontColor($r('app.color.text_primary'))
                      .maxLines(StorageService.getInstance().getSettings().fileNameMultiLine ? 3 : 1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                    Text(file.isdir ? '文件夹' : `${FormatUtils.formatBytes(file.fsize)}${file.modifyTime.length > 0 ? ' · ' + FormatUtils.formatTimestamp(file.modifyTime) : ''}`)
                      .fontSize(11)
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
                      this.crumbs = [...this.crumbs, { fid: file.fid, name: file.fname }];
                      this.loadDir(file.fid);
                    }
                  })

                  if (!this.multiSelect) {
                    Button(file.isdir ? '整夹下' : '下载')
                      .height(30)
                      .fontSize(12)
                      .backgroundColor($r('app.color.brand_primary'))
                      .fontColor('#FFFFFF')
                      .borderRadius(8)
                      .onClick(() => { this.doDownload([file]); })
                  }
                }
                .width('100%')

                if (!this.multiSelect) {
                  Row({ space: 8 }) {
                    Button('改名')
                      .layoutWeight(1)
                      .height(30)
                      .fontSize(12)
                      .backgroundColor($r('app.color.card_bg_elevated'))
                      .fontColor($r('app.color.text_secondary'))
                      .borderRadius(8)
                      .onClick(() => {
                        this.renameTarget = file;
                        this.renameInput = file.fname;
                      })
                    Button('移动')
                      .layoutWeight(1)
                      .height(30)
                      .fontSize(12)
                      .backgroundColor($r('app.color.card_bg_elevated'))
                      .fontColor($r('app.color.text_secondary'))
                      .borderRadius(8)
                      .onClick(() => { this.openMoveSheet([file]); })
                    Button('分享')
                      .layoutWeight(1)
                      .height(30)
                      .fontSize(12)
                      .backgroundColor($r('app.color.brand_primary_soft'))
                      .fontColor($r('app.color.brand_primary'))
                      .borderRadius(8)
                      .onClick(() => {
                        this.shareTargets = [file];
                        this.sharePasscode = FormatUtils.generateRandomPasscode(4);
                        this.showShareDialog = true;
                      })
                  }
                  .width('100%')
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
          .padding({ left: 16, right: 16, bottom: 16 })
        }

        if (this.multiSelect) {
          Row({ space: 8 }) {
            Text(`已选 ${this.selectedFids.length} 项`).fontSize(13).fontColor($r('app.color.text_primary')).layoutWeight(1)
            Button('下载')
              .height(34).fontSize(12).backgroundColor($r('app.color.brand_primary')).fontColor('#FFFFFF')
              .enabled(this.selectedFids.length > 0 && !this.operating)
              .onClick(() => { this.doDownload(this.files.filter((f: ShareFile) => this.selectedFids.includes(f.fid))); })
            Button('移动')
              .height(34).fontSize(12).backgroundColor($r('app.color.card_bg_elevated')).fontColor($r('app.color.text_primary'))
              .enabled(this.selectedFids.length > 0 && !this.operating)
              .onClick(() => { this.openMoveSheet(this.files.filter((f: ShareFile) => this.selectedFids.includes(f.fid))); })
            Button('分享')
              .height(34).fontSize(12).backgroundColor($r('app.color.brand_primary_soft')).fontColor($r('app.color.brand_primary'))
              .enabled(this.selectedFids.length > 0 && !this.operating)
              .onClick(() => {
                this.shareTargets = this.files.filter((f: ShareFile) => this.selectedFids.includes(f.fid));
                this.sharePasscode = FormatUtils.generateRandomPasscode(4);
                this.showShareDialog = true;
              })
            Button('删除')
              .height(34).fontSize(12).backgroundColor('#20DC2626').fontColor($r('app.color.status_danger'))
              .enabled(this.selectedFids.length > 0 && !this.operating)
              .onClick(() => { this.doDelete(this.files.filter((f: ShareFile) => this.selectedFids.includes(f.fid))); })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 10, bottom: 14 })
          .backgroundColor($r('app.color.card_bg'))
        }
      }
      .width('100%')
      .height('100%')

      // Move directory picker overlay
      if (this.showMoveSheet) {
        this.buildMoveOverlay()
      }

      // Mkdir dialog
      if (this.showMkdir) {
        this.buildSimpleInputModal('新建文件夹', '输入文件夹名称', this.mkdirName,
          (v: string) => { this.mkdirName = v; },
          () => { this.showMkdir = false; },
          () => { this.doMkdir(); })
      }

      // Rename dialog
      if (this.renameTarget !== null) {
        this.buildSimpleInputModal('重命名', '输入新名称', this.renameInput,
          (v: string) => { this.renameInput = v; },
          () => { this.renameTarget = null; },
          () => { this.doRename(); })
      }

      // Create share dialog
      if (this.showShareDialog) {
        Column() {
          Column({ space: 12 }) {
            Text(`创建分享 (${this.shareTargets.length} 项)`).fontSize(16).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary')).width('100%')
            Row({ space: 6 }) {
              this.expireBtn('永久', ShareExpire.FOREVER)
              this.expireBtn('1天', ShareExpire.ONE_DAY)
              this.expireBtn('7天', ShareExpire.SEVEN_DAYS)
              this.expireBtn('30天', ShareExpire.THIRTY_DAYS)
            }.width('100%')
            TextInput({ placeholder: '4 位提取码（留空为公开分享）', text: this.sharePasscode })
              .height(40).backgroundColor($r('app.color.card_bg_elevated'))
              .onChange((v: string) => { this.sharePasscode = v; })
            Row({ space: 10 }) {
              Button('取消').layoutWeight(1).height(40).backgroundColor($r('app.color.card_bg_elevated')).fontColor($r('app.color.text_primary')).onClick(() => { this.showShareDialog = false; })
              Button(this.operating ? '创建中…' : '创建分享').layoutWeight(1).height(40).backgroundColor($r('app.color.brand_primary')).fontColor('#FFFFFF').onClick(() => { this.doCreateShare(); })
            }.width('100%')
          }
          .width('90%').constraintSize({ maxWidth: 440 }).padding(16).borderRadius(16).backgroundColor($r('app.color.card_bg'))
        }.width('100%').height('100%').backgroundColor('#80000000').justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
      }

      // Share Result dialog
      if (this.createdShare !== null) {
        Column() {
          Column({ space: 10 }) {
            Text('分享链接已创建').fontSize(16).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary')).width('100%')
            Text(this.createdShare.shareUrl).fontSize(13).fontColor($r('app.color.brand_primary')).width('100%')
            if (this.createdShare.passcode.length > 0) {
              Text(`提取码：${this.createdShare.passcode} · 有效期：${ShareExpireHelper.labelOf(this.createdShare.expiredType)}`).fontSize(12).fontColor($r('app.color.text_secondary')).width('100%')
            }
            Row({ space: 10 }) {
              Button('关闭').layoutWeight(1).height(38).backgroundColor($r('app.color.card_bg_elevated')).fontColor($r('app.color.text_primary')).onClick(() => { this.createdShare = null; })
              Button('复制分享文案').layoutWeight(1).height(38).backgroundColor($r('app.color.brand_primary')).fontColor('#FFFFFF').onClick(async () => {
                const info = this.createdShare!;
                const text = info.passcode.length > 0 ? `${info.title} ${info.shareUrl} 提取码：${info.passcode}` : `${info.title} ${info.shareUrl}`;
                await ClipboardHelper.copyText(text);
                this.toast('分享文案已复制');
                this.createdShare = null;
              })
            }.width('100%')
          }
          .width('90%').constraintSize({ maxWidth: 440 }).padding(16).borderRadius(16).backgroundColor($r('app.color.card_bg'))
        }.width('100%').height('100%').backgroundColor('#80000000').justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_bg'))
  }

  @Builder
  buildMoveOverlay() {
    Column() {
      Column({ space: 12 }) {
        Row() {
          Text(`移动 ${this.moveTargets.length} 项到目标目录`)
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
            .layoutWeight(1)
          Button('关闭')
            .height(30)
            .fontSize(12)
            .backgroundColor($r('app.color.card_bg_elevated'))
            .fontColor($r('app.color.text_secondary'))
            .onClick(() => { this.showMoveSheet = false; })
        }.width('100%')

        Scroll() {
          Row({ space: 6 }) {
            ForEach(this.moveCrumbs, (c: DirCrumb, idx: number) => {
              Text(idx === 0 ? c.name : `> ${c.name}`)
                .fontSize(12)
                .fontColor(idx === this.moveCrumbs.length - 1 ? $r('app.color.brand_primary') : $r('app.color.text_secondary'))
                .onClick(() => {
                  this.moveCrumbs = this.moveCrumbs.slice(0, idx + 1);
                  this.loadMoveDirs(c.fid);
                })
            }, (c: DirCrumb, idx: number) => `mv_${idx}_${c.fid}`)
          }
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')

        if (this.moveLoading) {
          LoadingProgress().width(32).height(32).margin({ top: 32, bottom: 32 })
        } else if (this.moveDirs.length === 0) {
          Text('当前目录下无其他子文件夹，可直接移入此处')
            .fontSize(13)
            .fontColor($r('app.color.text_tertiary'))
            .margin({ top: 24, bottom: 24 })
        } else {
          List({ space: 6 }) {
            ForEach(this.moveDirs, (dir: ShareFile) => {
              ListItem() {
                Row({ space: 8 }) {
                  Text('📁').fontSize(18)
                  Text(dir.fname)
                    .fontSize(14)
                    .fontColor($r('app.color.text_primary'))
                    .layoutWeight(1)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text('进入 ›').fontSize(12).fontColor($r('app.color.text_tertiary'))
                }
                .width('100%')
                .padding(10)
                .borderRadius(10)
                .backgroundColor($r('app.color.card_bg_elevated'))
                .onClick(() => {
                  this.moveCrumbs = [...this.moveCrumbs, { fid: dir.fid, name: dir.fname }];
                  this.loadMoveDirs(dir.fid);
                })
              }
            }, (dir: ShareFile) => dir.fid)
          }
          .height(220)
          .width('100%')
        }

        Button(this.operating ? '移动中…' : '移动到此目录')
          .width('100%')
          .height(42)
          .fontSize(14)
          .backgroundColor($r('app.color.brand_primary'))
          .fontColor('#FFFFFF')
          .borderRadius(10)
          .enabled(!this.operating && !this.moveLoading)
          .onClick(() => { this.confirmMoveToCurrentDir(); })
      }
      .width('90%')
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

  @Builder
  expireBtn(label: string, val: ShareExpire) {
    Button(label)
      .layoutWeight(1)
      .height(34)
      .fontSize(12)
      .backgroundColor(this.shareExpire === val ? $r('app.color.brand_primary') : $r('app.color.card_bg_elevated'))
      .fontColor(this.shareExpire === val ? '#FFFFFF' : $r('app.color.text_primary'))
      .onClick(() => { this.shareExpire = val; })
  }

  @Builder
  buildSimpleInputModal(
    title: string,
    placeholder: string,
    value: string,
    onChange: (v: string) => void,
    onCancel: () => void,
    onConfirm: () => void
  ) {
    Column() {
      Column({ space: 12 }) {
        Text(title).fontSize(16).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary')).width('100%')
        TextInput({ placeholder: placeholder, text: value })
          .height(40).backgroundColor($r('app.color.card_bg_elevated'))
          .onChange(onChange)
        Row({ space: 10 }) {
          Button('取消').layoutWeight(1).height(38).backgroundColor($r('app.color.card_bg_elevated')).fontColor($r('app.color.text_primary')).onClick(onCancel)
          Button('确定').layoutWeight(1).height(38).backgroundColor($r('app.color.brand_primary')).fontColor('#FFFFFF').onClick(onConfirm)
        }.width('100%')
      }
      .width('88%').constraintSize({ maxWidth: 420 }).padding(16).borderRadius(16).backgroundColor($r('app.color.card_bg'))
    }.width('100%').height('100%').backgroundColor('#80000000').justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
  }
}
