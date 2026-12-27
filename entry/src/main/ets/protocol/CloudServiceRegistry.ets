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
import { GuangYaApi } from './guangya/GuangYaApi';
import { Pan115Api } from './pan115/Pan115Api';
import { LanzouApi } from './lanzou/LanzouApi';
import { XunleiApi } from './xunlei/XunleiApi';
import { C139Api } from './c139/C139Api';
import { ILanzouApi } from './ilanzou/ILanzouApi';
import { DirectUrlProber, GitHubApi, platformRootDir } from './other/OtherDrivesApi';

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
  readonly guangya: GuangYaApi = new GuangYaApi();
  readonly pan115: Pan115Api = new Pan115Api();
  readonly lanzou: LanzouApi = new LanzouApi();
  readonly xunlei: XunleiApi = new XunleiApi();
  readonly c139: C139Api = new C139Api();
  readonly ilanzou: ILanzouApi = new ILanzouApi();
  readonly github: GitHubApi = new GitHubApi();

  static getInstance(): CloudServiceRegistry {
    if (CloudServiceRegistry.instance === null) {
      CloudServiceRegistry.instance = new CloudServiceRegistry();
    }
    return CloudServiceRegistry.instance;
  }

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
        // keep existing accessToken on transient error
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

  async login123WithPassword(passport: string, password: string): Promise<AccountRecord> {
    const token = await this.pan123.passwordLogin(passport, password);
    return await this.loginWithCredential(SharePlatform.PAN123, token);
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
    } else if (platform === SharePlatform.PAN115) {
      nickname = await this.pan115.fetchNickname(trimmed);
      userId = `pan115_${nickname}`;
    } else if (platform === SharePlatform.GUANGYA) {
      nickname = await this.guangya.fetchNickname(trimmed);
      userId = `guangya_${nickname}`;
    } else if (platform === SharePlatform.XUNLEI) {
      nickname = await this.xunlei.fetchNickname(trimmed);
      userId = `xunlei_${Date.now()}`;
    } else if (platform === SharePlatform.C139) {
      nickname = await this.c139.fetchNickname(trimmed);
      userId = `c139_${nickname}`;
    } else if (platform === SharePlatform.ILANZOU) {
      nickname = await this.ilanzou.fetchNickname(trimmed);
      userId = `ilanzou_${nickname}`;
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
    if (platform === SharePlatform.PAN115) {
      return await this.pan115.getQuota(acc.credential);
    }
    if (platform === SharePlatform.GUANGYA) {
      return await this.guangya.getQuota(acc.credential);
    }
    if (platform === SharePlatform.XUNLEI) {
      return await this.xunlei.getQuota(acc.credential);
    }
    if (platform === SharePlatform.C139) {
      return await this.c139.getQuota(acc.credential);
    }
    if (platform === SharePlatform.ILANZOU) {
      return await this.ilanzou.getQuota(acc.credential);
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
      const meta = await this.baidu.listShareWithMeta(parsed.shareId, sekey, '/', cred);
      const extra = `${meta.shareId}|${meta.uk}`;
      const shareTitle = meta.title.length > 0 ? meta.title : `百度网盘分享 ${parsed.shareId}`;
      const session = new ShareSession(SharePlatform.BAIDU, parsed.shareId, sekey, shareTitle, parsed.rawUrl, pwd, '/', extra);
      return { session: session, files: meta.files };
    }
    if (parsed.platform === SharePlatform.GUANGYA) {
      const init = await this.guangya.initShare(parsed.shareId, pwd);
      const files = await this.guangya.listShareFiles(init.accessToken, '');
      const session = new ShareSession(SharePlatform.GUANGYA, parsed.shareId, init.accessToken, init.title, parsed.rawUrl, pwd, '');
      return { session: session, files: files };
    }
    if (parsed.platform === SharePlatform.PAN115) {
      const snap = await this.pan115.listShareSnapshot(parsed.shareId, pwd, '0', cred);
      const session = new ShareSession(SharePlatform.PAN115, parsed.shareId, pwd, snap.title, parsed.rawUrl, pwd, '0', snap.userId);
      return { session: session, files: snap.files };
    }
    if (parsed.platform === SharePlatform.XUNLEI) {
      const init = await this.xunlei.listShareFiles(parsed.shareId, pwd, '', cred);
      const session = new ShareSession(SharePlatform.XUNLEI, parsed.shareId, init.passCodeToken, init.title, parsed.rawUrl, pwd, '');
      return { session: session, files: init.files };
    }
    if (parsed.platform === SharePlatform.C139) {
      const res = await this.c139.resolveShare(parsed.shareId, pwd);
      const session = new ShareSession(SharePlatform.C139, parsed.shareId, '', res.title, parsed.rawUrl, res.passwd, 'root');
      return { session: session, files: res.files };
    }
    if (parsed.platform === SharePlatform.ILANZOU) {
      const files = await this.ilanzou.listShareFiles(parsed.shareId, '');
      const session = new ShareSession(SharePlatform.ILANZOU, parsed.shareId, '', `蓝奏优享分享 ${parsed.shareId}`, parsed.rawUrl, pwd, '');
      return { session: session, files: files };
    }
    if (parsed.platform === SharePlatform.LANZOU) {
      const res = await this.lanzou.resolveShare(parsed.rawUrl, pwd);
      const session = new ShareSession(SharePlatform.LANZOU, parsed.shareId, '', res.title, parsed.rawUrl, pwd, '', res.origin);
      return { session: session, files: res.files };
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
      const meta = await this.baidu.listShareWithMeta(session.shareId, session.stoken, dirFid, cred);
      return meta.files;
    }
    if (session.platform === SharePlatform.GUANGYA) {
      return await this.guangya.listShareFiles(session.stoken, dirFid);
    }
    if (session.platform === SharePlatform.PAN115) {
      const snap = await this.pan115.listShareSnapshot(session.shareId, session.pwd, dirFid, cred);
      return snap.files;
    }
    if (session.platform === SharePlatform.XUNLEI) {
      const init = await this.xunlei.listShareFiles(session.shareId, session.pwd, dirFid, cred);
      return init.files;
    }
    if (session.platform === SharePlatform.C139) {
      return await this.c139.listShareFiles(session.shareId, dirFid, session.pwd);
    }
    if (session.platform === SharePlatform.ILANZOU) {
      return await this.ilanzou.listShareFiles(session.shareId, dirFid);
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
    if (session.platform === SharePlatform.LANZOU) {
      const targetUrl = file.fidToken.startsWith('http') ? file.fidToken : session.rawUrl;
      return await this.lanzou.getShareDownloadLink(targetUrl, file.fname, session.pwd);
    }
    if (session.platform === SharePlatform.ILANZOU) {
      return await this.ilanzou.getShareDownloadLink(session.shareId, file);
    }
    if (session.platform === SharePlatform.C139) {
      const c139Acc = storage.getPrimaryAccount(SharePlatform.C139);
      return await this.c139.getShareDownloadLink(session.shareId, file, c139Acc ? c139Acc.credential : '');
    }
    if (session.platform === SharePlatform.GUANGYA) {
      return await this.guangya.getShareDownloadLink(file, session.stoken);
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
    if (session.platform === SharePlatform.PAN123) {
      await this.pan123.saveShareFiles(session.shareId, files, toDirFid, acc.credential);
      return;
    }
    if (session.platform === SharePlatform.BAIDU) {
      const parts = session.extra.split('|');
      const shareId = parts.length > 0 ? parts[0] : '';
      const uk = parts.length > 1 ? parts[1] : '';
      await this.baidu.saveShareFiles(shareId, uk, session.stoken, files, toDirFid, acc.credential);
      return;
    }
    if (session.platform === SharePlatform.PAN115) {
      const ids = files.map((f: ShareFile) => f.fid);
      await this.pan115.saveShareFiles(session.shareId, session.pwd, session.extra, ids, toDirFid, acc.credential);
      return;
    }
    if (session.platform === SharePlatform.GUANGYA) {
      const ids = files.map((f: ShareFile) => f.fid);
      await this.guangya.saveShareFiles(session.stoken, ids, toDirFid, acc.credential);
      return;
    }
    if (session.platform === SharePlatform.XUNLEI) {
      const ids = files.map((f: ShareFile) => f.fid);
      await this.xunlei.saveShareFiles(session.shareId, session.stoken, ids, toDirFid, acc.credential);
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
    if (platform === SharePlatform.PAN115) {
      return await this.pan115.listPersonalFiles(targetDir, acc.credential);
    }
    if (platform === SharePlatform.GUANGYA) {
      return await this.guangya.listPersonalFiles(acc.credential, targetDir);
    }
    if (platform === SharePlatform.XUNLEI) {
      return await this.xunlei.listPersonalFiles(targetDir, acc.credential);
    }
    if (platform === SharePlatform.C139) {
      return await this.c139.listPersonalFiles(targetDir, acc.credential);
    }
    if (platform === SharePlatform.ILANZOU) {
      return await this.ilanzou.listPersonalFiles(acc.credential, targetDir);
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
    if (platform === SharePlatform.PAN123) {
      return await this.pan123.searchPersonalFiles(keyword, acc.credential);
    }
    if (platform === SharePlatform.BAIDU) {
      return await this.baidu.searchPersonalFiles(keyword, acc.credential);
    }
    if (platform === SharePlatform.PAN115) {
      return await this.pan115.searchPersonalFiles(keyword, acc.credential);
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
    if (platform === SharePlatform.BAIDU) {
      return await this.baidu.createFolder(parentFid, name, acc.credential);
    }
    if (platform === SharePlatform.PAN115) {
      return await this.pan115.createFolder(parentFid, name, acc.credential);
    }
    if (platform === SharePlatform.GUANGYA) {
      return await this.guangya.createFolder(acc.credential, parentFid, name);
    }
    if (platform === SharePlatform.XUNLEI) {
      return await this.xunlei.createFolder(parentFid, name, acc.credential);
    }
    if (platform === SharePlatform.C139) {
      return await this.c139.createFolder(parentFid, name, acc.credential);
    }
    if (platform === SharePlatform.ILANZOU) {
      return await this.ilanzou.createFolder(acc.credential, parentFid, name);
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
    if (platform === SharePlatform.BAIDU) {
      await this.baidu.renameFile(fid, newName, acc.credential);
      return;
    }
    if (platform === SharePlatform.PAN115) {
      await this.pan115.renameFile(fid, newName, acc.credential);
      return;
    }
    if (platform === SharePlatform.GUANGYA) {
      await this.guangya.renameFile(acc.credential, fid, newName);
      return;
    }
    if (platform === SharePlatform.C139) {
      await this.c139.renameFile(fid, newName, acc.credential);
      return;
    }
    if (platform === SharePlatform.ILANZOU) {
      await this.ilanzou.renameEntry(acc.credential, fid, newName);
      return;
    }
    throw new Error(`${getPlatformName(platform)}暂不支持重命名`);
  }

  async movePersonalFiles(platform: SharePlatform, fids: string[], toDirFid: string, alipanUseBackup: boolean = false): Promise<void> {
    if (platform === SharePlatform.ALIPAN) {
      const acc = await this.ensureValidAlipanAccount();
      const driveId = alipanUseBackup
        ? (acc.defaultDriveId.length > 0 ? acc.defaultDriveId : acc.resourceDriveId)
        : (acc.resourceDriveId.length > 0 ? acc.resourceDriveId : acc.defaultDriveId);
      await this.alipan.moveFiles(acc.credential, driveId, fids, toDirFid, acc.userId);
      return;
    }
    const acc = StorageService.getInstance().getPrimaryAccount(platform);
    if (acc === null) {
      throw new Error(`请先登录${getPlatformName(platform)}`);
    }
    if (platform === SharePlatform.QUARK) {
      await this.quark.moveFiles(fids, toDirFid, acc.credential);
      return;
    }
    if (platform === SharePlatform.UC) {
      await this.uc.moveFiles(fids, toDirFid, acc.credential);
      return;
    }
    if (platform === SharePlatform.PAN123) {
      await this.pan123.moveFiles(fids, toDirFid, acc.credential);
      return;
    }
    if (platform === SharePlatform.BAIDU) {
      await this.baidu.moveFiles(fids, toDirFid, acc.credential);
      return;
    }
    if (platform === SharePlatform.PAN115) {
      await this.pan115.moveFiles(fids, toDirFid, acc.credential);
      return;
    }
    if (platform === SharePlatform.GUANGYA) {
      await this.guangya.moveFiles(acc.credential, fids, toDirFid);
      return;
    }
    if (platform === SharePlatform.XUNLEI) {
      await this.xunlei.moveFiles(fids, toDirFid, acc.credential);
      return;
    }
    if (platform === SharePlatform.C139) {
      await this.c139.moveFiles(fids, toDirFid, acc.credential);
      return;
    }
    if (platform === SharePlatform.ILANZOU) {
      await this.ilanzou.moveEntries(acc.credential, fids, toDirFid);
      return;
    }
    throw new Error(`${getPlatformName(platform)}暂不支持移动文件`);
  }

  async deletePersonalFiles(platform: SharePlatform, fids: string[], parentFid: string = '0', alipanUseBackup: boolean = false): Promise<void> {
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
    if (platform === SharePlatform.BAIDU) {
      await this.baidu.deleteFiles(fids, acc.credential);
      return;
    }
    if (platform === SharePlatform.PAN115) {
      await this.pan115.deleteFiles(fids, parentFid, acc.credential);
      return;
    }
    if (platform === SharePlatform.GUANGYA) {
      await this.guangya.deleteFiles(acc.credential, fids);
      return;
    }
    if (platform === SharePlatform.XUNLEI) {
      await this.xunlei.deleteFiles(fids, acc.credential);
      return;
    }
    if (platform === SharePlatform.C139) {
      await this.c139.deleteFiles(fids, acc.credential);
      return;
    }
    if (platform === SharePlatform.ILANZOU) {
      await this.ilanzou.deleteEntries(acc.credential, fids);
      return;
    }
    throw new Error(`${getPlatformName(platform)}暂不支持删除`);
  }

  async createPersonalShare(
    platform: SharePlatform,
    files: ShareFile[],
    title: string,
    expiredType: ShareExpire,
    passcode: string,
    alipanUseBackup: boolean = false
  ): Promise<ShareInfo> {
    const fids = files.map((f: ShareFile) => f.fid);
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
    if (platform === SharePlatform.BAIDU) {
      const fsIds = files.map((f: ShareFile) => f.sourceFid.length > 0 ? f.sourceFid : f.fid);
      return await this.baidu.createShareLink(fsIds, title, expiredType, passcode, acc.credential);
    }
    if (platform === SharePlatform.PAN115) {
      return await this.pan115.createShareLink(fids, title, expiredType, passcode, acc.credential);
    }
    if (platform === SharePlatform.GUANGYA) {
      return await this.guangya.createShareLink(acc.credential, fids, title, expiredType, passcode);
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
    if (platform === SharePlatform.PAN115) {
      return await this.pan115.getPersonalDownloadLink(file, acc.credential);
    }
    if (platform === SharePlatform.GUANGYA) {
      return await this.guangya.getPersonalDownloadLink(acc.credential, file);
    }
    if (platform === SharePlatform.XUNLEI) {
      return await this.xunlei.getPersonalDownloadLink(file, acc.credential);
    }
    if (platform === SharePlatform.C139) {
      return await this.c139.getPersonalDownloadLink(file, acc.credential);
    }
    if (platform === SharePlatform.ILANZOU) {
      return await this.ilanzou.getPersonalDownloadLink(acc.credential, file);
    }
    throw new Error(`${getPlatformName(platform)}暂不支持个人盘直链下载`);
  }

  async collectRecursivePersonalFiles(
    platform: SharePlatform,
    targets: ShareFile[],
    alipanUseBackup: boolean = false,
    maxFiles: number = 120
  ): Promise<ShareFile[]> {
    const collected: ShareFile[] = [];
    const visit = async (items: ShareFile[], depth: number): Promise<void> => {
      if (depth > 8 || collected.length >= maxFiles) {
        return;
      }
      for (let i = 0; i < items.length; i++) {
        if (collected.length >= maxFiles) {
          return;
        }
        const item = items[i];
        if (!item.isdir) {
          collected.push(item);
        } else {
          try {
            const children = await this.listPersonalFiles(platform, item.fid, alipanUseBackup);
            await visit(children, depth + 1);
          } catch {
            // skip unreadable subfolder
          }
        }
      }
    };
    await visit(targets, 0);
    return collected;
  }

  async collectRecursiveShareFiles(session: ShareSession, targets: ShareFile[], maxFiles: number = 120): Promise<ShareFile[]> {
    const collected: ShareFile[] = [];
    const visit = async (items: ShareFile[], depth: number): Promise<void> => {
      if (depth > 8 || collected.length >= maxFiles) {
        return;
      }
      for (let i = 0; i < items.length; i++) {
        if (collected.length >= maxFiles) {
          return;
        }
        const item = items[i];
        if (!item.isdir) {
          collected.push(item);
        } else {
          try {
            const children = await this.listShareSubDir(session, item.fid);
            await visit(children, depth + 1);
          } catch {
            // skip unreadable subfolder
          }
        }
      }
    };
    await visit(targets, 0);
    return collected;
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
