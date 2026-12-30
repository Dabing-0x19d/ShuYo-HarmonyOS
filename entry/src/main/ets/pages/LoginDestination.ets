import { common } from '@kit.AbilityKit';
import { AppStorageV2, LengthMetrics } from '@kit.ArkUI';
import { HdsNavDestination, HdsNavDestinationTitleMode } from '@kit.UIDesignKit';
import { AppNavBridge } from '../common/AppNavBridge';
import { MaterialManager } from '../common/MaterialManager';
import { CARD_SHADOW } from '../common/ShuYoTheme';
import { WINDOW_ENV_KEY, WindowEnvState } from '../common/WindowEnvState';
import { ImmersiveSelect } from '../components/ImmersiveSelect';
import { SHUYO_STORE_KEY, ShuYoStore } from '../data/ShuYoDemoStore';
import { CampusSystemMode } from '../model/ShuYoModels';
import { AppPrefsService } from '../services/AppPrefsService';
import { ShuAuthService, ShuLoginOutcome, TwoStepMethodOption } from '../services/ShuAuthService';
import { ShuEportalService } from '../services/ShuEportalService';

@Builder
export function LoginDestinationBuilder() {
  LoginDestination({
    store: AppStorageV2.connect(ShuYoStore, SHUYO_STORE_KEY, () => new ShuYoStore()) as ShuYoStore,
    env: AppStorageV2.connect(WindowEnvState, WINDOW_ENV_KEY, () => new WindowEnvState()) as WindowEnvState,
    onNotify: (t: string, m: string) => AppNavBridge.notify(t, m)
  })
}

@ComponentV2
export struct LoginDestination {
  @Param @Require store: ShuYoStore;
  @Param @Require env: WindowEnvState;
  @Event onNotify: (title: string, msg: string) => void = () => {};

  private readonly scroller: Scroller = new Scroller();
  private navPathStack: NavPathStack | undefined = undefined;
  private readonly systemLabels: Array<string> = [
    AppPrefsService.str($r('app.string.system_undergrad')),
    AppPrefsService.str($r('app.string.system_graduate'))
  ];

  @Local username: string = '';
  @Local password: string = '';
  @Local verifyCode: string = '';
  @Local isSubmitting: boolean = false;
  @Local errorText: string = '';
  @Local needsTwoStep: boolean = false;
  @Local twoStepMethods: Array<TwoStepMethodOption> = [];
  @Local selectedMethodIndex: number = 0;
  @Local codeCooldownSec: number = 0;
  private cooldownTimerId: number = -1;

  aboutToAppear(): void {
    if (this.store.isLoggedIn && this.store.studentId.length > 0) {
      this.username = this.store.studentId;
    }
  }

  aboutToDisappear(): void {
    if (this.cooldownTimerId !== -1) {
      clearInterval(this.cooldownTimerId);
      this.cooldownTimerId = -1;
    }
  }

  private startCooldown(): void {
    if (this.cooldownTimerId !== -1) {
      clearInterval(this.cooldownTimerId);
    }
    this.codeCooldownSec = 60;
    this.cooldownTimerId = setInterval(() => {
      if (this.codeCooldownSec <= 1) {
        this.codeCooldownSec = 0;
        clearInterval(this.cooldownTimerId);
        this.cooldownTimerId = -1;
      } else {
        this.codeCooldownSec--;
      }
    }, 1000);
  }

  private currentMethodKey(): string {
    const opt: TwoStepMethodOption | undefined = this.twoStepMethods[this.selectedMethodIndex];
    return opt !== undefined ? opt.method : 'sms';
  }

  private methodLabels(): Array<string> {
    return this.twoStepMethods.map((m: TwoStepMethodOption) =>
      m.targetHint.length > 0 ? `${m.label} (${m.targetHint})` : m.label
    );
  }

  private async handleLoginSubmit(): Promise<void> {
    if (this.isSubmitting) {
      return;
    }
    this.errorText = '';
    this.isSubmitting = true;
    try {
      const res: ShuLoginOutcome = await ShuAuthService.startPasswordLogin(this.username, this.password);
      await this.handleOutcome(res);
    } finally {
      this.isSubmitting = false;
    }
  }

