import { LengthMetrics } from '@kit.ArkUI';
import { HdsNavigation, HdsNavigationTitleMode } from '@kit.UIDesignKit';
import { MaterialManager } from '../common/MaterialManager';
import { WindowEnvState } from '../common/WindowEnvState';
import { CampusSkyBanner } from '../components/CampusSkyBanner';
import {
  HdsServiceListCard,
  ShuYoMetricTile,
  ShuYoSectionTitle
} from '../components/HdsCardComponents';
import { ShuYoStore } from '../data/ShuYoDemoStore';
import { AnnouncementItem, HomeModuleItem, SubPageRoute } from '../model/ShuYoModels';
import { AppPrefsService } from '../services/AppPrefsService';

@ComponentV2
export struct HomeTabPage {
  @Param @Require store: ShuYoStore;
  @Param @Require env: WindowEnvState;

  @Event onOpenRoute: (route: SubPageRoute) => void = () => {};
  @Event onSwitchToSchedule: () => void = () => {};
  @Event onOpenCampusCardSheet: () => void = () => {};
  @Event onOpenOtpSheet: () => void = () => {};
  @Event onOpenLoginSheet: () => void = () => {};
  @Event onOpenAnnouncementSheet: (item: AnnouncementItem) => void = () => {};

  private readonly navPathStack: NavPathStack = new NavPathStack();
  private readonly scroller: Scroller = new Scroller();

  private isModuleVisible(id: string): boolean {
    for (let i = 0; i < this.store.homeModules.length; i++) {
      if (this.store.homeModules[i].id === id) {
        return this.store.homeModules[i].visible;
      }
    }
    return true;
  }

  private visibleServiceModules(): Array<HomeModuleItem> {
    return this.store.homeModules.filter((m: HomeModuleItem) =>
      m.visible && m.id !== 'metrics' && m.id !== 'announcements'
    );
  }

