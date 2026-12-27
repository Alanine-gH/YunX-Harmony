import { HttpClient } from '../../common/HttpClient';
import { DownloadLink, QuotaInfo, ShareFile } from '../../model/ShareModels';

export interface XunleiShareInit {
  title: string;
  passCodeToken: string;
  files: ShareFile[];
}

export interface XunleiCredential {
  accessToken: string;
  deviceId: string;
  captchaToken: string;
  userId: string;
}

export class XunleiApi {
  /** 网页版公开 client 标识（pan.xunlei.com 前端 bundle 内置，非机密） */
  static readonly WEB_CLIENT_VERSION = '8.31.0.9726';
  private static readonly TOKEN_RE = /^[A-Za-z0-9._~+/=-]{16,16384}$/;

  /**
   * 凭据兼容三种形态：localStorage 的 credentials_ JSON、带引号的 JSON 字符串、裸 access_token。
   * 整段 JSON 直接当 Bearer 发会被判「token 无效」，必须先取出 access_token / device_id / captcha_token。
   */
  static parseCredential(raw: string): XunleiCredential {
    const empty: XunleiCredential = { accessToken: '', deviceId: '', captchaToken: '', userId: '' };
    let text = raw.trim().replace(/^Bearer\s+/i, '');
    if (text.length === 0) {
      return empty;
    }
    if (text.startsWith('"')) {
      try {
        const inner = JSON.parse(text) as Object;
        if (typeof inner === 'string') {
          text = inner.trim();
        }
      } catch {
        // 保留原文
      }
    }
    if (!text.startsWith('{')) {
      return XunleiApi.TOKEN_RE.test(text) ? { accessToken: text, deviceId: '', captchaToken: '', userId: '' } : empty;
    }
    try {
      let obj = JSON.parse(text) as Record<string, Object>;
      for (let i = 0; i < 2; i++) {
        if (obj['access_token'] !== undefined || obj['accessToken'] !== undefined || obj['refresh_token'] !== undefined) {
          break;
        }
        const nested = (obj['credentials'] ?? obj['token'] ?? obj['data']) as Record<string, Object> | undefined;
        if (!nested || typeof nested !== 'object') {
          break;
        }
        obj = nested;
      }
      const pick = (keys: string[]): string => {
        for (let i = 0; i < keys.length; i++) {
          const v = obj[keys[i]];
          const s = v === undefined || v === null ? '' : String(v).trim();
          if (s.length > 0 && s !== 'null' && s !== 'undefined') {
            return s;
          }
        }
        return '';
      };
      const access = pick(['access_token', 'accessToken']);
      return {
        accessToken: XunleiApi.TOKEN_RE.test(access) ? access : '',
        deviceId: pick(['device_id', 'deviceId']),
        captchaToken: pick(['captcha_token', 'captchaToken']),
        userId: pick(['user_id', 'userId', 'sub'])
      };
    } catch {
      return empty;
    }
  }

  static readonly PAN_BASE = 'https://api-pan.xunlei.com';

  /**
   * 网页凭据里没带 device_id 时的稳定兜底：同一账号始终得到同一个 32 位十六进制设备号，
   * 避免每次请求换设备号触发风控。
   */
  static deriveDeviceId(seed: string): string {
    const hex = '0123456789abcdef';
    let out = '';
    let h1 = 0x811c9dc5;
    let h2 = 0x01000193;
    for (let i = 0; i < seed.length; i++) {
      const c = seed.charCodeAt(i);
      h1 = (h1 ^ c) >>> 0;
      h1 = Math.imul(h1, 16777619) >>> 0;
      h2 = (h2 + Math.imul(c, i + 1)) >>> 0;
    }
    const parts = [h1, h2, h1 ^ h2, (h1 + h2) >>> 0, Math.imul(h1, 31) >>> 0, Math.imul(h2, 17) >>> 0, h1 >>> 3, h2 >>> 5];
    for (let i = 0; i < parts.length; i++) {
      const v = parts[i] >>> 0;
      for (let j = 0; j < 4; j++) {
        out += hex.charAt((v >>> (j * 4)) & 0x0f);
      }
    }
    return out;
  }

