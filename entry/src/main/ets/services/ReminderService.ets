import { common } from '@kit.AbilityKit';
import { reminderAgentManager } from '@kit.BackgroundTasksKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { notificationManager } from '@kit.NotificationKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { TermWeekHelper } from '../common/TermWeekHelper';
import { ShuYoStore } from '../data/ShuYoDemoStore';
import { SHU_SECTION_SLOTS } from '../data/ShuYoFixtureData';
import {
  AnnouncementItem,
  AnnouncementSourceItem,
  CourseSession,
  LibraryBookingRecord,
  SectionTimeSlot
} from '../model/ShuYoModels';
import { AppPrefsService } from './AppPrefsService';
import { ReminderNotificationHelper } from './ReminderNotificationHelper';

const DOMAIN = 0x0021;
const TAG = 'ReminderService';
const MAX_AGENT_REMINDERS = 48; // 安全低于 API 26.0.0 单应用 64 条上限
const COURSE_NOTIFY_BASE_ID = 11000;
const LIB_NOTIFY_BASE_ID = 12000;
const ANN_NOTIFY_ID = 13001;
const URGENT_NOTIFY_ID = 13002;

export interface ReminderSyncSummary {
  scheduledCount: number;
  notificationAllowed: boolean;
  blockedByEntitlement: boolean;
}

interface PendingReminderSlot {
  triggerMs: number;
  request: reminderAgentManager.ReminderRequestCalendar;
}

/**
 * 代理提醒（@kit.BackgroundTasksKit）与本地通知（@kit.NotificationKit）统一后端服务：
 * - 完整实现课表日历代理提醒、图书馆待签到代理提醒、关注公告/紧急通知本地推送
 * - 自动响应全部开关与 Select 微调项（提前时长、提醒方式、稍后提醒、提醒范围、免打扰时段）
 * - 权限或 AGC 权益未审批生效时静默降级记录日志，权益开通后自动生效
 */
export class ReminderService {
  private static syncInFlight: boolean = false;
  private static pendingResync: boolean = false;
  private static permissionRequestedThisLaunch: boolean = false;

  static persist(ctx: common.Context | undefined, store: ShuYoStore): void {
    void AppPrefsService.saveReminderSettings(ctx, store);
  }

  static countEnabledCourses(store: ShuYoStore): number {
    let count: number = 0;
    const sessions: Array<CourseSession> = store.currentBundle.sessions;
    for (let i = 0; i < sessions.length; i++) {
      if (sessions[i].reminderEnabled) {
        count++;
      }
    }
    return count;
  }

  static countFollowedSources(store: ShuYoStore): number {
    let count: number = 0;
    for (let i = 0; i < store.announcementSources.length; i++) {
      if (store.announcementSources[i].followed) {
        count++;
      }
    }
    return count;
  }

  static async isNotificationEnabledSafe(): Promise<boolean> {
    try {
      return await notificationManager.isNotificationEnabled();
    } catch (_e) {
      return false;
    }
  }

  /**
   * 检查并在需要时申请系统通知权限（每个进程周期最多主动弹窗一次，避免打扰用户）。
   */
  static async ensureNotificationPermission(
    ctx: common.Context | undefined,
    allowPrompt: boolean = true
  ): Promise<boolean> {
    if (await ReminderService.isNotificationEnabledSafe()) {
      return true;
    }
    if (!allowPrompt || ctx === undefined || ReminderService.permissionRequestedThisLaunch) {
      return false;
    }
    ReminderService.permissionRequestedThisLaunch = true;
    try {
      await notificationManager.requestEnableNotification(ctx as common.UIAbilityContext);
      return await ReminderService.isNotificationEnabledSafe();
    } catch (_e) {
      return false;
    }
  }

  static isInsideQuietHours(quietMode: number, now: Date = new Date()): boolean {
    if (quietMode === 0) {
      return false;
    }
    const mins: number = now.getHours() * 60 + now.getMinutes();
    if (quietMode === 1) {
      // 22:00 - 08:00
      return mins >= 22 * 60 || mins < 8 * 60;
    }
    if (quietMode === 2) {
      // 23:00 - 07:30
      return mins >= 23 * 60 || mins < 7 * 60 + 30;
    }
    return false;
  }

