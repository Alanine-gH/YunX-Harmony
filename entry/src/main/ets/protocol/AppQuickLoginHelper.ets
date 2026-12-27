import { bundleManager, common } from '@kit.AbilityKit';
import { SharePlatform } from '../model/ShareModels';

export interface PlatformAppSpec {
  platform: SharePlatform;
  appName: string;
  probeSchemes: string[];
  launchUri: string;
  guideText: string;
}

export interface InstalledAppStatus {
  platform: SharePlatform;
  installed: boolean;
  appName: string;
  matchedScheme: string;
  launchUri: string;
  guideText: string;
}

export interface ParsedAuthCallback {
  platform: SharePlatform;
  credential: string;
}

const APP_SPECS: PlatformAppSpec[] = [
  {
    platform: SharePlatform.ALIPAN,
    appName: '阿里云盘',
    probeSchemes: ['smartdrive://', 'alipansdk://', 'aliyundrive://'],
    launchUri: 'smartdrive://',
    guideText: '在网页中点击「App 快捷登录」可直拉阿里云盘一键授权，或跳转 App 完成确认后返回自动捕获登录态'
  },
  {
    platform: SharePlatform.QUARK,
    appName: '夸克',
    probeSchemes: ['quark://'],
    launchUri: 'quark://',
    guideText: '检测到手机已安装夸克 App，支持跳转 App 快捷授权或网页一键拉起夸克完成登录'
  },
  {
    platform: SharePlatform.UC,
    appName: 'UC浏览器',
    probeSchemes: ['ucbrowser://'],
    launchUri: 'ucbrowser://',
    guideText: '检测到手机已安装 UC App，可直接跳转完成快捷登录授权'
  },
  {
    platform: SharePlatform.BAIDU,
    appName: '百度网盘',
    probeSchemes: ['baiduyun://'],
    launchUri: 'baiduyun://',
    guideText: '检测到手机已安装百度网盘 App，网页内点击「App 一键登录」将自动拉起百度网盘授权并回传 Cookie'
  },
  {
    platform: SharePlatform.PAN123,
    appName: '123云盘',
    probeSchemes: ['pan123://'],
    launchUri: 'pan123://',
    guideText: '检测到手机已安装 123 云盘 App，可跳转 App 快捷登录或使用内置「账密」模式一键直登'
  },
  {
    platform: SharePlatform.XUNLEI,
    appName: '迅雷',
    probeSchemes: ['xunlei://', 'thunder://'],
    launchUri: 'xunlei://',
    guideText: '检测到手机已安装迅雷 App，可跳转 App 快捷授权并返回自动识别登录凭据'
  },
  {
    platform: SharePlatform.C139,
    appName: '中国移动云盘',
    probeSchemes: ['mcloud://'],
    launchUri: 'mcloud://',
    guideText: '检测到手机已安装中国移动云盘 App，支持跳转一键认证并返回捕获登录态'
  },
  {
    platform: SharePlatform.PAN115,
    appName: '115生活',
    probeSchemes: ['pan115://', 'udown115://'],
    launchUri: 'pan115://',
    guideText: '检测到手机已安装 115 App，网页内扫码或一键拉起 115 App 授权后可自动捕获 UID/CID/SEID Cookie'
  },
  {
    platform: SharePlatform.GUANGYA,
    appName: '光鸭云盘',
    probeSchemes: ['guangya://'],
    launchUri: 'guangya://',
    guideText: '检测到手机已安装光鸭云盘 App，支持跳转快捷登录后返回捕获 access_token'
  },
  {
    platform: SharePlatform.LANZOU,
    appName: '蓝奏云',
    probeSchemes: ['lanzou://'],
    launchUri: 'lanzou://',
    guideText: '蓝奏云分享支持免登录直下；检测到已安装客户端可直接跳转'
  },
  {
    platform: SharePlatform.ILANZOU,
    appName: '蓝奏云优享版',
    probeSchemes: ['lanzou://'],
    launchUri: 'lanzou://',
    guideText: '蓝奏云优享版分享支持免登录直下；检测到已安装客户端可直接跳转'
  }
];

export class AppQuickLoginHelper {
  static getSpec(platform: SharePlatform): PlatformAppSpec | null {
    for (let i = 0; i < APP_SPECS.length; i++) {
      if (APP_SPECS[i].platform === platform) {
        return APP_SPECS[i];
      }
    }
    return null;
  }

  static detectInstalledApp(platform: SharePlatform): InstalledAppStatus {
    const spec = AppQuickLoginHelper.getSpec(platform);
    if (spec === null) {
      return {
        platform: platform,
        installed: false,
        appName: '',
        matchedScheme: '',
        launchUri: '',
        guideText: ''
      };
    }
    for (let i = 0; i < spec.probeSchemes.length; i++) {
      const scheme = spec.probeSchemes[i];
      try {
        if (bundleManager.canOpenLink(scheme)) {
          return {
            platform: platform,
            installed: true,
            appName: spec.appName,
            matchedScheme: scheme,
            launchUri: scheme,
            guideText: spec.guideText
          };
        }
      } catch {
        // scheme not registered or unsupported in unit test host
      }
    }
    return {
      platform: platform,
      installed: false,
      appName: spec.appName,
      matchedScheme: '',
      launchUri: spec.launchUri,
      guideText: spec.guideText
    };
  }

