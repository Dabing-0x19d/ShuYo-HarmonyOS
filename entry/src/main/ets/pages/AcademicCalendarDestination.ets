import { common } from '@kit.AbilityKit';
import { AppStorageV2, LengthMetrics } from '@kit.ArkUI';
import { HdsNavDestination, HdsNavDestinationTitleMode } from '@kit.UIDesignKit';
import { AppNavBridge } from '../common/AppNavBridge';
import { MaterialManager } from '../common/MaterialManager';
import { CARD_SHADOW } from '../common/ShuYoTheme';
import { WINDOW_ENV_KEY, WindowEnvState } from '../common/WindowEnvState';
import { HdsServiceListCard, ShuYoSectionTitle } from '../components/HdsCardComponents';
import { ImmersiveSelect } from '../components/ImmersiveSelect';
import { SHUYO_STORE_KEY, ShuYoStore } from '../data/ShuYoDemoStore';
import { CalendarArchiveEntry } from '../services/CalendarApiService';
import { AppPrefsService } from '../services/AppPrefsService';
import { CampusOpenDataSync } from '../services/CampusOpenDataSync';

@Builder
export function AcademicCalendarDestinationBuilder() {
  AcademicCalendarDestination({
    store: AppStorageV2.connect(ShuYoStore, SHUYO_STORE_KEY, () => new ShuYoStore()) as ShuYoStore,
    env: AppStorageV2.connect(WindowEnvState, WINDOW_ENV_KEY, () => new WindowEnvState()) as WindowEnvState,
    onNotify: (t: string, m: string) => AppNavBridge.notify(t, m)
  })
}

/**
 * 独立教学校历页（对应 ShuYo GitHub academic_calendar_page）：
 * - 自动同步上海大学本科生院官网（bksy.shu.edu.cn）实时校历图
 * - 展示当前学年关键教学周节点
 */
@ComponentV2
export struct AcademicCalendarDestination {
  @Param @Require store: ShuYoStore;
  @Param @Require env: WindowEnvState;
  @Event onNotify: (title: string, msg: string) => void = () => {};

  private readonly scroller: Scroller = new Scroller();
  private navPathStack: NavPathStack | undefined = undefined;
  @Local archiveEntries: Array<CalendarArchiveEntry> = [{ title: AppPrefsService.str($r('app.string.calendar_this_year')), url: '' }];
  @Local selectedArchiveIdx: number = 0;

  aboutToAppear(): void {
    if (!this.store.liveCalendarLoaded && !this.store.isLoadingCalendar) {
      void CampusOpenDataSync.syncCalendar(this.store);
    }
    void CampusOpenDataSync.fetchCalendarArchives().then((list: Array<CalendarArchiveEntry>) => {
      if (list.length > 0) {
        this.archiveEntries = list;
      }
    });
  }

  private refreshCalendar(): void {
    const chosen: CalendarArchiveEntry | undefined = this.archiveEntries[this.selectedArchiveIdx];
    void CampusOpenDataSync.syncCalendar(this.store, chosen?.url, chosen?.title).then((ok: boolean) => {
      this.onNotify(
        AppPrefsService.str($r('app.string.calendar_undergrad_title')),
        ok
          ? AppPrefsService.fmt($r('app.string.calendar_synced_fmt'), this.store.liveCalendarTitle)
          : AppPrefsService.str($r('app.string.calendar_fallback_local'))
      );
    });
  }

  build() {
    HdsNavDestination() {
      Scroll(this.scroller) {
        Column({ space: 14 }) {
          if (this.archiveEntries.length > 1) {
            Row({ space: 10 }) {
              Text($r('app.string.calendar_archive_title'))
                .fontSize(13)
                .fontColor($r('app.color.text_secondary'))
                .layoutWeight(1)
              ImmersiveSelect({
                options: this.archiveEntries.map((e: CalendarArchiveEntry) => e.title),
                selectedIndex: this.selectedArchiveIdx,
                accentHex: this.store.activeAccentHex,
                immersiveEnabled: this.store.immersiveEnabled,
                isDark: this.env.isDarkMode,
                compact: true,
                onSelectIndex: (idx: number) => {
                  this.selectedArchiveIdx = idx;
                  this.refreshCalendar();
                }
              })
            }
            .width('100%')
            .padding({ left: 14, right: 14, top: 8, bottom: 8 })
            .borderRadius($r('app.float.radius_card'))
            .backgroundColor($r('app.color.card_bg'))
            .shadow(CARD_SHADOW)
            .clip(false)
          }

          ShuYoSectionTitle({
            title: this.store.liveCalendarTitle,
            actionText: this.store.liveCalendarLoaded
              ? AppPrefsService.str($r('app.string.calendar_online_badge'))
              : AppPrefsService.str($r('app.string.calendar_sync_btn')),
            accentHex: this.store.activeAccentHex,
            onActionClick: () => this.refreshCalendar()
          })

          if (this.store.liveCalendarImages.length > 0) {
            Column({ space: 10 }) {
              ForEach(this.store.liveCalendarImages, (imgUrl: string) => {
                Image(imgUrl)
                  .width('100%')
                  .objectFit(ImageFit.Contain)
                  .borderRadius($r('app.float.radius_item'))
              }, (imgUrl: string) => imgUrl)
            }
            .width('100%')
            .padding(12)
            .borderRadius($r('app.float.radius_card'))
            .backgroundColor($r('app.color.card_bg'))
            .shadow(CARD_SHADOW)
          }

          if (this.store.liveCalendarPdfUrl.length > 0) {
            HdsServiceListCard({
              primaryText: '打开原版 PDF 校历',
              secondaryText: this.store.liveCalendarPdfUrl,
              symbolRes: $r('sys.symbol.doc_text_fill'),
              accentHex: this.store.activeAccentHex,
              suffixText: '查看',
              onCardClick: () => {
                const uiCtx: common.UIAbilityContext | undefined =
                  this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
                if (uiCtx !== undefined) {
                  uiCtx.openLink(this.store.liveCalendarPdfUrl, { appLinkingOnly: false }).catch(() => {
                    this.onNotify('教学校历', '无法拉起外部浏览器查看 PDF');
                  });
                }
              }
            })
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
          mainTitle: $r('app.string.nav_academic_calendar')
        },
        menu: {
          value: [
            {
              content: {
                icon: $r('sys.symbol.arrow_clockwise'),
                label: $r('app.string.calendar_refresh_menu'),
                action: () => this.refreshCalendar()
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
