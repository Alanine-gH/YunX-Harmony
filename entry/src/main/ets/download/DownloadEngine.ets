import { fileIo, picker } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { HttpClient } from '../common/HttpClient';
import { FormatUtils } from '../common/FormatUtils';
import { HarmonyFeatureService } from '../common/HarmonyFeatureService';
import { StorageService } from '../data/StorageService';
import { CloudServiceRegistry } from '../protocol/CloudServiceRegistry';
import {
  DownloadChunkState,
  DownloadLink,
  DownloadStatus,
  DownloadTaskRecord,
  SharePlatform
} from '../model/ShareModels';

export type DownloadListener = (tasks: DownloadTaskRecord[]) => void;

interface ProbeResult {
  totalSize: number;
  supportsRange: boolean;
}

interface SpeedTracker {
  lastBytes: number;
  lastTime: number;
}

export class DownloadEngine {
  private static instance: DownloadEngine | null = null;
  private tasks: DownloadTaskRecord[] = [];
  private listeners: Set<DownloadListener> = new Set<DownloadListener>();
  private cancelledIds: Set<string> = new Set<string>();
  private activeIds: Set<string> = new Set<string>();
  private lastPersistAt: number = 0;
  private loaded: boolean = false;

  static getInstance(): DownloadEngine {
    if (DownloadEngine.instance === null) {
      DownloadEngine.instance = new DownloadEngine();
    }
    return DownloadEngine.instance;
  }

  ensureLoaded(): void {
    if (this.loaded) {
      return;
    }
    const saved = StorageService.getInstance().getDownloadTasks();
    for (let i = 0; i < saved.length; i++) {
      if (saved[i].status === DownloadStatus.DOWNLOADING || saved[i].status === DownloadStatus.PENDING) {
        saved[i].status = DownloadStatus.PAUSED;
        saved[i].speedBytesPerSec = 0;
      }
    }
    this.tasks = saved;
    this.loaded = true;
  }

  getTasks(): DownloadTaskRecord[] {
    this.ensureLoaded();
    return this.tasks.map((t: DownloadTaskRecord) => this.cloneTask(t));
  }

  subscribe(listener: DownloadListener): void {
    this.ensureLoaded();
    this.listeners.add(listener);
    listener(this.getTasks());
  }

  unsubscribe(listener: DownloadListener): void {
    this.listeners.delete(listener);
  }

  enqueue(link: DownloadLink, platform: SharePlatform, shareUrl: string = ''): DownloadTaskRecord {
    this.ensureLoaded();
    const storage = StorageService.getInstance();
    const settings = storage.getSettings();
    const safeName = FormatUtils.sanitizeFileName(link.filename);
    const savePath = this.resolveUniquePath(storage.getDownloadsDir(), safeName);
    const hdrObj: Record<string, string> = {};
    link.headers.forEach((v: string, k: string) => {
      hdrObj[k] = v;
    });
    if (link.referer.length > 0 && !hdrObj['Referer']) {
      hdrObj['Referer'] = link.referer;
    }
    const task: DownloadTaskRecord = {
      id: `dl_${Date.now()}_${Math.floor(Math.random() * 100000)}`,
      fileName: safeName,
      url: link.downloadUrl,
      headersJson: JSON.stringify(hdrObj),
      platform: platform,
      shareUrl: shareUrl,
      savePath: savePath,
      totalSize: link.size > 0 ? link.size : -1,
      downloadedSize: 0,
      speedBytesPerSec: 0,
      status: DownloadStatus.PENDING,
      errorMessage: '',
      threads: Math.max(1, Math.min(64, StorageService.getInstance().getThreadsForPlatform(platform))),
      chunks: [],
      cleanupDirFid: link.cleanupDirFid,
      cleanupDriveId: link.cleanupDriveId,
      createdAt: Date.now(),
      completedAt: 0
    };
    this.tasks.unshift(task);
    this.persistAndNotify(true);
    this.scheduleNext();
    return this.cloneTask(task);
  }

