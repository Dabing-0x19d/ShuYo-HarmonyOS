import { CARD_SHADOW } from '../common/ShuYoTheme';
import { ImmersiveSelect } from '../components/ImmersiveSelect';
import { RateUnitItem } from '../model/ShuYoModels';
import {
  CourseReviewStudentApi,
  RateFeedbackItem,
  RateReviewSaveResult
} from '../services/CourseReviewStudentApi';
import { ShuYoBackendService } from '../services/ShuYoBackendService';

interface FeedbackKindOption {
  key: string;
  label: string;
}

const FEEDBACK_KINDS: Array<FeedbackKindOption> = [
  { key: 'data_error', label: '信息有误' },
  { key: 'missing_course', label: '缺少课程/教师' },
  { key: 'duplicate', label: '重复条目' },
  { key: 'other', label: '其他建议' }
];

const FEEDBACK_KIND_LABELS: Array<string> = FEEDBACK_KINDS.map((k: FeedbackKindOption) => k.label);

/**
 * 课评学生中心弹窗（bindSheet）：
 * - Tab 0：我的评价列表（支持点击编辑、快捷删除）
 * - Tab 1：课评勘误反馈（反馈类型单选统一使用项目 ImmersiveSelect）
 */
@ComponentV2
export struct RateStudentCenterSheetContent {
  @Param initialTab: number = 0;
  @Param @Require accentHex: string;
  @Param immersiveEnabled: boolean = true;
  @Param isDark: boolean = false;
  @Param bottomInsetVp: number = 0;
  @Event onSelectUnit: (unit: RateUnitItem) => void = () => {};
  @Event onNotify: (title: string, msg: string) => void = () => {};

  @Local activeTab: number = 0;
  @Local isLoading: boolean = false;
  @Local myReviews: Array<RateUnitItem> = [];
  @Local feedbackList: Array<RateFeedbackItem> = [];
  @Local selectedKindIdx: number = 0;
  @Local feedbackText: string = '';
  @Local isSubmitting: boolean = false;

  aboutToAppear(): void {
    this.activeTab = this.initialTab === 1 ? 1 : 0;
    void this.loadActiveTabData();
  }

  private token(): string {
    return ShuYoBackendService.getStudentToken();
  }

  private async loadActiveTabData(): Promise<void> {
    const tk: string = this.token();
    if (tk.length === 0) {
      return;
    }
    this.isLoading = true;
    try {
      if (this.activeTab === 0) {
        this.myReviews = await CourseReviewStudentApi.fetchMyReviews(tk);
      } else {
        this.feedbackList = await CourseReviewStudentApi.listRateFeedback(tk);
      }
    } finally {
      this.isLoading = false;
    }
  }

  private async handleDeleteMyReview(unit: RateUnitItem): Promise<void> {
    const tk: string = this.token();
    if (tk.length === 0 || !unit.id.startsWith('u_')) {
      return;
    }
    const res: RateReviewSaveResult = await CourseReviewStudentApi.deleteReview(tk, unit.id);
    this.onNotify('我的评价', res.message);
    if (res.ok) {
      await this.loadActiveTabData();
    }
  }

  private async handleSubmitFeedback(): Promise<void> {
    const tk: string = this.token();
    if (tk.length === 0) {
      this.onNotify('课评勘误', '请先在设置中完成 ShuYo 学生身份认证');
      return;
    }
    const content: string = this.feedbackText.trim();
    if (content.length < 4) {
      this.onNotify('课评勘误', '请至少输入 4 个字的反馈说明');
      return;
    }
    this.isSubmitting = true;
    try {
      const kind: string = FEEDBACK_KINDS[this.selectedKindIdx]?.key ?? 'data_error';
      const res: RateReviewSaveResult = await CourseReviewStudentApi.submitRateFeedback(tk, kind, content);
      this.onNotify('课评勘误', res.message);
      if (res.ok) {
        this.feedbackText = '';
        await this.loadActiveTabData();
      }
    } finally {
      this.isSubmitting = false;
    }
  }

