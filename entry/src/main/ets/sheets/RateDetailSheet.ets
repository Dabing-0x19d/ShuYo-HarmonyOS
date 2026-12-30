import { curves } from '@kit.ArkUI';
import { CARD_SHADOW } from '../common/ShuYoTheme';
import { ImmersiveSelect } from '../components/ImmersiveSelect';
import { ImmersiveSlider } from '../components/ImmersiveSlider';
import { RateUnitItem } from '../model/ShuYoModels';
import { AppPrefsService } from '../services/AppPrefsService';
import {
  CourseReviewApiService,
  RateLiveStatSummary,
  RateQuestionMeta
} from '../services/CourseReviewApiService';
import {
  RateLiveStatsCard,
  RateTeacherCoursesCard,
  RateUnitFeedbackCard
} from './RateDetailStatsAndFeedback';
import { RateDetailQuestionsCard } from './RateDetailQuestionsCard';
import { CourseReviewStudentApi, MyReviewDetailData, RateReviewSaveResult } from '../services/CourseReviewStudentApi';
import { ShuYoBackendService } from '../services/ShuYoBackendService';

const DETAIL_FEEDBACK_KEYS: Array<string> = ['data_error', 'missing_course', 'duplicate', 'other'];
const DETAIL_FEEDBACK_LABELS: Array<string> = ['信息有误', '缺少课程/教师', '重复条目', '其他建议'];

/**
 * 课评详情与全维度官方问卷弹窗（bindSheet）：
 * - 单选维度全部统一采用项目 ImmersiveSelect 沉浸选择组件（含「暂不填写」可清空选填）
 * - 多选维度支持 maxSelections 上限校验；总评明确对齐 ShuYo 1~5 星（6~10 分制）
 * - 支持切换同课授课教师（ImmersiveSelect）、展开教师全部课程、直接针对当前课程提交勘误反馈
 */
@ComponentV2
export struct RateDetailSheetContent {
  @Param @Require unit: RateUnitItem;
  @Param accentHex: string = '#1668DC';
  @Param immersiveEnabled: boolean = true;
  @Param isDark: boolean = false;
  @Param isAnimationReduced: boolean = false;
  @Event onSubmitReview: (
    unitId: string,
    overall: number,
    grading: string,
    tags: Array<string>,
    singleAnswers?: Record<string, string>,
    multiAnswers?: Record<string, Array<string>>
  ) => void = () => {};
  @Event onDeleteReview: (unitId: string) => void = () => {};
  @Event onNotify: (title: string, msg: string) => void = () => {};

  private readonly panelTransition: TransitionEffect = TransitionEffect.OPACITY
    .combine(TransitionEffect.translate({ y: -8 }));

  @Local activeUnit: RateUnitItem | undefined = undefined;
  @Local siblingUnits: Array<RateUnitItem> = [];
  @Local overallValue: number = 4;
  @Local hasExistingCloudReview: boolean = false;
  @Local questions: Array<RateQuestionMeta> = [];
  @Local singleAnswers: Record<string, string> = {};
  @Local multiAnswers: Record<string, Array<string>> = {};
  @Local answerRev: number = 0;
  @Local liveStats: Array<RateLiveStatSummary> = [];
  @Local teacherUnits: Array<RateUnitItem> = [];
  @Local showTeacherPanel: boolean = false;
  @Local loadingTeacherPanel: boolean = false;
  @Local showFeedbackPanel: boolean = false;
  @Local feedbackKindIdx: number = 0;
  @Local feedbackContent: string = '';
  @Local isSubmittingFeedback: boolean = false;

  aboutToAppear(): void {
    this.activeUnit = this.unit;
    void this.initDetailForUnit(this.unit);
  }

  private currentUnit(): RateUnitItem {
    return this.activeUnit ?? this.unit;
  }

  private animateToggle(action: () => void): void {
    if (this.isAnimationReduced) {
      action();
      return;
    }
    this.getUIContext().animateTo({ curve: curves.springMotion(0.38, 0.88) }, action);
  }

