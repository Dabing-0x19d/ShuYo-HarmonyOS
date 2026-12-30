import { AppStorageV2, curves, LengthMetrics } from '@kit.ArkUI';
import { HdsNavDestination, HdsNavDestinationTitleMode } from '@kit.UIDesignKit';
import { AppNavBridge } from '../common/AppNavBridge';
import { MaterialManager } from '../common/MaterialManager';
import { CARD_SHADOW } from '../common/ShuYoTheme';
import { WINDOW_ENV_KEY, WindowEnvState } from '../common/WindowEnvState';
import { ShuYoSectionTitle } from '../components/HdsCardComponents';
import { ImmersiveSelect } from '../components/ImmersiveSelect';
import { AreaOverviewItem, LibraryAreaOverviewCard, LibraryGuideSheet } from '../components/LibraryGuideSheet';
import { SHUYO_STORE_KEY, ShuYoStore } from '../data/ShuYoDemoStore';
import { LibrarySeatItem } from '../model/ShuYoModels';
import { AppPrefsService } from '../services/AppPrefsService';
import { LibraryBookingApiService, LiveLibraryAreaRef } from '../services/LibraryBookingApiService';
import { buildAdaptiveSheetOptions } from '../sheets/SheetConfigHelper';

const LIB_DAY_OPTIONS: Array<string> = ['今天', '明天'];
const LIB_START_TIMES: Array<string> = [
  '08:00', '08:30', '09:00', '09:30', '10:00', '10:30', '11:00', '11:30',
  '12:00', '12:30', '13:00', '13:30', '14:00', '14:30', '15:00', '15:30',
  '16:00', '16:30', '17:00', '17:30', '18:00', '18:30', '19:00', '19:30',
  '20:00', '20:30', '21:00'
];
const LIB_END_TIMES: Array<string> = [
  '09:00', '09:30', '10:00', '10:30', '11:00', '11:30', '12:00', '12:30',
  '13:00', '13:30', '14:00', '14:30', '15:00', '15:30', '16:00', '16:30',
  '17:00', '17:30', '18:00', '18:30', '19:00', '19:30', '20:00', '20:30',
  '21:00', '21:30', '22:00'
];

@Builder
export function LibraryDestinationBuilder() {
  LibraryDestination({
    store: AppStorageV2.connect(ShuYoStore, SHUYO_STORE_KEY, () => new ShuYoStore()) as ShuYoStore,
    env: AppStorageV2.connect(WindowEnvState, WINDOW_ENV_KEY, () => new WindowEnvState()) as WindowEnvState,
    onSelectSeat: (seatNo: string) => AppNavBridge.openLibrarySeat(seatNo),
    onOpenMyBookings: () => AppNavBridge.openMyLibraryBookings()
  })
}

@ComponentV2
export struct LibraryDestination {
  @Param @Require store: ShuYoStore;
  @Param @Require env: WindowEnvState;
  @Event onSelectSeat: (seatNo: string) => void = () => {};
  @Event onOpenMyBookings: () => void = () => {};

  private readonly scroller: Scroller = new Scroller();
  private navPathStack: NavPathStack | undefined = undefined;
  private readonly panelTransition: TransitionEffect = TransitionEffect.OPACITY
    .combine(TransitionEffect.translate({ y: -6 }));

  @Local liveAreas: Array<LiveLibraryAreaRef> = [];
  @Local isSyncing: boolean = false;
  @Local isRefreshing: boolean = false;
  @Local isGuideSheetVisible: boolean = false;
  @Local showAreaOverview: boolean = false;
  @Local loadingOverview: boolean = false;
  @Local areaOverviews: Array<AreaOverviewItem> = [];

  aboutToAppear(): void {
    if (this.store.isLoggedIn) {
      void this.syncLiveVenue(false);
    }
  }

  private startTimeIndex(): number {
    const idx: number = LIB_START_TIMES.indexOf(this.store.libraryStartTime);
    return idx >= 0 ? idx : 1;
  }

  private endTimeIndex(): number {
    const idx: number = LIB_END_TIMES.indexOf(this.store.libraryEndTime);
    return idx >= 0 ? idx : 5;
  }

  private timeToMinutes(hhmm: string): number {
    const p: Array<string> = hhmm.split(':');
    return (Number(p[0]) || 0) * 60 + (Number(p[1]) || 0);
  }

