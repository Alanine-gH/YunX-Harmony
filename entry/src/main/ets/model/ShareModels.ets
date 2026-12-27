export enum SharePlatform {
  QUARK = 'quark',
  UC = 'uc',
  ALIPAN = 'alipan',
  BAIDU = 'baidu',
  XUNLEI = 'xunlei',
  C139 = 'c139',
  PAN123 = 'pan123',
  PAN115 = 'pan115',
  GUANGYA = 'guangya',
  ILANZOU = 'ilanzou',
  LANZOU = 'lanzou',
  GITHUB = 'github',
  DIRECT = 'direct'
}

export enum VideoPlatform {
  BILIBILI = 'bilibili',
  DOUYIN = 'douyin',
  XHS = 'xhs',
  KUAISHOU = 'kuaishou',
  WEIBO = 'weibo',
  ACFUN = 'acfun',
  PIXIV = 'pixiv'
}

export enum InputTarget {
  RESOLVE = 'resolve',
  VIDEO = 'video',
  P2P = 'p2p',
  DIRECT = 'direct'
}

export enum ShareExpire {
  UNKNOWN = 0,
  FOREVER = 1,
  ONE_DAY = 2,
  SEVEN_DAYS = 3,
  THIRTY_DAYS = 4
}

export class ShareExpireHelper {
  static daysOrNull(code: ShareExpire): number | null {
    if (code === ShareExpire.FOREVER) {
      return null;
    }
    if (code === ShareExpire.ONE_DAY) {
      return 1;
    }
    if (code === ShareExpire.SEVEN_DAYS) {
      return 7;
    }
    if (code === ShareExpire.THIRTY_DAYS) {
      return 30;
    }
    throw new Error(`Unsupported ShareExpire code: ${code}`);
  }

  static labelOf(code: ShareExpire): string {
    if (code === ShareExpire.FOREVER) {
      return '永久有效';
    }
    if (code === ShareExpire.ONE_DAY) {
      return '1 天';
    }
    if (code === ShareExpire.SEVEN_DAYS) {
      return '7 天';
    }
    if (code === ShareExpire.THIRTY_DAYS) {
      return '30 天';
    }
    return '未知';
  }
}

export interface PlatformMeta {
  platform: SharePlatform;
  name: string;
  shortLabel: string;
  accentHex: string;
  logoMedia: string;
  loginUrl: string;
  credentialHint: string;
  supportsPersonalDrive: boolean;
  supportsSave: boolean;
  supportsGuestDownload: boolean;
}

