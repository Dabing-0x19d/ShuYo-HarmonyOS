import { curves, LengthMetrics } from '@kit.ArkUI';
import { HdsNavigation, HdsNavigationTitleMode } from '@kit.UIDesignKit';
import { MaterialManager } from '../common/MaterialManager';
import { CARD_SHADOW } from '../common/ShuYoTheme';
import { WindowEnvState } from '../common/WindowEnvState';
import { HdsServiceListCard } from '../components/HdsCardComponents';
import {
  RateCollapseToggleButton,
  RateFilterBar,
  RateMyScheduleStrip,
  RateRecentStrip,
  RateScrollRevealBox,
  RateTeacherStrip
} from '../components/RateDiscoveryStrips';
import { ShuYoStore } from '../data/ShuYoDemoStore';
import { RateUnitItem } from '../model/ShuYoModels';
import { AppPrefsService } from '../services/AppPrefsService';
import { CampusOpenDataSync } from '../services/CampusOpenDataSync';
import {
  CourseReviewApiService,
  RateRankingPageResult,
  RateSearchBundle,
  RateTeacherSummary
} from '../services/CourseReviewApiService';
import { RateStudentCenterSheetContent } from '../sheets/RateStudentCenterSheet';
import { buildAdaptiveSheetOptions } from '../sheets/SheetConfigHelper';

const RANKING_LABELS: Array<string> = ['全部精选', '通识课榜', '核心通识榜', '体育课榜', '公共基础榜'];
const RANKING_KEYS: Array<string> = ['', 'general', 'core_general', 'pe', 'public'];

@ComponentV2
export struct RateTabPage {
  @Param @Require store: ShuYoStore;
  @Param @Require env: WindowEnvState;
  @Event onSelectRateUnit: (unit: RateUnitItem) => void = () => {};
  @Event onOpenSettings: () => void = () => {};
  @Event onNotify: (title: string, msg: string) => void = () => {};

  private readonly navPathStack: NavPathStack = new NavPathStack();
  private readonly listScroller: Scroller = new Scroller();
  private readonly sectionTransition: TransitionEffect = TransitionEffect.OPACITY
    .combine(TransitionEffect.translate({ y: -6 }));
  private readonly featuredItemTransition: TransitionEffect = TransitionEffect.OPACITY
    .combine(TransitionEffect.scale({ x: 0.72, y: 0.72, centerY: 0 }))
    .combine(TransitionEffect.translate({ y: -16 }))
    .animation({ curve: curves.springMotion(0.45, 0.78) });

  @Local searchKeyword: string = '';
  @Local remoteSearchResults: Array<RateUnitItem> = [];
  @Local remoteSearchTeachers: Array<RateTeacherSummary> = [];
  @Local remoteBoardItems: Array<RateUnitItem> = [];
  @Local displayItems: Array<RateUnitItem> = [];
  @Local remoteBoardMode: string = 'home'; // 'home' | 'ranking' | 'college'
  @Local selectedRankIdx: number = 0;
  @Local rankSubcategories: Array<string> = [];
  @Local selectedSubIdx: number = 0;
  @Local currentRankPage: number = 1;
  @Local hasMoreRankPage: boolean = false;
  @Local isLoadingBoard: boolean = false;
  @Local isRefreshing: boolean = false;
  @Local isStudentSheetVisible: boolean = false;

  private searchSeq: number = 0;
  private boardSeq: number = 0;
  private searchTimerId: number = -1;

  aboutToAppear(): void {
    this.syncDisplayList();
    if (!this.store.liveRateLoaded && !this.store.isLoadingRate) {
      void CampusOpenDataSync.syncCourseReviews(this.store);
    }
  }

  aboutToDisappear(): void {
    if (this.searchTimerId !== -1) {
      clearTimeout(this.searchTimerId);
      this.searchTimerId = -1;
    }
  }

