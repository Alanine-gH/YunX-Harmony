import { ParsedShare, SharePlatform } from '../../model/ShareModels';

export class ShareLinkParser {
  private static readonly URL_RE = /https?:\/\/[^\s]+/i;
  private static readonly QUARK_RE = /pan\.quark\.cn\/s\/([A-Za-z0-9]+)/i;
  private static readonly UC_RE = /drive\.uc\.cn\/s\/([A-Za-z0-9]+)/i;
  private static readonly XUNLEI_RE = /pan\.xunlei\.com\/s\/([A-Za-z0-9_-]+)/i;
  private static readonly BAIDU_RE = /(?:pan|yun)\.baidu\.com\/s\/(1[A-Za-z0-9_-]+)/i;
  private static readonly C139_RE = /(?:cai)?yun\.139\.com\/(?:shareweb\/.*?)?w\/i\/([A-Za-z0-9_-]+)/i;
  private static readonly PAN123_RE = /123(?:865|684|912|pan)\.(?:com|cn)\/s\/([A-Za-z0-9]+-[A-Za-z0-9]+)/i;
  private static readonly PAN123_SUB_RE = /share\.123pan\.cn\/123pan\/([A-Za-z0-9-]+)/i;
  private static readonly PAN123_SRR_RE = /api\/srr\?sk=([A-Za-z0-9-]+)/i;
  private static readonly PAN115_RE = /(?:115(?:cdn|rc)?|anxia)\.com\/s\/(sw[A-Za-z0-9]+)/i;
  private static readonly PAN115_CMD_RE = /(?:115(?:cdn|rc)?|anxia)\.com\/(sw[A-Za-z0-9]{8,})-([A-Za-z0-9]{4,8})/i;
  private static readonly GUANGYA_RE = /guangyapan\.com\/s\/([A-Za-z0-9_-]+)/i;
  private static readonly ILANZOU_RE = /(?:^|[/.])ilanzou\.(?:com|net|org|cn)\/s\/([A-Za-z0-9_-]+)/i;
  private static readonly LANZOU_RE = /(?:^|[/.])(?:lanzou[a-z0-9-]*|lan[zs]o[ux]|lanzn)\.(?:com|net|org|cn)\/([A-Za-z0-9]+)/i;
  private static readonly ALIPAN_RE = /(?:^|[/.])(?:alipan|aliyundrive)\.com\/s\/([A-Za-z0-9_-]+)/i;
  private static readonly ALIPAN_FOLDER_RE = /(?:alipan|aliyundrive)\.com\/s\/[A-Za-z0-9_-]+\/folder\/([A-Za-z0-9_-]+)/i;
  private static readonly GITHUB_RE = /(?:^|[/.])github\.com\/([A-Za-z0-9_.-]+)(?:\/([A-Za-z0-9_.-]+))?/i;

  private static readonly PWD_URL_RE = /[?&]pwd=([A-Za-z0-9]+)/i;
  private static readonly PWD_115_URL_RE = /[?&]password=([A-Za-z0-9]+)/i;
  private static readonly PWD_MULTI_URL_RE = /[?&](?:pwd|pass|passcode|password|share_pwd)=([A-Za-z0-9]+)/i;
  private static readonly PWD_TEXT_RE = /(?:提取码|访问码|密码)[：:]\s*([A-Za-z0-9]{4,8})/;
  private static readonly PWD_ALIPAN_TEXT_RE = /(?:提取码|访问码|密码)[：:\s]+([A-Za-z0-9]{4,8})/;

