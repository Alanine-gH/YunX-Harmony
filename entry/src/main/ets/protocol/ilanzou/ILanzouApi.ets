import { HttpClient } from '../../common/HttpClient';
import { CryptoUtils } from '../../common/CryptoUtils';
import { DownloadLink, QuotaInfo, ShareFile } from '../../model/ShareModels';

export class ILanzouApi {
  static readonly API_BASE = 'https://apis.ilanzou.com';
  static readonly SHARE_API_BASE = 'https://apix.ilanzou.com';
  static readonly WEB_SITE = 'https://www.ilanzou.com';
  static readonly AES_KEY = 'lanZouY-disk-app';
  static readonly FOLDER_PREFIX = 'd:';
  static readonly FILE_PREFIX = 'f:';
  private cachedUuid: string = '';

  private encodeToken(value: string): string {
    return encodeURIComponent(value).replace(/%3A/g, ':');
  }

  private commonHeaders(isJson: boolean): Map<string, string> {
    const hdr = new Map<string, string>();
    hdr.set('User-Agent', HttpClient.DEFAULT_UA);
    hdr.set('Origin', ILanzouApi.WEB_SITE);
    hdr.set('Referer', `${ILanzouApi.WEB_SITE}/`);
    hdr.set('Accept', 'application/json, text/plain, */*');
    hdr.set('Accept-Language', 'zh-CN,zh;q=0.9');
    if (isJson) {
      hdr.set('Content-Type', 'application/json; charset=utf-8');
    }
    return hdr;
  }

  private async buildUrl(
    path: string,
    uuid: string,
    appToken: string,
    extra: boolean,
    params: [string, string][],
    explicitTs?: string
  ): Promise<string> {
    const tsHex = explicitTs !== undefined ? explicitTs : await CryptoUtils.aes128EcbEncryptHex(`${Date.now()}`, ILanzouApi.AES_KEY);
    const parts: [string, string][] = [
      ['uuid', uuid],
      ['devType', '6'],
      ['devCode', uuid],
      ['devModel', 'chrome'],
      ['devVersion', '125'],
      ['appVersion', ''],
      ['timestamp', tsHex]
    ];
    if (appToken.trim().length > 0) {
      parts.push(['appToken', appToken.trim()]);
    }
    if (extra) {
      parts.push(['extra', '2']);
    }
    for (let i = 0; i < params.length; i++) {
      parts.push(params[i]);
    }
    const qs = parts.map((kv: [string, string]) => `${kv[0]}=${this.encodeToken(kv[1])}`).join('&');
    return `${path}?${qs}`;
  }

  private async shareUrl(path: string, uuid: string, shareId: string, params: [string, string][]): Promise<string> {
    const tsHex = await CryptoUtils.aes128EcbEncryptHex(`${Date.now()}`, ILanzouApi.AES_KEY);
    const parts: [string, string][] = [
      ['uuid', uuid],
      ['devType', '6'],
      ['devCode', uuid],
      ['devModel', 'Chrome'],
      ['devVersion', '125'],
      ['appVersion', ''],
      ['timestamp', tsHex],
      ['extra', '2'],
      ['shareId', shareId]
    ];
    for (let i = 0; i < params.length; i++) {
      parts.push(params[i]);
    }
    const qs = parts.map((kv: [string, string]) => `${kv[0]}=${this.encodeToken(kv[1])}`).join('&');
    return `${path}?${qs}`;
  }

  async ensureUuid(): Promise<string> {
    if (this.cachedUuid.length >= 8) {
      return this.cachedUuid;
    }
    const url = await this.buildUrl(`${ILanzouApi.API_BASE}/unproved/getUuid`, '', '', true, []);
    const resp = await HttpClient.get(url, this.commonHeaders(false));
    const json = resp.jsonObject();
    const data = json['data'] as Record<string, Object> | undefined;
    const uuid = data ? String(data['uuid'] ?? json['uuid'] ?? '') : String(json['uuid'] ?? '');
    if (uuid.length >= 8) {
      this.cachedUuid = uuid;
      return uuid;
    }
    this.cachedUuid = CryptoUtils.md5Hex(`yunx-ilanzou-${Date.now()}`);
    return this.cachedUuid;
  }

