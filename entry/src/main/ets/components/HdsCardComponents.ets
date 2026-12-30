import { curves, SymbolGlyphModifier, TextModifier } from '@kit.ArkUI';
import {
  HdsListItemCard,
  PrefixCustomBuilder,
  SuffixArrow,
  SuffixBadgeAndArrow,
  SuffixText,
  SuffixTextAndArrow
} from '@kit.UIDesignKit';
import { MaterialManager } from '../common/MaterialManager';
import { CARD_SHADOW } from '../common/ShuYoTheme';

/**
 * 简洁单行区块标题栏（去冗余二级标题，与页面左右边距精准对齐）。
 */
@ComponentV2
export struct ShuYoSectionTitle {
  @Param @Require title: string;
  @Param actionText: string = '';
  @Param accentHex: string = '#1668DC';
  @Event onActionClick: () => void = () => {};

  build() {
    Row() {
      Text(this.title)
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary'))

      Blank()

      if (this.actionText.length > 0) {
        Text(this.actionText)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.accentHex)
          .padding({ left: 10, right: 10, top: 5, bottom: 5 })
          .borderRadius($r('app.float.radius_pill'))
          .backgroundColor($r('app.color.surface_subtle'))
          .onClick(() => this.onActionClick())
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ top: 4, bottom: 2 })
  }
}

/**
 * 公共数据指标胶囊卡（base/dark 语义色 + 16vp 统一内边距）。
 */
@ComponentV2
export struct ShuYoMetricTile {
  @Param @Require label: string;
  @Param @Require valueText: string;
  @Param hintText: string = '';
  @Param symbolRes: Resource = $r('sys.symbol.star');
  @Param accentHex: string = '#1668DC';
  @Event onTap: () => void = () => {};

