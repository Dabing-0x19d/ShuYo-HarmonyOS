import { curves, LengthMetrics, PromptAction } from '@kit.ArkUI';
import { HdsNavigation, HdsNavigationTitleMode } from '@kit.UIDesignKit';
import { MaterialManager } from '../common/MaterialManager';
import { CARD_SHADOW } from '../common/ShuYoTheme';
import { WindowEnvState } from '../common/WindowEnvState';
import {
  HdsServiceListCard,
  HdsSwitchListCard,
  ShuYoSectionTitle
} from '../components/HdsCardComponents';
import { ImmersiveSelect } from '../components/ImmersiveSelect';
import { ReminderCourseExpandCard } from '../components/ReminderCourseExpandCard';
import { ShuYoStore } from '../data/ShuYoDemoStore';
import { SubPageRoute } from '../model/ShuYoModels';
import { AppPrefsService } from '../services/AppPrefsService';
import { LiveViewService } from '../services/LiveViewService';
import { ReminderService } from '../services/ReminderService';

const COURSE_LEAD_VALUES: Array<number> = [5, 10, 15, 20, 30];
const COURSE_LEAD_LABELS: Array<string> = ['5 分钟', '10 分钟', '15 分钟', '20 分钟', '30 分钟'];

const SOUND_MODE_LABELS: Array<string> = ['响铃与振动', '仅振动', '静音横幅'];

const SNOOZE_VALUES: Array<number> = [0, 5, 10];
const SNOOZE_LABELS: Array<string> = ['不重复', '5 分钟后', '10 分钟后'];

const LIB_LEAD_VALUES: Array<number> = [10, 15, 30];
const LIB_LEAD_LABELS: Array<string> = ['10 分钟', '15 分钟', '30 分钟'];

const LV_LEAD_VALUES: Array<number> = [10, 15, 30, 0];
const LV_LEAD_LABELS: Array<string> = ['课前 10 分钟', '课前 15 分钟', '课前 30 分钟', '仅上课中'];

const LV_KEEP_VALUES: Array<number> = [0, 5, 15, 30];
const LV_KEEP_LABELS: Array<string> = ['立即收起', '保留 5 分钟', '保留 15 分钟', '保留 30 分钟'];

const LV_CAPSULE_LABELS: Array<string> = ['时间与教室', '课程与倒计时', '仅倒计时'];

const ANN_SCOPE_LABELS: Array<string> = ['仅已关注来源', '全部校园公告'];

const QUIET_HOURS_LABELS: Array<string> = ['关闭', '22:00 - 08:00', '23:00 - 07:30'];

@ComponentV2
export struct ReminderTabPage {
  @Param @Require store: ShuYoStore;
  @Param @Require env: WindowEnvState;
  @Event onOpenRoute: (route: SubPageRoute) => void = () => {};
  @Event onOpenAnnouncementSources: () => void = () => {};
  @Event onSwitchToSchedule: () => void = () => {};
  @Event onOpenSettings: () => void = () => {};
  @Event onNotify: (title: string, msg: string) => void = () => {};

  private readonly navPathStack: NavPathStack = new NavPathStack();
  private readonly scroller: Scroller = new Scroller();
  private readonly coursePanelTransition: TransitionEffect = TransitionEffect.OPACITY
    .combine(TransitionEffect.scale({ x: 0.98, y: 0.9, centerY: '0%' }))
    .combine(TransitionEffect.translate({ y: -8 }));

  @Local courseListExpanded: boolean = false;

  private toggleCourseListExpanded(): void {
    const next: boolean = !this.courseListExpanded;
    if (this.env.isAnimationReduced) {
      this.courseListExpanded = next;
      return;
    }
    this.getUIContext().animateTo({
      curve: curves.springMotion(0.38, 0.88)
    }, () => {
      this.courseListExpanded = next;
    });
  }

  private persistAndSyncAgents(allowPrompt: boolean = false): void {
    const ctx = this.getUIContext().getHostContext();
    ReminderService.persist(ctx, this.store);
    void ReminderService.syncAllReminders(ctx, this.store, allowPrompt);
  }

  private persistAndSyncLiveViews(): void {
    const ctx = this.getUIContext().getHostContext();
    ReminderService.persist(ctx, this.store);
    void LiveViewService.syncAll(ctx, this.store);
  }