export const CLOUD_PLATFORMS: PlatformMeta[] = [
  {
    platform: SharePlatform.ALIPAN,
    name: '阿里云盘',
    shortLabel: '阿',
    accentHex: '#6366F1',
    logoMedia: '',
    loginUrl: 'https://www.alipan.com/sign/in',
    credentialHint: '支持网页登录自动捕获，或粘贴 refresh_token / access_token / localStorage.token JSON',
    supportsPersonalDrive: true,
    supportsSave: true,
    supportsGuestDownload: false
  },
  {
    platform: SharePlatform.QUARK,
    name: '夸克网盘',
    shortLabel: '夸',
    accentHex: '#2563EB',
    logoMedia: 'logo_quark',
    loginUrl: 'https://pan.quark.cn/',
    credentialHint: '支持网页登录抓 Cookie，或粘贴浏览器 pan.quark.cn 请求头中的完整 Cookie',
    supportsPersonalDrive: true,
    supportsSave: true,
    supportsGuestDownload: true
  },
  {
    platform: SharePlatform.UC,
    name: 'UC网盘',
    shortLabel: 'UC',
    accentHex: '#EA580C',
    logoMedia: 'logo_uc',
    loginUrl: 'https://drive.uc.cn/',
    credentialHint: '支持网页登录抓 Cookie，或粘贴 drive.uc.cn 的完整 Cookie',
    supportsPersonalDrive: true,
    supportsSave: true,
    supportsGuestDownload: true
  },
  {
    platform: SharePlatform.BAIDU,
    name: '百度网盘',
    shortLabel: '度',
    accentHex: '#0284C7',
    logoMedia: 'logo_baidu',
    loginUrl: 'https://wappass.baidu.com/passport/?login&tpl=netdisk&u=https%3A%2F%2Fpan.baidu.com%2Fwap%2Fhome',
    credentialHint: '粘贴包含 BDUSS 与 STOKEN 的 pan.baidu.com Cookie',
    supportsPersonalDrive: true,
    supportsSave: true,
    supportsGuestDownload: false
  },
  {
    platform: SharePlatform.PAN123,
    name: '123云盘',
    shortLabel: '123',
    accentHex: '#0D9488',
    logoMedia: 'logo_123pan',
    loginUrl: 'https://www.123pan.com/login',
    credentialHint: '支持账密直登、网页登录提取 authorToken，或粘贴 Bearer Token',
    supportsPersonalDrive: true,
    supportsSave: true,
    supportsGuestDownload: true
  },
  {
    platform: SharePlatform.XUNLEI,
    name: '迅雷网盘',
    shortLabel: '迅',
    accentHex: '#1D4ED8',
    logoMedia: 'logo_xunlei',
    loginUrl: 'https://pan.xunlei.com/',
    credentialHint: '支持网页登录抓凭据，或粘贴迅雷 access_token / 网页凭据 JSON',
    supportsPersonalDrive: true,
    supportsSave: true,
    supportsGuestDownload: false
  },
  {
    platform: SharePlatform.C139,
    name: '139网盘',
    shortLabel: '139',
    accentHex: '#0891B2',
    logoMedia: 'logo_c139',
    loginUrl: 'https://yun.139.com/m/#/login',
    credentialHint: '粘贴中国移动云盘 yun.139.com Cookie 或 Authorization Basic 凭据',
    supportsPersonalDrive: true,
    supportsSave: true,
    supportsGuestDownload: false
  },
  {
    platform: SharePlatform.PAN115,
    name: '115网盘',
    shortLabel: '115',
    accentHex: '#4F46E5',
    logoMedia: 'logo_pan115',
    loginUrl: 'https://m.115.com/',
    credentialHint: '支持网页登录抓 Cookie，或粘贴含 UID / CID / SEID 的 115 Cookie',
    supportsPersonalDrive: true,
    supportsSave: true,
    supportsGuestDownload: false
  },
  {
    platform: SharePlatform.GUANGYA,
    name: '光鸭云盘',
    shortLabel: '光',
    accentHex: '#D97706',
    logoMedia: 'logo_guangya',
    loginUrl: 'https://www.guangyapan.com/',
    credentialHint: '粘贴光鸭云盘 access_token',
    supportsPersonalDrive: true,
    supportsSave: true,
    supportsGuestDownload: true
  },
  {
    platform: SharePlatform.LANZOU,
    name: '蓝奏云',
    shortLabel: '蓝',
    accentHex: '#059669',
    logoMedia: 'logo_lanzou',
    loginUrl: 'https://pc.woozooo.com/',
    credentialHint: '分享免登录解析直下；登录需粘贴 woozooo.com Cookie（含 phpdisk_info）',
    supportsPersonalDrive: false,
    supportsSave: false,
    supportsGuestDownload: true
  },
  {
    platform: SharePlatform.ILANZOU,
    name: '蓝奏云优享版',
    shortLabel: '优',
    accentHex: '#10B981',
    logoMedia: 'logo_ilanzou',
    loginUrl: 'https://www.ilanzou.com/',
    credentialHint: '分享免登录解析直下；登录可粘贴蓝奏云优享版 appToken',
    supportsPersonalDrive: true,
    supportsSave: false,
    supportsGuestDownload: true
  },
  {
    platform: SharePlatform.GITHUB,
    name: 'GitHub',
    shortLabel: 'GH',
    accentHex: '#374151',
    logoMedia: 'logo_github',
    loginUrl: 'https://github.com/settings/tokens',
    credentialHint: '可选配置 Personal Access Token 提高 API 限额（60 -> 5000 次/小时）',
    supportsPersonalDrive: false,
    supportsSave: false,
    supportsGuestDownload: true
  }
];

export function getPlatformMeta(platform: SharePlatform): PlatformMeta {
  for (let i = 0; i < CLOUD_PLATFORMS.length; i++) {
    if (CLOUD_PLATFORMS[i].platform === platform) {
      return CLOUD_PLATFORMS[i];
    }
  }
  return CLOUD_PLATFORMS[0];
}

export function getPlatformName(platform: SharePlatform): string {
  if (platform === SharePlatform.DIRECT) {
    return '直链下载';
  }
  return getPlatformMeta(platform).name;
}

export class ParsedShare {
  shareId: string;
  pwd: string;
  platform: SharePlatform;
  rawUrl: string;
  folderId: string;