  private async handleCloseTicket(id: string): Promise<void> {
    const tk: string = this.token();
    if (tk.length === 0 || id.length === 0) {
      return;
    }
    const ok: boolean = await CourseReviewStudentApi.closeRateFeedback(tk, id);
    this.onNotify('课评勘误', ok ? '已关闭该条反馈' : '关闭失败，请稍后重试');
    if (ok) {
      await this.loadActiveTabData();
    }
  }

  private kindLabelOf(kindKey: string): string {
    for (let i = 0; i < FEEDBACK_KINDS.length; i++) {
      if (FEEDBACK_KINDS[i].key === kindKey) {
        return FEEDBACK_KINDS[i].label;
      }
    }
    return kindKey.length > 0 ? kindKey : '反馈';
  }

  build() {
    Scroll() {
      Column({ space: 14 }) {
        // 顶部双栏切换胶囊
        Row({ space: 6 }) {
          Button('我的评价')
            .layoutWeight(1)
            .height(36)
            .fontSize(13)
            .fontWeight(this.activeTab === 0 ? FontWeight.Bold : FontWeight.Medium)
            .fontColor(this.activeTab === 0 ? Color.White : $r('app.color.text_secondary'))
            .backgroundColor(this.activeTab === 0 ? this.accentHex : Color.Transparent)
            .borderRadius($r('app.float.radius_pill'))
            .onClick(() => {
              this.activeTab = 0;
              void this.loadActiveTabData();
            })

          Button('勘误反馈')
            .layoutWeight(1)
            .height(36)
            .fontSize(13)
            .fontWeight(this.activeTab === 1 ? FontWeight.Bold : FontWeight.Medium)
            .fontColor(this.activeTab === 1 ? Color.White : $r('app.color.text_secondary'))
            .backgroundColor(this.activeTab === 1 ? this.accentHex : Color.Transparent)
            .borderRadius($r('app.float.radius_pill'))
            .onClick(() => {
              this.activeTab = 1;
              void this.loadActiveTabData();
            })
        }
        .width('100%')
        .padding(4)
        .borderRadius($r('app.float.radius_pill'))
        .backgroundColor($r('app.color.sheet_card_bg'))
        .shadow(CARD_SHADOW)

        if (this.token().length === 0) {
          Column({ space: 8 }) {
            SymbolGlyph($r('sys.symbol.checkmark_shield'))
              .fontSize(28)
              .fontColor([this.accentHex])
            Text('请先登录校园账号并在「设置 → ShuYo 学生身份认证」完成认证后使用')
              .fontSize(13)
              .fontColor($r('app.color.text_secondary'))
              .textAlign(TextAlign.Center)
          }
          .width('100%')
          .padding(24)
          .borderRadius($r('app.float.radius_card'))
          .backgroundColor($r('app.color.sheet_card_bg'))
        } else if (this.activeTab === 0) {
          if (this.isLoading) {
            Row() {
              LoadingProgress().width(28).height(28).color(this.accentHex)
            }
            .width('100%')
            .justifyContent(FlexAlign.Center)
            .padding(24)
          } else if (this.myReviews.length === 0) {
            Text('你还没有提交过云端课评，点击任意课程卡片即可评价')
              .fontSize(13)
              .fontColor($r('app.color.text_secondary'))
              .textAlign(TextAlign.Center)
              .width('100%')
              .padding(28)
              .borderRadius($r('app.float.radius_card'))
              .backgroundColor($r('app.color.sheet_card_bg'))
          } else {
            Column({ space: 10 }) {
              ForEach(this.myReviews, (unit: RateUnitItem) => {
                Row({ space: 8 }) {
                  Column({ space: 3 }) {
                    Text(unit.courseName)
                      .fontSize(14)
                      .fontWeight(FontWeight.Medium)
                      .fontColor($r('app.color.text_primary'))
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                    Text(`${unit.teacherName} · 综合 ${unit.averageScore.toFixed(1)}/10 · 我的 ${unit.myOverall + 5} 分`)
                      .fontSize(12)
                      .fontColor($r('app.color.text_secondary'))
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                  }
                  .layoutWeight(1)
                  .alignItems(HorizontalAlign.Start)
                  .onClick(() => this.onSelectUnit(unit))

                  Text('修改')
                    .fontSize(12)
                    .fontColor(this.accentHex)
                    .padding({ left: 8, right: 8, top: 5, bottom: 5 })
                    .borderRadius(12)
                    .backgroundColor($r('app.color.surface_subtle'))
                    .onClick(() => this.onSelectUnit(unit))

                  Text('删除')
                    .fontSize(12)
                    .fontColor('#DC2626')
                    .padding({ left: 8, right: 8, top: 5, bottom: 5 })
                    .borderRadius(12)
                    .backgroundColor('#FEE2E2')
                    .onClick(() => {
                      void this.handleDeleteMyReview(unit);
                    })
                }
                .width('100%')
                .padding(14)
                .borderRadius($r('app.float.radius_item'))
                .backgroundColor($r('app.color.sheet_card_bg'))
              }, (unit: RateUnitItem) => `mine-${unit.id}-${unit.myOverall}`)
            }
            .width('100%')
          }
        } else {
          // 勘误反馈表单（单选使用项目 ImmersiveSelect）
          Column({ space: 10 }) {
            Row({ space: 10 }) {
              Text('反馈类型')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
                .layoutWeight(1)

              ImmersiveSelect({
                options: FEEDBACK_KIND_LABELS,
                selectedIndex: this.selectedKindIdx,
                accentHex: this.accentHex,
                immersiveEnabled: this.immersiveEnabled,
                isDark: this.isDark,
                compact: true,
                onSelectIndex: (idx: number) => {
                  this.selectedKindIdx = idx;
                }
              })
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
            .padding({ top: 2, bottom: 2 })
            .clip(false)

            TextArea({ text: this.feedbackText, placeholder: '请描述需要勘误的课程名、教师名或缺失信息…' })
              .height(88)
              .borderRadius($r('app.float.radius_item'))
              .backgroundColor($r('app.color.surface_subtle'))
              .fontColor($r('app.color.text_primary'))
              .fontSize(13)
              .onChange((v: string) => {
                this.feedbackText = v;
              })

            Button(this.isSubmitting ? '提交中…' : '提交勘误反馈')
              .width('100%')
              .height(40)
              .borderRadius($r('app.float.radius_pill'))
              .backgroundColor(this.accentHex)
              .fontColor(Color.White)
              .fontSize(14)
              .enabled(!this.isSubmitting)
              .onClick(() => {
                void this.handleSubmitFeedback();
              })
          }
          .width('100%')
          .padding(14)
          .borderRadius($r('app.float.radius_card'))
          .backgroundColor($r('app.color.sheet_card_bg'))
          .shadow(CARD_SHADOW)
          .clip(false)

          // 历史反馈列表
          if (this.feedbackList.length > 0) {
            Column({ space: 8 }) {
              ForEach(this.feedbackList, (item: RateFeedbackItem) => {
                Column({ space: 6 }) {
                  Row() {
                    Text(this.kindLabelOf(item.kind))
                      .fontSize(12)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.accentHex)
                    Blank()
                    Text(item.status === 'closed' ? '已关闭' : '处理中')
                      .fontSize(11)
                      .fontColor(item.status === 'closed' ? $r('app.color.text_tertiary') : '#0D9488')
                  }
                  .width('100%')

                  Text(item.content)
                    .fontSize(13)
                    .fontColor($r('app.color.text_primary'))
                    .width('100%')

                  if (item.reply.length > 0) {
                    Text(`回复：${item.reply}`)
                      .fontSize(12)
                      .fontColor($r('app.color.text_secondary'))
                      .width('100%')
                  }

                  if (item.status !== 'closed' && item.id.length > 0) {
                    Row() {
                      Blank()
                      Text('关闭工单')
                        .fontSize(12)
                        .fontColor('#DC2626')
                        .onClick(() => {
                          void this.handleCloseTicket(item.id);
                        })
                    }
                    .width('100%')
                  }
                }
                .width('100%')
                .padding(12)
                .borderRadius($r('app.float.radius_item'))
                .backgroundColor($r('app.color.sheet_card_bg'))
              }, (item: RateFeedbackItem) => `${item.id}-${item.status}`)
            }
            .width('100%')
          }
        }
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 6, bottom: Math.max(24, this.bottomInsetVp + 14) })
      .clip(false)
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }
}
