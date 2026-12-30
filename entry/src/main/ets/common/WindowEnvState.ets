import { window } from '@kit.ArkUI';

export enum WidthBreakpoint {
  SM = 'sm',
  MD = 'md',
  LG = 'lg'
}

export const WINDOW_ENV_KEY: string = 'shuyo_window_env_state';

/**
 * 全局窗口沉浸、安全区避让、PC/2in1 自由窗口三键区与响应式断点状态。
 * 通过 AppStorageV2 在整个应用生命周期内共享，窗口与无障碍状态变化时响应式刷新 UI。
 */
@ObservedV2
export class WindowEnvState {
  @Trace windowWidthVp: number = 390;
  @Trace windowHeightVp: number = 844;
  @Trace widthBreakpoint: WidthBreakpoint = WidthBreakpoint.SM;

  // 系统栏与挖孔合并后的四边避让（单位：vp）
  @Trace topInsetVp: number = 38;
  @Trace bottomInsetVp: number = 28;
  @Trace leftInsetVp: number = 0;
  @Trace rightInsetVp: number = 0;

  // 独立保存底部导航条高度与状态栏高度
  @Trace statusBarHeightVp: number = 38;
  @Trace navIndicatorHeightVp: number = 28;
  @Trace keyboardHeightVp: number = 0;

  // PC / 2in1 自由窗口与三键区避让（TitleButtonRect 原生单位即为 vp）
  @Trace windowStatus: window.WindowStatusType = window.WindowStatusType.FULL_SCREEN;
  @Trace isFreeformDecorHidden: boolean = false;
  @Trace titleButtonRightVp: number = 0;
  @Trace titleButtonHeightVp: number = 40;
  @Trace is2in1OrDesktop: boolean = false;

  // 深浅色与减弱动画状态
  @Trace isDarkMode: boolean = false;
  @Trace isAnimationReduced: boolean = false;

  // 桌面卡片 / 代理提醒 / 实况窗 / 推送通知 router 跳转参数
  @Trace pendingScheduleMode: string = '';
  @Trace pendingScheduleSeq: number = 0;
  @Trace pendingRoute: string = '';
  @Trace pendingRouteSeq: number = 0;

  get isCompact(): boolean {
    return this.widthBreakpoint === WidthBreakpoint.SM;
  }

  get isMedium(): boolean {
    return this.widthBreakpoint === WidthBreakpoint.MD;
  }

  get isExpanded(): boolean {
    return this.widthBreakpoint === WidthBreakpoint.LG;
  }

  get isFloatingWindow(): boolean {
    return this.windowStatus === window.WindowStatusType.FLOATING;
  }

  get useDesktopSideBar(): boolean {
    return this.widthBreakpoint === WidthBreakpoint.LG || (this.is2in1OrDesktop && this.windowWidthVp >= 720);
  }

  get contentMaxWidth(): number {
    if (this.windowWidthVp >= 1280) {
      return 1120;
    }
    if (this.windowWidthVp >= 840) {
      return 920;
    }
    return this.windowWidthVp;
  }

  get horizontalPadding(): number {
    if (this.widthBreakpoint === WidthBreakpoint.LG) {
      return 24;
    }
    if (this.widthBreakpoint === WidthBreakpoint.MD) {
      return 20;
    }
    return 16;
  }

  get floatingTabBottomMargin(): number {
    if (this.isFloatingWindow && this.widthBreakpoint === WidthBreakpoint.SM) {
      return 12;
    }
    return this.navIndicatorHeightVp > 0 ? this.navIndicatorHeightVp : 16;
  }

  get scrollBottomReserve(): number {
    if (this.useDesktopSideBar) {
      return Math.max(24, this.bottomInsetVp + 16);
    }
    return this.floatingTabBottomMargin + 84;
  }

  get effectiveTitleEndPadding(): number {
    if (this.isFreeformDecorHidden && this.titleButtonRightVp > 0) {
      return this.titleButtonRightVp + 12;
    }
    return this.horizontalPadding;
  }

  get topAvoidPadding(): number {
    if (this.isFreeformDecorHidden && this.topInsetVp <= 0) {
      return 64;
    }
    const safeTop: number = this.topInsetVp > 0 ? this.topInsetVp : 38;
    return safeTop + 58;
  }

  get bottomAvoidPadding(): number {
    if (this.useDesktopSideBar) {
      return Math.max(32, this.bottomInsetVp + 24);
    }
    return this.bottomInsetVp + 116;
  }

  updateSize(widthVp: number, heightVp: number): void {
    this.windowWidthVp = Math.max(320, widthVp);
    this.windowHeightVp = Math.max(320, heightVp);
    if (this.windowWidthVp >= 840) {
      this.widthBreakpoint = WidthBreakpoint.LG;
    } else if (this.windowWidthVp >= 600) {
      this.widthBreakpoint = WidthBreakpoint.MD;
    } else {
      this.widthBreakpoint = WidthBreakpoint.SM;
    }
  }
}
