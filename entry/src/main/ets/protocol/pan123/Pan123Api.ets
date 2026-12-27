import { HttpClient } from '../../common/HttpClient';
import { CryptoUtils } from '../../common/CryptoUtils';
import { FormatUtils } from '../../common/FormatUtils';
import { DownloadLink, QuotaInfo, ShareExpire, ShareExpireHelper, ShareFile, ShareInfo } from '../../model/ShareModels';

const SIGN_TABLE = 'adefghlmyijnopkqrstubcvwsz';
const SIGN_OFFSET_SECONDS = 57600;

export class Pan123SignPair {
  authKey: string;
  authValue: string;

  constructor(authKey: string, authValue: string) {
    this.authKey = authKey;
    this.authValue = authValue;
  }
}

export class Pan123Api {
  static readonly API_BASE = 'https://yun.123pan.cn';
  static readonly LOGIN_URL = 'https://user.123pan.cn/api/user/sign_in';
  static readonly DOWNLOAD_BASE = 'https://www.123865.com';
  static readonly DOWNLOAD_REFERER = 'https://yun.123pan.cn/';
  private static crcTable: Uint32Array | null = null;
  private deviceUuid: string = CryptoUtils.md5Hex('yunx-harmony-123pan-device');

  static crc32Hex(input: string): string {
    if (Pan123Api.crcTable === null) {
      const t = new Uint32Array(256);
      for (let i = 0; i < 256; i++) {
        let c = i;
        for (let k = 0; k < 8; k++) {
          c = (c & 1) !== 0 ? (0xedb88320 ^ (c >>> 1)) >>> 0 : (c >>> 1);
        }
        t[i] = c >>> 0;
      }
      Pan123Api.crcTable = t;
    }
    const bytes = CryptoUtils.utf8ToBytes(input);
    let crc = 0xffffffff;
    const table = Pan123Api.crcTable;
    for (let i = 0; i < bytes.length; i++) {
      crc = (table[(crc ^ bytes[i]) & 0xff] ^ (crc >>> 8)) >>> 0;
    }
    return ((crc ^ 0xffffffff) >>> 0).toString(16);
  }

  static makeSign(path: string, tsSec?: number): Pan123SignPair {
    const ts = tsSec !== undefined ? tsSec : Math.floor(Date.now() / 1000);
    const d = new Date((ts + SIGN_OFFSET_SECONDS) * 1000);
    const pad = (n: number): string => n < 10 ? `0${n}` : `${n}`;
    const minute = `${d.getUTCFullYear()}${pad(d.getUTCMonth() + 1)}${pad(d.getUTCDate())}${pad(d.getUTCHours())}${pad(d.getUTCMinutes())}`;
    let sub = '';
    for (let i = 0; i < minute.length; i++) {
      const digit = minute.charCodeAt(i) - 48;
      sub += digit >= 0 && digit < SIGN_TABLE.length ? SIGN_TABLE.charAt(digit) : minute.charAt(i);
    }
    const authKey = Pan123Api.crc32Hex(sub);
    const rand = Math.floor(Math.random() * 10000000);
    const payload = `${ts}|${rand}|${path}|web|3|${authKey}`;
    const authValue = `${ts}-${rand}-${Pan123Api.crc32Hex(payload)}`;
    return new Pan123SignPair(authKey, authValue);
  }

  private signedHeaders(path: string, token: string, platform: string = 'web', appVersion: string = '3'): Map<string, string> {
    const sign = Pan123Api.makeSign(path);
    const hdr = new Map<string, string>();
    hdr.set('platform', platform);
    hdr.set('app-version', appVersion);
    hdr.set('loginuuid', this.deviceUuid);
    hdr.set('User-Agent', HttpClient.DEFAULT_UA);
    hdr.set('Origin', Pan123Api.API_BASE);
    hdr.set('Referer', Pan123Api.DOWNLOAD_REFERER);
    hdr.set('auth-key', sign.authKey);
    hdr.set('auth-value', sign.authValue);
    if (token.trim().length > 0) {
      const clean = token.trim().replace(/^Bearer\s+/i, '');
      hdr.set('Authorization', `Bearer ${clean}`);
    }
    return hdr;
  }