  private parseItem(item: Record<string, Object>, parentId: string): ShareFile | null {
    const fileType = Number(item['fileType'] ?? 0);
    if (fileType === 2) {
      const fid = String(item['folderId'] ?? '');
      if (fid.length === 0 || fid === '0') {
        return null;
      }
      return new ShareFile(
        `${ILanzouApi.FOLDER_PREFIX}${fid}`,
        String(item['folderName'] ?? ''),
        0,
        true,
        parentId,
        String(item['userId'] ?? ''),
        String(item['updTime'] ?? item['addTime'] ?? '')
      );
    }
    const fid = String(item['fileId'] ?? '');
    if (fid.length === 0 || fid === '0') {
      return null;
    }
    return new ShareFile(
      `${ILanzouApi.FILE_PREFIX}${fid}`,
      String(item['fileName'] ?? ''),
      Number(item['fileSize'] ?? 0) * 1024,
      false,
      parentId,
      String(item['userId'] ?? ''),
      String(item['updTime'] ?? item['addTime'] ?? '')
    );
  }

  async fetchNickname(appToken: string): Promise<string> {
    const uuid = await this.ensureUuid();
    const url = await this.buildUrl(`${ILanzouApi.API_BASE}/proved/user/account/map`, uuid, appToken, true, []);
    const resp = await HttpClient.get(url, this.commonHeaders(false));
    const json = resp.jsonObject();
    if (Number(json['code'] ?? -1) !== 200) {
      throw new Error(String(json['msg'] ?? '蓝奏优享 appToken 无效或已过期'));
    }
    const map = (json['map'] ?? json['data']) as Record<string, Object> | undefined;
    return map ? String(map['userName'] ?? map['nickName'] ?? map['phone'] ?? '蓝奏优享用户') : '蓝奏优享用户';
  }

  async getQuota(appToken: string): Promise<QuotaInfo | null> {
    try {
      const uuid = await this.ensureUuid();
      const url = await this.buildUrl(`${ILanzouApi.API_BASE}/proved/user/account/map`, uuid, appToken, true, []);
      const resp = await HttpClient.get(url, this.commonHeaders(false));
      const json = resp.jsonObject();
      const map = (json['map'] ?? json['data']) as Record<string, Object> | undefined;
      if (!map) {
        return null;
      }
      const used = Number(map['usedSize'] ?? 0) * 1024;
      const total = Number(map['totalSize'] ?? 0) * 1024;
      return total > 0 ? new QuotaInfo(used, total) : null;
    } catch {
      return null;
    }
  }

  async listShareFiles(shareId: string, folderId: string = ''): Promise<ShareFile[]> {
    const uuid = await this.ensureUuid();
    const cleanFolder = folderId.startsWith(ILanzouApi.FOLDER_PREFIX) ? folderId.slice(2) : folderId;
    const out: ShareFile[] = [];
    for (let page = 1; page <= 10; page++) {
      const params: [string, string][] = [
        ['offset', `${page}`],
        ['limit', '60']
      ];
      if (cleanFolder.length > 0 && cleanFolder !== '0') {
        params.push(['folderId', cleanFolder]);
      }
      const url = await this.shareUrl(`${ILanzouApi.SHARE_API_BASE}/unproved/share/list`, uuid, shareId, params);
      const resp = await HttpClient.get(url, this.commonHeaders(false));
      const json = resp.jsonObject();
      if (Number(json['code'] ?? -1) !== 200) {
        throw new Error(String(json['msg'] ?? '获取蓝奏优享分享列表失败'));
      }
      const list = (json['list'] as Record<string, Object>[]) ?? [];
      for (let i = 0; i < list.length; i++) {
        const sf = this.parseItem(list[i], folderId);
        if (sf !== null) {
          out.push(sf);
        }
      }
      const totalPage = Number(json['totalPage'] ?? 0);
      if (list.length < 60 || (totalPage > 0 && page >= totalPage)) {
        break;
      }
    }
    return out;
  }

