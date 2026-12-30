import { CARD_SHADOW } from '../common/ShuYoTheme';
import { ImmersiveSelect } from './ImmersiveSelect';
import { CampusMapData, CampusMapPlace, campusNameById } from '../model/CampusMapModels';

/**
 * 校园地图顶部悬浮搜索栏（校区选择 + 全校区搜索输入 + 匹配结果下拉列表）。
 */
@ComponentV2
export struct CampusMapTopBar {
  @Param @Require campusNames: Array<string>;
  @Param @Require selectedCampusIdx: number;
  @Param @Require accentHex: string;
  @Param @Require immersiveEnabled: boolean;
  @Param @Require isDark: boolean;
  @Param @Require searchKeyword: string;
  @Param @Require isSearching: boolean;
  @Param @Require mapData: CampusMapData | undefined;
  @Param @Require searchResults: Array<CampusMapPlace>;
  @Event onSelectCampus: (idx: number) => void = () => {};
  @Event onFocusSearch: () => void = () => {};
  @Event onChangeKeyword: (val: string) => void = () => {};
  @Event onSubmitSearch: () => void = () => {};
  @Event onCancelSearch: () => void = () => {};
  @Event onSelectPlace: (place: CampusMapPlace) => void = () => {};

  build() {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        ImmersiveSelect({
          options: this.campusNames,
          selectedIndex: this.selectedCampusIdx,
          accentHex: this.accentHex,
          immersiveEnabled: this.immersiveEnabled,
          isDark: this.isDark,
          compact: true,
          onSelectIndex: (idx: number) => this.onSelectCampus(idx)
        })

        Search({ value: this.searchKeyword, placeholder: '搜索三校区教学楼、图书馆、食堂…' })
          .layoutWeight(1)
          .height(38)
          .backgroundColor($r('app.color.card_bg'))
          .shadow(CARD_SHADOW)
          .onFocus(() => this.onFocusSearch())
          .onChange((val: string) => this.onChangeKeyword(val))
          .onSubmit(() => this.onSubmitSearch())

        if (this.isSearching || this.searchKeyword.length > 0) {
          Button('取消')
            .type(ButtonType.Capsule)
            .fontSize(13)
            .fontColor(this.accentHex)
            .backgroundColor($r('app.color.card_bg'))
            .shadow(CARD_SHADOW)
            .height(36)
            .padding({ left: 12, right: 12 })
            .onClick(() => this.onCancelSearch())
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .clip(false)

      if (this.isSearching && this.mapData !== undefined) {
        Column({ space: 4 }) {
          Text(this.searchKeyword.trim().length === 0
            ? '输入教学楼、学院、图书馆、食堂或校门名称（支持跨校区）'
            : `共找到 ${this.searchResults.length} 处校园地点`)
            .fontSize(12)
            .fontColor($r('app.color.text_tertiary'))
            .width('100%')
            .padding({ left: 14, right: 14, top: 10, bottom: 4 })

          if (this.searchResults.length > 0) {
            List({ space: 0 }) {
              ForEach(this.searchResults, (place: CampusMapPlace) => {
                ListItem() {
                  Row({ space: 10 }) {
                    SymbolGlyph($r('sys.symbol.map_badge_local'))
                      .fontSize(18)
                      .fontColor([this.accentHex])
                    Column({ space: 2 }) {
                      Text(place.name)
                        .fontSize(14)
                        .fontWeight(FontWeight.Medium)
                        .fontColor($r('app.color.text_primary'))
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                      Text(`${campusNameById(this.mapData!, place.campusId)} · ${place.kind}`)
                        .fontSize(12)
                        .fontColor($r('app.color.text_secondary'))
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                    }
                    .layoutWeight(1)
                    .alignItems(HorizontalAlign.Start)

                    SymbolGlyph($r('sys.symbol.chevron_right'))
                      .fontSize(14)
                      .fontColor([$r('app.color.text_tertiary')])
                  }
                  .width('100%')
                  .padding({ left: 14, right: 14, top: 10, bottom: 10 })
                  .onClick(() => this.onSelectPlace(place))
                }
              }, (place: CampusMapPlace) => place.id)
            }
            .width('100%')
            .constraintSize({ maxHeight: 300 })
            .divider({ strokeWidth: 0.5, color: $r('app.color.divider_color'), startMargin: 42, endMargin: 14 })
            .scrollBar(BarState.Off)
          }
        }
        .width('100%')
        .padding({ bottom: 8 })
        .borderRadius(16)
        .backgroundColor($r('app.color.card_bg'))
        .shadow(CARD_SHADOW)
      }
    }
    .width('100%')
    .clip(false)
  }
}
