import { AppStorageV2, curves, LengthMetrics } from '@kit.ArkUI';
import { HdsNavDestination, HdsNavDestinationTitleMode } from '@kit.UIDesignKit';
import { AppNavBridge } from '../common/AppNavBridge';
import { MaterialManager } from '../common/MaterialManager';
import { CARD_SHADOW } from '../common/ShuYoTheme';
import { WINDOW_ENV_KEY, WindowEnvState } from '../common/WindowEnvState';
import { HdsServiceListCard, ShuYoSectionTitle } from '../components/HdsCardComponents';
import { ImmersiveSelect } from '../components/ImmersiveSelect';
import { SHUYO_STORE_KEY, ShuYoStore } from '../data/ShuYoDemoStore';
import { ClassroomCourseEntry, ClassroomItem } from '../model/ShuYoModels';
import { AppPrefsService } from '../services/AppPrefsService';
import { CampusOpenDataSync } from '../services/CampusOpenDataSync';

const VIEW_MODE_LABELS: Array<string> = ['找空教室', '教室安排'];
const WEEKDAY_TINY: Array<string> = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'];

@Builder
export function ClassroomDestinationBuilder() {
  ClassroomDestination({
    store: AppStorageV2.connect(ShuYoStore, SHUYO_STORE_KEY, () => new ShuYoStore()) as ShuYoStore,
    env: AppStorageV2.connect(WindowEnvState, WINDOW_ENV_KEY, () => new WindowEnvState()) as WindowEnvState,
    onSelectClassroom: (room: ClassroomItem) => AppNavBridge.openClassroomDetail(room)
  })
}

@ComponentV2
export struct ClassroomDestination {
  @Param @Require store: ShuYoStore;
  @Param @Require env: WindowEnvState;
  @Event onSelectClassroom: (room: ClassroomItem) => void = () => {};

  private readonly listScroller: Scroller = new Scroller();
  private navPathStack: NavPathStack | undefined = undefined;
  private filterTimerId: number = -1;

  @Local viewModeIdx: number = 0; // 0 = 找空教室, 1 = 教室安排
  @Local searchKeyword: string = '';
  @Local visibleRooms: Array<ClassroomItem> = [];
  @Local isRefreshing: boolean = false;
  private dayOptions: Array<string> = [];

  aboutToAppear(): void {
    this.dayOptions = this.buildSevenDayOptions();
    this.syncQueryResults();
    if (!this.store.liveClassroomLoaded && !this.store.isLoadingClassrooms) {
      void this.triggerLiveClassroomSync(false);
    }
  }

  aboutToDisappear(): void {
    if (this.filterTimerId !== -1) {
      clearTimeout(this.filterTimerId);
      this.filterTimerId = -1;
    }
  }

  private buildSevenDayOptions(): Array<string> {
    const out: Array<string> = [
      AppPrefsService.str($r('app.string.day_today')),
      AppPrefsService.str($r('app.string.day_tomorrow')),
      AppPrefsService.str($r('app.string.day_after_tomorrow'))
    ];
    const nowMs: number = Date.now();
    for (let offset = 3; offset <= 6; offset++) {
      const d: Date = new Date(nowMs + offset * 24 * 3600 * 1000);
      out.push(`${d.getMonth() + 1}-${d.getDate()} ${WEEKDAY_TINY[d.getDay()]}`);
    }
    return out;
  }

  private async triggerLiveClassroomSync(showToast: boolean = false): Promise<void> {
    this.isRefreshing = true;
    try {
      const bName: string = this.store.classroomBuildings[this.store.classroomBuildingIndex] ??
        AppPrefsService.str($r('app.string.building_all'));
      const res = await CampusOpenDataSync.syncClassrooms(this.store, this.store.classroomDayOffset, bName);
      this.syncQueryResults();
      if (showToast) {
        AppNavBridge.notify(AppPrefsService.str($r('app.string.classroom_title')), res.message);
      }
    } finally {
      this.isRefreshing = false;
    }
  }

  @Monitor('store.dataRevision')
  onDataRevisionChanged(): void {
    this.syncQueryResults();
  }

  private scheduleFilter(): void {
    if (this.filterTimerId !== -1) {
      clearTimeout(this.filterTimerId);
    }
    this.filterTimerId = setTimeout(() => {
      this.filterTimerId = -1;
      this.syncQueryResults();
    }, 150);
  }