  build() {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Stack() {
          SymbolGlyph(this.symbolRes)
            .fontSize(18)
            .fontColor([this.accentHex])
        }
        .width(34)
        .height(34)
        .borderRadius($r('app.float.radius_chip'))
        .backgroundColor($r('app.color.surface_subtle'))

        Text(this.label)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(this.valueText)
        .fontSize(22)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })

      if (this.hintText.length > 0) {
        Text(this.hintText)
          .fontSize(12)
          .fontColor($r('app.color.text_tertiary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(16)
    .borderRadius($r('app.float.radius_card'))
    .backgroundColor($r('app.color.card_bg'))
    .shadow(CARD_SHADOW)
    .stateStyles({
      normal: {
        .scale({ x: 1, y: 1 })
      },
      pressed: {
        .scale({ x: 0.97, y: 0.97 })
      }
    })
    .animation({ curve: curves.springMotion(0.32, 0.85) })
    .onClick(() => this.onTap())
  }
}

/**
 * 封装 HdsListItemCard：
 * 1. 不传入百分比 cardWidth（官方文档明确说明 cardWidth 不支持 Percentage）；
 * 2. cardPrefixMargin/cardSuffixMargin 设为 0，避免与父容器 horizontalPadding 叠加导致左右不齐；
 * 3. 通过 TextModifier 显式指定浅/深色主副文本及右侧文字颜色，确保双色模式下高对比可见。
 */
@ComponentV2
export struct HdsServiceListCard {
  @Param @Require primaryText: string;
  @Param secondaryText: string = '';
  @Param symbolRes: Resource = $r('sys.symbol.star');
  @Param accentHex: string = '#1668DC';
  @Param suffixText: string = '';
  @Param badgeCount: number = 0;
  @Param showArrow: boolean = true;
  @Param showIcon: boolean = true;
  @Event onCardClick: () => void = () => {};

  @Builder
  private prefixIconBuilder() {
    Row() {
      SymbolGlyph(this.symbolRes)
        .fontColor([this.accentHex])
        .fontSize(22)
    }
    .padding({ left: 6, right: 2 })
    .alignItems(VerticalAlign.Center)
  }

  private createPlainSuffix(): SuffixTextAndArrow | SuffixArrow | SuffixText {
    if (this.suffixText.length > 0 && this.showArrow) {
      return new SuffixTextAndArrow(
        {
          text: this.suffixText,
          modifier: new TextModifier().fontColor($r('app.color.text_secondary'))
        },
        { color: $r('app.color.icon_secondary') }
      );
    }
    if (this.suffixText.length > 0) {
      return new SuffixText({
        text: this.suffixText,
        modifier: new TextModifier().fontColor($r('app.color.text_secondary'))
      });
    }
    return new SuffixArrow({ color: $r('app.color.icon_secondary') });
  }

  private primaryTextModifier(): TextModifier {
    const mod: TextModifier = new TextModifier().fontColor($r('app.color.text_primary'));
    if (!this.showIcon) {
      mod.padding({ left: 12 });
    }
    return mod;
  }

  private secondaryTextModifier(): TextModifier {
    const mod: TextModifier = new TextModifier().fontColor($r('app.color.text_secondary'));
    if (!this.showIcon) {
      mod.padding({ left: 12 });
    }
    return mod;
  }

  build() {
    if (this.badgeCount > 0) {
      HdsListItemCard({
        cardPrefixMargin: 0,
        cardSuffixMargin: 0,
        prefixItem: this.showIcon ? new PrefixCustomBuilder(() => {
          this.prefixIconBuilder();
        }) : undefined,
        textItem: {
          primaryText: {
            text: this.primaryText,
            modifier: this.primaryTextModifier()
          },
          secondaryText: this.secondaryText.length > 0
            ? {
                text: this.secondaryText,
                modifier: this.secondaryTextModifier()
              }
            : undefined
        },
        suffixItem: new SuffixBadgeAndArrow(
          { badgeValue: this.badgeCount },
          { color: $r('app.color.icon_secondary') }
        ),
        cardBackgroundColor: $r('app.color.card_bg'),
        cardBorderRadius: $r('app.float.radius_card'),
        hoverBorderRadius: $r('app.float.radius_card'),
        onClick: () => this.onCardClick()
      })
    } else {
      HdsListItemCard({
        cardPrefixMargin: 0,
        cardSuffixMargin: 0,
        prefixItem: this.showIcon ? new PrefixCustomBuilder(() => {
          this.prefixIconBuilder();
        }) : undefined,
        textItem: {
          primaryText: {
            text: this.primaryText,
            modifier: this.primaryTextModifier()
          },
          secondaryText: this.secondaryText.length > 0
            ? {
                text: this.secondaryText,
                modifier: this.secondaryTextModifier()
              }
            : undefined
        },
        suffixItem: this.createPlainSuffix(),
        cardBackgroundColor: $r('app.color.card_bg'),
        cardBorderRadius: $r('app.float.radius_card'),
        hoverBorderRadius: $r('app.float.radius_card'),
        onClick: () => this.onCardClick()
      })
    }
  }
}

/**
 * 沉浸光感开关列表卡片：
 * 使用原生 ArkUI Toggle(Switch) 并显式挂载 MaterialManager.controlMaterial，
 * 确保在全页面呈现完整的沉浸光感滑块折射、高光与阴影效果（同时避免 HDS SuffixSwitch 缺失材质）。
 */
@ComponentV2
export struct HdsSwitchListCard {
  @Param @Require primaryText: string;
  @Param secondaryText: string = '';
  @Param symbolRes: Resource = $r('sys.symbol.gearshape');
  @Param accentHex: string = '#1668DC';
  @Param immersiveEnabled: boolean = true;
  @Param @Require checked: boolean;
  @Event onCheckedChange: (isOn: boolean) => void = () => {};

  build() {
    Row({ space: 12 }) {
      SymbolGlyph(this.symbolRes)
        .fontColor([this.accentHex])
        .fontSize(22)

      Column({ space: 2 }) {
        Text(this.primaryText)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.secondaryText.length > 0) {
          Text(this.secondaryText)
            .fontSize(12)
            .fontColor($r('app.color.text_secondary'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Toggle({ type: ToggleType.Switch, isOn: this.checked })
        .selectedColor(this.accentHex)
        .onChange((isOn: boolean) => {
          if (isOn !== this.checked) {
            this.onCheckedChange(isOn);
          }
        })
        .systemMaterial(MaterialManager.controlMaterial(this.immersiveEnabled))
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 14, bottom: 14 })
    .borderRadius($r('app.float.radius_card'))
    .backgroundColor($r('app.color.card_bg'))
    .shadow(CARD_SHADOW)
    .alignItems(VerticalAlign.Center)
    .clip(false)
  }
}