  constructor(
    shareId: string,
    pwd: string,
    platform: SharePlatform,
    rawUrl: string = '',
    folderId: string = ''
  ) {
    this.shareId = shareId;
    this.pwd = pwd;
    this.platform = platform;
    this.rawUrl = rawUrl;
    this.folderId = folderId;
  }
}

export class ShareSession {
  platform: SharePlatform;
  shareId: string;
  stoken: string;
  title: string;
  rawUrl: string;
  pwd: string;
  rootDirFid: string;
  extra: string;

  constructor(
    platform: SharePlatform,
    shareId: string,
    stoken: string,
    title: string,
    rawUrl: string = '',
    pwd: string = '',
    rootDirFid: string = '0',
    extra: string = ''
  ) {
    this.platform = platform;
    this.shareId = shareId;
    this.stoken = stoken;
    this.title = title;
    this.rawUrl = rawUrl;
    this.pwd = pwd;
    this.rootDirFid = rootDirFid;
    this.extra = extra;
  }
}

export class ShareFile {
  fid: string;
  fname: string;
  fsize: number;
  isdir: boolean;
  pdirFid: string;
  fidToken: string;
  modifyTime: string;
  sourceFid: string;
  downloadUrl: string;

  constructor(
    fid: string,
    fname: string,
    fsize: number,
    isdir: boolean,
    pdirFid: string = '',
    fidToken: string = '',
    modifyTime: string = '',
    sourceFid: string = '',
    downloadUrl: string = ''
  ) {
    this.fid = fid;
    this.fname = fname;
    this.fsize = fsize;
    this.isdir = isdir;
    this.pdirFid = pdirFid;
    this.fidToken = fidToken;
    this.modifyTime = modifyTime;
    this.sourceFid = sourceFid;
    this.downloadUrl = downloadUrl;
  }
}

export class DownloadLink {
  fid: string;
  filename: string;
  downloadUrl: string;
  size: number;
  headers: Map<string, string>;
  referer: string;
  cleanupDirFid: string;
  cleanupDriveId: string;

  constructor(
    fid: string,
    filename: string,
    downloadUrl: string,
    size: number = -1,
    headers: Map<string, string> = new Map<string, string>(),
    referer: string = '',
    cleanupDirFid: string = '',
    cleanupDriveId: string = ''
  ) {
    this.fid = fid;
    this.filename = filename;
    this.downloadUrl = downloadUrl;
    this.size = size;
    this.headers = headers;
    this.referer = referer;
    this.cleanupDirFid = cleanupDirFid;
    this.cleanupDriveId = cleanupDriveId;
  }
}

export class QuotaInfo {
  used: number;
  total: number;

  constructor(used: number, total: number) {
    this.used = used;
    this.total = total;
  }
}

export class ShareInfo {
  shareUrl: string;
  passcode: string;
  shareId: string;
  title: string;
  expiredType: ShareExpire;

  constructor(
    shareUrl: string,
    passcode: string,
    shareId: string,
    title: string,
    expiredType: ShareExpire
  ) {
    this.shareUrl = shareUrl;
    this.passcode = passcode;
    this.shareId = shareId;
    this.title = title;
    this.expiredType = expiredType;
  }
}

export interface AccountRecord {
  id: string;
  platform: SharePlatform;
  userId: string;
  nickname: string;
  credential: string;
  refreshToken: string;
  defaultDriveId: string;
  resourceDriveId: string;
  deviceId: string;
  isPrimary: boolean;
  remark: string;
  updatedAt: number;
}

export interface BookmarkItem {
  id: string;
  title: string;
  url: string;
  pwd: string;
  platform: SharePlatform;
  category: string;
  createdAt: number;
}

export interface LinkHistoryItem {
  id: string;
  title: string;
  url: string;
  pwd: string;
  platform: SharePlatform;
  visitedAt: number;
}

export enum DownloadStatus {
  PENDING = 'pending',
  DOWNLOADING = 'downloading',
  PAUSED = 'paused',
  COMPLETED = 'completed',
  FAILED = 'failed'
}

export interface DownloadChunkState {
  index: number;
  start: number;
  end: number;
  downloaded: number;
}

export interface DownloadTaskRecord {
  id: string;
  fileName: string;
  url: string;
  headersJson: string;
  platform: SharePlatform;
  shareUrl: string;
  savePath: string;
  totalSize: number;
  downloadedSize: number;
  speedBytesPerSec: number;
  status: DownloadStatus;
  errorMessage: string;
  threads: number;
  chunks: DownloadChunkState[];
  cleanupDirFid: string;
  cleanupDriveId: string;
  createdAt: number;
  completedAt: number;
}

