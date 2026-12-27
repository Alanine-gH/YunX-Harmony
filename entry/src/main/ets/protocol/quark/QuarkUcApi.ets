import { HttpClient } from '../../common/HttpClient';
import { DownloadLink, QuotaInfo, ShareExpire, ShareFile, ShareInfo, SharePlatform } from '../../model/ShareModels';

export interface QuarkShareTokenResult {
  stoken: string;
  title: string;
}

interface QuarkUcConfig {
  platform: SharePlatform;
  name: string;
  apiBase: string;
  accountInfoUrl: string;
  pr: string;
  detailPath: string;
  userAgent: string;
  apiUserAgent: string;
  origin: string;
  referer: string;
  shareUrlPrefix: string;
}

const QUARK_CFG: QuarkUcConfig = {
  platform: SharePlatform.QUARK,
  name: '夸克网盘',
  apiBase: 'https://drive-pc.quark.cn',
  accountInfoUrl: 'https://pan.quark.cn/account/info',
  pr: 'ucpro',
  detailPath: '/1/clouddrive/share/sharepage/detail',
  userAgent: 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36 QuarkPC/6.0.8.649',
  apiUserAgent: 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) quark-cloud-drive/2.5.20 Chrome/100.0.4896.160 Electron/18.3.5.12-a038f7b798 Safari/537.36 Channel/pckk_other_ch',
  origin: 'https://pan.quark.cn',
  referer: 'https://pan.quark.cn/',
  shareUrlPrefix: 'https://pan.quark.cn/s/'
};

const UC_CFG: QuarkUcConfig = {
  platform: SharePlatform.UC,
  name: 'UC网盘',
  apiBase: 'https://pc-api.uc.cn',
  accountInfoUrl: 'https://drive.uc.cn/account/info',
  pr: 'UCBrowser',
  detailPath: '/1/clouddrive/share/sharepage/v2/detail',
  userAgent: 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
  apiUserAgent: 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
  origin: 'https://drive.uc.cn',
  referer: 'https://drive.uc.cn/',
  shareUrlPrefix: 'https://drive.uc.cn/s/'
};

export class QuarkUcApi {
  private cfg: QuarkUcConfig;

  constructor(platform: SharePlatform) {
    this.cfg = platform === SharePlatform.UC ? UC_CFG : QUARK_CFG;
  }

  private buildHeaders(cookie: string, useApiUa: boolean = true): Map<string, string> {
    const hdr = new Map<string, string>();
    hdr.set('User-Agent', useApiUa ? this.cfg.apiUserAgent : this.cfg.userAgent);
    hdr.set('Origin', this.cfg.origin);
    hdr.set('Referer', this.cfg.referer);
    if (cookie.trim().length > 0) {
      hdr.set('Cookie', cookie.trim());
    }
    return hdr;
  }

  async fetchNickname(cookie: string): Promise<string> {
    const resp = await HttpClient.get(this.cfg.accountInfoUrl, this.buildHeaders(cookie, false));
    const json = resp.jsonObject();
    const data = json['data'] as Record<string, Object> | undefined;
    const nick = data ? String(data['nickname'] ?? '') : '';
    if (nick.length === 0) {
      throw new Error(`${this.cfg.name}登录态已失效或 Cookie 不完整`);
    }
    return nick;
  }

  async getQuota(cookie: string): Promise<QuotaInfo | null> {
    try {
      const url = `${this.cfg.apiBase}/1/clouddrive/member?pr=${this.cfg.pr}&fr=pc&fetch_subscribe=true&_ch=home`;
      const resp = await HttpClient.get(url, this.buildHeaders(cookie));
      const data = resp.jsonObject()['data'] as Record<string, Object> | undefined;
      if (!data) {
        return null;
      }
      const used = Number(data['use_capacity'] ?? 0);
      const total = Number(data['total_capacity'] ?? 0);
      return total > 0 ? new QuotaInfo(used, total) : null;
    } catch {
      return null;
    }
  }

  async getShareToken(shareId: string, pwd: string, cookie: string = ''): Promise<QuarkShareTokenResult> {
    const url = `${this.cfg.apiBase}/1/clouddrive/share/sharepage/token?pr=${this.cfg.pr}&fr=pc`;
    const body = JSON.stringify({ 'pwd_id': shareId, 'passcode': pwd });
    const resp = await HttpClient.postJson(url, body, this.buildHeaders(cookie));
    const json = resp.jsonObject();
    const status = Number(json['status'] ?? 0);
    const data = json['data'] as Record<string, Object> | undefined;
    if (status !== 200 || !data || !data['stoken']) {
      const msg = String(json['message'] ?? `${this.cfg.name}分享解析失败`);
      throw new Error(msg);
    }
    return {
      stoken: String(data['stoken']),
      title: String(data['title'] ?? `${this.cfg.name}分享`)};
  }

