import { AppStorageV2, curves, LengthMetrics } from '@kit.ArkUI';
import { HdsNavDestination, HdsNavDestinationTitleMode } from '@kit.UIDesignKit';
import { AppNavBridge } from '../common/AppNavBridge';
import { MaterialManager } from '../common/MaterialManager';
import { CARD_SHADOW } from '../common/ShuYoTheme';
import { WINDOW_ENV_KEY, WindowEnvState } from '../common/WindowEnvState';
import { HdsServiceListCard } from '../components/HdsCardComponents';
import { ImmersiveSelect } from '../components/ImmersiveSelect';
import { SHUYO_STORE_KEY, ShuYoStore } from '../data/ShuYoDemoStore';
import { AnnouncementItem, AnnouncementSourceItem } from '../model/ShuYoModels';
import { AppPrefsService } from '../services/AppPrefsService';
import { CampusOpenDataSync } from '../services/CampusOpenDataSync';

@Builder
export function AnnouncementsDestinationBuilder() {
  AnnouncementsDestination({
    store: AppStorageV2.connect(ShuYoStore, SHUYO_STORE_KEY, () => new ShuYoStore()) as ShuYoStore,
    env: AppStorageV2.connect(WindowEnvState, WINDOW_ENV_KEY, () => new WindowEnvState()) as WindowEnvState,
    onOpenDetail: (item: AnnouncementItem) => AppNavBridge.openAnnouncementDetail(item),
    onOpenSources: () => AppNavBridge.openAnnouncementSources()
  })
}

@ComponentV2
export struct AnnouncementsDestination {
  @Param @Require store: ShuYoStore;
  @Param @Require env: WindowEnvState;
  @Event onOpenDetail: (item: AnnouncementItem) => void = () => {};
  @Event onOpenSources: () => void = () => {};

  private readonly listScroller: Scroller = new Scroller();
  private navPathStack: NavPathStack | undefined = undefined;
  private filterDebounceTimer: number = -1;
  private refreshSeq: number = 0;

  @Local selectedFilterIndex: number = 0;
  @Local searchKeyword: string = '';
  @Local readIds: Array<string> = [];
  @Local visibleItems: Array<AnnouncementItem> = [];
  @Local isRefreshing: boolean = false;
  @Local isSourceFetching: boolean = false;

  aboutToAppear(): void {
    this.refreshReadIds();
    this.syncAnnouncementList();
    if (!this.store.liveAnnouncementsLoaded && !this.store.isLoadingAnnouncements) {
      void this.triggerRefresh(false, false);
    }
  }

  aboutToDisappear(): void {
    if (this.filterDebounceTimer !== -1) {
      clearTimeout(this.filterDebounceTimer);
      this.filterDebounceTimer = -1;
    }
  }

  @Monitor('store.dataRevision')
  onStoreRevisionChange(): void {
    this.refreshReadIds();
    this.syncAnnouncementList();
  }

  private refreshReadIds(): void {
    this.readIds = [...AppPrefsService.getReadAnnouncementIds(this.getUIContext().getHostContext())];
  }

  private isRead(id: string): boolean {
    return this.readIds.indexOf(id) >= 0;
  }

  private filterLabels(): Array<string> {
    const arr: Array<string> = [
      AppPrefsService.str($r('app.string.ann_my_followed')),
      AppPrefsService.str($r('app.string.ann_all_sources'))
    ];
    for (let i = 0; i < this.store.announcementSources.length; i++) {
      arr.push(this.store.announcementSources[i].name);
    }
    return arr;
  }

  private computeVisible(): Array<AnnouncementItem> {
    let base: Array<AnnouncementItem> = this.store.announcements;
    if (this.selectedFilterIndex === 0) {
      const followedSet: Set<string> = new Set<string>(
        this.store.announcementSources
          .filter((s: AnnouncementSourceItem) => s.followed)
          .map((s: AnnouncementSourceItem) => s.id)
      );
      base = base.filter((a: AnnouncementItem) => followedSet.has(a.sourceId));
    } else if (this.selectedFilterIndex >= 2) {
      const src: AnnouncementSourceItem | undefined = this.store.announcementSources[this.selectedFilterIndex - 2];
      if (src !== undefined) {
        base = base.filter((a: AnnouncementItem) => a.sourceId === src.id);
      }
    }
    const kw: string = this.searchKeyword.trim().toLowerCase();
    if (kw.length > 0) {
      base = base.filter((a: AnnouncementItem) =>
        a.title.toLowerCase().indexOf(kw) >= 0 ||
        a.sourceName.toLowerCase().indexOf(kw) >= 0 ||
        a.department.toLowerCase().indexOf(kw) >= 0
      );
    }
    return base;
  }

