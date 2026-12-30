import { common } from '@kit.AbilityKit';
import { CARD_SHADOW } from '../common/ShuYoTheme';
import { AppPrefsService } from '../services/AppPrefsService';
import { QrPhotoSaveHelper, QrSaveAndOpenResult } from '../services/QrPhotoSaveHelper';
import { ShuLoginOutcome } from '../services/ShuAuthService';
import { WeComPollResult, WeComQrAuthService, WeComQrSessionInfo } from '../services/WeComQrAuthService';

const QR_CARD_SNAPSHOT_ID = 'wecom_qr_card_snapshot';

/**
 * 上海大学企业微信扫码登录面板（独立拆分，保持单文件精简）：
 * - 生成官方 confirm2 二维码并长轮询扫码状态
 * - 通过鸿蒙安全控件 SaveButton 一键保存二维码到相册并拉起企业微信，支持「扫一扫 → 相册」确认登录
 */
@ComponentV2
export struct ShuLoginQrPane {
  @Param @Require accentHex: string;
  @Event onAuthorized: (outcome: ShuLoginOutcome) => void = () => {};
  @Event onNotify: (title: string, msg: string) => void = () => {};

  @Local qrSession: WeComQrSessionInfo | undefined = undefined;
  @Local qrStatus: string = 'loading'; // 'loading' | 'waiting' | 'scanned' | 'redeeming' | 'expired' | 'error'
  @Local qrHintText: string = AppPrefsService.str($r('app.string.qr_fetching'));
  @Local isSavingQr: boolean = false;
  private pollActive: boolean = false;
  private pollSeq: number = 0;

  aboutToAppear(): void {
    void this.refreshQrCode();
  }

  aboutToDisappear(): void {
    this.pollActive = false;
    this.pollSeq++;
  }

  private async refreshQrCode(): Promise<void> {
    const seq: number = ++this.pollSeq;
    this.pollActive = true;
    this.qrSession = undefined;
    this.qrStatus = 'loading';
    this.qrHintText = AppPrefsService.str($r('app.string.qr_fetching'));
    const info: WeComQrSessionInfo | undefined = await WeComQrAuthService.startQrSession();
    if (seq !== this.pollSeq || !this.pollActive) {
      return;
    }
    if (info === undefined) {
      this.qrStatus = 'error';
      this.qrHintText = AppPrefsService.str($r('app.string.qr_load_failed'));
      return;
    }
    this.qrSession = info;
    this.qrStatus = 'waiting';
    this.qrHintText = AppPrefsService.str($r('app.string.qr_scan_hint'));
    void this.runPollLoop(info, seq);
  }

  private async runPollLoop(info: WeComQrSessionInfo, seq: number): Promise<void> {
    const deadline: number = Date.now() + 90000;
    while (this.pollActive && seq === this.pollSeq && Date.now() < deadline) {
      const res: WeComPollResult = await WeComQrAuthService.pollOnce(info.key);
      if (!this.pollActive || seq !== this.pollSeq) {
        return;
      }
      if (res.status === 'scanned') {
        this.qrStatus = 'scanned';
        this.qrHintText = AppPrefsService.str($r('app.string.qr_scanned'));
      } else if (res.status === 'succeeded' && res.authCode.length > 0) {
        this.qrStatus = 'redeeming';
        this.qrHintText = AppPrefsService.str($r('app.string.qr_confirmed'));
        const outcome: ShuLoginOutcome = await WeComQrAuthService.redeemToEportal(res.authCode, info.state);
        if (!this.pollActive || seq !== this.pollSeq) {
          return;
        }
        if (outcome.status === 'success') {
          this.pollActive = false;
          this.onAuthorized(outcome);
          return;
        }
        this.qrStatus = 'error';
        this.qrHintText = outcome.message;
        return;
      } else if (res.status === 'expired') {
        this.qrStatus = 'expired';
        this.qrHintText = AppPrefsService.str($r('app.string.qr_expired'));
        return;
      }
      await new Promise<void>((resolve) => {
        setTimeout(() => resolve(), this.qrStatus === 'scanned' ? 500 : 1000);
      });
    }
    if (this.pollActive && seq === this.pollSeq && this.qrStatus !== 'redeeming') {
      this.qrStatus = 'expired';
      this.qrHintText = AppPrefsService.str($r('app.string.qr_timeout'));
    }
  }

