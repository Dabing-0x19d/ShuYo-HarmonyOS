import { common } from '@kit.AbilityKit';
import { CARD_SHADOW } from '../common/ShuYoTheme';
import { ImmersiveSelect } from '../components/ImmersiveSelect';
import { ShuYoStore } from '../data/ShuYoDemoStore';
import { CampusSystemMode } from '../model/ShuYoModels';
import { AppPrefsService } from '../services/AppPrefsService';
import { CampusOpenDataSync } from '../services/CampusOpenDataSync';
import { ShuAuthService, ShuLoginOutcome, TwoStepMethodOption } from '../services/ShuAuthService';
import { ShuEportalService } from '../services/ShuEportalService';
import { ShuSessionJar } from '../services/ShuSessionJar';
import { ShuYoBackendService } from '../services/ShuYoBackendService';
import { ShuLoginQrPane } from './ShuLoginQrPane';

/**
 * 上海大学统一身份认证沉浸弹窗（bindSheet）：
 * - 组合企微扫码面板（ShuLoginQrPane）与账密/二次验证表单
 * - 登录成功后实时同步真实学号、姓名与校园卡并持久化至本机沙箱
 */
@ComponentV2
export struct ShuLoginSheetContent {
  @Param @Require store: ShuYoStore;
  @Param @Require isDark: boolean;
  @Event onLoginSuccess: () => void = () => {};
  @Event onNotify: (title: string, msg: string) => void = () => {};

  @Local loginMode: number = 0; // 0 = 学号密码登录（默认秒开），1 = 企业微信扫码登录（按需拉取二维码）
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

  private async handlePasswordLogin(): Promise<void> {
    if (this.isSubmitting) {
      return;
    }
    this.errorText = '';
    this.isSubmitting = true;
    try {
      const res: ShuLoginOutcome = await ShuAuthService.startPasswordLogin(this.username, this.password);
      await this.commitLoginOutcome(res);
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

  private async handleVerifyCode(): Promise<void> {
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
      await this.commitLoginOutcome(res);
    } finally {
      this.isSubmitting = false;
    }
  }

  private async commitLoginOutcome(res: ShuLoginOutcome): Promise<void> {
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
      void CampusOpenDataSync.syncAfterLogin(this.store, hostCtx);
      this.onNotify(
        AppPrefsService.str($r('app.string.login_success_title')),
        AppPrefsService.fmt($r('app.string.login_sheet_syncing_all'), this.store.studentName)
      );
      this.onLoginSuccess();
      return;
    }
    this.errorText = res.message;
  }

  private async handleLogout(): Promise<void> {
    const hostCtx: common.Context | undefined = this.getUIContext().getHostContext();
    ShuAuthService.resetMemorySession();
    await Promise.all([
      ShuEportalService.clearSavedSession(hostCtx),
      ShuSessionJar.clearAll(hostCtx),
      ShuYoBackendService.signOutStudentSession()
    ]);
    this.store.logoutToDemo();
    this.password = '';
    this.verifyCode = '';
    this.needsTwoStep = false;
    this.onNotify(
      AppPrefsService.str($r('app.string.login_logged_out_title')),
      AppPrefsService.str($r('app.string.login_sheet_demo_back'))
    );
    this.onLoginSuccess();
  }

