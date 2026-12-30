import { curves, LengthMetrics } from '@kit.ArkUI';
import { CARD_SHADOW } from '../common/ShuYoTheme';
import { RateUnitItem } from '../model/ShuYoModels';
import { AppPrefsService } from '../services/AppPrefsService';
import { RateTeacherSummary } from '../services/CourseReviewApiService';
import { ShuYoSectionTitle } from './HdsCardComponents';
import { ImmersiveSelect } from './ImmersiveSelect';

/**
 * 区块展开/收起胶囊按钮（风格与「我的评价」胶囊按钮保持一致）。
 */
@ComponentV2
export struct RateCollapseToggleButton {
  @Param @Require collapsed: boolean;
  @Param @Require accentHex: string;
  @Param isAnimationReduced: boolean = false;
  @Event onToggle: () => void = () => {};

  build() {
    Button({ type: ButtonType.Capsule, stateEffect: true }) {
      Row({ space: 4 }) {
        Text(this.collapsed ? '展开' : '收起')
          .fontSize(12.5)
          .fontWeight(FontWeight.Bold)
          .fontColor(Color.White)
        SymbolGlyph($r('sys.symbol.chevron_down'))
          .fontSize(12)
          .fontColor([Color.White])
          .rotate({ angle: this.collapsed ? 0 : 180 })
          .animation(this.isAnimationReduced ? undefined : { curve: curves.springMotion(0.35, 0.85) })
      }
      .alignItems(VerticalAlign.Center)
    }
    .height(30)
    .padding({ left: 12, right: 10 })
    .backgroundColor(this.accentHex)
    .onClick(() => this.onToggle())
  }
}

/**
 * 列表滑动可见区域入场缩放容器（遵循官方 onVisibleAreaChange 文档规范）：
 * - 外层容器保持无缩放以精确触发 onVisibleAreaChange([0.0, 0.05])
 * - 内层承载 scale(0.82 -> 1.0) 与 opacity(0.25 -> 1.0) 的弹簧入场动效
 * - 离屏（currentRatio <= 0）时静默复位，滑动新出现或复用进入视口时每次都呈现由小变大的动效
 */
@ComponentV2
export struct RateScrollRevealBox {
  @Param fullWidth: boolean = false;
  @Param itemKey: string = '';
  @Param isAnimationReduced: boolean = false;
  @BuilderParam content: () => void = this.defaultContent;

  @Local revealed: boolean = false;
  private isInViewport: boolean = false;

  @Builder
  private defaultContent() {
  }

  @Monitor('itemKey')
  onItemKeyChanged(): void {
    if (this.isAnimationReduced) {
      this.revealed = true;
      return;
    }
    if (this.isInViewport) {
      this.revealed = false;
      this.triggerReveal();
    } else {
      this.revealed = false;
    }
  }

  private triggerReveal(): void {
    if (this.isAnimationReduced) {
      this.revealed = true;
      return;
    }
    this.getUIContext().animateTo({
      curve: curves.springMotion(0.48, 0.76)
    }, () => {
      this.revealed = true;
    });
  }

  build() {
    Column() {
      Column() {
        this.content()
      }
      .width(this.fullWidth ? '100%' : undefined)
      .scale({
        x: (this.revealed || this.isAnimationReduced) ? 1.0 : 0.55,
        y: (this.revealed || this.isAnimationReduced) ? 1.0 : 0.55
      })
      .opacity((this.revealed || this.isAnimationReduced) ? 1.0 : 0.12)
    }
    .width(this.fullWidth ? '100%' : undefined)
    .onVisibleAreaChange([0.0, 0.12], (isExpanding: boolean, currentRatio: number) => {
      if (currentRatio >= 0.12) {
        this.isInViewport = true;
        if (!this.revealed) {
          this.triggerReveal();
        }
      } else if (!isExpanding && currentRatio <= 0.0) {
        this.isInViewport = false;
        if (this.revealed) {
          this.revealed = false;
        }
      }
    })
  }
}

@ComponentV2
export struct RateFilterBar {
  @Param @Require searchKeyword: string;
  @Param @Require remoteBoardMode: string;
  @Param @Require colleges: Array<string>;
  @Param @Require selectedCollegeIdx: number;
  @Param @Require rankLabels: Array<string>;
  @Param @Require selectedRankIdx: number;
  @Param @Require subOptions: Array<string>;
  @Param @Require selectedSubIdx: number;
  @Param @Require showSubFilter: boolean;
  @Param @Require accentHex: string;
  @Param @Require immersiveEnabled: boolean;
  @Param @Require isDark: boolean;

