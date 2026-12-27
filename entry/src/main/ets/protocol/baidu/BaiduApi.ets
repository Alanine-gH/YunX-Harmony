import { HttpClient } from '../../common/HttpClient';
import { DownloadLink, QuotaInfo, ShareExpire, ShareExpireHelper, ShareFile, ShareInfo } from '../../model/ShareModels';

export interface BaiduShareListResult {
  title: string;
  shareId: string;
  uk: string;
  files: ShareFile[];
}

export class BaiduApi {
  static readonly UA_WEB = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';
  static readonly UA_NETDISK = 'netdisk;P2SP;3.0.0.8;netdisk;11.12.3;PC;PC-Windows;10.0.19045;WindowsBaiduYunGuanJia';

  private headers(cookie: string, referer: string = 'https://pan.baidu.com/', ua: string = BaiduApi.UA_WEB): Map<string, string> {
    const hdr = new Map<string, string>();
    hdr.set('User-Agent', ua);
    hdr.set('Referer', referer);
    hdr.set('Origin', 'https://pan.baidu.com');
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

  async getBdstoken(cookie: string): Promise<string> {
    const url = 'https://pan.baidu.com/api/gettemplatevariable?fields=%5B%22bdstoken%22%5D';
    const resp = await HttpClient.get(url, this.headers(cookie));
    const res = resp.jsonObject()['result'] as Record<string, Object> | undefined;
    return res ? String(res['bdstoken'] ?? '') : '';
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

  static normalizeSekey(sekey: string): string {
    const s = sekey.trim();
    if (s.length === 0) {
      return '';
    }
    // Baidu /share/verify returns randsk already URL-encoded (e.g. %2B/%2F/%3D). Do not double-encode.
    return /%[0-9A-Fa-f]{2}/.test(s) ? s : encodeURIComponent(s);
  }

  static appendBdclndCookie(cookie: string, sekey: string): string {
    const safeSekey = BaiduApi.normalizeSekey(sekey);
    const base = cookie.trim();
    if (safeSekey.length === 0 || base.includes('BDCLND=')) {
      return base;
    }
    return base.length > 0 ? `${base}; BDCLND=${safeSekey}` : `BDCLND=${safeSekey}`;
  }

  async verifyShare(surl: string, pwd: string, cookie: string = ''): Promise<string> {
    if (pwd.trim().length === 0) {
      return '';
    }
    const url = `https://pan.baidu.com/share/verify?surl=${encodeURIComponent(surl)}`;
    const body = `pwd=${encodeURIComponent(pwd.trim())}&vcode_str=&vcode=`;
    const resp = await HttpClient.postForm(url, body, this.headers(cookie, `https://pan.baidu.com/s/${surl}`));
    const json = resp.jsonObject();
    const errno = Number(json['errno'] ?? -1);
    if (errno !== 0) {
      throw new Error(errno === -9 ? '百度网盘提取码错误' : `验证百度网盘分享失败 (errno=${errno})`);
    }
    const randsk = String(json['randsk'] ?? '').trim();
    if (randsk.length === 0) {
      throw new Error('百度网盘未返回分享密钥');
    }
    return randsk;
  }

  async listShareWithMeta(surl: string, sekey: string, dir: string = '', cookie: string = ''): Promise<BaiduShareListResult> {
    const effectiveDir = dir.trim().length > 0 ? dir.trim() : '/';
    const isRoot = effectiveDir === '/' ? '1' : '0';
    const dirParam = `&dir=${encodeURIComponent(effectiveDir)}`;
    const safeSekey = BaiduApi.normalizeSekey(sekey);
    const sekeyParam = safeSekey.length > 0 ? `&sekey=${safeSekey}` : '';
    const url = `https://pan.baidu.com/rest/2.0/xpan/share?method=list&shorturl=${encodeURIComponent(surl)}&page=1&num=100&root=${isRoot}${dirParam}${sekeyParam}`;
    const authCookie = BaiduApi.appendBdclndCookie(cookie, safeSekey);
    const resp = await HttpClient.get(url, this.headers(authCookie, `https://pan.baidu.com/s/${surl}`));
    const json = resp.jsonObject();
    const errno = Number(json['errno'] ?? -1);
    if (errno !== 0) {
      if (safeSekey.length === 0) {
        throw new Error(errno === -6 ? '该分享需要提取码，或需要登录百度网盘 (errno=-6)' : `该分享需要提取码 (errno=${errno})`);
      }
      if (errno === -9) {
        throw new Error('百度网盘提取码错误或验证已失效 (errno=-9)');
      }
      if (errno === -7) {
        throw new Error('该百度网盘分享链接已失效或已取消 (errno=-7)');
      }
      throw new Error(`获取百度网盘分享列表失败 (errno=${errno})`);
    }
    const title = String(json['title'] ?? '').trim();
    const shareId = String(json['share_id'] ?? '');
    const uk = String(json['uk'] ?? '');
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
        effectiveDir,
        '',
        String(item['server_mtime'] ?? ''),
        fsid
      ));
    }
    return { title: title, shareId: shareId, uk: uk, files: out };
  }

  async saveShareFiles(shareId: string, uk: string, sekey: string, files: ShareFile[], toDir: string, cookie: string): Promise<void> {
    const bdstoken = await this.getBdstoken(cookie);
    if (bdstoken.length === 0) {
      throw new Error('百度网盘登录态失效，未获取到 bdstoken');
    }
    const fsIds: string[] = [];
    for (let i = 0; i < files.length; i++) {
      const id = files[i].sourceFid.length > 0 ? files[i].sourceFid : files[i].fid;
      fsIds.push(id);
    }
    const targetPath = toDir.trim().length > 0 ? toDir : '/';
    const safeSekey = BaiduApi.normalizeSekey(sekey);
    const sekeyQuery = safeSekey.length > 0 ? `&sekey=${safeSekey}` : '';
    const url = `https://pan.baidu.com/share/transfer?shareid=${encodeURIComponent(shareId)}&from=${encodeURIComponent(uk)}&channel=chunlei${sekeyQuery}&ondup=newcopy&web=1&app_id=250528&bdstoken=${encodeURIComponent(bdstoken)}&clienttype=0`;
    const body = `fsidlist=${encodeURIComponent(JSON.stringify(fsIds))}&path=${encodeURIComponent(targetPath)}`;
    const effectiveCookie = BaiduApi.appendBdclndCookie(cookie, safeSekey);
    const resp = await HttpClient.postForm(url, body, this.headers(effectiveCookie, 'https://pan.baidu.com/s/'));
    const errno = Number(resp.jsonObject()['errno'] ?? -1);
    if (errno !== 0) {
      throw new Error(`转存到百度网盘失败 (errno=${errno})`);
    }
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
    return this.parsePersonalList(list, targetDir);
  }

  async searchPersonalFiles(keyword: string, cookie: string): Promise<ShareFile[]> {
    const url = `https://pan.baidu.com/api/search?key=${encodeURIComponent(keyword.trim())}&recursion=1&page=1&num=100&web=1`;
    const resp = await HttpClient.get(url, this.headers(cookie));
    const json = resp.jsonObject();
    const list = (json['list'] as Record<string, Object>[]) ?? [];
    return this.parsePersonalList(list, '/');
  }

  async createFolder(parentDir: string, name: string, cookie: string): Promise<string> {
    const bdstoken = await this.getBdstoken(cookie);
    const base = parentDir === '/' || parentDir.length === 0 ? '' : parentDir.replace(/\/+$/, '');
    const fullPath = `${base}/${name.trim()}`;
    const url = `https://pan.baidu.com/api/create?a=commit&channel=chunlei&web=1&app_id=250528&bdstoken=${encodeURIComponent(bdstoken)}&clienttype=0`;
    const body = `path=${encodeURIComponent(fullPath)}&isdir=1&size&block_list=%5B%5D&method=post&dataType=json`;
    const resp = await HttpClient.postForm(url, body, this.headers(cookie, 'https://pan.baidu.com/disk/main'));
    if (Number(resp.jsonObject()['errno'] ?? -1) !== 0) {
      throw new Error('百度网盘新建文件夹失败');
    }
    return fullPath;
  }

  async renameFile(path: string, newName: string, cookie: string): Promise<void> {
    const bdstoken = await this.getBdstoken(cookie);
    const opItem: Record<string, string> = { 'path': path, 'newname': newName.trim() };
    const url = `https://pan.baidu.com/api/filemanager?opera=rename&async=2&onnest=fail&channel=chunlei&web=1&app_id=250528&bdstoken=${encodeURIComponent(bdstoken)}`;
    const resp = await HttpClient.postForm(url, `filelist=${encodeURIComponent(JSON.stringify([opItem]))}`, this.headers(cookie));
    if (Number(resp.jsonObject()['errno'] ?? -1) !== 0) {
      throw new Error('百度网盘重命名失败');
    }
  }

  async moveFiles(paths: string[], toDir: string, cookie: string): Promise<void> {
    const bdstoken = await this.getBdstoken(cookie);
    const dest = toDir.trim().length === 0 ? '/' : toDir;
    const ops: Record<string, string>[] = [];
    for (let i = 0; i < paths.length; i++) {
      const segs = paths[i].split('/');
      const fname = segs.length > 0 ? segs[segs.length - 1] : 'file';
      ops.push({ 'path': paths[i], 'dest': dest, 'newname': fname });
    }
    const url = `https://pan.baidu.com/api/filemanager?opera=move&async=2&onnest=fail&channel=chunlei&web=1&app_id=250528&bdstoken=${encodeURIComponent(bdstoken)}`;
    const resp = await HttpClient.postForm(url, `filelist=${encodeURIComponent(JSON.stringify(ops))}`, this.headers(cookie));
    if (Number(resp.jsonObject()['errno'] ?? -1) !== 0) {
      throw new Error('百度网盘移动文件失败');
    }
  }

  async deleteFiles(paths: string[], cookie: string): Promise<void> {
    const bdstoken = await this.getBdstoken(cookie);
    const url = `https://pan.baidu.com/api/filemanager?opera=delete&async=2&onnest=fail&channel=chunlei&web=1&app_id=250528&bdstoken=${encodeURIComponent(bdstoken)}`;
    const resp = await HttpClient.postForm(url, `filelist=${encodeURIComponent(JSON.stringify(paths))}`, this.headers(cookie));
    if (Number(resp.jsonObject()['errno'] ?? -1) !== 0) {
      throw new Error('百度网盘删除文件失败');
    }
  }

  async createShareLink(fsIds: string[], title: string, expiredType: ShareExpire, passcode: string, cookie: string): Promise<ShareInfo> {
    const bdstoken = await this.getBdstoken(cookie);
    const days = ShareExpireHelper.daysOrNull(expiredType);
    const period = days !== null ? days : 0;
    const pwd = passcode.trim().length >= 4 ? passcode.trim().slice(0, 4) : 'yunx';
    const url = `https://pan.baidu.com/share/set?channel=chunlei&web=1&app_id=250528&bdstoken=${encodeURIComponent(bdstoken)}`;
    const body = `schannel=4&channel_list=%5B%5D&period=${period}&pwd=${encodeURIComponent(pwd)}&fid_list=${encodeURIComponent(JSON.stringify(fsIds))}`;
    const resp = await HttpClient.postForm(url, body, this.headers(cookie));
    const json = resp.jsonObject();
    const link = String(json['link'] ?? '');
    if (Number(json['errno'] ?? -1) !== 0 || link.length === 0) {
      throw new Error(`创建百度网盘分享失败 (errno=${json['errno']})`);
    }
    return new ShareInfo(link, pwd, String(json['shareid'] ?? ''), title, expiredType);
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

  private parsePersonalList(list: Record<string, Object>[], fallbackDir: string): ShareFile[] {
    const out: ShareFile[] = [];
    for (let i = 0; i < list.length; i++) {
      const item = list[i];
      const isdir = Number(item['isdir'] ?? 0) === 1;
      const path = String(item['path'] ?? '');
      const fsid = String(item['fs_id'] ?? '');
      out.push(new ShareFile(path, String(item['server_filename'] ?? ''), isdir ? 0 : Number(item['size'] ?? 0), isdir, fallbackDir, '', String(item['server_mtime'] ?? ''), fsid));
    }
    return out;
  }
}