  private async handleSendCode(): Promise<void> {
    if (this.codeCooldownSec > 0 || this.isSubmitting) {
      return;
    }
    this.errorText = '';
    const res: ShuLoginOutcome = await ShuAuthService.sendTwoStepCode(this.currentMethodKey());
    if (res.status === 'error') {
      this.errorText = res.message;
    } else {
      this.startCooldown();
      this.onNotify(AppPrefsService.str($r('app.string.login_two_step_title')), res.message);
    }
  }

  private async handleVerifySubmit(): Promise<void> {
    if (this.isSubmitting || this.verifyCode.trim().length === 0) {
      return;
    }
    this.errorText = '';
    this.isSubmitting = true;
    try {
      const res: ShuLoginOutcome = await ShuAuthService.verifyTwoStepCode(
        this.currentMethodKey(),
        this.verifyCode
      );
      await this.handleOutcome(res);
    } finally {
      this.isSubmitting = false;
    }
  }

  private async handleOutcome(res: ShuLoginOutcome): Promise<void> {
    if (res.status === 'two_step') {
      this.needsTwoStep = true;
      this.twoStepMethods = res.twoStepMethods ?? [{ method: 'sms', label: AppPrefsService.str($r('app.string.login_sms_code')), targetHint: '' }];
      this.selectedMethodIndex = 0;
      this.onNotify(
        AppPrefsService.str($r('app.string.login_need_two_step_title')),
        AppPrefsService.str($r('app.string.login_need_two_step_msg'))
      );
      return;
    }
    if (res.status === 'success' && res.studentId !== undefined && res.accessToken !== undefined) {
      this.store.applyRealLogin(
        res.studentId,
        res.studentName ?? AppPrefsService.str($r('app.string.default_student_name')),
        res.accessToken,
        res.cardBalance,
        res.cardStatus,
        res.bills
      );
      const hostCtx: common.Context | undefined = this.getUIContext().getHostContext();
      await ShuEportalService.saveSession(hostCtx, this.store);
      this.onNotify(
        AppPrefsService.str($r('app.string.login_success_title')),
        AppPrefsService.fmt($r('app.string.login_success_sync_fmt'), this.store.studentName)
      );
      this.navPathStack?.pop();
      return;
    }
    this.errorText = res.message;
  }

  private async handleLogout(): Promise<void> {
    const hostCtx: common.Context | undefined = this.getUIContext().getHostContext();
    ShuAuthService.resetMemorySession();
    await ShuEportalService.clearSavedSession(hostCtx);
    this.store.logoutToDemo();
    this.needsTwoStep = false;
    this.password = '';
    this.verifyCode = '';
    this.onNotify(
      AppPrefsService.str($r('app.string.login_logged_out_title')),
      AppPrefsService.str($r('app.string.login_logged_out_msg'))
    );
    this.navPathStack?.pop();
  }

