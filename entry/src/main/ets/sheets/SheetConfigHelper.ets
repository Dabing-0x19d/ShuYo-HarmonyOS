import { uiMaterial } from '@kit.ArkUI';
import { MaterialManager } from '../common/MaterialManager';
import { WindowEnvState } from '../common/WindowEnvState';

/**
 * 公共 bindSheet 半模态转场参数工厂（对齐官方示例 10 沉浸光感配置）：
 * 1. PC / 2in1 / 宽屏使用 SheetType.CENTER（正文支持 SheetType.SIDE）；手机使用 SheetType.BOTTOM + detents
 * 2. 支持沉浸光感时显式设置 systemMaterial(ULTRA_THICK)，绝不同时设置 backgroundColor / blurStyle / border / shadow
 * 3. 不支持或关闭材质时显式传 systemMaterial: Material.empty 并走 blurStyle: BlurStyle.COMPONENT_THICK 降级分支
 */
export function buildAdaptiveSheetOptions(
  title: string,
  _subtitle: string,
  env: WindowEnvState,
  immersiveEnabled: boolean,
  _accentHex: string,
  onClose: () => void,
  preferSideOnWide: boolean = false
): SheetOptions {
  const mat: uiMaterial.ImmersiveMaterial | undefined = MaterialManager.sheetMaterial(immersiveEnabled);
  const isWide: boolean = env.useDesktopSideBar;
  const targetType: SheetType = isWide
    ? (preferSideOnWide ? SheetType.SIDE : SheetType.CENTER)
    : SheetType.BOTTOM;

  const opts: SheetOptions = {
    title: { title: title },
    preferType: targetType,
    showClose: true,
    dragBar: !isWide,
    scrollSizeMode: ScrollSizeMode.CONTINUOUS,
    enableOutsideInteractive: false,
    onDisappear: () => onClose()
  };

  if (!isWide) {
    opts.detents = [SheetSize.MEDIUM, SheetSize.LARGE];
  } else if (!preferSideOnWide) {
    opts.width = Math.min(560, Math.max(420, env.windowWidthVp * 0.52));
    opts.height = Math.min(680, Math.max(440, env.windowHeightVp * 0.78));
  }

  if (mat !== undefined) {
    opts.systemMaterial = mat;
  } else {
    opts.blurStyle = BlurStyle.COMPONENT_THICK;
    const emptyMat: uiMaterial.Material | undefined = MaterialManager.controlMaterial(false);
    if (emptyMat !== undefined) {
      opts.systemMaterial = emptyMat;
    }
  }
  return opts;
}

/**
 * 首次启动引导页专用半模态参数工厂：
 * - 弹窗背景透明 + COMPONENT_ULTRA_THIN 极薄模糊，并显式关闭 ArkUI sheet 系统材质避免互斥覆盖
 * - 关闭系统默认标题栏与关闭按钮，交由内部 HdsNavigation 自定义左上角返回键与右侧 titleBar
 */
export function buildOnboardingSheetOptions(
  env: WindowEnvState,
  onWillDismiss: Callback<DismissSheetAction>,
  onDisappear: () => void
): SheetOptions {
  const isWide: boolean = env.useDesktopSideBar;
  const opts: SheetOptions = {
    preferType: isWide ? SheetType.CENTER : SheetType.BOTTOM,
    showClose: false,
    dragBar: false,
    backgroundColor: Color.Transparent,
    blurStyle: BlurStyle.COMPONENT_ULTRA_THIN,
    scrollSizeMode: ScrollSizeMode.CONTINUOUS,
    enableOutsideInteractive: false,
    onWillDismiss: onWillDismiss,
    onDisappear: onDisappear
  };

  const emptyMat: uiMaterial.Material | undefined = MaterialManager.controlMaterial(false);
  if (emptyMat !== undefined) {
    opts.systemMaterial = emptyMat;
  }

  if (!isWide) {
    opts.detents = [SheetSize.LARGE];
  } else {
    opts.width = Math.min(520, Math.max(440, env.windowWidthVp * 0.48));
    opts.height = Math.min(680, Math.max(540, env.windowHeightVp * 0.82));
  }
  return opts;
}
