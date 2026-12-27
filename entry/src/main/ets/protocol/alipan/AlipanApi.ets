import { HttpClient, HttpResponse } from '../../common/HttpClient';
import { FormatUtils } from '../../common/FormatUtils';
import { DownloadLink, QuotaInfo, ShareExpire, ShareExpireHelper, ShareFile, ShareInfo } from '../../model/ShareModels';
import { ALIPAN_SECP_APP_ID, AlipanDeviceSession, AlipanDeviceSigner } from './AlipanDeviceSigner';

export interface AlipanTokenResult {
  accessToken: string;
  refreshToken: string;
  userId: string;
  nickname: string;
  defaultDriveId: string;
  resourceDriveId: string;
}

export interface AlipanUserInfo {
  userId: string;
  nickname: string;
  defaultDriveId: string;
  resourceDriveId: string;
  backupDriveId: string;
}

export interface AlipanShareAnonymous {
  shareId: string;
  title: string;
  hasPwd: boolean;
}

interface CachedDeviceSession {
  session: AlipanDeviceSession;
  registeredAtMs: number;
}

interface BatchHeaders {
  'Content-Type': string;
}

interface BatchSubRequest {
  id: string;
  method: string;
  url: string;
  headers: BatchHeaders;
  body: Record<string, Object>;
}

export class AlipanApi {
  static readonly API_BASE = 'https://api.alipan.com';
  static readonly USER_BASE = 'https://user.alipan.com';
  static readonly USER_BASE_LEGACY = 'https://user.aliyundrive.com';
  static readonly AUTH_BASE = 'https://auth.alipan.com';
  static readonly ORIGIN = 'https://www.alipan.com';
  static readonly REFERER = 'https://www.alipan.com/';
  static readonly DOWNLOAD_REFERER_PRIMARY = 'https://www.aliyundrive.com/';
  static readonly DOWNLOAD_REFERER_FALLBACK = 'https://www.alipan.com/';
  static readonly X_CANARY = 'client=web,app=share,version=v2.3.1';
  static readonly CLOUD_CANARY = 'client=web,app=adrive,version=v6.8.12';
  static readonly ROOT_PARENT_ID = 'root';
  static readonly TEMP_DIR_NAME = '.yunx_temp';
  static readonly DEVICE_SESSION_TTL_MS = 24 * 60 * 1000;

  private deviceSessions: Map<string, CachedDeviceSession> = new Map<string, CachedDeviceSession>();
  private verifiedReferers: Map<string, string> = new Map<string, string>();

  static cleanToken(raw: string): string {
    return raw.trim().replace(/^Bearer\s+/i, '');
  }

  static mapError(code: string, message: string, fallback: string): string {
    if (code === 'ShareLink.Forbidden' || code === 'InvalidParameter.SharePwd') {
      return '提取码错误，请核对后重试';
    }
    if (code === 'ShareLink.Expired') {
      return '该阿里云盘分享链接已过期';
    }
    if (code === 'ShareLink.Cancelled' || code === 'ShareLink.NotFound') {
      return '该阿里云盘分享链接已失效或不存在';
    }
    if (code === 'AccessTokenInvalid' || code === 'TokenExpired') {
      return '阿里云盘登录态已失效，请重新登录';
    }
    if (code === 'QuotaExhausted.Drive') {
      return '阿里云盘剩余空间不足';
    }
    if (code === 'AlreadyExist.File') {
      return '目标位置已存在同名文件或文件夹';
    }
    return message.length > 0 ? message : fallback;
  }

