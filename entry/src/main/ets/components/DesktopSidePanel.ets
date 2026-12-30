import { SymbolGlyphModifier } from '@kit.ArkUI';
import {
  HdsSideMenu,
  HdsSideMenuMainItem,
  HdsSideMenuSubItem
} from '@kit.UIDesignKit';
import { MaterialManager } from '../common/MaterialManager';
import { AppPrefsService } from '../services/AppPrefsService';
import { WindowEnvState } from '../common/WindowEnvState';
import { ShuYoStore } from '../data/ShuYoDemoStore';
import { CampusSystemMode, SubPageRoute } from '../model/ShuYoModels';

/**
 * PC / 2in1 宽屏侧边导航面板（组合 HdsSideMenu + 顶部固定点光源品牌区）。
 */
@ComponentV2
export struct DesktopSidePanel {
  @Param @Require store: ShuYoStore;
  @Param @Require env: WindowEnvState;
  @Param @Require selectedMenuIndex: number;
  @Event onSelectTab: (tabIndex: number) => void = () => {};
  @Event onOpenRoute: (route: SubPageRoute) => void = () => {};
  @Event onOpenOtp: () => void = () => {};

  private buildMenuItems(): Array<HdsSideMenuMainItem> {
    const accent: string = this.store.activeAccentHex;
    const isUndergrad: boolean = this.store.campusSystem === CampusSystemMode.UNDERGRADUATE;
    const items: Array<HdsSideMenuMainItem> = [
      new HdsSideMenuMainItem({
        itemId: 'menu_home',
        label: AppPrefsService.str($r('app.string.nav_home_board')),
        symbol: new SymbolGlyphModifier($r('sys.symbol.house_fill')).fontColor([accent]),
        action: () => this.onSelectTab(0)
      })
    ];

    if (isUndergrad) {
      items.push(
        new HdsSideMenuMainItem({
          itemId: 'menu_rate',
          label: AppPrefsService.str($r('app.string.nav_rate_square')),
          symbol: new SymbolGlyphModifier($r('sys.symbol.star')).fontColor([accent]),
          action: () => this.onSelectTab(1)
        }),
        new HdsSideMenuMainItem({
          itemId: 'menu_reminder',
          label: AppPrefsService.str($r('app.string.nav_reminder_center')),
          symbol: new SymbolGlyphModifier($r('sys.symbol.bell_fill')).fontColor([accent]),
          badge: this.store.unreadNoticeCount > 0 ? { count: this.store.unreadNoticeCount } : undefined,
          action: () => this.onSelectTab(2)
        }),
        new HdsSideMenuMainItem({
          itemId: 'menu_progress',
          label: AppPrefsService.str($r('app.string.nav_academic_progress')),
          symbol: new SymbolGlyphModifier($r('sys.symbol.graduationcap_fill')).fontColor([accent]),
          action: () => this.onSelectTab(3)
        })
      );
    } else {
      items.push(
        new HdsSideMenuMainItem({
          itemId: 'menu_reminder',
          label: AppPrefsService.str($r('app.string.nav_reminder_center')),
          symbol: new SymbolGlyphModifier($r('sys.symbol.bell_fill')).fontColor([accent]),
          badge: this.store.unreadNoticeCount > 0 ? { count: this.store.unreadNoticeCount } : undefined,
          action: () => this.onSelectTab(1)
        })
      );
    }

    items.push(
      new HdsSideMenuMainItem({
        itemId: 'menu_schedule',
        label: AppPrefsService.str($r('app.string.nav_course_schedule')),
        symbol: new SymbolGlyphModifier($r('sys.symbol.calendar_1')).fontColor([accent]),
        action: () => this.onSelectTab(isUndergrad ? 4 : 2)
      }),
      new HdsSideMenuMainItem({
        itemId: 'menu_campus_services',
        label: AppPrefsService.str($r('app.string.nav_campus_services')),
        symbol: new SymbolGlyphModifier($r('sys.symbol.square_grid_2x2')).fontColor([accent]),
        badge: this.store.unreadNoticeCount > 0 ? { count: this.store.unreadNoticeCount } : undefined,
        hdsSideMenuSubItem: [
          new HdsSideMenuSubItem({
            itemId: 'sub_classroom',
            label: AppPrefsService.str($r('app.string.nav_classroom_query')),
            action: () => this.onOpenRoute(SubPageRoute.CLASSROOM)
          }),
          new HdsSideMenuSubItem({
            itemId: 'sub_library',
            label: AppPrefsService.str($r('app.string.nav_library_booking')),
            action: () => this.onOpenRoute(SubPageRoute.LIBRARY)
          }),
          new HdsSideMenuSubItem({
            itemId: 'sub_announcements',
            label: AppPrefsService.str($r('app.string.nav_announcements')),
            badge: this.store.unreadNoticeCount > 0 ? { count: this.store.unreadNoticeCount } : undefined,
            action: () => this.onOpenRoute(SubPageRoute.ANNOUNCEMENTS)
          }),
          new HdsSideMenuSubItem({
            itemId: 'sub_map',
            label: AppPrefsService.str($r('app.string.nav_campus_map')),
            action: () => this.onOpenRoute(SubPageRoute.CAMPUS_MAP)
          }),
          new HdsSideMenuSubItem({
            itemId: 'sub_calendar',
            label: AppPrefsService.str($r('app.string.nav_academic_calendar')),
            action: () => this.onOpenRoute(SubPageRoute.CALENDAR)
          }),
          new HdsSideMenuSubItem({
            itemId: 'sub_share',
            label: AppPrefsService.str($r('app.string.nav_schedule_share')),
            action: () => this.onOpenRoute(SubPageRoute.SCHEDULE_SHARE)
          }),
          new HdsSideMenuSubItem({
            itemId: 'sub_guide',
            label: AppPrefsService.str($r('app.string.nav_tips_and_notices')),
            action: () => this.onOpenRoute(SubPageRoute.SHUYO_CONTENT)
          })
        ]
      })
    );
    return items;
  }

