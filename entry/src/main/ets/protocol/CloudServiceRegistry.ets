import { StorageService } from '../data/StorageService';
import {
  AccountRecord,
  DownloadLink,
  ParsedShare,
  QuotaInfo,
  ShareExpire,
  ShareFile,
  ShareInfo,
  SharePlatform,
  ShareSession,
  getPlatformName
} from '../model/ShareModels';
import { AlipanApi } from './alipan/AlipanApi';
import { QuarkUcApi } from './quark/QuarkUcApi';
import { Pan123Api } from './pan123/Pan123Api';
import { BaiduApi } from './baidu/BaiduApi';
import { DirectUrlProber, GitHubApi, GuangYaApi, Pan115Api, platformRootDir } from './other/OtherDrivesApi';

export interface ResolveResult {
  session: ShareSession;
  files: ShareFile[];
}

export class CloudServiceRegistry {
  private static instance: CloudServiceRegistry | null = null;
  readonly alipan: AlipanApi = new AlipanApi();
  readonly quark: QuarkUcApi = new QuarkUcApi(SharePlatform.QUARK);
  readonly uc: QuarkUcApi = new QuarkUcApi(SharePlatform.UC);
  readonly pan123: Pan123Api = new Pan123Api();
  readonly baidu: BaiduApi = new BaiduApi();
  readonly github: GitHubApi = new GitHubApi();
  readonly guangya: GuangYaApi = new GuangYaApi();
  readonly pan115: Pan115Api = new Pan115Api();

  static getInstance(): CloudServiceRegistry {
    if (CloudServiceRegistry.instance === null) {
      CloudServiceRegistry.instance = new CloudServiceRegistry();
    }
    return CloudServiceRegistry.instance;
  }

  // ---------- Alipan auto-refresh & resourceDriveId backfill ----------
  async ensureValidAlipanAccount(): Promise<AccountRecord> {
    const storage = StorageService.getInstance();
    let acc = storage.getPrimaryAccount(SharePlatform.ALIPAN);
    if (acc === null) {
      throw new Error('请先在「网盘」页登录阿里云盘账号');
    }
    const age = Date.now() - acc.updatedAt;
    const needRefresh = acc.refreshToken.length > 0 && (acc.credential.length === 0 || age >= 90 * 60 * 1000);
    if (needRefresh) {
      try {
        const refreshed = await this.alipan.refreshToken(acc.refreshToken);
        acc = {
          id: acc.id,
          platform: SharePlatform.ALIPAN,
          userId: refreshed.userId.length > 0 ? refreshed.userId : acc.userId,
          nickname: refreshed.nickname.length > 0 ? refreshed.nickname : acc.nickname,
          credential: refreshed.accessToken,
          refreshToken: refreshed.refreshToken,
          defaultDriveId: refreshed.defaultDriveId.length > 0 ? refreshed.defaultDriveId : acc.defaultDriveId,
          resourceDriveId: refreshed.resourceDriveId.length > 0 ? refreshed.resourceDriveId : acc.resourceDriveId,
          deviceId: acc.deviceId,
          isPrimary: acc.isPrimary,
          remark: acc.remark,
          updatedAt: Date.now()
        };
        storage.upsertAccount(acc);
      } catch {
        // keep existing accessToken if refresh fails transiently
      }
    }
    if (acc.resourceDriveId.length === 0 || acc.defaultDriveId.length === 0 || acc.userId.length === 0) {
      try {
        const info = await this.alipan.getUserInfo(acc.credential);
        acc = {
          id: acc.id,
          platform: SharePlatform.ALIPAN,
          userId: acc.userId.length > 0 ? acc.userId : info.userId,
          nickname: (acc.nickname.length === 0 || acc.nickname === '阿里云盘用户') ? info.nickname : acc.nickname,
          credential: acc.credential,
          refreshToken: acc.refreshToken,
          defaultDriveId: acc.defaultDriveId.length > 0 ? acc.defaultDriveId : (info.defaultDriveId.length > 0 ? info.defaultDriveId : info.backupDriveId),
          resourceDriveId: acc.resourceDriveId.length > 0 ? acc.resourceDriveId : info.resourceDriveId,
          deviceId: acc.deviceId,
          isPrimary: acc.isPrimary,
          remark: acc.remark,
          updatedAt: acc.updatedAt
        };
        storage.upsertAccount(acc);
      } catch {
        // ignore backfill error
      }
    }
    return acc;
  }

