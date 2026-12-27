import { promptAction } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { FormatUtils } from '../common/FormatUtils';
import { DownloadEngine, DownloadListener } from '../download/DownloadEngine';
import { DirectUrlProber } from '../protocol/other/OtherDrivesApi';
import {
  DownloadLink,
  DownloadStatus,
  DownloadTaskRecord,
  SharePlatform,
  getPlatformName
} from '../model/ShareModels';
import { PlatformAvatar } from './PlatformAvatar';

@Component
export struct DownloadTab {
  @State tasks: DownloadTaskRecord[] = [];
  @State showAddDirect: boolean = false;
  @State directUrlInput: string = '';
  @State addingDirect: boolean = false;

  private listener: DownloadListener = (list: DownloadTaskRecord[]) => {
    this.tasks = list;
  };

  aboutToAppear(): void {
    DownloadEngine.getInstance().subscribe(this.listener);
  }

  aboutToDisappear(): void {
    DownloadEngine.getInstance().unsubscribe(this.listener);
  }

  private toast(msg: string): void {
    try {
      promptAction.showToast({ message: msg, duration: 2000 });
    } catch {
      // ignore
    }
  }

  private totalSpeed(): number {
    let sum = 0;
    for (let i = 0; i < this.tasks.length; i++) {
      if (this.tasks[i].status === DownloadStatus.DOWNLOADING) {
        sum += this.tasks[i].speedBytesPerSec;
      }
    }
    return sum;
  }

  private activeCount(): number {
    let count = 0;
    for (let i = 0; i < this.tasks.length; i++) {
      const st = this.tasks[i].status;
      if (st === DownloadStatus.DOWNLOADING || st === DownloadStatus.PENDING) {
        count++;
      }
    }
    return count;
  }

  private statusLabel(t: DownloadTaskRecord): string {
    if (t.status === DownloadStatus.DOWNLOADING) {
      const rem = t.totalSize > 0 ? Math.max(0, t.totalSize - t.downloadedSize) : -1;
      const eta = rem > 0 ? ` · 剩余 ${FormatUtils.formatEta(rem, t.speedBytesPerSec)}` : '';
      return `${FormatUtils.formatSpeed(t.speedBytesPerSec)}${eta}`;
    }
    if (t.status === DownloadStatus.PENDING) {
      return '排队等待中…';
    }
    if (t.status === DownloadStatus.PAUSED) {
      return '已暂停';
    }
    if (t.status === DownloadStatus.COMPLETED) {
      return `已完成 · ${FormatUtils.formatTimestamp(t.completedAt)}`;
    }
    return t.errorMessage.length > 0 ? `失败：${t.errorMessage}` : '下载失败';
  }

  private async addDirectTask(): Promise<void> {
    const url = FormatUtils.extractUrlFromText(this.directUrlInput);
    if (url.length === 0) {
      this.toast('请输入有效的 HTTP(S) 直链地址');
      return;
    }
    this.addingDirect = true;
    try {
      const probed = await DirectUrlProber.probe(url);
      const link = new DownloadLink(url, probed.fname, url, probed.fsize);
      DownloadEngine.getInstance().enqueue(link, SharePlatform.DIRECT, url);
      this.directUrlInput = '';
      this.showAddDirect = false;
      this.toast('已加入下载队列');
    } catch (e) {
      this.toast((e as Error).message || '添加下载失败');
    } finally {
      this.addingDirect = false;
    }
  }

  private async exportTask(task: DownloadTaskRecord): Promise<void> {
    try {
      const ctx = getContext(this) as common.UIAbilityContext;
      const uri = await DownloadEngine.getInstance().exportTaskToPublicDownloads(ctx, task);
      if (uri.length > 0) {
        this.toast('已导出到系统文件目录');
      }
    } catch (e) {
      this.toast((e as Error).message || '导出失败');
    }
  }