export type BaiduDownloadMode = 'cdn' | 'p2p';
export type ProxyMode = 'direct' | 'system' | 'http';
export type AppLanguageMode = 'system' | 'zh-CN' | 'en-US';

export interface AppSettings {
  // Appearance & Layout (Android CYQawa/YunX + Desktop)
  themeMode: 'system' | 'light' | 'dark';
  themeSeedHex: string;
  appLanguage: AppLanguageMode;
  reduceMotion: boolean;
  fileNameMultiLine: boolean;
  cloudThumbnails: boolean;
  hideUnloggedDrives: boolean;
  driveOrder: string[];
  videoImageInfiniteScroll: boolean;
  // Download Engine & Strategy
  defaultThreads: number;
  platformThreads: Record<string, number>;
  maxConcurrentTasks: number;
  downloadSpeedLimitKbps: number;
  downloadRetryCount: number;
  keepDownloadWhenLocked: boolean;
  notificationShowSpeed: boolean;
  quarkNoSaveDownload: boolean;
  alipanPreferResourceDrive: boolean;
  baiduDownloadMode: BaiduDownloadMode;
  baiduP2pWorkers: number;
  baiduP2pSlowSeconds: number;
  baiduP2pSlowKbps: number;
  baiduP2pMinRemainKb: number;
  multiAccountDownload: boolean;
  multiSourceDownload: boolean;
  batchDownloadFolderEnabled: boolean;
  mediaNamingDetailed: boolean;
  // General, Network & Update
  clipboardAutoDetect: boolean;
  githubMirror: string;
  acceptPrereleaseUpdate: boolean;
  proxyMode: ProxyMode;
  proxyHost: string;
  proxyPort: number;
  ignoreSslCert: boolean;
  // Link Open & Diagnostics
  linkOpenMap: Record<string, boolean>;
  diagnosticMode: boolean;
  downloadDebug: boolean;
  fullFileSha256: boolean;
  // HarmonyOS Native Capabilities
  harmonyLiveNotification: boolean;
  harmonyContinuationEnabled: boolean;
  biometricLockEnabled: boolean;
  hapticsEnabled: boolean;
}

export function createDefaultLinkOpenMap(): Record<string, boolean> {
  const m: Record<string, boolean> = {};
  m['alipan'] = true;
  m['quark'] = true;
  m['uc'] = true;
  m['baidu'] = true;
  m['pan123'] = true;
  m['xunlei'] = true;
  m['c139'] = true;
  m['pan115'] = true;
  m['guangya'] = true;
  m['lanzou'] = true;
  m['ilanzou'] = true;
  m['github'] = true;
  m['video'] = true;
  return m;
}

export function createDefaultSettings(): AppSettings {
  const pThreads: Record<string, number> = {};
  pThreads['xunlei'] = 8;
  return {
    themeMode: 'system',
    themeSeedHex: '#2563EB',
    appLanguage: 'system',
    reduceMotion: false,
    fileNameMultiLine: false,
    cloudThumbnails: true,
    hideUnloggedDrives: false,
    driveOrder: [],
    videoImageInfiniteScroll: true,
    defaultThreads: 8,
    platformThreads: pThreads,
    maxConcurrentTasks: 3,
    downloadSpeedLimitKbps: 0,
    downloadRetryCount: 3,
    keepDownloadWhenLocked: true,
    notificationShowSpeed: true,
    quarkNoSaveDownload: true,
    alipanPreferResourceDrive: true,
    baiduDownloadMode: 'cdn',
    baiduP2pWorkers: 8,
    baiduP2pSlowSeconds: 6,
    baiduP2pSlowKbps: 128,
    baiduP2pMinRemainKb: 256,
    multiAccountDownload: false,
    multiSourceDownload: false,
    batchDownloadFolderEnabled: true,
    mediaNamingDetailed: false,
    clipboardAutoDetect: true,
    githubMirror: 'https://ghfast.top/',
    acceptPrereleaseUpdate: false,
    proxyMode: 'direct',
    proxyHost: '127.0.0.1',
    proxyPort: 7890,
    ignoreSslCert: false,
    linkOpenMap: createDefaultLinkOpenMap(),
    diagnosticMode: false,
    downloadDebug: false,
    fullFileSha256: false,
    harmonyLiveNotification: true,
    harmonyContinuationEnabled: true,
    biometricLockEnabled: false,
    hapticsEnabled: true
  };
}
