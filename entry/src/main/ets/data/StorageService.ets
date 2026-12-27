import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { fileIo } from '@kit.CoreFileKit';
import { CryptoUtils } from '../common/CryptoUtils';
import {
  AccountRecord,
  AppSettings,
  BookmarkItem,
  createDefaultSettings,
  DownloadTaskRecord,
  LinkHistoryItem,
  SharePlatform
} from '../model/ShareModels';

const PREFS_NAME = 'yunx_harmony_prefs';
const KEY_SETTINGS = 'app_settings_v1';

export class StorageService {
  private static instance: StorageService | null = null;
  private prefs: preferences.Preferences | null = null;
  private filesDir: string = '';
  private downloadsDir: string = '';
  private accounts: AccountRecord[] = [];
  private bookmarks: BookmarkItem[] = [];
  private history: LinkHistoryItem[] = [];
  private tasks: DownloadTaskRecord[] = [];
  private settings: AppSettings = createDefaultSettings();
  private initialized: boolean = false;

  static getInstance(): StorageService {
    if (StorageService.instance === null) {
      StorageService.instance = new StorageService();
    }
    return StorageService.instance;
  }

  async init(context: common.UIAbilityContext): Promise<void> {
    if (this.initialized) {
      return;
    }
    this.filesDir = context.filesDir;
    this.downloadsDir = `${this.filesDir}/downloads`;
    this.ensureDir(this.downloadsDir);
    try {
      this.prefs = await preferences.getPreferences(context, PREFS_NAME);
      const rawSettings = await this.prefs.get(KEY_SETTINGS, '') as string;
      if (rawSettings.length > 0) {
        const parsed = JSON.parse(rawSettings) as Partial<AppSettings>;
        this.settings = StorageService.mergeSettings(parsed);
      }
    } catch {
      this.settings = createDefaultSettings();
    }
    this.accounts = this.readJsonArray<AccountRecord>('accounts_v1.json');
    this.bookmarks = this.readJsonArray<BookmarkItem>('bookmarks_v1.json');
    this.history = this.readJsonArray<LinkHistoryItem>('history_v1.json');
    this.tasks = this.readJsonArray<DownloadTaskRecord>('downloads_v1.json');
    this.initialized = true;
  }

  getDownloadsDir(): string {
    return this.downloadsDir;
  }

  getFilesDir(): string {
    return this.filesDir;
  }

