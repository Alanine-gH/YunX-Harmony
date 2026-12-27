import { HttpClient } from '../../common/HttpClient';
import { DownloadLink, QuotaInfo, ShareExpire, ShareFile, ShareInfo } from '../../model/ShareModels';

export interface Pan115ShareSnapshot {
  files: ShareFile[];
  title: string;
  userId: string;
}

export class Pan115Api {
  static readonly API_BASE = 'https://webapi.115.com';
  static readonly REFERER = 'https://115.com/';

  private headers(cookie: string = ''): Map<string, string> {
    const hdr = new Map<string, string>();
    hdr.set('User-Agent', HttpClient.DEFAULT_UA);
    hdr.set('Referer', Pan115Api.REFERER);
    hdr.set('Origin', 'https://115.com');
    if (cookie.trim().length > 0) {
      hdr.set('Cookie', cookie.trim());
    }
    return hdr;
  }

  async fetchNickname(cookie: string): Promise<string> {
    const resp = await HttpClient.get(`${Pan115Api.API_BASE}/user/info?ct=json`, this.headers(cookie));
    const json = resp.jsonObject();
    const data = json['data'] as Record<string, Object> | undefined;
    const nick = data ? String(data['user_name'] ?? data['uname'] ?? data['mobile'] ?? '') : '';
    if (nick.length === 0) {
      throw new Error('115 网盘 Cookie 无效或已过期');
    }
    return nick;
  }

  async getQuota(cookie: string): Promise<QuotaInfo | null> {
    try {
      const resp = await HttpClient.get(`${Pan115Api.API_BASE}/files/index_info?count_space_nums=1`, this.headers(cookie));
      const data = resp.jsonObject()['data'] as Record<string, Object> | undefined;
      const space = data ? (data['space_info'] as Record<string, Object> | undefined) : undefined;
      if (!space) {
        return null;
      }
      const totalObj = space['all_total'] as Record<string, Object> | undefined;
      const useObj = space['all_use'] as Record<string, Object> | undefined;
      const total = totalObj ? Number(totalObj['size'] ?? 0) : 0;
      const used = useObj ? Number(useObj['size'] ?? 0) : 0;
      return total > 0 ? new QuotaInfo(used, total) : null;
    } catch {
      return null;
    }
  }

  async listShareSnapshot(shareCode: string, receiveCode: string, cid: string = '0', cookie: string = ''): Promise<Pan115ShareSnapshot> {
    const url = `${Pan115Api.API_BASE}/share/snap?share_code=${encodeURIComponent(shareCode)}&receive_code=${encodeURIComponent(receiveCode)}&offset=0&limit=100&cid=${encodeURIComponent(cid)}`;
    const resp = await HttpClient.get(url, this.headers(cookie));
    const json = resp.jsonObject();
    if (!Boolean(json['state'] ?? false)) {
      throw new Error(String(json['error'] ?? '获取 115 分享列表失败'));
    }
    const data = json['data'] as Record<string, Object> | undefined;
    const shareInfo = data ? (data['shareinfo'] as Record<string, Object> | undefined) : undefined;
    const userInfo = data ? (data['userinfo'] as Record<string, Object> | undefined) : undefined;
    const title = shareInfo ? String(shareInfo['share_title'] ?? `115网盘分享 ${shareCode}`) : `115网盘分享 ${shareCode}`;
    const uid = userInfo ? String(userInfo['user_id'] ?? '') : '';
    const list = data ? ((data['list'] as Record<string, Object>[]) ?? []) : [];
    const files: ShareFile[] = [];
    for (let i = 0; i < list.length; i++) {
      const item = list[i];
      const isdir = !item['fid'];
      const fid = isdir ? String(item['cid'] ?? '') : String(item['fid'] ?? '');
      files.push(new ShareFile(fid, String(item['n'] ?? ''), isdir ? 0 : Number(item['s'] ?? 0), isdir, cid, String(item['pc'] ?? ''), String(item['t'] ?? '')));
    }
    return { files: files, title: title, userId: uid };
  }

  async saveShareFiles(shareCode: string, receiveCode: string, shareUserId: string, fileIds: string[], toCid: string, cookie: string): Promise<void> {
    const form = `user_id=${encodeURIComponent(shareUserId)}&share_code=${encodeURIComponent(shareCode)}&receive_code=${encodeURIComponent(receiveCode)}&file_id=${encodeURIComponent(fileIds.join(','))}&cid=${encodeURIComponent(toCid.length > 0 ? toCid : '0')}`;
    const resp = await HttpClient.postForm(`${Pan115Api.API_BASE}/share/receive`, form, this.headers(cookie));
    const json = resp.jsonObject();
    if (!Boolean(json['state'] ?? false)) {
      throw new Error(String(json['error'] ?? '转存到 115 网盘失败'));
    }
  }

  async listPersonalFiles(cid: string, cookie: string): Promise<ShareFile[]> {
    const url = `${Pan115Api.API_BASE}/files?aid=1&cid=${encodeURIComponent(cid.length > 0 ? cid : '0')}&o=user_ptime&asc=0&offset=0&show_dir=1&limit=100&snap=0&natsort=1&record_open_time=1&count_folders=1`;
    const resp = await HttpClient.get(url, this.headers(cookie));
    const json = resp.jsonObject();
    if (!Boolean(json['state'] ?? false)) {
      throw new Error(String(json['error'] ?? '加载 115 网盘目录失败'));
    }
    const list = (json['data'] as Record<string, Object>[]) ?? [];
    return this.parsePersonalItems(list, cid);
  }