  private async postJson(
    url: string,
    bodyObj: Record<string, Object>,
    defaultError: string,
    accessToken: string = '',
    shareToken: string = '',
    deviceSession: AlipanDeviceSession | null = null
  ): Promise<Record<string, Object>> {
    const headers = new Map<string, string>();
    headers.set('Origin', AlipanApi.ORIGIN);
    headers.set('Referer', AlipanApi.REFERER);
    headers.set('User-Agent', HttpClient.DEFAULT_UA);
    headers.set('x-canary', accessToken.length > 0 ? AlipanApi.CLOUD_CANARY : AlipanApi.X_CANARY);
    if (accessToken.length > 0) {
      headers.set('Authorization', `Bearer ${AlipanApi.cleanToken(accessToken)}`);
    }
    if (shareToken.length > 0) {
      headers.set('x-share-token', shareToken);
    }
    if (deviceSession !== null) {
      headers.set('x-device-id', deviceSession.deviceId);
      headers.set('x-signature', deviceSession.signatureHex);
    }
    const resp: HttpResponse = await HttpClient.postJson(url, JSON.stringify(bodyObj), headers);
    const json = resp.jsonObject();
    const code = String(json['code'] ?? '');
    if (resp.statusCode >= 400 || (code.length > 0 && code !== '200' && code !== '0')) {
      const msg = String(json['message'] ?? '');
      const err = new Error(AlipanApi.mapError(code, msg, `${defaultError} (HTTP ${resp.statusCode})`));
      err.name = code.length > 0 ? code : `HTTP_${resp.statusCode}`;
      throw err;
    }
    return json;
  }

  async createDeviceSession(accessToken: string, userId: string): Promise<AlipanDeviceSession> {
    const uid = userId.trim();
    const session = AlipanDeviceSigner.buildSession(uid, 0);
    const body: Record<string, Object> = {
      'deviceName': 'HarmonyOS',
      'modelName': 'YunX Harmony',
      'nonce': session.nonce,
      'pubKey': session.publicKeyHex
    };
    await this.postJson(`${AlipanApi.API_BASE}/users/v1/users/device/create_session`, body, '创建设备会话失败', accessToken, '', session);
    this.deviceSessions.set(uid, { session: session, registeredAtMs: Date.now() });
    return session;
  }

  private async postAuthedJson(
    url: string,
    bodyObj: Record<string, Object>,
    defaultError: string,
    accessToken: string,
    userId: string,
    shareToken: string = ''
  ): Promise<Record<string, Object>> {
    const uid = userId.trim();
    let session: AlipanDeviceSession | null = null;
    if (uid.length > 0) {
      const cached = this.deviceSessions.get(uid);
      if (!cached) {
        session = AlipanDeviceSigner.buildSession(uid, 0);
        this.deviceSessions.set(uid, { session: session, registeredAtMs: 0 });
      } else if (cached.registeredAtMs > 0 && (Date.now() - cached.registeredAtMs) >= AlipanApi.DEVICE_SESSION_TTL_MS) {
        try {
          session = await this.createDeviceSession(accessToken, uid);
        } catch {
          session = cached.session;
        }
      } else {
        session = cached.session;
      }
    }
    try {
      return await this.postJson(url, bodyObj, defaultError, accessToken, shareToken, session);
    } catch (e) {
      const errName = (e as Error).name;
      if ((errName === 'DeviceSessionSignatureInvalid' || errName === 'UserDeviceOffline') && uid.length > 0) {
        const renewed = await this.createDeviceSession(accessToken, uid);
        return await this.postJson(url, bodyObj, defaultError, accessToken, shareToken, renewed);
      }
      throw e as Error;
    }
  }

  async refreshToken(refreshToken: string): Promise<AlipanTokenResult> {
    const body: Record<string, Object> = {
      'grant_type': 'refresh_token',
      'refresh_token': refreshToken.trim()
    };
    const json = await this.postJson(`${AlipanApi.AUTH_BASE}/v2/account/token`, body, '刷新阿里云盘令牌失败');
    const at = String(json['access_token'] ?? '');
    if (at.length === 0) {
      throw new Error('刷新阿里云盘令牌失败：未返回 access_token');
    }
    return {
      accessToken: at,
      refreshToken: String(json['refresh_token'] ?? refreshToken),
      userId: String(json['user_id'] ?? ''),
      nickname: String(json['nick_name'] ?? json['user_name'] ?? ''),
      defaultDriveId: String(json['default_drive_id'] ?? ''),
      resourceDriveId: String(json['resource_drive_id'] ?? '')
    };
  }