  @Event onChangeSearch: (val: string) => void = () => {};
  @Event onSubmitSearch: (val: string) => void = () => {};
  @Event onSelectCollege: (idx: number) => void = () => {};
  @Event onSelectRank: (idx: number) => void = () => {};
  @Event onSelectSub: (idx: number) => void = () => {};
  @Event onOpenMyReviews: () => void = () => {};

  build() {
    Column({ space: 10 }) {
      Search({
        value: this.searchKeyword,
        placeholder: this.remoteBoardMode === 'college'
          ? '筛选本学院课程名或课程号…'
          : $r('app.string.rate_search_placeholder')
      })
        .height(40)
        .backgroundColor($r('app.color.card_bg'))
        .borderRadius($r('app.float.radius_pill'))
        .shadow(CARD_SHADOW)
        .onChange((val: string) => this.onChangeSearch(val))
        .onSubmit((val: string) => this.onSubmitSearch(val))

      Flex({
        wrap: FlexWrap.Wrap,
        alignItems: ItemAlign.Center,
        space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) }
      }) {
        ImmersiveSelect({
          options: this.colleges,
          selectedIndex: this.selectedCollegeIdx,
          accentHex: this.accentHex,
          immersiveEnabled: this.immersiveEnabled,
          isDark: this.isDark,
          compact: true,
          onSelectIndex: (idx: number) => this.onSelectCollege(idx)
        })

        ImmersiveSelect({
          options: this.rankLabels,
          selectedIndex: this.selectedRankIdx,
          accentHex: this.accentHex,
          immersiveEnabled: this.immersiveEnabled,
          isDark: this.isDark,
          compact: true,
          onSelectIndex: (idx: number) => this.onSelectRank(idx)
        })

        if (this.showSubFilter) {
          ImmersiveSelect({
            options: this.subOptions,
            selectedIndex: this.selectedSubIdx,
            accentHex: this.accentHex,
            immersiveEnabled: this.immersiveEnabled,
            isDark: this.isDark,
            compact: true,
            onSelectIndex: (idx: number) => this.onSelectSub(idx)
          })
        }

        Button('我的评价')
          .type(ButtonType.Capsule)
          .height(40)
          .fontSize(13.5)
          .fontWeight(FontWeight.Bold)
          .fontColor(Color.White)
          .padding({ left: 16, right: 16 })
          .backgroundColor(this.accentHex)
          .onClick(() => this.onOpenMyReviews())
      }
      .width('100%')
      .padding({ top: 4, bottom: 4 })
      .clip(false)
    }
    .width('100%')
    .clip(false)
  }
}

@ComponentV2
export struct RateTeacherStrip {
  @Param @Require teachers: Array<RateTeacherSummary>;
  @Param @Require accentHex: string;
  @Param isAnimationReduced: boolean = false;
  @Event onSelectTeacher: (teacher: RateTeacherSummary) => void = () => {};

  build() {
    Column({ space: 8 }) {
      ShuYoSectionTitle({
        title: `相关教师（${this.teachers.length}）`,
        accentHex: this.accentHex
      })
      Scroll() {
        Row({ space: 10 }) {
          ForEach(this.teachers, (t: RateTeacherSummary) => {
            RateScrollRevealBox({
              fullWidth: false,
              itemKey: `t-${t.id}`,
              isAnimationReduced: this.isAnimationReduced
            }) {
              Column({ space: 4 }) {
                Text(t.name)
                  .fontSize(14)
                  .fontWeight(FontWeight.Bold)
                  .fontColor($r('app.color.text_primary'))
                  .maxLines(1)
                Text(`${t.college || '上海大学'} · ${t.courseCount} 门课`)
                  .fontSize(11)
                  .fontColor($r('app.color.text_secondary'))
                  .maxLines(1)
                if (t.averageScore > 0) {
                  Text(`${t.averageScore.toFixed(1)}/10 · ${t.reviewCount} 评`)
                    .fontSize(11)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.accentHex)
                }
              }
              .width(148)
              .alignItems(HorizontalAlign.Start)
              .padding(12)
              .borderRadius($r('app.float.radius_card'))
              .backgroundColor($r('app.color.card_bg'))
              .shadow(CARD_SHADOW)
              .onClick(() => this.onSelectTeacher(t))
            }
          }, (t: RateTeacherSummary) => `t-${t.id}`)
        }
        .padding({ top: 2, bottom: 8 })
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
    }
    .width('100%')
  }
}

@ComponentV2
export struct RateMyScheduleStrip {
  @Param @Require units: Array<RateUnitItem>;
  @Param @Require collapsed: boolean;
  @Param @Require accentHex: string;
  @Param isAnimationReduced: boolean = false;
  @Event onToggleCollapse: () => void = () => {};
  @Event onSelectUnit: (unit: RateUnitItem) => void = () => {};