  private async initDetailForUnit(target: RateUnitItem): Promise<void> {
    this.activeUnit = target;
    this.overallValue = target.myOverall > 0 ? target.myOverall : 4;
    this.hasExistingCloudReview = target.myOverall > 0;
    this.singleAnswers = {};
    this.multiAnswers = {};
    this.liveStats = [];
    this.answerRev++;

    const qs: Array<RateQuestionMeta> = await CourseReviewApiService.fetchQuestions();
    this.questions = qs.filter((q: RateQuestionMeta) => q.key !== 'overall' && q.options.length > 0);

    if (!target.id.startsWith('u_')) {
      const units: Array<RateUnitItem> = await CourseReviewApiService.fetchCourseDetail(target.courseCode);
      this.siblingUnits = units;
      if (units.length > 0) {
        this.activeUnit = units[0];
        await this.loadUnitLiveData(units[0]);
      }
      return;
    }

    const courseUnitsPromise = CourseReviewApiService.fetchCourseDetail(target.courseCode);
    await this.loadUnitLiveData(target);
    const siblings: Array<RateUnitItem> = await courseUnitsPromise;
    if (siblings.length > 1) {
      this.siblingUnits = siblings;
    }
  }

  private async toggleTeacherCourses(): Promise<void> {
    if (this.showTeacherPanel) {
      this.animateToggle(() => {
        this.showTeacherPanel = false;
      });
      return;
    }
    this.animateToggle(() => {
      this.showTeacherPanel = true;
    });
    this.loadingTeacherPanel = true;
    try {
      const cur: RateUnitItem = this.currentUnit();
      const tid: string = cur.teacherId ?? '';
      let list: Array<RateUnitItem> = tid.length > 0
        ? await CourseReviewApiService.fetchTeacherDetail(tid)
        : [];
      if (list.length === 0 && cur.teacherName.length > 0) {
        const searched: Array<RateUnitItem> = await CourseReviewApiService.searchUnits(cur.teacherName);
        list = searched.filter((u: RateUnitItem) => u.teacherName === cur.teacherName);
      }
      this.teacherUnits = list;
    } finally {
      this.loadingTeacherPanel = false;
    }
  }

  private async loadUnitLiveData(target: RateUnitItem): Promise<void> {
    if (!target.id.startsWith('u_')) {
      return;
    }
    const stats: Array<RateLiveStatSummary> = await CourseReviewApiService.fetchUnitStats(target.id);
    if (this.currentUnit().id === target.id) {
      this.liveStats = stats;
    }
    const token: string = ShuYoBackendService.getStudentToken();
    if (token.length > 0) {
      const mine: MyReviewDetailData | undefined = await CourseReviewStudentApi.fetchMyReviewDetail(token, target.id);
      if (mine !== undefined && mine.overall > 0 && this.currentUnit().id === target.id) {
        this.overallValue = mine.overall;
        this.hasExistingCloudReview = true;
        this.singleAnswers = mine.singleAnswers;
        this.multiAnswers = mine.multiAnswers;
        this.answerRev++;
      }
    }
  }

  private siblingLabels(): Array<string> {
    return this.siblingUnits.map((s: RateUnitItem) => `${s.teacherName}（${s.averageScore.toFixed(1)}分）`);
  }

  private currentSiblingIndex(): number {
    const curId: string = this.currentUnit().id;
    for (let i = 0; i < this.siblingUnits.length; i++) {
      if (this.siblingUnits[i].id === curId) {
        return i;
      }
    }
    return 0;
  }

  private setSingleAnswerByIndex(q: RateQuestionMeta, idx: number): void {
    const nextMap: Record<string, string> = {};
    const keys: Array<string> = Object.keys(this.singleAnswers);
    for (let i = 0; i < keys.length; i++) {
      nextMap[keys[i]] = this.singleAnswers[keys[i]];
    }
    if (idx <= 0 || idx > q.options.length) {
      nextMap[q.key] = '';
    } else {
      nextMap[q.key] = q.options[idx - 1].value;
    }
    this.singleAnswers = nextMap;
    this.answerRev++;
  }

  private toggleMultiOption(q: RateQuestionMeta, optValue: string): void {
    const nextMap: Record<string, Array<string>> = {};
    const keys: Array<string> = Object.keys(this.multiAnswers);
    for (let i = 0; i < keys.length; i++) {
      nextMap[keys[i]] = this.multiAnswers[keys[i]];
    }
    const cur: Array<string> = nextMap[q.key] !== undefined ? [...nextMap[q.key]] : [];
    const idx: number = cur.indexOf(optValue);
    if (idx >= 0) {
      cur.splice(idx, 1);
    } else {
      if (q.maxSelections > 0 && cur.length >= q.maxSelections) {
        this.onNotify(q.title, `最多选择 ${q.maxSelections} 项`);
        return;
      }
      cur.push(optValue);
    }
    nextMap[q.key] = cur;
    this.multiAnswers = nextMap;
    this.answerRev++;
  }