  async loginWithCredential(platform: SharePlatform, rawInput: string): Promise<AccountRecord> {
    const trimmed = rawInput.trim();
    if (trimmed.length === 0) {
      throw new Error('请输入有效的登录凭据');
    }
    const storage = StorageService.getInstance();
    if (platform === SharePlatform.ALIPAN) {
      return await this.loginAlipan(trimmed);
    }
    let nickname = `${getPlatformName(platform)}用户`;
    let userId = `${platform}_${Date.now()}`;
    if (platform === SharePlatform.QUARK) {
      nickname = await this.quark.fetchNickname(trimmed);
      userId = `quark_${nickname}`;
    } else if (platform === SharePlatform.UC) {
      nickname = await this.uc.fetchNickname(trimmed);
      userId = `uc_${nickname}`;
    } else if (platform === SharePlatform.PAN123) {
      nickname = await this.pan123.fetchNickname(trimmed);
      userId = `pan123_${nickname}`;
    } else if (platform === SharePlatform.BAIDU) {
      nickname = await this.baidu.fetchNickname(trimmed);
      userId = `baidu_${nickname}`;
    }
    const existingCount = storage.getAccountsByPlatform(platform).length;
    const record: AccountRecord = {
      id: `${platform}:${userId}`,
      platform: platform,
      userId: userId,
      nickname: nickname,
      credential: trimmed,
      refreshToken: '',
      defaultDriveId: '',
      resourceDriveId: '',
      deviceId: '',
      isPrimary: existingCount === 0,
      remark: '',
      updatedAt: Date.now()
    };
    storage.upsertAccount(record);
    return record;
  }

  private async loginAlipan(rawInput: string): Promise<AccountRecord> {
    let accessToken = '';
    let refreshToken = '';
    let defaultDriveId = '';
    let resourceDriveId = '';
    let userId = '';
    let nickname = '';
    if (rawInput.startsWith('{')) {
      const obj = JSON.parse(rawInput) as Record<string, Object>;
      accessToken = String(obj['access_token'] ?? '');
      refreshToken = String(obj['refresh_token'] ?? '');
      defaultDriveId = String(obj['default_drive_id'] ?? '');
      resourceDriveId = String(obj['resource_drive_id'] ?? '');
      userId = String(obj['user_id'] ?? '');
      nickname = String(obj['nick_name'] ?? obj['user_name'] ?? '');
    } else if (rawInput.split('.').length === 3) {
      accessToken = AlipanApi.cleanToken(rawInput);
    } else {
      refreshToken = rawInput;
    }
    if (refreshToken.length > 0 && accessToken.length === 0) {
      const res = await this.alipan.refreshToken(refreshToken);
      accessToken = res.accessToken;
      refreshToken = res.refreshToken;
      userId = res.userId.length > 0 ? res.userId : userId;
      nickname = res.nickname.length > 0 ? res.nickname : nickname;
      defaultDriveId = res.defaultDriveId.length > 0 ? res.defaultDriveId : defaultDriveId;
      resourceDriveId = res.resourceDriveId.length > 0 ? res.resourceDriveId : resourceDriveId;
    }
    const info = await this.alipan.getUserInfo(accessToken);
    userId = info.userId.length > 0 ? info.userId : userId;
    nickname = info.nickname.length > 0 ? info.nickname : (nickname.length > 0 ? nickname : '阿里云盘用户');
    defaultDriveId = info.defaultDriveId.length > 0 ? info.defaultDriveId : (info.backupDriveId.length > 0 ? info.backupDriveId : defaultDriveId);
    resourceDriveId = info.resourceDriveId.length > 0 ? info.resourceDriveId : resourceDriveId;
    const storage = StorageService.getInstance();
    const existing = storage.getAccountsByPlatform(SharePlatform.ALIPAN);
    const record: AccountRecord = {
      id: `alipan:${userId.length > 0 ? userId : Date.now()}`,
      platform: SharePlatform.ALIPAN,
      userId: userId,
      nickname: nickname,
      credential: accessToken,
      refreshToken: refreshToken,
      defaultDriveId: defaultDriveId,
      resourceDriveId: resourceDriveId,
      deviceId: '',
      isPrimary: existing.length === 0,
      remark: '',
      updatedAt: Date.now()
    };
    storage.upsertAccount(record);
    return record;
  }

