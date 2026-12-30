import { LengthMetrics, promptAction, uiMaterial } from '@kit.ArkUI';
import { deviceInfo } from '@kit.BasicServicesKit';
import {
  BlurStrategy,
  hdsEffect,
  hdsMaterial,
  ScrollEffectType,
  SystemMaterialParams,
  TitleBarStyleOptions
} from '@kit.UIDesignKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppPrefsService } from '../services/AppPrefsService';

const DOMAIN = 0x0010;
const TAG = 'MaterialManager';

export enum MaterialPresetMode {
  ADAPTIVE = 'adaptive',
  EXQUISITE = 'exquisite',
  GENTLE = 'gentle',
  OFF = 'off'
}

/**
 * 统一管理 HDS 组件材质（hdsMaterial）、HDS 点光源（hdsEffect）与 ArkUI 系统材质（uiMaterial）。
 * 初始化阶段探测能力并缓存实例，避免在 build() 中重复构造与探测。
 */
export class MaterialManager {
  private static initialized: boolean = false;
  private static arkUiSupported: boolean = false;
  private static hdsImmersiveSupported: boolean = false;
  private static globalLevelLabel: string = '';
  private static materialCache: Map<string, uiMaterial.ImmersiveMaterial> =
    new Map<string, uiMaterial.ImmersiveMaterial>();
  private static lightEffectCache: Map<string, VisualEffect> = new Map<string, VisualEffect>();

  static initialize(): void {
    if (MaterialManager.initialized) {
      return;
    }
    MaterialManager.initialized = true;

    try {
      if (deviceInfo.apiAvailable('6.1.0')) {
        const types: Array<hdsMaterial.MaterialType> = hdsMaterial.getSystemMaterialTypes();
        MaterialManager.hdsImmersiveSupported =
          types.indexOf(hdsMaterial.MaterialType.IMMERSIVE) >= 0;
      }
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'HDS material probe fallback: %{private}s', JSON.stringify(err));
      MaterialManager.hdsImmersiveSupported = false;
    }