  async getShareDownloadLink(shareId: string, file: ShareFile): Promise<DownloadLink> {
    const uuid = await this.ensureUuid();
    const rawFid = file.fid.startsWith(ILanzouApi.FILE_PREFIX) ? file.fid.slice(2) : file.fid;
    const ts = Date.now();
    const encTs = await CryptoUtils.aes128EcbEncryptHex(`${ts}`, ILanzouApi.AES_KEY);
    const dlId = await CryptoUtils.aes128EcbEncryptHex(`${rawFid}|${file.fidToken}`, ILanzouApi.AES_KEY);
    const auth = await CryptoUtils.aes128EcbEncryptHex(`${rawFid}|${ts}`, ILanzouApi.AES_KEY);
    const params: [string, string][] = [
      ['enable', '1'],
      ['downloadId', dlId],
      ['auth', auth],
      ['timestamp', encTs]
    ];
    const url = await this.buildUrl(`${ILanzouApi.SHARE_API_BASE}/unproved/file/redirect`, uuid, '', false, params, encTs);
    const hdr = this.commonHeaders(false);
    hdr.set('Referer', `${ILanzouApi.WEB_SITE}/s/${shareId}`);
    const resp = await HttpClient.get(url, hdr);
    const loc = resp.getHeader('location');
    let finalUrl = loc;
    if (finalUrl.length === 0) {
      try {
        const json = resp.jsonObject();
        const data = json['data'] as Record<string, Object> | undefined;
        finalUrl = String(json['url'] ?? (data ? data['url'] : '') ?? '');
      } catch {
        finalUrl = '';
      }
    }
    if (finalUrl.length === 0) {
      throw new Error('蓝奏优享未返回下载直链');
    }
    const dlHdr = new Map<string, string>();
    dlHdr.set('User-Agent', HttpClient.DEFAULT_UA);
    dlHdr.set('Referer', `${ILanzouApi.WEB_SITE}/`);
    return new DownloadLink(file.fid, file.fname, finalUrl, file.fsize, dlHdr, `${ILanzouApi.WEB_SITE}/`);
  }

  async listPersonalFiles(appToken: string, folderId: string = '0'): Promise<ShareFile[]> {
    const uuid = await this.ensureUuid();
    const cleanFolder = folderId.startsWith(ILanzouApi.FOLDER_PREFIX) ? folderId.slice(2) : (folderId.length > 0 ? folderId : '0');
    const out: ShareFile[] = [];
    for (let page = 1; page <= 10; page++) {
      const params: [string, string][] = [
        ['offset', `${page}`],
        ['limit', '60'],
        ['folderId', cleanFolder],
        ['type', '0']
      ];
      const url = await this.buildUrl(`${ILanzouApi.API_BASE}/proved/record/file/list`, uuid, appToken, true, params);
      const resp = await HttpClient.get(url, this.commonHeaders(false));
      const json = resp.jsonObject();
      if (Number(json['code'] ?? -1) !== 200) {
        throw new Error(String(json['msg'] ?? '获取蓝奏优享个人盘列表失败'));
      }
      const list = (json['list'] as Record<string, Object>[]) ?? [];
      for (let i = 0; i < list.length; i++) {
        const sf = this.parseItem(list[i], folderId);
        if (sf !== null) {
          out.push(sf);
        }
      }
      const totalPage = Number(json['totalPage'] ?? 0);
      if (list.length < 60 || (totalPage > 0 && page >= totalPage)) {
        break;
      }
    }
    return out;
  }

  async createFolder(appToken: string, parentId: string, name: string): Promise<string> {
    const uuid = await this.ensureUuid();
    const cleanParent = parentId.startsWith(ILanzouApi.FOLDER_PREFIX) ? parentId.slice(2) : (parentId.length > 0 ? parentId : '0');
    const url = await this.buildUrl(`${ILanzouApi.API_BASE}/proved/file/folder/save`, uuid, appToken, true, []);
    const body: Record<string, Object> = { 'folderDesc': '', 'folderId': cleanParent, 'folderName': name };
    const resp = await HttpClient.postJson(url, JSON.stringify(body), this.commonHeaders(true));
    const json = resp.jsonObject();
    if (Number(json['code'] ?? -1) !== 200) {
      throw new Error(String(json['msg'] ?? '蓝奏优享新建文件夹失败'));
    }
    const list = (json['list'] as Record<string, Object>[]) ?? [];
    return list.length > 0 ? `${ILanzouApi.FOLDER_PREFIX}${String(list[0]['id'] ?? '')}` : '';
  }

  async renameEntry(appToken: string, fid: string, newName: string): Promise<void> {
    const uuid = await this.ensureUuid();
    const isDir = fid.startsWith(ILanzouApi.FOLDER_PREFIX);
    const rawId = (isDir || fid.startsWith(ILanzouApi.FILE_PREFIX)) ? fid.slice(2) : fid;
    const endpoint = isDir ? `${ILanzouApi.API_BASE}/proved/file/folder/edit` : `${ILanzouApi.API_BASE}/proved/file/edit`;
    const url = await this.buildUrl(endpoint, uuid, appToken, true, []);
    const body: Record<string, Object> = isDir
      ? { 'folderDesc': '', 'folderId': rawId, 'folderName': newName }
      : { 'fileDesc': '', 'fileId': rawId, 'fileName': newName };
    const resp = await HttpClient.postJson(url, JSON.stringify(body), this.commonHeaders(true));
    const json = resp.jsonObject();
    if (Number(json['code'] ?? -1) !== 200) {
      throw new Error(String(json['msg'] ?? '蓝奏优享重命名失败'));
    }
  }