  private computeVisibleRooms(): Array<ClassroomItem> {
    const kw: string = this.searchKeyword.trim().toLowerCase();
    if (this.viewModeIdx === 0) {
      const freeList: Array<ClassroomItem> = this.store.filteredClassrooms;
      if (kw.length === 0) {
        return freeList;
      }
      return freeList.filter((r: ClassroomItem) =>
        r.roomName.toLowerCase().indexOf(kw) >= 0 ||
        r.buildingName.toLowerCase().indexOf(kw) >= 0 ||
        r.floorName.toLowerCase().indexOf(kw) >= 0
      );
    }

    // 「教室安排」视图：展示当前校区/楼宇内所有有课或匹配课程/教师/教室关键词的教室
    const allBuildings: string = AppPrefsService.str($r('app.string.building_all'));
    const campus: string = this.store.campusNames[this.store.classroomCampusIndex] ?? '';
    const building: string = this.store.classroomBuildings[this.store.classroomBuildingIndex] ?? allBuildings;
    return this.store.classrooms.filter((r: ClassroomItem) => {
      if (campus.length > 0 && r.campusName !== campus) {
        return false;
      }
      if (kw.length === 0 && building !== allBuildings && r.buildingName !== building) {
        return false;
      }
      if (kw.length === 0) {
        return r.occupiedSections.length > 0 || (r.courses !== undefined && r.courses.length > 0);
      }
      if (r.roomName.toLowerCase().indexOf(kw) >= 0 || r.buildingName.toLowerCase().indexOf(kw) >= 0) {
        return true;
      }
      const courses: Array<ClassroomCourseEntry> = r.courses ?? [];
      for (let i = 0; i < courses.length; i++) {
        if (courses[i].courseName.toLowerCase().indexOf(kw) >= 0 ||
          courses[i].teacherName.toLowerCase().indexOf(kw) >= 0) {
          return true;
        }
      }
      return false;
    });
  }

  private syncQueryResults(): void {
    const next: Array<ClassroomItem> = this.computeVisibleRooms();
    if (this.env.isAnimationReduced) {
      this.visibleRooms = next;
      return;
    }
    this.getUIContext().animateTo({ curve: curves.springMotion(0.36, 0.9) }, () => {
      this.visibleRooms = next;
    });
  }

  private arrangementSummary(room: ClassroomItem): string {
    const courses: Array<ClassroomCourseEntry> = room.courses ?? [];
    if (courses.length > 0) {
      return courses.slice(0, 2)
        .map((c: ClassroomCourseEntry) => `第${c.startSection}-${c.endSection}节 ${c.courseName}${c.teacherName.length > 0 ? '(' + c.teacherName + ')' : ''}`)
        .join('；');
    }
    if (room.occupiedSections.length > 0) {
      return `已占用第 ${room.occupiedSections.join(',')} 节`;
    }
    return '全天空闲';
  }

  private isOffHours(): boolean {
    const h: number = new Date().getHours();
    return h >= 23 || h < 7;
  }

