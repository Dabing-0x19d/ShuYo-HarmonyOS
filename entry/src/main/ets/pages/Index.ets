import { AppStorageV2, PromptAction, SymbolGlyphModifier } from '@kit.ArkUI';
import {
  HdsNavigation,
  HdsSideBar,
  HdsTabs,
  HdsTabsController
} from '@kit.UIDesignKit';
import { AppNavBridge } from '../common/AppNavBridge';
import { MaterialManager } from '../common/MaterialManager';
import { TermWeekHelper } from '../common/TermWeekHelper';
import { WINDOW_ENV_KEY, WindowEnvState } from '../common/WindowEnvState';
import { DesktopSidePanel } from '../components/DesktopSidePanel';
import { StartupOnboardingOverlay } from '../components/StartupOnboardingOverlay';
import { SHUYO_STORE_KEY, ShuYoStore } from '../data/ShuYoDemoStore';
import {
  ActiveSheetKind,
  AnnouncementItem,
  CampusSystemMode,
  ClassroomItem,
  CourseSession,
  RateUnitItem,
  SubPageRoute
} from '../model/ShuYoModels';
import { AppPrefsService } from '../services/AppPrefsService';
import { CampusOpenDataSync } from '../services/CampusOpenDataSync';
import { CourseReviewApiService } from '../services/CourseReviewApiService';
import { CustomCourseStoreService } from '../services/CustomCourseStoreService';
import { LiveViewService } from '../services/LiveViewService';
import { ReminderService } from '../services/ReminderService';
import { WidgetDataBridge } from '../services/WidgetDataBridge';
import { WIDGET_STYLE_KEY, WidgetStyleState } from '../widget/model/WidgetStyleConfig';
import { buildAdaptiveSheetOptions, buildOnboardingSheetOptions } from '../sheets/SheetConfigHelper';
import { SheetHostContent } from '../sheets/SheetHostContent';
import { MainTabContentHost } from './MainTabContentHost';

@Entry
@ComponentV2
struct Index {
  @Local env: WindowEnvState = AppStorageV2.connect(
    WindowEnvState,
    WINDOW_ENV_KEY,
    () => new WindowEnvState()
  ) as WindowEnvState;
  @Local store: ShuYoStore = AppStorageV2.connect(
    ShuYoStore,
    SHUYO_STORE_KEY,
    () => new ShuYoStore()
  ) as ShuYoStore;

  @Local currentTabIndex: number = 0;
  @Local isShowSideBar: boolean = true;

  // 统一 bindSheet 状态
  @Local isSheetVisible: boolean = false;
  @Local isOnboardingSheetVisible: boolean = false;
  @Local onboardingStepIndex: number = 0;
  @Local activeSheetKind: ActiveSheetKind = ActiveSheetKind.NONE;
  @Local sheetTitle: string = '';
  @Local sheetSubtitle: string = '';
  @Local selectedCourse: CourseSession | undefined = undefined;
  @Local selectedRateUnit: RateUnitItem | undefined = undefined;
  @Local selectedAnnouncement: AnnouncementItem | undefined = undefined;
  @Local selectedClassroom: ClassroomItem | undefined = undefined;
  @Local selectedSeatNo: string = '';

  private readonly undergradTabsController: HdsTabsController = new HdsTabsController();
  private readonly gradTabsController: HdsTabsController = new HdsTabsController();
  private readonly rootNavStack: NavPathStack = new NavPathStack();
  private promptActionRef: PromptAction | undefined = undefined;
  private otpTimerId: number = -1;

