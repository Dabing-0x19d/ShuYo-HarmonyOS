import { common, Want, wantAgent, WantAgent } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { reminderAgentManager } from '@kit.BackgroundTasksKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { notificationManager } from '@kit.NotificationKit';
import { LibraryBookingRecord } from '../model/ShuYoModels';
import { AppPrefsService } from './AppPrefsService';

const DOMAIN: number = 0x2026;
const TAG: string = 'ReminderNotifyHelper';

/**
 * 代理提醒与本地通知的底层参数构造、时间解析与发布辅助工具。
 */
export class ReminderNotificationHelper {
  static async publishLocalNotification(
    ctx: common.Context | undefined,
    id: number,
    title: string,
    text: string,
    soundMode: number,
    paramsJson: string
  ): Promise<boolean> {
    try {
      const pkgName: string = ReminderNotificationHelper.resolveBundleName(ctx);
      let agent: WantAgent | undefined = undefined;
      try {
        const info: wantAgent.WantAgentInfo = {
          wants: [
            {
              bundleName: pkgName,
              abilityName: 'EntryAbility',
              parameters: {
                params: paramsJson
              }
            } as Want
          ],
          actionType: wantAgent.OperationType.START_ABILITY,
          requestCode: id,
          actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
        };
        agent = await wantAgent.getWantAgent(info);
      } catch (_we) {
        agent = undefined;
      }

      const req: notificationManager.NotificationRequest = {
        id: id,
        notificationSlotType: ReminderNotificationHelper.resolveSlotType(soundMode),
        isAlertOnce: true,
        tapDismissed: true,
        wantAgent: agent,
        content: {
          notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
          normal: {
            title: title,
            text: text
          }
        }
      };
      await notificationManager.publish(req);
      return true;
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      hilog.warn(DOMAIN, TAG, 'publishLocalNotification failed: code=%{public}d msg=%{public}s',
        err.code ?? -1, err.message ?? '');
      return false;
    }
  }

  static resolveSlotType(soundMode: number): notificationManager.SlotType {
    if (soundMode === 2) {
      return notificationManager.SlotType.CONTENT_INFORMATION;
    }
    return notificationManager.SlotType.SERVICE_INFORMATION;
  }

  static resolveRingDuration(soundMode: number): number {
    if (soundMode === 2) {
      return 0;
    }
    if (soundMode === 1) {
      return 1;
    }
    return 3;
  }

  static buildActionButtons(
    snoozeMinutes: number
  ): [reminderAgentManager.ActionButton?, reminderAgentManager.ActionButton?] {
    const closeBtn: reminderAgentManager.ActionButton = {
      title: AppPrefsService.str($r('app.string.reminder_action_close')) || '关闭',
      type: reminderAgentManager.ActionButtonType.ACTION_BUTTON_TYPE_CLOSE
    };
    if (snoozeMinutes > 0) {
      const snoozeBtn: reminderAgentManager.ActionButton = {
        title: `${snoozeMinutes}分钟后`,
        type: reminderAgentManager.ActionButtonType.ACTION_BUTTON_TYPE_SNOOZE
      };
      return [closeBtn, snoozeBtn];
    }
    return [closeBtn];
  }

  static resolveBundleName(ctx: common.Context | undefined): string {
    try {
      const name: string = ctx?.applicationInfo?.name ?? '';
      if (name.length > 0) {
        return name;
      }
    } catch (_e) { /* ignore */ }
    return 'hi.md.app';
  }

  static parseHourMinute(hhmm: string): Array<number> {
    const parts: Array<string> = hhmm.split(':');
    const h: number = parts.length >= 1 ? Number(parts[0]) : 8;
    const m: number = parts.length >= 2 ? Number(parts[1]) : 0;
    return [isNaN(h) ? 8 : h, isNaN(m) ? 0 : m];
  }

  static parseBookingStartMs(b: LibraryBookingRecord): number {
    const timeMatch: RegExpMatchArray | null = b.timeRange.match(/(\d{1,2}):(\d{2})/);
    if (timeMatch === null) {
      return 0;
    }
    const h: number = Number(timeMatch[1]);
    const m: number = Number(timeMatch[2]);
    const dateMatch: RegExpMatchArray | null = b.day.match(/(\d{4})-(\d{1,2})-(\d{1,2})/);
    if (dateMatch !== null) {
      return new Date(Number(dateMatch[1]), Number(dateMatch[2]) - 1, Number(dateMatch[3]), h, m, 0).getTime();
    }
    const now: Date = new Date();
    const dayOffset: number = b.timeRange.indexOf('明') >= 0 ? 1 : 0;
    return new Date(now.getFullYear(), now.getMonth(), now.getDate() + dayOffset, h, m, 0).getTime();
  }
}
