import { InputTarget, VideoPlatform } from '../../model/ShareModels';
import { ShareLinkParser } from './ShareLinkParser';

export interface VideoMatch {
  platform: VideoPlatform;
  url: string;
}

export class LinkInputRouter {
  private static readonly MAGNET_RE = /^magnet:\?xt=urn:/i;
  private static readonly ED2K_RE = /^ed2k:\/\//i;
  private static readonly VIDEO_RULES: Array<[VideoPlatform, RegExp]> = [
    [VideoPlatform.BILIBILI, /(?:b23\.tv|bili2233\.cn|bilibili\.com\/.*?video\/(?:BV|av))/i],
    [VideoPlatform.DOUYIN, /(?:v\.douyin\.com|iesdouyin\.com|douyin\.com\/(?:video|note|slides|.*modal_id=))/i],
    [VideoPlatform.XHS, /(?:xhslink\.(?:com|cn)|xiaohongshu\.com\/(?:explore|discovery))/i],
    [VideoPlatform.KUAISHOU, /(?:v\.kuaishou\.com|kuaishou\.com\/(?:short-video|fw\/|f\/)|chenzhongtech\.com)/i],
    [VideoPlatform.WEIBO, /(?:weibo\.com\/tv\/show|video\.weibo\.com|weibo\.cn\/(?:status|detail)|weibo\.com\/\d+\/[A-Za-z0-9]{6,})/i],
    [VideoPlatform.ACFUN, /acfun\.cn\/.*(?:ac=|\/ac)\d+/i],
    [VideoPlatform.PIXIV, /pixiv\.net\/(?:[a-z]{2}\/)?artworks\/\d+/i]
  ];

  static isP2PLink(text: string): boolean {
    const trimmed = text.trim();
    return LinkInputRouter.MAGNET_RE.test(trimmed) || LinkInputRouter.ED2K_RE.test(trimmed) || trimmed.toLowerCase().endsWith('.torrent');
  }

  static matchVideo(text: string): VideoMatch | null {
    const url = ShareLinkParser.extractUrl(text);
    if (url.length === 0) {
      return null;
    }
    for (let i = 0; i < LinkInputRouter.VIDEO_RULES.length; i++) {
      const pair = LinkInputRouter.VIDEO_RULES[i];
      if (pair[1].test(url)) {
        return { platform: pair[0], url: url };
      }
    }
    return null;
  }

  static targetOf(text: string): InputTarget {
    if (LinkInputRouter.isP2PLink(text)) {
      return InputTarget.P2P;
    }
    if (ShareLinkParser.parse(text) !== null) {
      return InputTarget.RESOLVE;
    }
    if (LinkInputRouter.matchVideo(text) !== null) {
      return InputTarget.VIDEO;
    }
    const url = ShareLinkParser.extractUrl(text);
    if (url.length > 0) {
      return InputTarget.DIRECT;
    }
    return InputTarget.RESOLVE;
  }
}