  aboutToAppear(): void {
    MaterialManager.initialize();
    const hostCtx = this.getUIContext().getHostContext();
    TermWeekHelper.restoreAnchorsSync(hostCtx);
    AppPrefsService.restorePreferencesSync(hostCtx, this.store);
    this.isOnboardingSheetVisible = !this.store.onboardingCompleted;
    AppPrefsService.restoreNoticeStateSync(hostCtx, this.store);
    CustomCourseStoreService.mergeIntoStore(hostCtx, this.store);
    const maxTabIdx: number = this.store.campusSystem === CampusSystemMode.UNDERGRADUATE ? 4 : 2;
    this.currentTabIndex = Math.max(0, Math.min(this.store.startupTabIndex, maxTabIdx));
    const widgetStyle: WidgetStyleState = AppStorageV2.connect(
      WidgetStyleState,
      WIDGET_STYLE_KEY,
      () => new WidgetStyleState()
    ) as WidgetStyleState;
    AppPrefsService.restoreWidgetStyleSync(hostCtx, widgetStyle);
    this.store.widgetRefreshMode = widgetStyle.refreshMode;
    this.promptActionRef = this.getUIContext().getPromptAction();
    AppNavBridge.register({
      onSelectClassroom: (room: ClassroomItem) => {
        this.selectedClassroom = room;
        this.openSheet(ActiveSheetKind.CLASSROOM_DETAIL, room.roomName, `${room.campusName} · ${room.buildingName}`);
      },
      onOpenAnnouncementDetail: (item: AnnouncementItem) => {
        this.selectedAnnouncement = item;
        void AppPrefsService.markAnnouncementRead(this.getUIContext().getHostContext(), this.store, item.id);
        this.openSheet(ActiveSheetKind.ANNOUNCEMENT_DETAIL, item.sourceName, item.dateText);
      },
      onOpenAnnouncementSources: () => {
        this.openSheet(ActiveSheetKind.ANNOUNCEMENT_SOURCES, AppPrefsService.str($r('app.string.sheet_ann_sources_title')), '');
      },
      onSelectLibrarySeat: (seatNo: string) => {
        this.selectedSeatNo = seatNo;
        this.openSheet(
          ActiveSheetKind.LIBRARY_RESERVE,
          AppPrefsService.str($r('app.string.sheet_lib_reserve_title')),
          AppPrefsService.fmt($r('app.string.sheet_lib_selected_seat_fmt'), seatNo)
        );
      },
      onOpenMyLibraryBookings: () => {
        this.selectedSeatNo = '';
        this.openSheet(
          ActiveSheetKind.LIBRARY_RESERVE,
          AppPrefsService.str($r('app.string.sheet_lib_my_bookings_title')),
          AppPrefsService.str($r('app.string.sheet_lib_my_bookings_sub'))
        );
      },
      onOpenLoginSheet: () => {
        this.openSheet(
          ActiveSheetKind.SHU_LOGIN,
          AppPrefsService.str($r('app.string.sheet_login_title')),
          AppPrefsService.str($r('app.string.sheet_login_sub'))
        );
      },
      onNotify: (t: string, m: string) => this.showToast(t, m)
    });
    void CampusOpenDataSync.syncAllOnBoot(this.store, hostCtx);
    WidgetDataBridge.syncSnapshotAndReloadForms(hostCtx, this.store);
    void ReminderService.syncAllReminders(hostCtx, this.store, false);
    LiveViewService.startForegroundRefresh(hostCtx, this.store);
    this.consumePendingWidgetRoute();
    this.consumePendingDeepRoute();
  }

  @Monitor('env.pendingScheduleSeq')
  onWidgetRouteSeqChange(): void {
    this.consumePendingWidgetRoute();
  }

  @Monitor('env.pendingRouteSeq')
  onDeepRouteSeqChange(): void {
    this.consumePendingDeepRoute();
  }

  @Monitor('store.onboardingCompleted')
  onOnboardingCompletedChange(): void {
    if (!this.store.onboardingCompleted) {
      this.onboardingStepIndex = 0;
      this.isOnboardingSheetVisible = true;
    } else if (this.isOnboardingSheetVisible) {
      this.isOnboardingSheetVisible = false;
    }
  }

  @Monitor('store.campusSystem')
  onCampusSystemChange(): void {
    if (this.store.campusSystem === CampusSystemMode.UNDERGRADUATE) {
      // 研究生 (0:首页, 1:提醒, 2:日程) -> 本科生 (0:首页, 1:课评, 2:提醒, 3:学业, 4:日程)
      if (this.currentTabIndex === 1) {
        this.currentTabIndex = 2;
      } else if (this.currentTabIndex === 2) {
        this.currentTabIndex = 4;
      }
    } else {
      // 本科生 (0:首页, 1:课评, 2:提醒, 3:学业, 4:日程) -> 研究生 (0:首页, 1:提醒, 2:日程)
      if (this.currentTabIndex === 2) {
        this.currentTabIndex = 1;
      } else if (this.currentTabIndex === 4) {
        this.currentTabIndex = 2;
      } else if (this.currentTabIndex !== 0) {
        this.currentTabIndex = 0;
      }
    }
    if (!this.env.useDesktopSideBar) {
      this.activeTabsController().changeIndex(this.currentTabIndex);
    }
  }

