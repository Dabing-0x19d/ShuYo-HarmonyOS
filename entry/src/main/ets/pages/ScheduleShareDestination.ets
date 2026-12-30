import { AppStorageV2, LengthMetrics } from '@kit.ArkUI';
import { pasteboard } from '@kit.BasicServicesKit';
import { HdsNavDestination, HdsNavDestinationTitleMode } from '@kit.UIDesignKit';
import { AppNavBridge } from '../common/AppNavBridge';
import { MaterialManager } from '../common/MaterialManager';
import { CARD_SHADOW } from '../common/ShuYoTheme';
import { WINDOW_ENV_KEY, WindowEnvState } from '../common/WindowEnvState';
import { HdsSwitchListCard, ShuYoSectionTitle } from '../components/HdsCardComponents';
import { ScheduleCustomCourseCard } from '../components/ScheduleCustomCourseCard';
import {
  buildCommonFreeMatrix,
  CompareMatrixResult,
  CompareMatrixRow,
  ScheduleFriendCompareSection,
  ShareSlotItem
} from '../components/ScheduleFriendCompareCard';
import { SHUYO_STORE_KEY, ShuYoStore } from '../data/ShuYoDemoStore';
import { CourseSession, SavedFriendSchedule } from '../model/ShuYoModels';
import { AppPrefsService } from '../services/AppPrefsService';
import { ShuYoBackendService } from '../services/ShuYoBackendService';
import { CloudShareCodeInfo, ShuYoContentBackendService } from '../services/ShuYoContentBackendService';

interface ShareCodePayload {
  v: number;
  owner: string;
  week: number;
  slots: Array<ShareSlotItem>;
}

const WEEKDAY_NAMES: Array<string> = [
  AppPrefsService.str($r('app.string.weekday_mon')),
  AppPrefsService.str($r('app.string.weekday_tue')),
  AppPrefsService.str($r('app.string.weekday_wed')),
  AppPrefsService.str($r('app.string.weekday_thu')),
  AppPrefsService.str($r('app.string.weekday_fri')),
  AppPrefsService.str($r('app.string.weekday_sat')),
  AppPrefsService.str($r('app.string.weekday_sun'))
];
const SECTION_PAIR_LABELS: Array<string> = [
  AppPrefsService.str($r('app.string.share_slot_1_2')),
  AppPrefsService.str($r('app.string.share_slot_3_4')),
  AppPrefsService.str($r('app.string.share_slot_5_6')),
  AppPrefsService.str($r('app.string.share_slot_7_8')),
  AppPrefsService.str($r('app.string.share_slot_9_10')),
  AppPrefsService.str($r('app.string.share_slot_11_12'))
];

@Builder
export function ScheduleShareDestinationBuilder() {
  ScheduleShareDestination({
    store: AppStorageV2.connect(ShuYoStore, SHUYO_STORE_KEY, () => new ShuYoStore()) as ShuYoStore,
    env: AppStorageV2.connect(WindowEnvState, WINDOW_ENV_KEY, () => new WindowEnvState()) as WindowEnvState,
    onNotify: (t: string, m: string) => AppNavBridge.notify(t, m)
  })
}

/**
 * 课表分享、好友课表缓存、可视化空档对比与自定义加课页（对齐 ShuYo schedule_share / comparison / editor）。
 */
@ComponentV2
export struct ScheduleShareDestination {
  @Param @Require store: ShuYoStore;
  @Param @Require env: WindowEnvState;
  @Event onNotify: (title: string, msg: string) => void = () => {};

  private readonly scroller: Scroller = new Scroller();
  private navPathStack: NavPathStack | undefined = undefined;

  @Local friendCodeInput: string = '';
  @Local friendOwnerName: string = '';
  @Local commonFreeSlots: Array<string> = [];
  @Local compareMatrix: Array<CompareMatrixRow> = [];
  @Local activeCloudShare: CloudShareCodeInfo | undefined = undefined;
  @Local includeNoteInShare: boolean = false;
  @Local isShareBusy: boolean = false;

  aboutToAppear(): void {
    if (ShuYoBackendService.getStudentToken().length > 0) {
      void ShuYoContentBackendService.getCurrentShareCode().then((info: CloudShareCodeInfo | undefined) => {
        this.activeCloudShare = info;
        if (info !== undefined) {
          this.includeNoteInShare = info.includeNote;
        }
      });
    }
  }

