import { curves, LengthMetrics } from '@kit.ArkUI';
import {
  HdsNavigation,
  HdsNavigationTitleMode,
  TextStyleMode
} from '@kit.UIDesignKit';
import { MaterialManager, MaterialPresetMode } from '../common/MaterialManager';
import { CARD_SHADOW, resolvePalette } from '../common/ShuYoTheme';
import { WindowEnvState } from '../common/WindowEnvState';
import { ShuYoStore } from '../data/ShuYoDemoStore';
import { CampusSystemMode } from '../model/ShuYoModels';
import { AppPrefsService } from '../services/AppPrefsService';
import { HomeStyleSelector } from './HomeStyleSelector';
import { ImmersiveSelect } from './ImmersiveSelect';

/**
 * 首次启动引导页 HDS 内容视图（运行于透明 + ULTRA_THIN 模糊的 bindSheet 内）：
 * - 使用 HdsNavigation 承载自定义左上角返回按钮（第 2/3 步可返回上一步）与右侧 titleBar 菜单（跳过）
 * - 第一页展示上海大学校徽与本应用图标，并明确标注「非官方 · 开源客户端」
 * - 内部卡片统一采用白色/安全色（$r('app.color.card_bg')），保证极薄模糊背板上的高对比度与可读性
 */
@ComponentV2
export struct StartupOnboardingOverlay {
  @Param @Require store: ShuYoStore;
  @Param @Require env: WindowEnvState;
  @Param stepIndex: number = 0;
  @Event onStepIndexChange: (nextStep: number) => void = () => {};
  @Event onStartLogin: () => void = () => {};
  @Event onEnterDemoMode: () => void = () => {};
  @Event onSkipToBrowse: () => void = () => {};

  private readonly navPathStack: NavPathStack = new NavPathStack();
  private readonly scroller: Scroller = new Scroller();
  private readonly systemLabels: Array<string> = [
    AppPrefsService.str($r('app.string.system_undergrad')),
    AppPrefsService.str($r('app.string.system_graduate'))
  ];

  private accentSoftBg(): string {
    const pal = resolvePalette(this.store.paletteId);
    return this.env.isDarkMode ? pal.accentSoftDark : pal.accentSoftLight;
  }

  private goStep(next: number): void {
    const clamped: number = Math.max(0, Math.min(2, next));
    if (clamped === this.stepIndex) {
      return;
    }
    this.scroller.scrollEdge(Edge.Top);
    if (this.env.isAnimationReduced) {
      this.onStepIndexChange(clamped);
    } else {
      this.getUIContext().animateTo({ curve: curves.springMotion(0.36, 0.88) }, () => {
        this.onStepIndexChange(clamped);
      });
    }
  }

  private finishWith(action: () => void): void {
    this.store.onboardingCompleted = true;
    void AppPrefsService.savePreferences(this.getUIContext().getHostContext(), this.store);
    action();
  }

  private currentMainTitle(): string {
    if (this.stepIndex === 0) {
      return '欢迎使用 SHU 友';
    }
    if (this.stepIndex === 1) {
      return '定制校园偏好';
    }
    return '准备好开始了';
  }