  static detectAllInstalledApps(): Map<SharePlatform, InstalledAppStatus> {
    const map = new Map<SharePlatform, InstalledAppStatus>();
    for (let i = 0; i < APP_SPECS.length; i++) {
      const p = APP_SPECS[i].platform;
      map.set(p, AppQuickLoginHelper.detectInstalledApp(p));
    }
    return map;
  }

  static async launchApp(context: common.UIAbilityContext, targetUri: string): Promise<boolean> {
    if (targetUri.trim().length === 0) {
      return false;
    }
    try {
      await context.openLink(targetUri, { appLinkingOnly: false });
      return true;
    } catch {
      return false;
    }
  }

  static isExternalAppAuthScheme(url: string): boolean {
    const trimmed = url.trim().toLowerCase();
    if (trimmed.length === 0) {
      return false;
    }
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://') ||
      trimmed.startsWith('about:') || trimmed.startsWith('javascript:') ||
      trimmed.startsWith('data:') || trimmed.startsWith('blob:')) {
      return false;
    }
    return /^[a-z][a-z0-9+\-.]*:\/\//.test(trimmed);
  }

  static parseAuthCallbackUri(uri: string): ParsedAuthCallback | null {
    const trimmed = uri.trim();
    if (!trimmed.toLowerCase().startsWith('yunx://auth/callback')) {
      return null;
    }
    const qIdx = trimmed.indexOf('?');
    if (qIdx < 0) {
      return null;
    }
    const qs = trimmed.slice(qIdx + 1);
    const pairs = qs.split('&');
    let platformStr = '';
    let token = '';
    let cookie = '';
    for (let i = 0; i < pairs.length; i++) {
      const eq = pairs[i].indexOf('=');
      if (eq <= 0) {
        continue;
      }
      const k = decodeURIComponent(pairs[i].slice(0, eq)).trim().toLowerCase();
      const v = decodeURIComponent(pairs[i].slice(eq + 1)).trim();
      if (k === 'platform') {
        platformStr = v;
      } else if (k === 'token' || k === 'credential' || k === 'refresh_token' || k === 'access_token') {
        if (token.length === 0) {
          token = v;
        }
      } else if (k === 'cookie') {
        cookie = v;
      }
    }
    const cred = token.length > 0 ? token : cookie;
    if (platformStr.length === 0 || cred.length === 0) {
      return null;
    }
    const matched = AppQuickLoginHelper.platformFromString(platformStr);
    if (matched === null) {
      return null;
    }
    return { platform: matched, credential: cred };
  }

  static platformFromString(raw: string): SharePlatform | null {
    const s = raw.trim().toLowerCase();
    const all: SharePlatform[] = [
      SharePlatform.ALIPAN, SharePlatform.QUARK, SharePlatform.UC, SharePlatform.BAIDU,
      SharePlatform.PAN123, SharePlatform.XUNLEI, SharePlatform.C139, SharePlatform.PAN115,
      SharePlatform.GUANGYA, SharePlatform.LANZOU, SharePlatform.ILANZOU, SharePlatform.GITHUB
    ];
    for (let i = 0; i < all.length; i++) {
      if (all[i] === s) {
        return all[i];
      }
    }
    return null;
  }

  static looksLikeCredential(platform: SharePlatform, raw: string): boolean {
    const t = raw.trim();
    if (t.length < 12) {
      return false;
    }
    if (platform === SharePlatform.ALIPAN) {
      return (t.startsWith('{') && (t.includes('access_token') || t.includes('refresh_token'))) ||
        t.split('.').length === 3 || /^[A-Za-z0-9]{24,}$/.test(t);
    }
    if (platform === SharePlatform.BAIDU) {
      return t.includes('BDUSS=') || t.includes('STOKEN=');
    }
    if (platform === SharePlatform.PAN115) {
      return t.includes('UID=') && t.includes('CID=');
    }
    if (platform === SharePlatform.C139) {
      return t.includes('authorization=') || t.startsWith('Basic ');
    }
    if (platform === SharePlatform.QUARK || platform === SharePlatform.UC) {
      return t.includes('__pus=') || t.includes('__puus=') || t.includes(';');
    }
    if (platform === SharePlatform.PAN123 || platform === SharePlatform.GUANGYA || platform === SharePlatform.XUNLEI || platform === SharePlatform.ILANZOU) {
      return t.split('.').length === 3 || t.startsWith('{') || t.length >= 24;
    }
    return false;
  }
}