  private syncAnnouncementList(): void {
    const next: Array<AnnouncementItem> = this.computeVisible();
    if (this.env.isAnimationReduced) {
      this.visibleItems = next;
      return;
    }
    this.getUIContext().animateTo({ curve: curves.springMotion(0.36, 0.9) }, () => {
      this.visibleItems = next;
    });
  }

  private scheduleSearchFilter(): void {
    if (this.filterDebounceTimer !== -1) {
      clearTimeout(this.filterDebounceTimer);
    }
    this.filterDebounceTimer = setTimeout(() => {
      this.filterDebounceTimer = -1;
      this.syncAnnouncementList();
    }, 160);
  }

  private async handleFilterChange(idx: number): Promise<void> {
    this.selectedFilterIndex = idx;
    this.syncAnnouncementList();

    // 按需补拉未缓存来源（选「全部来源」或具体未关注学院时立即在线拉取）
    if (idx === 1) {
      const existingSources: Set<string> = new Set<string>(
        this.store.announcements.map((a: AnnouncementItem) => a.sourceId)
      );
      const missingIds: Array<string> = this.store.announcementSources
        .map((s: AnnouncementSourceItem) => s.id)
        .filter((id: string) => !existingSources.has(id));
      if (missingIds.length > 0) {
        this.isSourceFetching = true;
        try {
          await CampusOpenDataSync.syncAnnouncements(this.store, missingIds, false);
          this.refreshReadIds();
          this.syncAnnouncementList();
        } finally {
          this.isSourceFetching = false;
        }
      }
      return;
    }
    if (idx >= 2) {
      const src: AnnouncementSourceItem | undefined = this.store.announcementSources[idx - 2];
      if (src !== undefined) {
        const hasLoaded: boolean = this.store.announcements.some((a: AnnouncementItem) => a.sourceId === src.id);
        if (!hasLoaded) {
          this.isSourceFetching = true;
          try {
            await CampusOpenDataSync.syncSingleAnnouncementSource(this.store, src.id, false);
            this.refreshReadIds();
            this.syncAnnouncementList();
          } finally {
            this.isSourceFetching = false;
          }
        }
      }
    }
  }

  private async triggerRefresh(forceRefresh: boolean, showToast: boolean): Promise<void> {
    const seq: number = ++this.refreshSeq;
    this.isRefreshing = true;
    try {
      let cnt: number = 0;
      if (this.selectedFilterIndex === 1) {
        const allIds: Array<string> = this.store.announcementSources.map((s: AnnouncementSourceItem) => s.id);
        cnt = await CampusOpenDataSync.syncAnnouncements(this.store, allIds, forceRefresh);
      } else if (this.selectedFilterIndex >= 2) {
        const src: AnnouncementSourceItem | undefined = this.store.announcementSources[this.selectedFilterIndex - 2];
        if (src !== undefined) {
          cnt = await CampusOpenDataSync.syncSingleAnnouncementSource(this.store, src.id, forceRefresh);
        } else {
          cnt = await CampusOpenDataSync.syncAnnouncements(this.store, [], forceRefresh);
        }
      } else {
        cnt = await CampusOpenDataSync.syncAnnouncements(this.store, [], forceRefresh);
      }
      if (seq !== this.refreshSeq) {
        return;
      }
      this.refreshReadIds();
      this.syncAnnouncementList();
      if (cnt > 0) {
        this.listScroller.scrollEdge(Edge.Top);
      }
      if (showToast) {
        AppNavBridge.notify(
          AppPrefsService.str($r('app.string.nav_announcements')),
          cnt > 0
            ? AppPrefsService.fmt($r('app.string.ann_fetched_fmt'), cnt)
            : AppPrefsService.str($r('app.string.ann_showing_cache'))
        );
      }
    } finally {
      if (seq === this.refreshSeq) {
        this.isRefreshing = false;
      }
    }
  }