  build() {
    HdsNavigation(this.navPathStack) {
      Scroll(this.scroller) {
        Column({ space: 14 }) {
          CampusSkyBanner({
            studentName: this.store.displayName,
            studentId: this.store.studentId,
            campusName: this.store.preferredCampusName,
            campusSystem: this.store.campusSystem,
            nextCourseHint: this.store.nextCourseHint,
            paletteId: this.store.paletteId,
            activeAccentHex: this.store.activeAccentHex,
            skyEnabled: this.store.campusSkyEnabled,
            isDark: this.env.isDarkMode,
            webVpnEnabled: this.store.webVpnEnabled,
            isLoggedIn: this.store.isLoggedIn,
            expandedHeader: this.store.expandedHomeHeader,
            demoBannerVisible: this.store.demoModeEnabled,
            hasSuspendedRealSession: this.store.hasSuspendedRealSession,
            onAccountTap: () => this.onOpenLoginSheet(),
            onScheduleTap: () => this.onSwitchToSchedule(),
            onExitDemo: () => {
              this.store.setIndependentDemoMode(false);
              void AppPrefsService.savePreferences(this.getUIContext().getHostContext(), this.store);
            }
          })

          // 核心指标 GridRow（支持在「设置 → 首页布局」控制显隐）
          if (this.isModuleVisible('metrics')) {
            GridRow({ columns: { sm: 2, md: 2, lg: 4 }, gutter: { x: 12, y: 12 } }) {
              GridCol() {
                ShuYoMetricTile({
                  label: AppPrefsService.str($r('app.string.home_today_courses')),
                  valueText: AppPrefsService.fmt($r('app.string.course_count_fmt'), this.store.todaySessions.length),
                  hintText: AppPrefsService.fmt($r('app.string.week_num_fmt'), this.store.selectedWeek),
                  symbolRes: $r('sys.symbol.calendar_1'),
                  accentHex: this.store.activeAccentHex,
                  onTap: () => this.onSwitchToSchedule()
                })
              }
              GridCol() {
                ShuYoMetricTile({
                  label: AppPrefsService.str($r('app.string.home_campus_card')),
                  valueText: `¥${this.store.campusCardBalance.toFixed(2)}`,
                  hintText: AppPrefsService.fmt($r('app.string.home_card_status_fmt'), this.store.campusCardStatus),
                  symbolRes: $r('sys.symbol.creditcard_fill'),
                  accentHex: this.store.activeAccentHex,
                  onTap: () => this.onOpenCampusCardSheet()
                })
              }
              GridCol() {
                ShuYoMetricTile({
                  label: AppPrefsService.str($r('app.string.classroom_title')),
                  valueText: this.store.liveClassroomLoaded
                    ? AppPrefsService.fmt($r('app.string.home_room_count_fmt'), this.store.filteredClassrooms.length)
                    : '*',
                  hintText: this.store.liveClassroomLoaded ? this.store.preferredCampusName : '点击查询',
                  symbolRes: $r('sys.symbol.building_fill'),
                  accentHex: this.store.activeAccentHex,
                  onTap: () => this.onOpenRoute(SubPageRoute.CLASSROOM)
                })
              }
              GridCol() {
                ShuYoMetricTile({
                  label: AppPrefsService.str($r('app.string.nav_otp_token')),
                  valueText: '******',
                  hintText: '点击获取',
                  symbolRes: $r('sys.symbol.ohos_lock'),
                  accentHex: this.store.activeAccentHex,
                  onTap: () => this.onOpenOtpSheet()
                })
              }
            }
            .width('100%')
          }

          // 校园公告区（不设顶部横幅，紧急通知统一走系统通知）
          if (this.isModuleVisible('announcements') && this.store.latestFollowedAnnouncement !== undefined) {
            ShuYoSectionTitle({
              title: AppPrefsService.str($r('app.string.home_campus_announcements')),
              actionText: AppPrefsService.str($r('app.string.home_all_btn')),
              accentHex: this.store.activeAccentHex,
              onActionClick: () => this.onOpenRoute(SubPageRoute.ANNOUNCEMENTS)
            })

            HdsServiceListCard({
              primaryText: this.store.latestFollowedAnnouncement.title,
              secondaryText: `${this.store.latestFollowedAnnouncement.sourceName}${this.store.latestFollowedAnnouncement.dateText.length > 0 ? ' · ' + this.store.latestFollowedAnnouncement.dateText : ''}`,
              symbolRes: $r('sys.symbol.bell_fill'),
              accentHex: this.store.activeAccentHex,
              badgeCount: this.store.unreadNoticeCount,
              onCardClick: () => {
                const latest: AnnouncementItem | undefined = this.store.latestFollowedAnnouncement;
                if (latest !== undefined) {
                  this.onOpenAnnouncementSheet(latest);
                }
              }
            })
          }

          // 校园服务区（按用户自定义首页布局顺序与显隐渲染）
          if (this.visibleServiceModules().length > 0) {
            ShuYoSectionTitle({
              title: AppPrefsService.str($r('app.string.nav_campus_services')),
              accentHex: this.store.activeAccentHex
            })

            GridRow({ columns: { sm: 1, md: 2, lg: 2 }, gutter: { x: 12, y: 10 } }) {
              ForEach(this.visibleServiceModules(), (mod: HomeModuleItem) => {
                GridCol() {
                  if (mod.id === 'library') {
                    HdsServiceListCard({
                      primaryText: AppPrefsService.str($r('app.string.nav_library_booking')),
                      secondaryText: '',
                      symbolRes: $r('sys.symbol.bookmark_fill'),
                      accentHex: this.store.activeAccentHex,
                      suffixText: AppPrefsService.fmt(
                        $r('app.string.home_booking_count_fmt'),
                        this.store.libraryBookings.filter(b => b.status === AppPrefsService.str($r('app.string.lib_status_booked'))).length
                      ),
                      onCardClick: () => this.onOpenRoute(SubPageRoute.LIBRARY)
                    })
                  } else if (mod.id === 'campus_map') {
                    HdsServiceListCard({
                      primaryText: AppPrefsService.str($r('app.string.nav_campus_map')),
                      secondaryText: '',
                      symbolRes: $r('sys.symbol.map'),
                      accentHex: this.store.activeAccentHex,
                      suffixText: this.store.preferredCampusName,
                      onCardClick: () => this.onOpenRoute(SubPageRoute.CAMPUS_MAP)
                    })
                  } else if (mod.id === 'calendar') {
                    HdsServiceListCard({
                      primaryText: AppPrefsService.str($r('app.string.nav_academic_calendar')),
                      secondaryText: '',
                      symbolRes: $r('sys.symbol.calendar'),
                      accentHex: this.store.activeAccentHex,
                      suffixText: this.store.liveCalendarLoaded
                        ? AppPrefsService.str($r('app.string.home_badge_online'))
                        : AppPrefsService.str($r('app.string.home_badge_calendar')),
                      onCardClick: () => this.onOpenRoute(SubPageRoute.CALENDAR)
                    })
                  } else if (mod.id === 'schedule_share') {
                    HdsServiceListCard({
                      primaryText: AppPrefsService.str($r('app.string.nav_schedule_share')),
                      secondaryText: '',
                      symbolRes: $r('sys.symbol.share'),
                      accentHex: this.store.activeAccentHex,
                      suffixText: AppPrefsService.str($r('app.string.home_badge_share')),
                      onCardClick: () => this.onOpenRoute(SubPageRoute.SCHEDULE_SHARE)
                    })
                  } else if (mod.id === 'shuyo_content') {
                    HdsServiceListCard({
                      primaryText: AppPrefsService.str($r('app.string.nav_tips_and_notices')),
                      secondaryText: '',
                      symbolRes: $r('sys.symbol.info_circle'),
                      accentHex: this.store.activeAccentHex,
                      suffixText: AppPrefsService.str($r('app.string.home_badge_guide')),
                      onCardClick: () => this.onOpenRoute(SubPageRoute.SHUYO_CONTENT)
                    })
                  }
                }
              }, (mod: HomeModuleItem) => `${mod.id}-${mod.visible ? 1 : 0}`)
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
          mainTitle: $r('app.string.app_short_name')
        },
        menu: {
          value: [
            {
              content: {
                icon: $r('sys.symbol.bell'),
                label: $r('app.string.nav_tips_and_notices'),
                action: () => this.onOpenRoute(SubPageRoute.SHUYO_CONTENT)
              }
            },
            {
              content: {
                icon: this.store.isLoggedIn
                  ? $r('sys.symbol.person_crop_circle_fill_1')
                  : $r('sys.symbol.person'),
                label: this.store.isLoggedIn ? $r('app.string.home_account_btn') : $r('app.string.home_login_btn'),
                action: () => this.onOpenLoginSheet()
              }
            },
            {
              content: {
                icon: $r('sys.symbol.gearshape'),
                label: $r('app.string.nav_settings'),
                action: () => this.onOpenRoute(SubPageRoute.SETTINGS)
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
