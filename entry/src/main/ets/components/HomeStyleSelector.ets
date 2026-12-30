import { curves } from '@kit.ArkUI';
import { CARD_SHADOW, resolvePalette } from '../common/ShuYoTheme';

/**
 * 首页风格可视化切换卡（对齐 ShuYo `home_style_card.dart`）：
 * 提供「默认样式」（卡片内含问候与课程）与「标题样式」（展开式大标题头部 + 独立课程卡）的缩略线框预览与切换。
 */
@ComponentV2
export struct HomeStyleSelector {
  @Param @Require expandedHomeHeader: boolean;
  @Param @Require accentHex: string;
  @Param @Require paletteId: string;
  @Param @Require isDark: boolean;
  @Param isAnimationReduced: boolean = false;
  @Event onSelectExpanded: (expanded: boolean) => void = () => {};

  @Local pressingIndex: number = -1;

  private accentSoftColor(): string {
    const pal = resolvePalette(this.paletteId);
    return this.isDark ? pal.accentSoftDark : pal.accentSoftLight;
  }

  @Builder
  private wireframeBar(widthVp: number, heightVp: number, colorRes: ResourceColor) {
    Row()
      .width(widthVp)
      .height(heightVp)
      .borderRadius(heightVp / 2)
      .backgroundColor(colorRes)
  }

  @Builder
  private previewAccountRow(expanded: boolean) {
    Row() {
      Column({ space: 4 }) {
        this.wireframeBar(expanded ? 66 : 38, expanded ? 7 : 4.5, $r('app.color.text_primary'))
        this.wireframeBar(expanded ? 40 : 54, 3.5, $r('app.color.text_tertiary'))
      }
      .alignItems(HorizontalAlign.Start)

      Blank()

      SymbolGlyph($r('sys.symbol.person_crop_circle_fill_1'))
        .fontSize(expanded ? 18 : 13)
        .fontColor([expanded ? this.accentHex : $r('app.color.text_secondary')])
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private previewModuleRow(symbolRes: Resource, barWidth: number) {
    Row({ space: 6 }) {
      SymbolGlyph(symbolRes)
        .fontSize(11)
        .fontColor([$r('app.color.text_secondary')])
      this.wireframeBar(barWidth, 4, $r('app.color.text_secondary'))
      Blank()
      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(10)
        .fontColor([$r('app.color.text_tertiary')])
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private styleOptionCard(expanded: boolean, label: string, idx: number) {
    Column() {
      // 上半部分：线框缩略图预览区
      Column({ space: 6 }) {
        if (expanded) {
          Column() {
            this.previewAccountRow(true)
          }
          .width('100%')
          .padding({ left: 4, right: 4, bottom: 2 })
        }

        Column({ space: 7 }) {
          if (!expanded) {
            this.previewAccountRow(false)
          }
          this.previewModuleRow($r('sys.symbol.calendar_1'), 48)
          this.previewModuleRow($r('sys.symbol.creditcard_fill'), 32)
        }
        .width('100%')
        .padding(8)
        .borderRadius(9)
        .backgroundColor($r('app.color.card_bg'))
        .border({ width: 0.8, color: $r('app.color.divider_color') })
      }
      .width('100%')
      .height(92)
      .justifyContent(FlexAlign.Center)
      .padding({ left: 10, right: 10, top: 8, bottom: 8 })
      .backgroundColor($r('app.color.page_bg'))

      // 下半部分：选中状态标签栏
      Row({ space: 6 }) {
        SymbolGlyph(this.expandedHomeHeader === expanded
          ? $r('sys.symbol.checkmark_circle_fill')
          : $r('sys.symbol.circle'))
          .fontSize(16)
          .fontColor([this.expandedHomeHeader === expanded ? this.accentHex : $r('app.color.text_tertiary')])

        Text(label)
          .fontSize(13.5)
          .fontWeight(this.expandedHomeHeader === expanded ? FontWeight.Bold : FontWeight.Medium)
          .fontColor(this.expandedHomeHeader === expanded ? this.accentHex : $r('app.color.text_primary'))
      }
      .width('100%')
      .height(38)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .backgroundColor(this.expandedHomeHeader === expanded
        ? this.accentSoftColor()
        : $r('app.color.card_bg'))
    }
    .layoutWeight(1)
    .borderRadius(14)
    .clip(true)
    .border({
      width: this.expandedHomeHeader === expanded ? 2 : 1,
      color: this.expandedHomeHeader === expanded ? this.accentHex : $r('app.color.divider_color')
    })
    .scale({
      x: this.pressingIndex === idx ? 0.97 : 1.0,
      y: this.pressingIndex === idx ? 0.97 : 1.0
    })
    .animation(this.isAnimationReduced ? undefined : { curve: curves.springMotion(0.32, 0.82) })
    .onTouch((ev: TouchEvent) => {
      if (ev.type === TouchType.Down) {
        this.pressingIndex = idx;
      } else if (ev.type === TouchType.Up || ev.type === TouchType.Cancel) {
        this.pressingIndex = -1;
      }
    })
    .onClick(() => {
      if (this.expandedHomeHeader !== expanded) {
        this.onSelectExpanded(expanded);
      }
    })
  }

  build() {
    Column({ space: 10 }) {
      Row() {
        Text('首页顶部样式')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
        Blank()
        Text(this.expandedHomeHeader ? '标题样式 · 农历节日问候' : '默认样式 · 天色卡片')
          .fontSize(12)
          .fontColor($r('app.color.text_secondary'))
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row({ space: 12 }) {
        this.styleOptionCard(false, '默认样式', 0)
        this.styleOptionCard(true, '标题样式', 1)
      }
      .width('100%')
    }
    .width('100%')
    .padding(14)
    .borderRadius($r('app.float.radius_card'))
    .backgroundColor($r('app.color.card_bg'))
    .shadow(CARD_SHADOW)
  }
}