  async listShareFiles(shareId: string, stoken: string, pdirFid: string = '0', cookie: string = ''): Promise<ShareFile[]> {
    const out: ShareFile[] = [];
    const seen = new Set<string>();
    for (let page = 1; page <= 20; page++) {
      const qs = `pr=${this.cfg.pr}&fr=pc&pwd_id=${encodeURIComponent(shareId)}&stoken=${encodeURIComponent(stoken)}&pdir_fid=${encodeURIComponent(pdirFid)}&force=0&_page=${page}&_size=50&_fetch_banner=0&_fetch_share=1&_fetch_total=1&_sort=file_type:asc,file_name:asc`;
      const url = `${this.cfg.apiBase}${this.cfg.detailPath}?${qs}`;
      const resp = await HttpClient.get(url, this.buildHeaders(cookie));
      const data = resp.jsonObject()['data'] as Record<string, Object> | undefined;
      const list = data ? ((data['list'] as Record<string, Object>[]) ?? []) : [];
      if (list.length === 0) {
        break;
      }
      let added = 0;
      for (let i = 0; i < list.length; i++) {
        const item = list[i];
        const fid = String(item['fid'] ?? '');
        if (fid.length > 0 && !seen.has(fid)) {
          seen.add(fid);
          out.push(new ShareFile(
            fid,
            String(item['file_name'] ?? item['fname'] ?? ''),
            Number(item['size'] ?? 0),
            Boolean(item['dir'] ?? false),
            String(item['pdir_fid'] ?? pdirFid),
            String(item['share_fid_token'] ?? ''),
            String(item['updated_at'] ?? '')
          ));
          added++;
        }
      }
      if (list.length < 50 || added === 0) {
        break;
      }
    }
    return out;
  }

  async listPersonalFiles(pdirFid: string, cookie: string): Promise<ShareFile[]> {
    const out: ShareFile[] = [];
    const seen = new Set<string>();
    for (let page = 1; page <= 20; page++) {
      const url = `${this.cfg.apiBase}/1/clouddrive/file/sort?pr=${this.cfg.pr}&fr=pc&pdir_fid=${encodeURIComponent(pdirFid)}&_page=${page}&_size=50&_fetch_total=1&_fetch_sub_dirs=0&_sort=file_type:asc,updated_at:desc`;
      const resp = await HttpClient.get(url, this.buildHeaders(cookie));
      const json = resp.jsonObject();
      if (Number(json['status'] ?? 0) !== 200) {
        throw new Error(String(json['message'] ?? `加载${this.cfg.name}目录失败`));
      }
      const data = json['data'] as Record<string, Object> | undefined;
      const list = data ? ((data['list'] as Record<string, Object>[]) ?? []) : [];
      let added = 0;
      for (let i = 0; i < list.length; i++) {
        const item = list[i];
        const fid = String(item['fid'] ?? '');
        if (fid.length > 0 && !seen.has(fid)) {
          seen.add(fid);
          out.push(new ShareFile(
            fid,
            String(item['file_name'] ?? item['fname'] ?? ''),
            Number(item['size'] ?? 0),
            Boolean(item['dir'] ?? false),
            String(item['pdir_fid'] ?? pdirFid),
            '',
            String(item['updated_at'] ?? '')
          ));
          added++;
        }
      }
      if (list.length < 50 || added === 0) {
        break;
      }
    }
    return out;
  }

  async searchPersonalFiles(keyword: string, cookie: string): Promise<ShareFile[]> {
    const url = `${this.cfg.apiBase}/1/clouddrive/file/search?pr=${this.cfg.pr}&fr=pc&q=${encodeURIComponent(keyword.trim())}&_page=1&_size=50&_fetch_total=1&_sort=file_type:asc,updated_at:desc`;
    const resp = await HttpClient.get(url, this.buildHeaders(cookie));
    const data = resp.jsonObject()['data'] as Record<string, Object> | undefined;
    const list = data ? ((data['list'] as Record<string, Object>[]) ?? []) : [];
    const out: ShareFile[] = [];
    for (let i = 0; i < list.length; i++) {
      const item = list[i];
      out.push(new ShareFile(
        String(item['fid'] ?? ''),
        String(item['file_name'] ?? ''),
        Number(item['size'] ?? 0),
        Boolean(item['dir'] ?? false),
        String(item['pdir_fid'] ?? '0'),
        '',
        String(item['updated_at'] ?? '')
      ));
    }
    return out;
  }