  private persistNoticePrefs(allowPrompt: boolean = false, seedAnnouncements: boolean = false): void {
    const ctx = this.getUIContext().getHostContext();
    ReminderService.persist(ctx, this.store);
    if (allowPrompt) {
      void ReminderService.ensureNotificationPermission(ctx, true);
    }
    if (seedAnnouncements) {
      void ReminderService.checkAndNotifyAnnouncements(ctx, this.store, true);
    }
  }

  private indexOfNum(arr: Array<number>, val: number, fallback: number): number {
    const idx: number = arr.indexOf(val);
    return idx >= 0 ? idx : fallback;
  }

  private handleToggleAnnouncementNotify(isOn: boolean): void {
    if (!isOn) {
      this.store.announcementNotifyEnabled = false;
      this.persistNoticePrefs(false, false);
      return;
    }
    try {
      const pa: PromptAction = this.getUIContext().getPromptAction();
      pa.showDialog({
        title: '开启公告更新提醒',
        message: '开启后，关注的学院与部门发布新公告时将发送提醒通知。',
        buttons: [
          { text: '取消', color: '#64748B' },
          { text: '开启', color: this.store.activeAccentHex }
        ]
      }).then((res) => {
        if (res.index === 1) {
          this.store.announcementNotifyEnabled = true;
          this.persistNoticePrefs(true, true);
        } else {
          this.store.announcementNotifyEnabled = false;
        }
      }).catch(() => {
        this.store.announcementNotifyEnabled = true;
        this.persistNoticePrefs(true, true);
      });
    } catch (_e) {
      this.store.announcementNotifyEnabled = true;
      this.persistNoticePrefs(true, true);
    }
  }