  /**
   * 根据当前全部开关与微调配置，全量重建后台代理提醒（课前提醒 + 图书馆待签到提醒）。
   */
  static async syncAllReminders(
    ctx: common.Context | undefined,
    store: ShuYoStore,
    allowPrompt: boolean = false
  ): Promise<ReminderSyncSummary> {
    if (ReminderService.syncInFlight) {
      ReminderService.pendingResync = true;
      return { scheduledCount: 0, notificationAllowed: false, blockedByEntitlement: false };
    }
    ReminderService.syncInFlight = true;
    let summary: ReminderSyncSummary = {
      scheduledCount: 0,
      notificationAllowed: false,
      blockedByEntitlement: false
    };

    try {
      await ReminderService.cancelTrackedReminders(ctx);

      if (!store.agentReminderEnabled && !store.libraryReminderEnabled) {
        return summary;
      }

      const allowed: boolean = await ReminderService.ensureNotificationPermission(ctx, allowPrompt);
      summary.notificationAllowed = allowed;
      if (!allowed) {
        return summary;
      }

      const pkgName: string = ReminderNotificationHelper.resolveBundleName(ctx);
      const candidates: Array<PendingReminderSlot> = [];

      if (store.agentReminderEnabled) {
        ReminderService.collectCourseReminderSlots(store, pkgName, candidates);
      }
      if (store.libraryReminderEnabled) {
        ReminderService.collectLibraryReminderSlots(store, pkgName, candidates);
      }

      // 按触发时间升序排序并截断至安全上限
      candidates.sort((a: PendingReminderSlot, b: PendingReminderSlot) => a.triggerMs - b.triggerMs);
      const limited: Array<PendingReminderSlot> = candidates.slice(0, MAX_AGENT_REMINDERS);

      const publishedIds: Array<number> = [];
      for (let i = 0; i < limited.length; i++) {
        try {
          const rid: number = await reminderAgentManager.publishReminder(limited[i].request);
          publishedIds.push(rid);
        } catch (e) {
          const err: BusinessError = e as BusinessError;
          hilog.warn(DOMAIN, TAG, 'publishReminder failed: code=%{public}d msg=%{public}s',
            err.code ?? -1, err.message ?? '');
          if (err.code === 1700002 || err.code === 201 || err.code === 1700001) {
            summary.blockedByEntitlement = err.code === 1700002 || err.code === 201;
            break;
          }
        }
      }

      await AppPrefsService.saveTrackedAgentReminderIds(ctx, publishedIds);
      summary.scheduledCount = publishedIds.length;
    } finally {
      ReminderService.syncInFlight = false;
      if (ReminderService.pendingResync) {
        ReminderService.pendingResync = false;
        void ReminderService.syncAllReminders(ctx, store, false);
      }
    }
    return summary;
  }

  /**
   * 公告同步完成后检测新公告并发送本地系统通知（严格遵守开关、范围、免打扰与去重）。
   */
  static async checkAndNotifyAnnouncements(
    ctx: common.Context | undefined,
    store: ShuYoStore,
    seedOnly: boolean = false
  ): Promise<number> {
    if (!store.announcementNotifyEnabled || store.announcements.length === 0) {
      return 0;
    }

    const candidates: Array<AnnouncementItem> = ReminderService.filterNotifiableAnnouncements(store);
    if (candidates.length === 0) {
      return 0;
    }

    const notifiedList: Array<string> = AppPrefsService.getNotifiedAnnouncementIds(ctx);
    const notifiedSet: Set<string> = new Set<string>(notifiedList);
    const readSet: Set<string> = new Set<string>(AppPrefsService.getReadAnnouncementIds(ctx));

    // 首次开启提醒时仅建立基线，避免把历史公告一次性刷屏推送
    if (seedOnly || notifiedList.length === 0) {
      const seeded: Array<string> = candidates.map((a: AnnouncementItem) => a.id);
      await AppPrefsService.saveNotifiedAnnouncementIds(ctx, seeded);
      return 0;
    }

    const freshItems: Array<AnnouncementItem> = [];
    for (let i = 0; i < candidates.length; i++) {
      const item: AnnouncementItem = candidates[i];
      if (!notifiedSet.has(item.id) && !readSet.has(item.id)) {
        freshItems.push(item);
      }
    }
    if (freshItems.length === 0) {
      return 0;
    }

    // 无论当前是否免打扰，先记录已见 ID 避免重复计算；免打扰时段内跳过响铃弹窗
    const mergedNotified: Array<string> = [
      ...freshItems.map((a: AnnouncementItem) => a.id),
      ...notifiedList
    ];
    await AppPrefsService.saveNotifiedAnnouncementIds(ctx, mergedNotified);

    if (ReminderService.isInsideQuietHours(store.quietHoursMode)) {
      return 0;
    }

    const allowed: boolean = await ReminderService.ensureNotificationPermission(ctx, false);
    if (!allowed) {
      return 0;
    }

    const latest: AnnouncementItem = freshItems[0];
    const title: string = freshItems.length > 1
      ? `${latest.sourceName} 等有 ${freshItems.length} 条新公告`
      : `${latest.sourceName} · 新公告`;
    const body: string = latest.title;

    const ok: boolean = await ReminderNotificationHelper.publishLocalNotification(
      ctx,
      ANN_NOTIFY_ID,
      title,
      body,
      store.reminderSoundMode,
      JSON.stringify({ targetRoute: 'announcements', announcementId: latest.id })
    );
    return ok ? freshItems.length : 0;
  }