  build() {
    Column({ space: 12 }) {
      // 固定非滚动品牌区：启用 HDS 点光源（徽标发射光源照亮相邻快捷操作按钮）
      Column({ space: 10 }) {
        Row({ space: 10 }) {
          Stack() {
            SymbolGlyph($r('sys.symbol.graduationcap_fill'))
              .fontSize(22)
              .fontColor([Color.White])
          }
          .width(40)
          .height(40)
          .borderRadius(14)
          .backgroundColor(this.store.activeAccentHex)
          .visualEffect(
            MaterialManager.pointLightSourceEffect(
              this.store.pointLightEnabled,
              this.store.pointLightBright,
              this.store.activeAccentHex
            )
          )

          Column({ space: 2 }) {
            Text($r('app.string.app_short_name'))
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_primary'))
            Text(`${this.store.studentName} · ${this.store.preferredCampusName}`)
              .fontSize(11)
              .fontColor($r('app.color.text_secondary'))
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
        }
        .width('100%')

        Row({ space: 8 }) {
          Row({ space: 5 }) {
            SymbolGlyph($r('sys.symbol.ohos_lock'))
              .fontSize(14)
              .fontColor([this.store.activeAccentHex])
            Text($r('app.string.nav_otp_token'))
              .fontSize(12)
              .fontColor($r('app.color.text_primary'))
          }
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
          .padding({ top: 7, bottom: 7 })
          .borderRadius(12)
          .backgroundColor($r('app.color.card_bg'))
          .visualEffect(MaterialManager.pointLightReceiverEffect(this.store.pointLightEnabled))
          .onClick(() => this.onOpenOtp())

          Row({ space: 5 }) {
            SymbolGlyph($r('sys.symbol.gearshape'))
              .fontSize(14)
              .fontColor([this.store.activeAccentHex])
            Text($r('app.string.nav_settings'))
              .fontSize(12)
              .fontColor($r('app.color.text_primary'))
          }
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
          .padding({ top: 7, bottom: 7 })
          .borderRadius(12)
          .backgroundColor($r('app.color.card_bg'))
          .visualEffect(MaterialManager.pointLightReceiverEffect(this.store.pointLightEnabled))
          .onClick(() => this.onOpenRoute(SubPageRoute.SETTINGS))
        }
        .width('100%')
      }
      .width('100%')
      .padding({ top: this.env.topInsetVp + 14, left: 14, right: 14, bottom: 8 })

      // HdsSideMenu 主导航菜单
      Column() {
        HdsSideMenu({
          items: this.buildMenuItems(),
          selectedIndex: this.selectedMenuIndex
        })
      }
      .layoutWeight(1)
      .width('100%')

      // 底部通道状态指示
      Row({ space: 8 }) {
        SymbolGlyph($r('sys.symbol.wifi'))
          .fontSize(14)
          .fontColor([this.store.webVpnEnabled ? '#0D9488' : $r('app.color.icon_secondary')])
        Text(this.store.webVpnEnabled ? $r('app.string.webvpn_auto_fallback') : $r('app.string.campus_direct_connect'))
          .fontSize(11)
          .fontColor($r('app.color.text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 10, bottom: Math.max(16, this.env.bottomInsetVp + 10) })
    }
    .width('100%')
    .height('100%')
  }
}
