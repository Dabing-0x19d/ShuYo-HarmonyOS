import { MaterialManager, MaterialPresetMode } from '../common/MaterialManager';
import { CARD_SHADOW } from '../common/ShuYoTheme';
import { HdsSwitchListCard } from '../components/HdsCardComponents';
import { ImmersiveSelect } from '../components/ImmersiveSelect';
import { ThemeColorStudio } from '../components/ThemeColorStudio';
import { CampusSystemMode } from '../model/ShuYoModels';
import { AppPrefsService } from '../services/AppPrefsService';

@ComponentV2
export struct AccountStyleSheetContent {
  @Param @Require studentName: string;
  @Param @Require studentId: string;
  @Param @Require campusSystem: CampusSystemMode;
  @Param @Require preferredCampusIndex: number;
  @Param @Require campusNames: Array<string>;
  @Param @Require webVpnEnabled: boolean;
  @Param @Require skyEnabled: boolean;
  @Param @Require immersiveEnabled: boolean;
  @Param @Require pointLightEnabled: boolean;
  @Param @Require pointLightBright: boolean;
  @Param @Require materialPreset: MaterialPresetMode;
  @Param @Require paletteId: string;
  @Param @Require activeAccentHex: string;
  @Param @Require favoriteColors: Array<string>;
  @Param @Require isDark: boolean;

  @Event onSystemChange: (mode: CampusSystemMode) => void = () => {};
  @Event onCampusChange: (idx: number) => void = () => {};
  @Event onWebVpnChange: (enabled: boolean) => void = () => {};
  @Event onSkyChange: (enabled: boolean) => void = () => {};
  @Event onImmersiveChange: (enabled: boolean) => void = () => {};
  @Event onPointLightChange: (enabled: boolean) => void = () => {};
  @Event onToggleLightBright: () => void = () => {};
  @Event onPresetChange: (preset: MaterialPresetMode) => void = () => {};
  @Event onPaletteChange: (paletteId: string) => void = () => {};
  @Event onCustomColorChange: (hex: string) => void = () => {};
  @Event onFavoritesUpdate: (list: Array<string>) => void = () => {};

  private readonly systemOptions: Array<string> = [
    AppPrefsService.str($r('app.string.sheet_sys_undergrad')),
    AppPrefsService.str($r('app.string.sheet_sys_grad'))
  ];
  private readonly presetLabels: Array<string> = [
    AppPrefsService.str($r('app.string.sheet_preset_exquisite')),
    AppPrefsService.str($r('app.string.sheet_preset_gentle')),
    AppPrefsService.str($r('app.string.sheet_preset_adaptive')),
    AppPrefsService.str($r('app.string.sheet_preset_off'))
  ];
  private readonly presetValues: Array<MaterialPresetMode> = [
    MaterialPresetMode.EXQUISITE,
    MaterialPresetMode.GENTLE,
    MaterialPresetMode.ADAPTIVE,
    MaterialPresetMode.OFF
  ];

  private presetIndex(): number {
    const idx: number = this.presetValues.indexOf(this.materialPreset);
    return idx >= 0 ? idx : 0;
  }

