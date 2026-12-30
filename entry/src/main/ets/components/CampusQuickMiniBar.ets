import { MaterialManager } from '../common/MaterialManager';
import { SubPageRoute } from '../model/ShuYoModels';

/**
 * 底部悬浮 HdsTabs 右侧 MiniBar 图标按钮组件（严格对齐 AIO ModuleSwitchMiniBar 配置）：
 * - 56x56 圆形图标胶囊（48x48 Button + 40x40 圆形前景图标，四周 4vp margin）
 * - 点击弹出沉浸光感 Menu 快速跳转校园服务或外观取色
 */
@ComponentV2
export struct CampusQuickMiniBar {
  @Param @Require accentHex: string;
  @Param @Require immersiveEnabled: boolean;
  @Event onOpenRoute: (route: SubPageRoute) => void = () => {};
  @Event onOpenCampusCard: () => void = () => {};
  @Event onOpenOtp: () => void = () => {};

  @Builder
  private menuItemRow(label: ResourceStr) {
    Row({ space: 6 }) {
      Text(label)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('sys.color.font_primary'))
        .maxLines(1)
    }
    .height(44)
    .padding({ left: 12, right: 12 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private quickServiceMenuBuilder() {
    Menu() {
      MenuItem(this.menuItemRow($r('app.string.nav_classroom_query')))
        .backgroundColor(Color.Transparent)
        .onClick(() => this.onOpenRoute(SubPageRoute.CLASSROOM))
      MenuItem(this.menuItemRow($r('app.string.nav_library_booking')))
        .backgroundColor(Color.Transparent)
        .onClick(() => this.onOpenRoute(SubPageRoute.LIBRARY))
      MenuItem(this.menuItemRow($r('app.string.nav_campus_card_bills')))
        .backgroundColor(Color.Transparent)
        .onClick(() => this.onOpenCampusCard())
      MenuItem(this.menuItemRow($r('app.string.nav_otp_token')))
        .backgroundColor(Color.Transparent)
        .onClick(() => this.onOpenOtp())
      MenuItem(this.menuItemRow($r('app.string.nav_settings')))
        .backgroundColor(Color.Transparent)
        .onClick(() => this.onOpenRoute(SubPageRoute.SETTINGS))
    }
    .backgroundColor(Color.Transparent)
    .radius(16)
  }

  build() {
    Row() {
      Button({ type: ButtonType.Circle, stateEffect: true }) {
        Column() {
          Image($r('app.media.foreground'))
            .width(40)
            .height(40)
            .borderRadius(40)
        }
        .width(48)
        .height(48)
        .justifyContent(FlexAlign.Center)
      }
      .width(48)
      .height(48)
      .padding(0)
      .backgroundColor(Color.Transparent)
      .margin({ left: 4, right: 4, top: 4, bottom: 4 })
      .bindMenu(
        this.quickServiceMenuBuilder(),
        MaterialManager.menuOptions(this.immersiveEnabled, this.accentHex)
      )
    }
  }
}