  private handleStartTimeSelected(idx: number): void {
    const picked: string = LIB_START_TIMES[idx] ?? '08:30';
    this.store.libraryStartTime = picked;
    // 确保结束时间晚于开始时间至少 30 分钟
    const startMin: number = this.timeToMinutes(picked);
    if (this.timeToMinutes(this.store.libraryEndTime) <= startMin) {
      for (let i = 0; i < LIB_END_TIMES.length; i++) {
        if (this.timeToMinutes(LIB_END_TIMES[i]) >= startMin + 60) {
          this.store.libraryEndTime = LIB_END_TIMES[i];
          break;
        }
      }
      if (this.timeToMinutes(this.store.libraryEndTime) <= startMin) {
        this.store.libraryEndTime = LIB_END_TIMES[LIB_END_TIMES.length - 1];
      }
    }
    if (this.liveAreas.length > 0) {
      void this.syncLiveSeats();
    }
  }

  private handleEndTimeSelected(idx: number): void {
    const picked: string = LIB_END_TIMES[idx] ?? '11:30';
    if (this.timeToMinutes(picked) <= this.timeToMinutes(this.store.libraryStartTime)) {
      AppNavBridge.notify('预约时段', '结束时间须晚于开始时间');
      return;
    }
    this.store.libraryEndTime = picked;
    if (this.liveAreas.length > 0) {
      void this.syncLiveSeats();
    }
  }

  private async toggleAreaOverview(): Promise<void> {
    if (this.showAreaOverview) {
      const close = (): void => { this.showAreaOverview = false; };
      if (this.env.isAnimationReduced) { close(); } else {
        this.getUIContext().animateTo({ curve: curves.springMotion(0.38, 0.88) }, close);
      }
      return;
    }
    const open = (): void => { this.showAreaOverview = true; };
    if (this.env.isAnimationReduced) { open(); } else {
      this.getUIContext().animateTo({ curve: curves.springMotion(0.38, 0.88) }, open);
    }
    this.loadingOverview = true;
    try {
      const slotLabel: string = this.store.activeLibrarySlotLabel;
      const out: Array<AreaOverviewItem> = [];
      if (this.liveAreas.length > 0) {
        const results = await Promise.all(
          this.liveAreas.map((area: LiveLibraryAreaRef) =>
            LibraryBookingApiService.loadAreaSeats(this.store.libraryVenueIndex, area, slotLabel, this.store.webVpnEnabled)
          )
        );
        for (let i = 0; i < this.liveAreas.length; i++) {
          const seats: Array<LibrarySeatItem> = results[i].seats;
          const freeCnt: number = seats.filter((s: LibrarySeatItem) => s.status === 'free').length;
          out.push({ areaIndex: i, name: this.liveAreas[i].name, freeCount: freeCnt, totalCount: seats.length });
        }
      } else {
        const names: Array<string> = this.store.currentLibraryAreaNames;
        for (let i = 0; i < names.length; i++) {
          out.push({ areaIndex: i, name: names[i], freeCount: 11, totalCount: 15 });
        }
      }
      this.areaOverviews = out;
    } finally {
      this.loadingOverview = false;
    }
  }

  @Builder
  private libraryGuideSheetBuilder() {
    LibraryGuideSheet({
      accentHex: this.store.activeAccentHex,
      immersiveEnabled: this.store.immersiveEnabled,
      isDark: this.env.isDarkMode,
      bottomInsetVp: this.env.bottomInsetVp
    })
  }

  private async syncLiveVenue(showToast: boolean): Promise<void> {
    if (this.isSyncing) {
      return;
    }
    this.isSyncing = true;
    this.isRefreshing = true;
    try {
      const slotLabel: string = this.store.activeLibrarySlotLabel;
      const areaRes = await LibraryBookingApiService.loadVenueAreasAndBookings(
        this.store.libraryVenueIndex,
        slotLabel,
        this.store.webVpnEnabled
      );
      if (areaRes.ok && areaRes.areas.length > 0) {
        this.liveAreas = areaRes.areas;
        const nextAreas: Array<Array<string>> = [...this.store.libraryAreas];
        nextAreas[this.store.libraryVenueIndex] = areaRes.areas.map((a: LiveLibraryAreaRef) => a.name);
        this.store.libraryAreas = nextAreas;
        if (this.store.libraryAreaIndex >= areaRes.areas.length) {
          this.store.libraryAreaIndex = 0;
        }
        if (areaRes.bookings.length > 0) {
          this.store.libraryBookings = areaRes.bookings;
        }
        await this.syncLiveSeats();
      } else {
        this.liveAreas = [];
        this.store.liveLibraryLoaded = false;
      }
      if (showToast) {
        AppNavBridge.notify(AppPrefsService.str($r('app.string.nav_library_booking')), areaRes.message);
      }
    } finally {
      this.isSyncing = false;
      this.isRefreshing = false;
    }
  }