  private activeTabsController(): HdsTabsController {
    return this.store.campusSystem === CampusSystemMode.UNDERGRADUATE
      ? this.undergradTabsController
      : this.gradTabsController;
  }

  private consumePendingWidgetRoute(): void {
    if (this.env.pendingScheduleMode.length === 0) {
      return;
    }
    const mode: string = this.env.pendingScheduleMode;
    this.env.pendingScheduleMode = '';
    this.store.scheduleViewIsList = mode === 'list';
    this.switchMainTab(this.scheduleTabIndex());
  }

  private consumePendingDeepRoute(): void {
    if (this.env.pendingRoute.length === 0) {
      return;
    }
    const route: string = this.env.pendingRoute;
    this.env.pendingRoute = '';
    if (route === 'announcements') {
      this.openSubRoute(SubPageRoute.ANNOUNCEMENTS);
    } else if (route === 'library') {
      this.openSubRoute(SubPageRoute.LIBRARY);
    } else if (route === 'tab:reminder') {
      this.switchMainTab(this.reminderTabIndex());
    } else if (route === 'tab:home') {
      this.switchMainTab(0);
    }
  }

  aboutToDisappear(): void {
    this.stopOtpTimer();
    LiveViewService.stopForegroundRefresh();
  }

  private startOtpTimer(): void {
    this.stopOtpTimer();
    if (this.store.isLoggedIn) {
      if (!this.store.liveOtpLoaded) { this.store.otpCode = '------'; }
      void CampusOpenDataSync.syncLiveOtp(this.store);
    } else {
      this.store.refreshOtpCode();
    }
    this.otpTimerId = setInterval(() => {
      if (this.store.isLoggedIn) {
        if (this.store.liveOtpLoaded) {
          if (this.store.otpRemainingSec <= 1) {
            this.store.otpRemainingSec = 30;
            void CampusOpenDataSync.syncLiveOtp(this.store);
          } else { this.store.otpRemainingSec--; }
        }
      } else { this.store.refreshOtpCode(); }
    }, 1000);
  }

  private stopOtpTimer(): void {
    if (this.otpTimerId !== -1) {
      clearInterval(this.otpTimerId);
      this.otpTimerId = -1;
    }
  }

  private showToast(title: string, msg: string): void {
    const text: string = msg.length > 0 ? `${title} · ${msg}` : title;
    try {
      const pa: PromptAction = this.promptActionRef ?? this.getUIContext().getPromptAction();
      this.promptActionRef = pa;
      pa.showToast(MaterialManager.toastOptions(text, this.store.immersiveEnabled, this.env.bottomAvoidPadding, this.store.activeAccentHex));
    } catch (_e) { /* ignore */ }
  }

  private openSheet(kind: ActiveSheetKind, title: string, subtitle: string): void {
    this.activeSheetKind = kind;
    this.sheetTitle = title;
    this.sheetSubtitle = subtitle;
    if (kind === ActiveSheetKind.OTP_TOKEN) {
      this.startOtpTimer();
    } else {
      this.stopOtpTimer();
    }
    this.isSheetVisible = true;
  }

  private closeSheet(): void {
    this.isSheetVisible = false;
    this.stopOtpTimer();
  }

  private openSubRoute(route: SubPageRoute): void {
    this.rootNavStack.pushPath({ name: route });
  }

  private switchMainTab(index: number): void {
    const maxIdx: number = this.store.campusSystem === CampusSystemMode.UNDERGRADUATE ? 4 : 2;
    const clamped: number = Math.max(0, Math.min(index, maxIdx));
    this.rootNavStack.clear();
    this.currentTabIndex = clamped;
    if (!this.env.useDesktopSideBar) {
      this.activeTabsController().changeIndex(clamped);
    }
  }

