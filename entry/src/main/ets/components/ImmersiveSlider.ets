import { AppStorageV2 } from '@kit.ArkUI';
import { MaterialManager } from '../common/MaterialManager';
import { SHUYO_STORE_KEY, ShuYoStore } from '../data/ShuYoDemoStore';

/**
 * 公共沉浸光感 Slider 组件：
 * - 固定使用 SliderStyle.OutSet 与 SliderBlockType.DEFAULT 保障 API 26 沉浸粒子交互动效生效
 * - 通过 .systemMaterial(MaterialManager.sliderMaterial(...)) 显式开启沉浸光感并在样式链末尾调用
 * - 不支持或用户关闭沉浸光感时显式传 uiMaterial.Material.empty
 */
@ComponentV2
export struct ImmersiveSlider {
  @Param @Require value: number;
  @Param min: number = 0;
  @Param max: number = 100;
  @Param step: number = 1;
  @Param showSteps: boolean = false;
  @Param accentHex: string = '#1668DC';
  @Param immersiveEnabled: boolean = true;
  @Event onValueChange: (val: number, mode: SliderChangeMode) => void = () => {};

  @Local private storeRef: ShuYoStore = AppStorageV2.connect(
    ShuYoStore,
    SHUYO_STORE_KEY,
    () => new ShuYoStore()
  ) as ShuYoStore;

  private isImmersiveOn(): boolean {
    return this.immersiveEnabled && this.storeRef.immersiveEnabled;
  }

  build() {
    Slider({
      value: this.value,
      min: this.min,
      max: this.max,
      step: this.step,
      style: SliderStyle.OutSet
    })
      .showSteps(this.showSteps)
      .blockStyle({ type: SliderBlockType.DEFAULT })
      .selectedColor(this.accentHex)
      .trackColor($r('app.color.surface_subtle'))
      .onChange((val: number, mode: SliderChangeMode) => {
        this.onValueChange(val, mode);
      })
      .systemMaterial(MaterialManager.sliderMaterial(this.isImmersiveOn(), this.accentHex))
  }
}