  @Monitor('store.dataRevision')
  onDataRevisionChanged(): void {
    this.syncDisplayList();
  }

  @Builder
  private studentCenterSheetBuilder() {
    RateStudentCenterSheetContent({
      initialTab: 0,
      accentHex: this.store.activeAccentHex,
      immersiveEnabled: this.store.immersiveEnabled,
      isDark: this.env.isDarkMode,
      bottomInsetVp: this.env.bottomInsetVp,
      onSelectUnit: (unit: RateUnitItem) => {
        this.isStudentSheetVisible = false;
        this.onSelectRateUnit(unit);
      },
      onNotify: (t: string, m: string) => this.onNotify(t, m)
    })
  }

  private scheduleRemoteSearch(kw: string): void {
    if (this.searchTimerId !== -1) {
      clearTimeout(this.searchTimerId);
      this.searchTimerId = -1;
    }
    const trimmed: string = kw.trim();
    if (trimmed.length === 0) {
      this.remoteSearchResults = [];
      this.remoteSearchTeachers = [];
      this.syncDisplayList();
      return;
    }
    // 学院浏览模式直接在当前学院课程内即时本地筛选
    if (this.remoteBoardMode === 'college' && this.remoteBoardItems.length > 0) {
      this.syncDisplayList();
      return;
    }
    this.searchTimerId = setTimeout(() => {
      this.searchTimerId = -1;
      void this.runRemoteSearch(trimmed);
    }, 280);
  }

  private async runRemoteSearch(kw: string): Promise<void> {
    const seq: number = ++this.searchSeq;
    const trimmed: string = kw.trim();
    if (trimmed.length === 0) {
      this.remoteSearchResults = [];
      this.remoteSearchTeachers = [];
      this.syncDisplayList();
      return;
    }
    if (this.remoteBoardMode === 'college' && this.remoteBoardItems.length > 0) {
      this.syncDisplayList();
      return;
    }
    this.isLoadingBoard = true;
    try {
      const bundle: RateSearchBundle = await CourseReviewApiService.searchBundle(trimmed);
      if (seq !== this.searchSeq) {
        return;
      }
      this.remoteSearchResults = bundle.units;
      this.remoteSearchTeachers = bundle.teachers;
      this.syncDisplayList();
    } finally {
      if (seq === this.searchSeq) {
        this.isLoadingBoard = false;
      }
    }
  }

  private async openTeacherFirstUnit(teacher: RateTeacherSummary): Promise<void> {
    this.isLoadingBoard = true;
    try {
      const units: Array<RateUnitItem> = await CourseReviewApiService.fetchTeacherDetail(teacher.id);
      if (units.length > 0) {
        this.onSelectRateUnit(units[0]);
      } else {
        this.onNotify(teacher.name, '暂无该教师的课程评价');
      }
    } finally {
      this.isLoadingBoard = false;
    }
  }

  private subFilterOptions(): Array<string> {
    return ['全部分类', ...this.rankSubcategories];
  }

  private async loadRankingCategory(rankIdx: number, subIdx: number, page: number, append: boolean): Promise<void> {
    const seq: number = ++this.boardSeq;
    const key: string = RANKING_KEYS[rankIdx] ?? '';
    if (key.length === 0) {
      this.remoteBoardMode = 'home';
      this.remoteBoardItems = [];
      this.rankSubcategories = [];
      this.selectedSubIdx = 0;
      this.currentRankPage = 1;
      this.hasMoreRankPage = false;
      this.syncDisplayList();
      return;
    }
    const subKey: string = subIdx > 0 ? (this.rankSubcategories[subIdx - 1] ?? '') : '';
    this.remoteBoardMode = 'ranking';
    this.isLoadingBoard = true;
    try {
      const result: RateRankingPageResult = await CourseReviewApiService.fetchRankingPage(key, subKey, page);
      if (seq !== this.boardSeq) {
        return;
      }
      if (!append && result.subcategories.length > 0) {
        this.rankSubcategories = result.subcategories;
      } else if (!append && subIdx === 0 && result.subcategories.length === 0) {
        this.rankSubcategories = [];
      }
      if (append) {
        const seen: Set<string> = new Set<string>(this.remoteBoardItems.map((u: RateUnitItem) => u.id));
        const merged: Array<RateUnitItem> = [...this.remoteBoardItems];
        for (let i = 0; i < result.items.length; i++) {
          if (!seen.has(result.items[i].id)) {
            seen.add(result.items[i].id);
            merged.push(result.items[i]);
          }
        }
        this.remoteBoardItems = merged;
      } else {
        this.remoteBoardItems = result.items;
      }
      this.currentRankPage = page;
      this.hasMoreRankPage = result.hasMore;
      this.syncDisplayList();
    } finally {
      if (seq === this.boardSeq) {
        this.isLoadingBoard = false;
      }
    }
  }

