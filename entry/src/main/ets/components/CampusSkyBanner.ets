import { GreetingLunarHelper, HomeGreetingResult } from '../common/GreetingLunarHelper';
import { CARD_SHADOW, resolvePalette, ShuYoPalette } from '../common/ShuYoTheme';
import { CampusSystemMode } from '../model/ShuYoModels';

@ComponentV2
export struct CampusSkyBanner {
  @Param @Require studentName: string;
  @Param @Require studentId: string;
  @Param @Require campusName: string;
  @Param @Require campusSystem: CampusSystemMode;
  @Param @Require nextCourseHint: string;
  @Param @Require paletteId: string;
  @Param @Require activeAccentHex: string;
  @Param @Require skyEnabled: boolean;
  @Param @Require isDark: boolean;
  @Param @Require webVpnEnabled: boolean;
  @Param isLoggedIn: boolean = false;
  @Param expandedHeader: boolean = false;
  @Param demoBannerVisible: boolean = false;
  @Param hasSuspendedRealSession: boolean = false;
  @Event onAccountTap: () => void = () => {};
  @Event onScheduleTap: () => void = () => {};
  @Event onExitDemo: () => void = () => {};

  private palette(): ShuYoPalette {
    return resolvePalette(this.paletteId);
  }

  private accentSoftBg(): string {
    return this.isDark ? this.palette().accentSoftDark : this.palette().accentSoftLight;
  }

  private greetingInfo(): HomeGreetingResult {
    return GreetingLunarHelper.getHomeGreeting();
  }

  private accountPillLabel(): string {
    if (this.demoBannerVisible) {
      return '演示中';
    }
    if (this.isLoggedIn) {
      return this.studentName.length > 0 ? this.studentName : this.studentId;
    }
    return '立即登录';
  }

