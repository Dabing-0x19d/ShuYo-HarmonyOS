import { HdsColorPicker } from '@kit.UIDesignKit';
import { CARD_SHADOW } from '../common/ShuYoTheme';

/**
 * 公共主题色选择器卡片（仅保留 HdsColorPicker 自由取色，无冗余预设与光源调节）。
 * HdsColorPicker 不支持通用属性与通用事件，仅包裹在容器内通过构造参数交互。
 */
@ComponentV2
export struct ThemeColorStudio {
  @Param paletteId: string = 'shu_blue';
  @Param @Require activeAccentHex: string;
  @Param @Require favoriteColors: Array<string>;
  @Param pointLightEnabled: boolean = true;
  @Param pointLightBright: boolean = true;
  @Event onSelectPalette: (paletteId: string) => void = () => {};
  @Event onSelectCustomColor: (hex: string) => void = () => {};
  @Event onFavoritesUpdate: (list: Array<string>) => void = () => {};
  @Event onToggleLightBright: () => void = () => {};

  build() {
    Row() {
      Column({ space: 3 }) {
        Text($r('app.string.theme_color_studio'))
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
        Text(this.activeAccentHex.toUpperCase())
          .fontSize(12)
          .fontColor($r('app.color.text_secondary'))
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      // HdsColorPicker 严禁链式挂载通用属性/事件
      Row() {
        HdsColorPicker({
          initialColor: this.activeAccentHex,
          initialFavoriteColors: this.favoriteColors,
          options: {
            circleRadius: 15
          },
          onColorSelected: (selectedColor: string) => {
            this.onSelectCustomColor(selectedColor);
          },
          onFavoriteColorsUpdate: (favoritesList: Array<string>) => {
            this.onFavoritesUpdate(favoritesList);
          }
        })
      }
      .padding({ left: 8, right: 4 })
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding(16)
    .borderRadius($r('app.float.radius_card'))
    .backgroundColor($r('app.color.card_bg'))
    .shadow(CARD_SHADOW)
  }
}
