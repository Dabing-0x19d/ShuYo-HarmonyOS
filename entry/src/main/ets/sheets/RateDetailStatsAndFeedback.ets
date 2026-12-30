import { CARD_SHADOW } from '../common/ShuYoTheme';
import { ImmersiveSelect } from '../components/ImmersiveSelect';
import { RateUnitItem } from '../model/ShuYoModels';
import { RateLiveStatSummary, RateStatOptionItem } from '../services/CourseReviewApiService';

@ComponentV2
export struct RateTeacherCoursesCard {
  @Param @Require teacherName: string;
  @Param @Require currentUnitId: string;
  @Param @Require teacherUnits: Array<RateUnitItem>;
  @Param @Require loading: boolean;
  @Param @Require accentHex: string;
  @Event onSelectUnit: (unit: RateUnitItem) => void = () => {};

  build() {
    Column({ space: 8 }) {
      Text(`${this.teacherName} 开设课程（${this.teacherUnits.length}）`)
        .fontSize(13)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary'))

      if (this.loading) {
        Row({ space: 8 }) {
          LoadingProgress().width(16).height(16).color(this.accentHex)
          Text('正在加载该教师全部课程…')
            .fontSize(12)
            .fontColor($r('app.color.text_secondary'))
        }
      } else if (this.teacherUnits.length === 0) {
        Text('暂无更多课程记录')
          .fontSize(12)
          .fontColor($r('app.color.text_secondary'))
      } else {
        ForEach(this.teacherUnits, (tu: RateUnitItem) => {
          Row({ space: 8 }) {
            Column({ space: 2 }) {
              Text(tu.courseName)
                .fontSize(13)
                .fontWeight(tu.id === this.currentUnitId ? FontWeight.Bold : FontWeight.Medium)
                .fontColor(tu.id === this.currentUnitId ? this.accentHex : $r('app.color.text_primary'))
              Text(`${tu.college} · ${tu.reviewCount} 人评价`)
                .fontSize(11)
                .fontColor($r('app.color.text_secondary'))
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)

            Text(`${tu.averageScore.toFixed(1)} 分`)
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.accentHex)
          }
          .width('100%')
          .padding(10)
          .borderRadius(12)
          .backgroundColor($r('app.color.surface_subtle'))
          .onClick(() => this.onSelectUnit(tu))
        }, (tu: RateUnitItem) => `tu-${tu.id}`)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(14)
    .borderRadius($r('app.float.radius_card'))
    .backgroundColor($r('app.color.sheet_card_bg'))
    .shadow(CARD_SHADOW)
  }
}

@ComponentV2
export struct RateLiveStatsCard {
  @Param @Require unitId: string;
  @Param @Require liveStats: Array<RateLiveStatSummary>;
  @Param @Require accentHex: string;

  build() {
    Column({ space: 10 }) {
      Text($r('app.string.rate_live_stats'))
        .fontSize(14)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary'))
      ForEach(this.liveStats, (st: RateLiveStatSummary) => {
        Column({ space: 4 }) {
          Row() {
            Text(st.title).fontSize(13).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
            Blank()
            Text(`${st.answered} 人作答`).fontSize(11).fontColor($r('app.color.text_tertiary'))
          }
          .width('100%')

          ForEach(st.options, (op: RateStatOptionItem) => {
            Row({ space: 8 }) {
              Text(op.label).fontSize(12).fontColor($r('app.color.text_secondary')).width(92).maxLines(1)
              Progress({ value: op.percent, total: 100, type: ProgressType.Linear })
                .layoutWeight(1)
                .color(op.isTop ? this.accentHex : '#94A3B8')
              Text(`${op.percent}%`)
                .fontSize(11)
                .fontColor(op.isTop ? this.accentHex : $r('app.color.text_secondary'))
                .width(36)
                .textAlign(TextAlign.End)
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
          }, (op: RateStatOptionItem) => `${st.title}-${op.label}`)
        }
        .width('100%')
      }, (st: RateLiveStatSummary) => `${this.unitId}-${st.title}`)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(14)
    .borderRadius($r('app.float.radius_card'))
    .backgroundColor($r('app.color.sheet_card_bg'))
    .shadow(CARD_SHADOW)
  }
}

@ComponentV2
export struct RateUnitFeedbackCard {
  @Param @Require expanded: boolean;
  @Param @Require feedbackLabels: Array<string>;
  @Param @Require feedbackKindIdx: number;
  @Param @Require feedbackContent: string;
  @Param @Require isSubmitting: boolean;
  @Param @Require accentHex: string;
  @Param @Require immersiveEnabled: boolean;
  @Param @Require isDark: boolean;

  @Event onToggleExpand: () => void = () => {};
  @Event onChangeKind: (idx: number) => void = () => {};
  @Event onChangeContent: (val: string) => void = () => {};
  @Event onSubmit: () => void = () => {};

  build() {
    Column({ space: 10 }) {
      Row() {
        Text('课程或教师信息有误？提交勘误反馈')
          .fontSize(13)
          .fontColor($r('app.color.text_secondary'))
          .layoutWeight(1)
        Text(this.expanded ? '收起' : '反馈')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.accentHex)
      }
      .width('100%')
      .onClick(() => this.onToggleExpand())

      if (this.expanded) {
        Column({ space: 10 }) {
          Row() {
            Text('反馈类型')
              .fontSize(13)
              .fontColor($r('app.color.text_secondary'))
              .layoutWeight(1)
            ImmersiveSelect({
              options: this.feedbackLabels,
              selectedIndex: this.feedbackKindIdx,
              accentHex: this.accentHex,
              immersiveEnabled: this.immersiveEnabled,
              isDark: this.isDark,
              compact: true,
              onSelectIndex: (idx: number) => this.onChangeKind(idx)
            })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
          .clip(false)

          TextArea({ text: this.feedbackContent, placeholder: '描述需要更正的课程名、教师名或学分等信息…' })
            .height(76)
            .borderRadius($r('app.float.radius_item'))
            .backgroundColor($r('app.color.surface_subtle'))
            .fontColor($r('app.color.text_primary'))
            .fontSize(13)
            .onChange((v: string) => this.onChangeContent(v))

          Button(this.isSubmitting ? '提交中…' : '提交纠错')
            .width('100%')
            .height(38)
            .borderRadius($r('app.float.radius_pill'))
            .backgroundColor(this.accentHex)
            .fontColor(Color.White)
            .fontSize(13)
            .enabled(!this.isSubmitting)
            .onClick(() => this.onSubmit())
        }
        .width('100%')
        .clip(false)
      }
    }
    .width('100%')
    .padding(14)
    .borderRadius($r('app.float.radius_card'))
    .backgroundColor($r('app.color.sheet_card_bg'))
    .shadow(CARD_SHADOW)
    .clip(false)
  }
}