  static mergeSettings(parsed: Partial<AppSettings>): AppSettings {
    const def = createDefaultSettings();
    const pThreads: Record<string, number> = {};
    const defPtKeys = Object.keys(def.platformThreads);
    for (let i = 0; i < defPtKeys.length; i++) {
      pThreads[defPtKeys[i]] = def.platformThreads[defPtKeys[i]];
    }
    if (parsed.platformThreads !== undefined) {
      const ptKeys = Object.keys(parsed.platformThreads);
      for (let i = 0; i < ptKeys.length; i++) {
        pThreads[ptKeys[i]] = parsed.platformThreads[ptKeys[i]];
      }
    }
    pThreads['xunlei'] = 8;
    const linkMap: Record<string, boolean> = {};
    const defLmKeys = Object.keys(def.linkOpenMap);
    for (let i = 0; i < defLmKeys.length; i++) {
      linkMap[defLmKeys[i]] = def.linkOpenMap[defLmKeys[i]];
    }
    if (parsed.linkOpenMap !== undefined) {
      const lmKeys = Object.keys(parsed.linkOpenMap);
      for (let i = 0; i < lmKeys.length; i++) {
        linkMap[lmKeys[i]] = parsed.linkOpenMap[lmKeys[i]];
      }
    }
    return {
      themeMode: parsed.themeMode ?? def.themeMode,
      themeSeedHex: parsed.themeSeedHex ?? def.themeSeedHex,
      appLanguage: parsed.appLanguage ?? def.appLanguage,
      reduceMotion: parsed.reduceMotion ?? def.reduceMotion,
      fileNameMultiLine: parsed.fileNameMultiLine ?? def.fileNameMultiLine,
      cloudThumbnails: parsed.cloudThumbnails ?? def.cloudThumbnails,
      hideUnloggedDrives: parsed.hideUnloggedDrives ?? def.hideUnloggedDrives,
      driveOrder: parsed.driveOrder ?? def.driveOrder,
      videoImageInfiniteScroll: parsed.videoImageInfiniteScroll ?? def.videoImageInfiniteScroll,
      defaultThreads: parsed.defaultThreads ?? def.defaultThreads,
      platformThreads: pThreads,
      maxConcurrentTasks: parsed.maxConcurrentTasks ?? def.maxConcurrentTasks,
      downloadSpeedLimitKbps: parsed.downloadSpeedLimitKbps ?? def.downloadSpeedLimitKbps,
      downloadRetryCount: parsed.downloadRetryCount ?? def.downloadRetryCount,
      keepDownloadWhenLocked: parsed.keepDownloadWhenLocked ?? def.keepDownloadWhenLocked,
      notificationShowSpeed: parsed.notificationShowSpeed ?? def.notificationShowSpeed,
      quarkNoSaveDownload: parsed.quarkNoSaveDownload ?? def.quarkNoSaveDownload,
      alipanPreferResourceDrive: parsed.alipanPreferResourceDrive ?? def.alipanPreferResourceDrive,
      baiduDownloadMode: parsed.baiduDownloadMode ?? def.baiduDownloadMode,
      baiduP2pWorkers: parsed.baiduP2pWorkers ?? def.baiduP2pWorkers,
      baiduP2pSlowSeconds: parsed.baiduP2pSlowSeconds ?? def.baiduP2pSlowSeconds,
      baiduP2pSlowKbps: parsed.baiduP2pSlowKbps ?? def.baiduP2pSlowKbps,
      baiduP2pMinRemainKb: parsed.baiduP2pMinRemainKb ?? def.baiduP2pMinRemainKb,
      multiAccountDownload: parsed.multiAccountDownload ?? def.multiAccountDownload,
      multiSourceDownload: parsed.multiSourceDownload ?? def.multiSourceDownload,
      batchDownloadFolderEnabled: parsed.batchDownloadFolderEnabled ?? def.batchDownloadFolderEnabled,
      mediaNamingDetailed: parsed.mediaNamingDetailed ?? def.mediaNamingDetailed,
      clipboardAutoDetect: parsed.clipboardAutoDetect ?? def.clipboardAutoDetect,
      githubMirror: parsed.githubMirror ?? def.githubMirror,
      acceptPrereleaseUpdate: parsed.acceptPrereleaseUpdate ?? def.acceptPrereleaseUpdate,
      proxyMode: parsed.proxyMode ?? def.proxyMode,
      proxyHost: parsed.proxyHost ?? def.proxyHost,
      proxyPort: parsed.proxyPort ?? def.proxyPort,
      ignoreSslCert: parsed.ignoreSslCert ?? def.ignoreSslCert,
      linkOpenMap: linkMap,
      diagnosticMode: parsed.diagnosticMode ?? def.diagnosticMode,
      downloadDebug: parsed.downloadDebug ?? def.downloadDebug,
      fullFileSha256: parsed.fullFileSha256 ?? def.fullFileSha256,
      harmonyLiveNotification: parsed.harmonyLiveNotification ?? def.harmonyLiveNotification,
      harmonyContinuationEnabled: parsed.harmonyContinuationEnabled ?? def.harmonyContinuationEnabled,
      biometricLockEnabled: parsed.biometricLockEnabled ?? def.biometricLockEnabled,
      hapticsEnabled: parsed.hapticsEnabled ?? def.hapticsEnabled
    };
  }

  getThreadsForPlatform(platform: SharePlatform): number {
    if (platform === SharePlatform.XUNLEI) {
      return 8;
    }
    const custom = this.settings.platformThreads[platform];
    if (custom !== undefined && custom >= 1) {
      return Math.min(64, Math.max(1, custom));
    }
    return Math.min(64, Math.max(1, this.settings.defaultThreads));
  }

  private diagnosticLogs: string[] = [];

  addDiagnosticLog(tag: string, msg: string): void {
    if (!this.settings.diagnosticMode && !this.settings.downloadDebug) {
      return;
    }
    const ts = new Date().toISOString();
    this.diagnosticLogs.unshift(`[${ts}] [${tag}] ${msg}`);
    if (this.diagnosticLogs.length > 300) {
      this.diagnosticLogs = this.diagnosticLogs.slice(0, 300);
    }
  }

