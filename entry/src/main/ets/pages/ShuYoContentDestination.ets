import { AppStorageV2, LengthMetrics } from '@kit.ArkUI';
import { HdsNavDestination, HdsNavDestinationTitleMode } from '@kit.UIDesignKit';
import { AppNavBridge } from '../common/AppNavBridge';
import { MaterialManager } from '../common/MaterialManager';
import { CARD_SHADOW } from '../common/ShuYoTheme';
import { WINDOW_ENV_KEY, WindowEnvState } from '../common/WindowEnvState';
import { ShuYoSectionTitle } from '../components/HdsCardComponents';
import { ImmersiveSelect } from '../components/ImmersiveSelect';
import { SHUYO_STORE_KEY, ShuYoStore } from '../data/ShuYoDemoStore';
import { AppPrefsService } from '../services/AppPrefsService';
import { ShuYoBackendService } from '../services/ShuYoBackendService';
import {
  ClientFeedbackRecord,
  ShuyoContentRecord,
  ShuYoContentBackendService
} from '../services/ShuYoContentBackendService';

interface GuideTipItem {
  id: string;
  tag: string;
  title: string;
  body: string;
  unread: boolean;
}

const FEEDBACK_CAT_LABELS: Array<string> = ['问题反馈', '功能建议', '使用咨询', '其他'];

@Builder
export function ShuYoContentDestinationBuilder() {
  ShuYoContentDestination({
    store: AppStorageV2.connect(ShuYoStore, SHUYO_STORE_KEY, () => new ShuYoStore()) as ShuYoStore,
    env: AppStorageV2.connect(WindowEnvState, WINDOW_ENV_KEY, () => new WindowEnvState()) as WindowEnvState,
    onNotify: (t: string, m: string) => AppNavBridge.notify(t, m)
  })
}

/**
 * 系统通知与使用提示页（对应 ShuYo GitHub shuyo_content_page）。
 */
@ComponentV2
export struct ShuYoContentDestination {
  @Param @Require store: ShuYoStore;
  @Param @Require env: WindowEnvState;
  @Event onNotify: (title: string, msg: string) => void = () => {};

  private readonly scroller: Scroller = new Scroller();
  private navPathStack: NavPathStack | undefined = undefined;
  @Local feedbackCategoryIdx: number = 1;
  @Local feedbackDraft: string = '';
  @Local feedbackContact: string = '';
  @Local isSubmittingFeedback: boolean = false;
  @Local myFeedbackList: Array<ClientFeedbackRecord> = [];
  @Local isLoadingFeedback: boolean = false;
  @Local items: Array<GuideTipItem> = [
    {
      id: 'tip-widget',
      tag: AppPrefsService.str($r('app.string.content_tip1_tag')),
      title: AppPrefsService.str($r('app.string.content_tip1_title')),
      body: AppPrefsService.str($r('app.string.content_tip1_body')),
      unread: true
    },
    {
      id: 'tip-classroom',
      tag: AppPrefsService.str($r('app.string.content_tip2_tag')),
      title: AppPrefsService.str($r('app.string.content_tip2_title')),
      body: AppPrefsService.str($r('app.string.content_tip2_body')),
      unread: true
    },
    {
      id: 'tip-ics',
      tag: AppPrefsService.str($r('app.string.content_tip3_tag')),
      title: AppPrefsService.str($r('app.string.content_tip3_title')),
      body: AppPrefsService.str($r('app.string.content_tip3_body')),
      unread: false
    },
    {
      id: 'tip-login',
      tag: AppPrefsService.str($r('app.string.content_tip4_tag')),
      title: AppPrefsService.str($r('app.string.content_tip4_title')),
      body: AppPrefsService.str($r('app.string.content_tip4_body')),
      unread: false
    }
  ];

  aboutToAppear(): void {
    this.applyReadState();
    void this.loadRemoteContent();
    void this.loadMyFeedback();
  }