  private async loadCollegeCourses(collegeIndex: number, forceRefresh: boolean = false): Promise<void> {
    const seq: number = ++this.boardSeq;
    const allLabel: string = AppPrefsService.str($r('app.string.college_all'));
    const collegeName: string = this.store.rateColleges[collegeIndex] ?? allLabel;
    this.rankSubcategories = [];
    this.selectedSubIdx = 0;
    if (collegeIndex === 0 || collegeName === allLabel) {
      if (this.selectedRankIdx > 0) {
        await this.loadRankingCategory(this.selectedRankIdx, 0, 1, false);
      } else {
        this.remoteBoardMode = 'home';
        this.remoteBoardItems = [];
        this.hasMoreRankPage = false;
        this.syncDisplayList();
      }
      return;
    }
    this.remoteBoardMode = 'college';
    this.hasMoreRankPage = false;
    this.isLoadingBoard = true;
    try {
      const courses: Array<RateUnitItem> = await CourseReviewApiService.fetchCollegeCourses(collegeName, forceRefresh);
      if (seq !== this.boardSeq) {
        return;
      }
      this.remoteBoardItems = courses;
      this.syncDisplayList();
    } finally {
      if (seq === this.boardSeq) {
        this.isLoadingBoard = false;
      }
    }
  }

  private async handleRefreshAll(showToast: boolean): Promise<void> {
    this.isRefreshing = true;
    CourseReviewApiService.clearQueryCache();
    try {
      const cnt: number = await CampusOpenDataSync.syncCourseReviews(this.store);
      if (this.remoteBoardMode === 'ranking') {
        await this.loadRankingCategory(this.selectedRankIdx, this.selectedSubIdx, 1, false);
      } else if (this.remoteBoardMode === 'college') {
        await this.loadCollegeCourses(this.store.rateCollegeIndex, true);
      } else {
        this.syncDisplayList();
      }
      if (showToast) {
        this.onNotify(
          AppPrefsService.str($r('app.string.rate_sync_title')),
          cnt > 0
            ? AppPrefsService.fmt($r('app.string.rate_fetched_fmt'), cnt)
            : AppPrefsService.str($r('app.string.rate_showing_cache'))
        );
      }
    } finally {
      this.isRefreshing = false;
    }
  }

  private syncDisplayList(): void {
    const kw: string = this.searchKeyword.trim().toLowerCase();
    let next: Array<RateUnitItem> = [];
    if (this.remoteBoardMode === 'college' && this.remoteBoardItems.length > 0) {
      next = kw.length > 0
        ? this.remoteBoardItems.filter((item: RateUnitItem) =>
            item.courseName.toLowerCase().indexOf(kw) >= 0 ||
            item.courseCode.toLowerCase().indexOf(kw) >= 0 ||
            item.teacherName.toLowerCase().indexOf(kw) >= 0
          )
        : this.remoteBoardItems;
    } else if (kw.length > 0) {
      if (this.remoteSearchResults.length > 0) {
        next = this.remoteSearchResults;
      } else {
        next = this.store.filteredRateUnits.filter((item: RateUnitItem) =>
          item.courseName.toLowerCase().indexOf(kw) >= 0 ||
          item.teacherName.toLowerCase().indexOf(kw) >= 0 ||
          item.courseCode.toLowerCase().indexOf(kw) >= 0
        );
      }
    } else if (this.remoteBoardMode !== 'home' && this.remoteBoardItems.length > 0) {
      next = this.remoteBoardItems;
    } else {
      next = this.store.filteredRateUnits;
    }
    this.displayItems = next;
  }