  private headers(accessToken: string = ''): Map<string, string> {
    const cred = XunleiApi.parseCredential(accessToken);
    const hdr = new Map<string, string>();
    hdr.set('User-Agent', HttpClient.DEFAULT_UA);
    hdr.set('Content-Type', 'application/json');
    hdr.set('X-Client-Version', XunleiApi.WEB_CLIENT_VERSION);
    hdr.set('Origin', 'https://pan.xunlei.com');
    hdr.set('Referer', 'https://pan.xunlei.com/');
    // 云盘接口强制要求 X-Device-Id，缺失会返回「请求参数缺失」
    hdr.set('X-Device-Id', cred.deviceId.length > 0 ? cred.deviceId : XunleiApi.deriveDeviceId(cred.accessToken));
    if (cred.captchaToken.length > 0) {
      hdr.set('X-Captcha-Token', cred.captchaToken);
    }
    if (cred.accessToken.length > 0) {
      hdr.set('Authorization', `Bearer ${cred.accessToken}`);
    }
    return hdr;
  }

  async fetchNickname(accessToken: string): Promise<string> {
    const resp = await HttpClient.get(`${XunleiApi.PAN_BASE}/drive/v1/about`, this.headers(accessToken));
    if (resp.statusCode >= 400) {
      const json = resp.jsonObject();
      const hint = String(json['error_description'] ?? json['message'] ?? '');
      const cred = XunleiApi.parseCredential(accessToken);
      if (cred.accessToken.length === 0) {
        throw new Error('未从迅雷登录态中读取到 access_token，请重新登录后点「捕获凭据」');
      }
      throw new Error(hint.length > 0 ? `迅雷网盘 Token 无效或已过期（${hint}）` : '迅雷网盘 Token 无效或已过期');
    }
    return '迅雷网盘用户';
  }

  async getQuota(accessToken: string): Promise<QuotaInfo | null> {
    try {
      const resp = await HttpClient.get(`${XunleiApi.PAN_BASE}/drive/v1/about`, this.headers(accessToken));
      const quota = resp.jsonObject()['quota'] as Record<string, Object> | undefined;
      if (!quota) {
        return null;
      }
      const used = Number(quota['usage'] ?? 0);
      const total = Number(quota['limit'] ?? 0);
      return total > 0 ? new QuotaInfo(used, total) : null;
    } catch {
      return null;
    }
  }

  async listShareFiles(shareId: string, passCode: string, parentId: string = '', accessToken: string = ''): Promise<XunleiShareInit> {
    const url = `${XunleiApi.PAN_BASE}/drive/v1/share?share_id=${encodeURIComponent(shareId)}&pass_code=${encodeURIComponent(passCode)}&parent_id=${encodeURIComponent(parentId)}&limit=100`;
    const resp = await HttpClient.get(url, this.headers(accessToken));
    const json = resp.jsonObject();
    if (resp.statusCode >= 400) {
      throw new Error(String(json['error_description'] ?? json['message'] ?? '解析迅雷网盘分享失败'));
    }
    const list = (json['files'] as Record<string, Object>[]) ?? [];
    const title = String(json['title'] ?? `迅雷分享 ${shareId}`);
    const passCodeToken = String(json['pass_code_token'] ?? '');
    return { title: title, passCodeToken: passCodeToken, files: this.parseFiles(list, parentId) };
  }

  async saveShareFiles(shareId: string, passCodeToken: string, fileIds: string[], toParentId: string, accessToken: string): Promise<void> {
    const body: Record<string, Object> = {
      'share_id': shareId,
      'pass_code_token': passCodeToken,
      'parent_id': toParentId === '0' ? '' : toParentId,
      'file_ids': fileIds
    };
    const resp = await HttpClient.postJson(`${XunleiApi.PAN_BASE}/drive/v1/share/restore`, JSON.stringify(body), this.headers(accessToken));
    if (resp.statusCode >= 400) {
      throw new Error(String(resp.jsonObject()['error_description'] ?? '转存到迅雷网盘失败'));
    }
  }

