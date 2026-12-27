import { describe, it, expect } from '@ohos/hypium';
import { BreakpointSystem } from '../main/ets/common/BreakpointSystem';
import { FormatUtils } from '../main/ets/common/FormatUtils';
import { CryptoUtils } from '../main/ets/common/CryptoUtils';
import { ShareLinkParser } from '../main/ets/protocol/parser/ShareLinkParser';
import { LinkInputRouter } from '../main/ets/protocol/parser/LinkInputRouter';
import { ALIPAN_SECP_APP_ID, AlipanDeviceSigner } from '../main/ets/protocol/alipan/AlipanDeviceSigner';
import { Pan123Api } from '../main/ets/protocol/pan123/Pan123Api';
import { LanzouApi } from '../main/ets/protocol/lanzou/LanzouApi';
import { C139Api } from '../main/ets/protocol/c139/C139Api';
import { platformRootDir } from '../main/ets/protocol/other/OtherDrivesApi';
import { VideoResolveApi, getVideoPlatformName } from '../main/ets/protocol/video/VideoResolveApi';
import { AppQuickLoginHelper } from '../main/ets/protocol/AppQuickLoginHelper';
import { StorageService } from '../main/ets/data/StorageService';
import { XunleiApi } from '../main/ets/protocol/xunlei/XunleiApi';
import { BaiduApi } from '../main/ets/protocol/baidu/BaiduApi';
import { InputTarget, ShareExpire, ShareExpireHelper, SharePlatform, VideoPlatform } from '../main/ets/model/ShareModels';