  private currentBoardTitle(): string {
    if (this.remoteBoardMode === 'college') {
      const cName: string = this.store.rateColleges[this.store.rateCollegeIndex] ?? '';
      return `${cName} · 课程（${this.displayItems.length}）`;
    }
    if (this.searchKeyword.trim().length > 0) {
      return `课程与教师（${this.displayItems.length}）`;
    }
    if (this.remoteBoardMode === 'ranking') {
      const subLabel: string = this.selectedSubIdx > 0
        ? ` · ${this.rankSubcategories[this.selectedSubIdx - 1] ?? ''}`
        : '';
      return `${RANKING_LABELS[this.selectedRankIdx] ?? '评分榜'}${subLabel}（${this.displayItems.length}）`;
    }
    return `课评精选（${this.displayItems.length}）`;
  }

  private myScheduleUnits(): Array<RateUnitItem> {
    return this.store.rateUnits.filter((item: RateUnitItem) => item.inMySchedule);
  }

  private toggleScheduleCollapsed(): void {
    const next: boolean = !this.store.rateScheduleCollapsed;
    const apply = (): void => {
      this.store.rateScheduleCollapsed = next;
    };
    if (this.env.isAnimationReduced) {
      apply();
    } else {
      this.getUIContext().animateTo({ curve: curves.springMotion(0.45, 0.78) }, apply);
    }
    void AppPrefsService.savePreferences(this.getUIContext().getHostContext(), this.store);
  }

  private toggleRecentCollapsed(): void {
    const next: boolean = !this.store.rateRecentCollapsed;
    const apply = (): void => {
      this.store.rateRecentCollapsed = next;
    };
    if (this.env.isAnimationReduced) {
      apply();
    } else {
      this.getUIContext().animateTo({ curve: curves.springMotion(0.45, 0.78) }, apply);
    }
    void AppPrefsService.savePreferences(this.getUIContext().getHostContext(), this.store);
  }

  private toggleFeaturedCollapsed(): void {
    const next: boolean = !this.store.rateFeaturedCollapsed;
    const apply = (): void => {
      this.store.rateFeaturedCollapsed = next;
    };
    if (this.env.isAnimationReduced) {
      apply();
    } else {
      this.getUIContext().animateTo({ curve: curves.springMotion(0.45, 0.78) }, apply);
    }
    void AppPrefsService.savePreferences(this.getUIContext().getHostContext(), this.store);
  }