  async listPersonalFiles(parentId: string, accessToken: string): Promise<ShareFile[]> {
    const pid = parentId === '0' ? '' : parentId;
    const url = `${XunleiApi.PAN_BASE}/drive/v1/files?parent_id=${encodeURIComponent(pid)}&limit=100&filters=%7B%22trashed%22%3A%7B%22eq%22%3Afalse%7D%7D`;
    const resp = await HttpClient.get(url, this.headers(accessToken));
    const json = resp.jsonObject();
    if (resp.statusCode >= 400) {
      throw new Error(String(json['error_description'] ?? '加载迅雷网盘目录失败'));
    }
    const list = (json['files'] as Record<string, Object>[]) ?? [];
    return this.parseFiles(list, pid);
  }

  async createFolder(parentId: string, name: string, accessToken: string): Promise<string> {
    const body: Record<string, Object> = {
      'kind': 'drive#folder',
      'name': name.trim(),
      'parent_id': parentId === '0' ? '' : parentId
    };
    const resp = await HttpClient.postJson(`${XunleiApi.PAN_BASE}/drive/v1/files`, JSON.stringify(body), this.headers(accessToken));
    const file = resp.jsonObject()['file'] as Record<string, Object> | undefined;
    return file ? String(file['id'] ?? '') : String(resp.jsonObject()['id'] ?? '');
  }

  async moveFiles(fileIds: string[], toParentId: string, accessToken: string): Promise<void> {
    const toObj: Record<string, Object> = { 'parent_id': toParentId === '0' ? '' : toParentId };
    const body: Record<string, Object> = {
      'ids': fileIds,
      'to': toObj
    };
    const resp = await HttpClient.postJson(`${XunleiApi.PAN_BASE}/drive/v1/files:batchMove`, JSON.stringify(body), this.headers(accessToken));
    if (resp.statusCode >= 400) {
      throw new Error(String(resp.jsonObject()['error_description'] ?? '迅雷移动文件失败'));
    }
  }

  async deleteFiles(fileIds: string[], accessToken: string): Promise<void> {
    const resp = await HttpClient.postJson(`${XunleiApi.PAN_BASE}/drive/v1/files:batchTrash`, JSON.stringify({ 'ids': fileIds }), this.headers(accessToken));
    if (resp.statusCode >= 400) {
      throw new Error(String(resp.jsonObject()['error_description'] ?? '迅雷删除文件失败'));
    }
  }

  async getPersonalDownloadLink(file: ShareFile, accessToken: string): Promise<DownloadLink> {
    const resp = await HttpClient.get(`${XunleiApi.PAN_BASE}/drive/v1/files/${encodeURIComponent(file.fid)}`, this.headers(accessToken));
    const json = resp.jsonObject();
    const url = String(json['web_content_link'] ?? '');
    if (url.length === 0) {
      throw new Error('迅雷未返回直链，请检查登录态或文件状态');
    }
    return new DownloadLink(file.fid, file.fname, url, file.fsize, this.headers(''), 'https://pan.xunlei.com/');
  }

  private parseFiles(list: Record<string, Object>[], parentId: string): ShareFile[] {
    const out: ShareFile[] = [];
    for (let i = 0; i < list.length; i++) {
      const item = list[i];
      const isdir = String(item['kind'] ?? '') === 'drive#folder';
      out.push(new ShareFile(
        String(item['id'] ?? ''),
        String(item['name'] ?? ''),
        isdir ? 0 : Number(item['size'] ?? 0),
        isdir,
        parentId,
        '',
        String(item['modified_time'] ?? '')
      ));
    }
    return out;
  }
}