  /**
   * 校园紧急公告通知检测（去重后第一时间发送本地提醒）。
   */
  static async checkAndNotifyUrgentNotice(
    ctx: common.Context | undefined,
    store: ShuYoStore
  ): Promise<boolean> {
    if (!store.urgentNoticeNotifyEnabled || store.urgentNoticeTitle.length === 0) {
      return false;
    }
    const key: string = `urgent:${store.urgentNoticeTitle}`;
    const notifiedList: Array<string> = AppPrefsService.getNotifiedAnnouncementIds(ctx);
    if (notifiedList.indexOf(key) >= 0) {
      return false;
    }
    const allowed: boolean = await ReminderService.ensureNotificationPermission(ctx, false);
    if (!allowed) {
      return false;
    }
    const body: string = store.urgentNoticeContent.length > 0
      ? store.urgentNoticeContent
      : store.urgentNoticeTitle;
    const ok: boolean = await ReminderNotificationHelper.publishLocalNotification(
      ctx,
      URGENT_NOTIFY_ID,
      store.urgentNoticeTitle,
      body,
      store.reminderSoundMode,
      JSON.stringify({ targetTab: 'home' })
    );
    if (ok) {
      await AppPrefsService.saveNotifiedAnnouncementIds(ctx, [key, ...notifiedList]);
    }
    return ok;
  }

  private static filterNotifiableAnnouncements(store: ShuYoStore): Array<AnnouncementItem> {
    if (store.announcementScopeMode === 1) {
      return store.announcements;
    }
    const followedIds: Array<string> = store.announcementSources
      .filter((s: AnnouncementSourceItem) => s.followed)
      .map((s: AnnouncementSourceItem) => s.id);
    return store.announcements.filter((item: AnnouncementItem) => followedIds.indexOf(item.sourceId) >= 0);
  }

  private static async cancelTrackedReminders(ctx: common.Context | undefined): Promise<void> {
    const oldIds: Array<number> = AppPrefsService.getTrackedAgentReminderIds(ctx);
    for (let i = 0; i < oldIds.length; i++) {
      try {
        await reminderAgentManager.cancelReminder(oldIds[i]);
      } catch (_e) {
        // 已过期或已取消的提醒忽略
      }
    }
    await AppPrefsService.saveTrackedAgentReminderIds(ctx, []);
  }

  private static collectCourseReminderSlots(
    store: ShuYoStore,
    pkgName: string,
    out: Array<PendingReminderSlot>
  ): void {
    const sessions: Array<CourseSession> = store.currentBundle.sessions;
    if (sessions.length === 0) {
      return;
    }

    const now: Date = new Date();
    const nowMs: number = now.getTime();
    const thisMonday: Date = TermWeekHelper.mondayOfDate(now);
    const currentWeek: number = store.selectedWeek;
    const leadMs: number = Math.max(1, store.courseLeadMinutes) * 60 * 1000;
    const slotType: notificationManager.SlotType = ReminderNotificationHelper.resolveSlotType(store.reminderSoundMode);
    const ringSec: number = ReminderNotificationHelper.resolveRingDuration(store.reminderSoundMode);
    const actionButtons: [reminderAgentManager.ActionButton?, reminderAgentManager.ActionButton?] =
      ReminderNotificationHelper.buildActionButtons(store.reminderSnoozeMinutes);

    let seq: number = 0;
    for (let weekOffset = 0; weekOffset <= 1; weekOffset++) {
      const targetWeek: number = currentWeek + weekOffset;
      for (let i = 0; i < sessions.length; i++) {
        const s: CourseSession = sessions[i];
        if (!s.reminderEnabled || s.weeks.indexOf(targetWeek) < 0) {
          continue;
        }
        const startSlot: SectionTimeSlot = SHU_SECTION_SLOTS[Math.max(0, s.startSection - 1)];
        const hm: Array<number> = ReminderNotificationHelper.parseHourMinute(startSlot.startTime);
        const classDate: Date = new Date(
          thisMonday.getFullYear(),
          thisMonday.getMonth(),
          thisMonday.getDate() + weekOffset * 7 + (s.weekday - 1),
          hm[0],
          hm[1],
          0
        );
        const triggerMs: number = classDate.getTime() - leadMs;
        if (triggerMs <= nowMs + 15000) {
          continue;
        }
        const triggerDate: Date = new Date(triggerMs);
        const req: reminderAgentManager.ReminderRequestCalendar = {
          reminderType: reminderAgentManager.ReminderType.REMINDER_TYPE_CALENDAR,
          dateTime: {
            year: triggerDate.getFullYear(),
            month: triggerDate.getMonth() + 1,
            day: triggerDate.getDate(),
            hour: triggerDate.getHours(),
            minute: triggerDate.getMinutes()
          },
          title: `即将上课 · ${s.courseName}`,
          content: `${s.location} · 第${s.startSection}-${s.endSection}节 (${startSlot.startTime})`,
          expiredContent: `${s.courseName} 已开始上课`,
          snoozeContent: `${s.courseName} 稍后提醒`,
          ringDuration: ringSec,
          snoozeTimes: store.reminderSnoozeMinutes > 0 ? 1 : 0,
          timeInterval: store.reminderSnoozeMinutes > 0 ? store.reminderSnoozeMinutes * 60 : 0,
          actionButton: actionButtons,
          slotType: slotType,
          fixedTimeZone: reminderAgentManager.TimeZoneType.SYSTEM_TIME_ZONE,
          notificationId: COURSE_NOTIFY_BASE_ID + seq,
          groupId: 'shuyo_course_reminders',
          wantAgent: {
            pkgName: pkgName,
            abilityName: 'EntryAbility',
            parameters: {
              params: JSON.stringify({ targetTab: 'schedule', scheduleMode: 'list' })
            }
          }
        };
        seq++;
        out.push({ triggerMs: triggerMs, request: req });
      }
    }
  }

