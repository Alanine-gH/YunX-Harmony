import { HttpClient } from '../../common/HttpClient';
import { DownloadLink, QuotaInfo, ShareFile } from '../../model/ShareModels';

export class BaiduApi {
  static readonly UA_WEB = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';
  static readonly UA_NETDISK = 'netdisk;P2SP;3.0.0.8;netdisk;11.12.3;PC;PC-Windows;10.0.19045;WindowsBaiduYunGuanJia';

  private headers(cookie: string, referer: string = 'https://pan.baidu.com/', ua: string = BaiduApi.UA_WEB): Map<string, string> {
    const hdr = new Map<string, string>();
    hdr.set('User-Agent', ua);
    hdr.set('Referer', referer);
    if (cookie.trim().length > 0) {
      hdr.set('Cookie', cookie.trim());
    }
    return hdr;
  }

  async fetchNickname(cookie: string): Promise<string> {
    const url = 'https://pan.baidu.com/api/gettemplatevariable?fields=%5B%22username%22,%22bdstoken%22%5D';
    const resp = await HttpClient.get(url, this.headers(cookie));
    const res = resp.jsonObject()['result'] as Record<string, Object> | undefined;
    const username = res ? String(res['username'] ?? '') : '';
    if (username.length === 0) {
      throw new Error('百度网盘 Cookie 无效或缺少 BDUSS / STOKEN');
    }
    return username;
  }

  async getQuota(cookie: string): Promise<QuotaInfo | null> {
    try {
      const resp = await HttpClient.get('https://pan.baidu.com/api/quota?checkfree=1&checkexpire=1', this.headers(cookie));
      const json = resp.jsonObject();
      const total = Number(json['total'] ?? 0);
      const used = Number(json['used'] ?? 0);
      return total > 0 ? new QuotaInfo(used, total) : null;
    } catch {
      return null;
    }
  }

  async verifyShare(surl: string, pwd: string, cookie: string = ''): Promise<string> {
    if (pwd.trim().length === 0) {
      return '';
    }
    const url = `https://pan.baidu.com/share/verify?surl=${encodeURIComponent(surl)}`;
    const resp = await HttpClient.postForm(url, `pwd=${encodeURIComponent(pwd.trim())}`, this.headers(cookie, `https://pan.baidu.com/s/1${surl}`));
    const json = resp.jsonObject();
    const errno = Number(json['errno'] ?? -1);
    if (errno !== 0) {
      throw new Error(errno === -9 ? '百度网盘提取码错误' : `验证百度网盘分享失败 (errno=${errno})`);
    }
    return String(json['randsk'] ?? '');
  }

  async listShareFiles(surl: string, sekey: string, dir: string = '', cookie: string = ''): Promise<ShareFile[]> {
    const isRoot = dir.trim().length === 0 ? '1' : '0';
    const dirParam = dir.trim().length > 0 ? `&dir=${encodeURIComponent(dir)}` : '';
    const sekeyParam = sekey.length > 0 ? `&sekey=${encodeURIComponent(sekey)}` : '';
    const url = `https://pan.baidu.com/rest/2.0/xpan/share?method=list&shorturl=${encodeURIComponent(surl)}&root=${isRoot}${dirParam}${sekeyParam}&page=1&num=100`;
    const resp = await HttpClient.get(url, this.headers(cookie, `https://pan.baidu.com/s/1${surl}`));
    const json = resp.jsonObject();
    if (Number(json['errno'] ?? -1) !== 0) {
      throw new Error(`获取百度网盘分享列表失败 (errno=${json['errno']})`);
    }
    const list = (json['list'] as Record<string, Object>[]) ?? [];
    const out: ShareFile[] = [];
    for (let i = 0; i < list.length; i++) {
      const item = list[i];
      const isdir = Number(item['isdir'] ?? 0) === 1;
      const path = String(item['path'] ?? '');
      const fsid = String(item['fs_id'] ?? '');
      out.push(new ShareFile(
        isdir ? path : fsid,
        String(item['server_filename'] ?? ''),
        isdir ? 0 : Number(item['size'] ?? 0),
        isdir,
        dir,
        '',
        String(item['server_mtime'] ?? ''),
        fsid
      ));
    }
    return out;
  }

  async listPersonalFiles(dir: string, cookie: string): Promise<ShareFile[]> {
    const targetDir = dir.trim().length === 0 ? '/' : dir;
    const url = `https://pan.baidu.com/api/list?dir=${encodeURIComponent(targetDir)}&order=time&desc=1&page=1&num=100&web=1`;
    const resp = await HttpClient.get(url, this.headers(cookie));
    const json = resp.jsonObject();
    if (Number(json['errno'] ?? -1) !== 0) {
      throw new Error(`加载百度网盘目录失败 (errno=${json['errno']})`);
    }
    const list = (json['list'] as Record<string, Object>[]) ?? [];
    const out: ShareFile[] = [];
    for (let i = 0; i < list.length; i++) {
      const item = list[i];
      const isdir = Number(item['isdir'] ?? 0) === 1;
      const path = String(item['path'] ?? '');
      const fsid = String(item['fs_id'] ?? '');
      out.push(new ShareFile(
        path,
        String(item['server_filename'] ?? ''),
        isdir ? 0 : Number(item['size'] ?? 0),
        isdir,
        targetDir,
        '',
        String(item['server_mtime'] ?? ''),
        fsid
      ));
    }
    return out;
  }

  async getPersonalDownloadLink(file: ShareFile, cookie: string): Promise<DownloadLink> {
    const url = `https://d.pcs.baidu.com/rest/2.0/pcs/file?method=locatedownload&app_id=250528&ver=4.0&path=${encodeURIComponent(file.fid)}`;
    const resp = await HttpClient.get(url, this.headers(cookie, 'https://pan.baidu.com/', BaiduApi.UA_NETDISK));
    const json = resp.jsonObject();
    const urls = (json['urls'] as Record<string, Object>[]) ?? [];
    let dlUrl = '';
    for (let i = 0; i < urls.length; i++) {
      const u = String(urls[i]['url'] ?? '');
      if (u.startsWith('https://')) {
        dlUrl = u;
        break;
      }
    }
    if (dlUrl.length === 0) {
      throw new Error('获取百度网盘下载直链失败，请检查登录态或文件权限');
    }
    const hdr = this.headers(cookie, 'https://pan.baidu.com/', BaiduApi.UA_NETDISK);
    return new DownloadLink(file.fid, file.fname, dlUrl, file.fsize, hdr, 'https://pan.baidu.com/');
  }
}
