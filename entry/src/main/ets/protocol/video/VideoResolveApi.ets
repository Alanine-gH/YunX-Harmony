import { HttpClient } from '../../common/HttpClient';
import { FormatUtils } from '../../common/FormatUtils';
import { DownloadLink, SharePlatform, VideoPlatform } from '../../model/ShareModels';
import { LinkInputRouter } from '../parser/LinkInputRouter';

export type VideoMediaKind = 'video' | 'audio' | 'image';

export interface VideoMediaItem {
  id: string;
  label: string;
  kind: VideoMediaKind;
  fileName: string;
  url: string;
  size: number;
  referer: string;
  userAgent: string;
}

export interface VideoWorkResult {
  platform: VideoPlatform;
  platformName: string;
  title: string;
  author: string;
  coverUrl: string;
  sourceUrl: string;
  items: VideoMediaItem[];
}

export function getVideoPlatformName(p: VideoPlatform): string {
  if (p === VideoPlatform.BILIBILI) {
    return '哔哩哔哩';
  }
  if (p === VideoPlatform.DOUYIN) {
    return '抖音';
  }
  if (p === VideoPlatform.XHS) {
    return '小红书';
  }
  if (p === VideoPlatform.KUAISHOU) {
    return '快手';
  }
  if (p === VideoPlatform.WEIBO) {
    return '微博';
  }
  if (p === VideoPlatform.ACFUN) {
    return 'AcFun';
  }
  return 'Pixiv';
}

export class VideoResolveApi {
  static readonly MOBILE_UA = 'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1';

  static toDownloadLink(item: VideoMediaItem): DownloadLink {
    const hdr = new Map<string, string>();
    hdr.set('User-Agent', item.userAgent.length > 0 ? item.userAgent : HttpClient.DEFAULT_UA);
    if (item.referer.length > 0) {
      hdr.set('Referer', item.referer);
    }
    return new DownloadLink(item.id, FormatUtils.sanitizeFileName(item.fileName), item.url, item.size, hdr, item.referer);
  }

  static toSharePlatform(): SharePlatform {
    return SharePlatform.DIRECT;
  }

  static extractBilibiliId(url: string): string {
    const m = url.match(/(BV[0-9A-Za-z]{10}|av\d+)/i);
    return m && m[1] ? m[1] : '';
  }

  static extractPixivArtworkId(url: string): string {
    const m = url.match(/artworks\/(\d+)/i);
    return m && m[1] ? m[1] : '';
  }

  async resolve(rawInput: string): Promise<VideoWorkResult> {
    const matched = LinkInputRouter.matchVideo(rawInput);
    if (matched === null) {
      throw new Error('未能识别有效的视频/图文平台链接');
    }
    if (matched.platform === VideoPlatform.BILIBILI) {
      return await this.resolveBilibili(matched.url);
    }
    if (matched.platform === VideoPlatform.PIXIV) {
      return await this.resolvePixiv(matched.url);
    }
    if (matched.platform === VideoPlatform.DOUYIN) {
      return await this.resolveDouyin(matched.url);
    }
    if (matched.platform === VideoPlatform.XHS) {
      return await this.resolveXhs(matched.url);
    }
    return await this.resolveGenericHtmlMedia(matched.platform, matched.url);
  }