  private static collectLibraryReminderSlots(
    store: ShuYoStore,
    pkgName: string,
    out: Array<PendingReminderSlot>
  ): void {
    const bookings: Array<LibraryBookingRecord> = store.libraryBookings;
    if (bookings.length === 0) {
      return;
    }
    const nowMs: number = Date.now();
    const leadMs: number = Math.max(1, store.libraryLeadMinutes) * 60 * 1000;
    const cancelledLabel: string = AppPrefsService.str($r('app.string.lib_status_cancelled'));
    const checkedOutLabel: string = AppPrefsService.str($r('app.string.lib_status_checked_out'));
    const endedLabel: string = AppPrefsService.str($r('app.string.lib_status_ended'));
    const slotType: notificationManager.SlotType = ReminderNotificationHelper.resolveSlotType(store.reminderSoundMode);
    const ringSec: number = ReminderNotificationHelper.resolveRingDuration(store.reminderSoundMode);
    const actionButtons: [reminderAgentManager.ActionButton?, reminderAgentManager.ActionButton?] =
      ReminderNotificationHelper.buildActionButtons(store.reminderSnoozeMinutes);

    let seq: number = 0;
    for (let i = 0; i < bookings.length; i++) {
      const b: LibraryBookingRecord = bookings[i];
      if (b.status === cancelledLabel || b.status === checkedOutLabel || b.status === endedLabel) {
        continue;
      }
      const startMs: number = ReminderNotificationHelper.parseBookingStartMs(b);
      if (startMs <= 0) {
        continue;
      }
      const triggerMs: number = startMs - leadMs;
      if (triggerMs <= nowMs + 15000) {
        continue;
      }
      const triggerDate: Date = new Date(triggerMs);
      const req: reminderAgentManager.ReminderRequestCalendar = {
        reminderType: reminderAgentManager.ReminderType.REMINDER_TYPE_CALENDAR,
        dateTime: {
          year: triggerDate.getFullYear(),
          month: triggerDate.getMonth() + 1,
          day: triggerDate.getDate(),
          hour: triggerDate.getHours(),
          minute: triggerDate.getMinutes()
        },
        title: `图书馆待签到 · ${b.seatNo}号座`,
        content: `${b.venueName} ${b.areaName} · ${b.timeRange}`,
        expiredContent: `请尽快完成 ${b.seatNo}号座签到`,
        snoozeContent: `图书馆签到稍后提醒`,
        ringDuration: ringSec,
        snoozeTimes: store.reminderSnoozeMinutes > 0 ? 1 : 0,
        timeInterval: store.reminderSnoozeMinutes > 0 ? store.reminderSnoozeMinutes * 60 : 0,
        actionButton: actionButtons,
        slotType: slotType,
        fixedTimeZone: reminderAgentManager.TimeZoneType.SYSTEM_TIME_ZONE,
        notificationId: LIB_NOTIFY_BASE_ID + seq,
        groupId: 'shuyo_library_reminders',
        wantAgent: {
          pkgName: pkgName,
          abilityName: 'EntryAbility',
          parameters: {
            params: JSON.stringify({ targetRoute: 'library' })
          }
        }
      };
      seq++;
      out.push({ triggerMs: triggerMs, request: req });
    }
  }
}