  async createFolder(name: string, parentFid: string, cookie: string): Promise<string> {
    const url = `${this.cfg.apiBase}/1/clouddrive/file?pr=${this.cfg.pr}&fr=pc`;
    const body = JSON.stringify({ 'pdir_fid': parentFid, 'file_name': name.trim(), 'dir_path': '', 'dir_init_lock': false });
    const resp = await HttpClient.postJson(url, body, this.buildHeaders(cookie));
    const data = resp.jsonObject()['data'] as Record<string, Object> | undefined;
    return data ? String(data['fid'] ?? '') : '';
  }

  async renameFile(fid: string, newName: string, cookie: string): Promise<void> {
    const url = `${this.cfg.apiBase}/1/clouddrive/file/rename?pr=${this.cfg.pr}&fr=pc`;
    const body = JSON.stringify({ 'fid': fid, 'file_name': newName.trim() });
    const resp = await HttpClient.postJson(url, body, this.buildHeaders(cookie));
    const json = resp.jsonObject();
    if (Number(json['status'] ?? 0) !== 200) {
      throw new Error(String(json['message'] ?? '重命名失败'));
    }
  }

  async moveFiles(fids: string[], toPdirFid: string, cookie: string): Promise<void> {
    const url = `${this.cfg.apiBase}/1/clouddrive/file/move?pr=${this.cfg.pr}&fr=pc`;
    const body = JSON.stringify({ 'action_type': 1, 'to_pdir_fid': toPdirFid, 'filelist': fids, 'exclude_fids': [] });
    const resp = await HttpClient.postJson(url, body, this.buildHeaders(cookie));
    const json = resp.jsonObject();
    if (Number(json['status'] ?? 0) !== 200) {
      throw new Error(String(json['message'] ?? '移动失败'));
    }
  }

  async deleteFiles(fids: string[], cookie: string): Promise<void> {
    const url = `${this.cfg.apiBase}/1/clouddrive/file/delete?pr=${this.cfg.pr}&fr=pc`;
    const body = JSON.stringify({ 'action_type': 2, 'filelist': fids, 'exclude_fids': [] });
    const resp = await HttpClient.postJson(url, body, this.buildHeaders(cookie));
    const json = resp.jsonObject();
    if (Number(json['status'] ?? 0) !== 200) {
      throw new Error(String(json['message'] ?? '删除失败'));
    }
  }

  async saveShareFiles(shareId: string, stoken: string, files: ShareFile[], toPdirFid: string, cookie: string): Promise<string[]> {
    const url = `${this.cfg.apiBase}/1/clouddrive/share/sharepage/save?pr=${this.cfg.pr}&fr=pc`;
    const fidList: string[] = [];
    const tokenList: string[] = [];
    for (let i = 0; i < files.length; i++) {
      fidList.push(files[i].fid);
      tokenList.push(files[i].fidToken);
    }
    const body = JSON.stringify({
      'fid_list': fidList,
      'fid_token_list': tokenList,
      'to_pdir_fid': toPdirFid,
      'pwd_id': shareId,
      'stoken': stoken,
      'pdir_fid': '0',
      'scene': 'link'
    });
    const resp = await HttpClient.postJson(url, body, this.buildHeaders(cookie));
    const json = resp.jsonObject();
    const data = json['data'] as Record<string, Object> | undefined;
    const taskId = data ? String(data['task_id'] ?? '') : '';
    if (taskId.length === 0) {
      throw new Error(String(json['message'] ?? '转存失败'));
    }
    // Poll async task for saved fid list
    for (let retry = 0; retry < 12; retry++) {
      const taskUrl = `${this.cfg.apiBase}/1/clouddrive/task?pr=${this.cfg.pr}&fr=pc&task_id=${encodeURIComponent(taskId)}&retry_index=${retry}`;
      const tResp = await HttpClient.get(taskUrl, this.buildHeaders(cookie));
      const tData = tResp.jsonObject()['data'] as Record<string, Object> | undefined;
      if (tData && Number(tData['status'] ?? 0) === 2) {
        const saveAs = tData['save_as'] as Record<string, Object> | undefined;
        const saved = saveAs ? ((saveAs['save_as_top_fids'] as string[]) ?? []) : [];
        return saved;
      }
      await new Promise<void>((resolve) => { setTimeout(() => { resolve(); }, 400); });
    }
    return [];
  }

