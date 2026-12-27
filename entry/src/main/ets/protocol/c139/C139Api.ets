import { HttpClient } from '../../common/HttpClient';
import { CryptoUtils } from '../../common/CryptoUtils';
import { DownloadLink, QuotaInfo, ShareFile } from '../../model/ShareModels';

export interface C139ShareInit {
  title: string;
  passwd: string;
  files: ShareFile[];
}

export class C139Api {
  static readonly SHARE_BASE = 'https://share-kd-njs.yun.139.com';
  static readonly CLOUD_BASE = 'https://personal-kd-njs.yun.139.com';
  static readonly SHARE_LIST_URL = `${C139Api.SHARE_BASE}/yun-share/richlifeApp/devapp/IOutLink/getOutLinkInfoV6`;
  static readonly SHARE_LINK_URL = `${C139Api.SHARE_BASE}/yun-share/richlifeApp/devapp/IOutLink/dlFromOutLinkV3`;
  static readonly SHARE_GENERAL_URL = `${C139Api.SHARE_BASE}/yun-share/richlifeApp/devapp/IOutLink/getOutLinkGeneral`;
  static readonly FILE_LIST_URL = `${C139Api.CLOUD_BASE}/hcy/file/list`;
  static readonly FILE_CREATE_URL = `${C139Api.CLOUD_BASE}/hcy/file/create`;
  static readonly FILE_UPDATE_URL = `${C139Api.CLOUD_BASE}/hcy/file/update`;
  static readonly BATCH_MOVE_URL = `${C139Api.CLOUD_BASE}/hcy/file/batchMove`;
  static readonly BATCH_TRASH_URL = `${C139Api.CLOUD_BASE}/hcy/recyclebin/batchTrash`;
  static readonly DOWNLOAD_URL = `${C139Api.CLOUD_BASE}/hcy/file/getDownloadUrl`;
  static readonly SHARE_AES_KEY = 'PVGDwmcvfs1uV3d1';
  static readonly X_DEVICEINFO = '||9|7.17.9|chrome|116.0.0.0|2cdaf7ada9e353c70eba99092e177991||windows 10||zh-CN|||';
  static readonly X_CLIENT_INFO = '||9|7.17.9|chrome|116.0.0.0|2cdaf7ada9e353c70eba99092e177991||windows 10||zh-CN|||dW5kZWZpbmVk||';

  static extractAuthorization(rawCred: string): string {
    const trimmed = rawCred.trim();
    if (trimmed.startsWith('Basic ')) {
      return trimmed;
    }
    const parts = trimmed.split(';');
    for (let i = 0; i < parts.length; i++) {
      const kv = parts[i].trim();
      if (kv.startsWith('authorization=')) {
        const v = kv.slice('authorization='.length).trim();
        if (v.length > 0) {
          return v.startsWith('Basic ') ? v : `Basic ${v}`;
        }
      }
    }
    return '';
  }

  static accountFromAuthorization(authorization: string): string {
    try {
      const b64 = authorization.replace(/^Basic\s+/i, '').trim();
      const decoded = CryptoUtils.bytesToUtf8(CryptoUtils.base64Decode(b64));
      const segs = decoded.split(':');
      return segs.length > 1 ? segs[1].trim() : '';
    } catch {
      return '';
    }
  }

  static calSign(bodyJson: string, ts: string, rand: string): string {
    const encoded = encodeURIComponent(bodyJson);
    const chars = encoded.split('').sort().join('');
    const b64 = CryptoUtils.base64Encode(CryptoUtils.utf8ToBytes(chars));
    const combined = CryptoUtils.md5Hex(b64) + CryptoUtils.md5Hex(`${ts}:${rand}`);
    return CryptoUtils.md5Hex(combined).toUpperCase();
  }

  static signHeader(bodyJson: string): string {
    const d = new Date();
    const pad = (n: number): string => n < 10 ? `0${n}` : `${n}`;
    const ts = `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())} ${pad(d.getHours())}:${pad(d.getMinutes())}:${pad(d.getSeconds())}`;
    const pool = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    let rand = '';
    for (let i = 0; i < 16; i++) {
      rand += pool.charAt(Math.floor(Math.random() * pool.length));
    }
    return `${ts},${rand},${C139Api.calSign(bodyJson, ts, rand)}`;
  }