  private scheduleTabIndex(): number {
    return this.store.campusSystem === CampusSystemMode.UNDERGRADUATE ? 4 : 2;
  }

  private reminderTabIndex(): number {
    return this.store.campusSystem === CampusSystemMode.UNDERGRADUATE ? 2 : 1;
  }

  private async jumpToCourseRate(code: string, name: string): Promise<void> {
    const local: RateUnitItem | undefined = this.store.rateUnits.find(
      (r: RateUnitItem) => (code.length > 0 && r.courseCode === code) || (name.length > 0 && r.courseName === name)
    );
    if (local !== undefined) {
      this.selectedRateUnit = local;
      this.openSheet(ActiveSheetKind.RATE_DETAIL, local.courseName, `${local.teacherName} · ${local.college}`);
      return;
    }
    let remote: Array<RateUnitItem> = code.length > 0 ? await CourseReviewApiService.fetchCourseDetail(code) : [];
    if (remote.length === 0 && name.length > 0) { remote = await CourseReviewApiService.searchUnits(name); }
    if (remote.length > 0) {
      this.selectedRateUnit = remote[0];
      this.openSheet(ActiveSheetKind.RATE_DETAIL, remote[0].courseName, `${remote[0].teacherName} · ${remote[0].college}`);
      return;
    }
    if (this.store.campusSystem === CampusSystemMode.UNDERGRADUATE) { this.switchMainTab(1); }
    else { this.showToast('课评', '未找到该课程的课评记录'); }
  }

  private tabStyle(normalSym: Resource, selectedSym: Resource, title: ResourceStr): BottomTabBarStyle {
    return BottomTabBarStyle.of(
      {
        normal: new SymbolGlyphModifier(normalSym).fontColor([$r('app.color.icon_secondary')]),
        selected: new SymbolGlyphModifier(selectedSym).fontColor([this.store.activeAccentHex])
      },
      title
    ).labelStyle({
      selectedColor: this.store.activeAccentHex
    });
  }

  @Builder
  private activePageBuilder(tabIndex: number) {
    MainTabContentHost({
      activeTabIndex: tabIndex,
      store: this.store,
      env: this.env,
      onOpenRoute: (route: SubPageRoute) => this.openSubRoute(route),
      onSwitchToSchedule: () => this.switchMainTab(this.scheduleTabIndex()),
      onOpenCampusCardSheet: () => this.openSheet(
        ActiveSheetKind.CAMPUS_CARD,
        AppPrefsService.str($r('app.string.nav_campus_card_bills')),
        AppPrefsService.fmt($r('app.string.sheet_card_student_fmt'), this.store.studentId)
      ),
      onOpenOtpSheet: () => this.openSheet(
        ActiveSheetKind.OTP_TOKEN,
        AppPrefsService.str($r('app.string.nav_otp_token')),
        AppPrefsService.str($r('app.string.sheet_otp_sub'))
      ),
      onOpenLoginSheet: () => this.openSheet(
        ActiveSheetKind.SHU_LOGIN,
        AppPrefsService.str($r('app.string.sheet_login_title')),
        AppPrefsService.str($r('app.string.sheet_login_sub'))
      ),
      onOpenAnnouncementSheet: (item: AnnouncementItem) => {
        this.selectedAnnouncement = item;
        void AppPrefsService.markAnnouncementRead(this.getUIContext().getHostContext(), this.store, item.id);
        this.openSheet(ActiveSheetKind.ANNOUNCEMENT_DETAIL, item.sourceName, item.dateText);
      },
      onOpenAnnouncementSources: () => this.openSheet(
        ActiveSheetKind.ANNOUNCEMENT_SOURCES,
        AppPrefsService.str($r('app.string.sheet_ann_sources_title')),
        ''
      ),
      onSelectRateUnit: (unit: RateUnitItem) => {
        this.selectedRateUnit = unit;
        this.openSheet(ActiveSheetKind.RATE_DETAIL, unit.courseName, `${unit.teacherName} · ${unit.college}`);
      },
      onSelectCourse: (course: CourseSession) => {
        this.selectedCourse = course;
        this.openSheet(ActiveSheetKind.COURSE_DETAIL, course.courseName, `${course.location} · ${course.teacherName}`);
      },
      onNotify: (t: string, m: string) => this.showToast(t, m)
    })
  }

