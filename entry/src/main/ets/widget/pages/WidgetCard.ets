const localStorage = new LocalStorage();

@Entry(localStorage)
@Component
struct WidgetCard {
  @LocalStorageProp('title') title: string = '云析 · 极速解析';
  @LocalStorageProp('subtitle') subtitle: string = '10 大网盘 · 7 大视频平台';
  @LocalStorageProp('badge') badge: string = 'API 26';

  build() {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Image($r('app.media.app_icon'))
          .width(28)
          .height(28)
          .borderRadius(8)
        Column({ space: 1 }) {
          Text(this.title)
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor('#111827')
            .maxLines(1)
          Text(this.subtitle)
            .fontSize(10)
            .fontColor('#6B7280')
            .maxLines(1)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        Text(this.badge)
          .fontSize(9)
          .fontColor('#2563EB')
          .backgroundColor('#1F2563EB')
          .padding({ left: 5, right: 5, top: 2, bottom: 2 })
          .borderRadius(6)
      }
      .width('100%')

      Button('剪贴板极速解析')
        .width('100%')
        .height(30)
        .fontSize(11)
        .backgroundColor('#2563EB')
        .fontColor('#FFFFFF')
        .borderRadius(10)
        .onClick(() => {
          postCardAction(this, {
            action: 'router',
            abilityName: 'EntryAbility',
            params: { 'yunx_action': 'clipboard_resolve' }
          });
        })

      Row({ space: 6 }) {
        Button('下载管理')
          .layoutWeight(1)
          .height(28)
          .fontSize(10)
          .backgroundColor('#EFF6FF')
          .fontColor('#2563EB')
          .borderRadius(8)
          .onClick(() => {
            postCardAction(this, {
              action: 'router',
              abilityName: 'EntryAbility',
              params: { 'yunx_action': 'open_downloads' }
            });
          })
        Button('我的网盘')
          .layoutWeight(1)
          .height(28)
          .fontSize(10)
          .backgroundColor('#ECFDF5')
          .fontColor('#059669')
          .borderRadius(8)
          .onClick(() => {
            postCardAction(this, {
              action: 'router',
              abilityName: 'EntryAbility',
              params: { 'yunx_action': 'open_drives' }
            });
          })
      }
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .padding(12)
    .justifyContent(FlexAlign.SpaceBetween)
    .backgroundColor('#FFFFFF')
  }
}
