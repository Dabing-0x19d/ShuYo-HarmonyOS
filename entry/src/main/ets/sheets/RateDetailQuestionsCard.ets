import { LengthMetrics } from '@kit.ArkUI';
import { CARD_SHADOW } from '../common/ShuYoTheme';
import { ImmersiveSelect } from '../components/ImmersiveSelect';
import { RateQuestionMeta, RateQuestionOption } from '../services/CourseReviewApiService';

@ComponentV2
export struct RateDetailQuestionsCard {
  @Param @Require questions: Array<RateQuestionMeta>;
  @Param @Require singleAnswers: Record<string, string>;
  @Param @Require multiAnswers: Record<string, Array<string>>;
  @Param @Require answerRev: number;
  @Param @Require accentHex: string;
  @Param @Require immersiveEnabled: boolean;
  @Param @Require isDark: boolean;

  @Event onSelectSingle: (q: RateQuestionMeta, idx: number) => void = () => {};
  @Event onToggleMulti: (q: RateQuestionMeta, value: string) => void = () => {};

  private singleSelectOptions(q: RateQuestionMeta): Array<string> {
    const out: Array<string> = ['未选择'];
    for (let i = 0; i < q.options.length; i++) {
      out.push(q.options[i].label);
    }
    return out;
  }

  private singleSelectIndex(q: RateQuestionMeta): number {
    const current: string = this.singleAnswers[q.key] ?? '';
    if (current.length === 0) {
      return 0;
    }
    for (let i = 0; i < q.options.length; i++) {
      if (q.options[i].value === current) {
        return i + 1;
      }
    }
    return 0;
  }

  private isMultiSelected(q: RateQuestionMeta, value: string): boolean {
    const arr: Array<string> = this.multiAnswers[q.key] ?? [];
    return arr.indexOf(value) >= 0;
  }

  build() {
    Column({ space: 10 }) {
      ForEach(this.questions, (q: RateQuestionMeta, qIdx: number) => {
        if (!q.multi) {
          Column({ space: 8 }) {
            if (qIdx > 0) {
              Divider().color($r('app.color.divider_color'))
            }
            Row({ space: 10 }) {
              Column({ space: 2 }) {
                Text(q.title)
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.text_primary'))
                Text('单选 · 选填')
                  .fontSize(11)
                  .fontColor($r('app.color.text_tertiary'))
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              ImmersiveSelect({
                options: this.singleSelectOptions(q),
                selectedIndex: this.singleSelectIndex(q),
                accentHex: this.accentHex,
                immersiveEnabled: this.immersiveEnabled,
                isDark: this.isDark,
                compact: true,
                onSelectIndex: (idx: number) => this.onSelectSingle(q, idx)
              })
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
            .padding({ top: 4, bottom: 4 })
            .clip(false)
          }
          .width('100%')
          .clip(false)
        } else {
          Column({ space: 8 }) {
            if (qIdx > 0) {
              Divider().color($r('app.color.divider_color'))
            }
            Row() {
              Text(q.title)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
              Blank()
              Text(q.maxSelections > 0 ? `多选 · 最多 ${q.maxSelections} 项` : '多选 · 选填')
                .fontSize(11)
                .fontColor($r('app.color.text_tertiary'))
            }
            .width('100%')

            Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
              ForEach(q.options, (opt: RateQuestionOption) => {
                Text(opt.label)
                  .fontSize(12)
                  .fontColor(this.isMultiSelected(q, opt.value) ? Color.White : $r('app.color.text_primary'))
                  .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                  .borderRadius(16)
                  .backgroundColor(this.isMultiSelected(q, opt.value) ? this.accentHex : $r('app.color.surface_subtle'))
                  .onClick(() => this.onToggleMulti(q, opt.value))
              }, (opt: RateQuestionOption) => `${q.key}-${opt.value}-${this.answerRev}`)
            }
            .width('100%')
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding({ top: 4, bottom: 4 })
        }
      }, (q: RateQuestionMeta) => `${q.key}-${this.answerRev}`)
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 10, bottom: 10 })
    .borderRadius($r('app.float.radius_card'))
    .backgroundColor($r('app.color.sheet_card_bg'))
    .shadow(CARD_SHADOW)
    .clip(false)
  }
}
