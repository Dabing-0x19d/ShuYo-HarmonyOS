import { CARD_SHADOW } from '../common/ShuYoTheme';
import {
  CampusMapFact,
  CampusMapNavOption,
  CampusMapPlace,
  normalizeCampusMapSearch
} from '../model/CampusMapModels';

/**
 * 校园地图选中地点底部详情卡与一键外呼导航选择器。
 */
@ComponentV2
export struct CampusMapPlaceSheet {
  @Param @Require place: CampusMapPlace;
  @Param @Require campusName: string;
  @Param @Require accentHex: string;
  @Param @Require bottomInsetVp: number;
  @Param @Require navOptions: Array<CampusMapNavOption>;
  @Event onClose: () => void = () => {};
  @Event onLaunchNav: (opt: CampusMapNavOption) => void = () => {};
  @Event onHeightMeasured: (heightVp: number) => void = () => {};

  @Local showNavPicker: boolean = false;

  private distinctAliases(): Array<string> {
    const normName: string = normalizeCampusMapSearch(this.place.name);
    const list: Array<string> = [];
    for (let i = 0; i < this.place.aliases.length; i++) {
      const alias: string = this.place.aliases[i];
      const norm: string = normalizeCampusMapSearch(alias);
      if (norm.length > 1 && normName.indexOf(norm) < 0) {
        list.push(alias);
      }
    }
    return list;
  }

  private primaryNavOption(): CampusMapNavOption | undefined {
    if (this.navOptions.length === 0) {
      return undefined;
    }
    return this.navOptions[0];
  }