  async fetchQuota(platform: SharePlatform): Promise<QuotaInfo | null> {
    const acc = StorageService.getInstance().getPrimaryAccount(platform);
    if (acc === null) {
      return null;
    }
    if (platform === SharePlatform.ALIPAN) {
      const valid = await this.ensureValidAlipanAccount();
      return await this.alipan.getQuota(valid.credential);
    }
    if (platform === SharePlatform.QUARK) {
      return await this.quark.getQuota(acc.credential);
    }
    if (platform === SharePlatform.UC) {
      return await this.uc.getQuota(acc.credential);
    }
    if (platform === SharePlatform.PAN123) {
      return await this.pan123.getQuota(acc.credential);
    }
    if (platform === SharePlatform.BAIDU) {
      return await this.baidu.getQuota(acc.credential);
    }
    return null;
  }

  // ---------- Share Resolve & Listing ----------
  async resolveShare(parsed: ParsedShare, overridePwd: string = ''): Promise<ResolveResult> {
    const pwd = overridePwd.trim().length > 0 ? overridePwd.trim() : parsed.pwd;
    const storage = StorageService.getInstance();
    const acc = storage.getPrimaryAccount(parsed.platform);
    const cred = acc ? acc.credential : '';

    if (parsed.platform === SharePlatform.ALIPAN) {
      const anon = await this.alipan.getShareByAnonymous(parsed.shareId);
      const stoken = await this.alipan.getShareToken(parsed.shareId, pwd);
      const startDir = parsed.folderId.length > 0 ? parsed.folderId : 'root';
      const session = new ShareSession(SharePlatform.ALIPAN, parsed.shareId, stoken, anon.title, parsed.rawUrl, pwd, startDir);
      const files = await this.alipan.listShareFiles(parsed.shareId, stoken, startDir);
      return { session: session, files: files };
    }
    if (parsed.platform === SharePlatform.QUARK || parsed.platform === SharePlatform.UC) {
      const api = parsed.platform === SharePlatform.UC ? this.uc : this.quark;
      const tok = await api.getShareToken(parsed.shareId, pwd, cred);
      const session = new ShareSession(parsed.platform, parsed.shareId, tok.stoken, tok.title, parsed.rawUrl, pwd, '0');
      const files = await api.listShareFiles(parsed.shareId, tok.stoken, '0', cred);
      return { session: session, files: files };
    }
    if (parsed.platform === SharePlatform.PAN123) {
      const files = await this.pan123.listShareFiles(parsed.shareId, pwd, '0');
      const session = new ShareSession(SharePlatform.PAN123, parsed.shareId, pwd, `123云盘分享 ${parsed.shareId}`, parsed.rawUrl, pwd, '0');
      return { session: session, files: files };
    }
    if (parsed.platform === SharePlatform.BAIDU) {
      const sekey = await this.baidu.verifyShare(parsed.shareId, pwd, cred);
      const files = await this.baidu.listShareFiles(parsed.shareId, sekey, '', cred);
      const session = new ShareSession(SharePlatform.BAIDU, parsed.shareId, sekey, `百度网盘分享 ${parsed.shareId}`, parsed.rawUrl, pwd, '');
      return { session: session, files: files };
    }
    if (parsed.platform === SharePlatform.GUANGYA) {
      const files = await this.guangya.listShareFiles(parsed.shareId, pwd, '');
      const stoken = files.length > 0 ? files[0].fidToken : '';
      const session = new ShareSession(SharePlatform.GUANGYA, parsed.shareId, stoken, `光鸭云盘分享 ${parsed.shareId}`, parsed.rawUrl, pwd, '');
      return { session: session, files: files };
    }
    if (parsed.platform === SharePlatform.PAN115) {
      const files = await this.pan115.listShareFiles(parsed.shareId, pwd, '0', cred);
      const session = new ShareSession(SharePlatform.PAN115, parsed.shareId, pwd, `115网盘分享 ${parsed.shareId}`, parsed.rawUrl, pwd, '0');
      return { session: session, files: files };
    }
    if (parsed.platform === SharePlatform.GITHUB) {
      const files = await this.github.listRepoOrRelease(parsed.shareId, '', cred);
      const session = new ShareSession(SharePlatform.GITHUB, parsed.shareId, '', parsed.shareId, parsed.rawUrl, '', '');
      return { session: session, files: files };
    }
    throw new Error(`暂不支持该平台分享解析：${getPlatformName(parsed.platform)}`);
  }