  @Builder
  private sheetModalBuilder() {
    SheetHostContent({
      sheetKind: this.activeSheetKind,
      store: this.store,
      env: this.env,
      selectedCourse: this.selectedCourse,
      selectedRateUnit: this.selectedRateUnit,
      selectedAnnouncement: this.selectedAnnouncement,
      selectedClassroom: this.selectedClassroom,
      selectedSeatNo: this.selectedSeatNo,
      onCloseSheet: () => this.closeSheet(),
      onJumpRateByCode: (code: string, name: string) => {
        this.closeSheet();
        void this.jumpToCourseRate(code, name);
      },
      onNotify: (t: string, m: string) => this.showToast(t, m)
    })
  }

  @Builder
  private onboardingSheetBuilder() {
    StartupOnboardingOverlay({
      store: this.store,
      env: this.env,
      stepIndex: this.onboardingStepIndex,
      onStepIndexChange: (nextStep: number) => {
        this.onboardingStepIndex = nextStep;
      },
      onStartLogin: () => {
        this.isOnboardingSheetVisible = false;
        setTimeout(() => {
          this.openSheet(
            ActiveSheetKind.SHU_LOGIN,
            AppPrefsService.str($r('app.string.sheet_login_title')),
            AppPrefsService.str($r('app.string.sheet_login_sub'))
          );
        }, 260);
      },
      onEnterDemoMode: () => {
        this.isOnboardingSheetVisible = false;
        this.store.setIndependentDemoMode(true);
        void AppPrefsService.savePreferences(this.getUIContext().getHostContext(), this.store);
        this.showToast('演示模式', '已载入本地示例数据，随时可在首页或设置中退出');
      },
      onSkipToBrowse: () => {
        this.isOnboardingSheetVisible = false;
        this.showToast('欢迎使用 SHU 友', '已进入免登录浏览，随时可在右上角登录');
      }
    })
  }

  @Builder
  private desktopSidePanelBuilder() {
    DesktopSidePanel({
      store: this.store,
      env: this.env,
      selectedMenuIndex: this.currentTabIndex,
      onSelectTab: (idx: number) => {
        this.switchMainTab(idx);
      },
      onOpenRoute: (route: SubPageRoute) => this.openSubRoute(route),
      onOpenOtp: () => this.openSheet(
        ActiveSheetKind.OTP_TOKEN,
        AppPrefsService.str($r('app.string.nav_otp_token')),
        AppPrefsService.str($r('app.string.sheet_otp_sub'))
      )
    })
  }

  @Builder
  private desktopContentBuilder() {
    HdsNavigation(this.rootNavStack) {
      this.activePageBuilder(this.currentTabIndex)
    }
    .mode(NavigationMode.Stack)
    .hideTitleBar(true)
    .hideToolBar(true)
    .width('100%')
    .height(LayoutPolicy.matchParent)
    .backgroundColor($r('app.color.page_bg'))
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
  }