  getDiagnosticReport(): string {
    const lines: string[] = [
      '=== YunX-Harmony Diagnostic Report ===',
      `Time: ${new Date().toISOString()}`,
      `Accounts: ${this.accounts.length}`,
      `History: ${this.history.length}, Bookmarks: ${this.bookmarks.length}`,
      `Downloads: ${this.tasks.length}`,
      `Settings: threads=${this.settings.defaultThreads}, concurrent=${this.settings.maxConcurrentTasks}, baiduMode=${this.settings.baiduDownloadMode}, proxy=${this.settings.proxyMode}`,
      '--- Logs ---'
    ];
    for (let i = 0; i < this.diagnosticLogs.length; i++) {
      lines.push(this.diagnosticLogs[i]);
    }
    return lines.join('\n');
  }

  clearDiagnosticLogs(): void {
    this.diagnosticLogs = [];
  }

  getSettings(): AppSettings {
    return StorageService.mergeSettings(this.settings);
  }

  async saveSettings(next: AppSettings): Promise<void> {
    this.settings = StorageService.mergeSettings(next);
    if (this.prefs) {
      try {
        await this.prefs.put(KEY_SETTINGS, JSON.stringify(this.settings));
        await this.prefs.flush();
      } catch {
        // ignore preferences write error
      }
    }
  }

  // ---------- Accounts (Multi-Account Directory) ----------
  getAllAccounts(): AccountRecord[] {
    return this.accounts.slice();
  }

  getAccountsByPlatform(platform: SharePlatform): AccountRecord[] {
    const list = this.accounts.filter((a: AccountRecord) => a.platform === platform);
    list.sort((a: AccountRecord, b: AccountRecord) => {
      if (a.isPrimary !== b.isPrimary) {
        return a.isPrimary ? -1 : 1;
      }
      return b.updatedAt - a.updatedAt;
    });
    return list;
  }

  getPrimaryAccount(platform: SharePlatform): AccountRecord | null {
    const list = this.getAccountsByPlatform(platform);
    return list.length > 0 ? list[0] : null;
  }

  upsertAccount(record: AccountRecord): void {
    const samePlatform = this.accounts.filter((a: AccountRecord) => a.platform === record.platform);
    const idx = this.accounts.findIndex((a: AccountRecord) => a.id === record.id);
    const shouldBePrimary = record.isPrimary || samePlatform.length === 0;
    const normalized: AccountRecord = {
      id: record.id,
      platform: record.platform,
      userId: record.userId,
      nickname: record.nickname,
      credential: record.credential,
      refreshToken: record.refreshToken,
      defaultDriveId: record.defaultDriveId,
      resourceDriveId: record.resourceDriveId,
      deviceId: record.deviceId,
      isPrimary: shouldBePrimary,
      remark: record.remark,
      updatedAt: record.updatedAt
    };
    if (shouldBePrimary) {
      for (let i = 0; i < this.accounts.length; i++) {
        if (this.accounts[i].platform === record.platform) {
          this.accounts[i].isPrimary = false;
        }
      }
    }
    if (idx >= 0) {
      this.accounts[idx] = normalized;
    } else {
      this.accounts.push(normalized);
    }
    this.writeJsonFile('accounts_v1.json', this.accounts);
  }

  setPrimaryAccount(platform: SharePlatform, accountId: string): void {
    for (let i = 0; i < this.accounts.length; i++) {
      if (this.accounts[i].platform === platform) {
        this.accounts[i].isPrimary = this.accounts[i].id === accountId;
      }
    }
    this.writeJsonFile('accounts_v1.json', this.accounts);
  }

  renameAccountRemark(accountId: string, remark: string): void {
    for (let i = 0; i < this.accounts.length; i++) {
      if (this.accounts[i].id === accountId) {
        this.accounts[i].remark = remark.trim();
        break;
      }
    }
    this.writeJsonFile('accounts_v1.json', this.accounts);
  }