  build() {
    Scroll() {
      Column({ space: 14 }) {
        // 账户信息头
        Row({ space: 12 }) {
          Stack() {
            SymbolGlyph($r('sys.symbol.person_crop_circle_fill_1'))
              .fontSize(34)
              .fontColor([this.activeAccentHex])
          }
          .width(48)
          .height(48)
          .borderRadius(24)
          .backgroundColor($r('app.color.surface_subtle'))

          Column({ space: 3 }) {
            Text($r('app.string.sheet_demo_account_fmt', this.studentName))
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_primary'))
            Text($r('app.string.sheet_id_cap_fmt', this.studentId, MaterialManager.getDeviceMaterialCapabilityText()))
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
        }
        .width('100%')
        .padding(14)
        .borderRadius($r('app.float.radius_card'))
        .backgroundColor($r('app.color.sheet_card_bg'))
        .shadow(CARD_SHADOW)

        // 主题颜色选择器（HdsColorPicker）+ 点光源预览台
        ThemeColorStudio({
          paletteId: this.paletteId,
          activeAccentHex: this.activeAccentHex,
          favoriteColors: this.favoriteColors,
          pointLightEnabled: this.pointLightEnabled,
          pointLightBright: this.pointLightBright,
          onSelectPalette: (pid: string) => this.onPaletteChange(pid),
          onSelectCustomColor: (hex: string) => this.onCustomColorChange(hex),
          onFavoritesUpdate: (list: Array<string>) => this.onFavoritesUpdate(list),
          onToggleLightBright: () => this.onToggleLightBright()
        })

        // 培养体系、校区与材质档位（ImmersiveSelect）
        Column({ space: 12 }) {
          this.selectRow($r('app.string.login_system_label'), this.systemOptions, this.campusSystem === CampusSystemMode.UNDERGRADUATE ? 0 : 1,
            (idx: number) => this.onSystemChange(idx === 0 ? CampusSystemMode.UNDERGRADUATE : CampusSystemMode.GRADUATE))
          this.selectRow($r('app.string.map_campus_prefix'), this.campusNames, this.preferredCampusIndex,
            (idx: number) => this.onCampusChange(idx))
          this.selectRow($r('app.string.sheet_hds_level_label'), this.presetLabels, this.presetIndex(),
            (idx: number) => this.onPresetChange(this.presetValues[idx] ?? MaterialPresetMode.ADAPTIVE))
        }
        .width('100%')
        .padding(16)
        .borderRadius($r('app.float.radius_card'))
        .backgroundColor($r('app.color.sheet_card_bg'))
        .shadow(CARD_SHADOW)

        // 开关组（HdsSwitchListCard）
        HdsSwitchListCard({
          primaryText: AppPrefsService.str($r('app.string.sheet_immersive_title')),
          secondaryText: AppPrefsService.str($r('app.string.sheet_immersive_desc')),
          symbolRes: $r('sys.symbol.star'),
          accentHex: this.activeAccentHex,
          checked: this.immersiveEnabled,
          onCheckedChange: (isOn: boolean) => this.onImmersiveChange(isOn)
        })

        HdsSwitchListCard({
          primaryText: AppPrefsService.str($r('app.string.sheet_point_light_title')),
          secondaryText: AppPrefsService.str($r('app.string.sheet_point_light_desc')),
          symbolRes: $r('sys.symbol.sun_min'),
          accentHex: this.activeAccentHex,
          checked: this.pointLightEnabled,
          onCheckedChange: (isOn: boolean) => this.onPointLightChange(isOn)
        })

        HdsSwitchListCard({
          primaryText: AppPrefsService.str($r('app.string.settings_webvpn_fallback_toggle')),
          secondaryText: AppPrefsService.str($r('app.string.sheet_webvpn_desc')),
          symbolRes: $r('sys.symbol.wifi'),
          accentHex: this.activeAccentHex,
          checked: this.webVpnEnabled,
          onCheckedChange: (isOn: boolean) => this.onWebVpnChange(isOn)
        })

        HdsSwitchListCard({
          primaryText: AppPrefsService.str($r('app.string.sheet_sky_title')),
          secondaryText: AppPrefsService.str($r('app.string.sheet_sky_desc')),
          symbolRes: $r('sys.symbol.moon_fill'),
          accentHex: this.activeAccentHex,
          checked: this.skyEnabled,
          onCheckedChange: (isOn: boolean) => this.onSkyChange(isOn)
        })
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 4, bottom: 28 })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .nestedScroll({
      scrollForward: NestedScrollMode.PARENT_FIRST,
      scrollBackward: NestedScrollMode.SELF_FIRST
    })
  }

  @Builder
  private selectRow(
    title: ResourceStr,
    opts: Array<string>,
    selectedIdx: number,
    onSelect: (idx: number) => void
  ) {
    Row() {
      Text(title)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
      Blank()
      ImmersiveSelect({
        options: opts,
        selectedIndex: selectedIdx,
        accentHex: this.activeAccentHex,
        immersiveEnabled: this.immersiveEnabled,
        isDark: this.isDark,
        compact: true,
        onSelectIndex: (idx: number) => onSelect(idx)
      })
    }
    .width('100%')
  }
}
