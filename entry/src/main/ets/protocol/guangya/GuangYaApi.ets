import { HttpClient } from '../../common/HttpClient';
import { DownloadLink, QuotaInfo, ShareExpire, ShareExpireHelper, ShareFile, ShareInfo } from '../../model/ShareModels';

export interface GuangYaShareInit {
  title: string;
  accessToken: string;
}

export class GuangYaApi {
  static readonly API_BASE = 'https://api.guangyapan.com';
  static readonly ACCOUNT_BASE = 'https://account.guangyapan.com';
  static readonly WEB_SITE = 'https://www.guangyapan.com';
  static readonly DOWNLOAD_REFERER = 'https://www.guangyapan.com/';

  private headers(token: string = ''): Map<string, string> {
    const hdr = new Map<string, string>();
    hdr.set('User-Agent', HttpClient.DEFAULT_UA);
    hdr.set('Origin', GuangYaApi.WEB_SITE);
    hdr.set('Referer', GuangYaApi.DOWNLOAD_REFERER);
    hdr.set('X-Client-Id', 'aMe-8VSlkrbQXpUR');
    hdr.set('X-Client-Version', '0.0.1');
    if (token.trim().length > 0) {
      hdr.set('Authorization', `Bearer ${token.trim().replace(/^Bearer\s+/i, '')}`);
    }
    return hdr;
  }

  private checkResp(json: Record<string, Object>, fallback: string): Record<string, Object> {
    const code = Number(json['code'] ?? 0);
    if (code !== 0 && code !== 200) {
      throw new Error(String(json['message'] ?? json['msg'] ?? fallback));
    }
    return (json['data'] as Record<string, Object>) ?? json;
  }

  async fetchNickname(accessToken: string): Promise<string> {
    const resp = await HttpClient.get(`${GuangYaApi.ACCOUNT_BASE}/v1/user/me`, this.headers(accessToken));
    const json = resp.jsonObject();
    const nick = String(json['name'] ?? json['nickname'] ?? json['phone_number'] ?? '');
    if (resp.statusCode >= 400 || nick.length === 0) {
      throw new Error('光鸭云盘 Token 无效或已过期');
    }
    return nick;
  }

  async getQuota(accessToken: string): Promise<QuotaInfo | null> {
    try {
      const resp = await HttpClient.postJson(`${GuangYaApi.API_BASE}/assets/v1/get_assets`, '{}', this.headers(accessToken));
      const data = this.checkResp(resp.jsonObject(), '查询光鸭容量失败');
      const used = Number(data['usedSize'] ?? data['used_size'] ?? 0);
      const total = Number(data['totalSize'] ?? data['total_size'] ?? 0);
      return total > 0 ? new QuotaInfo(used, total) : null;
    } catch {
      return null;
    }
  }

  async initShare(shareId: string, pwd: string): Promise<GuangYaShareInit> {
    let title = `光鸭云盘分享 ${shareId}`;
    try {
      const sumResp = await HttpClient.postJson(
        `${GuangYaApi.API_BASE}/userres/v1/get_share_summary`,
        JSON.stringify({ 'shareId': shareId }),
        this.headers()
      );
      const sData = (sumResp.jsonObject()['data'] as Record<string, Object>) ?? sumResp.jsonObject();
      const t = String(sData['title'] ?? sData['shareName'] ?? '');
      if (t.length > 0) {
        title = t;
      }
    } catch {
      // ignore summary failure
    }
    const tokResp = await HttpClient.postJson(
      `${GuangYaApi.API_BASE}/userres/v1/get_share_access_token`,
      JSON.stringify({ 'shareId': shareId, 'code': pwd.trim() }),
      this.headers()
    );
    const tData = this.checkResp(tokResp.jsonObject(), '验证光鸭分享提取码失败');
    const token = String(tData['accessToken'] ?? tData['share_access_token'] ?? '');
    if (token.length === 0) {
      throw new Error('提取码错误或分享已失效');
    }
    return { title: title, accessToken: token };
  }

