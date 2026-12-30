import { MaterialManager } from '../common/MaterialManager';
import { CARD_SHADOW } from '../common/ShuYoTheme';

@ComponentV2
export struct OtpTokenSheetContent {
  @Param @Require code: string;
  @Param @Require remainingSec: number;
  @Param @Require studentId: string;
  @Param accentHex: string = '#1668DC';
  @Param pointLightEnabled: boolean = true;
  @Event onRefreshNow: () => void = () => {};
  @Event onCopyCode: (code: string) => void = () => {};

  private formattedCode(): string {
    if (this.code.length === 6) {
      return `${this.code.substring(0, 3)} ${this.code.substring(3)}`;
    }
    return this.code;
  }

  build() {
    Scroll() {
      Column({ space: 18 }) {
        Text($r('app.string.otp_sheet_title_fmt', this.studentId))
          .fontSize(13)
          .fontColor($r('app.color.text_secondary'))

        Stack({ alignContent: Alignment.Center }) {
          Progress({ value: this.remainingSec, total: 30, type: ProgressType.Ring })
            .width(156)
            .height(156)
            .color(this.remainingSec <= 6 ? '#DC2626' : this.accentHex)
            .style({ strokeWidth: 8 })

          Column({ space: 4 }) {
            Text(this.formattedCode())
              .fontSize(28)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_primary'))
              .letterSpacing(2)
            Text($r('app.string.otp_update_sec_fmt', this.remainingSec))
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
          }
        }
        .width(172)
        .height(172)
        .borderRadius(86)
        .backgroundColor($r('app.color.sheet_card_bg'))
        .shadow(CARD_SHADOW)
        .visualEffect(
          MaterialManager.pointLightSourceEffect(
            this.pointLightEnabled,
            this.remainingSec <= 6,
            this.remainingSec <= 6 ? '#DC2626' : this.accentHex
          )
        )
        .margin({ top: 6, bottom: 6 })

        Row({ space: 12 }) {
          Button($r('app.string.otp_refresh_now'))
            .layoutWeight(1)
            .height(42)
            .borderRadius($r('app.float.radius_pill'))
            .backgroundColor($r('app.color.sheet_card_bg'))
            .fontColor($r('app.color.text_primary'))
            .visualEffect(MaterialManager.pointLightReceiverEffect(this.pointLightEnabled))
            .onClick(() => this.onRefreshNow())

          Button($r('app.string.otp_copy_btn'))
            .layoutWeight(1)
            .height(42)
            .borderRadius($r('app.float.radius_pill'))
            .backgroundColor(this.accentHex)
            .fontColor(Color.White)
            .visualEffect(MaterialManager.pointLightReceiverEffect(this.pointLightEnabled))
            .onClick(() => this.onCopyCode(this.code))
        }
        .width('100%')
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 8, bottom: 28 })
      .alignItems(HorizontalAlign.Center)
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .nestedScroll({
      scrollForward: NestedScrollMode.PARENT_FIRST,
      scrollBackward: NestedScrollMode.SELF_FIRST
    })
  }
}