  async getUserInfo(accessToken: string): Promise<AlipanUserInfo> {
    let json: Record<string, Object>;
    try {
      json = await this.postJson(`${AlipanApi.USER_BASE}/v2/user/get`, {}, '获取阿里云盘用户信息失败', accessToken);
    } catch {
      json = await this.postJson(`${AlipanApi.API_BASE}/v2/user/get`, {}, '获取阿里云盘用户信息失败', accessToken);
    }
    const userId = String(json['user_id'] ?? '');
    const nickname = String(json['nick_name'] ?? json['user_name'] ?? json['phone'] ?? '阿里云盘用户');
    let defaultDriveId = String(json['default_drive_id'] ?? '');
    let resourceDriveId = String(json['resource_drive_id'] ?? '');
    let backupDriveId = String(json['backup_drive_id'] ?? '');
    if (resourceDriveId.length === 0) {
      const mig = await this.fetchDriveMigrate(accessToken);
      if (mig !== null) {
        const migRes = String(mig['resource_drive_id'] ?? '');
        const migBak = String(mig['backup_drive_id'] ?? '');
        if (migRes.length > 0) {
          resourceDriveId = migRes;
        }
        if (migBak.length > 0) {
          backupDriveId = migBak;
          if (defaultDriveId.length === 0) {
            defaultDriveId = migBak;
          }
        }
      }
    }
    return {
      userId: userId,
      nickname: nickname,
      defaultDriveId: defaultDriveId,
      resourceDriveId: resourceDriveId,
      backupDriveId: backupDriveId
    };
  }

  private async fetchDriveMigrate(accessToken: string): Promise<Record<string, Object> | null> {
    try {
      return await this.postJson(`${AlipanApi.USER_BASE}/v2/user/driveMigrate`, {}, '获取资源库信息失败', accessToken);
    } catch {
      try {
        return await this.postJson(`${AlipanApi.USER_BASE_LEGACY}/v2/user/driveMigrate`, {}, '获取资源库信息失败', accessToken);
      } catch {
        return null;
      }
    }
  }

  async getQuota(accessToken: string): Promise<QuotaInfo | null> {
    try {
      const json = await this.postJson(`${AlipanApi.API_BASE}/v2/databox/get_personal_info`, {}, '查询空间容量失败', accessToken);
      const space = json['personal_space_info'] as Record<string, Object> | undefined;
      if (space) {
        const used = Number(space['used_size'] ?? 0);
        const total = Number(space['total_size'] ?? 0);
        if (total > 0) {
          return new QuotaInfo(used, total);
        }
      }
    } catch {
      // fallback below
    }
    try {
      const json = await this.postJson(`${AlipanApi.API_BASE}/adrive/v1/user/driveCapacityDetails`, {}, '查询容量详情失败', accessToken);
      const used = Number(json['drive_used_size'] ?? 0);
      const total = Number(json['drive_total_size'] ?? 0);
      if (total > 0) {
        return new QuotaInfo(used, total);
      }
    } catch {
      // ignore
    }
    return null;
  }

  async getShareByAnonymous(shareId: string): Promise<AlipanShareAnonymous> {
    const body: Record<string, Object> = { 'share_id': shareId };
    const json = await this.postJson(`${AlipanApi.API_BASE}/adrive/v3/share_link/get_share_by_anonymous`, body, '获取阿里云盘分享信息失败');
    const title = String(json['share_title'] ?? json['share_name'] ?? json['display_name'] ?? '阿里云盘分享');
    const hasPwd = Boolean(json['has_pwd'] ?? false);
    return { shareId: shareId, title: title, hasPwd: hasPwd };
  }

  async getShareToken(shareId: string, sharePwd: string): Promise<string> {
    const body: Record<string, Object> = { 'share_id': shareId, 'share_pwd': sharePwd };
    const json = await this.postJson(`${AlipanApi.API_BASE}/v2/share_link/get_share_token`, body, '验证阿里云盘分享失败');
    const token = String(json['share_token'] ?? '');
    if (token.length === 0) {
      throw new Error('未获取到阿里云盘分享令牌');
    }
    return token;
  }