  async moveEntries(appToken: string, fids: string[], targetFolderId: string): Promise<void> {
    const uuid = await this.ensureUuid();
    const folderIds: string[] = [];
    const fileIds: string[] = [];
    for (let i = 0; i < fids.length; i++) {
      if (fids[i].startsWith(ILanzouApi.FOLDER_PREFIX)) {
        folderIds.push(fids[i].slice(2));
      } else if (fids[i].startsWith(ILanzouApi.FILE_PREFIX)) {
        fileIds.push(fids[i].slice(2));
      } else {
        fileIds.push(fids[i]);
      }
    }
    const cleanTarget = targetFolderId.startsWith(ILanzouApi.FOLDER_PREFIX) ? targetFolderId.slice(2) : (targetFolderId.length > 0 ? targetFolderId : '0');
    const url = await this.buildUrl(`${ILanzouApi.API_BASE}/proved/file/folder/move`, uuid, appToken, true, []);
    const body: Record<string, Object> = {
      'folderIds': folderIds.join(','),
      'fileIds': fileIds.join(','),
      'targetId': cleanTarget
    };
    const resp = await HttpClient.postJson(url, JSON.stringify(body), this.commonHeaders(true));
    const json = resp.jsonObject();
    if (Number(json['code'] ?? -1) !== 200) {
      throw new Error(String(json['msg'] ?? '蓝奏优享移动失败'));
    }
  }

  async deleteEntries(appToken: string, fids: string[]): Promise<void> {
    const uuid = await this.ensureUuid();
    const folderIds: string[] = [];
    const fileIds: string[] = [];
    for (let i = 0; i < fids.length; i++) {
      if (fids[i].startsWith(ILanzouApi.FOLDER_PREFIX)) {
        folderIds.push(fids[i].slice(2));
      } else if (fids[i].startsWith(ILanzouApi.FILE_PREFIX)) {
        fileIds.push(fids[i].slice(2));
      } else {
        fileIds.push(fids[i]);
      }
    }
    const url = await this.buildUrl(`${ILanzouApi.API_BASE}/proved/file/delete`, uuid, appToken, true, []);
    const body: Record<string, Object> = {
      'folderIds': folderIds.join(','),
      'fileIds': fileIds.join(',')
    };
    const resp = await HttpClient.postJson(url, JSON.stringify(body), this.commonHeaders(true));
    const json = resp.jsonObject();
    if (Number(json['code'] ?? -1) !== 200) {
      throw new Error(String(json['msg'] ?? '蓝奏优享删除失败'));
    }
  }

  async getPersonalDownloadLink(appToken: string, file: ShareFile): Promise<DownloadLink> {
    const uuid = await this.ensureUuid();
    const rawFid = file.fid.startsWith(ILanzouApi.FILE_PREFIX) ? file.fid.slice(2) : file.fid;
    const ts = Date.now();
    const encTs = await CryptoUtils.aes128EcbEncryptHex(`${ts}`, ILanzouApi.AES_KEY);
    const dlId = await CryptoUtils.aes128EcbEncryptHex(`${rawFid}|${file.fidToken}`, ILanzouApi.AES_KEY);
    const auth = await CryptoUtils.aes128EcbEncryptHex(`${rawFid}|${ts}`, ILanzouApi.AES_KEY);
    const params: [string, string][] = [
      ['enable', '1'],
      ['downloadId', dlId],
      ['auth', auth],
      ['timestamp', encTs]
    ];
    const url = await this.buildUrl(`${ILanzouApi.API_BASE}/unproved/file/redirect`, uuid, appToken, false, params, encTs);
    const resp = await HttpClient.get(url, this.commonHeaders(false));
    const loc = resp.getHeader('location');
    let finalUrl = loc;
    if (finalUrl.length === 0) {
      try {
        const json = resp.jsonObject();
        const data = json['data'] as Record<string, Object> | undefined;
        finalUrl = String(json['url'] ?? (data ? data['url'] : '') ?? '');
      } catch {
        finalUrl = '';
      }
    }
    if (finalUrl.length === 0) {
      throw new Error('蓝奏优享未返回个人盘下载直链');
    }
    const dlHdr = new Map<string, string>();
    dlHdr.set('User-Agent', HttpClient.DEFAULT_UA);
    dlHdr.set('Referer', `${ILanzouApi.WEB_SITE}/`);
    return new DownloadLink(file.fid, file.fname, finalUrl, file.fsize, dlHdr, `${ILanzouApi.WEB_SITE}/`);
  }
}
