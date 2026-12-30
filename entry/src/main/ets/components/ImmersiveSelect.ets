import { AppStorageV2, uiMaterial } from '@kit.ArkUI';
import { MaterialManager } from '../common/MaterialManager';
import { SHUYO_STORE_KEY, ShuYoStore } from '../data/ShuYoDemoStore';

/**
 * 全局统一 Select 沉浸光感修饰器（1:1 对齐 AIO ImmersiveSelectModifier）：
 * - 按品牌色与开关状态缓存复用实例，避免 build() 每次新建 modifier
 * - 本体与下拉菜单共用 ULTRA_THIN 沉浸材质（colorInvert: true, applyShadow: true, interactive: true, lightEffect）
 * - 不支持或关闭沉浸材质时显式传 uiMaterial.Material.empty 并回落实体底色与 BlurStyle 降级
 */
export class ShuYoSelectModifier implements AttributeModifier<SelectAttribute> {
  private static cache: Map<string, ShuYoSelectModifier> = new Map<string, ShuYoSelectModifier>();
  private readonly accentHex: string;
  private readonly useMaterial: boolean;
  private readonly isDark: boolean;

  private constructor(accentHex: string, useMaterial: boolean, isDark: boolean) {
    this.accentHex = accentHex;
    this.useMaterial = useMaterial;
    this.isDark = isDark;
  }

  static get(accentHex: string, useMaterial: boolean, isDark: boolean): ShuYoSelectModifier {
    const key: string = `${accentHex}_${useMaterial ? '1' : '0'}_${isDark ? 'd' : 'l'}`;
    const existing: ShuYoSelectModifier | undefined = ShuYoSelectModifier.cache.get(key);
    if (existing !== undefined) {
      return existing;
    }
    const created: ShuYoSelectModifier = new ShuYoSelectModifier(accentHex, useMaterial, isDark);
    if (ShuYoSelectModifier.cache.size > 32) {
      ShuYoSelectModifier.cache.clear();
    }
    ShuYoSelectModifier.cache.set(key, created);
    return created;
  }

  applyNormalAttribute(instance: SelectAttribute): void {
    instance
      .fontColor($r('sys.color.font_primary'))
      .selectedOptionFontColor(this.accentHex)
      .selectedOptionBgColor(Color.Transparent)
      .optionFontColor($r('sys.color.font_primary'))
      .optionBgColor(Color.Transparent)
      .borderRadius(999);

    if (this.useMaterial) {
      const mat: uiMaterial.Material | undefined = MaterialManager.selectButtonMaterial(
        true,
        this.isDark,
        this.accentHex
      );
      instance
        .backgroundColor(Color.Transparent)
        .menuBackgroundColor(Color.Transparent)
        .systemMaterial(mat)
        .menuSystemMaterial(mat);
    } else {
      const emptyMat: uiMaterial.Material | undefined = MaterialManager.selectButtonMaterial(
        false,
        this.isDark,
        this.accentHex
      );
      instance
        .backgroundColor($r('sys.color.comp_background_tertiary'))
        .menuBackgroundColor(Color.Transparent)
        .menuBackgroundBlurStyle(BlurStyle.COMPONENT_THICK)
        .systemMaterial(emptyMat)
        .menuSystemMaterial(emptyMat);
    }
  }
}

/**
 * 公共沉浸光感 Select 组件（严格对齐 AIO Select 写法）。
 */
@ComponentV2
export struct ImmersiveSelect {
  @Param @Require options: Array<string>;
  @Param @Require selectedIndex: number;
  @Param labelPrefix: string = '';
  @Param accentHex: string = '#1668DC';
  @Param immersiveEnabled: boolean = true;
  @Param isDark: boolean = false;
  @Param compact: boolean = false;
  @Param boldTitle: boolean = false;
  @Event onSelectIndex: (index: number, value: string) => void = () => {};

  @Local private storeRef: ShuYoStore = AppStorageV2.connect(
    ShuYoStore,
    SHUYO_STORE_KEY,
    () => new ShuYoStore()
  ) as ShuYoStore;

  private buildSelectOptions(): Array<SelectOption> {
    const list: Array<SelectOption> = [];
    for (let i = 0; i < this.options.length; i++) {
      list.push({ value: this.options[i] });
    }
    return list;
  }

  private currentDisplayText(): string {
    const raw: string = this.options[this.selectedIndex] ?? (this.options.length > 0 ? this.options[0] : '');
    return this.labelPrefix.length > 0 ? `${this.labelPrefix}：${raw}` : raw;
  }

  private isImmersiveActive(): boolean {
    return MaterialManager.isArkUiImmersiveReady(this.immersiveEnabled && this.storeRef.immersiveEnabled);
  }

  build() {
    Select(this.buildSelectOptions())
      .selected(this.selectedIndex)
      .value(this.currentDisplayText())
      .font({
        size: this.boldTitle ? 15 : 13.5,
        weight: FontWeight.Bold
      })
      .selectedOptionFont({ size: 14, weight: FontWeight.Bold })
      .optionFont({ size: 14, weight: FontWeight.Medium })
      .space(6)
      .arrowPosition(ArrowPosition.END)
      .attributeModifier(
        ShuYoSelectModifier.get(this.accentHex, this.isImmersiveActive(), this.isDark)
      )
      .onSelect((index: number, value: string) => {
        this.onSelectIndex(index, value);
      })
  }
}