  private async submitUnitFeedback(): Promise<void> {
    if (this.isSubmittingFeedback) {
      return;
    }
    const token: string = ShuYoBackendService.getStudentToken();
    if (token.length === 0) {
      this.onNotify('课评纠错', '请先在设置中完成 ShuYo 学生身份认证');
      return;
    }
    const text: string = this.feedbackContent.trim();
    if (text.length < 4) {
      this.onNotify('课评纠错', '请至少输入 4 个字的说明');
      return;
    }
    this.isSubmittingFeedback = true;
    try {
      const cur: RateUnitItem = this.currentUnit();
      const kind: string = DETAIL_FEEDBACK_KEYS[this.feedbackKindIdx] ?? 'data_error';
      const unitId: string = cur.id.startsWith('u_') ? cur.id : '';
      const courseId: string = unitId.length === 0 ? cur.courseCode : '';
      const res: RateReviewSaveResult = await CourseReviewStudentApi.submitRateFeedback(
        token,
        kind,
        text,
        unitId,
        courseId
      );
      this.onNotify('课评纠错', res.message);
      if (res.ok) {
        this.feedbackContent = '';
        this.animateToggle(() => {
          this.showFeedbackPanel = false;
        });
      }
    } finally {
      this.isSubmittingFeedback = false;
    }
  }

  private overallLabel(score: number): string {
    const keys: Array<Resource> = [
      $r('app.string.rate_score_4'),
      $r('app.string.rate_score_1'),
      $r('app.string.rate_score_2'),
      $r('app.string.rate_score_3'),
      $r('app.string.rate_score_4'),
      $r('app.string.rate_score_5')
    ];
    return AppPrefsService.str(keys[score] ?? keys[4]);
  }

