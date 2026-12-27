import { describe, it, expect } from '@ohos/hypium';
import { BreakpointSystem } from '../main/ets/common/BreakpointSystem';
import { FormatUtils } from '../main/ets/common/FormatUtils';
import { CryptoUtils } from '../main/ets/common/CryptoUtils';
import { ShareLinkParser } from '../main/ets/protocol/parser/ShareLinkParser';
import { LinkInputRouter } from '../main/ets/protocol/parser/LinkInputRouter';
import { ALIPAN_SECP_APP_ID, AlipanDeviceSigner } from '../main/ets/protocol/alipan/AlipanDeviceSigner';
import { Pan123Api } from '../main/ets/protocol/pan123/Pan123Api';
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
  });
}
