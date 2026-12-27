import { SharePlatform, getPlatformMeta } from '../model/ShareModels';

export function getPlatformLogoResource(platform: SharePlatform): Resource | null {
  if (platform === SharePlatform.QUARK) {
    return $r('app.media.logo_quark');
  }
  if (platform === SharePlatform.UC) {
    return $r('app.media.logo_uc');
  }
  if (platform === SharePlatform.BAIDU) {
    return $r('app.media.logo_baidu');
  }
  if (platform === SharePlatform.PAN123) {
    return $r('app.media.logo_123pan');
  }
  if (platform === SharePlatform.XUNLEI) {
    return $r('app.media.logo_xunlei');
  }
  if (platform === SharePlatform.C139) {
    return $r('app.media.logo_c139');
  }
  if (platform === SharePlatform.PAN115) {
    return $r('app.media.logo_pan115');
  }
  if (platform === SharePlatform.GUANGYA) {
    return $r('app.media.logo_guangya');
  }
  if (platform === SharePlatform.LANZOU) {
    return $r('app.media.logo_lanzou');
  }
  if (platform === SharePlatform.ILANZOU) {
    return $r('app.media.logo_ilanzou');
  }
  if (platform === SharePlatform.GITHUB) {
    return $r('app.media.logo_github');
  }
  return null;
}

@Component
export struct PlatformAvatar {
  @Prop platform: SharePlatform = SharePlatform.ALIPAN;
  @Prop avatarSize: number = 40;

  build() {
    if (getPlatformLogoResource(this.platform) !== null) {
      Image(getPlatformLogoResource(this.platform)!)
        .width(this.avatarSize)
        .height(this.avatarSize)
        .borderRadius(10)
        .objectFit(ImageFit.Cover)
    } else {
      Column() {
        Text(this.platform === SharePlatform.DIRECT ? '直' : getPlatformMeta(this.platform).shortLabel)
          .fontSize(Math.round(this.avatarSize * 0.42))
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
      }
      .width(this.avatarSize)
      .height(this.avatarSize)
      .borderRadius(10)
      .backgroundColor(this.platform === SharePlatform.DIRECT ? '#0EA5E9' : getPlatformMeta(this.platform).accentHex)
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
    }
  }
}