  @Builder
  private stepIndicatorBar() {
    Row({ space: 6 }) {
      ForEach([0, 1, 2], (dotIdx: number) => {
        Row()
          .width(this.stepIndex === dotIdx ? 22 : 7)
          .height(6)
          .borderRadius(3)
          .backgroundColor(this.stepIndex === dotIdx
            ? this.store.activeAccentHex
            : (this.env.isDarkMode ? '#40FFFFFF' : '#2E000000'))
          .animation(this.env.isAnimationReduced ? undefined : { curve: curves.springMotion(0.35, 0.85) })
      }, (dotIdx: number) => `ob-dot-${dotIdx}`)
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .padding({ top: 2, bottom: 4 })
  }

  @Builder
  private featureRow(symbolRes: Resource, title: string, desc: string) {
    Row({ space: 14 }) {
      Column() {
        SymbolGlyph(symbolRes)
          .fontSize(20)
          .fontColor([this.store.activeAccentHex])
      }
      .width(42)
      .height(42)
      .borderRadius(12)
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .backgroundColor(this.accentSoftBg())

      Column({ space: 3 }) {
        Text(title)
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
        Text(desc)
          .fontSize(13)
          .fontColor($r('app.color.text_secondary'))
          .lineHeight(18)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .padding(14)
    .borderRadius($r('app.float.radius_card'))
    .backgroundColor($r('app.color.card_bg'))
    .shadow(CARD_SHADOW)
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private stepWelcome() {
    Column({ space: 12 }) {
      // 品牌卡片：上海大学校徽 + 本应用图标 + 非官方开源标识
      Column({ space: 12 }) {
        Row({ space: 14 }) {
          // 上海大学校徽
          Column() {
            Image($r('app.media.shu_emblem'))
              .width(46)
              .height(46)
              .objectFit(ImageFit.Contain)
          }
          .width(62)
          .height(62)
          .borderRadius(16)
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
          .backgroundColor(Color.White)
          .border({ width: 0.8, color: $r('app.color.divider_color') })
          .shadow(CARD_SHADOW)

          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(12)
            .fontColor([$r('app.color.text_tertiary')])

          // SHU 友应用图标（来自 resources/base/media）
          Stack({ alignContent: Alignment.Center }) {
            Image($r('app.media.background'))
              .width(62)
              .height(62)
              .objectFit(ImageFit.Cover)
            Image($r('app.media.foreground'))
              .width(54)
              .height(54)
              .objectFit(ImageFit.Contain)
          }
          .width(62)
          .height(62)
          .borderRadius(16)
          .clip(true)
          .border({ width: 0.8, color: $r('app.color.divider_color') })
          .shadow(CARD_SHADOW)
        }
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)

        Column({ space: 4 }) {
          Text('SHU 友 · 校园助手')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
          Text('专为上海大学打造的鸿蒙原生校园助手')
            .fontSize(13)
            .fontColor($r('app.color.text_secondary'))
        }
        .alignItems(HorizontalAlign.Center)

        // 非官方但开源标签组
        Row({ space: 8 }) {
          Row({ space: 4 }) {
            SymbolGlyph($r('sys.symbol.info_circle'))
              .fontSize(12)
              .fontColor([this.store.activeAccentHex])
            Text('非官方出品')
              .fontSize(11.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.store.activeAccentHex)
          }
          .padding({ left: 10, right: 10, top: 4, bottom: 4 })
          .borderRadius($r('app.float.radius_pill'))
          .backgroundColor(this.accentSoftBg())

          Row({ space: 4 }) {
            SymbolGlyph($r('sys.symbol.checkmark_shield'))
              .fontSize(12)
              .fontColor([this.env.isDarkMode ? '#34D399' : '#059669'])
            Text('开源项目 · GPL-3.0')
              .fontSize(11.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.env.isDarkMode ? '#34D399' : '#059669')
          }
          .padding({ left: 10, right: 10, top: 4, bottom: 4 })
          .borderRadius($r('app.float.radius_pill'))
          .backgroundColor(this.env.isDarkMode ? '#2410B981' : '#1810B981')
        }
        .justifyContent(FlexAlign.Center)

        Text('本项目为第三方开源社区维护（基于 shuosc/ShuYo），与上海大学官方无隶属关系。代码公开透明，账号凭据仅保存在本机。')
          .fontSize(11.5)
          .fontColor($r('app.color.text_tertiary'))
          .textAlign(TextAlign.Center)
          .lineHeight(17)
          .width('100%')
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 18, bottom: 16 })
      .borderRadius($r('app.float.radius_card'))
      .backgroundColor($r('app.color.card_bg'))
      .shadow(CARD_SHADOW)
      .alignItems(HorizontalAlign.Center)

      Column({ space: 10 }) {
        this.featureRow($r('sys.symbol.calendar_1'), '课表与空教室', '实时同步教务课表、历史学期与三校区空教室')
        this.featureRow($r('sys.symbol.map'), '一站式校园服务', '校园卡账单、图书馆预约、选课评教与离线地图')
        this.featureRow($r('sys.symbol.star'), '校园公告与课评社区', '聚合教务及学院公告、课程评分与教师评价')
      }
      .width('100%')

      Text('未登录状态下也可直接浏览校园公告、空教室、校历与课评。')
        .fontSize(12)
        .fontColor($r('app.color.text_secondary'))
        .textAlign(TextAlign.Center)
        .lineHeight(18)
        .width('100%')
        .padding({ left: 8, right: 8, top: 2 })
    }
    .width('100%')
  }

  @Builder
  private stepPreferences() {
    Column({ space: 12 }) {
      Column({ space: 4 }) {
        Text('随时可在「设置」中调整培养体系、校区与首页风格')
          .fontSize(13)
          .fontColor($r('app.color.text_secondary'))
          .textAlign(TextAlign.Center)
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 10, bottom: 10 })
      .borderRadius($r('app.float.radius_card'))
      .backgroundColor($r('app.color.card_bg'))
      .shadow(CARD_SHADOW)
      .alignItems(HorizontalAlign.Center)

      Column({ space: 10 }) {
        Row({ space: 10 }) {
          Text('培养体系')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .layoutWeight(1)
          ImmersiveSelect({
            options: this.systemLabels,
            selectedIndex: this.store.campusSystem === CampusSystemMode.UNDERGRADUATE ? 0 : 1,
            accentHex: this.store.activeAccentHex,
            immersiveEnabled: this.store.immersiveEnabled,
            isDark: this.env.isDarkMode,
            compact: true,
            onSelectIndex: (idx: number) => {
              this.store.campusSystem = idx === 0
                ? CampusSystemMode.UNDERGRADUATE
                : CampusSystemMode.GRADUATE;
              void AppPrefsService.savePreferences(this.getUIContext().getHostContext(), this.store);
            }
          })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .clip(false)

        Divider().color($r('app.color.divider_color'))

        Row({ space: 10 }) {
          Text('常驻校区')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .layoutWeight(1)
          ImmersiveSelect({
            options: this.store.campusNames,
            selectedIndex: this.store.preferredCampusIndex,
            accentHex: this.store.activeAccentHex,
            immersiveEnabled: this.store.immersiveEnabled,
            isDark: this.env.isDarkMode,
            compact: true,
            onSelectIndex: (idx: number) => {
              this.store.preferredCampusIndex = idx;
              this.store.classroomCampusIndex = idx;
              void AppPrefsService.savePreferences(this.getUIContext().getHostContext(), this.store);
            }
          })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .clip(false)
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 12, bottom: 12 })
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
          void AppPrefsService.savePreferences(this.getUIContext().getHostContext(), this.store);
        }
      })
    }
    .width('100%')
    .clip(false)
  }

  @Builder
  private stepStartChoice() {
    Column({ space: 14 }) {
      Column({ space: 10 }) {
        Column() {
          SymbolGlyph($r('sys.symbol.person_crop_circle_fill_1'))
            .fontSize(32)
            .fontColor([this.store.activeAccentHex])
        }
        .width(60)
        .height(60)
        .borderRadius(30)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .backgroundColor(this.accentSoftBg())

        Text('选择你的进入方式')
          .fontSize(19)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
        Text('登录上海大学统一身份同步个人课表、成绩与校园卡，或开启演示模式抢先体验完整界面')
          .fontSize(13)
          .fontColor($r('app.color.text_secondary'))
          .textAlign(TextAlign.Center)
          .lineHeight(19)
      }
      .width('100%')
      .padding({ left: 18, right: 18, top: 22, bottom: 20 })
      .borderRadius($r('app.float.radius_card'))
      .backgroundColor($r('app.color.card_bg'))
      .shadow(CARD_SHADOW)
      .alignItems(HorizontalAlign.Center)

      Column({ space: 10 }) {
        Button('登录上海大学账号')
          .width('100%')
          .height(48)
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor(Color.White)
          .backgroundColor(this.store.activeAccentHex)
          .borderRadius($r('app.float.radius_pill'))
          .onClick(() => {
            this.finishWith(() => this.onStartLogin());
          })

        Button('开启演示模式体验')
          .width('100%')
          .height(46)
          .fontSize(14.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.store.activeAccentHex)
          .backgroundColor($r('app.color.card_bg'))
          .borderRadius($r('app.float.radius_pill'))
          .shadow(CARD_SHADOW)
          .onClick(() => {
            this.finishWith(() => this.onEnterDemoMode());
          })

        Button('暂不登录，直接进入')
          .width('100%')
          .height(42)
          .fontSize(13.5)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_secondary'))
          .backgroundColor($r('app.color.card_bg'))
          .borderRadius($r('app.float.radius_pill'))
          .shadow(CARD_SHADOW)
          .onClick(() => {
            this.finishWith(() => this.onSkipToBrowse());
          })
      }
      .width('100%')
    }
    .width('100%')
  }

  build() {
    HdsNavigation(this.navPathStack) {
      Column() {
        Scroll(this.scroller) {
          Column({ space: 10 }) {
            this.stepIndicatorBar()

            if (this.stepIndex === 0) {
              this.stepWelcome()
            } else if (this.stepIndex === 1) {
              this.stepPreferences()
            } else {
              this.stepStartChoice()
            }
          }
          .width('100%')
          .padding({
            top: 60,
            bottom: this.stepIndex < 2 ? 12 : Math.max(24, this.env.bottomInsetVp + 16),
            left: this.env.horizontalPadding,
            right: this.env.horizontalPadding
          })
          .clip(false)
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .align(Alignment.Top)
        .backgroundColor(Color.Transparent)
        .nestedScroll({
          scrollForward: NestedScrollMode.PARENT_FIRST,
          scrollBackward: NestedScrollMode.SELF_FIRST
        })
        .clip(false)

        if (this.stepIndex < 2) {
          Column() {
            Button(this.stepIndex === 0 ? '开始配置' : '下一步')
              .width('100%')
              .height(48)
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor(Color.White)
              .backgroundColor(this.store.activeAccentHex)
              .borderRadius($r('app.float.radius_pill'))
              .onClick(() => this.goStep(this.stepIndex + 1))
          }
          .width('100%')
          .padding({
            left: this.env.horizontalPadding,
            right: this.env.horizontalPadding,
            top: 8,
            bottom: !this.env.useDesktopSideBar ? Math.max(22, this.env.bottomInsetVp + 12) : 18
          })
          .backgroundColor(Color.Transparent)
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(Color.Transparent)
    }
    .mode(NavigationMode.Stack)
    .titleMode(HdsNavigationTitleMode.MINI)
    .hideBackButton(this.stepIndex === 0)
    .hideToolBar(true)
    .backgroundColor(Color.Transparent)
    .titleBar({
      avoidLayoutSafeArea: false,
      padding: {
        start: LengthMetrics.vp(this.env.horizontalPadding),
        end: LengthMetrics.vp(this.env.horizontalPadding)
      },
      style: MaterialManager.hdsTitleBarStyle(MaterialPresetMode.EXQUISITE),
      content: {
        title: {
          mainTitle: this.currentMainTitle()
        },
        backIcon: {
          icon: $r('sys.symbol.chevron_left'),
          label: '上一步',
          isEnabled: this.stepIndex > 0,
          action: () => this.goStep(this.stepIndex - 1)
        },
        menu: {
          value: [
            {
              content: {
                label: '跳过',
                type: TextStyleMode.NORMAL,
                action: () => {
                  this.finishWith(() => this.onSkipToBrowse());
                }
              }
            }
          ]
        }
      }
    })
    .bindToScrollable([this.scroller])
    .width('100%')
    .height('100%')
  }
}
