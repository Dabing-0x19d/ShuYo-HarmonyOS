import { common } from '@kit.AbilityKit';
import { curves, LengthMetrics } from '@kit.ArkUI';
import { HdsNavigation, HdsNavigationTitleMode } from '@kit.UIDesignKit';
import { MaterialManager } from '../common/MaterialManager';
import { TermWeekHelper } from '../common/TermWeekHelper';
import { WindowEnvState } from '../common/WindowEnvState';
import { HdsServiceListCard } from '../components/HdsCardComponents';
import { ImmersiveSelect } from '../components/ImmersiveSelect';
import { ScheduleDisplaySheet } from '../components/ScheduleDisplaySheet';
import { ScheduleGridView } from '../components/ScheduleGridView';
import { ScheduleListView } from '../components/ScheduleListView';
import { ShuYoStore } from '../data/ShuYoDemoStore';
import { CourseSession, TermScheduleBundle } from '../model/ShuYoModels';
import { AppPrefsService } from '../services/AppPrefsService';
import { AcademicTermRef } from '../services/AcademicApiService';
import { CampusOpenDataSync } from '../services/CampusOpenDataSync';
import { IcsExportResult, ScheduleIcsExportService } from '../services/ScheduleIcsExportService';
import { WidgetDataBridge } from '../services/WidgetDataBridge';
import { buildAdaptiveSheetOptions } from '../sheets/SheetConfigHelper';

@ComponentV2
export struct ScheduleTabPage {
  @Param @Require store: ShuYoStore;
  @Param @Require env: WindowEnvState;
  @Event onSelectCourse: (session: CourseSession) => void = () => {};
  @Event onOpenScheduleShare: () => void = () => {};
  @Event onOpenSettings: () => void = () => {};
  @Event onNotify: (title: string, msg: string) => void = () => {};

  private readonly navPathStack: NavPathStack = new NavPathStack();
  private readonly scroller: Scroller = new Scroller();
  @Local isDisplaySheetVisible: boolean = false;
  @Local isRefreshing: boolean = false;
  @Local untimedExpanded: boolean = true;
  @Local selectedHistTermIdx: number = 0;
  @Local isLoadingHistTerm: boolean = false;

  private syncScheduleWidgets(forceManual: boolean = true): void {
    const ctx = this.getUIContext().getHostContext();
    void AppPrefsService.savePreferences(ctx, this.store);
    WidgetDataBridge.syncSnapshotAndReloadForms(ctx, this.store, forceManual);
  }

  private maxCourseWeekOf(bundle: TermScheduleBundle): number {
    let maxW: number = 0;
    for (let i = 0; i < bundle.sessions.length; i++) {
      const wList: Array<number> = bundle.sessions[i].weeks;
      for (let j = 0; j < wList.length; j++) {
        if (wList[j] > maxW) {
          maxW = wList[j];
        }
      }
    }
    return maxW;
  }

  private unloadedHistoricalTerms(): Array<AcademicTermRef> {
    const loadedKeys: Set<string> = new Set<string>(this.store.scheduleBundles.map((b: TermScheduleBundle) => b.termKey));
    return this.store.availableAcademicTerms.filter((t: AcademicTermRef) => !loadedKeys.has(t.termKey));
  }

  private async handleLoadHistoricalTerm(): Promise<void> {
    const candidates: Array<AcademicTermRef> = this.unloadedHistoricalTerms();
    const target: AcademicTermRef | undefined = candidates[this.selectedHistTermIdx] ?? candidates[0];
    if (target === undefined || this.isLoadingHistTerm) {
      return;
    }
    this.isLoadingHistTerm = true;
    try {
      const ok: boolean = await CampusOpenDataSync.loadHistoricalTermSchedule(
        this.store,
        target,
        this.getUIContext().getHostContext()
      );
      this.selectedHistTermIdx = 0;
      this.onNotify('历史课表', ok ? `已加载 ${target.termLabel}` : '加载失败，请检查校园网或 WebVPN 状态');
    } finally {
      this.isLoadingHistTerm = false;
    }
  }

  private termLabels(): Array<string> {
    return this.store.scheduleBundles.map((b: TermScheduleBundle) =>
      b.termKey === this.store.primaryTermKey ? `${b.termLabel}（常用）` : b.termLabel
    );
  }