  @Builder
  private nextCourseBar() {
    Row({ space: 10 }) {
      SymbolGlyph($r('sys.symbol.calendar_1'))
        .fontSize(16)
        .fontColor([this.activeAccentHex])
      Text(this.nextCourseHint)
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      Text(this.webVpnEnabled ? $r('app.string.webvpn_label') : $r('app.string.direct_connect_label'))
        .fontSize(11)
        .fontColor(this.activeAccentHex)
        .padding({ left: 8, right: 8, top: 4, bottom: 4 })
        .borderRadius(10)
        .backgroundColor(this.accentSoftBg())
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 10, bottom: 10 })
    .borderRadius($r('app.float.radius_item'))
    .backgroundColor($r('app.color.card_bg'))
    .onClick(() => this.onScheduleTap())
  }

  @Builder
  private demoModeStrip() {
    if (this.demoBannerVisible) {
      Row({ space: 10 }) {
        SymbolGlyph($r('sys.symbol.star'))
          .fontSize(15)
          .fontColor([this.activeAccentHex])
        Text(this.hasSuspendedRealSession
          ? '演示模式 · 使用本地示例数据（真实账号已安全暂存）'
          : '演示模式 · 校园服务使用本地示例数据')
          .fontSize(12.5)
          .fontColor($r('app.color.text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        Text('退出演示')
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.activeAccentHex)
          .padding({ left: 10, right: 10, top: 4, bottom: 4 })
          .borderRadius(10)
          .backgroundColor(this.accentSoftBg())
          .onClick(() => this.onExitDemo())
      }
      .width('100%')
      .padding({ left: 12, right: 10, top: 9, bottom: 9 })
      .borderRadius($r('app.float.radius_item'))
      .backgroundColor($r('app.color.card_bg'))
      .border({ width: 0.8, color: $r('app.color.divider_color') })
    }
  }

  build() {
    Column({ space: 10 }) {
      if (this.expandedHeader) {
        // 标题样式（对齐 ShuYo 展开式头部 + 农历/节日诗词随机问候语）
        Column({ space: 12 }) {
          Row({ space: 10 }) {
            Column({ space: 6 }) {
              Text(GreetingLunarHelper.formatExpandedGreeting(this.greetingInfo().greeting))
                .fontSize(this.greetingInfo().greeting.length > 10 ? 22 : 25)
                .fontWeight(FontWeight.Bold)
                .lineHeight(this.greetingInfo().greeting.length > 10 ? 30 : 33)
                .fontColor($r('app.color.text_primary'))

              Row({ space: 8 }) {
                Text(this.greetingInfo().formattedDate)
                  .fontSize(13)
                  .fontColor($r('app.color.text_secondary'))

                if (this.greetingInfo().lunarLabel.length > 0) {
                  Text(this.greetingInfo().lunarLabel)
                    .fontSize(11.5)
                    .fontWeight(this.greetingInfo().isFestival ? FontWeight.Medium : FontWeight.Normal)
                    .fontColor(this.greetingInfo().isFestival ? this.activeAccentHex : $r('app.color.text_tertiary'))
                    .padding(this.greetingInfo().isFestival
                      ? { left: 7, right: 7, top: 2, bottom: 2 }
                      : { left: 0, right: 0, top: 0, bottom: 0 })
                    .borderRadius(8)
                    .backgroundColor(this.greetingInfo().isFestival ? this.accentSoftBg() : Color.Transparent)
                }
              }
              .alignItems(VerticalAlign.Center)
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)

            // 右侧账号/身份快捷入口胶囊
            Row({ space: 6 }) {
              SymbolGlyph(this.isLoggedIn
                ? $r('sys.symbol.person_crop_circle_fill_1')
                : $r('sys.symbol.person'))
                .fontSize(18)
                .fontColor([this.activeAccentHex])
              Text(this.accountPillLabel())
                .fontSize(12.5)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
                .maxLines(1)
                .constraintSize({ maxWidth: 84 })
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .padding({ left: 10, right: 12, top: 7, bottom: 7 })
            .borderRadius($r('app.float.radius_pill'))
            .backgroundColor($r('app.color.card_bg'))
            .shadow(CARD_SHADOW)
            .onClick(() => this.onAccountTap())
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
          .padding({ left: 4, right: 2, top: 4 })

          // 底部紧凑天色课程胶囊卡
          Column() {
            this.nextCourseBar()
          }
          .width('100%')
          .padding(this.skyEnabled ? 6 : 0)
          .borderRadius($r('app.float.radius_card'))
          .shadow(CARD_SHADOW)
          .linearGradient({
            angle: 145,
            colors: this.skyEnabled
              ? [
                  [this.isDark ? this.palette().skyTopDark : this.palette().skyTopLight, 0.0],
                  [this.isDark ? this.palette().skyBottomDark : this.palette().skyBottomLight, 1.0]
                ]
              : [
                  [$r('app.color.card_bg'), 0.0],
                  [$r('app.color.card_bg'), 1.0]
                ]
          })
        }
        .width('100%')
      } else {
        // 默认样式（经典天色渐变卡片 + 农历/节日随机问候语）
        Stack({ alignContent: Alignment.TopEnd }) {
          if (this.skyEnabled) {
            Row({ space: 26 }) {
              Circle({ width: 4, height: 4 }).fill(this.isDark ? '#CCFFFFFF' : '#401668DC')
              Circle({ width: 6, height: 6 }).fill(this.isDark ? '#99C9E1FF' : '#331668DC').margin({ top: 14 })
              Circle({ width: 3, height: 3 }).fill(this.isDark ? '#E6FFFFFF' : '#261668DC').margin({ top: 4 })
              Circle({ width: 5, height: 5 }).fill(this.isDark ? '#80FFFFFF' : '#301668DC').margin({ top: 20 })
            }
            .padding({ top: 16, right: 20 })
            .hitTestBehavior(HitTestMode.None)
            .accessibilityLevel('no')
          }

          Column({ space: 12 }) {
            Row() {
              Column({ space: 5 }) {
                Row({ space: 8 }) {
                  Text(this.greetingInfo().greeting)
                    .fontSize(this.greetingInfo().greeting.length > 14 ? 17 : 20)
                    .fontWeight(FontWeight.Bold)
                    .fontColor($r('app.color.text_primary'))
                    .maxLines(2)
                    .layoutWeight(1)

                  if (this.greetingInfo().isFestival && this.greetingInfo().festivalName.length > 0) {
                    Text(this.greetingInfo().festivalName)
                      .fontSize(11)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.activeAccentHex)
                      .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                      .borderRadius(10)
                      .backgroundColor(this.accentSoftBg())
                  }
                }
                .width('100%')
                .alignItems(VerticalAlign.Center)

                Text(this.isLoggedIn
                  ? `${this.studentName} · ${this.studentId} · ${this.greetingInfo().lunarLabel.length > 0 ? this.greetingInfo().lunarLabel : this.campusName}`
                  : `${this.campusName} · ${this.greetingInfo().lunarLabel.length > 0 ? this.greetingInfo().lunarLabel : this.greetingInfo().formattedDate}`)
                  .fontSize(12.5)
                  .fontColor($r('app.color.text_secondary'))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
            .onClick(() => this.onAccountTap())

            this.nextCourseBar()
          }
          .width('100%')
          .padding(16)
        }
        .width('100%')
        .borderRadius($r('app.float.radius_card'))
        .shadow(CARD_SHADOW)
        .linearGradient({
          angle: 145,
          colors: this.skyEnabled
            ? [
                [this.isDark ? this.palette().skyTopDark : this.palette().skyTopLight, 0.0],
                [this.isDark ? this.palette().skyBottomDark : this.palette().skyBottomLight, 1.0]
              ]
            : [
                [$r('app.color.card_bg'), 0.0],
                [$r('app.color.card_elevated_bg'), 1.0]
              ]
        })
      }

      this.demoModeStrip()
    }
    .width('100%')
  }
}