  async searchPersonalFiles(keyword: string, cookie: string): Promise<ShareFile[]> {
    const url = `${Pan115Api.API_BASE}/files/search?offset=0&limit=100&search_value=${encodeURIComponent(keyword.trim())}&format=json`;
    const resp = await HttpClient.get(url, this.headers(cookie));
    const json = resp.jsonObject();
    const list = (json['data'] as Record<string, Object>[]) ?? [];
    return this.parsePersonalItems(list, '0');
  }

  async createFolder(pid: string, name: string, cookie: string): Promise<string> {
    const form = `pid=${encodeURIComponent(pid.length > 0 ? pid : '0')}&cname=${encodeURIComponent(name.trim())}`;
    const resp = await HttpClient.postForm(`${Pan115Api.API_BASE}/files/add`, form, this.headers(cookie));
    const json = resp.jsonObject();
    if (!Boolean(json['state'] ?? false)) {
      throw new Error(String(json['error'] ?? '115 新建文件夹失败'));
    }
    return String(json['cid'] ?? '');
  }

  async renameFile(fid: string, newName: string, cookie: string): Promise<void> {
    const form = `files_new_name%5B${encodeURIComponent(fid)}%5D=${encodeURIComponent(newName.trim())}`;
    const resp = await HttpClient.postForm(`${Pan115Api.API_BASE}/files/batch_rename`, form, this.headers(cookie));
    if (!Boolean(resp.jsonObject()['state'] ?? false)) {
      throw new Error(String(resp.jsonObject()['error'] ?? '115 重命名失败'));
    }
  }

  async moveFiles(fids: string[], toPid: string, cookie: string): Promise<void> {
    const parts: string[] = [`pid=${encodeURIComponent(toPid.length > 0 ? toPid : '0')}`];
    for (let i = 0; i < fids.length; i++) {
      parts.push(`fid%5B${i}%5D=${encodeURIComponent(fids[i])}`);
    }
    const resp = await HttpClient.postForm(`${Pan115Api.API_BASE}/files/move`, parts.join('&'), this.headers(cookie));
    if (!Boolean(resp.jsonObject()['state'] ?? false)) {
      throw new Error(String(resp.jsonObject()['error'] ?? '115 移动文件失败'));
    }
  }

  async deleteFiles(fids: string[], pid: string, cookie: string): Promise<void> {
    const parts: string[] = [`pid=${encodeURIComponent(pid.length > 0 ? pid : '0')}`, 'ignore_warn=1'];
    for (let i = 0; i < fids.length; i++) {
      parts.push(`fid%5B${i}%5D=${encodeURIComponent(fids[i])}`);
    }
    const resp = await HttpClient.postForm(`${Pan115Api.API_BASE}/rb/delete`, parts.join('&'), this.headers(cookie));
    if (!Boolean(resp.jsonObject()['state'] ?? false)) {
      throw new Error(String(resp.jsonObject()['error'] ?? '115 删除文件失败'));
    }
  }

  async getPersonalDownloadLink(file: ShareFile, cookie: string): Promise<DownloadLink> {
    const pickCode = file.fidToken.length > 0 ? file.fidToken : file.fid;
    const url = `${Pan115Api.API_BASE}/files/download?pickcode=${encodeURIComponent(pickCode)}`;
    const resp = await HttpClient.get(url, this.headers(cookie));
    const json = resp.jsonObject();
    const fileUrl = String(json['file_url'] ?? '');
    if (fileUrl.length === 0) {
      throw new Error(String(json['msg'] ?? json['error'] ?? '获取 115 直链失败（部分大文件可能需要会员或电脑端通道）'));
    }
    const hdr = this.headers(cookie);
    const setCookie = resp.getHeader('set-cookie');
    if (setCookie.length > 0) {
      hdr.set('Cookie', `${cookie.trim()}; ${setCookie}`);
    }
    return new DownloadLink(file.fid, file.fname, fileUrl, file.fsize, hdr, Pan115Api.REFERER);
  }

  async createShareLink(fileIds: string[], title: string, expiredType: ShareExpire, passcode: string, cookie: string): Promise<ShareInfo> {
    const form = `user_id=0&file_ids=${encodeURIComponent(fileIds.join(','))}&ignore_illegal=1`;
    const resp = await HttpClient.postForm(`${Pan115Api.API_BASE}/share/send`, form, this.headers(cookie));
    const json = resp.jsonObject();
    if (!Boolean(json['state'] ?? false)) {
      throw new Error(String(json['error'] ?? '创建 115 分享失败'));
    }
    const data = (json['data'] as Record<string, Object>) ?? json;
    const shareUrl = String(data['share_url'] ?? '');
    const recvCode = String(data['receive_code'] ?? passcode);
    const shareCode = String(data['share_code'] ?? '');
    return new ShareInfo(shareUrl.length > 0 ? shareUrl : `https://115cdn.com/s/${shareCode}`, recvCode, shareCode, title, expiredType);
  }

  private parsePersonalItems(list: Record<string, Object>[], fallbackCid: string): ShareFile[] {
    const out: ShareFile[] = [];
    for (let i = 0; i < list.length; i++) {
      const item = list[i];
      const isdir = !item['fid'];
      const fid = isdir ? String(item['cid'] ?? '') : String(item['fid'] ?? '');
      out.push(new ShareFile(fid, String(item['n'] ?? ''), isdir ? 0 : Number(item['s'] ?? 0), isdir, fallbackCid, String(item['pc'] ?? ''), String(item['te'] ?? item['t'] ?? '')));
    }
    return out;
  }
}