  private weekLabels(): Array<string> {
    const arr: Array<string> = [];
    for (let i = 1; i <= 16; i++) {
      arr.push(AppPrefsService.fmt($r('app.string.week_num_fmt'), i));
    }
    return arr;
  }

  private async handleRefreshSchedule(): Promise<void> {
    this.isRefreshing = true;
    try {
      const res = await CampusOpenDataSync.syncAcademicSchedules(
        this.store,
        this.getUIContext().getHostContext()
      );
      this.onNotify(AppPrefsService.str($r('app.string.schedule_academic_title')), res.message);
    } finally {
      this.isRefreshing = false;
    }
  }

  private async handleExportScheduleIcs(): Promise<void> {
    const ctx: common.UIAbilityContext | undefined =
      this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (ctx === undefined) {
      this.onNotify(
        AppPrefsService.str($r('app.string.schedule_export_fail')),
        AppPrefsService.str($r('app.string.schedule_no_ctx'))
      );
      return;
    }
    const res: IcsExportResult = await ScheduleIcsExportService.exportAndShare(
      ctx,
      this.store.currentBundle,
      this.store.selectedWeek
    );
    if (!res.ok) {
      this.onNotify(AppPrefsService.str($r('app.string.schedule_export_title')), res.message);
    }
  }

  private toggleViewMode(): void {
    const apply = (): void => {
      this.store.scheduleViewIsList = !this.store.scheduleViewIsList;
    };
    if (this.env.isAnimationReduced) {
      apply();
    } else {
      this.getUIContext().animateTo({ curve: curves.springMotion(0.36, 0.88) }, apply);
    }
  }

  @Builder
  private displaySettingsSheetBuilder() {
    ScheduleDisplaySheet({
      store: this.store,
      env: this.env,
      weekLabels: this.weekLabels(),
      unloadedHistoricalTerms: this.unloadedHistoricalTerms(),
      selectedHistTermIdx: this.selectedHistTermIdx,
      isLoadingHistTerm: this.isLoadingHistTerm,
      onSyncScheduleWidgets: (withReminders: boolean) => this.syncScheduleWidgets(withReminders),
      onSelectHistTermIdx: (idx: number) => {
        this.selectedHistTermIdx = idx;
      },
      onLoadHistoricalTerm: () => {
        void this.handleLoadHistoricalTerm();
      },
      onOpenScheduleShare: () => {
        this.isDisplaySheetVisible = false;
        this.onOpenScheduleShare();
      },
      onExportIcs: () => {
        this.isDisplaySheetVisible = false;
        void this.handleExportScheduleIcs();
      },
      onNotify: (t: string, m: string) => this.onNotify(t, m)
    })
  }