  private async syncLiveSeats(): Promise<void> {
    const area: LiveLibraryAreaRef | undefined = this.liveAreas[this.store.libraryAreaIndex];
    LibraryBookingApiService.activeLiveArea = area;
    if (area === undefined) {
      return;
    }
    const seatRes = await LibraryBookingApiService.loadAreaSeats(
      this.store.libraryVenueIndex,
      area,
      this.store.activeLibrarySlotLabel,
      this.store.webVpnEnabled
    );
    if (seatRes.ok && seatRes.seats.length > 0) {
      this.store.liveLibrarySeats = seatRes.seats;
      this.store.liveLibraryLoaded = true;
      this.store.dataRevision++;
    }
  }

  private handleSeatClick(seat: LibrarySeatItem): void {
    if (seat.status === 'booked') {
      this.onOpenMyBookings();
      return;
    }
    if (seat.status !== 'free') {
      return;
    }
    const liveArea: LiveLibraryAreaRef | undefined = this.liveAreas[this.store.libraryAreaIndex];
    LibraryBookingApiService.activeLiveArea = liveArea;
    this.onSelectSeat(seat.seatNo);
  }

  private seatStatusText(status: string): ResourceStr {
    if (status === 'booked') {
      return $r('app.string.lib_status_my_booked');
    }
    if (status === 'busy') {
      return $r('app.string.lib_status_in_use');
    }
    if (status === 'disabled') {
      return $r('app.string.lib_status_maint');
    }
    return $r('app.string.lib_status_avail');
  }

  private seatBgColor(status: string): ResourceColor {
    if (status === 'booked') {
      return this.store.activeAccentHex;
    }
    if (status === 'free') {
      return $r('app.color.card_bg');
    }
    return $r('app.color.surface_subtle');
  }

