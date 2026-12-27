import { HttpClient } from '../../common/HttpClient';
import { DownloadLink, QuotaInfo, ShareFile } from '../../model/ShareModels';

export interface XunleiShareInit {
  title: string;
  passCodeToken: string;
  files: ShareFile[];
}

export class XunleiApi {
  static readonly PAN_BASE = 'https://api-pan.xunlei.com';

  private headers(accessToken: string = ''): Map<string, string> {
    const hdr = new Map<string, string>();
    hdr.set('User-Agent', HttpClient.DEFAULT_UA);
    hdr.set('Origin', 'https://pan.xunlei.com');
    hdr.set('Referer', 'https://pan.xunlei.com/');
    if (accessToken.trim().length > 0) {
      hdr.set('Authorization', `Bearer ${accessToken.trim().replace(/^Bearer\s+/i, '')}`);
    }
    return hdr;
  }

  async fetchNickname(accessToken: string): Promise<string> {
    const resp = await HttpClient.get(`${XunleiApi.PAN_BASE}/drive/v1/about`, this.headers(accessToken));
    if (resp.statusCode >= 400) {
      throw new Error('迅雷网盘 Token 无效或已过期');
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
