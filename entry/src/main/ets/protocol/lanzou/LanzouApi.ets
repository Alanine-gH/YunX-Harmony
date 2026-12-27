import { HttpClient } from '../../common/HttpClient';
import { DownloadLink, ShareFile } from '../../model/ShareModels';

export interface LanzouAjaxSign {
  ajaxPath: string;
  sign: string;
  websign: string;
  websignkey: string;
  action: string;
  kd: string;
}

export interface LanzouResolveResult {
  title: string;
  isFolder: boolean;
  files: ShareFile[];
  origin: string;
}

export class LanzouApi {
  private headers(referer: string = ''): Map<string, string> {
    const hdr = new Map<string, string>();
    hdr.set('User-Agent', HttpClient.DEFAULT_UA);
    hdr.set('Accept-Language', 'zh-CN,zh;q=0.9');
    if (referer.length > 0) {
      hdr.set('Referer', referer);
    }
    return hdr;
  }

  static originOf(url: string): string {
    const m = url.match(/^(https?:\/\/[^\/]+)/i);
    return m && m[1] ? m[1] : 'https://www.lanzoux.com';
  }

  static extractIframeSrc(html: string): string {
    const clean = html.replace(/<!--[\s\S]*?-->/g, '');
    const m = clean.match(/<iframe[^>]+src=["'](\/fn\?[^"']+)["']/i);
    return m && m[1] ? m[1] : '';
  }