  async passwordLogin(passport: string, password: string): Promise<string> {
    const account = passport.trim();
    if (account.length === 0 || password.length === 0) {
      throw new Error('请输入 123 云盘账号和密码');
    }
    const hdr = new Map<string, string>();
    hdr.set('platform', 'web');
    hdr.set('app-version', '132');
    hdr.set('loginuuid', this.deviceUuid);
    hdr.set('Origin', 'https://user.123pan.cn');
    hdr.set('Referer', 'https://user.123pan.cn/');
    hdr.set('User-Agent', HttpClient.DEFAULT_UA);
    const body = JSON.stringify({ 'passport': account, 'password': password, 'remember': false });
    const resp = await HttpClient.postJson(Pan123Api.LOGIN_URL, body, hdr);
    const json = resp.jsonObject();
    const code = Number(json['code'] ?? -1);
    const data = json['data'] as Record<string, Object> | undefined;
    const token = data ? String(data['token'] ?? '') : '';
    if (code !== 200 || token.length === 0) {
      throw new Error(String(json['message'] ?? '123 云盘账号或密码错误'));
    }
    return token;
  }

  async searchPersonalFiles(keyword: string, token: string): Promise<ShareFile[]> {
    const path = '/b/api/file/list/new';
    const qs = `driveId=0&limit=100&next=0&orderBy=file_name&orderDirection=asc&parentFileId=0&trashed=false&SearchData=${encodeURIComponent(keyword.trim())}&Page=1&OnlyLookAbnormalFile=0`;
    const resp = await HttpClient.get(`${Pan123Api.API_BASE}${path}?${qs}`, this.signedHeaders(path, token));
    const data = resp.jsonObject()['data'] as Record<string, Object> | undefined;
    const list = data ? ((data['InfoList'] as Record<string, Object>[]) ?? []) : [];
    return this.parseFileList(list, '0');
  }

  async saveShareFiles(shareKey: string, files: ShareFile[], toParentId: string, token: string): Promise<void> {
    const path = '/b/api/restful/goapi/v1/file/copy/save';
    const ids: number[] = [];
    for (let i = 0; i < files.length; i++) {
      ids.push(Number(files[i].fid) || 0);
    }
    const body = JSON.stringify({
      'shareKey': shareKey,
      'fileIdList': ids,
      'parentFileId': Number(toParentId) || 0
    });
    const resp = await HttpClient.postJson(`https://${shareKey}.mshare.123pan.cn${path}`, body, this.signedHeaders(path, token));
    const json = resp.jsonObject();
    if (Number(json['code'] ?? -1) !== 0) {
      throw new Error(String(json['message'] ?? '转存到 123 云盘失败'));
    }
  }

  async fetchNickname(token: string): Promise<string> {
    const path = '/b/api/user/info';
    const resp = await HttpClient.get(`${Pan123Api.API_BASE}${path}`, this.signedHeaders(path, token));
    const json = resp.jsonObject();
    const data = json['data'] as Record<string, Object> | undefined;
    if (Number(json['code'] ?? -1) !== 0 || !data) {
      throw new Error(String(json['message'] ?? '123云盘 Token 无效或已过期'));
    }
    return String(data['Nickname'] ?? data['Passport'] ?? '123云盘用户');
  }

  async getQuota(token: string): Promise<QuotaInfo | null> {
    try {
      const path = '/b/api/user/info';
      const resp = await HttpClient.get(`${Pan123Api.API_BASE}${path}`, this.signedHeaders(path, token));
      const data = resp.jsonObject()['data'] as Record<string, Object> | undefined;
      if (!data) {
        return null;
      }
      const used = Number(data['SpaceUsed'] ?? 0);
      const total = Number(data['SpacePermanent'] ?? 0) + Number(data['SpaceTemp'] ?? 0);
      return total > 0 ? new QuotaInfo(used, total) : null;
    } catch {
      return null;
    }
  }

  async listShareFiles(shareKey: string, sharePwd: string, parentFileId: string = '0'): Promise<ShareFile[]> {
    const qs = `limit=100&next=1&orderBy=file_name&orderDirection=asc&shareKey=${encodeURIComponent(shareKey)}&SharePwd=${encodeURIComponent(sharePwd)}&ParentFileId=${encodeURIComponent(parentFileId)}&Page=1`;
    const hdr = new Map<string, string>();
    hdr.set('User-Agent', 'Dart/3.12 (dart:io)');
    hdr.set('platform', 'web');
    hdr.set('app-version', '3');
    const resp = await HttpClient.get(`${Pan123Api.API_BASE}/b/api/share/get?${qs}`, hdr);
    const json = resp.jsonObject();
    if (Number(json['code'] ?? -1) !== 0) {
      throw new Error(String(json['message'] ?? '获取 123云盘分享失败'));
    }
    const data = json['data'] as Record<string, Object> | undefined;
    const list = data ? ((data['InfoList'] as Record<string, Object>[]) ?? []) : [];
    return this.parseFileList(list, parentFileId);
  }