  @Builder
  private selectSettingRow(
    label: string,
    options: Array<string>,
    selectedIndex: number,
    onSelect: (idx: number, val: string) => void
  ) {
    Row() {
      Text(label)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .layoutWeight(1)

      ImmersiveSelect({
        options: options,
        selectedIndex: selectedIndex,
        accentHex: this.store.activeAccentHex,
        immersiveEnabled: this.store.immersiveEnabled,
        isDark: this.env.isDarkMode,
        compact: true,
        onSelectIndex: onSelect
      })
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ top: 4, bottom: 4 })
    .clip(false)
  }

  @Builder
  private courseReminderExpandCard() {
    ReminderCourseExpandCard({
      store: this.store,
      expanded: this.courseListExpanded,
      onToggleExpand: () => this.toggleCourseListExpanded(),
      onPersistAndSyncAgents: () => this.persistAndSyncAgents(false)
    })
  }

  build() {
    HdsNavigation(this.navPathStack) {
      Scroll(this.scroller) {
        Column({ space: 12 }) {
          // 一、代理提醒
          ShuYoSectionTitle({
            title: '代理提醒',
            accentHex: this.store.activeAccentHex
          })

          HdsSwitchListCard({
            primaryText: '课前提醒',
            secondaryText: '',
            symbolRes: $r('sys.symbol.alarm_fill'),
            accentHex: this.store.activeAccentHex,
            immersiveEnabled: this.store.immersiveEnabled,
            checked: this.store.agentReminderEnabled,
            onCheckedChange: (isOn: boolean) => {
              this.store.agentReminderEnabled = isOn;
              if (isOn && ReminderService.countEnabledCourses(this.store) === 0) {
                this.store.setAllCurrentBundleCourseReminders(true);
              }
              this.persistAndSyncAgents(isOn);
            }
          })

          HdsSwitchListCard({
            primaryText: '图书馆签到提醒',
            secondaryText: '',
            symbolRes: $r('sys.symbol.bookmark_fill'),
            accentHex: this.store.activeAccentHex,
            immersiveEnabled: this.store.immersiveEnabled,
            checked: this.store.libraryReminderEnabled,
            onCheckedChange: (isOn: boolean) => {
              this.store.libraryReminderEnabled = isOn;
              this.persistAndSyncAgents(isOn);
            }
          })

          // 代理提醒微调（ImmersiveSelect）
          Column({ space: 8 }) {
            this.selectSettingRow(
              '课前提前',
              COURSE_LEAD_LABELS,
              this.indexOfNum(COURSE_LEAD_VALUES, this.store.courseLeadMinutes, 2),
              (idx: number) => {
                this.store.courseLeadMinutes = COURSE_LEAD_VALUES[idx] ?? 15;
                this.persistAndSyncAgents(false);
              }
            )
            Divider().color($r('app.color.divider_color'))
            this.selectSettingRow(
              '提醒方式',
              SOUND_MODE_LABELS,
              Math.max(0, Math.min(this.store.reminderSoundMode, SOUND_MODE_LABELS.length - 1)),
              (idx: number) => {
                this.store.reminderSoundMode = idx;
                this.persistAndSyncAgents(false);
              }
            )
            Divider().color($r('app.color.divider_color'))
            this.selectSettingRow(
              '稍后提醒',
              SNOOZE_LABELS,
              this.indexOfNum(SNOOZE_VALUES, this.store.reminderSnoozeMinutes, 1),
              (idx: number) => {
                this.store.reminderSnoozeMinutes = SNOOZE_VALUES[idx] ?? 5;
                this.persistAndSyncAgents(false);
              }
            )
            Divider().color($r('app.color.divider_color'))
            this.selectSettingRow(
              '签到提前',
              LIB_LEAD_LABELS,
              this.indexOfNum(LIB_LEAD_VALUES, this.store.libraryLeadMinutes, 1),
              (idx: number) => {
                this.store.libraryLeadMinutes = LIB_LEAD_VALUES[idx] ?? 15;
                this.persistAndSyncAgents(false);
              }
            )
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 10, bottom: 10 })
          .borderRadius($r('app.float.radius_card'))
          .backgroundColor($r('app.color.card_bg'))
          .shadow(CARD_SHADOW)
          .clip(false)

          this.courseReminderExpandCard()

          // 二、实况窗
          ShuYoSectionTitle({
            title: '实况窗',
            accentHex: this.store.activeAccentHex
          })

          HdsSwitchListCard({
            primaryText: '课程表实况窗',
            secondaryText: '',
            symbolRes: $r('sys.symbol.calendar'),
            accentHex: this.store.activeAccentHex,
            immersiveEnabled: this.store.immersiveEnabled,
            checked: this.store.liveViewEnabled,
            onCheckedChange: (isOn: boolean) => {
              this.store.liveViewEnabled = isOn;
              this.persistAndSyncLiveViews();
            }
          })

          HdsSwitchListCard({
            primaryText: '图书馆实况窗',
            secondaryText: '',
            symbolRes: $r('sys.symbol.book'),
            accentHex: this.store.activeAccentHex,
            immersiveEnabled: this.store.immersiveEnabled,
            checked: this.store.libraryLiveViewEnabled,
            onCheckedChange: (isOn: boolean) => {
              this.store.libraryLiveViewEnabled = isOn;
              this.persistAndSyncLiveViews();
            }
          })

          // 实况窗微调（ImmersiveSelect）
          Column({ space: 8 }) {
            this.selectSettingRow(
              '实况展示时机',
              LV_LEAD_LABELS,
              this.indexOfNum(LV_LEAD_VALUES, this.store.liveViewLeadMinutes, 1),
              (idx: number) => {
                this.store.liveViewLeadMinutes = LV_LEAD_VALUES[idx] ?? 15;
                this.persistAndSyncLiveViews();
              }
            )
            Divider().color($r('app.color.divider_color'))
            this.selectSettingRow(
              '结束后留存',
              LV_KEEP_LABELS,
              this.indexOfNum(LV_KEEP_VALUES, this.store.liveViewKeepMinutes, 1),
              (idx: number) => {
                this.store.liveViewKeepMinutes = LV_KEEP_VALUES[idx] ?? 5;
                this.persistAndSyncLiveViews();
              }
            )
            Divider().color($r('app.color.divider_color'))
            this.selectSettingRow(
              '胶囊显示内容',
              LV_CAPSULE_LABELS,
              Math.max(0, Math.min(this.store.liveViewCapsuleMode, LV_CAPSULE_LABELS.length - 1)),
              (idx: number) => {
                this.store.liveViewCapsuleMode = idx;
                this.persistAndSyncLiveViews();
              }
            )
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 10, bottom: 10 })
          .borderRadius($r('app.float.radius_card'))
          .backgroundColor($r('app.color.card_bg'))
          .shadow(CARD_SHADOW)
          .clip(false)

          // 三、通知公告提醒
          ShuYoSectionTitle({
            title: '通知公告',
            accentHex: this.store.activeAccentHex
          })

          HdsSwitchListCard({
            primaryText: '关注公告更新提醒',
            secondaryText: '',
            symbolRes: $r('sys.symbol.bell_fill'),
            accentHex: this.store.activeAccentHex,
            immersiveEnabled: this.store.immersiveEnabled,
            checked: this.store.announcementNotifyEnabled,
            onCheckedChange: (isOn: boolean) => this.handleToggleAnnouncementNotify(isOn)
          })

          HdsSwitchListCard({
            primaryText: '校园紧急通知',
            secondaryText: '',
            symbolRes: $r('sys.symbol.exclamationmark_circle_fill'),
            accentHex: this.store.activeAccentHex,
            immersiveEnabled: this.store.immersiveEnabled,
            checked: this.store.urgentNoticeNotifyEnabled,
            onCheckedChange: (isOn: boolean) => {
              this.store.urgentNoticeNotifyEnabled = isOn;
              this.persistNoticePrefs(isOn, false);
            }
          })

          // 通知公告微调（ImmersiveSelect）
          Column({ space: 8 }) {
            this.selectSettingRow(
              '提醒范围',
              ANN_SCOPE_LABELS,
              Math.max(0, Math.min(this.store.announcementScopeMode, ANN_SCOPE_LABELS.length - 1)),
              (idx: number) => {
                this.store.announcementScopeMode = idx;
                this.persistNoticePrefs(false, false);
              }
            )
            Divider().color($r('app.color.divider_color'))
            this.selectSettingRow(
              '免打扰时段',
              QUIET_HOURS_LABELS,
              Math.max(0, Math.min(this.store.quietHoursMode, QUIET_HOURS_LABELS.length - 1)),
              (idx: number) => {
                this.store.quietHoursMode = idx;
                this.persistNoticePrefs(false, false);
              }
            )
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 10, bottom: 10 })
          .borderRadius($r('app.float.radius_card'))
          .backgroundColor($r('app.color.card_bg'))
          .shadow(CARD_SHADOW)
          .clip(false)

          HdsServiceListCard({
            primaryText: '关注来源管理',
            secondaryText: '',
            symbolRes: $r('sys.symbol.slider_horizontal_2'),
            accentHex: this.store.activeAccentHex,
            suffixText: `${ReminderService.countFollowedSources(this.store)}/${this.store.announcementSources.length}`,
            onCardClick: () => this.onOpenAnnouncementSources()
          })

          HdsServiceListCard({
            primaryText: AppPrefsService.str($r('app.string.nav_announcements')),
            secondaryText: '',
            symbolRes: $r('sys.symbol.doc_text_fill'),
            accentHex: this.store.activeAccentHex,
            badgeCount: this.store.unreadNoticeCount,
            onCardClick: () => this.onOpenRoute(SubPageRoute.ANNOUNCEMENTS)
          })
        }
        .width('100%')
        .constraintSize({ maxWidth: this.env.contentMaxWidth })
        .padding({
          top: this.env.topAvoidPadding,
          bottom: this.env.bottomAvoidPadding,
          left: this.env.horizontalPadding,
          right: this.env.horizontalPadding
        })
        .clip(false)
      }
      .width('100%')
      .height('100%')
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .backgroundColor($r('app.color.page_bg'))
    }
    .mode(NavigationMode.Stack)
    .titleMode(HdsNavigationTitleMode.MINI)
    .hideBackButton(true)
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
          mainTitle: $r('app.string.reminder_title')
        },
        menu: {
          value: [
            {
              content: {
                icon: $r('sys.symbol.gearshape'),
                label: $r('app.string.nav_settings'),
                action: () => this.onOpenSettings()
              }
            }
          ]
        }
      }
    })
    .bindToScrollable([this.scroller])
    .width('100%')
    .height(LayoutPolicy.matchParent)
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
  }
}