  removeAccount(accountId: string): void {
    const target = this.accounts.find((a: AccountRecord) => a.id === accountId);
    this.accounts = this.accounts.filter((a: AccountRecord) => a.id !== accountId);
    if (target && target.isPrimary) {
      const remaining = this.getAccountsByPlatform(target.platform);
      if (remaining.length > 0) {
        this.setPrimaryAccount(target.platform, remaining[0].id);
        return;
      }
    }
    this.writeJsonFile('accounts_v1.json', this.accounts);
  }

  async exportEncryptedBackup(password: string): Promise<string> {
    const raw = JSON.stringify({
      version: 1,
      exportedAt: Date.now(),
      accounts: this.accounts,
      bookmarks: this.bookmarks
    });
    return CryptoUtils.encryptAesGcm(raw, password);
  }

  async importEncryptedBackup(cipherJson: string, password: string): Promise<number> {
    const plain = await CryptoUtils.decryptAesGcm(cipherJson, password);
    const parsed = JSON.parse(plain) as Record<string, Object>;
    const importedAccounts = (parsed['accounts'] as AccountRecord[]) ?? [];
    let count = 0;
    for (let i = 0; i < importedAccounts.length; i++) {
      const item = importedAccounts[i];
      if (item && item.id && item.platform) {
        this.upsertAccount(item);
        count++;
      }
    }
    const importedBookmarks = (parsed['bookmarks'] as BookmarkItem[]) ?? [];
    for (let i = 0; i < importedBookmarks.length; i++) {
      const bm = importedBookmarks[i];
      if (bm && bm.url) {
        this.addBookmark(bm);
      }
    }
    return count;
  }

  // ---------- Bookmarks ----------
  getBookmarks(): BookmarkItem[] {
    return this.bookmarks.slice();
  }

  addBookmark(item: BookmarkItem): void {
    this.bookmarks = this.bookmarks.filter((b: BookmarkItem) => b.url !== item.url);
    this.bookmarks.unshift(item);
    this.writeJsonFile('bookmarks_v1.json', this.bookmarks);
  }

  removeBookmark(id: string): void {
    this.bookmarks = this.bookmarks.filter((b: BookmarkItem) => b.id !== id);
    this.writeJsonFile('bookmarks_v1.json', this.bookmarks);
  }

  // ---------- Link History ----------
  getHistory(): LinkHistoryItem[] {
    return this.history.slice();
  }

  recordHistory(item: LinkHistoryItem): void {
    this.history = this.history.filter((h: LinkHistoryItem) => h.url !== item.url);
    this.history.unshift(item);
    if (this.history.length > 80) {
      this.history = this.history.slice(0, 80);
    }
    this.writeJsonFile('history_v1.json', this.history);
  }

  clearHistory(): void {
    this.history = [];
    this.writeJsonFile('history_v1.json', this.history);
  }

  // ---------- Download Tasks ----------
  getDownloadTasks(): DownloadTaskRecord[] {
    return this.tasks.slice();
  }

  saveDownloadTasks(next: DownloadTaskRecord[]): void {
    this.tasks = next.slice();
    this.writeJsonFile('downloads_v1.json', this.tasks);
  }

  private ensureDir(path: string): void {
    try {
      if (!fileIo.accessSync(path)) {
        fileIo.mkdirSync(path, true);
      }
    } catch {
      try {
        fileIo.mkdirSync(path, true);
      } catch {
        // already exists
      }
    }
  }

  private readJsonArray<T>(fileName: string): T[] {
    if (this.filesDir.length === 0) {
      return [];
    }
    const fullPath = `${this.filesDir}/${fileName}`;
    try {
      if (!fileIo.accessSync(fullPath)) {
        return [];
      }
      const text = fileIo.readTextSync(fullPath);
      const parsed = JSON.parse(text) as T[];
      return Array.isArray(parsed) ? parsed : [];
    } catch {
      return [];
    }
  }

  private writeJsonFile(fileName: string, data: Object): void {
    if (this.filesDir.length === 0) {
      return;
    }
    const fullPath = `${this.filesDir}/${fileName}`;
    try {
      const file = fileIo.openSync(fullPath, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
      try {
        fileIo.writeSync(file.fd, JSON.stringify(data));
      } finally {
        fileIo.closeSync(file);
      }
    } catch {
      // ignore write failure
    }
  }
}