  async listPersonalFiles(parentFileId: string, token: string): Promise<ShareFile[]> {
    const path = '/b/api/file/list/new';
    const qs = `driveId=0&limit=100&next=0&orderBy=file_name&orderDirection=asc&parentFileId=${encodeURIComponent(parentFileId)}&trashed=false&SearchData=&Page=1&OnlyLookAbnormalFile=0`;
    const resp = await HttpClient.get(`${Pan123Api.API_BASE}${path}?${qs}`, this.signedHeaders(path, token));
    const json = resp.jsonObject();
    if (Number(json['code'] ?? -1) !== 0) {
      throw new Error(String(json['message'] ?? '加载 123云盘目录失败'));
    }
    const data = json['data'] as Record<string, Object> | undefined;
    const list = data ? ((data['InfoList'] as Record<string, Object>[]) ?? []) : [];
    return this.parseFileList(list, parentFileId);
  }

  async createFolder(parentFileId: string, name: string, token: string): Promise<string> {
    const path = '/b/api/file/upload_request';
    const body = JSON.stringify({
      'driveId': 0,
      'etag': '',
      'fileName': name.trim(),
      'parentFileId': Number(parentFileId) || 0,
      'size': 0,
      'type': 1,
      'duplicate': 1,
      'NotReuse': true
    });
    const resp = await HttpClient.postJson(`${Pan123Api.API_BASE}${path}`, body, this.signedHeaders(path, token));
    const data = resp.jsonObject()['data'] as Record<string, Object> | undefined;
    const info = data ? (data['Info'] as Record<string, Object> | undefined) : undefined;
    return info ? String(info['FileId'] ?? '') : '';
  }

  async renameFile(fileId: string, newName: string, token: string): Promise<void> {
    const path = '/b/api/file/rename';
    const body = JSON.stringify({ 'driveId': 0, 'fileId': Number(fileId) || 0, 'fileName': newName.trim() });
    const resp = await HttpClient.postJson(`${Pan123Api.API_BASE}${path}`, body, this.signedHeaders(path, token));
    if (Number(resp.jsonObject()['code'] ?? -1) !== 0) {
      throw new Error(String(resp.jsonObject()['message'] ?? '重命名失败'));
    }
  }

  async deleteFiles(fileIds: string[], token: string): Promise<void> {
    const path = '/b/api/file/trash';
    const infos: Record<string, Object>[] = [];
    for (let i = 0; i < fileIds.length; i++) {
      infos.push({ 'FileId': Number(fileIds[i]) || 0 });
    }
    const body = JSON.stringify({ 'driveId': 0, 'fileTrashInfoList': infos, 'operation': true });
    const resp = await HttpClient.postJson(`${Pan123Api.API_BASE}${path}`, body, this.signedHeaders(path, token));
    if (Number(resp.jsonObject()['code'] ?? -1) !== 0) {
      throw new Error(String(resp.jsonObject()['message'] ?? '删除失败'));
    }
  }

  async moveFiles(fileIds: string[], toParentId: string, token: string): Promise<void> {
    const path = '/b/api/file/mod_pid';
    const ids: number[] = [];
    for (let i = 0; i < fileIds.length; i++) {
      ids.push(Number(fileIds[i]) || 0);
    }
    const body = JSON.stringify({ 'fileIdList': ids, 'parentFileId': Number(toParentId) || 0 });
    const resp = await HttpClient.postJson(`${Pan123Api.API_BASE}${path}`, body, this.signedHeaders(path, token));
    if (Number(resp.jsonObject()['code'] ?? -1) !== 0) {
      throw new Error(String(resp.jsonObject()['message'] ?? '移动失败'));
    }
  }

  async createShareLink(fileIds: string[], title: string, expiredType: ShareExpire, passcode: string, token: string): Promise<ShareInfo> {
    const path = '/b/api/share/create';
    const days = ShareExpireHelper.daysOrNull(expiredType);
    const expiration = days === null
      ? '2099-12-12T08:00:00+08:00'
      : new Date(Date.now() + days * 86400000).toISOString();
    const body = JSON.stringify({
      'driveId': 0,
      'expiration': expiration,
      'fileIdList': fileIds.join(','),
      'shareName': title,
      'sharePwd': passcode.trim()
    });
    const resp = await HttpClient.postJson(`${Pan123Api.API_BASE}${path}`, body, this.signedHeaders(path, token));
    const data = resp.jsonObject()['data'] as Record<string, Object> | undefined;
    const key = data ? String(data['ShareKey'] ?? '') : '';
    if (key.length === 0) {
      throw new Error(String(resp.jsonObject()['message'] ?? '创建 123云盘分享失败'));
    }
    return new ShareInfo(`https://www.123pan.com/s/${key}`, passcode, key, title, expiredType);
  }