  private readonly stripTransition: TransitionEffect = TransitionEffect.OPACITY
    .combine(TransitionEffect.scale({ x: 0.72, y: 0.72, centerY: 0 }))
    .combine(TransitionEffect.translate({ y: -18 }))
    .animation({ curve: curves.springMotion(0.45, 0.78) });

  build() {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Text(AppPrefsService.str($r('app.string.rate_this_term_schedule')))
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

        RateCollapseToggleButton({
          collapsed: this.collapsed,
          accentHex: this.accentHex,
          isAnimationReduced: this.isAnimationReduced,
          onToggle: () => this.onToggleCollapse()
        })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .padding({ top: 4, bottom: 2 })

      if (!this.collapsed) {
        Scroll() {
          Row({ space: 12 }) {
            ForEach(this.units, (unit: RateUnitItem) => {
              RateScrollRevealBox({
                fullWidth: false,
                itemKey: `my-${unit.id}-${unit.myOverall}`,
                isAnimationReduced: this.isAnimationReduced
              }) {
                Column({ space: 6 }) {
                  Row() {
                    Text(`${unit.averageScore.toFixed(1)}`)
                      .fontSize(18)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(this.accentHex)
                    Blank()
                    Text(unit.myOverall > 0 ? $r('app.string.rate_reviewed_badge') : $r('app.string.rate_pending_badge'))
                      .fontSize(11)
                      .fontColor(unit.myOverall > 0 ? '#0D9488' : $r('app.color.text_secondary'))
                  }
                  .width('100%')

                  Text(unit.courseName)
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.text_primary'))
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(`${unit.teacherName} · ${unit.gradingTag}`)
                    .fontSize(12)
                    .fontColor($r('app.color.text_secondary'))
                    .maxLines(1)
                }
                .width(164)
                .alignItems(HorizontalAlign.Start)
                .padding(14)
                .borderRadius($r('app.float.radius_card'))
                .backgroundColor($r('app.color.card_bg'))
                .shadow(CARD_SHADOW)
                .onClick(() => this.onSelectUnit(unit))
              }
            }, (unit: RateUnitItem) => `my-${unit.id}-${unit.myOverall}`)
          }
          .padding({ top: 4, bottom: 10 })
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
        .transition(this.isAnimationReduced ? undefined : this.stripTransition)
      }
    }
    .width('100%')
  }
}

@ComponentV2
export struct RateRecentStrip {
  @Param @Require units: Array<RateUnitItem>;
  @Param @Require collapsed: boolean;
  @Param @Require accentHex: string;
  @Param isAnimationReduced: boolean = false;
  @Event onToggleCollapse: () => void = () => {};
  @Event onSelectUnit: (unit: RateUnitItem) => void = () => {};

  private readonly stripTransition: TransitionEffect = TransitionEffect.OPACITY
    .combine(TransitionEffect.scale({ x: 0.72, y: 0.72, centerY: 0 }))
    .combine(TransitionEffect.translate({ y: -18 }))
    .animation({ curve: curves.springMotion(0.45, 0.78) });

  build() {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Text('最近评价')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

        RateCollapseToggleButton({
          collapsed: this.collapsed,
          accentHex: this.accentHex,
          isAnimationReduced: this.isAnimationReduced,
          onToggle: () => this.onToggleCollapse()
        })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .padding({ top: 4, bottom: 2 })

      if (!this.collapsed) {
        Scroll() {
          Row({ space: 10 }) {
            ForEach(this.units.slice(0, 12), (unit: RateUnitItem) => {
              RateScrollRevealBox({
                fullWidth: false,
                itemKey: `rec-${unit.id}-${unit.reviewCount}`,
                isAnimationReduced: this.isAnimationReduced
              }) {
                Column({ space: 5 }) {
                  Row() {
                    Text(`${unit.averageScore.toFixed(1)}`)
                      .fontSize(16)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(this.accentHex)
                    Blank()
                    Text(`${unit.reviewCount} 评`)
                      .fontSize(11)
                      .fontColor($r('app.color.text_tertiary'))
                  }
                  .width('100%')

                  Text(unit.courseName)
                    .fontSize(13.5)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.text_primary'))
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(unit.teacherName)
                    .fontSize(11.5)
                    .fontColor($r('app.color.text_secondary'))
                    .maxLines(1)
                }
                .width(152)
                .alignItems(HorizontalAlign.Start)
                .padding(12)
                .borderRadius($r('app.float.radius_card'))
                .backgroundColor($r('app.color.card_bg'))
                .shadow(CARD_SHADOW)
                .onClick(() => this.onSelectUnit(unit))
              }
            }, (unit: RateUnitItem) => `rec-${unit.id}-${unit.reviewCount}`)
          }
          .padding({ top: 2, bottom: 8 })
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
        .transition(this.isAnimationReduced ? undefined : this.stripTransition)
      }
    }
    .width('100%')
  }
}
