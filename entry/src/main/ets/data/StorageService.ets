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
        const def = createDefaultSettings();
        this.settings = {
          themeMode: parsed.themeMode ?? def.themeMode,
          defaultThreads: parsed.defaultThreads ?? def.defaultThreads,
          maxConcurrentTasks: parsed.maxConcurrentTasks ?? def.maxConcurrentTasks,
          clipboardAutoDetect: parsed.clipboardAutoDetect ?? def.clipboardAutoDetect,
          githubMirror: parsed.githubMirror ?? def.githubMirror,
          alipanPreferResourceDrive: parsed.alipanPreferResourceDrive ?? def.alipanPreferResourceDrive
        };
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

  getSettings(): AppSettings {
    return {
      themeMode: this.settings.themeMode,
      defaultThreads: this.settings.defaultThreads,
      maxConcurrentTasks: this.settings.maxConcurrentTasks,
      clipboardAutoDetect: this.settings.clipboardAutoDetect,
      githubMirror: this.settings.githubMirror,
      alipanPreferResourceDrive: this.settings.alipanPreferResourceDrive
    };
  }

  async saveSettings(next: AppSettings): Promise<void> {
    this.settings = next;
    if (this.prefs) {
      await this.prefs.put(KEY_SETTINGS, JSON.stringify(next));
      await this.prefs.flush();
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