  async listShareFiles(shareId: string, shareToken: string, parentFileId: string = 'root'): Promise<ShareFile[]> {
    const merged: ShareFile[] = [];
    const seen = new Set<string>();
    let marker = '';
    for (let page = 0; page < 50; page++) {
      const body: Record<string, Object> = {
        'share_id': shareId,
        'parent_file_id': parentFileId.length > 0 ? parentFileId : 'root',
        'limit': 100,
        'order_by': 'name',
        'order_direction': 'ASC'
      };
      if (marker.length > 0) {
        body['marker'] = marker;
      }
      const json = await this.postJson(`${AlipanApi.API_BASE}/adrive/v2/file/list_by_share`, body, '获取阿里云盘分享文件列表失败', '', shareToken);
      const items = (json['items'] as Record<string, Object>[]) ?? [];
      let added = 0;
      for (let i = 0; i < items.length; i++) {
        const f = this.parseFileItem(items[i], parentFileId);
        if (f.fid.length > 0 && f.fid !== parentFileId && !seen.has(f.fid)) {
          seen.add(f.fid);
          merged.push(f);
          added++;
        }
      }
      const nextMarker = String(json['next_marker'] ?? '');
      if (nextMarker.length === 0 || nextMarker === marker || added === 0) {
        break;
      }
      marker = nextMarker;
    }
    return merged;
  }

  async listPersonalFiles(accessToken: string, driveId: string, parentFileId: string, userId: string): Promise<ShareFile[]> {
    const merged: ShareFile[] = [];
    const seen = new Set<string>();
    let marker = '';
    for (let page = 0; page < 50; page++) {
      const body: Record<string, Object> = {
        'drive_id': driveId,
        'parent_file_id': parentFileId.length > 0 ? parentFileId : 'root',
        'limit': 100,
        'all': false,
        'fields': '*',
        'url_expire_sec': 1600,
        'order_by': 'updated_at',
        'order_direction': 'DESC'
      };
      if (marker.length > 0) {
        body['marker'] = marker;
      }
      const json = await this.postAuthedJson(`${AlipanApi.API_BASE}/adrive/v3/file/list`, body, '加载阿里云盘文件列表失败', accessToken, userId);
      const items = (json['items'] as Record<string, Object>[]) ?? [];
      let added = 0;
      for (let i = 0; i < items.length; i++) {
        const f = this.parseFileItem(items[i], parentFileId);
        if (f.fid.length > 0 && !seen.has(f.fid)) {
          seen.add(f.fid);
          merged.push(f);
          added++;
        }
      }
      const nextMarker = String(json['next_marker'] ?? '');
      if (nextMarker.length === 0 || nextMarker === marker || added === 0) {
        break;
      }
      marker = nextMarker;
    }
    return merged;
  }