  async getPersonalDownloadLink(file: ShareFile, cookie: string): Promise<DownloadLink> {
    const url = `${this.cfg.apiBase}/1/clouddrive/file/download?pr=${this.cfg.pr}&fr=pc&sys=win32&ve=3.23.2`;
    const body = JSON.stringify({ 'fids': [file.fid] });
    const resp = await HttpClient.postJson(url, body, this.buildHeaders(cookie));
    const json = resp.jsonObject();
    const list = (json['data'] as Record<string, Object>[]) ?? [];
    if (list.length === 0 || !list[0]['download_url']) {
      throw new Error(String(json['message'] ?? `获取${this.cfg.name}直链失败`));
    }
    const item = list[0];
    const dlUrl = String(item['download_url']);
    const size = Number(item['size'] ?? file.fsize);
    const hdr = this.buildHeaders(cookie);
    return new DownloadLink(file.fid, String(item['file_name'] ?? file.fname), dlUrl, size, hdr, this.cfg.referer);
  }

  async getShareDownloadLink(shareId: string, stoken: string, file: ShareFile, cookie: string): Promise<DownloadLink> {
    if (cookie.trim().length === 0) {
      throw new Error(`下载${this.cfg.name}分享文件请先在「网盘」页登录`);
    }
    // Temp save into a dedicated temp directory and get personal download link
    const tempDirName = '.yunx_temp';
    const rootItems = await this.listPersonalFiles('0', cookie);
    let tempDirFid = '';
    for (let i = 0; i < rootItems.length; i++) {
      if (rootItems[i].isdir && rootItems[i].fname === tempDirName) {
        tempDirFid = rootItems[i].fid;
        break;
      }
    }
    if (tempDirFid.length === 0) {
      tempDirFid = await this.createFolder(tempDirName, '0', cookie);
    }
    const savedFids = await this.saveShareFiles(shareId, stoken, [file], tempDirFid, cookie);
    if (savedFids.length === 0) {
      throw new Error('临时转存未返回文件 ID');
    }
    const savedFile = new ShareFile(savedFids[0], file.fname, file.fsize, false, tempDirFid);
    const link = await this.getPersonalDownloadLink(savedFile, cookie);
    link.cleanupDirFid = savedFids[0];
    return link;
  }

  async createShareLink(fids: string[], title: string, expiredType: ShareExpire, passcode: string, cookie: string): Promise<ShareInfo> {
    const url = `${this.cfg.apiBase}/1/clouddrive/share?pr=${this.cfg.pr}&fr=pc`;
    const body: Record<string, Object> = {
      'fid_list': fids,
      'title': title,
      'url_type': passcode.trim().length > 0 ? 2 : 1,
      'expired_type': expiredType
    };
    if (passcode.trim().length > 0) {
      body['passcode'] = passcode.trim();
    }
    const resp = await HttpClient.postJson(url, JSON.stringify(body), this.buildHeaders(cookie));
    const data = resp.jsonObject()['data'] as Record<string, Object> | undefined;
    const taskId = data ? String(data['task_id'] ?? '') : '';
    if (taskId.length === 0) {
      throw new Error('创建分享失败');
    }
    let shareId = '';
    for (let retry = 0; retry < 10; retry++) {
      const tResp = await HttpClient.get(`${this.cfg.apiBase}/1/clouddrive/task?pr=${this.cfg.pr}&fr=pc&task_id=${encodeURIComponent(taskId)}&retry_index=${retry}`, this.buildHeaders(cookie));
      const tData = tResp.jsonObject()['data'] as Record<string, Object> | undefined;
      if (tData && tData['share_id']) {
        shareId = String(tData['share_id']);
        break;
      }
      await new Promise<void>((resolve) => { setTimeout(() => { resolve(); }, 350); });
    }
    if (shareId.length === 0) {
      throw new Error('创建分享超时');
    }
    const pwdResp = await HttpClient.postJson(`${this.cfg.apiBase}/1/clouddrive/share/password?pr=${this.cfg.pr}&fr=pc`, JSON.stringify({ 'share_id': shareId }), this.buildHeaders(cookie));
    const pwdData = pwdResp.jsonObject()['data'] as Record<string, Object> | undefined;
    const shareUrl = pwdData ? String(pwdData['share_url'] ?? `${this.cfg.shareUrlPrefix}${shareId}`) : `${this.cfg.shareUrlPrefix}${shareId}`;
    return new ShareInfo(shareUrl, passcode, shareId, title, expiredType);
  }
}