  static extractUrl(text: string): string {
    const stitched = text.replace(/(https?:\/\/[^\s]*[-_/?&=])\s*[\r\n]+\s*([A-Za-z0-9_\-/?&=%.]+)/g, '$1$2');
    const m = stitched.trim().match(ShareLinkParser.URL_RE);
    if (!m) {
      return '';
    }
    return m[0].replace(/[。，,;；)\]}"']+$/, '');
  }

  static extractAlipanFolderId(url: string): string {
    const m = url.match(ShareLinkParser.ALIPAN_FOLDER_RE);
    return m && m[1] ? m[1] : '';
  }

  static parse(text: string): ParsedShare | null {
    const url = ShareLinkParser.extractUrl(text);
    if (url.length === 0) {
      return null;
    }
    const stdPwd = (): string => {
      const u = url.match(ShareLinkParser.PWD_URL_RE);
      if (u && u[1]) {
        return u[1];
      }
      const t = text.match(ShareLinkParser.PWD_TEXT_RE);
      return t && t[1] ? t[1] : '';
    };

    let m = url.match(ShareLinkParser.QUARK_RE);
    if (m && m[1]) {
      return new ParsedShare(m[1], stdPwd(), SharePlatform.QUARK, url);
    }
    m = url.match(ShareLinkParser.UC_RE);
    if (m && m[1]) {
      return new ParsedShare(m[1], stdPwd(), SharePlatform.UC, url);
    }
    m = url.match(ShareLinkParser.XUNLEI_RE);
    if (m && m[1]) {
      return new ParsedShare(m[1], stdPwd(), SharePlatform.XUNLEI, url);
    }
    m = url.match(ShareLinkParser.BAIDU_RE);
    if (m && m[1]) {
      const surl = m[1].startsWith('1') ? m[1].slice(1) : m[1];
      return new ParsedShare(surl, stdPwd(), SharePlatform.BAIDU, url);
    }
    m = url.match(ShareLinkParser.C139_RE);
    if (m && m[1]) {
      return new ParsedShare(m[1], stdPwd(), SharePlatform.C139, url);
    }
    m = url.match(ShareLinkParser.PAN123_RE) ?? url.match(ShareLinkParser.PAN123_SUB_RE) ?? url.match(ShareLinkParser.PAN123_SRR_RE);
    if (m && m[1]) {
      return new ParsedShare(m[1], stdPwd(), SharePlatform.PAN123, url);
    }
    m = url.match(ShareLinkParser.PAN115_RE);
    if (m && m[1]) {
      const u115 = url.match(ShareLinkParser.PWD_115_URL_RE);
      const t115 = text.match(ShareLinkParser.PWD_TEXT_RE);
      const pwd = (u115 && u115[1]) ? u115[1] : ((t115 && t115[1]) ? t115[1] : '');
      return new ParsedShare(m[1], pwd, SharePlatform.PAN115, url);
    }
    m = url.match(ShareLinkParser.PAN115_CMD_RE);
    if (m && m[1] && m[2]) {
      return new ParsedShare(m[1], m[2], SharePlatform.PAN115, url);
    }
    m = url.match(ShareLinkParser.GUANGYA_RE);
    if (m && m[1]) {
      return new ParsedShare(m[1], stdPwd(), SharePlatform.GUANGYA, url);
    }
    m = url.match(ShareLinkParser.ILANZOU_RE);
    if (m && m[1]) {
      const um = url.match(ShareLinkParser.PWD_MULTI_URL_RE);
      const tm = text.match(ShareLinkParser.PWD_TEXT_RE);
      const pwd = (um && um[1]) ? um[1] : ((tm && tm[1]) ? tm[1] : '');
      return new ParsedShare(m[1], pwd, SharePlatform.ILANZOU, url);
    }
    m = url.match(ShareLinkParser.LANZOU_RE);
    if (m && m[1]) {
      const um = url.match(ShareLinkParser.PWD_MULTI_URL_RE);
      const tm = text.match(ShareLinkParser.PWD_TEXT_RE);
      const pwd = (um && um[1]) ? um[1] : ((tm && tm[1]) ? tm[1] : '');
      return new ParsedShare(m[1], pwd, SharePlatform.LANZOU, url);
    }
    m = url.match(ShareLinkParser.ALIPAN_RE);
    if (m && m[1]) {
      const um = url.match(ShareLinkParser.PWD_MULTI_URL_RE);
      const tm = text.match(ShareLinkParser.PWD_ALIPAN_TEXT_RE);
      const pwd = (um && um[1]) ? um[1] : ((tm && tm[1]) ? tm[1] : '');
      const folderId = ShareLinkParser.extractAlipanFolderId(url);
      return new ParsedShare(m[1], pwd, SharePlatform.ALIPAN, url, folderId);
    }
    m = url.match(ShareLinkParser.GITHUB_RE);
    if (m && m[1]) {
      const id = m[2] ? `${m[1]}/${m[2].replace(/\.git$/i, '')}` : m[1];
      return new ParsedShare(id, '', SharePlatform.GITHUB, url);
    }
    return null;
  }
}