  static extractTitle(html: string, fallback: string): string {
    const h1 = html.match(/<div[^>]+class=["'](?:b|md|filethetext)["'][^>]*>([^<]+)</i);
    if (h1 && h1[1] && h1[1].trim().length > 0) {
      return h1[1].trim();
    }
    const t = html.match(/<title>([^<]+)<\/title>/i);
    if (t && t[1]) {
      return t[1].replace(/\s*-\s*蓝奏云.*$/i, '').trim();
    }
    return fallback;
  }

  static extractAjaxSign(html: string): LanzouAjaxSign | null {
    const stripped = html.replace(/\/\/.*$/gm, '').replace(/\/\*[\s\S]*?\*\//g, '');
    const ajaxMatch = stripped.match(/url\s*:\s*['"]([^'"]*ajaxm\.php[^'"]*)['"]/i);
    if (!ajaxMatch || !ajaxMatch[1]) {
      return null;
    }
    const ajaxPath = ajaxMatch[1];
    const actionMatch = stripped.match(/['"]action['"]\s*:\s*['"]([^'"]+)['"]/);
    const signLiteral = stripped.match(/['"]sign['"]\s*:\s*['"]([A-Za-z0-9_\-+/=]{16,})['"]/);
    let sign = signLiteral && signLiteral[1] ? signLiteral[1] : '';
    if (sign.length === 0) {
      const varMatch = stripped.match(/['"]sign['"]\s*:\s*([A-Za-z_][A-Za-z0-9_]*)/);
      if (varMatch && varMatch[1]) {
        const vRe = new RegExp(`(?:var|let|const)?\\s*${varMatch[1]}\\s*=\\s*['"]([^'"]+)['"]`);
        const vm = stripped.match(vRe);
        if (vm && vm[1]) {
          sign = vm[1];
        }
      }
    }
    const wsMatch = stripped.match(/var\s+websign\s*=\s*['"]([^'"]*)['"]/);
    const wskMatch = stripped.match(/var\s+websignkey\s*=\s*['"]([^'"]*)['"]/);
    const kdMatch = stripped.match(/['"]kd['"]\s*:\s*(\d+)/);
    if (sign.length === 0) {
      return null;
    }
    return {
      ajaxPath: ajaxPath,
      sign: sign,
      websign: wsMatch && wsMatch[1] ? wsMatch[1] : '',
      websignkey: wskMatch && wskMatch[1] ? wskMatch[1] : '',
      action: actionMatch && actionMatch[1] ? actionMatch[1] : 'downprocess',
      kd: kdMatch && kdMatch[1] ? kdMatch[1] : '1'
    };
  }

  async resolveShare(shareUrl: string, pwd: string): Promise<LanzouResolveResult> {
    const origin = LanzouApi.originOf(shareUrl);
    const resp = await HttpClient.get(shareUrl, this.headers(origin + '/'));
    if (resp.statusCode >= 400) {
      throw new Error(`访问蓝奏云分享页失败 (HTTP ${resp.statusCode})`);
    }
    const html = resp.body;
    if (html.includes('文件取消分享') || html.includes('不存在') && !html.includes('ajaxm.php') && !html.includes('filemoreajax.php')) {
      throw new Error('该蓝奏云分享已取消或不存在');
    }
    const title = LanzouApi.extractTitle(html, '蓝奏云分享');
    // Folder share detection (filemoreajax.php)
    if (html.includes('filemoreajax.php')) {
      const fidM = html.match(/['"]fid['"]\s*:\s*(\d+)/);
      const uidM = html.match(/['"]uid['"]\s*:\s*['"]?(\d+)['"]?/);
      const tM = html.match(/var\s+[a-zA-Z0-9_]+\s*=\s*['"](\d{10})['"]/);
      const kM = html.match(/var\s+[a-zA-Z0-9_]+\s*=\s*['"]([a-f0-9]{32})['"]/i);
      if (fidM && uidM && tM && kM) {
        const form = `lx=2&fid=${fidM[1]}&uid=${uidM[1]}&pg=1&rep=0&t=${tM[1]}&k=${kM[1]}&up=1&ls=1&pwd=${encodeURIComponent(pwd)}`;
        const fResp = await HttpClient.postForm(`${origin}/filemoreajax.php`, form, this.headers(shareUrl));
        const fJson = fResp.jsonObject();
        const list = (fJson['text'] as Record<string, Object>[]) ?? [];
        const files: ShareFile[] = [];
        for (let i = 0; i < list.length; i++) {
          const item = list[i];
          const id = String(item['id'] ?? '');
          if (id.length > 0) {
            files.push(new ShareFile(id, String(item['name_all'] ?? item['name'] ?? id), 0, false, '', `${origin}/${id}`, String(item['time'] ?? '')));
          }
        }
        if (files.length > 0) {
          return { title: title, isFolder: true, files: files, origin: origin };
        }
      }
    }
    const single = new ShareFile(shareUrl, title, 0, false, '', shareUrl);
    return { title: title, isFolder: false, files: [single], origin: origin };
  }

  async getShareDownloadLink(fileShareUrl: string, fileName: string, pwd: string): Promise<DownloadLink> {
    const origin = LanzouApi.originOf(fileShareUrl);
    const resp = await HttpClient.get(fileShareUrl, this.headers(origin + '/'));
    let html = resp.body;
    const iframe = LanzouApi.extractIframeSrc(html);
    let refUrl = fileShareUrl;
    if (iframe.length > 0) {
      refUrl = `${origin}${iframe}`;
      const iResp = await HttpClient.get(refUrl, this.headers(fileShareUrl));
      html = iResp.body;
    }
    const sign = LanzouApi.extractAjaxSign(html);
    if (sign === null) {
      throw new Error('蓝奏云页面结构变更或缺少提取码，无法提取签名参数');
    }
    const ajaxUrl = sign.ajaxPath.startsWith('http') ? sign.ajaxPath : `${origin}${sign.ajaxPath.startsWith('/') ? '' : '/'}${sign.ajaxPath}`;
    const form = `action=${encodeURIComponent(sign.action)}&sign=${encodeURIComponent(sign.sign)}&ves=1&websign=${encodeURIComponent(sign.websign)}&websignkey=${encodeURIComponent(sign.websignkey)}&kd=${sign.kd}&p=${encodeURIComponent(pwd)}`;
    const aResp = await HttpClient.postForm(ajaxUrl, form, this.headers(refUrl));
    const aJson = aResp.jsonObject();
    const dom = String(aJson['dom'] ?? '');
    const rel = String(aJson['url'] ?? '');
    if (dom.length === 0 || rel.length === 0) {
      throw new Error(String(aJson['inf'] ?? '蓝奏云提取码错误或获取直链失败'));
    }
    const finalUrl = `${dom}/file/${rel}`;
    const hdr = this.headers(origin + '/');
    const resolvedName = String(aJson['inf'] ?? '').length > 0 && fileName === '蓝奏云分享' ? String(aJson['inf']) : fileName;
    return new DownloadLink(fileShareUrl, resolvedName, finalUrl, -1, hdr, origin + '/');
  }
}