  build() {
    HdsNavigation(this.navPathStack) {
      Refresh({ refreshing: this.isRefreshing!! }) {
        List({ space: 10, scroller: this.listScroller }) {
          ListItem() {
            Column({ space: 14 }) {
              RateFilterBar({
                searchKeyword: this.searchKeyword,
                remoteBoardMode: this.remoteBoardMode,
                colleges: this.store.rateColleges,
                selectedCollegeIdx: this.store.rateCollegeIndex,
                rankLabels: RANKING_LABELS,
                selectedRankIdx: this.selectedRankIdx,
                subOptions: this.subFilterOptions(),
                selectedSubIdx: this.selectedSubIdx,
                showSubFilter: this.remoteBoardMode === 'ranking' && this.rankSubcategories.length > 0,
                accentHex: this.store.activeAccentHex,
                immersiveEnabled: this.store.immersiveEnabled,
                isDark: this.env.isDarkMode,
                onChangeSearch: (val: string) => {
                  this.searchKeyword = val;
                  if (val.trim().length > 0 && this.store.rateFeaturedCollapsed) {
                    this.store.rateFeaturedCollapsed = false;
                  }
                  this.syncDisplayList();
                  this.scheduleRemoteSearch(val);
                },
                onSubmitSearch: (val: string) => {
                  this.searchKeyword = val;
                  if (val.trim().length > 0 && this.store.rateFeaturedCollapsed) {
                    this.store.rateFeaturedCollapsed = false;
                  }
                  void this.runRemoteSearch(val);
                },
                onSelectCollege: (idx: number) => {
                  this.store.rateCollegeIndex = idx;
                  if (this.store.rateFeaturedCollapsed) {
                    this.store.rateFeaturedCollapsed = false;
                  }
                  void this.loadCollegeCourses(idx);
                },
                onSelectRank: (idx: number) => {
                  this.selectedRankIdx = idx;
                  this.selectedSubIdx = 0;
                  this.store.rateCollegeIndex = 0;
                  if (this.store.rateFeaturedCollapsed) {
                    this.store.rateFeaturedCollapsed = false;
                  }
                  void this.loadRankingCategory(idx, 0, 1, false);
                },
                onSelectSub: (idx: number) => {
                  this.selectedSubIdx = idx;
                  if (this.store.rateFeaturedCollapsed) {
                    this.store.rateFeaturedCollapsed = false;
                  }
                  void this.loadRankingCategory(this.selectedRankIdx, idx, 1, false);
                },
                onOpenMyReviews: () => {
                  this.isStudentSheetVisible = true;
                }
              })

              // 搜索命中的教师列表（对齐 ShuYo RateSearchPage 教师维度）
              if (this.searchKeyword.trim().length > 0 && this.remoteBoardMode !== 'college' && this.remoteSearchTeachers.length > 0) {
                RateTeacherStrip({
                  teachers: this.remoteSearchTeachers,
                  accentHex: this.store.activeAccentHex,
                  isAnimationReduced: this.env.isAnimationReduced,
                  onSelectTeacher: (t: RateTeacherSummary) => {
                    void this.openTeacherFirstUnit(t);
                  }
                })
                  .transition(this.sectionTransition)
              }

              // 本学期课表（支持折叠与弹簧动画）
              if (this.myScheduleUnits().length > 0 && this.searchKeyword.trim().length === 0) {
                RateMyScheduleStrip({
                  units: this.myScheduleUnits(),
                  collapsed: this.store.rateScheduleCollapsed,
                  accentHex: this.store.activeAccentHex,
                  isAnimationReduced: this.env.isAnimationReduced,
                  onToggleCollapse: () => this.toggleScheduleCollapsed(),
                  onSelectUnit: (unit: RateUnitItem) => this.onSelectRateUnit(unit)
                })
              }

              // 最近评价横向流（对齐 ShuYo RateHomePage recent）
              if (this.remoteBoardMode === 'home' && this.searchKeyword.trim().length === 0 && this.store.rateRecentUnits.length > 0) {
                RateRecentStrip({
                  units: this.store.rateRecentUnits,
                  collapsed: this.store.rateRecentCollapsed,
                  accentHex: this.store.activeAccentHex,
                  isAnimationReduced: this.env.isAnimationReduced,
                  onToggleCollapse: () => this.toggleRecentCollapsed(),
                  onSelectUnit: (unit: RateUnitItem) => this.onSelectRateUnit(unit)
                })
              }

              Row({ space: 8 }) {
                Text(this.currentBoardTitle())
                  .fontSize(16)
                  .fontWeight(FontWeight.Bold)
                  .fontColor($r('app.color.text_primary'))
                  .layoutWeight(1)
                if (this.isLoadingBoard) {
                  LoadingProgress().width(18).height(18).color(this.store.activeAccentHex)
                }
                RateCollapseToggleButton({
                  collapsed: this.store.rateFeaturedCollapsed,
                  accentHex: this.store.activeAccentHex,
                  isAnimationReduced: this.env.isAnimationReduced,
                  onToggle: () => this.toggleFeaturedCollapsed()
                })
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)
            }
            .width('100%')
            .padding({ left: this.env.horizontalPadding, right: this.env.horizontalPadding })
            .clip(false)
          }
          .clip(false)

          if (!this.store.rateFeaturedCollapsed) {
            Repeat<RateUnitItem>(this.displayItems)
              .each((ri: RepeatItem<RateUnitItem>) => {
                ListItem() {
                  RateScrollRevealBox({
                    fullWidth: true,
                    itemKey: `${ri.item.id}-${ri.item.averageScore}-${ri.item.reviewCount}`,
                    isAnimationReduced: this.env.isAnimationReduced
                  }) {
                    HdsServiceListCard({
                      primaryText: `${ri.item.courseName}（${ri.item.teacherName}）`,
                      secondaryText: `${ri.item.college} · ${ri.item.reviewCount} 份评价`,
                      showIcon: false,
                      accentHex: this.store.activeAccentHex,
                      suffixText: `${ri.item.averageScore.toFixed(1)}/10`,
                      onCardClick: () => this.onSelectRateUnit(ri.item)
                    })
                  }
                }
                .padding({ left: this.env.horizontalPadding, right: this.env.horizontalPadding })
                .transition(this.env.isAnimationReduced ? undefined : this.featuredItemTransition)
              })
              .key((unit: RateUnitItem) => `${unit.id}-${unit.averageScore}-${unit.reviewCount}`)
              .virtualScroll({ totalCount: this.displayItems.length, reusable: true })

            if (this.hasMoreRankPage && this.remoteBoardMode === 'ranking' && this.searchKeyword.trim().length === 0) {
              ListItem() {
                Button(this.isLoadingBoard ? '加载中…' : '加载更多榜单课程')
                  .width('100%')
                  .height(40)
                  .borderRadius($r('app.float.radius_pill'))
                  .backgroundColor($r('app.color.card_bg'))
                  .fontColor(this.store.activeAccentHex)
                  .fontSize(13)
                  .enabled(!this.isLoadingBoard)
                  .onClick(() => {
                    void this.loadRankingCategory(this.selectedRankIdx, this.selectedSubIdx, this.currentRankPage + 1, true);
                  })
              }
              .padding({ left: this.env.horizontalPadding, right: this.env.horizontalPadding, top: 4 })
              .transition(this.env.isAnimationReduced ? undefined : this.featuredItemTransition)
            }
          }
        }
        .width('100%')
        .height('100%')
        .cachedCount(8)
        .contentStartOffset(this.env.topAvoidPadding)
        .contentEndOffset(this.env.bottomAvoidPadding)
        .clip(false)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .backgroundColor($r('app.color.page_bg'))
      }
      .onRefreshing(() => {
        void this.handleRefreshAll(true);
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
        title: { mainTitle: $r('app.string.tab_rate') },
        menu: {
          value: [
            {
              content: {
                icon: $r('sys.symbol.arrow_clockwise'),
                label: $r('app.string.rate_refresh_menu'),
                action: () => {
                  void this.handleRefreshAll(true);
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
    .bindToScrollable([this.listScroller])
    .bindSheet(
      this.isStudentSheetVisible!!,
      this.studentCenterSheetBuilder(),
      buildAdaptiveSheetOptions(
        '我的评价',
        '我的课评记录与勘误反馈',
        this.env,
        this.store.immersiveEnabled,
        this.store.activeAccentHex,
        () => {
          this.isStudentSheetVisible = false;
        },
        false
      )
    )
    .width('100%')
    .height(LayoutPolicy.matchParent)
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
  }
}