  async getShareDownloadLink(shareKey: string, file: ShareFile, token: string): Promise<DownloadLink> {
    const parts = file.fidToken.split('|');
    const s3KeyFlag = parts.length > 0 ? parts[0] : '';
    const etag = parts.length > 1 ? parts[1] : '';
    const path = '/b/api/share/download/info';
    const body = JSON.stringify({
      'ShareKey': shareKey,
      'FileID': Number(file.fid) || 0,
      'S3keyFlag': s3KeyFlag,
      'Size': file.fsize,
      'Etag': etag
    });
    const resp = await HttpClient.postJson(`${Pan123Api.DOWNLOAD_BASE}${path}`, body, this.signedHeaders(path, token, 'android', '39'));
    const data = resp.jsonObject()['data'] as Record<string, Object> | undefined;
    const rawUrl = data ? String(data['DownloadURL'] ?? '') : '';
    if (rawUrl.length === 0) {
      throw new Error(String(resp.jsonObject()['message'] ?? '获取 123云盘分享直链失败'));
    }
    const finalUrl = await this.resolveRedirectUrl(this.decodeParamsUrl(rawUrl));
    const hdr = new Map<string, string>();
    hdr.set('User-Agent', HttpClient.DEFAULT_UA);
    hdr.set('Referer', Pan123Api.DOWNLOAD_REFERER);
    return new DownloadLink(file.fid, file.fname, finalUrl, file.fsize, hdr, Pan123Api.DOWNLOAD_REFERER);
  }

  async getPersonalDownloadLink(file: ShareFile, token: string): Promise<DownloadLink> {
    const parts = file.fidToken.split('|');
    const s3KeyFlag = parts.length > 0 ? parts[0] : '';
    const etag = parts.length > 1 ? parts[1] : '';
    const path = '/api/file/download_info';
    const body = JSON.stringify({
      'driveId': 0,
      'etag': etag,
      'fileId': Number(file.fid) || 0,
      's3keyFlag': s3KeyFlag,
      'type': 0,
      'fileName': file.fname,
      'size': file.fsize
    });
    const resp = await HttpClient.postJson(`${Pan123Api.API_BASE}${path}`, body, this.signedHeaders(path, token));
    const data = resp.jsonObject()['data'] as Record<string, Object> | undefined;
    const rawUrl = data ? String(data['DownloadUrl'] ?? data['DownloadURL'] ?? '') : '';
    if (rawUrl.length === 0) {
      throw new Error(String(resp.jsonObject()['message'] ?? '获取 123云盘直链失败'));
    }
    const finalUrl = await this.resolveRedirectUrl(this.decodeParamsUrl(rawUrl));
    const hdr = new Map<string, string>();
    hdr.set('User-Agent', HttpClient.DEFAULT_UA);
    hdr.set('Referer', Pan123Api.DOWNLOAD_REFERER);
    return new DownloadLink(file.fid, file.fname, finalUrl, file.fsize, hdr, Pan123Api.DOWNLOAD_REFERER);
  }

  private decodeParamsUrl(rawUrl: string): string {
    const qs = FormatUtils.parseQueryParams(rawUrl);
    const params = qs.get('params') ?? '';
    if (params.length === 0) {
      return rawUrl;
    }
    try {
      const decoded = CryptoUtils.bytesToUtf8(CryptoUtils.base64Decode(params));
      return decoded.startsWith('http') ? decoded : rawUrl;
    } catch {
      return rawUrl;
    }
  }

  private async resolveRedirectUrl(url: string): Promise<string> {
    if (!url.includes('auto_redirect=0')) {
      return url;
    }
    try {
      const hdr = new Map<string, string>();
      hdr.set('Referer', Pan123Api.DOWNLOAD_REFERER);
      const resp = await HttpClient.get(url, hdr, 15000);
      const data = resp.jsonObject()['data'] as Record<string, Object> | undefined;
      const redir = data ? String(data['redirect_url'] ?? '') : '';
      return redir.startsWith('http') ? redir : url;
    } catch {
      return url;
    }
  }

  private parseFileList(list: Record<string, Object>[], fallbackParent: string): ShareFile[] {
    const out: ShareFile[] = [];
    for (let i = 0; i < list.length; i++) {
      const item = list[i];
      const fid = String(item['FileId'] ?? '');
      const fname = String(item['FileName'] ?? '');
      const isdir = Number(item['Type'] ?? 0) === 1;
      const fsize = isdir ? 0 : Number(item['Size'] ?? 0);
      const s3 = String(item['S3KeyFlag'] ?? '');
      const etag = String(item['Etag'] ?? '');
      const mtime = String(item['UpdateAt'] ?? item['CreateAt'] ?? '');
      out.push(new ShareFile(fid, fname, fsize, isdir, fallbackParent, `${s3}|${etag}`, mtime));
    }
    return out;
  }
}