  build() {
    Stack() {
      Column({ space: 12 }) {
        Row({ space: 8 }) {
          Column({ space: 2 }) {
            Text('下载管理')
              .fontSize(26)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_primary'))
            Text(this.activeCount() > 0
              ? `${this.activeCount()} 个任务进行中 · ${FormatUtils.formatSpeed(this.totalSpeed())}`
              : `共 ${this.tasks.length} 个任务 · 多线程直写分片引擎`)
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Button('+ 直链')
            .height(34)
            .fontSize(12)
            .backgroundColor($r('app.color.brand_primary'))
            .fontColor('#FFFFFF')
            .borderRadius(10)
            .onClick(() => { this.showAddDirect = true; })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 16 })

        if (this.tasks.length > 0) {
          Row({ space: 8 }) {
            Button('全部暂停')
              .height(30)
              .fontSize(12)
              .backgroundColor($r('app.color.card_bg'))
              .fontColor($r('app.color.text_primary'))
              .borderRadius(8)
              .onClick(() => { DownloadEngine.getInstance().pauseAll(); })
            Button('全部开始')
              .height(30)
              .fontSize(12)
              .backgroundColor($r('app.color.card_bg'))
              .fontColor($r('app.color.brand_primary'))
              .borderRadius(8)
              .onClick(() => { DownloadEngine.getInstance().resumeAll(); })
            Blank()
            Button('清理已完成')
              .height(30)
              .fontSize(12)
              .backgroundColor($r('app.color.card_bg'))
              .fontColor($r('app.color.text_secondary'))
              .borderRadius(8)
              .onClick(() => { DownloadEngine.getInstance().clearCompleted(); })
          }
          .width('100%')
          .padding({ left: 16, right: 16 })
        }

        if (this.tasks.length === 0) {
          Column({ space: 8 }) {
            Text('暂无下载任务')
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_secondary'))
            Text('从「解析」或「网盘」页发起下载，或点击右上角「+ 直链」添加任务')
              .fontSize(13)
              .fontColor($r('app.color.text_tertiary'))
              .textAlign(TextAlign.Center)
          }
          .layoutWeight(1)
          .width('100%')
          .padding(32)
          .justifyContent(FlexAlign.Center)
        } else {
          List({ space: 10 }) {
            ForEach(this.tasks, (task: DownloadTaskRecord) => {
              ListItem() {
                Column({ space: 8 }) {
                  Row({ space: 10 }) {
                    PlatformAvatar({ platform: task.platform, avatarSize: 36 })
                    Column({ space: 2 }) {
                      Text(task.fileName)
                        .fontSize(14)
                        .fontWeight(FontWeight.Medium)
                        .fontColor($r('app.color.text_primary'))
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                      Text(`${getPlatformName(task.platform)} · ${FormatUtils.formatBytes(task.downloadedSize)} / ${FormatUtils.formatBytes(task.totalSize)}`)
                        .fontSize(11)
                        .fontColor($r('app.color.text_tertiary'))
                    }
                    .layoutWeight(1)
                    .alignItems(HorizontalAlign.Start)
                  }
                  .width('100%')

                  Progress({
                    value: task.totalSize > 0 ? Math.min(task.downloadedSize, task.totalSize) : (task.status === DownloadStatus.COMPLETED ? 100 : 0),
                    total: task.totalSize > 0 ? task.totalSize : 100,
                    type: ProgressType.Linear
                  })
                    .width('100%')
                    .color(task.status === DownloadStatus.FAILED
                      ? $r('app.color.status_danger')
                      : (task.status === DownloadStatus.COMPLETED ? $r('app.color.status_success') : $r('app.color.brand_primary')))

                  Row({ space: 8 }) {
                    Text(this.statusLabel(task))
                      .fontSize(11)
                      .fontColor(task.status === DownloadStatus.FAILED ? $r('app.color.status_danger') : $r('app.color.text_secondary'))
                      .layoutWeight(1)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })

                    if (task.status === DownloadStatus.DOWNLOADING || task.status === DownloadStatus.PENDING) {
                      Button('暂停')
                        .height(28)
                        .fontSize(11)
                        .backgroundColor($r('app.color.card_bg_elevated'))
                        .fontColor($r('app.color.text_primary'))
                        .onClick(() => { DownloadEngine.getInstance().pauseTask(task.id); })
                    } else if (task.status === DownloadStatus.PAUSED || task.status === DownloadStatus.FAILED) {
                      Button(task.status === DownloadStatus.FAILED ? '重试' : '继续')
                        .height(28)
                        .fontSize(11)
                        .backgroundColor($r('app.color.brand_primary_soft'))
                        .fontColor($r('app.color.brand_primary'))
                        .onClick(() => { DownloadEngine.getInstance().resumeTask(task.id); })
                    } else if (task.status === DownloadStatus.COMPLETED) {
                      Button('导出文件')
                        .height(28)
                        .fontSize(11)
                        .backgroundColor($r('app.color.brand_primary_soft'))
                        .fontColor($r('app.color.brand_primary'))
                        .onClick(() => { this.exportTask(task); })
                    }

                    Button('删除')
                      .height(28)
                      .fontSize(11)
                      .backgroundColor('#20DC2626')
                      .fontColor($r('app.color.status_danger'))
                      .onClick(() => { DownloadEngine.getInstance().removeTask(task.id, true); })
                  }
                  .width('100%')
                }
                .width('100%')
                .padding(14)
                .borderRadius(14)
                .backgroundColor($r('app.color.card_bg'))
              }
            }, (task: DownloadTaskRecord) => `${task.id}_${task.status}_${task.downloadedSize}_${task.speedBytesPerSec}`)
          }
          .layoutWeight(1)
          .width('100%')
          .padding({ left: 16, right: 16, bottom: 16 })
        }
      }
      .width('100%')
      .height('100%')

      if (this.showAddDirect) {
        Column() {
          Column({ space: 12 }) {
            Text('添加直链下载任务')
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_primary'))
              .width('100%')
            TextArea({ placeholder: '输入 HTTP / HTTPS 文件直链地址', text: this.directUrlInput })
              .height(84)
              .fontSize(13)
              .borderRadius(10)
              .backgroundColor($r('app.color.card_bg_elevated'))
              .onChange((v: string) => { this.directUrlInput = v; })
            Row({ space: 10 }) {
              Button('取消')
                .layoutWeight(1)
                .height(40)
                .backgroundColor($r('app.color.card_bg_elevated'))
                .fontColor($r('app.color.text_primary'))
                .onClick(() => { this.showAddDirect = false; })
              Button(this.addingDirect ? '探测中…' : '开始下载')
                .layoutWeight(1)
                .height(40)
                .backgroundColor($r('app.color.brand_primary'))
                .fontColor('#FFFFFF')
                .enabled(!this.addingDirect)
                .onClick(() => { this.addDirectTask(); })
            }
            .width('100%')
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
    }
    .width('100%')
    .height('100%')
  }
}
