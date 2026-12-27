import { HttpClient } from '../../common/HttpClient';
import { FormatUtils } from '../../common/FormatUtils';
import { DownloadLink, ShareFile, SharePlatform } from '../../model/ShareModels';

export class GitHubApi {
  async listRepoOrRelease(ownerRepo: string, path: string = '', token: string = ''): Promise<ShareFile[]> {
    const parts = ownerRepo.split('/');
    if (parts.length < 2) {
      const url = `https://api.github.com/users/${encodeURIComponent(parts[0])}/repos?per_page=50&sort=updated`;
      const resp = await HttpClient.get(url, this.headers(token));
      if (resp.statusCode >= 400) {
        throw new Error(`读取 GitHub 仓库列表失败 (HTTP ${resp.statusCode})`);
      }
      const repos = JSON.parse(resp.body) as Record<string, Object>[];
      const out: ShareFile[] = [];
      for (let i = 0; i < repos.length; i++) {
        const r = repos[i];
        const fullName = String(r['full_name'] ?? '');
        out.push(new ShareFile(`repo:${fullName}`, fullName, 0, true, '', '', String(r['updated_at'] ?? '')));
      }
      return out;
    }
    const owner = parts[0];
    const repo = parts[1];
    if (path === '__releases__') {
      const url = `https://api.github.com/repos/${owner}/${repo}/releases?per_page=20`;
      const resp = await HttpClient.get(url, this.headers(token));
      const releases = JSON.parse(resp.body) as Record<string, Object>[];
      const out: ShareFile[] = [];
      for (let i = 0; i < releases.length; i++) {
        const rel = releases[i];
        const tag = String(rel['tag_name'] ?? '');
        const assets = (rel['assets'] as Record<string, Object>[]) ?? [];
        for (let j = 0; j < assets.length; j++) {
          const a = assets[j];
          out.push(new ShareFile(
            `asset:${a['id']}`,
            `[${tag}] ${String(a['name'] ?? '')}`,
            Number(a['size'] ?? 0),
            false,
            '__releases__',
            '',
            String(a['updated_at'] ?? ''),
            '',
            String(a['browser_download_url'] ?? '')
          ));
        }
      }
      return out;
    }
    const apiPath = path.length > 0 ? `/contents/${path}` : '/contents';
    const url = `https://api.github.com/repos/${owner}/${repo}${apiPath}`;
    const resp = await HttpClient.get(url, this.headers(token));
    if (resp.statusCode >= 400) {
      throw new Error(`读取 GitHub 目录失败 (HTTP ${resp.statusCode})`);
    }
    const items = JSON.parse(resp.body) as Record<string, Object>[];
    const out: ShareFile[] = [];
    if (path.length === 0) {
      out.push(new ShareFile('__releases__', 'Releases 发行版附件', 0, true, ''));
    }
    for (let i = 0; i < items.length; i++) {
      const item = items[i];
      const isdir = String(item['type'] ?? '') === 'dir';
      out.push(new ShareFile(
        String(item['path'] ?? ''),
        String(item['name'] ?? ''),
        isdir ? 0 : Number(item['size'] ?? 0),
        isdir,
        path,
        '',
        '',
        '',
        String(item['download_url'] ?? '')
      ));
    }
    return out;
  }

  buildDownloadLink(file: ShareFile, mirrorPrefix: string): DownloadLink {
    const raw = file.downloadUrl;
    if (raw.length === 0) {
      throw new Error('该 GitHub 条目无可用下载链接');
    }
    const finalUrl = mirrorPrefix.trim().length > 0 ? `${mirrorPrefix.trim()}${raw}` : raw;
    return new DownloadLink(file.fid, file.fname, finalUrl, file.fsize);
  }

  private headers(token: string): Map<string, string> {
    const hdr = new Map<string, string>();
    hdr.set('Accept', 'application/vnd.github+json');
    hdr.set('User-Agent', 'YunX-Harmony/1.3.5');
    if (token.trim().length > 0) {
      hdr.set('Authorization', `Bearer ${token.trim()}`);
    }
    return hdr;
  }
}

export class GuangYaApi {
  static readonly API_BASE = 'https://api.guangyapan.com';
  static readonly ACCOUNT_BASE = 'https://account.guangyapan.com';

  private headers(token: string): Map<string, string> {
    const hdr = new Map<string, string>();
    hdr.set('User-Agent', HttpClient.DEFAULT_UA);
    hdr.set('Origin', 'https://www.guangyapan.com');
    hdr.set('Referer', 'https://www.guangyapan.com/');
    if (token.trim().length > 0) {
      hdr.set('Authorization', `Bearer ${token.trim().replace(/^Bearer\s+/i, '')}`);
    }
    return hdr;
  }