  private cloudHeaders(bodyJson: string, authorization: string): Map<string, string> {
    const hdr = new Map<string, string>();
    hdr.set('User-Agent', HttpClient.DEFAULT_UA);
    hdr.set('Origin', 'https://yun.139.com');
    hdr.set('Referer', 'https://yun.139.com/');
    hdr.set('Accept', 'application/json, text/plain, */*');
    hdr.set('Content-Type', 'application/json;charset=UTF-8');
    hdr.set('Authorization', authorization);
    hdr.set('mcloud-sign', C139Api.signHeader(bodyJson));
    hdr.set('mcloud-version', '7.17.9');
    hdr.set('mcloud-client', '10701');
    hdr.set('mcloud-channel', '1000101');
    hdr.set('x-yun-channel-source', '10000034');
    hdr.set('x-yun-module-type', '100');
    hdr.set('x-m4c-src', '10002');
    hdr.set('x-m4c-caller', 'PC');
    hdr.set('x-deviceinfo', C139Api.X_DEVICEINFO);
    hdr.set('x-client-info', C139Api.X_CLIENT_INFO);
    return hdr;
  }

  private async sharePostEncrypted(url: string, plainJson: string, authorization: string = ''): Promise<Record<string, Object>> {
    const enc = await CryptoUtils.aes128CbcEncryptBase64(plainJson, C139Api.SHARE_AES_KEY);
    const hdr = new Map<string, string>();
    hdr.set('User-Agent', HttpClient.DEFAULT_UA);
    hdr.set('Origin', 'https://yun.139.com');
    hdr.set('Referer', 'https://yun.139.com/');
    hdr.set('Accept-Encoding', 'identity');
    hdr.set('Content-Type', 'application/json;charset=UTF-8');
    hdr.set('mcloud-sign', C139Api.signHeader(plainJson));
    hdr.set('mcloud-version', '7.17.9');
    hdr.set('mcloud-client', '10701');
    hdr.set('mcloud-channel', '1000101');
    hdr.set('x-deviceinfo', C139Api.X_DEVICEINFO);
    if (authorization.length > 0) {
      hdr.set('Authorization', authorization);
    }
    const resp = await HttpClient.postJson(url, JSON.stringify(enc), hdr);
    const rawText = resp.body.trim();
    if (rawText.startsWith('{')) {
      return JSON.parse(rawText) as Record<string, Object>;
    }
    const stripped = rawText.startsWith('"') && rawText.endsWith('"') ? rawText.slice(1, -1) : rawText;
    const decrypted = await CryptoUtils.aes128CbcDecryptBase64(stripped, C139Api.SHARE_AES_KEY);
    return JSON.parse(decrypted) as Record<string, Object>;
  }

  private async cloudPost(url: string, bodyObj: Record<string, Object>, rawCred: string): Promise<Record<string, Object>> {
    const authorization = C139Api.extractAuthorization(rawCred);
    if (authorization.length === 0) {
      throw new Error('139 网盘登录态缺少 authorization，请重新登录');
    }
    const bodyStr = JSON.stringify(bodyObj);
    const resp = await HttpClient.postJson(url, bodyStr, this.cloudHeaders(bodyStr, authorization));
    const json = resp.jsonObject();
    if (json['success'] === false) {
      throw new Error(String(json['message'] ?? json['desc'] ?? '139 网盘操作失败'));
    }
    return json;
  }

  async fetchNickname(rawCred: string): Promise<string> {
    const auth = C139Api.extractAuthorization(rawCred);
    if (auth.length === 0) {
      throw new Error('请粘贴含 authorization 的 139 网盘 Cookie 或 Basic 凭据');
    }
    await this.listPersonalFiles('/', rawCred);
    const account = C139Api.accountFromAuthorization(auth);
    return account.length > 0 ? account : '139网盘用户';
  }

  async getQuota(_rawCred: string): Promise<QuotaInfo | null> {
    return null;
  }