  async listShareFiles(shareToken: string, parentId: string = ''): Promise<ShareFile[]> {
    const body: Record<string, Object> = {
      'parentId': parentId,
      'pageSize': 100,
      'orderBy': 0,
      'sortType': 0,
      'accessToken': shareToken
    };
    const resp = await HttpClient.postJson(`${GuangYaApi.API_BASE}/userres/v1/get_share_page_files_list`, JSON.stringify(body), this.headers());
    const data = this.checkResp(resp.jsonObject(), '获取光鸭分享文件失败');
    const list = (data['list'] as Record<string, Object>[]) ?? (data['files'] as Record<string, Object>[]) ?? [];
    return this.parseFiles(list, parentId, shareToken);
  }

  async getShareDownloadLink(file: ShareFile, shareToken: string): Promise<DownloadLink> {
    const resp = await HttpClient.postJson(
      `${GuangYaApi.API_BASE}/userres/v1/get_share_download_url`,
      JSON.stringify({ 'fileId': file.fid, 'accessToken': shareToken }),
      this.headers()
    );
    const data = this.checkResp(resp.jsonObject(), '获取光鸭分享直链失败');
    const url = String(data['signedURL'] ?? data['signedUrl'] ?? data['downloadUrl'] ?? data['download_url'] ?? data['url'] ?? '');
    if (url.length === 0) {
      throw new Error('光鸭分享文件受限，请先转存到个人盘后再下载');
    }
    const hdr = new Map<string, string>();
    hdr.set('User-Agent', HttpClient.DEFAULT_UA);
    hdr.set('Referer', GuangYaApi.DOWNLOAD_REFERER);
    return new DownloadLink(file.fid, file.fname, url, file.fsize, hdr, GuangYaApi.DOWNLOAD_REFERER);
  }

  async saveShareFiles(shareToken: string, fileIds: string[], toParentId: string, accessToken: string): Promise<void> {
    const body: Record<string, Object> = {
      'accessToken': shareToken,
      'fileIds': fileIds,
      'parentId': toParentId
    };
    const resp = await HttpClient.postJson(`${GuangYaApi.API_BASE}/userres/v1/restore_share`, JSON.stringify(body), this.headers(accessToken));
    this.checkResp(resp.jsonObject(), '转存到光鸭云盘失败');
  }

  async listPersonalFiles(accessToken: string, parentId: string = ''): Promise<ShareFile[]> {
    const out: ShareFile[] = [];
    const seen = new Set<string>();
    for (let page = 1; page <= 20; page++) {
      const body: Record<string, Object> = {
        'parentId': parentId,
        'pageSize': 100,
        'orderBy': 0,
        'sortType': 0,
        'page': page
      };
      const resp = await HttpClient.postJson(`${GuangYaApi.API_BASE}/userres/v1/file/get_file_list`, JSON.stringify(body), this.headers(accessToken));
      const data = this.checkResp(resp.jsonObject(), '加载光鸭云盘目录失败');
      const list = (data['list'] as Record<string, Object>[]) ?? (data['files'] as Record<string, Object>[]) ?? [];
      const parsed = this.parseFiles(list, parentId, '');
      let added = 0;
      for (let i = 0; i < parsed.length; i++) {
        if (!seen.has(parsed[i].fid)) {
          seen.add(parsed[i].fid);
          out.push(parsed[i]);
          added++;
        }
      }
      if (list.length < 100 || added === 0) {
        break;
      }
    }
    return out;
  }

  async createFolder(accessToken: string, parentId: string, name: string): Promise<string> {
    const body: Record<string, Object> = { 'parentId': parentId, 'name': name.trim() };
    const resp = await HttpClient.postJson(`${GuangYaApi.API_BASE}/userres/v1/file/create_dir`, JSON.stringify(body), this.headers(accessToken));
    const data = this.checkResp(resp.jsonObject(), '新建文件夹失败');
    return String(data['id'] ?? data['fileId'] ?? '');
  }