  private async generateOrCopyCloudShare(): Promise<void> {
    if (this.isShareBusy) {
      return;
    }
    if (ShuYoBackendService.getStudentToken().length === 0) {
      this.copyMyShareCode();
      return;
    }
    this.isShareBusy = true;
    try {
      const info: CloudShareCodeInfo | undefined = await ShuYoContentBackendService.generateCloudShareCode(
        this.store.currentBundle,
        this.includeNoteInShare
      );
      if (info !== undefined) {
        this.activeCloudShare = info;
        try {
          const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, info.code);
          pasteboard.getSystemPasteboard().setDataSync(data);
        } catch (_e) {
          // ignore
        }
        this.onNotify(
          AppPrefsService.str($r('app.string.share_cloud_copied_title')),
          AppPrefsService.fmt($r('app.string.share_cloud_copied_fmt'), info.code)
        );
        return;
      }
      this.copyMyShareCode();
    } finally {
      this.isShareBusy = false;
    }
  }

  private async destroyCloudShare(): Promise<void> {
    const ok: boolean = await ShuYoContentBackendService.destroyCloudShareCode();
    if (ok) {
      this.activeCloudShare = undefined;
      this.onNotify(
        AppPrefsService.str($r('app.string.share_cloud_revoked_title')),
        AppPrefsService.str($r('app.string.share_cloud_revoked_msg'))
      );
    } else {
      this.onNotify(
        AppPrefsService.str($r('app.string.op_failed_title')),
        AppPrefsService.str($r('app.string.op_retry_later'))
      );
    }
  }

  private buildMyShareCode(): string {
    const slots: Array<ShareSlotItem> = this.store.currentWeekSessions.map((c: CourseSession): ShareSlotItem => ({
      d: c.weekday,
      s: c.startSection,
      e: c.endSection,
      n: c.courseName
    }));
    const payload: ShareCodePayload = {
      v: 1,
      owner: this.store.studentName,
      week: this.store.selectedWeek,
      slots: slots
    };
    return `SHUYO:${JSON.stringify(payload)}`;
  }

  private copyMyShareCode(): void {
    const code: string = this.buildMyShareCode();
    try {
      const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, code);
      pasteboard.getSystemPasteboard().setDataSync(data);
      this.onNotify(
        AppPrefsService.str($r('app.string.share_offline_copied_title')),
        AppPrefsService.fmt($r('app.string.share_offline_copied_fmt'), this.store.selectedWeek)
      );
    } catch (_e) {
      this.onNotify(
        AppPrefsService.str($r('app.string.share_generated_title')),
        AppPrefsService.fmt($r('app.string.share_generated_fmt'), this.store.currentWeekSessions.length)
      );
    }
  }

  private fillDemoFriendCode(): void {
    const demo: ShareCodePayload = {
      v: 1,
      owner: '示例好友',
      week: this.store.selectedWeek,
      slots: [
        { d: 1, s: 1, e: 2, n: '课程1' },
        { d: 2, s: 3, e: 4, n: '课程2' },
        { d: 3, s: 5, e: 6, n: '课程3' },
        { d: 4, s: 1, e: 2, n: '课程4' },
        { d: 5, s: 3, e: 4, n: '课程5' }
      ]
    };
    this.friendCodeInput = `SHUYO:${JSON.stringify(demo)}`;
    void this.compareWithFriendCode();
  }

  private saveFriendRecord(ownerLabel: string, termLabel: string, code: string, sessions: Array<CourseSession>): void {
    const now: Date = new Date();
    const ts: string = `${now.getMonth() + 1}-${now.getDate()} ${String(now.getHours()).padStart(2, '0')}:${String(now.getMinutes()).padStart(2, '0')}`;
    const rec: SavedFriendSchedule = {
      id: `friend-${Date.now()}`,
      ownerName: ownerLabel,
      termLabel: termLabel,
      code: code,
      savedAt: ts,
      sessions: sessions
    };
    const filtered: Array<SavedFriendSchedule> = this.store.savedFriendSchedules.filter(
      (f: SavedFriendSchedule) => f.code !== code && f.ownerName !== ownerLabel
    );
    this.store.savedFriendSchedules = [rec, ...filtered].slice(0, 10);
    void AppPrefsService.savePreferences(this.getUIContext().getHostContext(), this.store);
  }

  private removeFriendRecord(id: string): void {
    this.store.savedFriendSchedules = this.store.savedFriendSchedules.filter(
      (f: SavedFriendSchedule) => f.id !== id
    );
    void AppPrefsService.savePreferences(this.getUIContext().getHostContext(), this.store);
  }

  private compareSavedFriend(friend: SavedFriendSchedule): void {
    const slots: Array<ShareSlotItem> = friend.sessions
      .filter((s: CourseSession) => s.weeks.length === 0 || s.weeks.indexOf(this.store.selectedWeek) >= 0)
      .map((s: CourseSession): ShareSlotItem => ({
        d: s.weekday,
        s: s.startSection,
        e: s.endSection,
        n: s.courseName
      }));
    this.computeCommonFreeSlots(slots, friend.ownerName);
  }

  private async compareWithFriendCode(): Promise<void> {
    const raw: string = this.friendCodeInput.trim();
    if (raw.length === 0) {
      this.onNotify(
        AppPrefsService.str($r('app.string.share_paste_code_title')),
        AppPrefsService.str($r('app.string.share_paste_code_msg'))
      );
      return;
    }
    if (!raw.startsWith('SHUYO:') && !raw.startsWith('{')) {
      const resolved = await ShuYoContentBackendService.resolveCloudShareCode(raw);
      if (!resolved.ok) {
        this.onNotify(AppPrefsService.str($r('app.string.share_cloud_code_title')), resolved.message);
        return;
      }
      const ownerLabel: string = resolved.termLabel.length > 0
        ? AppPrefsService.fmt($r('app.string.share_cloud_peer_fmt'), resolved.termLabel)
        : AppPrefsService.str($r('app.string.share_cloud_peer_default'));
      const friendWeekSlots: Array<ShareSlotItem> = resolved.sessions
        .filter((s: CourseSession) => s.weeks.length === 0 || s.weeks.indexOf(this.store.selectedWeek) >= 0)
        .map((s: CourseSession): ShareSlotItem => ({
          d: s.weekday,
          s: s.startSection,
          e: s.endSection,
          n: s.courseName
        }));
      this.saveFriendRecord(ownerLabel, resolved.termLabel, raw, resolved.sessions);
      this.computeCommonFreeSlots(friendWeekSlots, ownerLabel);
      return;
    }
    const jsonPart: string = raw.startsWith('SHUYO:') ? raw.substring(6) : raw;
    try {
      const friend: ShareCodePayload = JSON.parse(jsonPart) as ShareCodePayload;
      if (friend === undefined || !Array.isArray(friend.slots)) {
        this.onNotify(
          AppPrefsService.str($r('app.string.share_invalid_format_title')),
          AppPrefsService.str($r('app.string.share_invalid_format_msg'))
        );
        return;
      }
      const ownerLabel: string = friend.owner.length > 0
        ? friend.owner
        : AppPrefsService.str($r('app.string.share_peer_default'));
      const sessions: Array<CourseSession> = friend.slots.map((sl: ShareSlotItem, idx: number): CourseSession => ({
        id: `offline-friend-${idx}`,
        courseCode: '',
        courseName: sl.n,
        teacherName: '',
        location: '',
        building: '',
        weekday: sl.d,
        startSection: sl.s,
        endSection: sl.e,
        weeksText: '',
        weeks: [],
        credit: '',
        hoursDetail: '',
        campus: '',
        reminderEnabled: false
      }));
      this.saveFriendRecord(ownerLabel, `第${friend.week}周`, raw, sessions);
      this.computeCommonFreeSlots(friend.slots, ownerLabel);
    } catch (_e) {
      this.onNotify(
        AppPrefsService.str($r('app.string.share_parse_fail_title')),
        AppPrefsService.str($r('app.string.share_parse_fail_msg'))
      );
    }
  }

  private computeCommonFreeSlots(friendSlots: Array<ShareSlotItem>, ownerLabel: string): void {
    const mySlots: Array<ShareSlotItem> = this.store.currentWeekSessions.map((c: CourseSession): ShareSlotItem => ({
      d: c.weekday,
      s: c.startSection,
      e: c.endSection,
      n: c.courseName
    }));
    const res: CompareMatrixResult = buildCommonFreeMatrix(mySlots, friendSlots, WEEKDAY_NAMES);
    this.friendOwnerName = ownerLabel;
    this.commonFreeSlots = res.freeLabels;
    this.compareMatrix = res.matrix;
    this.onNotify(
      AppPrefsService.str($r('app.string.share_compare_done_title')),
      AppPrefsService.fmt($r('app.string.share_compare_done_fmt'), this.friendOwnerName, res.freeLabels.length)
    );
  }

  build() {
    HdsNavDestination() {
      Scroll(this.scroller) {
        Column({ space: 14 }) {
          ShuYoSectionTitle({
            title: AppPrefsService.str($r('app.string.share_my_schedule_title')),
            accentHex: this.store.activeAccentHex
          })

          Column({ space: 10 }) {
            Text($r('app.string.share_current_summary_fmt', this.store.currentBundle.termLabel, this.store.selectedWeek, this.store.currentWeekSessions.length))
              .fontSize(13)
              .fontColor($r('app.color.text_secondary'))
              .width('100%')

            if (this.activeCloudShare !== undefined) {
              Text($r('app.string.share_cloud_code_fmt', this.activeCloudShare.code))
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.store.activeAccentHex)
                .width('100%')
            }

            HdsSwitchListCard({
              primaryText: '分享时包含课程备注',
              secondaryText: '',
              symbolRes: $r('sys.symbol.doc_text'),
              accentHex: this.store.activeAccentHex,
              immersiveEnabled: this.store.immersiveEnabled,
              checked: this.includeNoteInShare,
              onCheckedChange: (isOn: boolean) => {
                this.includeNoteInShare = isOn;
              }
            })

            Row({ space: 8 }) {
              Button(this.isShareBusy
                ? $r('app.string.share_generating')
                : (this.store.shuyoStudentVerified
                  ? $r('app.string.share_gen_cloud_btn')
                  : $r('app.string.share_copy_offline_btn')))
                .layoutWeight(1)
                .height(42)
                .borderRadius($r('app.float.radius_pill'))
                .backgroundColor(this.store.activeAccentHex)
                .fontColor(Color.White)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .onClick(() => {
                  void this.generateOrCopyCloudShare();
                })

              if (this.activeCloudShare !== undefined) {
                Button($r('app.string.share_revoke_btn'))
                  .height(42)
                  .borderRadius($r('app.float.radius_pill'))
                  .backgroundColor('#FEE2E2')
                  .fontColor('#DC2626')
                  .fontSize(13)
                  .padding({ left: 16, right: 16 })
                  .onClick(() => {
                    void this.destroyCloudShare();
                  })
              }
            }
            .width('100%')
          }
          .width('100%')
          .padding(16)
          .borderRadius($r('app.float.radius_card'))
          .backgroundColor($r('app.color.card_bg'))
          .shadow(CARD_SHADOW)

          ShuYoSectionTitle({
            title: AppPrefsService.str($r('app.string.share_compare_title')),
            actionText: AppPrefsService.str($r('app.string.share_demo_owner')),
            accentHex: this.store.activeAccentHex,
            onActionClick: () => this.fillDemoFriendCode()
          })

          Column({ space: 10 }) {
            TextInput({ text: this.friendCodeInput, placeholder: $r('app.string.share_input_placeholder') })
              .height(44)
              .borderRadius($r('app.float.radius_item'))
              .backgroundColor($r('app.color.surface_subtle'))
              .fontColor($r('app.color.text_primary'))
              .onChange((v: string) => {
                this.friendCodeInput = v;
              })

            Button($r('app.string.share_compare_btn'))
              .width('100%')
              .height(40)
              .borderRadius($r('app.float.radius_pill'))
              .backgroundColor($r('app.color.surface_subtle'))
              .fontColor(this.store.activeAccentHex)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .onClick(() => {
                void this.compareWithFriendCode();
              })

            ScheduleFriendCompareSection({
              savedFriends: this.store.savedFriendSchedules,
              friendOwnerName: this.friendOwnerName,
              compareMatrix: this.compareMatrix,
              weekdayNames: WEEKDAY_NAMES,
              accentHex: this.store.activeAccentHex,
              onCompareFriend: (f: SavedFriendSchedule) => this.compareSavedFriend(f),
              onRemoveFriend: (id: string) => this.removeFriendRecord(id)
            })
          }
          .width('100%')
          .padding(16)
          .borderRadius($r('app.float.radius_card'))
          .backgroundColor($r('app.color.card_bg'))
          .shadow(CARD_SHADOW)

          ShuYoSectionTitle({
            title: AppPrefsService.str($r('app.string.share_custom_add_title')),
            accentHex: this.store.activeAccentHex
          })

          ScheduleCustomCourseCard({
            store: this.store,
            weekdayNames: WEEKDAY_NAMES,
            sectionPairLabels: SECTION_PAIR_LABELS,
            isDark: this.env.isDarkMode,
            onNotify: (t: string, m: string) => this.onNotify(t, m)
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
          mainTitle: $r('app.string.share_page_title')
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