  @Builder
  private modeTabPill(label: ResourceStr, modeIdx: number, sym: Resource) {
    Row({ space: 6 }) {
      SymbolGlyph(sym)
        .fontSize(15)
        .fontColor([this.loginMode === modeIdx ? Color.White : $r('app.color.text_secondary')])
      Text(label)
        .fontSize(13)
        .fontWeight(this.loginMode === modeIdx ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(this.loginMode === modeIdx ? Color.White : $r('app.color.text_secondary'))
    }
    .layoutWeight(1)
    .height(38)
    .justifyContent(FlexAlign.Center)
    .borderRadius($r('app.float.radius_pill'))
    .backgroundColor(this.loginMode === modeIdx ? this.store.activeAccentHex : Color.Transparent)
    .onClick(() => {
      this.loginMode = modeIdx;
    })
  }

  build() {
    Scroll() {
      Column({ space: 14 }) {
        // 顶部身份状态卡
        Row({ space: 12 }) {
          Stack() {
            SymbolGlyph($r('sys.symbol.graduationcap_fill'))
              .fontSize(24)
              .fontColor([Color.White])
          }
          .width(46)
          .height(46)
          .borderRadius($r('app.float.radius_item'))
          .backgroundColor(this.store.activeAccentHex)

          Column({ space: 3 }) {
            Text(this.store.isLoggedIn ? `${this.store.studentName}（${this.store.studentId}）` : $r('app.string.login_sso_title'))
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_primary'))
            Text(this.store.isLoggedIn
              ? $r('app.string.login_sheet_bal_fmt', this.store.campusCardBalance.toFixed(2))
              : $r('app.string.login_sheet_subtitle'))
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

        // 双模式切换胶囊（账密第一项秒开，企微扫码第二项按需加载）
        Row({ space: 6 }) {
          this.modeTabPill($r('app.string.login_sheet_id_mode'), 0, $r('sys.symbol.ohos_lock'))
          this.modeTabPill($r('app.string.login_sheet_qr_mode'), 1, $r('sys.symbol.qrcode'))
        }
        .width('100%')
        .padding(4)
        .borderRadius($r('app.float.radius_card'))
        .backgroundColor($r('app.color.sheet_card_bg'))
        .shadow(CARD_SHADOW)

        if (this.loginMode === 1) {
          ShuLoginQrPane({
            accentHex: this.store.activeAccentHex,
            onAuthorized: (outcome: ShuLoginOutcome) => {
              void this.commitLoginOutcome(outcome);
            },
            onNotify: (t: string, m: string) => this.onNotify(t, m)
          })
        } else {
          // 账密 + 二次验证卡片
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
                isDark: this.isDark,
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
            .padding({ top: 2, bottom: 2 })
            .clip(false)

            TextInput({ text: this.username, placeholder: $r('app.string.login_id_placeholder') })
              .height(44)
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

            if (this.needsTwoStep) {
              Row() {
                Text($r('app.string.login_sheet_method'))
                  .fontSize(13)
                  .fontColor($r('app.color.text_secondary'))
                Blank()
                ImmersiveSelect({
                  options: this.methodLabels(),
                  selectedIndex: this.selectedMethodIndex,
                  accentHex: this.store.activeAccentHex,
                  immersiveEnabled: this.store.immersiveEnabled,
                  isDark: this.isDark,
                  compact: true,
                  onSelectIndex: (idx: number) => {
                    this.selectedMethodIndex = idx;
                  }
                })
              }
              .width('100%')

              Row({ space: 8 }) {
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
                Button(this.codeCooldownSec > 0 ? `${this.codeCooldownSec}s` : $r('app.string.login_sheet_send'))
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
                  void this.handleVerifyCode();
                })
            } else {
              Button() {
                Row({ space: 8 }) {
                  if (this.isSubmitting) {
                    LoadingProgress().width(18).height(18).color(Color.White)
                  }
                  Text(this.isSubmitting ? $r('app.string.login_submitting') : $r('app.string.login_submit_btn'))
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
                void this.handlePasswordLogin();
              })
            }
          }
          .width('100%')
          .padding(16)
          .borderRadius($r('app.float.radius_card'))
          .backgroundColor($r('app.color.sheet_card_bg'))
          .shadow(CARD_SHADOW)
        }

        if (this.store.isLoggedIn) {
          Button($r('app.string.login_logout_btn'))
            .width('100%')
            .height(42)
            .borderRadius($r('app.float.radius_pill'))
            .backgroundColor($r('app.color.sheet_card_bg'))
            .fontColor('#DC2626')
            .shadow(CARD_SHADOW)
            .onClick(() => {
              void this.handleLogout();
            })
        }

        Text($r('app.string.login_sheet_privacy'))
          .fontSize(11)
          .fontColor($r('app.color.text_tertiary'))
          .textAlign(TextAlign.Center)
          .width('100%')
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
}