  @Builder
  private tabBarShellBuilder(isUndergrad: boolean) {
    HdsTabs({
      controller: isUndergrad ? this.undergradTabsController : this.gradTabsController,
      index: isUndergrad ? this.currentTabIndex : Math.min(2, this.currentTabIndex)
    }) {
      TabContent() { this.activePageBuilder(0) }
        .tabBar(this.tabStyle($r('sys.symbol.house'), $r('sys.symbol.house_fill'), $r('app.string.tab_home')))
      if (isUndergrad) {
        TabContent() { this.activePageBuilder(1) }
          .tabBar(this.tabStyle($r('sys.symbol.star'), $r('sys.symbol.ohos_star'), $r('app.string.tab_rate')))
      }
      TabContent() { this.activePageBuilder(isUndergrad ? 2 : 1) }
        .tabBar(this.tabStyle($r('sys.symbol.bell'), $r('sys.symbol.bell_fill'), $r('app.string.tab_reminder')))
      if (isUndergrad) {
        TabContent() { this.activePageBuilder(3) }
          .tabBar(this.tabStyle($r('sys.symbol.graduationcap'), $r('sys.symbol.graduationcap_fill'), $r('app.string.tab_progress')))
      }
      TabContent() { this.activePageBuilder(isUndergrad ? 4 : 2) }
        .tabBar(this.tabStyle($r('sys.symbol.calendar'), $r('sys.symbol.calendar_1'), $r('app.string.tab_schedule')))
    }
    .scrollable(false)
    .animationDuration(this.env.isAnimationReduced ? 0 : 240)
    .barOverlap(true)
    .vertical(false)
    .barPosition(BarPosition.End)
    .barFloatingStyle({
      barBottomMargin: this.env.floatingTabBottomMargin,
      lightColor: this.store.activeAccentHex,
      gradientMask: { maskColor: Color.Transparent, maskHeight: 0 },
      adaptToHandedness: true,
      systemMaterialEffect: MaterialManager.hdsEffectParams(this.store.materialPreset)
    })
    .clip(false)
    .onChange((idx: number) => { this.currentTabIndex = idx; })
    .width('100%')
    .height(LayoutPolicy.matchParent)
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
  }

  build() {
    Stack() {
      if (this.env.useDesktopSideBar) {
        // PC / 2in1 宽屏：HdsSideBar + HdsSideMenu 桌面级沉浸工作台
        HdsSideBar({
          isShowSideBar: this.isShowSideBar!!,
          sideBarWidth: 256,
          minSideBarWidth: 220,
          maxSideBarWidth: 300,
          minContentWidth: 480,
          sideBarColor: $r('app.color.card_elevated_bg'),
          contentColor: $r('app.color.page_bg'),
          isSideBarBlur: true,
          sideBarContainerType: SideBarContainerType.Embed,
          sideBarPanelBuilder: () => {
            this.desktopSidePanelBuilder();
          },
          contentPanelBuilder: () => {
            this.desktopContentBuilder();
          }
        })
      } else {
        // 手机与平板窄/中屏：外层 HdsNavigation(rootNavStack) 承载二级 HdsNavDestination，内层 HdsTabs 承载无返回键的一级页
        HdsNavigation(this.rootNavStack) {
          if (this.store.campusSystem === CampusSystemMode.UNDERGRADUATE) {
            this.tabBarShellBuilder(true)
          } else {
            this.tabBarShellBuilder(false)
          }
        }
        .mode(NavigationMode.Stack)
        .hideTitleBar(true)
        .hideToolBar(true)
        .width('100%')
        .height(LayoutPolicy.matchParent)
        .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
      }

      // 首次启动引导半模态宿主（仿照项目其他 bindSheet 弹窗，透明 + ULTRA_THIN 模糊 + 内部 HdsNavigation）
      Column()
        .width(0)
        .height(0)
        .hitTestBehavior(HitTestMode.None)
        .bindSheet(
          this.isOnboardingSheetVisible!!,
          this.onboardingSheetBuilder(),
          buildOnboardingSheetOptions(
            this.env,
            (dismissAction: DismissSheetAction) => {
              if (dismissAction.reason === DismissReason.PRESS_BACK && this.onboardingStepIndex > 0) {
                this.onboardingStepIndex = Math.max(0, this.onboardingStepIndex - 1);
                return;
              }
              dismissAction.dismiss();
            },
            () => {
              this.isOnboardingSheetVisible = false;
              if (!this.store.onboardingCompleted) {
                this.store.onboardingCompleted = true;
                void AppPrefsService.savePreferences(this.getUIContext().getHostContext(), this.store);
              }
            }
          )
        )
    }
    .width('100%')
    .height(LayoutPolicy.matchParent)
    .backgroundColor($r('app.color.page_bg'))
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
    .bindSheet(
      this.isSheetVisible!!,
      this.sheetModalBuilder(),
      buildAdaptiveSheetOptions(
        this.sheetTitle,
        this.sheetSubtitle,
        this.env,
        this.store.immersiveEnabled,
        this.store.activeAccentHex,
        () => this.closeSheet(),
        this.activeSheetKind === ActiveSheetKind.ANNOUNCEMENT_DETAIL
      )
    )
  }
}