  async listShareSubDir(session: ShareSession, dirFid: string): Promise<ShareFile[]> {
    const acc = StorageService.getInstance().getPrimaryAccount(session.platform);
    const cred = acc ? acc.credential : '';
    if (session.platform === SharePlatform.ALIPAN) {
      return await this.alipan.listShareFiles(session.shareId, session.stoken, dirFid);
    }
    if (session.platform === SharePlatform.QUARK) {
      return await this.quark.listShareFiles(session.shareId, session.stoken, dirFid, cred);
    }
    if (session.platform === SharePlatform.UC) {
      return await this.uc.listShareFiles(session.shareId, session.stoken, dirFid, cred);
    }
    if (session.platform === SharePlatform.PAN123) {
      return await this.pan123.listShareFiles(session.shareId, session.pwd, dirFid);
    }
    if (session.platform === SharePlatform.BAIDU) {
      return await this.baidu.listShareFiles(session.shareId, session.stoken, dirFid, cred);
    }
    if (session.platform === SharePlatform.GUANGYA) {
      return await this.guangya.listShareFiles(session.shareId, session.pwd, dirFid);
    }
    if (session.platform === SharePlatform.PAN115) {
      return await this.pan115.listShareFiles(session.shareId, session.pwd, dirFid, cred);
    }
    if (session.platform === SharePlatform.GITHUB) {
      if (dirFid.startsWith('repo:')) {
        return await this.github.listRepoOrRelease(dirFid.slice(5), '', cred);
      }
      return await this.github.listRepoOrRelease(session.shareId, dirFid, cred);
    }
    return [];
  }

  async resolveDirectUrl(url: string): Promise<ResolveResult> {
    const file = await DirectUrlProber.probe(url);
    const session = new ShareSession(SharePlatform.DIRECT, url, '', file.fname, url, '', '');
    return { session: session, files: [file] };
  }

  async getShareDownloadLink(session: ShareSession, file: ShareFile): Promise<DownloadLink> {
    const storage = StorageService.getInstance();
    if (session.platform === SharePlatform.DIRECT) {
      return new DownloadLink(file.fid, file.fname, file.downloadUrl.length > 0 ? file.downloadUrl : session.rawUrl, file.fsize);
    }
    if (session.platform === SharePlatform.GITHUB) {
      const mirror = storage.getSettings().githubMirror;
      return this.github.buildDownloadLink(file, mirror);
    }
    if (session.platform === SharePlatform.ALIPAN) {
      const acc = await this.ensureValidAlipanAccount();
      const driveId = acc.resourceDriveId.length > 0 ? acc.resourceDriveId : acc.defaultDriveId;
      return await this.alipan.getShareDownloadLink(acc.credential, session.shareId, session.stoken, file, driveId, acc.userId);
    }
    const acc = storage.getPrimaryAccount(session.platform);
    if (acc === null) {
      throw new Error(`下载需要登录${getPlatformName(session.platform)}，请先到「网盘」页登录`);
    }
    if (session.platform === SharePlatform.QUARK) {
      return await this.quark.getShareDownloadLink(session.shareId, session.stoken, file, acc.credential);
    }
    if (session.platform === SharePlatform.UC) {
      return await this.uc.getShareDownloadLink(session.shareId, session.stoken, file, acc.credential);
    }
    if (session.platform === SharePlatform.PAN123) {
      return await this.pan123.getShareDownloadLink(session.shareId, file, acc.credential);
    }
    throw new Error(`${getPlatformName(session.platform)}分享文件请先转存到个人云盘后再下载`);
  }

