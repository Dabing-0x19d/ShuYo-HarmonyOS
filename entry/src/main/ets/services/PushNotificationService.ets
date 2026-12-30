import { common, UIAbility } from '@kit.AbilityKit';
import { pushService } from '@kit.PushKit';
import { AppPrefsService } from './AppPrefsService';

/**
 * Push Kit（@kit.PushKit）远端推送 Token 获取与刷新监听服务：
 * - AGC 推送权益未生效前（1000900012）静默跳过，权益通过并重新签名后自动获取并持久化 Push Token
 * - 实时监听 tokenUpdate，并在 Ability 销毁时安全注销
 */
export class PushNotificationService {
  private static cachedToken: string = '';
  private static tokenListenerRegistered: boolean = false;
  private static boundCtx: common.Context | undefined = undefined;

  private static readonly onTokenUpdateCallback = (token: string): void => {
    if (token.length > 0) {
      PushNotificationService.cachedToken = token;
      void AppPrefsService.savePushToken(PushNotificationService.boundCtx, token);
    }
  };

  static getCachedToken(ctx?: common.Context): string {
    if (PushNotificationService.cachedToken.length > 0) {
      return PushNotificationService.cachedToken;
    }
    const saved: string = AppPrefsService.getPushTokenSync(ctx);
    PushNotificationService.cachedToken = saved;
    return saved;
  }

  static init(ability: UIAbility): void {
    PushNotificationService.boundCtx = ability.context;
    PushNotificationService.cachedToken = AppPrefsService.getPushTokenSync(ability.context);

    if (!PushNotificationService.tokenListenerRegistered) {
      try {
        pushService.on('tokenUpdate', ability, PushNotificationService.onTokenUpdateCallback);
        PushNotificationService.tokenListenerRegistered = true;
      } catch (_e) {
        // ignore when Push Kit rights are not activated
      }
    }

    void PushNotificationService.refreshToken(ability.context);
  }

  static async refreshToken(ctx?: common.Context): Promise<string> {
    try {
      const token: string = await pushService.getToken();
      if (token.length > 0) {
        PushNotificationService.cachedToken = token;
        await AppPrefsService.savePushToken(ctx ?? PushNotificationService.boundCtx, token);
        return token;
      }
    } catch (_e) {
      // 1000900012: Push rights are not activated (等待 AGC 审批并更新签名 Profile)
    }
    return PushNotificationService.cachedToken;
  }

  static destroy(): void {
    if (PushNotificationService.tokenListenerRegistered) {
      try {
        pushService.off('tokenUpdate', PushNotificationService.onTokenUpdateCallback);
      } catch (_e) {
        // ignore
      }
      PushNotificationService.tokenListenerRegistered = false;
    }
  }
}
