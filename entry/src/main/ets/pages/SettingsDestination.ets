import { AppStorageV2, LengthMetrics } from '@kit.ArkUI';
import { HdsNavDestination, HdsNavDestinationTitleMode } from '@kit.UIDesignKit';
import { AppNavBridge } from '../common/AppNavBridge';
import { MaterialManager } from '../common/MaterialManager';
import { CARD_SHADOW } from '../common/ShuYoTheme';
import { WINDOW_ENV_KEY, WindowEnvState } from '../common/WindowEnvState';
import { HdsServiceListCard, HdsSwitchListCard, ShuYoSectionTitle } from '../components/HdsCardComponents';
import { HomeStyleSelector } from '../components/HomeStyleSelector';
import { ImmersiveSelect } from '../components/ImmersiveSelect';
import { SettingsAboutSection } from '../components/SettingsAboutSection';
import { SettingsHomeLayoutSheet } from '../components/SettingsHomeLayoutSheet';
import { SettingsIdentityCard } from '../components/SettingsIdentityCard';
import { ThemeColorStudio } from '../components/ThemeColorStudio';
import { SHUYO_STORE_KEY, ShuYoStore } from '../data/ShuYoDemoStore';
import { CampusSystemMode, HomeModuleItem } from '../model/ShuYoModels';
import { AppPrefsService } from '../services/AppPrefsService';
import { CampusOpenDataSync } from '../services/CampusOpenDataSync';
import { ShuYoBackendService } from '../services/ShuYoBackendService';
import { WidgetDataBridge } from '../services/WidgetDataBridge';
import { buildAdaptiveSheetOptions } from '../sheets/SheetConfigHelper';
import { WidgetSettingsSheetContent } from '../sheets/WidgetSettingsSheet';
import { WIDGET_STYLE_KEY, WidgetStyleState } from '../widget/model/WidgetStyleConfig';

const COLOR_MODE_LABELS: Array<string> = ['跟随系统', '浅色模式', '深色模式'];
const UNDERGRAD_TAB_LABELS: Array<string> = ['首页', '课评', '提醒', '学业', '日程'];
const GRAD_TAB_LABELS: Array<string> = ['首页', '提醒', '日程'];

@Builder
export function SettingsDestinationBuilder() {
  SettingsDestination({
    store: AppStorageV2.connect(ShuYoStore, SHUYO_STORE_KEY, () => new ShuYoStore()) as ShuYoStore,
    env: AppStorageV2.connect(WindowEnvState, WINDOW_ENV_KEY, () => new WindowEnvState()) as WindowEnvState,
    onNotify: (t: string, m: string) => AppNavBridge.notify(t, m)
  })
}

@ComponentV2
export struct SettingsDestination {
  @Param @Require store: ShuYoStore;
  @Param @Require env: WindowEnvState;
  @Event onNotify: (title: string, msg: string) => void = () => {};

  private readonly scroller: Scroller = new Scroller();
  private navPathStack: NavPathStack | undefined = undefined;
  @Local isWidgetSheetVisible: boolean = false;
  @Local isHomeLayoutSheetVisible: boolean = false;
  @Local widgetStyle: WidgetStyleState = AppStorageV2.connect(
    WidgetStyleState,
    WIDGET_STYLE_KEY,
    () => new WidgetStyleState()
  ) as WidgetStyleState;

  @Builder
  private widgetSettingsSheetBuilder() {
    WidgetSettingsSheetContent({
      store: this.store,
      isDark: this.env.isDarkMode,
      bottomInsetVp: this.env.bottomInsetVp,
      onNotify: (t: string, m: string) => this.onNotify(t, m)
    })
  }

  private startupTabLabels(): Array<string> {
    return this.store.campusSystem === CampusSystemMode.UNDERGRADUATE
      ? UNDERGRAD_TAB_LABELS
      : GRAD_TAB_LABELS;
  }

  @Builder
  private homeLayoutSheetBuilder() {
    SettingsHomeLayoutSheet({
      store: this.store,
      env: this.env,
      onPersistPrefs: () => this.persistPrefs(),
      onNotify: (t: string, m: string) => this.onNotify(t, m)
    })
  }

  private persistPrefs(): void {
    const ctx = this.getUIContext().getHostContext();
    void AppPrefsService.savePreferences(ctx, this.store);
    WidgetDataBridge.syncSnapshotAndReloadForms(ctx, this.store);
  }