  build() {
    Column({ space: 0 }) {
      // 顶部标题与关闭按钮
      Row({ space: 10 }) {
        Column({ space: 3 }) {
          Text(this.place.name)
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(`${this.campusName} · ${this.place.kind}`)
            .fontSize(12)
            .fontColor($r('app.color.text_secondary'))
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(15)
            .fontColor([$r('app.color.text_secondary')])
        }
        .width(32)
        .height(32)
        .backgroundColor($r('app.color.surface_subtle'))
        .onClick(() => {
          this.showNavPicker = false;
          this.onClose();
        })
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
      .padding({ left: 18, right: 16, top: 14, bottom: 8 })

      Scroll() {
        Column({ space: 10 }) {
          // 位置
          Row({ space: 8 }) {
            SymbolGlyph($r('sys.symbol.map_badge_local'))
              .fontSize(16)
              .fontColor([this.accentHex])
            Column({ space: 2 }) {
              Text($r('app.string.map_place_loc_label'))
                .fontSize(11)
                .fontColor($r('app.color.text_tertiary'))
              Text(this.place.address.length > 0 ? this.place.address : this.campusName)
                .fontSize(13)
                .fontColor($r('app.color.text_primary'))
                .lineHeight(18)
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)

          // 别名
          if (this.distinctAliases().length > 0) {
            Row({ space: 8 }) {
              SymbolGlyph($r('sys.symbol.bookmark_fill'))
                .fontSize(15)
                .fontColor([$r('app.color.text_tertiary')])
              Column({ space: 2 }) {
                Text($r('app.string.map_place_alias_label'))
                  .fontSize(11)
                  .fontColor($r('app.color.text_tertiary'))
                Text(this.distinctAliases().join('、'))
                  .fontSize(13)
                  .fontColor($r('app.color.text_secondary'))
                  .lineHeight(18)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
            }
            .width('100%')
            .alignItems(VerticalAlign.Top)
          }

          // 简介
          if (this.place.description.length > 0 && this.place.description !== this.place.name) {
            Text(this.place.description)
              .fontSize(13)
              .fontColor($r('app.color.text_secondary'))
              .lineHeight(19)
              .width('100%')
          }

          // 详细信息 facts
          ForEach(this.place.facts, (fact: CampusMapFact, idx: number) => {
            Row({ space: 8 }) {
              SymbolGlyph($r('sys.symbol.info_circle'))
                .fontSize(15)
                .fontColor([$r('app.color.text_tertiary')])
              Column({ space: 2 }) {
                Text(fact.label)
                  .fontSize(11)
                  .fontColor($r('app.color.text_tertiary'))
                Text(fact.value)
                  .fontSize(13)
                  .fontColor($r('app.color.text_secondary'))
                  .lineHeight(18)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
            }
            .width('100%')
            .alignItems(VerticalAlign.Top)
          }, (fact: CampusMapFact, idx: number) => `${this.place.id}-f-${idx}`)

          // 展开的地图应用选择列表
          if (this.showNavPicker && this.navOptions.length > 0) {
            Column({ space: 6 }) {
              Text($r('app.string.map_nav_choose_walk'))
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_secondary'))
                .width('100%')
                .margin({ top: 4 })

              ForEach(this.navOptions, (opt: CampusMapNavOption) => {
                Row({ space: 10 }) {
                  SymbolGlyph($r('sys.symbol.map'))
                    .fontSize(16)
                    .fontColor([opt.installed ? this.accentHex : $r('app.color.text_secondary')])
                  Text(opt.label)
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.text_primary'))
                    .layoutWeight(1)
                  Text(opt.installed ? $r('app.string.map_nav_installed') : $r('app.string.map_nav_web'))
                    .fontSize(11)
                    .fontColor(opt.installed ? this.accentHex : $r('app.color.text_tertiary'))
                }
                .width('100%')
                .padding({ left: 12, right: 12, top: 10, bottom: 10 })
                .borderRadius(12)
                .backgroundColor($r('app.color.surface_subtle'))
                .onClick(() => {
                  this.showNavPicker = false;
                  this.onLaunchNav(opt);
                })
              }, (opt: CampusMapNavOption) => `${this.place.id}-nav-${opt.id}`)
            }
            .width('100%')
            .padding({ top: 4 })
          }
        }
        .width('100%')
        .padding({ left: 18, right: 18, top: 4, bottom: 8 })
      }
      .constraintSize({ maxHeight: 230 })
      .scrollBar(BarState.Off)

      // 底部操作按钮区
      Row({ space: 10 }) {
        Button({ type: ButtonType.Capsule }) {
          Row({ space: 6 }) {
            SymbolGlyph($r('sys.symbol.map_badge_local'))
              .fontSize(16)
              .fontColor([Color.White])
            Text(this.navOptions.length === 0
              ? $r('app.string.map_nav_no_coord')
              : (this.primaryNavOption()?.installed
                ? $r('app.string.map_nav_one_tap_fmt', this.primaryNavOption()!.label)
                : $r('app.string.map_nav_here')))
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
          }
        }
        .layoutWeight(1)
        .height(42)
        .enabled(this.navOptions.length > 0)
        .backgroundColor(this.navOptions.length > 0 ? this.accentHex : $r('app.color.divider_color'))
        .onClick(() => {
          const primary: CampusMapNavOption | undefined = this.primaryNavOption();
          if (primary !== undefined) {
            if (primary.installed) {
              this.onLaunchNav(primary);
            } else {
              this.showNavPicker = !this.showNavPicker;
            }
          }
        })

        if (this.navOptions.length > 1) {
          Button({ type: ButtonType.Capsule }) {
            Text(this.showNavPicker ? $r('app.string.map_nav_collapse') : $r('app.string.map_nav_more'))
              .fontSize(13)
              .fontColor($r('app.color.text_primary'))
          }
          .height(42)
          .padding({ left: 14, right: 14 })
          .backgroundColor($r('app.color.surface_subtle'))
          .onClick(() => {
            this.showNavPicker = !this.showNavPicker;
          })
        }
      }
      .width('100%')
      .padding({
        left: 18,
        right: 18,
        top: 8,
        bottom: Math.max(14, this.bottomInsetVp + 8)
      })
    }
    .width('100%')
    .borderRadius({ topLeft: 22, topRight: 22 })
    .backgroundColor($r('app.color.card_bg'))
    .shadow(CARD_SHADOW)
    .onAreaChange((_oldArea: Area, newArea: Area) => {
      const h: number = Number(newArea.height);
      if (Number.isFinite(h) && h > 0) {
        this.onHeightMeasured(h);
      }
    })
  }
}