  async listShareFiles(shareId: string, pwd: string, parentId: string = ''): Promise<ShareFile[]> {
    const tokenResp = await HttpClient.postJson(
      `${GuangYaApi.API_BASE}/userres/v1/get_share_access_token`,
      JSON.stringify({ 'share_id': shareId, 'pass_code': pwd }),
      this.headers('')
    );
    const accessToken = String(tokenResp.jsonObject()['share_access_token'] ?? '');
    const resp = await HttpClient.postJson(
      `${GuangYaApi.API_BASE}/userres/v1/get_share_page_files_list`,
      JSON.stringify({ 'share_id': shareId, 'share_access_token': accessToken, 'parent_id': parentId, 'limit': 100 }),
      this.headers('')
    );
    const list = (resp.jsonObject()['files'] as Record<string, Object>[]) ?? [];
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
        accessToken,
        String(item['modified_time'] ?? '')
      ));
    }
    return out;
  }
}

export class Pan115Api {
  private headers(cookie: string): Map<string, string> {
    const hdr = new Map<string, string>();
    hdr.set('User-Agent', HttpClient.DEFAULT_UA);
    hdr.set('Referer', 'https://115.com/');
    if (cookie.trim().length > 0) {
      hdr.set('Cookie', cookie.trim());
    }
    return hdr;
  }

  async listShareFiles(shareCode: string, receiveCode: string, cid: string = '0', cookie: string = ''): Promise<ShareFile[]> {
    const url = `https://webapi.115.com/share/snap?share_code=${encodeURIComponent(shareCode)}&receive_code=${encodeURIComponent(receiveCode)}&offset=0&limit=100&cid=${encodeURIComponent(cid)}`;
    const resp = await HttpClient.get(url, this.headers(cookie));
    const json = resp.jsonObject();
    if (!Boolean(json['state'] ?? false)) {
      throw new Error(String(json['error'] ?? '获取 115 分享列表失败'));
    }
    const data = json['data'] as Record<string, Object> | undefined;
    const list = data ? ((data['list'] as Record<string, Object>[]) ?? []) : [];
    const out: ShareFile[] = [];
    for (let i = 0; i < list.length; i++) {
      const item = list[i];
      const isdir = !item['fid'];
      const fid = isdir ? String(item['cid'] ?? '') : String(item['fid'] ?? '');
      out.push(new ShareFile(
        fid,
        String(item['n'] ?? ''),
        isdir ? 0 : Number(item['s'] ?? 0),
        isdir,
        cid,
        String(item['pc'] ?? ''),
        String(item['t'] ?? '')
      ));
    }
    return out;
  }
}

export class DirectUrlProber {
  static async probe(url: string): Promise<ShareFile> {
    let size = -1;
    let fileName = '';
    try {
      const resp = await HttpClient.head(url, undefined, 12000);
      const cl = resp.getHeader('content-length');
      if (cl.length > 0) {
        const parsed = Number(cl);
        if (Number.isFinite(parsed) && parsed > 0) {
          size = parsed;
        }
      }
      const cd = resp.getHeader('content-disposition');
      const mUtf8 = cd.match(/filename\*=(?:UTF-8''|utf-8'')([^;\s]+)/i);
      const mPlain = cd.match(/filename="?([^";\r\n]+)"?/i);
      if (mUtf8 && mUtf8[1]) {
        fileName = FormatUtils.safeDecode(mUtf8[1]);
      } else if (mPlain && mPlain[1]) {
        fileName = mPlain[1].trim();
      }
    } catch {
      // ignore HEAD probe errors; proceed with URL name
    }
    if (fileName.length === 0) {
      const cleanPath = url.split('?')[0].split('#')[0];
      const segs = cleanPath.split('/');
      const last = segs.length > 0 ? FormatUtils.safeDecode(segs[segs.length - 1]) : '';
      fileName = last.length > 0 ? last : `download_${Date.now()}`;
    }
    return new ShareFile(url, FormatUtils.sanitizeFileName(fileName), size, false, '', '', '', '', url);
  }
}

export function platformRootDir(platform: SharePlatform): string {
  if (platform === SharePlatform.ALIPAN) {
    return 'root';
  }
  if (platform === SharePlatform.BAIDU) {
    return '/';
  }
  if (platform === SharePlatform.GUANGYA || platform === SharePlatform.GITHUB) {
    return '';
  }
  return '0';
}