    try {
      if (deviceInfo.apiAvailable('26.0.0')) {
        MaterialManager.arkUiSupported = uiMaterial.isImmersiveMaterialSupported();
        const level: uiMaterial.MaterialLevel = uiMaterial.getGlobalMaterialLevel();
        if (level === uiMaterial.MaterialLevel.EXQUISITE) {
          MaterialManager.globalLevelLabel = AppPrefsService.str($r('app.string.material_exquisite'));
        } else if (level === uiMaterial.MaterialLevel.GENTLE) {
          MaterialManager.globalLevelLabel = AppPrefsService.str($r('app.string.material_gentle'));
        } else {
          MaterialManager.globalLevelLabel = AppPrefsService.str($r('app.string.material_smooth'));
        }
      }
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'ArkUI uiMaterial probe fallback: %{private}s', JSON.stringify(err));
      MaterialManager.arkUiSupported = false;
    }
  }

  static isArkUiImmersiveReady(userEnabled: boolean): boolean {
    MaterialManager.initialize();
    return userEnabled && MaterialManager.arkUiSupported;
  }

  static getDeviceMaterialCapabilityText(): string {
    MaterialManager.initialize();
    const hdsText: string = MaterialManager.hdsImmersiveSupported
      ? AppPrefsService.str($r('app.string.material_hds_supported'))
      : AppPrefsService.str($r('app.string.material_hds_fallback'));
    const levelText: string = MaterialManager.globalLevelLabel.length > 0
      ? MaterialManager.globalLevelLabel
      : AppPrefsService.str($r('app.string.material_adaptive'));
    const arkText: string = MaterialManager.arkUiSupported
      ? levelText
      : AppPrefsService.str($r('app.string.material_ark_fallback'));
    return `${hdsText} · ${arkText}`;
  }

  static hdsEffectParams(mode: MaterialPresetMode): SystemMaterialParams {
    MaterialManager.initialize();
    if (mode === MaterialPresetMode.OFF) {
      return {
        materialType: hdsMaterial.MaterialType.NONE,
        materialLevel: hdsMaterial.MaterialLevel.SMOOTH
      };
    }
    if (mode === MaterialPresetMode.ADAPTIVE) {
      return {
        materialType: hdsMaterial.MaterialType.ADAPTIVE,
        materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE
      };
    }
    if (!MaterialManager.hdsImmersiveSupported) {
      return {
        materialType: hdsMaterial.MaterialType.ADAPTIVE,
        materialLevel: hdsMaterial.MaterialLevel.SMOOTH
      };
    }
    return {
      materialType: hdsMaterial.MaterialType.IMMERSIVE,
      materialLevel: mode === MaterialPresetMode.EXQUISITE
        ? hdsMaterial.MaterialLevel.EXQUISITE
        : hdsMaterial.MaterialLevel.GENTLE
    };
  }

  /**
   * 统一 HdsNavigation / HdsNavDestination 标题栏滚动与原态样式（严格对齐 AIO 配置）：
   * 明确指定 originalStyle 与 scrollEffectStyle 的透明背景与浅/深色文字图标资源，
   * 避免滚动时出现灰白/黑底色偏或文字图标颜色错位。
   */
  static hdsTitleBarStyle(mode: MaterialPresetMode): TitleBarStyleOptions {
    return {
      blurStrategy: BlurStrategy.ENABLE,
      scrollEffectOpts: {
        enableScrollEffect: true,
        scrollEffectType: ScrollEffectType.GRADIENT_BLUR,
        blurEffectiveStartOffset: LengthMetrics.vp(0),
        blurEffectiveEndOffset: LengthMetrics.vp(20)
      },
      systemMaterialEffect: MaterialManager.hdsEffectParams(mode),
      originalStyle: {
        backgroundStyle: { backgroundColor: 'transparent' },
        contentStyle: {
          titleStyle: {
            mainTitleColor: $r('app.color.titlebar_font_primary'),
            subTitleColor: $r('app.color.titlebar_font_secondary')
          },
          menuStyle: {
            backgroundColor: $r('app.color.titlebar_comp_bg_tertiary'),
            iconColor: $r('app.color.titlebar_icon_primary'),
            textColor: $r('app.color.titlebar_font_primary')
          },
          backIconStyle: {
            backgroundColor: $r('app.color.titlebar_comp_bg_tertiary'),
            iconColor: $r('app.color.titlebar_icon_primary'),
            textColor: $r('app.color.titlebar_font_primary')
          }
        }
      },
      scrollEffectStyle: {
        backgroundStyle: { backgroundColor: 'transparent' },
        contentStyle: {
          titleStyle: {
            mainTitleColor: $r('app.color.titlebar_font_primary'),
            subTitleColor: $r('app.color.titlebar_font_secondary')
          },
          menuStyle: {
            backgroundColor: $r('app.color.titlebar_comp_bg_tertiary'),
            iconColor: $r('app.color.titlebar_icon_primary'),
            textColor: $r('app.color.titlebar_font_primary')
          },
          backIconStyle: {
            backgroundColor: $r('app.color.titlebar_comp_bg_tertiary'),
            iconColor: $r('app.color.titlebar_icon_primary'),
            textColor: $r('app.color.titlebar_font_primary')
          }
        }
      }
    };
  }

  /**
   * HDS 点光源发射源（仅用于非滚动固定交互区）。
   */
  static pointLightSourceEffect(
    enabled: boolean,
    bright: boolean,
    colorHex: string
  ): VisualEffect | undefined {
    if (!enabled) {
      return undefined;
    }
    const safeColor: string = '#' + MaterialManager.stripHash(colorHex);
    const key: string = `pl_src_${bright ? 'b' : 's'}_${safeColor}`;
    const cached: VisualEffect | undefined = MaterialManager.lightEffectCache.get(key);
    if (cached !== undefined) {
      return cached;
    }
    try {
      const effect: VisualEffect = new hdsEffect.HdsEffectBuilder()
        .pointLight({
          sourceType: bright
            ? hdsEffect.PointLightSourceType.BRIGHT
            : hdsEffect.PointLightSourceType.SOFT,
          illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER_CONTENT,
          options: {
            color: safeColor,
            intensity: bright ? 1.8 : 1.1,
            height: bright ? 180 : 130,
            bloom: bright ? 0.65 : 0.35
          }
        })
        .buildEffect();
      MaterialManager.lightEffectCache.set(key, effect);
      return effect;
    } catch (_e) {
      return undefined;
    }
  }

  /**
   * Select 组件专用 HDS 点光源效果（常态柔光边框受光 + 按压/悬浮高亮发光，按色值缓存复用）。
   */
  static selectPointLightEffect(
    enabled: boolean,
    active: boolean,
    colorHex: string
  ): VisualEffect | undefined {
    if (!enabled) {
      return undefined;
    }
    const safeColor: string = '#' + MaterialManager.stripHash(colorHex);
    const key: string = `pl_select_${active ? 'active' : 'idle'}_${safeColor}`;
    const cached: VisualEffect | undefined = MaterialManager.lightEffectCache.get(key);
    if (cached !== undefined) {
      return cached;
    }
    try {
      const effect: VisualEffect = new hdsEffect.HdsEffectBuilder()
        .pointLight({
          sourceType: active
            ? hdsEffect.PointLightSourceType.BRIGHT
            : hdsEffect.PointLightSourceType.SOFT,
          illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER_CONTENT,
          options: {
            color: safeColor,
            intensity: active ? 2.0 : 1.1,
            height: active ? 150 : 110,
            bloom: active ? 0.65 : 0.35
          }
        })
        .buildEffect();
      MaterialManager.lightEffectCache.set(key, effect);
      return effect;
    } catch (_e) {
      return undefined;
    }
  }

  /**
   * HDS 点光源受光体（仅用于非滚动区域环绕组件）。
   */
  static pointLightReceiverEffect(enabled: boolean): VisualEffect | undefined {
    if (!enabled) {
      return undefined;
    }
    const key: string = 'pl_recv_feather';
    const cached: VisualEffect | undefined = MaterialManager.lightEffectCache.get(key);
    if (cached !== undefined) {
      return cached;
    }
    try {
      const effect: VisualEffect = new hdsEffect.HdsEffectBuilder()
        .pointLight({
          sourceType: hdsEffect.PointLightSourceType.NONE,
          illuminatedType: hdsEffect.PointLightIlluminatedType.DEFAULT_FEATHERING_BORDER
        })
        .buildEffect();
      MaterialManager.lightEffectCache.set(key, effect);
      return effect;
    } catch (_e) {
      return undefined;
    }
  }

  static selectButtonMaterial(
    enabled: boolean,
    _isDark: boolean,
    accentHex: string
  ): uiMaterial.Material | undefined {
    if (!MaterialManager.isArkUiImmersiveReady(enabled)) {
      return MaterialManager.emptyOrUndefined();
    }
    const rgb: string = MaterialManager.stripHash(accentHex);
    return MaterialManager.getOrCreate(
      `select_btn_ultra_thin_${rgb}`,
      uiMaterial.ImmersiveStyle.ULTRA_THIN,
      undefined,
      true,
      true,
      true,
      '#' + rgb
    );
  }

  static selectMenuMaterial(enabled: boolean, accentHex: string = '#1668DC'): uiMaterial.Material | undefined {
    if (!MaterialManager.isArkUiImmersiveReady(enabled)) {
      return MaterialManager.emptyOrUndefined();
    }
    const rgb: string = MaterialManager.stripHash(accentHex);
    return MaterialManager.getOrCreate(
      `select_btn_ultra_thin_${rgb}`,
      uiMaterial.ImmersiveStyle.ULTRA_THIN,
      undefined,
      true,
      true,
      true,
      '#' + rgb
    );
  }

  static menuOptions(enabled: boolean, accentHex: string): MenuOptions {
    const mat: uiMaterial.Material | undefined = MaterialManager.selectMenuMaterial(enabled, accentHex);
    if (MaterialManager.isArkUiImmersiveReady(enabled) && mat !== undefined) {
      return {
        backgroundColor: Color.Transparent,
        systemMaterial: mat
      };
    }
    return {
      backgroundColor: Color.Transparent,
      backgroundBlurStyle: BlurStyle.COMPONENT_THICK
    };
  }

  /**
   * bindSheet 半模态转场沉浸材质（对齐官方示例 10：纯净 ULTRA_THICK，不叠加不透明底色或 blurStyle）。
   */
  static sheetMaterial(enabled: boolean): uiMaterial.ImmersiveMaterial | undefined {
    if (!MaterialManager.isArkUiImmersiveReady(enabled)) {
      return undefined;
    }
    return MaterialManager.getOrCreate(
      'sheet_ultra_thick_default',
      uiMaterial.ImmersiveStyle.ULTRA_THICK,
      undefined,
      false,
      true,
      false,
      undefined
    );
  }

  /**
   * Slider 滑块沉浸光感材质（显式开启沉浸材质粒子与光感交互反馈，关闭时传 Material.empty）。
   */
  static sliderMaterial(enabled: boolean, accentHex: string): uiMaterial.Material | undefined {
    if (!MaterialManager.isArkUiImmersiveReady(enabled)) {
      return MaterialManager.emptyOrUndefined();
    }
    const rgb: string = MaterialManager.stripHash(accentHex);
    return MaterialManager.getOrCreate(
      `slider_immersive_${rgb}`,
      uiMaterial.ImmersiveStyle.ULTRA_THIN,
      undefined,
      false,
      true,
      true,
      '#' + rgb
    );
  }

  /**
   * Toast 即时反馈沉浸光感材质（对齐官方文档 ShowToastOptions.systemMaterial 示例）：
   * - 开启沉浸光感：使用缓存的 ImmersiveMaterial（THIN 透亮光感，不额外叠加 backgroundBlurStyle/backgroundColor）
   * - 关闭沉浸光感：显式传入 uiMaterial.Material.empty 关闭 ENABLE 模式下的默认材质，回落标准模糊
   */
  static toastOptions(
    message: string,
    enabled: boolean,
    _bottomVp: number,
    accentHex: string
  ): promptAction.ShowToastOptions {
    if (MaterialManager.isArkUiImmersiveReady(enabled)) {
      const rgb: string = MaterialManager.stripHash(accentHex);
      const mat: uiMaterial.ImmersiveMaterial = MaterialManager.getOrCreate(
        `toast_immersive_thin_${rgb}`,
        uiMaterial.ImmersiveStyle.THIN,
        undefined,
        true,
        true,
        false,
        '#' + rgb
      );
      return {
        message: message,
        duration: 2000,
        bottom: 76,
        showMode: promptAction.ToastShowMode.DEFAULT,
        systemMaterial: mat
      };
    }
    const opts: promptAction.ShowToastOptions = {
      message: message,
      duration: 2000,
      bottom: 76,
      showMode: promptAction.ToastShowMode.DEFAULT,
      backgroundBlurStyle: BlurStyle.COMPONENT_THICK
    };
    const emptyMat: uiMaterial.Material | undefined = MaterialManager.emptyOrUndefined();
    if (emptyMat !== undefined) {
      opts.systemMaterial = emptyMat;
    }
    return opts;
  }

  static popupMaterial(enabled: boolean, accentHex: string): uiMaterial.Material | undefined {
    if (!MaterialManager.isArkUiImmersiveReady(enabled)) {
      return MaterialManager.emptyOrUndefined();
    }
    const rgb: string = MaterialManager.stripHash(accentHex);
    return MaterialManager.getOrCreate(
      `popup_thick_${rgb}`,
      uiMaterial.ImmersiveStyle.THICK,
      undefined,
      false,
      true,
      false,
      '#' + rgb
    );
  }

  static controlMaterial(enabled: boolean): uiMaterial.Material | undefined {
    if (!MaterialManager.isArkUiImmersiveReady(enabled)) {
      return MaterialManager.emptyOrUndefined();
    }
    return MaterialManager.getOrCreate(
      'control_immersive_default',
      uiMaterial.ImmersiveStyle.REGULAR,
      undefined,
      false,
      true,
      true,
      undefined
    );
  }

  private static emptyOrUndefined(): uiMaterial.Material | undefined {
    try {
      if (deviceInfo.apiAvailable('26.0.0')) {
        return uiMaterial.Material.empty;
      }
    } catch (_e) {
      // ignore
    }
    return undefined;
  }

  static stripHash(hex: string): string {
    const clean: string = hex.startsWith('#') ? hex.substring(1) : hex;
    if (clean.length === 6) {
      return clean;
    }
    if (clean.length === 8) {
      return clean.substring(2);
    }
    return '1668DC';
  }

  private static getOrCreate(
    key: string,
    style: uiMaterial.ImmersiveStyle,
    materialColor: string | undefined,
    colorInvert: boolean,
    applyShadow: boolean,
    interactive: boolean,
    lightColorHex: string | undefined
  ): uiMaterial.ImmersiveMaterial {
    const existing: uiMaterial.ImmersiveMaterial | undefined = MaterialManager.materialCache.get(key);
    if (existing !== undefined) {
      return existing;
    }
    const options: uiMaterial.ImmersiveOptions = {
      style: style,
      colorInvert: colorInvert,
      applyShadow: applyShadow,
      interactive: interactive
    };
    if (materialColor !== undefined) {
      options.materialColor = materialColor;
    }
    if (lightColorHex !== undefined) {
      options.lightEffect = { color: lightColorHex };
    }
    const created: uiMaterial.ImmersiveMaterial = new uiMaterial.ImmersiveMaterial(options);
    MaterialManager.materialCache.set(key, created);
    return created;
  }
}
