import { AbilityConstant, Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { accessibility } from '@kit.AccessibilityKit';
import { AppStorageV2, window } from '@kit.ArkUI';
import { BusinessError, deviceInfo } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { WINDOW_ENV_KEY, WindowEnvState } from '../common/WindowEnvState';
import { SHUYO_STORE_KEY, ShuYoStore } from '../data/ShuYoDemoStore';
import { AppPrefsService } from '../services/AppPrefsService';
import { LiveViewService } from '../services/LiveViewService';
import { PushNotificationService } from '../services/PushNotificationService';

const DOMAIN = 0x0000;
const TAG = 'EntryAbility';

/**
 * TODO(PushKit / 代理提醒 / 实况窗 — 待 AGC 审核通过后统一接入):
 *
 * 一、Push Kit 远程推送（已在 AGC 申请以下两项自分类权益）：
 *   1. SUBSCRIPTION（订阅）：已关注的具体学院/部门官方公告更新提醒（对应 shuyo.work/announcements/v1/manifest.json）
 *   2. WORK（工作事项提醒）：用户主动开启的课前上课提醒、图书馆座位预约签到提醒、反馈工单处理提醒
 *   审核通过（生效后 5 分钟）接入步骤：
 *   - 在 DevEco Studio 重新签名（更新包含 Push 权益的调试/发布 Profile），避免 getToken 报 1000900012。
 *   - 在 onCreate 中接入 @kit.PushKit（pushService.getToken()）获取并上报/展示 Push Token，监听 tokenUpdate。
 *   - 接入 @kit.NotificationKit（notificationManager.requestEnableNotification）引导用户开启系统通知权限。
 *   - 在 module.json5 的 EntryAbility.skills 中补充独立项 { "actions": ["action.ohos.push.listener"] }，处理点击推送 Want 跳转。
 *   - 在公告关注源管理（AnnouncementSheet.ets）中按华为订阅规范：推送开关默认关闭、开启时弹出二次确认框。
 *
 * 二、代理提醒（@kit.BackgroundTasksKit · reminderAgentManager）：
 *   - 在 module.json5 声明权限 ohos.permission.PUBLISH_AGENT_REMINDER。
 *   - 将课程详情页「上课提醒」开关（CourseDetailSheet.ets）持久化到本地，并按周次/节次注册/取消系统日历代理提醒（ReminderRequestCalendar），支持杀后台准点提醒。
 *   - 同步支持图书馆预约待签到前定时代理提醒。
 *
 * 三、实况窗（@kit.LiveViewKit · liveViewManager）：
 *   - 需在 AGC 开通实况窗权益（云端更新实况窗依赖已开通的 Push Kit 权益）。
 *   - 上课实况窗：课前倒计时与上课中胶囊/卡片展示当前课程名、教室与剩余时间。
 *   - 图书馆实况窗：预约待签到倒计时与入座使用中状态卡片（含快捷签到/退座入口）。
 */
export default class EntryAbility extends UIAbility {
  private mainWindow: window.Window | undefined = undefined;
  private envState: WindowEnvState = new WindowEnvState();
  private lastSystemBarThemeKey: string = '';
  private originalDecorVisible: boolean = true;
  private decorModified: boolean = false;

  // 具名回调，确保销毁时精准注销
  private readonly onAvoidAreaChangeCallback = (data: window.AvoidAreaOptions): void => {
    this.syncAvoidAreas();
    if (data.type === window.AvoidAreaType.TYPE_KEYBOARD) {
      const uiCtx = this.getUiContextSafe();
      if (uiCtx !== undefined) {
        this.envState.keyboardHeightVp = uiCtx.px2vp(data.area.bottomRect.height);
      }
    }
  };

  private readonly onWindowSizeChangeCallback = (size: window.Size): void => {
    const uiCtx = this.getUiContextSafe();
    if (uiCtx !== undefined) {
      this.envState.updateSize(uiCtx.px2vp(size.width), uiCtx.px2vp(size.height));
      this.syncAvoidAreas();
      this.syncFreeformDecor();
    }
  };

  private readonly onWindowStatusDidChangeCallback = (status: window.WindowStatusType): void => {
    this.envState.windowStatus = status;
    this.syncFreeformDecor();
    this.syncAvoidAreas();
  };

  private readonly onTitleButtonRectChangeCallback = (rect: window.TitleButtonRect): void => {
    // TitleButtonRect 的 width 与 right 原生即为 vp，切勿再次调用 px2vp
    this.envState.titleButtonRightVp = Math.max(0, rect.width + rect.right);
    this.envState.titleButtonHeightVp = rect.height > 0 ? rect.height : 40;
  };

  private readonly onAnimationReduceChangeCallback = (enabled: boolean): void => {
    this.envState.isAnimationReduced = enabled;
  };

  onCreate(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    AppPrefsService.bindContext(this.context);
    PushNotificationService.init(this);
    this.handleWidgetWant(want);
    this.envState.isDarkMode =
      this.context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    this.envState.is2in1OrDesktop = deviceInfo.deviceType === '2in1' || deviceInfo.deviceType === 'tablet';

    try {
      this.envState.isAnimationReduced = accessibility.isAnimationReduceEnabledSync();
      accessibility.onAnimationReduceStateChange(this.onAnimationReduceChangeCallback);
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'Animation reduce listener skipped: %{private}s', JSON.stringify(err));
    }
  }

  onNewWant(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    this.handleWidgetWant(want);
  }

  private handleWidgetWant(want: Want): void {
    try {
      let targetTab: string = '';
      let mode: string = 'grid';
      let targetRoute: string = '';

      const rawParams: Object | undefined = want.parameters?.['params'];
      if (typeof rawParams === 'string' && rawParams.length > 0) {
        const parsed: Record<string, Object> = JSON.parse(rawParams) as Record<string, Object>;
        targetTab = typeof parsed['targetTab'] === 'string' ? parsed['targetTab'] as string : '';
        mode = typeof parsed['scheduleMode'] === 'string' ? parsed['scheduleMode'] as string : 'grid';
        targetRoute = typeof parsed['targetRoute'] === 'string' ? parsed['targetRoute'] as string : '';
      } else {
        const topTab: Object | undefined = want.parameters?.['targetTab'];
        const topRoute: Object | undefined = want.parameters?.['targetRoute'];
        if (typeof topTab === 'string') {
          targetTab = topTab;
        }
        if (typeof topRoute === 'string') {
          targetRoute = topRoute;
        }
      }

      if (targetTab.length === 0 && targetRoute.length === 0) {
        return;
      }

      const connected: WindowEnvState = AppStorageV2.connect(
        WindowEnvState,
        WINDOW_ENV_KEY,
        () => this.envState
      ) as WindowEnvState;
      this.envState = connected;

      if (targetTab === 'schedule') {
        this.envState.pendingScheduleMode = mode === 'list' ? 'list' : 'grid';
        this.envState.pendingScheduleSeq++;
      } else if (targetRoute.length > 0) {
        this.envState.pendingRoute = targetRoute;
        this.envState.pendingRouteSeq++;
      } else if (targetTab === 'reminder' || targetTab === 'home') {
        this.envState.pendingRoute = `tab:${targetTab}`;
        this.envState.pendingRouteSeq++;
      }
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'handleWidgetWant failed: %{private}s', JSON.stringify(err));
    }
  }

  onForeground(): void {
    try {
      const store: ShuYoStore | undefined = AppStorageV2.connect(
        ShuYoStore,
        SHUYO_STORE_KEY,
        () => new ShuYoStore()
      ) as ShuYoStore | undefined;
      if (store !== undefined && (store.liveViewEnabled || store.libraryLiveViewEnabled)) {
        void LiveViewService.syncAll(this.context, store);
      }
    } catch (_e) {
      // ignore
    }
  }

  onConfigurationUpdate(newConfig: Configuration): void {
    const dark: boolean = newConfig.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    this.envState.isDarkMode = dark;
    this.applySystemBarStyle(dark);
    this.syncFreeformDecor();
  }

  onDestroy(): void {
    PushNotificationService.destroy();
    LiveViewService.stopForegroundRefresh();
    try {
      accessibility.offAnimationReduceStateChange(this.onAnimationReduceChangeCallback);
    } catch (_err) {
      // ignore
    }
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    try {
      const savedMode: number = AppPrefsService.readSavedColorModeSync(this.context);
      AppPrefsService.applyColorMode(this.context, savedMode);
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'Failed to set colorMode: %{private}s', JSON.stringify(err));
    }

    windowStage.loadContent('pages/Index', (err: BusinessError) => {
      if (err.code) {
        hilog.error(DOMAIN, TAG, 'Failed to load content: %{private}s', JSON.stringify(err));
        return;
      }
      this.setupWindowImmersion(windowStage);
    });
  }

  onWindowStageDestroy(): void {
    this.cleanupWindowListeners();
  }

  private setupWindowImmersion(windowStage: window.WindowStage): void {
    windowStage.getMainWindow().then((win: window.Window) => {
      this.mainWindow = win;
      // 绑定共享状态到 AppStorageV2，供全部页面与组件响应式读取
      const connected: WindowEnvState = AppStorageV2.connect(
        WindowEnvState,
        WINDOW_ENV_KEY,
        () => this.envState
      ) as WindowEnvState;
      this.envState = connected;
      this.envState.isDarkMode =
        this.context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
      this.envState.is2in1OrDesktop = deviceInfo.deviceType === '2in1' || deviceInfo.deviceType === 'tablet';

      // 全屏沉浸布局（所有页面统一全屏沉浸，配合安全区精准避让）
      win.setWindowLayoutFullScreen(true).then(() => {
        this.applySystemBarStyle(this.envState.isDarkMode);
        this.syncWindowMetrics();
        this.syncAvoidAreas();
        this.syncFreeformDecor();
        this.registerWindowListeners(win);
      }).catch((e: BusinessError) => {
        hilog.error(DOMAIN, TAG, 'setWindowLayoutFullScreen failed: %{private}s', JSON.stringify(e));
        this.syncWindowMetrics();
        this.syncAvoidAreas();
        this.registerWindowListeners(win);
      });
    }).catch((e: BusinessError) => {
      hilog.error(DOMAIN, TAG, 'getMainWindow failed: %{private}s', JSON.stringify(e));
    });
  }

  private registerWindowListeners(win: window.Window): void {
    try {
      win.on('avoidAreaChange', this.onAvoidAreaChangeCallback);
    } catch (_e) { /* ignore */ }
    try {
      win.on('windowSizeChange', this.onWindowSizeChangeCallback);
    } catch (_e) { /* ignore */ }
    try {
      win.on('windowStatusDidChange', this.onWindowStatusDidChangeCallback);
    } catch (_e) { /* ignore */ }
    try {
      win.on('windowTitleButtonRectChange', this.onTitleButtonRectChangeCallback);
    } catch (_e) { /* ignore */ }
  }

  private cleanupWindowListeners(): void {
    const win = this.mainWindow;
    if (win === undefined) {
      return;
    }
    try {
      win.off('avoidAreaChange', this.onAvoidAreaChangeCallback);
    } catch (_e) { /* ignore */ }
    try {
      win.off('windowSizeChange', this.onWindowSizeChangeCallback);
    } catch (_e) { /* ignore */ }
    try {
      win.off('windowStatusDidChange', this.onWindowStatusDidChangeCallback);
    } catch (_e) { /* ignore */ }
    try {
      win.off('windowTitleButtonRectChange', this.onTitleButtonRectChangeCallback);
    } catch (_e) { /* ignore */ }

    if (this.decorModified) {
      try {
        win.setWindowDecorVisible(this.originalDecorVisible ? true : false);
      } catch (_e) { /* ignore */ }
      this.decorModified = false;
    }
    this.mainWindow = undefined;
  }

  private getUiContextSafe(): UIContext | undefined {
    try {
      return this.mainWindow?.getUIContext();
    } catch (_e) {
      return undefined;
    }
  }

  private syncWindowMetrics(): void {
    const win = this.mainWindow;
    const uiCtx = this.getUiContextSafe();
    if (win === undefined || uiCtx === undefined) {
      return;
    }
    try {
      const props = win.getWindowProperties();
      this.envState.updateSize(
        uiCtx.px2vp(props.windowRect.width),
        uiCtx.px2vp(props.windowRect.height)
      );
    } catch (_e) { /* ignore */ }
    try {
      this.envState.windowStatus = win.getWindowStatus();
    } catch (_e) { /* ignore */ }
  }

  private syncAvoidAreas(): void {
    const win = this.mainWindow;
    const uiCtx = this.getUiContextSafe();
    if (win === undefined || uiCtx === undefined) {
      return;
    }
    try {
      const props = win.getWindowProperties();
      const winW: number = props.windowRect.width;
      const winH: number = props.windowRect.height;

      const sysArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      const navArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      const cutoutArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_CUTOUT);

      const sysTopPx: number = sysArea.topRect.height > 0 ? sysArea.topRect.top + sysArea.topRect.height : 0;
      const cutoutTopPx: number = cutoutArea.topRect.height > 0 ? cutoutArea.topRect.top + cutoutArea.topRect.height : 0;
      const topPx: number = Math.max(sysTopPx, cutoutTopPx);

      const navBottomPx: number = navArea.bottomRect.height > 0
        ? Math.max(navArea.bottomRect.height, winH - navArea.bottomRect.top)
        : 0;
      const cutoutBottomPx: number = cutoutArea.bottomRect.height > 0
        ? Math.max(0, winH - cutoutArea.bottomRect.top)
        : 0;
      const bottomPx: number = Math.max(navBottomPx, cutoutBottomPx);

      const leftPx: number = cutoutArea.leftRect.width > 0
        ? cutoutArea.leftRect.left + cutoutArea.leftRect.width
        : 0;
      const rightPx: number = cutoutArea.rightRect.width > 0
        ? Math.max(0, winW - cutoutArea.rightRect.left)
        : 0;

      this.envState.statusBarHeightVp = uiCtx.px2vp(sysTopPx);
      this.envState.navIndicatorHeightVp = uiCtx.px2vp(navBottomPx);
      this.envState.topInsetVp = uiCtx.px2vp(topPx);
      this.envState.bottomInsetVp = uiCtx.px2vp(bottomPx);
      this.envState.leftInsetVp = uiCtx.px2vp(leftPx);
      this.envState.rightInsetVp = uiCtx.px2vp(rightPx);
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'syncAvoidAreas failed: %{private}s', JSON.stringify(err));
    }
  }

  /**
   * PC / 2in1 及自由多窗模式下隐藏系统标题栏装饰并保留右上角三键热区，
   * 同步读取 TitleButtonRect（单位 vp）用于自绘标题栏右侧避让。
   */
  private syncFreeformDecor(): void {
    const win = this.mainWindow;
    if (win === undefined) {
      return;
    }
    const shouldHideDecor: boolean =
      deviceInfo.deviceType === '2in1' ||
      this.envState.windowStatus === window.WindowStatusType.FLOATING ||
      this.envState.windowStatus === window.WindowStatusType.MAXIMIZE;

    if (!shouldHideDecor) {
      if (this.decorModified) {
        try {
          win.setWindowDecorVisible(true);
        } catch (_e) { /* ignore */ }
        this.decorModified = false;
      }
      this.envState.isFreeformDecorHidden = false;
      this.envState.titleButtonRightVp = 0;
      return;
    }

    try {
      win.setWindowDecorHeight(56);
      win.setWindowDecorVisible(false);
      this.decorModified = true;
      this.envState.isFreeformDecorHidden = true;

      const rect: window.TitleButtonRect = win.getTitleButtonRect();
      this.envState.titleButtonRightVp = Math.max(0, rect.width + rect.right);
      this.envState.titleButtonHeightVp = rect.height > 0 ? rect.height : 40;
    } catch (_err) {
      // 若设备不支持隐藏窗口装饰，安全回滚
      if (this.decorModified) {
        try {
          win.setWindowDecorVisible(this.originalDecorVisible);
        } catch (_e) { /* ignore */ }
        this.decorModified = false;
      }
      this.envState.isFreeformDecorHidden = false;
      this.envState.titleButtonRightVp = 0;
    }
  }

  private applySystemBarStyle(isDark: boolean): void {
    const win = this.mainWindow;
    if (win === undefined) {
      return;
    }
    const themeKey: string = isDark ? 'dark' : 'light';
    if (themeKey === this.lastSystemBarThemeKey) {
      return;
    }
    this.lastSystemBarThemeKey = themeKey;
    try {
      win.setWindowSystemBarProperties({
        statusBarColor: '#00000000',
        navigationBarColor: '#00000000',
        statusBarContentColor: isDark ? '#FFFFFFFF' : '#FF111827',
        navigationBarContentColor: isDark ? '#FFFFFFFF' : '#FF111827'
      }).catch((_e: BusinessError) => {
        this.lastSystemBarThemeKey = '';
      });
    } catch (_e) {
      this.lastSystemBarThemeKey = '';
    }
  }
}