  build() {
    HdsNavDestination() {
      Refresh({ refreshing: this.isRefreshing!! }) {
        Scroll(this.scroller) {
          Column({ space: 14 }) {
            // 场馆、区域 + 自由日期/起止时间段选择（全部使用项目 ImmersiveSelect）
            Column({ space: 10 }) {
              Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
                ImmersiveSelect({
                  options: this.store.libraryVenues,
                  selectedIndex: this.store.libraryVenueIndex,
                  accentHex: this.store.activeAccentHex,
                  immersiveEnabled: this.store.immersiveEnabled,
                  isDark: this.env.isDarkMode,
                  compact: true,
                  onSelectIndex: (idx: number) => {
                    this.store.libraryVenueIndex = idx;
                    this.store.libraryAreaIndex = 0;
                    this.store.liveLibraryLoaded = false;
                    this.showAreaOverview = false;
                    if (this.store.isLoggedIn) {
                      void this.syncLiveVenue(true);
                    }
                  }
                })

                ImmersiveSelect({
                  options: this.store.currentLibraryAreaNames,
                  selectedIndex: Math.min(this.store.libraryAreaIndex, this.store.currentLibraryAreaNames.length - 1),
                  accentHex: this.store.activeAccentHex,
                  immersiveEnabled: this.store.immersiveEnabled,
                  isDark: this.env.isDarkMode,
                  compact: true,
                  onSelectIndex: (idx: number) => {
                    this.store.libraryAreaIndex = idx;
                    if (this.liveAreas.length > 0) {
                      void this.syncLiveSeats();
                    }
                  }
                })

                ImmersiveSelect({
                  options: LIB_DAY_OPTIONS,
                  selectedIndex: this.store.libraryDayOffset === 1 ? 1 : 0,
                  accentHex: this.store.activeAccentHex,
                  immersiveEnabled: this.store.immersiveEnabled,
                  isDark: this.env.isDarkMode,
                  compact: true,
                  onSelectIndex: (idx: number) => {
                    this.store.libraryDayOffset = idx;
                    if (this.store.isLoggedIn) {
                      void this.syncLiveVenue(false);
                    }
                  }
                })

                ImmersiveSelect({
                  options: LIB_START_TIMES,
                  selectedIndex: this.startTimeIndex(),
                  labelPrefix: '始',
                  accentHex: this.store.activeAccentHex,
                  immersiveEnabled: this.store.immersiveEnabled,
                  isDark: this.env.isDarkMode,
                  compact: true,
                  onSelectIndex: (idx: number) => this.handleStartTimeSelected(idx)
                })

                ImmersiveSelect({
                  options: LIB_END_TIMES,
                  selectedIndex: this.endTimeIndex(),
                  labelPrefix: '终',
                  accentHex: this.store.activeAccentHex,
                  immersiveEnabled: this.store.immersiveEnabled,
                  isDark: this.env.isDarkMode,
                  compact: true,
                  onSelectIndex: (idx: number) => this.handleEndTimeSelected(idx)
                })
              }
              .width('100%')
              .clip(false)

              Row({ space: 8 }) {
                Text(`当前时段：${this.store.activeLibrarySlotLabel}`)
                  .fontSize(12)
                  .fontColor($r('app.color.text_secondary'))
                  .layoutWeight(1)
                Text(this.showAreaOverview ? '收起余座总览' : '全馆余座总览')
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.store.activeAccentHex)
                  .onClick(() => {
                    void this.toggleAreaOverview();
                  })
              }
              .width('100%')
            }
            .width('100%')
            .padding(14)
            .borderRadius($r('app.float.radius_card'))
            .backgroundColor($r('app.color.card_bg'))
            .shadow(CARD_SHADOW)
            .clip(false)

            if (this.showAreaOverview) {
              LibraryAreaOverviewCard({
                venueName: this.store.libraryVenues[this.store.libraryVenueIndex] ?? '',
                selectedAreaIndex: this.store.libraryAreaIndex,
                loading: this.loadingOverview,
                items: this.areaOverviews,
                accentHex: this.store.activeAccentHex,
                onSelectArea: (areaIndex: number) => {
                  this.store.libraryAreaIndex = areaIndex;
                  if (this.liveAreas.length > 0) {
                    void this.syncLiveSeats();
                  }
                }
              })
                .transition(this.panelTransition)
            }

            ShuYoSectionTitle({
              title: AppPrefsService.str($r('app.string.lib_seat_status_title')),
              actionText: AppPrefsService.str($r('app.string.lib_my_bookings_btn')),
              accentHex: this.store.activeAccentHex,
              onActionClick: () => this.onOpenMyBookings()
            })

            GridRow({ columns: { sm: 3, md: 5, lg: 5 }, gutter: { x: 10, y: 10 } }) {
              ForEach(this.store.getLibrarySeats(), (seat: LibrarySeatItem) => {
                GridCol() {
                  Column({ space: 4 }) {
                    Text($r('app.string.seat_no_fmt', seat.seatNo))
                      .fontSize(16)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(seat.status === 'booked'
                        ? Color.White
                        : (seat.status === 'free' ? $r('app.color.text_primary') : $r('app.color.text_tertiary')))
                    Text(this.seatStatusText(seat.status))
                      .fontSize(11)
                      .fontColor(seat.status === 'booked'
                        ? '#E6FFFFFF'
                        : (seat.status === 'free' ? '#0D9488' : $r('app.color.text_tertiary')))
                  }
                  .width('100%')
                  .padding({ top: 14, bottom: 14 })
                  .borderRadius($r('app.float.radius_item'))
                  .backgroundColor(this.seatBgColor(seat.status))
                  .opacity(seat.status === 'disabled' ? 0.55 : 1)
                  .onClick(() => {
                    this.handleSeatClick(seat);
                  })
                }
              }, (seat: LibrarySeatItem) => `${seat.seatId}-${seat.status}-${this.store.dataRevision}`)
            }
            .width('100%')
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
        void this.syncLiveVenue(true);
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
          mainTitle: $r('app.string.nav_library_booking')
        },
        menu: {
          value: [
            {
              content: {
                icon: $r('sys.symbol.info_circle'),
                label: '规则与分布图',
                action: () => {
                  this.isGuideSheetVisible = true;
                }
              }
            },
            {
              content: {
                icon: $r('sys.symbol.arrow_clockwise'),
                label: $r('app.string.lib_refresh_seats'),
                action: () => {
                  void this.syncLiveVenue(true);
                }
              }
            }
          ]
        }
      }
    })
    .bindToScrollable([this.scroller])
    .bindSheet(
      this.isGuideSheetVisible!!,
      this.libraryGuideSheetBuilder(),
      buildAdaptiveSheetOptions(
        '图书馆预约指南',
        '使用规则、常见问题、座位分布图与馆区地图',
        this.env,
        this.store.immersiveEnabled,
        this.store.activeAccentHex,
        () => {
          this.isGuideSheetVisible = false;
        },
        false
      )
    )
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