  async saveShareFiles(session: ShareSession, files: ShareFile[], toDirFid: string, alipanUseBackup: boolean = false): Promise<void> {
    if (session.platform === SharePlatform.ALIPAN) {
      const acc = await this.ensureValidAlipanAccount();
      const driveId = alipanUseBackup
        ? (acc.defaultDriveId.length > 0 ? acc.defaultDriveId : acc.resourceDriveId)
        : (acc.resourceDriveId.length > 0 ? acc.resourceDriveId : acc.defaultDriveId);
      const ids: string[] = files.map((f: ShareFile) => f.fid);
      await this.alipan.saveShareFiles(acc.credential, session.shareId, session.stoken, ids, driveId, toDirFid, acc.userId);
      return;
    }
    const acc = StorageService.getInstance().getPrimaryAccount(session.platform);
    if (acc === null) {
      throw new Error(`转存需要先登录${getPlatformName(session.platform)}`);
    }
    if (session.platform === SharePlatform.QUARK) {
      await this.quark.saveShareFiles(session.shareId, session.stoken, files, toDirFid, acc.credential);
      return;
    }
    if (session.platform === SharePlatform.UC) {
      await this.uc.saveShareFiles(session.shareId, session.stoken, files, toDirFid, acc.credential);
      return;
    }
    throw new Error(`${getPlatformName(session.platform)}暂未开放一键转存`);
  }

  // ---------- Personal Cloud Drive Operations ----------
  async listPersonalFiles(platform: SharePlatform, dirFid: string, alipanUseBackup: boolean = false): Promise<ShareFile[]> {
    const targetDir = dirFid.length > 0 ? dirFid : platformRootDir(platform);
    if (platform === SharePlatform.ALIPAN) {
      const acc = await this.ensureValidAlipanAccount();
      const driveId = alipanUseBackup
        ? (acc.defaultDriveId.length > 0 ? acc.defaultDriveId : acc.resourceDriveId)
        : (acc.resourceDriveId.length > 0 ? acc.resourceDriveId : acc.defaultDriveId);
      return await this.alipan.listPersonalFiles(acc.credential, driveId, targetDir, acc.userId);
    }
    const acc = StorageService.getInstance().getPrimaryAccount(platform);
    if (acc === null) {
      throw new Error(`请先登录${getPlatformName(platform)}`);
    }
    if (platform === SharePlatform.QUARK) {
      return await this.quark.listPersonalFiles(targetDir, acc.credential);
    }
    if (platform === SharePlatform.UC) {
      return await this.uc.listPersonalFiles(targetDir, acc.credential);
    }
    if (platform === SharePlatform.PAN123) {
      return await this.pan123.listPersonalFiles(targetDir, acc.credential);
    }
    if (platform === SharePlatform.BAIDU) {
      return await this.baidu.listPersonalFiles(targetDir, acc.credential);
    }
    throw new Error(`${getPlatformName(platform)}暂不支持个人盘目录浏览`);
  }

  async searchPersonalFiles(platform: SharePlatform, keyword: string, alipanUseBackup: boolean = false): Promise<ShareFile[]> {
    if (platform === SharePlatform.ALIPAN) {
      const acc = await this.ensureValidAlipanAccount();
      const driveId = alipanUseBackup
        ? (acc.defaultDriveId.length > 0 ? acc.defaultDriveId : acc.resourceDriveId)
        : (acc.resourceDriveId.length > 0 ? acc.resourceDriveId : acc.defaultDriveId);
      return await this.alipan.searchPersonalFiles(acc.credential, driveId, keyword, acc.userId);
    }
    const acc = StorageService.getInstance().getPrimaryAccount(platform);
    if (acc === null) {
      throw new Error(`请先登录${getPlatformName(platform)}`);
    }
    if (platform === SharePlatform.QUARK) {
      return await this.quark.searchPersonalFiles(keyword, acc.credential);
    }
    if (platform === SharePlatform.UC) {
      return await this.uc.searchPersonalFiles(keyword, acc.credential);
    }
    throw new Error(`${getPlatformName(platform)}暂不支持个人盘全局搜索`);
  }