  build() {
    HdsNavDestination() {
      Refresh({ refreshing: this.isRefreshing!! }) {
        List({ space: 10, scroller: this.listScroller }) {
          ListItem() {
            Column({ space: 12 }) {
              Search({
                value: this.searchKeyword,
                placeholder: this.viewModeIdx === 1
                  ? '搜索课程名、教师名或教室号…'
                  : '筛选教室号或教学楼…'
              })
                .height(40)
                .backgroundColor($r('app.color.card_bg'))
                .borderRadius($r('app.float.radius_pill'))
                .shadow(CARD_SHADOW)
                .onChange((val: string) => {
                  this.searchKeyword = val;
                  this.scheduleFilter();
                })
                .onSubmit((val: string) => {
                  this.searchKeyword = val;
                  this.syncQueryResults();
                })

              Column({ space: 10 }) {
                Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
                  ImmersiveSelect({
                    options: VIEW_MODE_LABELS,
                    selectedIndex: this.viewModeIdx,
                    accentHex: this.store.activeAccentHex,
                    immersiveEnabled: this.store.immersiveEnabled,
                    isDark: this.env.isDarkMode,
                    compact: true,
                    onSelectIndex: (idx: number) => {
                      this.viewModeIdx = idx;
                      this.syncQueryResults();
                    }
                  })

                  ImmersiveSelect({
                    options: this.dayOptions,
                    selectedIndex: Math.max(0, Math.min(this.store.classroomDayOffset, this.dayOptions.length - 1)),
                    accentHex: this.store.activeAccentHex,
                    immersiveEnabled: this.store.immersiveEnabled,
                    isDark: this.env.isDarkMode,
                    compact: true,
                    onSelectIndex: (idx: number) => {
                      this.store.classroomDayOffset = idx;
                      void this.triggerLiveClassroomSync(true);
                    }
                  })

                  ImmersiveSelect({
                    options: this.store.campusNames,
                    selectedIndex: this.store.classroomCampusIndex,
                    accentHex: this.store.activeAccentHex,
                    immersiveEnabled: this.store.immersiveEnabled,
                    isDark: this.env.isDarkMode,
                    compact: true,
                    onSelectIndex: (idx: number) => {
                      this.store.classroomCampusIndex = idx;
                      this.store.classroomBuildingIndex = 0;
                      this.syncQueryResults();
                      void this.triggerLiveClassroomSync(false);
                    }
                  })

                  ImmersiveSelect({
                    options: this.store.classroomBuildings,
                    selectedIndex: this.store.classroomBuildingIndex,
                    accentHex: this.store.activeAccentHex,
                    immersiveEnabled: this.store.immersiveEnabled,
                    isDark: this.env.isDarkMode,
                    compact: true,
                    onSelectIndex: (idx: number) => {
                      this.store.classroomBuildingIndex = idx;
                      this.syncQueryResults();
                      void this.triggerLiveClassroomSync(false);
                    }
                  })

                  if (this.viewModeIdx === 0) {
                    ImmersiveSelect({
                      options: this.store.classroomSectionLabels,
                      selectedIndex: this.store.classroomSectionIndex,
                      accentHex: this.store.activeAccentHex,
                      immersiveEnabled: this.store.immersiveEnabled,
                      isDark: this.env.isDarkMode,
                      compact: true,
                      onSelectIndex: (idx: number) => {
                        this.store.classroomSectionIndex = idx;
                        this.syncQueryResults();
                      }
                    })

                    ImmersiveSelect({
                      options: this.store.classroomTypes,
                      selectedIndex: this.store.classroomTypeIndex,
                      accentHex: this.store.activeAccentHex,
                      immersiveEnabled: this.store.immersiveEnabled,
                      isDark: this.env.isDarkMode,
                      compact: true,
                      onSelectIndex: (idx: number) => {
                        this.store.classroomTypeIndex = idx;
                        this.syncQueryResults();
                      }
                    })
                  }
                }
                .width('100%')
                .clip(false)

                if (this.isOffHours()) {
                  Text('提示：校外空教室查询服务通常于每日 07:00–23:00 开放')
                    .fontSize(11.5)
                    .fontColor($r('app.color.text_tertiary'))
                    .width('100%')
                }
              }
              .width('100%')
              .padding(14)
              .borderRadius($r('app.float.radius_card'))
              .backgroundColor($r('app.color.card_bg'))
              .shadow(CARD_SHADOW)
              .clip(false)

              ShuYoSectionTitle({
                title: this.viewModeIdx === 0
                  ? AppPrefsService.fmt($r('app.string.classroom_result_fmt'), this.visibleRooms.length)
                  : `教室排课安排（${this.visibleRooms.length} 间）`,
                actionText: this.store.liveClassroomLoaded
                  ? AppPrefsService.str($r('app.string.classroom_live_online'))
                  : AppPrefsService.str($r('app.string.classroom_refresh_direct')),
                accentHex: this.store.activeAccentHex,
                onActionClick: () => {
                  void this.triggerLiveClassroomSync(true);
                }
              })
            }
            .width('100%')
            .padding({ left: this.env.horizontalPadding, right: this.env.horizontalPadding })
            .clip(false)
          }
          .clip(false)

          if (this.visibleRooms.length === 0) {
            ListItem() {
              Column({ space: 8 }) {
                SymbolGlyph($r('sys.symbol.building'))
                  .fontSize(36)
                  .fontColor([$r('app.color.icon_secondary')])
                Text(this.viewModeIdx === 0 ? $r('app.string.classroom_empty_result') : '未找到匹配的教室安排')
                  .fontSize(13)
                  .fontColor($r('app.color.text_secondary'))
              }
              .width('100%')
              .padding(32)
              .borderRadius($r('app.float.radius_card'))
              .backgroundColor($r('app.color.card_bg'))
              .shadow(CARD_SHADOW)
            }
            .padding({ left: this.env.horizontalPadding, right: this.env.horizontalPadding })
          } else {
            Repeat<ClassroomItem>(this.visibleRooms)
              .each((ri: RepeatItem<ClassroomItem>) => {
                ListItem() {
                  HdsServiceListCard({
                    primaryText: `${ri.item.roomName} · ${ri.item.roomType}`,
                    secondaryText: this.viewModeIdx === 0
                      ? AppPrefsService.fmt($r('app.string.classroom_item_detail_fmt'), ri.item.buildingName, ri.item.floorName, ri.item.seats)
                      : this.arrangementSummary(ri.item),
                    symbolRes: $r('sys.symbol.building_fill'),
                    accentHex: this.viewModeIdx === 0 ? '#0D9488' : this.store.activeAccentHex,
                    suffixText: this.viewModeIdx === 0
                      ? AppPrefsService.str($r('app.string.classroom_status_free'))
                      : `${(ri.item.courses ?? []).length > 0 ? (ri.item.courses ?? []).length + ' 门' : ri.item.occupiedSections.length + ' 节'}`,
                    onCardClick: () => this.onSelectClassroom(ri.item)
                  })
                }
                .padding({ left: this.env.horizontalPadding, right: this.env.horizontalPadding })
              })
              .key((room: ClassroomItem) => `${room.id}-${this.viewModeIdx}-${this.store.classroomSectionIndex}`)
              .virtualScroll({ totalCount: this.visibleRooms.length, reusable: true })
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
        void this.triggerLiveClassroomSync(true);
      })
      .width('100%')
      .height('100%')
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
          mainTitle: $r('app.string.classroom_title')
        },
        menu: {
          value: [
            {
              content: {
                icon: $r('sys.symbol.arrow_clockwise'),
                label: $r('app.string.classroom_refresh_menu'),
                action: () => {
                  void this.triggerLiveClassroomSync(true);
                }
              }
            }
          ]
        }
      }
    })
    .bindToScrollable([this.listScroller])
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