  pauseTask(taskId: string): void {
    this.cancelledIds.add(taskId);
    const t = this.findTask(taskId);
    if (t && (t.status === DownloadStatus.DOWNLOADING || t.status === DownloadStatus.PENDING)) {
      t.status = DownloadStatus.PAUSED;
      t.speedBytesPerSec = 0;
      this.persistAndNotify(true);
    }
  }

  resumeTask(taskId: string): void {
    const t = this.findTask(taskId);
    if (!t || t.status === DownloadStatus.COMPLETED || t.status === DownloadStatus.DOWNLOADING) {
      return;
    }
    this.cancelledIds.delete(taskId);
    t.status = DownloadStatus.PENDING;
    t.errorMessage = '';
    this.persistAndNotify(true);
    this.scheduleNext();
  }

  pauseAll(): void {
    for (let i = 0; i < this.tasks.length; i++) {
      const t = this.tasks[i];
      if (t.status === DownloadStatus.DOWNLOADING || t.status === DownloadStatus.PENDING) {
        this.cancelledIds.add(t.id);
        t.status = DownloadStatus.PAUSED;
        t.speedBytesPerSec = 0;
      }
    }
    this.persistAndNotify(true);
  }

  resumeAll(): void {
    for (let i = 0; i < this.tasks.length; i++) {
      const t = this.tasks[i];
      if (t.status === DownloadStatus.PAUSED || t.status === DownloadStatus.FAILED) {
        this.cancelledIds.delete(t.id);
        t.status = DownloadStatus.PENDING;
        t.errorMessage = '';
      }
    }
    this.persistAndNotify(true);
    this.scheduleNext();
  }

  removeTask(taskId: string, deleteFile: boolean = false): void {
    this.cancelledIds.add(taskId);
    const target = this.findTask(taskId);
    if (target && deleteFile && target.savePath.length > 0) {
      try {
        if (fileIo.accessSync(target.savePath)) {
          fileIo.unlinkSync(target.savePath);
        }
      } catch {
        // ignore unlink error
      }
    }
    this.tasks = this.tasks.filter((t: DownloadTaskRecord) => t.id !== taskId);
    this.persistAndNotify(true);
  }

  clearCompleted(): void {
    this.tasks = this.tasks.filter((t: DownloadTaskRecord) => t.status !== DownloadStatus.COMPLETED);
    this.persistAndNotify(true);
  }