  private async loadMyFeedback(): Promise<void> {
    if (ShuYoBackendService.getStudentToken().length === 0) {
      this.myFeedbackList = [];
      return;
    }
    this.isLoadingFeedback = true;
    try {
      this.myFeedbackList = await ShuYoContentBackendService.listStudentFeedback();
    } finally {
      this.isLoadingFeedback = false;
    }
  }

  private async handleCloseFeedback(id: string): Promise<void> {
    const ok: boolean = await ShuYoContentBackendService.closeStudentFeedback(id);
    this.onNotify('意见反馈', ok ? '已关闭该反馈工单' : '关闭失败，请稍后重试');
    if (ok) {
      await this.loadMyFeedback();
    }
  }

  private applyReadState(): void {
    const readIds: Array<string> = AppPrefsService.getReadGuideIds(this.getUIContext().getHostContext());
    if (readIds.length > 0) {
      const readSet: Set<string> = new Set<string>(readIds);
      this.items = this.items.map((it: GuideTipItem): GuideTipItem => ({
        id: it.id,
        tag: it.tag,
        title: it.title,
        body: it.body,
        unread: it.unread && !readSet.has(it.id)
      }));
    }
  }

  private async loadRemoteContent(): Promise<void> {
    const batch: Array<Array<ShuyoContentRecord>> = await Promise.all([
      ShuYoContentBackendService.fetchContentList('announcements'),
      ShuYoContentBackendService.fetchContentList('tips')
    ]);
    const announcements: Array<ShuyoContentRecord> = batch[0];
    const tips: Array<ShuyoContentRecord> = batch[1];
    const combined: Array<ShuyoContentRecord> = [...announcements, ...tips];
    if (combined.length > 0) {
      this.items = combined.map((rec: ShuyoContentRecord): GuideTipItem => ({
        id: rec.id,
        tag: rec.kind === 'announcements'
          ? AppPrefsService.str($r('app.string.content_sys_notice_tag'))
          : AppPrefsService.str($r('app.string.content_tip2_tag')),
        title: rec.title,
        body: rec.plainSummary.length > 0 ? rec.plainSummary : rec.content,
        unread: true
      }));
      this.applyReadState();
    }
  }

  private async handleSubmitFeedback(): Promise<void> {
    if (this.isSubmittingFeedback || this.feedbackDraft.trim().length < 4) {
      this.onNotify(
        AppPrefsService.str($r('app.string.content_feedback_title')),
        AppPrefsService.str($r('app.string.content_feedback_min_len'))
      );
      return;
    }
    this.isSubmittingFeedback = true;
    try {
      const titleLabel: string = FEEDBACK_CAT_LABELS[this.feedbackCategoryIdx] ?? '功能建议';
      const res = await ShuYoContentBackendService.submitFeedback(titleLabel, this.feedbackDraft, this.feedbackContact);
      this.onNotify(AppPrefsService.str($r('app.string.content_feedback_title')), res.message);
      if (res.ok) {
        this.feedbackDraft = '';
        this.feedbackContact = '';
        void this.loadMyFeedback();
      }
    } finally {
      this.isSubmittingFeedback = false;
    }
  }

  private persistReadGuides(): void {
    const readIds: Array<string> = this.items
      .filter((it: GuideTipItem) => !it.unread)
      .map((it: GuideTipItem) => it.id);
    void AppPrefsService.saveReadGuideIds(this.getUIContext().getHostContext(), readIds);
  }

  private markAllRead(): void {
    this.items = this.items.map((it: GuideTipItem): GuideTipItem => ({
      id: it.id,
      tag: it.tag,
      title: it.title,
      body: it.body,
      unread: false
    }));
    this.persistReadGuides();
    this.onNotify(
      AppPrefsService.str($r('app.string.ann_mark_all_read')),
      AppPrefsService.str($r('app.string.content_all_read_msg'))
    );
  }