  build() {
    HdsNavigation(this.navPathStack) {
      Refresh({ refreshing: this.isRefreshing!! }) {
        Scroll(this.scroller) {
          Column({ space: 14 }) {
            Row({ space: 8 }) {
              ImmersiveSelect({
                options: this.termLabels(),
                selectedIndex: this.store.selectedTermIndex,
                accentHex: this.store.activeAccentHex,
                immersiveEnabled: this.store.immersiveEnabled,
                isDark: this.env.isDarkMode,
                compact: true,
                onSelectIndex: (idx: number, val: string) => {
                  this.store.selectedTermIndex = idx;
                  const bundle: TermScheduleBundle = this.store.currentBundle;
                  this.store.selectedWeek = TermWeekHelper.computeCurrentWeek(
                    bundle.termKey,
                    16,
                    this.maxCourseWeekOf(bundle)
                  );
                  this.syncScheduleWidgets(true);
                  this.onNotify(
                    AppPrefsService.str($r('app.string.schedule_term_switched')),
                    AppPrefsService.fmt($r('app.string.schedule_term_week_fmt'), val, this.store.selectedWeek)
                  );
                }
              })

              ImmersiveSelect({
                options: this.weekLabels(),
                selectedIndex: Math.max(0, this.store.selectedWeek - 1),
                accentHex: this.store.activeAccentHex,
                immersiveEnabled: this.store.immersiveEnabled,
                isDark: this.env.isDarkMode,
                compact: true,
                onSelectIndex: (idx: number) => {
                  this.store.selectedWeek = idx + 1;
                  this.syncScheduleWidgets(true);
                }
              })

              Blank()

              Text($r('app.string.course_count_fmt', this.store.currentWeekSessions.length))
                .fontSize(12)
                .fontColor($r('app.color.text_secondary'))
                .maxLines(1)
                .flexShrink(0)
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
            .padding({ top: 4, bottom: 4 })
            .clip(false)

            if (this.store.scheduleViewIsList) {
              ScheduleListView({
                sessions: this.store.currentWeekSessions,
                accentHex: this.store.activeAccentHex,
                onSelectCourse: (course: CourseSession) => this.onSelectCourse(course)
              })
            } else {
              ScheduleGridView({
                sessions: this.store.currentWeekSessions,
                allTermSessions: this.store.currentBundle.sessions,
                currentWeek: this.store.selectedWeek,
                isWide: !this.env.isCompact,
                accentHex: this.store.activeAccentHex,
                colorful: this.store.scheduleColorful,
                showTeacher: this.store.scheduleShowTeacher,
                showCredit: this.store.scheduleShowCredit,
                showNote: this.store.scheduleShowNote,
                showNonCurrentWeek: this.store.scheduleShowNonCurrentWeek,
                colorSeed: this.store.scheduleColorSeed,
                onSelectCourse: (course: CourseSession) => this.onSelectCourse(course)
              })
            }

            if ((this.store.currentBundle.untimedCourses ?? []).length > 0) {
              Column({ space: 10 }) {
                Row({ space: 8 }) {
                  Text(`未排时间 / 实践课程（${(this.store.currentBundle.untimedCourses ?? []).length} 门）`)
                    .fontSize(15)
                    .fontWeight(FontWeight.Bold)
                    .fontColor($r('app.color.text_primary'))
                    .layoutWeight(1)
                  SymbolGlyph($r('sys.symbol.chevron_right'))
                    .fontSize(14)
                    .fontColor([$r('app.color.icon_secondary')])
                    .rotate({ angle: this.untimedExpanded ? 90 : 0 })
                }
                .width('100%')
                .onClick(() => {
                  const toggle = (): void => { this.untimedExpanded = !this.untimedExpanded; };
                  if (this.env.isAnimationReduced) { toggle(); } else {
                    this.getUIContext().animateTo({ curve: curves.springMotion(0.38, 0.88) }, toggle);
                  }
                })

                if (this.untimedExpanded) {
                  ForEach(this.store.currentBundle.untimedCourses ?? [], (uc: CourseSession) => {
                    HdsServiceListCard({
                      primaryText: uc.courseName,
                      secondaryText: `${uc.teacherName} · ${uc.weeksText}${uc.credit.length > 0 ? ' · ' + uc.credit + '学分' : ''}`,
                      symbolRes: $r('sys.symbol.doc_text'),
                      accentHex: this.store.activeAccentHex,
                      showArrow: false,
                      onCardClick: () => this.onSelectCourse(uc)
                    })
                  }, (uc: CourseSession) => uc.id)
                }
              }
              .width('100%')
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
          .clip(false)
        }
        .width('100%')
        .height('100%')
        .align(Alignment.Top)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .backgroundColor($r('app.color.page_bg'))
      }
      .onRefreshing(() => {
        void this.handleRefreshSchedule();
      })
      .width('100%')
      .height('100%')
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
          mainTitle: $r('app.string.tab_schedule')
        },
        menu: {
          value: [
            {
              content: {
                icon: $r('sys.symbol.slider_horizontal_2'),
                label: '显示设置',
                action: () => {
                  this.isDisplaySheetVisible = true;
                }
              }
            },
            {
              content: {
                icon: this.store.scheduleViewIsList ? $r('sys.symbol.square_grid_2x2') : $r('sys.symbol.list_bullet'),
                label: this.store.scheduleViewIsList
                  ? $r('app.string.schedule_grid_view')
                  : $r('app.string.schedule_list_view'),
                action: () => this.toggleViewMode()
              }
            },
            {
              content: {
                icon: $r('sys.symbol.arrow_clockwise'),
                label: $r('app.string.schedule_sync_menu'),
                action: () => {
                  void this.handleRefreshSchedule();
                }
              }
            },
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
    .bindSheet(
      this.isDisplaySheetVisible!!,
      this.displaySettingsSheetBuilder(),
      buildAdaptiveSheetOptions(
        '课表显示与校准',
        '配色、显示项、教学周校准与分享',
        this.env,
        this.store.immersiveEnabled,
        this.store.activeAccentHex,
        () => {
          this.isDisplaySheetVisible = false;
        },
        false
      )
    )
    .width('100%')
    .height(LayoutPolicy.matchParent)
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
  }
}