export default function localUnitTest(): void {
  describe('YunXHarmonyUnitSuite', () => {
    it('breakpointSystemMultiDevice', 0, () => {
      expect(BreakpointSystem.computeBreakpoint(360)).assertEqual('sm');
      expect(BreakpointSystem.computeBreakpoint(599)).assertEqual('sm');
      expect(BreakpointSystem.computeBreakpoint(600)).assertEqual('md');
      expect(BreakpointSystem.computeBreakpoint(839)).assertEqual('md');
      expect(BreakpointSystem.computeBreakpoint(840)).assertEqual('lg');
      expect(BreakpointSystem.getDriveGridColumns('sm')).assertEqual(1);
      expect(BreakpointSystem.getDriveGridColumns('md')).assertEqual(2);
      expect(BreakpointSystem.getDriveGridColumns('lg')).assertEqual(3);
      expect(BreakpointSystem.isWideLayout('sm')).assertFalse();
      expect(BreakpointSystem.isWideLayout('md')).assertTrue();
      expect(BreakpointSystem.isWideLayout('lg')).assertTrue();
    });

    it('formatUtilsBytesSpeedSanitize', 0, () => {
      expect(FormatUtils.formatBytes(512)).assertEqual('512 B');
      expect(FormatUtils.formatBytes(1024)).assertEqual('1.0 KB');
      expect(FormatUtils.formatBytes(1048576)).assertEqual('1.00 MB');
      expect(FormatUtils.formatBytes(1073741824)).assertEqual('1.00 GB');
      expect(FormatUtils.formatSpeed(2097152)).assertEqual('2.00 MB/s');
      expect(FormatUtils.formatEta(10485760, 1048576)).assertEqual('10 秒');
      expect(FormatUtils.sanitizeFileName('a/b:c*d?.zip')).assertEqual('a_b_c_d_.zip');
      expect(FormatUtils.maskAccountText('13812345678')).assertEqual('138****5678');
      const qs = FormatUtils.parseQueryParams('https://example.com/file?pwd=ab12&x-oss-additional-headers=referer');
      expect(qs.get('pwd')).assertEqual('ab12');
      expect(qs.get('x-oss-additional-headers')).assertEqual('referer');
    });

    it('cryptoUtilsSha256Md5Base64Utf8', 0, () => {
      expect(CryptoUtils.sha256Hex('abc')).assertEqual('ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
      expect(CryptoUtils.md5Hex('abc')).assertEqual('900150983cd24fb0d6963f7d28e17f72');
      const sample = '云析 HarmonyOS API 26';
      const b64 = CryptoUtils.base64Encode(CryptoUtils.utf8ToBytes(sample));
      expect(CryptoUtils.bytesToUtf8(CryptoUtils.base64Decode(b64))).assertEqual(sample);
    });

    it('shareLinkParserAllCloudDrivesAndBoundaries', 0, () => {
      const quark = ShareLinkParser.parse('https://pan.quark.cn/s/abc12345 提取码：9x8y');
      expect(quark !== null).assertTrue();
      expect(quark!.platform).assertEqual(SharePlatform.QUARK);
      expect(quark!.shareId).assertEqual('abc12345');
      expect(quark!.pwd).assertEqual('9x8y');

      const uc = ShareLinkParser.parse('https://drive.uc.cn/s/uc998877?pwd=1234');
      expect(uc!.platform).assertEqual(SharePlatform.UC);
      expect(uc!.pwd).assertEqual('1234');

      const alipan = ShareLinkParser.parse('阿里云盘 https://www.alipan.com/s/AbCdEf123/folder/fld999 提取码 ab12');
      expect(alipan!.platform).assertEqual(SharePlatform.ALIPAN);
      expect(alipan!.shareId).assertEqual('AbCdEf123');
      expect(alipan!.folderId).assertEqual('fld999');
      expect(alipan!.pwd).assertEqual('ab12');

      const aliLegacy = ShareLinkParser.parse('https://www.aliyundrive.com/s/OldShare01?password=z9x8');
      expect(aliLegacy!.platform).assertEqual(SharePlatform.ALIPAN);
      expect(aliLegacy!.pwd).assertEqual('z9x8');

      // Spoofed domain must NOT match Alipan
      const spoofed = ShareLinkParser.parse('https://evilalipan.com/s/fake123');
      expect(spoofed === null).assertTrue();

      const baidu = ShareLinkParser.parse('https://pan.baidu.com/s/1XyZ_987?pwd=bd88');
      expect(baidu!.platform).assertEqual(SharePlatform.BAIDU);
      expect(baidu!.shareId).assertEqual('XyZ_987');
      expect(baidu!.pwd).assertEqual('bd88');

      const pan123 = ShareLinkParser.parse('https://www.123865.com/s/2785Vv-T4Ded 提取码: 6688');
      expect(pan123!.platform).assertEqual(SharePlatform.PAN123);
      expect(pan123!.shareId).assertEqual('2785Vv-T4Ded');
      expect(pan123!.pwd).assertEqual('6688');

      const p115 = ShareLinkParser.parse('https://115cdn.com/sws8lxs36jf-n307/');
      expect(p115!.platform).assertEqual(SharePlatform.PAN115);
      expect(p115!.shareId).assertEqual('sws8lxs36jf');
      expect(p115!.pwd).assertEqual('n307');

      const ilanzou = ShareLinkParser.parse('https://www.ilanzou.com/s/ilz8899');
      expect(ilanzou!.platform).assertEqual(SharePlatform.ILANZOU);
      const lanzou = ShareLinkParser.parse('https://wwp.lanzoum.com/iAbCd123?pwd=abcd');
      expect(lanzou!.platform).assertEqual(SharePlatform.LANZOU);

      const gh = ShareLinkParser.parse('https://github.com/Alanine-gH/YunX-Harmony');
      expect(gh!.platform).assertEqual(SharePlatform.GITHUB);
      expect(gh!.shareId).assertEqual('Alanine-gH/YunX-Harmony');
    });

    it('linkInputRouterDistinguishesTargets', 0, () => {
      expect(LinkInputRouter.targetOf('magnet:?xt=urn:btih:abcdef123456')).assertEqual(InputTarget.P2P);
      expect(LinkInputRouter.targetOf('https://www.alipan.com/s/Abc123')).assertEqual(InputTarget.RESOLVE);
      expect(LinkInputRouter.targetOf('https://www.bilibili.com/video/BV1xx411c7mD')).assertEqual(InputTarget.VIDEO);
      expect(LinkInputRouter.matchVideo('https://v.douyin.com/iRNBho6/')!.platform).assertEqual(VideoPlatform.DOUYIN);
      expect(LinkInputRouter.targetOf('https://example.com/archive.zip')).assertEqual(InputTarget.DIRECT);
    });

    it('alipanDeviceSignerSecp256k1VerifiableLowerS', 0, () => {
      const s1 = AlipanDeviceSigner.buildSession('user_harmony_26', 0);
      const s2 = AlipanDeviceSigner.buildSession('user_harmony_26', 0);
      expect(s1.deviceId.length).assertEqual(64);
      expect(s1.deviceId).assertEqual(s2.deviceId);
      expect(s1.publicKeyHex.length).assertEqual(130);
      expect(s1.publicKeyHex.startsWith('04')).assertTrue();
      expect(s1.signatureHex.length).assertEqual(130);
      const msg = `${ALIPAN_SECP_APP_ID}:${s1.deviceId}:user_harmony_26:0`;
      const digestHex = CryptoUtils.sha256Hex(msg);
      expect(AlipanDeviceSigner.verifySignature(s1.publicKeyHex, digestHex, s1.signatureHex)).assertTrue();
      const sVal = BigInt(`0x${s1.signatureHex.slice(64, 128)}`);
      expect(sVal <= AlipanDeviceSigner.HALF_N).assertTrue();
    });

    it('pan123Crc32AndSignFormat', 0, () => {
      expect(Pan123Api.crc32Hex('123456789')).assertEqual('cbf43926');
      const sign = Pan123Api.makeSign('/b/api/file/list/new', 1700000000);
      expect(sign.authKey.length > 0).assertTrue();
      expect(sign.authValue.startsWith('1700000000-')).assertTrue();
    });

    it('shareExpireHelperMappings', 0, () => {
      expect(ShareExpireHelper.daysOrNull(ShareExpire.FOREVER) === null).assertTrue();
      expect(ShareExpireHelper.daysOrNull(ShareExpire.ONE_DAY)).assertEqual(1);
      expect(ShareExpireHelper.daysOrNull(ShareExpire.SEVEN_DAYS)).assertEqual(7);
      expect(ShareExpireHelper.daysOrNull(ShareExpire.THIRTY_DAYS)).assertEqual(30);
      expect(ShareExpireHelper.labelOf(ShareExpire.SEVEN_DAYS)).assertEqual('7 天');
    });

    it('lanzouHtmlIframeAndAjaxSignExtraction', 0, () => {
      expect(LanzouApi.originOf('https://wwp.lanzoup.com/iAbC123def')).assertEqual('https://wwp.lanzoup.com');
      const pageHtml = '<html><head><title>demo.zip - 蓝奏云</title></head><body><iframe class="ifr2" src="/fn?abc123_xyz"></iframe></body></html>';
      expect(LanzouApi.extractIframeSrc(pageHtml)).assertEqual('/fn?abc123_xyz');
      expect(LanzouApi.extractTitle(pageHtml, 'fallback')).assertEqual('demo.zip');
      const iframeHtml = "<script>var wp_sign = 'sig_999_abcdef123456'; var websign = 'ws1'; var websignkey = 'k1'; $.ajax({url:'/ajaxm.php?file=42',data:{'action':'downprocess','sign':wp_sign,'websign':websign,'websignkey':websignkey,'kd':1}});</script>";
      const sign = LanzouApi.extractAjaxSign(iframeHtml);
      expect(sign !== null).assertTrue();
      expect(sign!.ajaxPath).assertEqual('/ajaxm.php?file=42');
      expect(sign!.sign).assertEqual('sig_999_abcdef123456');
      expect(sign!.action).assertEqual('downprocess');
      expect(sign!.websign).assertEqual('ws1');
      expect(sign!.websignkey).assertEqual('k1');
      expect(sign!.kd).assertEqual('1');
    });

    it('c139SignAndAuthorizationExtraction', 0, () => {
      const auth = 'Basic ' + CryptoUtils.base64Encode(CryptoUtils.utf8ToBytes('pc:13800138000:tok123'));
      expect(C139Api.extractAuthorization(`foo=1; authorization=${auth}; bar=2`)).assertEqual(auth);
      expect(C139Api.accountFromAuthorization(auth)).assertEqual('13800138000');
      const sign = C139Api.calSign('{"parentFileId":"/"}', '2026-01-01 00:00:00', 'abcdef1234567890');
      expect(sign.length).assertEqual(32);
      expect(sign).assertEqual(sign.toUpperCase());
    });

    it('videoResolveIdAndDownloadLinkHelpers', 0, () => {
      expect(VideoResolveApi.extractBilibiliId('https://www.bilibili.com/video/BV1xx411c7mD/?p=1')).assertEqual('BV1xx411c7mD');
      expect(VideoResolveApi.extractBilibiliId('https://www.bilibili.com/video/av170001')).assertEqual('av170001');
      expect(VideoResolveApi.extractPixivArtworkId('https://www.pixiv.net/en/artworks/123456789')).assertEqual('123456789');
      expect(getVideoPlatformName(VideoPlatform.BILIBILI)).assertEqual('哔哩哔哩');
      expect(getVideoPlatformName(VideoPlatform.XHS)).assertEqual('小红书');
      const dl = VideoResolveApi.toDownloadLink({
        id: 'v1',
        label: '1080P',
        kind: 'video',
        fileName: 'a/b:c.mp4',
        url: 'https://cdn.example.com/v.mp4',
        size: 1024,
        referer: 'https://www.bilibili.com/',
        userAgent: 'TestUA'
      });
      expect(dl.filename).assertEqual('a_b_c.mp4');
      expect(dl.headers.get('Referer')).assertEqual('https://www.bilibili.com/');
    });

    it('platformRootDirMappingsForAllDrives', 0, () => {
      expect(platformRootDir(SharePlatform.ALIPAN)).assertEqual('root');
      expect(platformRootDir(SharePlatform.BAIDU)).assertEqual('/');
      expect(platformRootDir(SharePlatform.C139)).assertEqual('/');
      expect(platformRootDir(SharePlatform.GUANGYA)).assertEqual('');
      expect(platformRootDir(SharePlatform.XUNLEI)).assertEqual('');
      expect(platformRootDir(SharePlatform.QUARK)).assertEqual('0');
      expect(platformRootDir(SharePlatform.UC)).assertEqual('0');
      expect(platformRootDir(SharePlatform.PAN123)).assertEqual('0');
      expect(platformRootDir(SharePlatform.PAN115)).assertEqual('0');
      expect(platformRootDir(SharePlatform.ILANZOU)).assertEqual('0');
    });

    it('appQuickLoginSchemeAndCallbackParsing', 0, () => {
      expect(AppQuickLoginHelper.isExternalAppAuthScheme('smartdrive://oauth/login')).assertTrue();
      expect(AppQuickLoginHelper.isExternalAppAuthScheme('baiduyun://login')).assertTrue();
      expect(AppQuickLoginHelper.isExternalAppAuthScheme('https://pan.quark.cn/')).assertFalse();
      expect(AppQuickLoginHelper.isExternalAppAuthScheme('javascript:void(0)')).assertFalse();
      const cb = AppQuickLoginHelper.parseAuthCallbackUri('yunx://auth/callback?platform=alipan&token=eyJhbGciOiJIUzI1NiJ9.payload.sig');
      expect(cb !== null).assertTrue();
      expect(cb!.platform).assertEqual(SharePlatform.ALIPAN);
      expect(cb!.credential.startsWith('eyJ')).assertTrue();
      expect(AppQuickLoginHelper.parseAuthCallbackUri('https://example.com/?token=123') === null).assertTrue();
    });

    it('appQuickLoginCredentialDetection', 0, () => {
      expect(AppQuickLoginHelper.looksLikeCredential(SharePlatform.ALIPAN, '{"access_token":"abc","refresh_token":"def"}')).assertTrue();
      expect(AppQuickLoginHelper.looksLikeCredential(SharePlatform.BAIDU, 'BDUSS=xyz123456; STOKEN=abc')).assertTrue();
      expect(AppQuickLoginHelper.looksLikeCredential(SharePlatform.PAN115, 'UID=12345; CID=67890; SEID=abcd')).assertTrue();
      expect(AppQuickLoginHelper.looksLikeCredential(SharePlatform.C139, 'Basic cGM6MTM4MDAxMzgwMDA6dG9r')).assertTrue();
      expect(AppQuickLoginHelper.looksLikeCredential(SharePlatform.BAIDU, 'short')).assertFalse();
    });

    it('storageServiceMergeSettingsPreservesAllDefaultsAndXunleiLimit', 0, () => {
      const customThreads: Record<string, number> = {};
      customThreads['quark'] = 16;
      customThreads['xunlei'] = 64;
      const merged = StorageService.mergeSettings({
        defaultThreads: 12,
        platformThreads: customThreads,
        baiduDownloadMode: 'p2p',
        biometricLockEnabled: true
      });
      expect(merged.defaultThreads).assertEqual(12);
      expect(merged.platformThreads['quark']).assertEqual(16);
      expect(merged.platformThreads['xunlei']).assertEqual(8);
      expect(merged.baiduDownloadMode).assertEqual('p2p');
      expect(merged.biometricLockEnabled).assertTrue();
      expect(merged.harmonyContinuationEnabled).assertTrue();
      expect(merged.linkOpenMap['alipan']).assertTrue();
    });

    it('baiduSekeyNoDoubleEncodeAndLineWrappedUrl', 0, () => {
      const encodedRandsk = 'abc%2B123%2Fdef%3D';
      expect(BaiduApi.normalizeSekey(encodedRandsk)).assertEqual(encodedRandsk);
      expect(BaiduApi.normalizeSekey('abc+123=')).assertEqual('abc%2B123%3D');
      expect(BaiduApi.appendBdclndCookie('', encodedRandsk)).assertEqual(`BDCLND=${encodedRandsk}`);
      expect(BaiduApi.appendBdclndCookie('BDUSS=xyz', encodedRandsk)).assertEqual(`BDUSS=xyz; BDCLND=${encodedRandsk}`);
      const wrapped = ShareLinkParser.parse('https://pan.baidu.com/s/1uX-\nYcOyonI7ALNkEY-WtnQ?pwd=c26c');
      expect(wrapped !== null).assertTrue();
      expect(wrapped!.shareId).assertEqual('uX-YcOyonI7ALNkEY-WtnQ');
      expect(wrapped!.pwd).assertEqual('c26c');
    });

    it('xunleiCredentialParsedInsteadOfWholeJson', 0, () => {
      const raw = JSON.stringify({ access_token: 'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJ0ZXN0LXVzZXIifQ.sigNATURE_-1234567890abc', refresh_token: 'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJ0ZXN0LXVzZXIifQ.sigNATURE_-1234567890abc', device_id: 'dev123', captcha_token: 'cap456', user_id: 'u1' });
      const c = XunleiApi.parseCredential(raw);
      expect(c.accessToken).assertEqual('eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJ0ZXN0LXVzZXIifQ.sigNATURE_-1234567890abc');
      expect(c.deviceId).assertEqual('dev123');
      expect(c.captchaToken).assertEqual('cap456');
      expect(XunleiApi.parseCredential('"eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJ0ZXN0LXVzZXIifQ.sigNATURE_-1234567890abc"').accessToken).assertEqual('eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJ0ZXN0LXVzZXIifQ.sigNATURE_-1234567890abc');
      expect(XunleiApi.parseCredential('eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJ0ZXN0LXVzZXIifQ.sigNATURE_-1234567890abc').accessToken).assertEqual('eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJ0ZXN0LXVzZXIifQ.sigNATURE_-1234567890abc');
      expect(XunleiApi.parseCredential('{"foo":1}').accessToken).assertEqual('');
      expect(XunleiApi.parseCredential('').accessToken).assertEqual('');
      expect(XunleiApi.parseCredential('{"access_token":"abc"}').deviceId).assertEqual('');
      const d1 = XunleiApi.deriveDeviceId('token-a');
      const d2 = XunleiApi.deriveDeviceId('token-a');
      expect(d1.length).assertEqual(32);
      expect(d1).assertEqual(d2);
      expect(XunleiApi.deriveDeviceId('token-b') !== d1).assertTrue();
    });
  });
}