  async createPersonalFolder(platform: SharePlatform, parentFid: string, name: string, alipanUseBackup: boolean = false): Promise<string> {
    if (platform === SharePlatform.ALIPAN) {
      const acc = await this.ensureValidAlipanAccount();
      const driveId = alipanUseBackup
        ? (acc.defaultDriveId.length > 0 ? acc.defaultDriveId : acc.resourceDriveId)
        : (acc.resourceDriveId.length > 0 ? acc.resourceDriveId : acc.defaultDriveId);
      return await this.alipan.createFolder(acc.credential, driveId, parentFid, name, acc.userId);
    }
    const acc = StorageService.getInstance().getPrimaryAccount(platform);
    if (acc === null) {
      throw new Error(`请先登录${getPlatformName(platform)}`);
    }
    if (platform === SharePlatform.QUARK) {
      return await this.quark.createFolder(name, parentFid, acc.credential);
    }
    if (platform === SharePlatform.UC) {
      return await this.uc.createFolder(name, parentFid, acc.credential);
    }
    if (platform === SharePlatform.PAN123) {
      return await this.pan123.createFolder(parentFid, name, acc.credential);
    }
    throw new Error(`${getPlatformName(platform)}暂不支持新建文件夹`);
  }

  async renamePersonalFile(platform: SharePlatform, fid: string, newName: string, alipanUseBackup: boolean = false): Promise<void> {
    if (platform === SharePlatform.ALIPAN) {
      const acc = await this.ensureValidAlipanAccount();
      const driveId = alipanUseBackup
        ? (acc.defaultDriveId.length > 0 ? acc.defaultDriveId : acc.resourceDriveId)
        : (acc.resourceDriveId.length > 0 ? acc.resourceDriveId : acc.defaultDriveId);
      await this.alipan.renameFile(acc.credential, driveId, fid, newName, acc.userId);
      return;
    }
    const acc = StorageService.getInstance().getPrimaryAccount(platform);
    if (acc === null) {
      throw new Error(`请先登录${getPlatformName(platform)}`);
    }
    if (platform === SharePlatform.QUARK) {
      await this.quark.renameFile(fid, newName, acc.credential);
      return;
    }
    if (platform === SharePlatform.UC) {
      await this.uc.renameFile(fid, newName, acc.credential);
      return;
    }
    if (platform === SharePlatform.PAN123) {
      await this.pan123.renameFile(fid, newName, acc.credential);
      return;
    }
    throw new Error(`${getPlatformName(platform)}暂不支持重命名`);
  }

  async deletePersonalFiles(platform: SharePlatform, fids: string[], alipanUseBackup: boolean = false): Promise<void> {
    if (platform === SharePlatform.ALIPAN) {
      const acc = await this.ensureValidAlipanAccount();
      const driveId = alipanUseBackup
        ? (acc.defaultDriveId.length > 0 ? acc.defaultDriveId : acc.resourceDriveId)
        : (acc.resourceDriveId.length > 0 ? acc.resourceDriveId : acc.defaultDriveId);
      await this.alipan.trashFiles(acc.credential, driveId, fids, acc.userId);
      return;
    }
    const acc = StorageService.getInstance().getPrimaryAccount(platform);
    if (acc === null) {
      throw new Error(`请先登录${getPlatformName(platform)}`);
    }
    if (platform === SharePlatform.QUARK) {
      await this.quark.deleteFiles(fids, acc.credential);
      return;
    }
    if (platform === SharePlatform.UC) {
      await this.uc.deleteFiles(fids, acc.credential);
      return;
    }
    if (platform === SharePlatform.PAN123) {
      await this.pan123.deleteFiles(fids, acc.credential);
      return;
    }
    throw new Error(`${getPlatformName(platform)}暂不支持删除`);
  }