  async resolveShare(linkId: string, pwd: string): Promise<C139ShareInit> {
    let title = `139网盘分享 ${linkId}`;
    let effectivePwd = pwd.trim();
    try {
      const genInner: Record<string, Object> = { 'linkID': linkId, 'isPasswd': 1, 'account': '' };
      const genOuter: Record<string, Object> = { 'getOutLinkGeneralReq': genInner };
      const genJson = await this.sharePostEncrypted(C139Api.SHARE_GENERAL_URL, JSON.stringify(genOuter));
      const data = genJson['data'] as Record<string, Object> | undefined;
      const respObj = data ? (data['getOutLinkGeneralResp'] as Record<string, Object> | undefined) : undefined;
      const arr = respObj ? ((respObj['outLinkGeneral'] as Record<string, Object>[]) ?? []) : [];
      if (arr.length > 0) {
        const lkName = String(arr[0]['lkName'] ?? '').trim();
        if (lkName.length > 0) {
          title = lkName;
        }
        if (effectivePwd.length === 0) {
          const autoPwd = String(arr[0]['passwd'] ?? '').trim();
          if (autoPwd.length > 0) {
            effectivePwd = autoPwd;
          }
        }
      }
    } catch {
      // ignore general info error
    }
    const files = await this.listShareFiles(linkId, 'root', effectivePwd);
    return { title: title, passwd: effectivePwd, files: files };
  }

  async listShareFiles(linkId: string, pcaId: string, passwd: string): Promise<ShareFile[]> {
    const req: Record<string, Object> = {
      'account': '',
      'linkID': linkId,
      'passwd': passwd,
      'caSrt': 1,
      'coSrt': 1,
      'srtDr': 0,
      'bNum': 1,
      'pCaID': pcaId.length > 0 ? pcaId : 'root',
      'eNum': 200
    };
    const outer: Record<string, Object> = { 'getOutLinkInfoReq': req };
    const json = await this.sharePostEncrypted(C139Api.SHARE_LIST_URL, JSON.stringify(outer));
    const resultCode = String(json['resultCode'] ?? '0');
    if (resultCode.length > 0 && resultCode !== '0') {
      throw new Error(String(json['desc'] ?? `获取 139 分享列表失败 (${resultCode})`));
    }
    const data = json['data'] as Record<string, Object> | undefined;
    if (!data) {
      return [];
    }
    const out: ShareFile[] = [];
    const caLst = (data['caLst'] as Record<string, Object>[]) ?? [];
    for (let i = 0; i < caLst.length; i++) {
      const item = caLst[i];
      out.push(new ShareFile(
        String(item['caID'] ?? ''),
        String(item['caName'] ?? ''),
        0,
        true,
        pcaId,
        '',
        String(item['udTime'] ?? item['ctTime'] ?? '')
      ));
    }
    const coLst = (data['coLst'] as Record<string, Object>[]) ?? [];
    for (let i = 0; i < coLst.length; i++) {
      const item = coLst[i];
      const isDir = Number(item['coType'] ?? 0) === 2;
      out.push(new ShareFile(
        String(item['coID'] ?? ''),
        String(item['coName'] ?? ''),
        isDir ? 0 : Number(item['coSize'] ?? 0),
        isDir,
        pcaId,
        '',
        String(item['udTime'] ?? item['ctTime'] ?? '')
      ));
    }
    return out;
  }

  async getShareDownloadLink(linkId: string, file: ShareFile, rawCred: string): Promise<DownloadLink> {
    const auth = C139Api.extractAuthorization(rawCred);
    const account = auth.length > 0 ? C139Api.accountFromAuthorization(auth) : '';
    const coLst: Record<string, Object> = { 'item': [file.fid] };
    const commonInfo: Record<string, Object> = { 'account': account, 'accountType': 1 };
    const reqV3: Record<string, Object> = {
      'account': account,
      'linkID': linkId,
      'coIDLst': coLst,
      'commonAccountInfo': commonInfo
    };
    const outer: Record<string, Object> = { 'dlFromOutLinkReqV3': reqV3 };
    const json = await this.sharePostEncrypted(C139Api.SHARE_LINK_URL, JSON.stringify(outer), auth);
    const data = json['data'] as Record<string, Object> | undefined;
    const url = data ? String(data['redrUrl'] ?? '') : '';
    if (url.length === 0) {
      throw new Error(String(json['desc'] ?? '获取 139 分享直链失败（请先登录 139 网盘）'));
    }
    const hdr = new Map<string, string>();
    hdr.set('User-Agent', HttpClient.DEFAULT_UA);
    hdr.set('Referer', 'https://yun.139.com/');
    return new DownloadLink(file.fid, file.fname, url, file.fsize, hdr, 'https://yun.139.com/');
  }