  async renameFile(accessToken: string, fileId: string, newName: string): Promise<void> {
    const body: Record<string, Object> = { 'fileId': fileId, 'name': newName.trim() };
    const resp = await HttpClient.postJson(`${GuangYaApi.API_BASE}/userres/v1/file/rename`, JSON.stringify(body), this.headers(accessToken));
    this.checkResp(resp.jsonObject(), '重命名失败');
  }

  async moveFiles(accessToken: string, fileIds: string[], toParentId: string): Promise<void> {
    const body: Record<string, Object> = { 'fileIds': fileIds, 'toParentId': toParentId };
    const resp = await HttpClient.postJson(`${GuangYaApi.API_BASE}/userres/v1/file/move_file`, JSON.stringify(body), this.headers(accessToken));
    this.checkResp(resp.jsonObject(), '移动文件失败');
  }

  async deleteFiles(accessToken: string, fileIds: string[]): Promise<void> {
    const body: Record<string, Object> = { 'fileIds': fileIds };
    const resp = await HttpClient.postJson(`${GuangYaApi.API_BASE}/userres/v1/file/delete_file`, JSON.stringify(body), this.headers(accessToken));
    this.checkResp(resp.jsonObject(), '删除文件失败');
  }

  async getPersonalDownloadLink(accessToken: string, file: ShareFile): Promise<DownloadLink> {
    const body: Record<string, Object> = { 'fileId': file.fid };
    const resp = await HttpClient.postJson(`${GuangYaApi.API_BASE}/userres/v1/get_res_download_url`, JSON.stringify(body), this.headers(accessToken));
    const data = this.checkResp(resp.jsonObject(), '获取光鸭直链失败');
    const url = String(data['signedURL'] ?? data['signedUrl'] ?? data['downloadUrl'] ?? data['url'] ?? '');
    if (url.length === 0) {
      throw new Error('光鸭云盘未返回有效直链');
    }
    const hdr = new Map<string, string>();
    hdr.set('User-Agent', HttpClient.DEFAULT_UA);
    hdr.set('Referer', GuangYaApi.DOWNLOAD_REFERER);
    return new DownloadLink(file.fid, file.fname, url, file.fsize, hdr, GuangYaApi.DOWNLOAD_REFERER);
  }

  async createShareLink(accessToken: string, fileIds: string[], title: string, expiredType: ShareExpire, passcode: string): Promise<ShareInfo> {
    const days = ShareExpireHelper.daysOrNull(expiredType);
    const body: Record<string, Object> = {
      'fileIds': fileIds,
      'title': title,
      'validateDuration': days !== null ? days : 0,
      'shareType': passcode.trim().length > 0 ? 1 : 0,
      'code': passcode.trim(),
      'autoFillCode': false,
      'trafficLimit': '0',
      'maxRestoreCount': 0,
      'downloadType': 1
    };
    const resp = await HttpClient.postJson(`${GuangYaApi.API_BASE}/userres/v1/share_file`, JSON.stringify(body), this.headers(accessToken));
    const data = this.checkResp(resp.jsonObject(), '创建光鸭分享失败');
    const shareId = String(data['shareId'] ?? data['id'] ?? '');
    const shareUrl = String(data['shareUrl'] ?? `${GuangYaApi.WEB_SITE}/s/${shareId}`);
    return new ShareInfo(shareUrl, passcode.trim(), shareId, title, expiredType);
  }

  private parseFiles(list: Record<string, Object>[], parentId: string, token: string): ShareFile[] {
    const out: ShareFile[] = [];
    for (let i = 0; i < list.length; i++) {
      const item = list[i];
      const fid = String(item['id'] ?? item['fileId'] ?? '');
      const kind = String(item['kind'] ?? '');
      const isdir = kind === 'drive#folder' || Number(item['fileType'] ?? 0) === 1 || Boolean(item['isFolder'] ?? false);
      out.push(new ShareFile(
        fid,
        String(item['name'] ?? item['fileName'] ?? ''),
        isdir ? 0 : Number(item['size'] ?? 0),
        isdir,
        parentId,
        token,
        String(item['modifiedTime'] ?? item['modified_time'] ?? item['updatedAt'] ?? '')
      ));
    }
    return out;
  }
}