  build() {
    HdsNavDestination() {
      Scroll(this.scroller) {
        Column({ space: 12 }) {
          ShuYoSectionTitle({
            title: AppPrefsService.str($r('app.string.content_section_title')),
            actionText: AppPrefsService.str($r('app.string.ann_mark_all_read')),
            accentHex: this.store.activeAccentHex,
            onActionClick: () => this.markAllRead()
          })

          ForEach(this.items, (item: GuideTipItem) => {
            Column({ space: 8 }) {
              Row({ space: 8 }) {
                Text(item.tag)
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(Color.White)
                  .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                  .borderRadius($r('app.float.radius_pill'))
                  .backgroundColor(this.store.activeAccentHex)

                if (item.unread) {
                  Column()
                    .width(7)
                    .height(7)
                    .borderRadius(3.5)
                    .backgroundColor('#EF4444')
                }

                Blank()

                Text(item.unread ? $r('app.string.ann_unread') : $r('app.string.ann_read'))
                  .fontSize(11)
                  .fontColor($r('app.color.text_tertiary'))
              }
              .width('100%')

              Text(item.title)
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.text_primary'))
                .width('100%')

              Text(item.body)
                .fontSize(13)
                .lineHeight(20)
                .fontColor($r('app.color.text_secondary'))
                .width('100%')
            }
            .width('100%')
            .padding(16)
            .borderRadius($r('app.float.radius_card'))
            .backgroundColor($r('app.color.card_bg'))
            .shadow(CARD_SHADOW)
            .onClick(() => {
              if (item.unread) {
                this.items = this.items.map((x: GuideTipItem): GuideTipItem =>
                  x.id === item.id
                    ? { id: x.id, tag: x.tag, title: x.title, body: x.body, unread: false }
                    : x
                );
                this.persistReadGuides();
              }
            })
          }, (item: GuideTipItem) => `${item.id}-${item.unread ? 'u' : 'r'}`)

          ShuYoSectionTitle({
            title: AppPrefsService.str($r('app.string.content_feedback_section')),
            accentHex: this.store.activeAccentHex
          })

          Column({ space: 10 }) {
            Row({ space: 10 }) {
              Text('反馈类型')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
                .layoutWeight(1)

              ImmersiveSelect({
                options: FEEDBACK_CAT_LABELS,
                selectedIndex: this.feedbackCategoryIdx,
                accentHex: this.store.activeAccentHex,
                immersiveEnabled: this.store.immersiveEnabled,
                isDark: this.env.isDarkMode,
                compact: true,
                onSelectIndex: (idx: number) => {
                  this.feedbackCategoryIdx = idx;
                }
              })
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
            .padding({ top: 2, bottom: 2 })
            .clip(false)

            TextArea({ text: this.feedbackDraft, placeholder: $r('app.string.content_feedback_ph') })
              .height(84)
              .borderRadius($r('app.float.radius_item'))
              .backgroundColor($r('app.color.surface_subtle'))
              .fontColor($r('app.color.text_primary'))
              .onChange((val: string) => {
                this.feedbackDraft = val;
              })

            TextInput({ text: this.feedbackContact, placeholder: '联系方式（选填，如邮箱或 QQ）' })
              .height(42)
              .borderRadius($r('app.float.radius_item'))
              .backgroundColor($r('app.color.surface_subtle'))
              .fontColor($r('app.color.text_primary'))
              .fontSize(13)
              .onChange((val: string) => {
                this.feedbackContact = val;
              })

            Button(this.isSubmittingFeedback ? $r('app.string.content_submitting') : $r('app.string.content_submit_btn'))
              .width('100%')
              .height(40)
              .borderRadius($r('app.float.radius_pill'))
              .backgroundColor(this.store.activeAccentHex)
              .fontColor(Color.White)
              .fontSize(14)
              .enabled(!this.isSubmittingFeedback)
              .onClick(() => {
                void this.handleSubmitFeedback();
              })
          }
          .width('100%')
          .padding(16)
          .borderRadius($r('app.float.radius_card'))
          .backgroundColor($r('app.color.card_bg'))
          .shadow(CARD_SHADOW)
          .clip(false)

          if (this.store.shuyoStudentVerified) {
            ShuYoSectionTitle({
              title: `我的反馈记录（${this.myFeedbackList.length}）`,
              actionText: this.isLoadingFeedback ? '加载中…' : '刷新',
              accentHex: this.store.activeAccentHex,
              onActionClick: () => {
                void this.loadMyFeedback();
              }
            })

            if (this.myFeedbackList.length === 0 && !this.isLoadingFeedback) {
              Text('暂无历史反馈记录')
                .fontSize(13)
                .fontColor($r('app.color.text_secondary'))
                .width('100%')
                .textAlign(TextAlign.Center)
                .padding(16)
                .borderRadius($r('app.float.radius_card'))
                .backgroundColor($r('app.color.card_bg'))
            } else {
              ForEach(this.myFeedbackList, (fb: ClientFeedbackRecord) => {
                Column({ space: 8 }) {
                  Row({ space: 8 }) {
                    Text(fb.category)
                      .fontSize(11)
                      .fontColor(this.store.activeAccentHex)
                      .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                      .borderRadius(10)
                      .backgroundColor($r('app.color.surface_subtle'))
                    Text(fb.status === 'closed' ? '已关闭' : '处理中')
                      .fontSize(11)
                      .fontColor(fb.status === 'closed' ? $r('app.color.text_tertiary') : '#0D9488')
                    Blank()
                    if (fb.status !== 'closed') {
                      Text('关闭工单')
                        .fontSize(11)
                        .fontColor('#DC2626')
                        .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                        .borderRadius(10)
                        .backgroundColor('#FEE2E2')
                        .onClick(() => {
                          void this.handleCloseFeedback(fb.id);
                        })
                    }
                  }
                  .width('100%')

                  Text(fb.content)
                    .fontSize(13)
                    .lineHeight(19)
                    .fontColor($r('app.color.text_primary'))
                    .width('100%')

                  if (fb.reply.length > 0) {
                    Text(`官方回复：${fb.reply}`)
                      .fontSize(12)
                      .lineHeight(18)
                      .fontColor(this.store.activeAccentHex)
                      .width('100%')
                      .padding(10)
                      .borderRadius(10)
                      .backgroundColor($r('app.color.surface_subtle'))
                  }
                }
                .width('100%')
                .padding(14)
                .borderRadius($r('app.float.radius_card'))
                .backgroundColor($r('app.color.card_bg'))
                .shadow(CARD_SHADOW)
              }, (fb: ClientFeedbackRecord) => `${fb.id}-${fb.status}-${fb.reply.length}`)
            }
          }
        }
        .width('100%')
        .constraintSize({ maxWidth: this.env.contentMaxWidth })
        .padding({
          top: this.env.topAvoidPadding,
          bottom: this.env.bottomAvoidPadding,
          left: this.env.horizontalPadding,
          right: this.env.horizontalPadding
        })
      }
      .width('100%')
      .height('100%')
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .backgroundColor($r('app.color.page_bg'))
    }
    .titleMode(HdsNavDestinationTitleMode.MINI)
    .hideBackButton(false)
    .backgroundColor($r('app.color.page_bg'))
    .titleBar({
      avoidLayoutSafeArea: true,
      padding: {
        start: LengthMetrics.vp(this.env.horizontalPadding),
        end: LengthMetrics.vp(this.env.effectiveTitleEndPadding)
      },
      style: MaterialManager.hdsTitleBarStyle(this.store.materialPreset),
      content: {
        title: {
          mainTitle: $r('app.string.content_page_title')
        },
        menu: {
          value: [
            {
              content: {
                icon: $r('sys.symbol.checkmark'),
                label: $r('app.string.ann_mark_all_read'),
                action: () => this.markAllRead()
              }
            }
          ]
        }
      }
    })
    .bindToScrollable([this.scroller])
    .height(LayoutPolicy.matchParent)
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
    .onReady((ctx: NavDestinationContext) => {
      this.navPathStack = ctx.pathStack;
    })
    .onBackPressed((): boolean => {
      this.navPathStack?.pop();
      return true;
    })
  }
}