  async exportTaskToPublicDownloads(context: common.UIAbilityContext, task: DownloadTaskRecord): Promise<string> {
    if (!fileIo.accessSync(task.savePath)) {
      throw new Error('本地文件不存在，无法导出');
    }
    const saveOptions = new picker.DocumentSaveOptions();
    saveOptions.newFileNames = [task.fileName];
    const docPicker = new picker.DocumentViewPicker(context);
    const uris = await docPicker.save(saveOptions);
    if (!uris || uris.length === 0) {
      return '';
    }
    const destUri = uris[0];
    const src = fileIo.openSync(task.savePath, fileIo.OpenMode.READ_ONLY);
    const dst = fileIo.openSync(destUri, fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
    try {
      const buf = new ArrayBuffer(256 * 1024);
      let offset = 0;
      while (true) {
        const readLen = fileIo.readSync(src.fd, buf, { offset: offset });
        if (readLen <= 0) {
          break;
        }
        fileIo.writeSync(dst.fd, buf, { length: readLen });
        offset += readLen;
      }
    } finally {
      fileIo.closeSync(src);
      fileIo.closeSync(dst);
    }
    return destUri;
  }

  private scheduleNext(): void {
    const maxConcurrent = Math.max(1, StorageService.getInstance().getSettings().maxConcurrentTasks);
    while (this.activeIds.size < maxConcurrent) {
      const next = this.tasks.find((t: DownloadTaskRecord) => t.status === DownloadStatus.PENDING && !this.activeIds.has(t.id));
      if (!next) {
        break;
      }
      this.activeIds.add(next.id);
      HarmonyFeatureService.getInstance().startDownloadBackgroundTask();
      this.runTask(next);
    }
    if (this.activeIds.size === 0) {
      HarmonyFeatureService.getInstance().stopDownloadBackgroundTask();
    }
  }

  private async sleepMs(ms: number): Promise<void> {
    return new Promise<void>((resolve: () => void) => {
      setTimeout(() => { resolve(); }, ms);
    });
  }

  private async executeWithRetry(task: DownloadTaskRecord): Promise<void> {
    const maxRetries = Math.max(0, Math.min(10, StorageService.getInstance().getSettings().downloadRetryCount));
    let attempt = 0;
    while (true) {
      try {
        await this.executeTask(task);
        return;
      } catch (err) {
        if (this.cancelledIds.has(task.id)) {
          return;
        }
        if (attempt >= maxRetries) {
          throw err as Error;
        }
        attempt++;
        const delay = Math.min(8000, attempt * 1500);
        task.errorMessage = `下载中断，正在第 ${attempt}/${maxRetries} 次自动重试…`;
        StorageService.getInstance().addDiagnosticLog('DownloadRetry', `${task.fileName} attempt=${attempt}: ${(err as Error).message}`);
        this.persistAndNotify(false);
        await this.sleepMs(delay);
        if (this.cancelledIds.has(task.id)) {
          return;
        }
      }
    }
  }

  private runTask(task: DownloadTaskRecord): void {
    this.executeWithRetry(task)
      .catch((err: Error) => {
        if (!this.cancelledIds.has(task.id)) {
          task.status = DownloadStatus.FAILED;
          task.speedBytesPerSec = 0;
          task.errorMessage = err.message.length > 0 ? err.message : '下载失败';
          StorageService.getInstance().addDiagnosticLog('DownloadFail', `${task.fileName}: ${task.errorMessage}`);
          this.persistAndNotify(true);
        }
      })
      .finally(() => {
        this.activeIds.delete(task.id);
        this.scheduleNext();
      });
  }

  private async executeTask(task: DownloadTaskRecord): Promise<void> {
    this.cancelledIds.delete(task.id);
    task.status = DownloadStatus.DOWNLOADING;
    task.errorMessage = '';
    this.persistAndNotify(true);

    const baseHeaders = this.parseHeaders(task.headersJson);
    const probe = await this.probeUrl(task.url, baseHeaders, task.totalSize);
    if (probe.totalSize > 0) {
      task.totalSize = probe.totalSize;
    }
    if (this.cancelledIds.has(task.id)) {
      return;
    }

    const useMultiChunk = probe.supportsRange && task.totalSize >= 2 * 1024 * 1024 && task.threads > 1;
    const speedState: SpeedTracker = { lastBytes: task.downloadedSize, lastTime: Date.now() };
    const timerId = setInterval(() => {
      if (task.status !== DownloadStatus.DOWNLOADING) {
        return;
      }
      const now = Date.now();
      const dt = (now - speedState.lastTime) / 1000;
      if (dt >= 0.4) {
        const delta = Math.max(0, task.downloadedSize - speedState.lastBytes);
        const inst = delta / dt;
        task.speedBytesPerSec = task.speedBytesPerSec > 0 ? Math.round(task.speedBytesPerSec * 0.4 + inst * 0.6) : Math.round(inst);
        speedState.lastBytes = task.downloadedSize;
        speedState.lastTime = now;
        this.persistAndNotify(false);
        HarmonyFeatureService.getInstance().publishDownloadProgress(
          task.fileName,
          task.downloadedSize,
          task.totalSize,
          task.speedBytesPerSec,
          this.activeIds.size
        );
        HarmonyFeatureService.getInstance().refreshServiceCards(this.activeIds.size, task.speedBytesPerSec);
      }
    }, 500);

    try {
      if (useMultiChunk) {
        await this.downloadMultiChunk(task, baseHeaders);
      } else {
        await this.downloadSingleStream(task, baseHeaders);
      }
      if (this.cancelledIds.has(task.id)) {
        return;
      }
      task.status = DownloadStatus.COMPLETED;
      task.speedBytesPerSec = 0;
      if (task.totalSize > 0) {
        task.downloadedSize = task.totalSize;
      }
      task.completedAt = Date.now();
      this.persistAndNotify(true);
      StorageService.getInstance().addDiagnosticLog('Download', `Completed: ${task.fileName} (${task.totalSize}B)`);
      HarmonyFeatureService.getInstance().publishDownloadCompleted(task.fileName);
      HarmonyFeatureService.getInstance().triggerHaptic('success');
      if (task.cleanupDirFid.length > 0) {
        CloudServiceRegistry.getInstance().cleanupTempFile(task.platform, task.cleanupDirFid, task.cleanupDriveId);
      }
    } finally {
      clearInterval(timerId);
    }
  }

  private async probeUrl(url: string, headers: Map<string, string>, knownSize: number): Promise<ProbeResult> {
    const rangeHdr = new Map<string, string>();
    headers.forEach((v: string, k: string) => { rangeHdr.set(k, v); });
    rangeHdr.set('Range', 'bytes=0-0');
    try {
      const resp = await HttpClient.get(url, rangeHdr, 15000);
      if (resp.statusCode === 206) {
        const cr = resp.getHeader('content-range');
        const m = cr.match(/\/(\d+)$/);
        const total = m && m[1] ? Number(m[1]) : knownSize;
        return { totalSize: total > 0 ? total : knownSize, supportsRange: true };
      }
      if (resp.statusCode >= 400) {
        throw new Error(`服务端拒绝下载请求 (HTTP ${resp.statusCode})`);
      }
      const cl = Number(resp.getHeader('content-length') || '-1');
      return { totalSize: cl > 0 ? cl : knownSize, supportsRange: false };
    } catch (e) {
      if ((e as Error).message.includes('HTTP')) {
        throw e as Error;
      }
      return { totalSize: knownSize, supportsRange: false };
    }
  }

  private async downloadMultiChunk(task: DownloadTaskRecord, baseHeaders: Map<string, string>): Promise<void> {
    if (task.chunks.length === 0) {
      const count = Math.min(task.threads, 8);
      const partSize = Math.ceil(task.totalSize / count);
      const planned: DownloadChunkState[] = [];
      for (let i = 0; i < count; i++) {
        const start = i * partSize;
        if (start >= task.totalSize) {
          break;
        }
        const end = Math.min(task.totalSize - 1, start + partSize - 1);
        planned.push({ index: i, start: start, end: end, downloaded: 0 });
      }
      task.chunks = planned;
    }

    const file = fileIo.openSync(task.savePath, fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE);
    try {
      const workers: Promise<void>[] = [];
      for (let i = 0; i < task.chunks.length; i++) {
        const chunk = task.chunks[i];
        const targetLen = chunk.end - chunk.start + 1;
        if (chunk.downloaded >= targetLen) {
          continue;
        }
        workers.push(this.downloadOneChunk(task, chunk, file.fd, baseHeaders));
      }
      await Promise.all(workers);
    } finally {
      fileIo.closeSync(file);
    }
  }

  private async downloadOneChunk(
    task: DownloadTaskRecord,
    chunk: DownloadChunkState,
    fd: number,
    baseHeaders: Map<string, string>
  ): Promise<void> {
    const rangeStart = chunk.start + chunk.downloaded;
    const hdr = new Map<string, string>();
    baseHeaders.forEach((v: string, k: string) => { hdr.set(k, v); });
    hdr.set('Range', `bytes=${rangeStart}-${chunk.end}`);
    let writeOffset = rangeStart;
    const status = await HttpClient.streamDownload({
      url: task.url,
      headers: hdr,
      timeoutMs: 60000,
      onData: (buf: ArrayBuffer) => {
        if (this.cancelledIds.has(task.id)) {
          return;
        }
        fileIo.writeSync(fd, buf, { offset: writeOffset });
        writeOffset += buf.byteLength;
        chunk.downloaded += buf.byteLength;
        task.downloadedSize += buf.byteLength;
      }
    });
    if (!this.cancelledIds.has(task.id) && status >= 400) {
      throw new Error(`分片 #${chunk.index} 下载失败 (HTTP ${status})`);
    }
  }

  private async downloadSingleStream(task: DownloadTaskRecord, baseHeaders: Map<string, string>): Promise<void> {
    task.downloadedSize = 0;
    task.chunks = [];
    const file = fileIo.openSync(task.savePath, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
    let writeOffset = 0;
    try {
      const status = await HttpClient.streamDownload({
        url: task.url,
        headers: baseHeaders,
        timeoutMs: 60000,
        onHeaders: (_code: number, hdrs: Map<string, string>) => {
          const cl = Number(hdrs.get('content-length') ?? '-1');
          if (cl > 0 && task.totalSize <= 0) {
            task.totalSize = cl;
          }
        },
        onData: (buf: ArrayBuffer) => {
          if (this.cancelledIds.has(task.id)) {
            return;
          }
          fileIo.writeSync(file.fd, buf, { offset: writeOffset });
          writeOffset += buf.byteLength;
          task.downloadedSize += buf.byteLength;
        }
      });
      if (!this.cancelledIds.has(task.id) && status >= 400) {
        throw new Error(`直连下载失败 (HTTP ${status})`);
      }
    } finally {
      fileIo.closeSync(file);
    }
  }

  private parseHeaders(jsonStr: string): Map<string, string> {
    const map = new Map<string, string>();
    if (jsonStr.trim().length === 0) {
      return map;
    }
    try {
      const obj = JSON.parse(jsonStr) as Record<string, string>;
      const keys = Object.keys(obj);
      for (let i = 0; i < keys.length; i++) {
        map.set(keys[i], String(obj[keys[i]]));
      }
    } catch {
      // ignore malformed headers
    }
    return map;
  }

  private resolveUniquePath(dir: string, fileName: string): string {
    const dot = fileName.lastIndexOf('.');
    const stem = dot > 0 ? fileName.slice(0, dot) : fileName;
    const ext = dot > 0 ? fileName.slice(dot) : '';
    let candidate = `${dir}/${fileName}`;
    let idx = 1;
    while (idx < 999) {
      let exists = false;
      try {
        exists = fileIo.accessSync(candidate);
      } catch {
        exists = false;
      }
      if (!exists) {
        return candidate;
      }
      candidate = `${dir}/${stem} (${idx})${ext}`;
      idx++;
    }
    return `${dir}/${stem}_${Date.now()}${ext}`;
  }

  private findTask(id: string): DownloadTaskRecord | undefined {
    return this.tasks.find((t: DownloadTaskRecord) => t.id === id);
  }

  private cloneTask(t: DownloadTaskRecord): DownloadTaskRecord {
    return {
      id: t.id,
      fileName: t.fileName,
      url: t.url,
      headersJson: t.headersJson,
      platform: t.platform,
      shareUrl: t.shareUrl,
      savePath: t.savePath,
      totalSize: t.totalSize,
      downloadedSize: t.downloadedSize,
      speedBytesPerSec: t.speedBytesPerSec,
      status: t.status,
      errorMessage: t.errorMessage,
      threads: t.threads,
      chunks: t.chunks.slice(),
      cleanupDirFid: t.cleanupDirFid,
      cleanupDriveId: t.cleanupDriveId,
      createdAt: t.createdAt,
      completedAt: t.completedAt
    };
  }

  private persistAndNotify(forcePersist: boolean): void {
    const now = Date.now();
    if (forcePersist || (now - this.lastPersistAt) >= 1500) {
      StorageService.getInstance().saveDownloadTasks(this.tasks);
      this.lastPersistAt = now;
    }
    const snapshot = this.tasks.map((t: DownloadTaskRecord) => this.cloneTask(t));
    this.listeners.forEach((fn: DownloadListener) => {
      fn(snapshot);
    });
  }
}