  build() {
    HdsNavDestination() {
      Scroll(this.scroller) {
        Column({ space: 14 }) {
          // 顶部品牌说明卡
          Row({ space: 14 }) {
            Stack() {
              SymbolGlyph($r('sys.symbol.graduationcap_fill'))
                .fontSize(26)
                .fontColor([Color.White])
            }
            .width(50)
            .height(50)
            .borderRadius($r('app.float.radius_item'))
            .backgroundColor(this.store.activeAccentHex)

            Column({ space: 4 }) {
              Text($r('app.string.login_sso_title'))
                .fontSize(17)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.text_primary'))
              Text(this.store.isLoggedIn
                ? $r('app.string.login_logged_in_fmt', this.store.studentName, this.store.studentId)
                : $r('app.string.login_sso_desc'))
                .fontSize(12)
                .fontColor($r('app.color.text_secondary'))
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
          }
          .width('100%')
          .padding(16)
          .borderRadius($r('app.float.radius_card'))
          .backgroundColor($r('app.color.card_bg'))
          .shadow(CARD_SHADOW)

          // 登录表单卡
          Column({ space: 12 }) {
            Row() {
              Text($r('app.string.login_system_label'))
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
              Blank()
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
                }
              })
            }
            .width('100%')

            TextInput({ text: this.username, placeholder: $r('app.string.login_id_placeholder') })
              .height(44)
              .type(InputType.Normal)
              .borderRadius($r('app.float.radius_item'))
              .backgroundColor($r('app.color.surface_subtle'))
              .fontColor($r('app.color.text_primary'))
              .onChange((val: string) => {
                this.username = val;
              })

            TextInput({ text: this.password, placeholder: $r('app.string.login_pwd_placeholder') })
              .height(44)
              .type(InputType.Password)
              .borderRadius($r('app.float.radius_item'))
              .backgroundColor($r('app.color.surface_subtle'))
              .fontColor($r('app.color.text_primary'))
              .onChange((val: string) => {
                this.password = val;
              })

            if (this.errorText.length > 0) {
              Text(this.errorText)
                .fontSize(12)
                .fontColor('#DC2626')
                .width('100%')
            }

            Button() {
              Row({ space: 8 }) {
                if (this.isSubmitting && !this.needsTwoStep) {
                  LoadingProgress().width(18).height(18).color(Color.White)
                }
                Text(this.isSubmitting && !this.needsTwoStep ? $r('app.string.login_submitting') : $r('app.string.login_submit_btn'))
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(Color.White)
              }
            }
            .width('100%')
            .height(44)
            .borderRadius($r('app.float.radius_pill'))
            .backgroundColor(this.store.activeAccentHex)
            .enabled(!this.isSubmitting)
            .onClick(() => {
              void this.handleLoginSubmit();
            })
          }
          .width('100%')
          .padding(16)
          .borderRadius($r('app.float.radius_card'))
          .backgroundColor($r('app.color.card_bg'))
          .shadow(CARD_SHADOW)

          // 二次验证卡（按需展开）
          if (this.needsTwoStep) {
            Column({ space: 12 }) {
              Row() {
                Text($r('app.string.login_two_step_header'))
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor($r('app.color.text_primary'))
                Blank()
                ImmersiveSelect({
                  options: this.methodLabels(),
                  selectedIndex: this.selectedMethodIndex,
                  accentHex: this.store.activeAccentHex,
                  immersiveEnabled: this.store.immersiveEnabled,
                  isDark: this.env.isDarkMode,
                  compact: true,
                  onSelectIndex: (idx: number) => {
                    this.selectedMethodIndex = idx;
                  }
                })
              }
              .width('100%')

              Row({ space: 10 }) {
                TextInput({ text: this.verifyCode, placeholder: $r('app.string.login_code_placeholder') })
                  .height(44)
                  .type(InputType.Number)
                  .layoutWeight(1)
                  .borderRadius($r('app.float.radius_item'))
                  .backgroundColor($r('app.color.surface_subtle'))
                  .fontColor($r('app.color.text_primary'))
                  .onChange((val: string) => {
                    this.verifyCode = val;
                  })

                Button(this.codeCooldownSec > 0 ? `${this.codeCooldownSec}s` : $r('app.string.login_send_code'))
                  .height(44)
                  .borderRadius($r('app.float.radius_item'))
                  .backgroundColor($r('app.color.surface_subtle'))
                  .fontColor(this.store.activeAccentHex)
                  .enabled(this.codeCooldownSec === 0)
                  .onClick(() => {
                    void this.handleSendCode();
                  })
              }
              .width('100%')

              Button(this.isSubmitting ? $r('app.string.login_verifying') : $r('app.string.login_confirm_code_btn'))
                .width('100%')
                .height(44)
                .borderRadius($r('app.float.radius_pill'))
                .backgroundColor(this.store.activeAccentHex)
                .fontColor(Color.White)
                .enabled(!this.isSubmitting && this.verifyCode.trim().length > 0)
                .onClick(() => {
                  void this.handleVerifySubmit();
                })
            }
            .width('100%')
            .padding(16)
            .borderRadius($r('app.float.radius_card'))
            .backgroundColor($r('app.color.card_bg'))
            .shadow(CARD_SHADOW)
          }

          if (this.store.isLoggedIn) {
            Button($r('app.string.login_logout_btn'))
              .width('100%')
              .height(42)
              .borderRadius($r('app.float.radius_pill'))
              .backgroundColor($r('app.color.card_bg'))
              .fontColor('#DC2626')
              .shadow(CARD_SHADOW)
              .onClick(() => {
                void this.handleLogout();
              })
          }

          Text($r('app.string.login_privacy_note'))
            .fontSize(12)
            .fontColor($r('app.color.text_tertiary'))
            .lineHeight(18)
            .width('100%')
            .padding({ left: 4, right: 4 })
        }
        .width('100%')
        .constraintSize({ maxWidth: this.env.contentMaxWidth })
        .padding({
          top: this.env.topAvoidPadding,
          bottom: this.env.bottomAvoidPadding,
          left: this.env.horizontalPadding,
          right: this.env.horizontalPadding
        })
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
          mainTitle: $r('app.string.sheet_login_title')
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