  async createPersonalShare(
    platform: SharePlatform,
    fids: string[],
    title: string,
    expiredType: ShareExpire,
    passcode: string,
    alipanUseBackup: boolean = false
  ): Promise<ShareInfo> {
    if (platform === SharePlatform.ALIPAN) {
      const acc = await this.ensureValidAlipanAccount();
      const driveId = alipanUseBackup
        ? (acc.defaultDriveId.length > 0 ? acc.defaultDriveId : acc.resourceDriveId)
        : (acc.resourceDriveId.length > 0 ? acc.resourceDriveId : acc.defaultDriveId);
      return await this.alipan.createShareLink(acc.credential, driveId, fids, expiredType, passcode, acc.userId);
    }
    const acc = StorageService.getInstance().getPrimaryAccount(platform);
    if (acc === null) {
      throw new Error(`请先登录${getPlatformName(platform)}`);
    }
    if (platform === SharePlatform.QUARK) {
      return await this.quark.createShareLink(fids, title, expiredType, passcode, acc.credential);
    }
    if (platform === SharePlatform.UC) {
      return await this.uc.createShareLink(fids, title, expiredType, passcode, acc.credential);
    }
    if (platform === SharePlatform.PAN123) {
      return await this.pan123.createShareLink(fids, title, expiredType, passcode, acc.credential);
    }
    throw new Error(`${getPlatformName(platform)}暂不支持创建分享`);
  }

  async getPersonalDownloadLink(platform: SharePlatform, file: ShareFile, alipanUseBackup: boolean = false): Promise<DownloadLink> {
    if (platform === SharePlatform.ALIPAN) {
      const acc = await this.ensureValidAlipanAccount();
      const driveId = alipanUseBackup
        ? (acc.defaultDriveId.length > 0 ? acc.defaultDriveId : acc.resourceDriveId)
        : (acc.resourceDriveId.length > 0 ? acc.resourceDriveId : acc.defaultDriveId);
      return await this.alipan.getPersonalDownloadLink(acc.credential, driveId, file, acc.userId);
    }
    const acc = StorageService.getInstance().getPrimaryAccount(platform);
    if (acc === null) {
      throw new Error(`请先登录${getPlatformName(platform)}`);
    }
    if (platform === SharePlatform.QUARK) {
      return await this.quark.getPersonalDownloadLink(file, acc.credential);
    }
    if (platform === SharePlatform.UC) {
      return await this.uc.getPersonalDownloadLink(file, acc.credential);
    }
    if (platform === SharePlatform.PAN123) {
      return await this.pan123.getPersonalDownloadLink(file, acc.credential);
    }
    if (platform === SharePlatform.BAIDU) {
      return await this.baidu.getPersonalDownloadLink(file, acc.credential);
    }
    throw new Error(`${getPlatformName(platform)}暂不支持个人盘直链下载`);
  }

  async cleanupTempFile(platform: SharePlatform, cleanupDirFid: string, cleanupDriveId: string): Promise<void> {
    if (cleanupDirFid.length === 0) {
      return;
    }
    try {
      if (platform === SharePlatform.ALIPAN) {
        const acc = await this.ensureValidAlipanAccount();
        const driveId = cleanupDriveId.length > 0 ? cleanupDriveId : (acc.resourceDriveId.length > 0 ? acc.resourceDriveId : acc.defaultDriveId);
        await this.alipan.deleteFiles(acc.credential, driveId, [cleanupDirFid], acc.userId);
        return;
      }
      const acc = StorageService.getInstance().getPrimaryAccount(platform);
      if (acc === null) {
        return;
      }
      if (platform === SharePlatform.QUARK) {
        await this.quark.deleteFiles([cleanupDirFid], acc.credential);
      } else if (platform === SharePlatform.UC) {
        await this.uc.deleteFiles([cleanupDirFid], acc.credential);
      }
    } catch {
      // ignore cleanup failures
    }
  }
}