  async searchPersonalFiles(accessToken: string, driveId: string, keyword: string, userId: string): Promise<ShareFile[]> {
    const escaped = keyword.trim().replace(/'/g, "\\'");
    const body: Record<string, Object> = {
      'drive_id': driveId,
      'limit': 100,
      'query': `name match '${escaped}' and status = 'available'`,
      'order_by': 'updated_at DESC'
    };
    const json = await this.postAuthedJson(`${AlipanApi.API_BASE}/adrive/v3/file/search`, body, '搜索阿里云盘文件失败', accessToken, userId);
    const items = (json['items'] as Record<string, Object>[]) ?? [];
    const out: ShareFile[] = [];
    for (let i = 0; i < items.length; i++) {
      out.push(this.parseFileItem(items[i], 'root'));
    }
    return out;
  }

  async createFolder(accessToken: string, driveId: string, parentFileId: string, name: string, userId: string): Promise<string> {
    const body: Record<string, Object> = {
      'drive_id': driveId,
      'parent_file_id': parentFileId.length > 0 ? parentFileId : 'root',
      'name': name.trim(),
      'type': 'folder',
      'check_name_mode': 'refuse'
    };
    const json = await this.postAuthedJson(`${AlipanApi.API_BASE}/adrive/v2/file/createWithFolders`, body, '新建文件夹失败', accessToken, userId);
    return String(json['file_id'] ?? '');
  }

  async renameFile(accessToken: string, driveId: string, fileId: string, newName: string, userId: string): Promise<void> {
    const body: Record<string, Object> = {
      'drive_id': driveId,
      'file_id': fileId,
      'name': newName.trim(),
      'check_name_mode': 'refuse'
    };
    await this.postAuthedJson(`${AlipanApi.API_BASE}/v3/file/update`, body, '重命名失败', accessToken, userId);
  }

  private makeBatchItem(id: string, url: string, innerBody: Record<string, Object>): BatchSubRequest {
    const hdr: BatchHeaders = { 'Content-Type': 'application/json' };
    return { id: id, method: 'POST', url: url, headers: hdr, body: innerBody };
  }

  async moveFiles(accessToken: string, driveId: string, fileIds: string[], toParentFileId: string, userId: string): Promise<void> {
    const requests: BatchSubRequest[] = [];
    for (let i = 0; i < fileIds.length; i++) {
      const innerBody: Record<string, Object> = {
        'drive_id': driveId,
        'file_id': fileIds[i],
        'to_parent_file_id': toParentFileId.length > 0 ? toParentFileId : 'root',
        'auto_rename': true
      };
      requests.push(this.makeBatchItem(fileIds[i], '/file/move', innerBody));
    }
    await this.postAuthedJson(`${AlipanApi.API_BASE}/adrive/v4/batch`, { 'requests': requests, 'resource': 'file' }, '移动文件失败', accessToken, userId);
  }

  async trashFiles(accessToken: string, driveId: string, fileIds: string[], userId: string): Promise<void> {
    const requests: BatchSubRequest[] = [];
    for (let i = 0; i < fileIds.length; i++) {
      const innerBody: Record<string, Object> = { 'drive_id': driveId, 'file_id': fileIds[i] };
      requests.push(this.makeBatchItem(fileIds[i], '/recyclebin/trash', innerBody));
    }
    await this.postAuthedJson(`${AlipanApi.API_BASE}/adrive/v4/batch`, { 'requests': requests, 'resource': 'file' }, '移入回收站失败', accessToken, userId);
  }

  async deleteFiles(accessToken: string, driveId: string, fileIds: string[], userId: string): Promise<void> {
    const requests: BatchSubRequest[] = [];
    for (let i = 0; i < fileIds.length; i++) {
      const innerBody: Record<string, Object> = { 'drive_id': driveId, 'file_id': fileIds[i] };
      requests.push(this.makeBatchItem(fileIds[i], '/file/delete', innerBody));
    }
    await this.postAuthedJson(`${AlipanApi.API_BASE}/adrive/v4/batch`, { 'requests': requests, 'resource': 'file' }, '删除文件失败', accessToken, userId);
  }

  async saveShareFiles(
    accessToken: string,
    shareId: string,
    shareToken: string,
    fileIds: string[],
    toDriveId: string,
    toParentFileId: string,
    userId: string
  ): Promise<string[]> {
    const requests: BatchSubRequest[] = [];
    for (let i = 0; i < fileIds.length; i++) {
      const innerBody: Record<string, Object> = {
        'file_id': fileIds[i],
        'share_id': shareId,
        'auto_rename': true,
        'to_parent_file_id': toParentFileId.length > 0 ? toParentFileId : 'root',
        'to_drive_id': toDriveId
      };
      requests.push(this.makeBatchItem(fileIds[i], '/file/copy', innerBody));
    }
    const json = await this.postAuthedJson(
      `${AlipanApi.API_BASE}/adrive/v4/batch`,
      { 'requests': requests, 'resource': 'file' },
      '转存到阿里云盘失败',
      accessToken,
      userId,
      shareToken
    );
    const responses = (json['responses'] as Record<string, Object>[]) ?? [];
    const savedIds: string[] = [];
    for (let i = 0; i < responses.length; i++) {
      const item = responses[i];
      const status = Number(item['status'] ?? 200);
      const itemBody = (item['body'] as Record<string, Object>) ?? {};
      if (status >= 400) {
        const c = String(itemBody['code'] ?? '');
        const m = String(itemBody['message'] ?? '');
        throw new Error(AlipanApi.mapError(c, m, `转存失败 (HTTP ${status})`));
      }
      const fid = String(itemBody['file_id'] ?? '');
      if (fid.length > 0) {
        savedIds.push(fid);
      }
    }
    return savedIds;
  }

  async createShareLink(
    accessToken: string,
    driveId: string,
    fileIds: string[],
    expiredType: ShareExpire,
    passcode: string,
    userId: string
  ): Promise<ShareInfo> {
    const days = ShareExpireHelper.daysOrNull(expiredType);
    let expiration = '';
    if (days !== null) {
      const target = new Date(Date.now() + days * 24 * 60 * 60 * 1000);
      expiration = target.toISOString();
    }
    const body: Record<string, Object> = {
      'drive_id': driveId,
      'file_id_list': fileIds,
      'expiration': expiration,
      'share_pwd': passcode.trim()
    };
    const json = await this.postAuthedJson(`${AlipanApi.API_BASE}/adrive/v2/share_link/create`, body, '创建阿里云盘分享失败', accessToken, userId);
    const shareId = String(json['share_id'] ?? '');
    const shareUrl = String(json['share_url'] ?? `https://www.alipan.com/s/${shareId}`);
    const pwd = String(json['share_pwd'] ?? passcode);
    const title = String(json['share_name'] ?? '阿里云盘分享');
    return new ShareInfo(shareUrl, pwd, shareId, title, expiredType);
  }

  async getPersonalDownloadLink(
    accessToken: string,
    driveId: string,
    file: ShareFile,
    userId: string
  ): Promise<DownloadLink> {
    const body: Record<string, Object> = {
      'drive_id': driveId,
      'file_id': file.fid,
      'expire_sec': 14400
    };
    const json = await this.postAuthedJson(`${AlipanApi.API_BASE}/v2/file/get_download_url`, body, '获取阿里云盘下载直链失败', accessToken, userId);
    const url = String(json['url'] ?? '');
    if (url.length === 0) {
      throw new Error('阿里云盘未返回下载链接');
    }
    const size = Number(json['size'] ?? file.fsize);
    const referer = await this.resolveDownloadReferer(url);
    const headers = new Map<string, string>();
    headers.set('User-Agent', HttpClient.DEFAULT_UA);
    headers.set('Referer', referer);
    return new DownloadLink(file.fid, file.fname, url, size > 0 ? size : file.fsize, headers, referer);
  }

  async getShareDownloadLink(
    accessToken: string,
    shareId: string,
    shareToken: string,
    file: ShareFile,
    driveId: string,
    userId: string
  ): Promise<DownloadLink> {
    // 1. Try direct share download link first
    try {
      const body: Record<string, Object> = {
        'share_id': shareId,
        'file_id': file.fid,
        'expire_sec': 600
      };
      const json = await this.postAuthedJson(
        `${AlipanApi.API_BASE}/v2/file/get_share_link_download_url`,
        body,
        '获取分享下载链接失败',
        accessToken,
        userId,
        shareToken
      );
      const url = String(json['download_url'] ?? json['url'] ?? '');
      if (url.length > 0) {
        const referer = await this.resolveDownloadReferer(url);
        const headers = new Map<string, string>();
        headers.set('User-Agent', HttpClient.DEFAULT_UA);
        headers.set('Referer', referer);
        return new DownloadLink(file.fid, file.fname, url, file.fsize, headers, referer);
      }
    } catch {
      // Fall back to temp save -> personal download link
    }
    // 2. Fallback: save into .yunx_temp -> getPersonalDownloadLink -> mark cleanup
    const tempDirId = await this.ensureTempDir(accessToken, driveId, userId);
    const savedIds = await this.saveShareFiles(accessToken, shareId, shareToken, [file.fid], driveId, tempDirId, userId);
    if (savedIds.length === 0) {
      throw new Error('临时转存失败，无法获取阿里云盘直链');
    }
    const savedFid = savedIds[0];
    const personalFile = new ShareFile(savedFid, file.fname, file.fsize, false, tempDirId);
    const link = await this.getPersonalDownloadLink(accessToken, driveId, personalFile, userId);
    link.cleanupDirFid = savedFid;
    link.cleanupDriveId = driveId;
    return link;
  }

  async ensureTempDir(accessToken: string, driveId: string, userId: string): Promise<string> {
    const rootItems = await this.listPersonalFiles(accessToken, driveId, 'root', userId);
    for (let i = 0; i < rootItems.length; i++) {
      if (rootItems[i].isdir && rootItems[i].fname === AlipanApi.TEMP_DIR_NAME) {
        return rootItems[i].fid;
      }
    }
    return await this.createFolder(accessToken, driveId, 'root', AlipanApi.TEMP_DIR_NAME, userId);
  }

  async resolveDownloadReferer(downloadUrl: string): Promise<string> {
    const hostMatch = downloadUrl.match(/^https?:\/\/([^\/:]+)/i);
    const hostKey = hostMatch && hostMatch[1] ? hostMatch[1].toLowerCase() : '';
    const cached = this.verifiedReferers.get(hostKey) ?? this.verifiedReferers.get('*') ?? '';
    const query = FormatUtils.parseQueryParams(downloadUrl);
    const addHdr = (query.get('x-oss-additional-headers') ?? '').toLowerCase();
    if (!addHdr.includes('referer')) {
      return cached.length > 0 ? cached : AlipanApi.DOWNLOAD_REFERER_PRIMARY;
    }
    const candidates: string[] = [];
    if (cached.length > 0) {
      candidates.push(cached);
    }
    const first = hostKey.includes('alipan') ? AlipanApi.DOWNLOAD_REFERER_FALLBACK : AlipanApi.DOWNLOAD_REFERER_PRIMARY;
    const second = hostKey.includes('alipan') ? AlipanApi.DOWNLOAD_REFERER_PRIMARY : AlipanApi.DOWNLOAD_REFERER_FALLBACK;
    if (!candidates.includes(first)) {
      candidates.push(first);
    }
    if (!candidates.includes(second)) {
      candidates.push(second);
    }
    for (let i = 0; i < candidates.length; i++) {
      const cand = candidates[i];
      const hdr = new Map<string, string>();
      hdr.set('User-Agent', HttpClient.DEFAULT_UA);
      hdr.set('Referer', cand);
      hdr.set('Range', 'bytes=0-0');
      try {
        const resp = await HttpClient.get(downloadUrl, hdr, 10000);
        if ((resp.statusCode >= 200 && resp.statusCode < 300) || resp.statusCode === 416) {
          if (hostKey.length > 0) {
            this.verifiedReferers.set(hostKey, cand);
          }
          this.verifiedReferers.set('*', cand);
          return cand;
        }
      } catch {
        // try next candidate
      }
    }
    return cached.length > 0 ? cached : AlipanApi.DOWNLOAD_REFERER_PRIMARY;
  }

  private parseFileItem(item: Record<string, Object>, fallbackParent: string): ShareFile {
    const fid = String(item['file_id'] ?? '');
    const name = String(item['name'] ?? '');
    const type = String(item['type'] ?? '');
    const isdir = type === 'folder';
    const size = isdir ? 0 : Number(item['size'] ?? 0);
    const pdir = String(item['parent_file_id'] ?? fallbackParent);
    const updatedAt = String(item['updated_at'] ?? item['created_at'] ?? '');
    return new ShareFile(fid, name, size, isdir, pdir, '', updatedAt);
  }
}