  build() {
    HdsNavDestination() {
      Scroll(this.scroller) {
        Column({ space: 14 }) {
          ShuYoSectionTitle({
            title: AppPrefsService.str($r('app.string.settings_identity_title')),
            accentHex: this.store.activeAccentHex
          })

          SettingsIdentityCard({
            store: this.store,
            env: this.env,
            onPersistPrefs: () => this.persistPrefs(),
            onNotify: (t: string, m: string) => this.onNotify(t, m)
          })

          ShuYoSectionTitle({
            title: AppPrefsService.str($r('app.string.settings_theme_title')),
            accentHex: this.store.activeAccentHex
          })

          ThemeColorStudio({
            activeAccentHex: this.store.activeAccentHex,
            favoriteColors: this.store.favoriteThemeColors,
            onSelectCustomColor: (hex: string) => {
              this.store.customAccentHex = hex;
              this.persistPrefs();
              this.onNotify(AppPrefsService.str($r('app.string.settings_custom_color_title')), hex.toUpperCase());
            },
            onFavoritesUpdate: (list: Array<string>) => {
              this.store.favoriteThemeColors = list;
              this.persistPrefs();
            }
          })

          // 深浅色模式与启动默认页（单选统一使用 ImmersiveSelect）
          Column({ space: 8 }) {
            Row({ space: 10 }) {
              Text('深浅色模式')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
                .layoutWeight(1)
              ImmersiveSelect({
                options: COLOR_MODE_LABELS,
                selectedIndex: Math.max(0, Math.min(2, this.store.colorModePref)),
                accentHex: this.store.activeAccentHex,
                immersiveEnabled: this.store.immersiveEnabled,
                isDark: this.env.isDarkMode,
                compact: true,
                onSelectIndex: (idx: number, val: string) => {
                  this.store.colorModePref = idx;
                  AppPrefsService.applyColorMode(this.getUIContext().getHostContext(), idx);
                  this.persistPrefs();
                  this.onNotify('外观主题', `已切换为${val}`);
                }
              })
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
            .padding({ top: 4, bottom: 4 })
            .clip(false)

            Divider().color($r('app.color.divider_color'))

            Row({ space: 10 }) {
              Text('启动默认显示')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
                .layoutWeight(1)
              ImmersiveSelect({
                options: this.startupTabLabels(),
                selectedIndex: Math.max(0, Math.min(this.store.startupTabIndex, this.startupTabLabels().length - 1)),
                accentHex: this.store.activeAccentHex,
                immersiveEnabled: this.store.immersiveEnabled,
                isDark: this.env.isDarkMode,
                compact: true,
                onSelectIndex: (idx: number, val: string) => {
                  this.store.startupTabIndex = idx;
                  this.persistPrefs();
                  this.onNotify('启动显示', `下次启动将默认打开「${val}」`);
                }
              })
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
            .padding({ top: 4, bottom: 4 })
            .clip(false)
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 10, bottom: 10 })
          .borderRadius($r('app.float.radius_card'))
          .backgroundColor($r('app.color.card_bg'))
          .shadow(CARD_SHADOW)
          .clip(false)

          HomeStyleSelector({
            expandedHomeHeader: this.store.expandedHomeHeader,
            accentHex: this.store.activeAccentHex,
            paletteId: this.store.paletteId,
            isDark: this.env.isDarkMode,
            isAnimationReduced: this.env.isAnimationReduced,
            onSelectExpanded: (expanded: boolean) => {
              this.store.expandedHomeHeader = expanded;
              this.persistPrefs();
              this.onNotify('首页样式', expanded ? '已切换为「标题样式」（支持农历与节日问候）' : '已切换为「默认样式」');
            }
          })

          HdsServiceListCard({
            primaryText: '首页布局自定义',
            secondaryText: '调整首页模块排序与显隐状态',
            symbolRes: $r('sys.symbol.slider_horizontal_2'),
            accentHex: this.store.activeAccentHex,
            suffixText: `${this.store.homeModules.filter((m: HomeModuleItem) => m.visible).length}/${this.store.homeModules.length}`,
            onCardClick: () => {
              this.isHomeLayoutSheetVisible = true;
            }
          })
            .bindSheet(
              this.isHomeLayoutSheetVisible!!,
              this.homeLayoutSheetBuilder(),
              buildAdaptiveSheetOptions(
                '首页布局自定义',
                '',
                this.env,
                this.store.immersiveEnabled,
                this.store.activeAccentHex,
                () => {
                  this.isHomeLayoutSheetVisible = false;
                },
                false
              )
            )

          ShuYoSectionTitle({
            title: AppPrefsService.str($r('app.string.settings_prefs_net_title')),
            accentHex: this.store.activeAccentHex
          })

          HdsSwitchListCard({
            primaryText: AppPrefsService.str($r('app.string.settings_campus_sky_toggle')),
            secondaryText: '',
            symbolRes: $r('sys.symbol.moon_fill'),
            accentHex: this.store.activeAccentHex,
            checked: this.store.campusSkyEnabled,
            onCheckedChange: (isOn: boolean) => {
              this.store.campusSkyEnabled = isOn;
              this.persistPrefs();
            }
          })

          HdsSwitchListCard({
            primaryText: AppPrefsService.str($r('app.string.settings_webvpn_fallback_toggle')),
            secondaryText: '',
            symbolRes: $r('sys.symbol.wifi'),
            accentHex: this.store.activeAccentHex,
            checked: this.store.webVpnEnabled,
            onCheckedChange: (isOn: boolean) => {
              this.store.webVpnEnabled = isOn;
              this.persistPrefs();
            }
          })

          HdsServiceListCard({
            primaryText: AppPrefsService.str($r('app.string.settings_webvpn_gateway')),
            secondaryText: '',
            symbolRes: $r('sys.symbol.link'),
            accentHex: this.store.activeAccentHex,
            suffixText: this.store.webVpnConnected
              ? AppPrefsService.str($r('app.string.settings_connected'))
              : AppPrefsService.str($r('app.string.settings_connect_now')),
            onCardClick: () => {
              void CampusOpenDataSync.connectWebVpn(this.store).then((res) => {
                this.onNotify('WebVPN', res.message);
              });
            }
          })

          HdsServiceListCard({
            primaryText: AppPrefsService.str($r('app.string.settings_shuyo_verify')),
            secondaryText: '',
            symbolRes: $r('sys.symbol.checkmark_shield'),
            accentHex: this.store.activeAccentHex,
            suffixText: this.store.shuyoStudentVerified
              ? AppPrefsService.str($r('app.string.settings_verified_logout'))
              : AppPrefsService.str($r('app.string.settings_verify_now')),
            onCardClick: () => {
              if (this.store.shuyoStudentVerified) {
                void ShuYoBackendService.revokeAllStudentDevices().then((res) => {
                  if (res.ok) {
                    this.store.shuyoStudentVerified = false;
                  }
                  this.onNotify(AppPrefsService.str($r('app.string.settings_student_id_title')), res.message);
                });
              } else {
                void ShuYoBackendService.enrollStudentSession(
                  this.store.studentId,
                  this.store.eportalAccessToken,
                  this.store.campusSystem
                ).then((sess) => {
                  this.store.shuyoStudentVerified = sess !== undefined;
                  this.onNotify(
                    AppPrefsService.str($r('app.string.settings_student_id_title')),
                    sess !== undefined
                      ? AppPrefsService.str($r('app.string.settings_cloud_verified'))
                      : AppPrefsService.str($r('app.string.settings_login_first'))
                  );
                });
              }
            }
          })

          HdsServiceListCard({
            primaryText: AppPrefsService.str($r('app.string.settings_widget_settings')),
            secondaryText: '',
            symbolRes: $r('sys.symbol.square_grid_2x2'),
            accentHex: this.store.activeAccentHex,
            suffixText: this.widgetStyle.bgImageKey.length > 0
              ? AppPrefsService.str($r('app.string.settings_widget_bg_set'))
              : AppPrefsService.str($r('app.string.settings_widget_style_refresh')),
            onCardClick: () => {
              if (!this.store.isLoggedIn && !this.store.demoModeEnabled) {
                this.onNotify(
                  AppPrefsService.str($r('app.string.settings_widget_settings')),
                  '当前未登录，登录校园账号后卡片将同步个人课表'
                );
              }
              this.isWidgetSheetVisible = true;
            }
          })
            .bindSheet(
              this.isWidgetSheetVisible!!,
              this.widgetSettingsSheetBuilder(),
              buildAdaptiveSheetOptions(
                AppPrefsService.str($r('app.string.settings_widget_settings')),
                '',
                this.env,
                this.store.immersiveEnabled,
                this.store.activeAccentHex,
                () => {
                  this.isWidgetSheetVisible = false;
                },
                false
              )
            )

          HdsSwitchListCard({
            primaryText: '独立演示模式',
            secondaryText: this.store.demoModeEnabled
              ? (this.store.hasSuspendedRealSession
                ? '演示数据生效中，关闭后无损恢复你的真实账号'
                : '演示数据生效中，校园服务使用本地示例数据')
              : '开启后以示例数据展示全功能，不影响已登录凭据',
            symbolRes: $r('sys.symbol.star'),
            accentHex: this.store.activeAccentHex,
            checked: this.store.demoModeEnabled,
            onCheckedChange: (isOn: boolean) => {
              const changed: boolean = this.store.setIndependentDemoMode(isOn);
              if (changed) {
                this.persistPrefs();
                if (isOn) {
                  this.onNotify('演示模式', this.store.hasSuspendedRealSession
                    ? '已暂存真实会话并切换至演示数据'
                    : '已开启演示模式');
                } else {
                  this.onNotify('演示模式', this.store.isLoggedIn
                    ? '已无损恢复真实账号数据'
                    : '已退出演示模式');
                }
              }
            }
          })

          HdsServiceListCard({
            primaryText: '重新查看首次启动引导',
            secondaryText: '再次浏览功能亮点、校区与首页风格配置',
            symbolRes: $r('sys.symbol.compass'),
            accentHex: this.store.activeAccentHex,
            suffixText: '打开',
            onCardClick: () => {
              this.store.onboardingCompleted = false;
              this.persistPrefs();
              this.navPathStack?.pop();
            }
          })

          HdsServiceListCard({
            primaryText: AppPrefsService.str($r('app.string.settings_window_state')),
            secondaryText: '',
            symbolRes: $r('sys.symbol.info_circle'),
            accentHex: this.store.activeAccentHex,
            suffixText: `${this.env.widthBreakpoint.toUpperCase()} · ${Math.round(this.env.windowWidthVp)}×${Math.round(this.env.windowHeightVp)}`,
            showArrow: false
          })

          SettingsAboutSection({
            store: this.store,
            env: this.env,
            onNotify: (t: string, m: string) => this.onNotify(t, m)
          })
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
          mainTitle: $r('app.string.nav_settings')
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