  private async handleSaveAndOpenWeCom(result: SaveButtonOnClickResult): Promise<void> {
    if (this.isSavingQr || this.qrSession === undefined || this.qrStatus !== 'waiting') {
      return;
    }
    if (result !== SaveButtonOnClickResult.SUCCESS) {
      this.onNotify('保存取消', '未获得图库写入授权，可手动截图后打开企业微信扫码');
      return;
    }
    this.isSavingQr = true;
    try {
      const hostCtx: common.UIAbilityContext | undefined =
        this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
      const res: QrSaveAndOpenResult = await QrPhotoSaveHelper.saveQrAndOpenWeCom(
        this.getUIContext(),
        hostCtx,
        QR_CARD_SNAPSHOT_ID
      );
      this.onNotify(res.saved ? '已保存二维码' : '保存失败', res.message);
    } finally {
      this.isSavingQr = false;
    }
  }

  build() {
    Column({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        if (this.qrSession !== undefined) {
          // 带充足白色静区的二维码卡片容器（供 componentSnapshot 精准截出易识别的图库二维码）
          Column() {
            QRCode(this.qrSession.confirmUrl)
              .width(184)
              .height(184)
              .color('#111827')
              .backgroundColor(Color.White)
          }
          .id(QR_CARD_SNAPSHOT_ID)
          .padding(14)
          .backgroundColor(Color.White)
          .opacity(this.qrStatus === 'waiting' ? 1 : 0.25)
        } else {
          LoadingProgress()
            .width(38)
            .height(38)
            .color(this.accentHex)
        }

        if (this.qrStatus === 'scanned' || this.qrStatus === 'redeeming') {
          Column({ space: 6 }) {
            SymbolGlyph($r('sys.symbol.checkmark_circle_fill_1'))
              .fontSize(36)
              .fontColor(['#0D9488'])
            Text(this.qrStatus === 'redeeming' ? $r('app.string.qr_syncing') : $r('app.string.qr_confirm_in_wecom'))
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
              .fontColor('#111827')
          }
        } else if (this.qrStatus === 'expired' || this.qrStatus === 'error') {
          Column({ space: 6 }) {
            SymbolGlyph($r('sys.symbol.arrow_clockwise'))
              .fontSize(32)
              .fontColor([this.accentHex])
            Text($r('app.string.qr_tap_refresh'))
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
              .fontColor('#111827')
          }
        }
      }
      .width(216)
      .height(216)
      .borderRadius($r('app.float.radius_item'))
      .backgroundColor(Color.White)
      .shadow(CARD_SHADOW)
      .onClick(() => {
        if (this.qrStatus === 'expired' || this.qrStatus === 'error') {
          void this.refreshQrCode();
        }
      })

      Text(this.qrHintText)
        .fontSize(12)
        .lineHeight(18)
        .fontColor(this.qrStatus === 'error' ? '#DC2626' : $r('app.color.text_secondary'))
        .textAlign(TextAlign.Center)

      if (this.qrSession !== undefined && this.qrStatus === 'waiting') {
        SaveButton({
          icon: SaveIconStyle.FULL_FILLED,
          text: SaveDescription.SAVE_TO_GALLERY,
          buttonType: ButtonType.Capsule
        })
          .width('100%')
          .height(44)
          .backgroundColor(this.accentHex)
          .fontColor(Color.White)
          .iconColor(Color.White)
          .fontSize(14)
          .onClick((_event: ClickEvent, result: SaveButtonOnClickResult) => {
            void this.handleSaveAndOpenWeCom(result);
          })
      }

      Button($r('app.string.qr_refresh_btn'))
        .width('100%')
        .height(40)
        .borderRadius($r('app.float.radius_pill'))
        .backgroundColor($r('app.color.surface_subtle'))
        .fontColor(this.accentHex)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .onClick(() => {
          void this.refreshQrCode();
        })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
    .padding(18)
    .borderRadius($r('app.float.radius_card'))
    .backgroundColor($r('app.color.sheet_card_bg'))
    .shadow(CARD_SHADOW)
  }
}