  build() {
    Scroll() {
      Column({ space: 14 }) {
        // 若该课程有多位授课教师，使用项目 ImmersiveSelect 一键切换
        if (this.siblingUnits.length > 1) {
          Row({ space: 10 }) {
            Text(`授课教师（${this.siblingUnits.length} 位）`)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
              .layoutWeight(1)

            ImmersiveSelect({
              options: this.siblingLabels(),
              selectedIndex: this.currentSiblingIndex(),
              accentHex: this.accentHex,
              immersiveEnabled: this.immersiveEnabled,
              isDark: this.isDark,
              compact: true,
              onSelectIndex: (idx: number) => {
                const picked: RateUnitItem | undefined = this.siblingUnits[idx];
                if (picked !== undefined && picked.id !== this.currentUnit().id) {
                  this.activeUnit = picked;
                  this.overallValue = picked.myOverall > 0 ? picked.myOverall : 4;
                  this.hasExistingCloudReview = picked.myOverall > 0;
                  this.singleAnswers = {};
                  this.multiAnswers = {};
                  this.liveStats = [];
                  this.answerRev++;
                  void this.loadUnitLiveData(picked);
                }
              }
            })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
          .padding({ left: 14, right: 14, top: 10, bottom: 10 })
          .borderRadius($r('app.float.radius_card'))
          .backgroundColor($r('app.color.sheet_card_bg'))
          .shadow(CARD_SHADOW)
          .clip(false)
        }

        // 综合评分概览（对齐 ShuYo 10 分制与评价份数）
        Row({ space: 14 }) {
          Column({ space: 2 }) {
            Row({ space: 2 }) {
              Text(this.currentUnit().averageScore.toFixed(1))
                .fontSize(30)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.accentHex)
              Text('/ 10')
                .fontSize(11)
                .fontColor($r('app.color.text_tertiary'))
                .margin({ bottom: 4 })
            }
            .alignItems(VerticalAlign.Bottom)
            Text($r('app.string.rate_review_cnt_fmt', this.currentUnit().reviewCount))
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
          }
          .padding({ left: 14, right: 14, top: 10, bottom: 10 })
          .borderRadius(16)
          .backgroundColor($r('app.color.surface_subtle'))

          Column({ space: 5 }) {
            Text(this.currentUnit().courseName)
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_primary'))
            Text($r('app.string.rate_unit_meta_fmt', this.currentUnit().teacherName, this.currentUnit().college, this.currentUnit().credits))
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
            if (this.currentUnit().id.startsWith('u_')) {
              Text(this.showTeacherPanel ? '收起该教师全部课程' : `查看 ${this.currentUnit().teacherName} 全部课程 ›`)
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.accentHex)
                .margin({ top: 2 })
                .onClick(() => {
                  void this.toggleTeacherCourses();
                })
            }
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
        }
        .width('100%')
        .padding(14)
        .borderRadius($r('app.float.radius_card'))
        .backgroundColor($r('app.color.sheet_card_bg'))
        .shadow(CARD_SHADOW)

        if (this.showTeacherPanel) {
          RateTeacherCoursesCard({
            teacherName: this.currentUnit().teacherName,
            currentUnitId: this.currentUnit().id,
            teacherUnits: this.teacherUnits,
            loading: this.loadingTeacherPanel,
            accentHex: this.accentHex,
            onSelectUnit: (tu: RateUnitItem) => {
              this.animateToggle(() => {
                this.showTeacherPanel = false;
              });
              void this.initDetailForUnit(tu);
            }
          })
            .transition(this.panelTransition)
        }

        if (this.liveStats.length > 0) {
          RateLiveStatsCard({
            unitId: this.currentUnit().id,
            liveStats: this.liveStats,
            accentHex: this.accentHex
          })
        }

        // 总体评价（必答 1~5 星，对应 6~10 分）
        Column({ space: 8 }) {
          Row() {
            Text($r('app.string.rate_my_overall'))
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
            Blank()
            Text(`${this.overallValue} 星 · ${this.overallValue + 5} 分（${this.overallLabel(this.overallValue)}）`)
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.accentHex)
          }
          .width('100%')

          ImmersiveSlider({
            value: this.overallValue,
            min: 1,
            max: 5,
            step: 1,
            showSteps: true,
            accentHex: this.accentHex,
            immersiveEnabled: this.immersiveEnabled,
            onValueChange: (val: number) => {
              this.overallValue = Math.round(val);
            }
          })
        }
        .width('100%')
        .padding(14)
        .borderRadius($r('app.float.radius_card'))
        .backgroundColor($r('app.color.sheet_card_bg'))
        .shadow(CARD_SHADOW)
        .clip(false)

        if (this.questions.length > 0) {
          RateDetailQuestionsCard({
            questions: this.questions,
            singleAnswers: this.singleAnswers,
            multiAnswers: this.multiAnswers,
            answerRev: this.answerRev,
            accentHex: this.accentHex,
            immersiveEnabled: this.immersiveEnabled,
            isDark: this.isDark,
            onSelectSingle: (q: RateQuestionMeta, idx: number) => this.setSingleAnswerByIndex(q, idx),
            onToggleMulti: (q: RateQuestionMeta, value: string) => this.toggleMultiOption(q, value)
          })
        }

        Button(this.hasExistingCloudReview ? $r('app.string.rate_update_btn') : $r('app.string.rate_submit_btn'))
          .width('100%')
          .height(44)
          .borderRadius(22)
          .backgroundColor(this.accentHex)
          .fontColor(Color.White)
          .fontWeight(FontWeight.Medium)
          .onClick(() => {
            const target: RateUnitItem = this.currentUnit();
            this.onSubmitReview(
              target.id,
              this.overallValue,
              this.singleAnswers['grading'] ?? '',
              this.multiAnswers['teacher_tags'] ?? [],
              this.singleAnswers,
              this.multiAnswers
            );
          })

        if (this.hasExistingCloudReview && this.currentUnit().id.startsWith('u_')) {
          Button($r('app.string.rate_delete_btn'))
            .width('100%')
            .height(40)
            .borderRadius(20)
            .backgroundColor('#FEE2E2')
            .fontColor('#DC2626')
            .fontWeight(FontWeight.Medium)
            .onClick(() => this.onDeleteReview(this.currentUnit().id))
        }

        RateUnitFeedbackCard({
          expanded: this.showFeedbackPanel,
          feedbackLabels: DETAIL_FEEDBACK_LABELS,
          feedbackKindIdx: this.feedbackKindIdx,
          feedbackContent: this.feedbackContent,
          isSubmitting: this.isSubmittingFeedback,
          accentHex: this.accentHex,
          immersiveEnabled: this.immersiveEnabled,
          isDark: this.isDark,
          onToggleExpand: () => {
            this.animateToggle(() => {
              this.showFeedbackPanel = !this.showFeedbackPanel;
            });
          },
          onChangeKind: (idx: number) => {
            this.feedbackKindIdx = idx;
          },
          onChangeContent: (v: string) => {
            this.feedbackContent = v;
          },
          onSubmit: () => {
            void this.submitUnitFeedback();
          }
        })
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 4, bottom: 28 })
      .clip(false)
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .nestedScroll({
      scrollForward: NestedScrollMode.PARENT_FIRST,
      scrollBackward: NestedScrollMode.SELF_FIRST
    })
  }
}