  private async resolveBilibili(url: string): Promise<VideoWorkResult> {
    let effectiveUrl = url;
    let id = VideoResolveApi.extractBilibiliId(effectiveUrl);
    if (id.length === 0) {
      const shortResp = await HttpClient.get(effectiveUrl);
      const loc = shortResp.getHeader('location');
      if (loc.length > 0) {
        effectiveUrl = loc;
        id = VideoResolveApi.extractBilibiliId(loc);
      }
      if (id.length === 0) {
        id = VideoResolveApi.extractBilibiliId(shortResp.body);
      }
    }
    if (id.length === 0) {
      throw new Error('无法从 B 站链接提取 BV / av 号');
    }
    const hdr = new Map<string, string>();
    hdr.set('User-Agent', HttpClient.DEFAULT_UA);
    hdr.set('Referer', 'https://www.bilibili.com/');
    const query = id.toLowerCase().startsWith('bv') ? `bvid=${id}` : `aid=${id.slice(2)}`;
    const viewResp = await HttpClient.get(`https://api.bilibili.com/x/web-interface/view?${query}`, hdr);
    const viewJson = viewResp.jsonObject();
    if (Number(viewJson['code'] ?? -1) !== 0) {
      throw new Error(String(viewJson['message'] ?? '获取 B 站视频信息失败'));
    }
    const data = viewJson['data'] as Record<string, Object>;
    const bvid = String(data['bvid'] ?? id);
    const cid = String(data['cid'] ?? '');
    const title = String(data['title'] ?? bvid);
    const owner = data['owner'] as Record<string, Object> | undefined;
    const author = owner ? String(owner['name'] ?? '') : '';
    const cover = String(data['pic'] ?? '').replace(/^http:\/\//i, 'https://');

    const items: VideoMediaItem[] = [];
    const playUrl = `https://api.bilibili.com/x/player/playurl?bvid=${encodeURIComponent(bvid)}&cid=${encodeURIComponent(cid)}&qn=80&fnval=1&platform=html5&high_quality=1`;
    const playResp = await HttpClient.get(playUrl, hdr);
    const playData = playResp.jsonObject()['data'] as Record<string, Object> | undefined;
    const durl = playData ? ((playData['durl'] as Record<string, Object>[]) ?? []) : [];
    for (let i = 0; i < durl.length; i++) {
      const segUrl = String(durl[i]['url'] ?? '');
      if (segUrl.length > 0) {
        items.push({
          id: `bili_mp4_${i}`,
          label: durl.length > 1 ? `MP4 分段 ${i + 1}` : 'MP4 高清视频流',
          kind: 'video',
          fileName: `${FormatUtils.sanitizeFileName(title)}.mp4`,
          url: segUrl,
          size: Number(durl[i]['size'] ?? -1),
          referer: 'https://www.bilibili.com/',
          userAgent: HttpClient.DEFAULT_UA
        });
      }
    }
    if (cover.length > 0) {
      items.push({
        id: 'bili_cover',
        label: '原图封面',
        kind: 'image',
        fileName: `${FormatUtils.sanitizeFileName(title)}_cover.jpg`,
        url: cover,
        size: -1,
        referer: 'https://www.bilibili.com/',
        userAgent: HttpClient.DEFAULT_UA
      });
    }
    if (items.length === 0) {
      throw new Error('未能获取到 B 站可播放直链');
    }
    return {
      platform: VideoPlatform.BILIBILI,
      platformName: '哔哩哔哩',
      title: title,
      author: author,
      coverUrl: cover,
      sourceUrl: url,
      items: items
    };
  }

  private async resolvePixiv(url: string): Promise<VideoWorkResult> {
    const id = VideoResolveApi.extractPixivArtworkId(url);
    if (id.length === 0) {
      throw new Error('无法提取 Pixiv 作品 ID');
    }
    const hdr = new Map<string, string>();
    hdr.set('User-Agent', HttpClient.DEFAULT_UA);
    hdr.set('Referer', 'https://www.pixiv.net/');
    const metaResp = await HttpClient.get(`https://www.pixiv.net/ajax/illust/${id}`, hdr);
    const body = metaResp.jsonObject()['body'] as Record<string, Object> | undefined;
    if (!body) {
      throw new Error('获取 Pixiv 作品信息失败（可能需要代理或登录态）');
    }
    const title = String(body['title'] ?? `Pixiv_${id}`);
    const author = String(body['userName'] ?? '');
    const pagesResp = await HttpClient.get(`https://www.pixiv.net/ajax/illust/${id}/pages`, hdr);
    const pages = (pagesResp.jsonObject()['body'] as Record<string, Object>[]) ?? [];
    const items: VideoMediaItem[] = [];
    let cover = '';
    for (let i = 0; i < pages.length; i++) {
      const urls = pages[i]['urls'] as Record<string, Object> | undefined;
      const orig = urls ? String(urls['original'] ?? urls['regular'] ?? '') : '';
      if (orig.length > 0) {
        if (cover.length === 0) {
          cover = orig;
        }
        const ext = FormatUtils.fileExtension(orig) || 'jpg';
        items.push({
          id: `pixiv_p${i}`,
          label: `原图 P${i + 1}`,
          kind: 'image',
          fileName: `${FormatUtils.sanitizeFileName(title)}_p${i}.${ext}`,
          url: orig,
          size: -1,
          referer: 'https://www.pixiv.net/',
          userAgent: HttpClient.DEFAULT_UA
        });
      }
    }
    if (items.length === 0) {
      throw new Error('未解析到 Pixiv 作品图片');
    }
    return {
      platform: VideoPlatform.PIXIV,
      platformName: 'Pixiv',
      title: title,
      author: author,
      coverUrl: cover,
      sourceUrl: url,
      items: items
    };
  }

  private async resolveDouyin(url: string): Promise<VideoWorkResult> {
    const hdr = new Map<string, string>();
    hdr.set('User-Agent', VideoResolveApi.MOBILE_UA);
    hdr.set('Referer', 'https://www.iesdouyin.com/');
    const resp = await HttpClient.get(url, hdr);
    const html = resp.body;
    const routerMatch = html.match(/window\._ROUTER_DATA\s*=\s*(\{[\s\S]*?\})\s*<\/script>/);
    if (routerMatch && routerMatch[1]) {
      try {
        const jsonText = routerMatch[1];
        const titleM = jsonText.match(/"desc"\s*:\s*"([^"]+)"/);
        const authorM = jsonText.match(/"nickname"\s*:\s*"([^"]+)"/);
        const vidM = jsonText.match(/playwm\?video_id=([A-Za-z0-9_\-]+)/);
        const title = titleM && titleM[1] ? titleM[1] : '抖音作品';
        const author = authorM && authorM[1] ? authorM[1] : '';
        if (vidM && vidM[1]) {
          const noWmUrl = `https://aweme.snssdk.com/aweme/v1/play/?video_id=${vidM[1]}&ratio=1080p&line=0`;
          return {
            platform: VideoPlatform.DOUYIN,
            platformName: '抖音',
            title: title,
            author: author,
            coverUrl: '',
            sourceUrl: url,
            items: [{
              id: 'douyin_video',
              label: '无水印高清视频',
              kind: 'video',
              fileName: `${FormatUtils.sanitizeFileName(title)}.mp4`,
              url: noWmUrl,
              size: -1,
              referer: 'https://www.douyin.com/',
              userAgent: VideoResolveApi.MOBILE_UA
            }]
          };
        }
      } catch {
        // fallback below
      }
    }
    return await this.resolveGenericHtmlMedia(VideoPlatform.DOUYIN, url, html);
  }

  private async resolveXhs(url: string): Promise<VideoWorkResult> {
    const hdr = new Map<string, string>();
    hdr.set('User-Agent', HttpClient.DEFAULT_UA);
    hdr.set('Referer', 'https://www.xiaohongshu.com/');
    const resp = await HttpClient.get(url, hdr);
    const html = resp.body;
    const titleM = html.match(/<meta[^>]+name=["']og:title["'][^>]+content=["']([^"']+)["']/i)
      ?? html.match(/<title>([^<]+)<\/title>/i);
    const title = titleM && titleM[1] ? titleM[1].replace(/\s*-\s*小红书.*$/, '').trim() : '小红书作品';
    const items: VideoMediaItem[] = [];
    const seen = new Set<string>();
    const videoM = html.match(/"masterUrl"\s*:\s*"(https?:\\?\/\\?\/[^"]+\.mp4[^"]*)"/);
    if (videoM && videoM[1]) {
      const vUrl = videoM[1].replace(/\\u002F/g, '/').replace(/\\\//g, '/');
      items.push({
        id: 'xhs_video',
        label: '高清视频',
        kind: 'video',
        fileName: `${FormatUtils.sanitizeFileName(title)}.mp4`,
        url: vUrl,
        size: -1,
        referer: 'https://www.xiaohongshu.com/',
        userAgent: HttpClient.DEFAULT_UA
      });
    }
    const imgRe = /https?:\/\/sns-webpic[^"'\s<>]+/g;
    let m = imgRe.exec(html);
    let idx = 1;
    while (m !== null && idx <= 18) {
      const imgUrl = m[0].replace(/\\u002F/g, '/');
      if (!seen.has(imgUrl)) {
        seen.add(imgUrl);
        items.push({
          id: `xhs_img_${idx}`,
          label: `图集 ${idx}`,
          kind: 'image',
          fileName: `${FormatUtils.sanitizeFileName(title)}_${idx}.jpg`,
          url: imgUrl,
          size: -1,
          referer: 'https://www.xiaohongshu.com/',
          userAgent: HttpClient.DEFAULT_UA
        });
        idx++;
      }
      m = imgRe.exec(html);
    }
    if (items.length === 0) {
      throw new Error('小红书页面触发风控验证，未能提取媒体直链');
    }
    return {
      platform: VideoPlatform.XHS,
      platformName: '小红书',
      title: title,
      author: '',
      coverUrl: items[0].kind === 'image' ? items[0].url : '',
      sourceUrl: url,
      items: items
    };
  }

  private async resolveGenericHtmlMedia(platform: VideoPlatform, url: string, preloadedHtml?: string): Promise<VideoWorkResult> {
    const html = preloadedHtml !== undefined ? preloadedHtml : (await HttpClient.get(url)).body;
    const titleM = html.match(/<meta[^>]+property=["']og:title["'][^>]+content=["']([^"']+)["']/i)
      ?? html.match(/<title>([^<]+)<\/title>/i);
    const title = titleM && titleM[1] ? titleM[1].trim() : `${getVideoPlatformName(platform)}作品`;
    const items: VideoMediaItem[] = [];
    const mp4M = html.match(/https?:\/\/[^"'\s<>]+\.mp4(?:\?[^"'\s<>]*)?/i);
    if (mp4M && mp4M[0]) {
      items.push({
        id: 'generic_mp4',
        label: 'MP4 视频流',
        kind: 'video',
        fileName: `${FormatUtils.sanitizeFileName(title)}.mp4`,
        url: mp4M[0],
        size: -1,
        referer: url,
        userAgent: HttpClient.DEFAULT_UA
      });
    }
    const ogImg = html.match(/<meta[^>]+property=["']og:image["'][^>]+content=["']([^"']+)["']/i);
    if (ogImg && ogImg[1]) {
      items.push({
        id: 'generic_cover',
        label: '作品封面图',
        kind: 'image',
        fileName: `${FormatUtils.sanitizeFileName(title)}_cover.jpg`,
        url: ogImg[1],
        size: -1,
        referer: url,
        userAgent: HttpClient.DEFAULT_UA
      });
    }
    if (items.length === 0) {
      throw new Error(`未能从${getVideoPlatformName(platform)}页面提取免登录媒体直链（页面可能要求登录或人机验证）`);
    }
    return {
      platform: platform,
      platformName: getVideoPlatformName(platform),
      title: title,
      author: '',
      coverUrl: ogImg && ogImg[1] ? ogImg[1] : '',
      sourceUrl: url,
      items: items
    };
  }
}