  async listPersonalFiles(parentFileId: string, rawCred: string): Promise<ShareFile[]> {
    const out: ShareFile[] = [];
    let cursor: Object | null = null;
    const parent = parentFileId.length > 0 ? parentFileId : '/';
    for (let page = 0; page < 10; page++) {
      const pageInfo: Record<string, Object> = { 'pageSize': 100 };
      if (cursor !== null) {
        pageInfo['pageCursor'] = cursor;
      }
      const req: Record<string, Object> = {
        'pageInfo': pageInfo,
        'orderBy': 'updated_at',
        'orderDirection': 'DESC',
        'parentFileId': parent,
        'imageThumbnailStyleList': ['Small', 'Large']
      };
      const json = await this.cloudPost(C139Api.FILE_LIST_URL, req, rawCred);
      const data = json['data'] as Record<string, Object> | undefined;
      const items = data ? ((data['items'] as Record<string, Object>[]) ?? []) : [];
      for (let i = 0; i < items.length; i++) {
        const it = items[i];
        const isDir = String(it['type'] ?? '') === 'folder';
        out.push(new ShareFile(
          String(it['fileId'] ?? ''),
          String(it['name'] ?? ''),
          isDir ? 0 : Number(it['size'] ?? 0),
          isDir,
          parent,
          String(it['fileId'] ?? ''),
          String(it['updatedAt'] ?? '')
        ));
      }
      const nextCursor = data ? String(data['nextPageCursor'] ?? '') : '';
      if (nextCursor.length === 0 || items.length < 100) {
        break;
      }
      cursor = nextCursor;
    }
    return out;
  }

  async createFolder(parentFileId: string, name: string, rawCred: string): Promise<string> {
    const req: Record<string, Object> = {
      'parentFileId': parentFileId.length > 0 ? parentFileId : '/',
      'name': name,
      'description': '',
      'type': 'folder',
      'fileRenameMode': 'force_rename'
    };
    const json = await this.cloudPost(C139Api.FILE_CREATE_URL, req, rawCred);
    const data = json['data'] as Record<string, Object> | undefined;
    return data ? String(data['fileId'] ?? '') : '';
  }

  async renameFile(fileId: string, newName: string, rawCred: string): Promise<void> {
    const req: Record<string, Object> = {
      'fileId': fileId,
      'name': newName,
      'description': ''
    };
    await this.cloudPost(C139Api.FILE_UPDATE_URL, req, rawCred);
  }

  async moveFiles(fileIds: string[], toParentFileId: string, rawCred: string): Promise<void> {
    const req: Record<string, Object> = {
      'fileIds': fileIds,
      'toParentFileId': toParentFileId.length > 0 ? toParentFileId : '/'
    };
    await this.cloudPost(C139Api.BATCH_MOVE_URL, req, rawCred);
  }

  async deleteFiles(fileIds: string[], rawCred: string): Promise<void> {
    const req: Record<string, Object> = { 'fileIds': fileIds };
    await this.cloudPost(C139Api.BATCH_TRASH_URL, req, rawCred);
  }

  async getPersonalDownloadLink(file: ShareFile, rawCred: string): Promise<DownloadLink> {
    const req: Record<string, Object> = { 'fileId': file.fid };
    const json = await this.cloudPost(C139Api.DOWNLOAD_URL, req, rawCred);
    const data = json['data'] as Record<string, Object> | undefined;
    const url = data ? String(data['url'] ?? '') : '';
    if (url.length === 0) {
      throw new Error('获取 139 个人盘下载直链失败');
    }
    const hdr = new Map<string, string>();
    hdr.set('User-Agent', HttpClient.DEFAULT_UA);
    hdr.set('Referer', 'https://yun.139.com/');
    return new DownloadLink(file.fid, file.fname, url, Number(data ? (data['size'] ?? file.fsize) : file.fsize), hdr, 'https://yun.139.com/');
  }
}