  build() {
    HdsNavDestination() {
      Refresh({ refreshing: this.isRefreshing!! }) {
        List({ space: 10, scroller: this.listScroller }) {
          ListItem() {
            Column({ space: 10 }) {
              Search({ value: this.searchKeyword, placeholder: '搜索公告标题或部门…' })
                .height(40)
                .backgroundColor($r('app.color.card_bg'))
                .borderRadius($r('app.float.radius_pill'))
                .shadow(CARD_SHADOW)
                .onChange((val: string) => {
                  this.searchKeyword = val;
                  this.scheduleSearchFilter();
                })
                .onSubmit((val: string) => {
                  this.searchKeyword = val;
                  this.syncAnnouncementList();
                })

              Row({ space: 8 }) {
                ImmersiveSelect({
                  options: this.filterLabels(),
                  selectedIndex: this.selectedFilterIndex,
                  accentHex: this.store.activeAccentHex,
                  immersiveEnabled: this.store.immersiveEnabled,
                  isDark: this.env.isDarkMode,
                  compact: true,
                  onSelectIndex: (idx: number) => {
                    void this.handleFilterChange(idx);
                  }
                })

                Blank()

                if (this.isSourceFetching || this.isRefreshing) {
                  LoadingProgress().width(18).height(18).color(this.store.activeAccentHex)
                } else {
                  Text(`共 ${this.visibleItems.length} 条`)
                    .fontSize(12)
                    .fontColor($r('app.color.text_secondary'))
                }
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)
              .padding({ top: 2, bottom: 4 })
              .clip(false)
            }
            .width('100%')
            .padding({ left: this.env.horizontalPadding, right: this.env.horizontalPadding, top: 6 })
            .clip(false)
          }
          .clip(false)

          if (this.visibleItems.length === 0) {
            ListItem() {
              Column({ space: 8 }) {
                SymbolGlyph($r('sys.symbol.doc_text'))
                  .fontSize(34)
                  .fontColor([$r('app.color.icon_secondary')])
                Text(this.isSourceFetching || this.isRefreshing ? '正在拉取最新公告…' : '当前筛选下暂无通知公告')
                  .fontSize(13)
                  .fontColor($r('app.color.text_secondary'))
                if (!this.isSourceFetching && !this.isRefreshing) {
                  Text('下拉或点击右上角刷新可重新同步')
                    .fontSize(12)
                    .fontColor($r('app.color.text_tertiary'))
                }
              }
              .width('100%')
              .padding(32)
              .borderRadius($r('app.float.radius_card'))
              .backgroundColor($r('app.color.card_bg'))
              .shadow(CARD_SHADOW)
            }
            .padding({ left: this.env.horizontalPadding, right: this.env.horizontalPadding })
          } else {
            Repeat<AnnouncementItem>(this.visibleItems)
              .each((ri: RepeatItem<AnnouncementItem>) => {
                ListItem() {
                  HdsServiceListCard({
                    primaryText: ri.item.title,
                    secondaryText: `${ri.item.sourceName}${ri.item.dateText.length > 0 ? ' · ' + ri.item.dateText : ''}`,
                    symbolRes: $r('sys.symbol.doc_text_fill'),
                    accentHex: this.isRead(ri.item.id) ? '#9CA3AF' : this.store.activeAccentHex,
                    suffixText: this.isRead(ri.item.id)
                      ? AppPrefsService.str($r('app.string.ann_read'))
                      : AppPrefsService.str($r('app.string.ann_unread')),
                    onCardClick: () => {
                      void AppPrefsService.markAnnouncementRead(
                        this.getUIContext().getHostContext(),
                        this.store,
                        ri.item.id
                      ).then(() => {
                        this.refreshReadIds();
                      });
                      this.onOpenDetail(ri.item);
                    }
                  })
                }
                .padding({ left: this.env.horizontalPadding, right: this.env.horizontalPadding })
              })
              .key((item: AnnouncementItem) => `${item.id}-${this.isRead(item.id) ? 'r' : 'u'}`)
              .virtualScroll({ totalCount: this.visibleItems.length, reusable: true })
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
        void this.triggerRefresh(true, true);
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
          mainTitle: $r('app.string.nav_announcements')
        },
        menu: {
          value: [
            {
              content: {
                icon: $r('sys.symbol.checkmark'),
                label: $r('app.string.ann_mark_all_read'),
                action: () => {
                  void AppPrefsService.markAllAnnouncementsRead(
                    this.getUIContext().getHostContext(),
                    this.store
                  ).then(() => {
                    this.refreshReadIds();
                    this.syncAnnouncementList();
                    AppNavBridge.notify(
                      AppPrefsService.str($r('app.string.nav_announcements')),
                      AppPrefsService.str($r('app.string.ann_marked_all_read_msg'))
                    );
                  });
                }
              }
            },
            {
              content: {
                icon: $r('sys.symbol.arrow_clockwise'),
                label: $r('app.string.ann_refresh_menu'),
                action: () => {
                  void this.triggerRefresh(true, true);
                }
              }
            },
            {
              content: {
                icon: $r('sys.symbol.bell'),
                label: $r('app.string.ann_manage_follow'),
                action: () => this.onOpenSources()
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
