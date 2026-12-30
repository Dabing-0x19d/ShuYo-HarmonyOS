import { common, Want, WantAgent, wantAgent } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { liveViewManager } from '@kit.LiveViewKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { MaterialManager } from '../common/MaterialManager';
import { ShuYoStore } from '../data/ShuYoDemoStore';
import { SHU_SECTION_SLOTS } from '../data/ShuYoFixtureData';
import { CourseSession, LibraryBookingRecord, SectionTimeSlot } from '../model/ShuYoModels';
import { AppPrefsService } from './AppPrefsService';

const DOMAIN = 0x0022;
const TAG = 'LiveViewService';
const COURSE_LIVE_VIEW_ID = 202601;
const LIBRARY_LIVE_VIEW_ID = 202602;
const LIVE_VIEW_EVENT_SCHEDULE = 'SCHEDULE';

interface ActiveCourseWindow {
  session: CourseSession;
  nextSession: CourseSession | undefined;
  phase: 'upcoming' | 'ongoing' | 'ended';
  startTime: string;
  endTime: string;
  remainMinutes: number;
  progressPercent: number;
  aliveSeconds: number;
}

/**
 * 实况窗（@kit.LiveViewKit · SCHEDULE）后端调度服务：
 * - 支持课程表实况窗（即将上课 → 上课进行中 → 本节已结束）与图书馆预约实况窗（待签到 → 使用中 → 已结束）
 * - 完整联动全部微调设置（实况展示时机、结束后留存时长、胶囊显示内容、主题品牌色）
 * - 自动处理 Phone/Tablet 之外设备与未开通 AGC 权益（1003500004/1003500005）的静默降级
 */
export class LiveViewService {
  private static refreshTimerId: number = -1;

  static async isSystemLiveViewEnabled(): Promise<boolean> {
    try {
      return await liveViewManager.isLiveViewEnabled();
    } catch (_e) {
      return false;
    }
  }

  static startForegroundRefresh(ctx: common.Context | undefined, store: ShuYoStore): void {
    LiveViewService.stopForegroundRefresh();
    void LiveViewService.syncAll(ctx, store);
    LiveViewService.refreshTimerId = setInterval(() => {
      if (store.liveViewEnabled || store.libraryLiveViewEnabled) {
        void LiveViewService.syncAll(ctx, store);
      }
    }, 60 * 1000);
  }

  static stopForegroundRefresh(): void {
    if (LiveViewService.refreshTimerId !== -1) {
      clearInterval(LiveViewService.refreshTimerId);
      LiveViewService.refreshTimerId = -1;
    }
  }

  static async syncAll(ctx: common.Context | undefined, store: ShuYoStore): Promise<void> {
    await Promise.all([
      LiveViewService.syncCourseLiveView(ctx, store),
      LiveViewService.syncLibraryLiveView(ctx, store)
    ]);
  }

  static async syncCourseLiveView(ctx: common.Context | undefined, store: ShuYoStore): Promise<void> {
    if (!store.liveViewEnabled) {
      await LiveViewService.stopIfActive(ctx, COURSE_LIVE_VIEW_ID, '课程表实况窗已关闭', '可在提醒页重新开启');
      return;
    }
    if (!await LiveViewService.isSystemLiveViewEnabled()) {
      return;
    }

    const win: ActiveCourseWindow | undefined = LiveViewService.resolveActiveCourseWindow(store);
    if (win === undefined) {
      await LiveViewService.stopIfActive(ctx, COURSE_LIVE_VIEW_ID, '今日课程已结束', '当前暂无进行中的课程');
      return;
    }

    const clickAction: WantAgent | undefined = await LiveViewService.buildClickWantAgent(
      ctx,
      COURSE_LIVE_VIEW_ID,
      JSON.stringify({ targetTab: 'schedule', scheduleMode: 'list' })
    );
    const keepSec: number = Math.max(0, Math.min(3600, store.liveViewKeepMinutes * 60));
    const accentArgb: string = '#FF' + MaterialManager.stripHash(store.activeAccentHex);
    const capsuleBg: string = win.phase === 'upcoming'
      ? '#FFD97706'
      : (win.phase === 'ended' ? '#FF059669' : accentArgb);
    const seq: number = AppPrefsService.nextLiveViewSequence(ctx);

    const s: CourseSession = win.session;
    let title: string = '';
    let contentText: string = `${s.courseName} · ${s.location}`;
    let extBadge: string = '';
    let spaceText: string = '';

    if (win.phase === 'upcoming') {
      title = `即将上课 · ${win.remainMinutes}分钟后`;
      extBadge = '即将开始';
      spaceText = `第${s.startSection}-${s.endSection}节`;
    } else if (win.phase === 'ongoing') {
      title = `已开始上课 · ${s.location}`;
      extBadge = '已开课';
      spaceText = `已开课 ${win.progressPercent}%`;
    } else {
      title = '本节开课提醒已结束';
      extBadge = '已结束';
      spaceText = '自动收起';
      if (win.nextSession !== undefined) {
        const nextStart: string = SHU_SECTION_SLOTS[Math.max(0, win.nextSession.startSection - 1)].startTime;
        contentText = `下节：${win.nextSession.courseName} · ${nextStart} ${win.nextSession.location}`;
      }
    }

    const capsuleTitle: string = LiveViewService.buildCourseCapsuleText(store.liveViewCapsuleMode, win);

    const liveView: liveViewManager.LiveView = {
      id: COURSE_LIVE_VIEW_ID,
      event: LIVE_VIEW_EVENT_SCHEDULE,
      sequence: seq,
      isMute: store.reminderSoundMode === 2,
      liveViewData: {
        primary: {
          title: title,
          content: [{ text: contentText }],
          keepTime: keepSec,
          aliveTime: win.aliveSeconds,
          clickAction: clickAction,
          extensionData: {
            type: liveViewManager.ExtensionType.EXTENSION_TYPE_CAPSULE_TEXT,
            text: extBadge
          },
          layoutData: {
            layoutType: liveViewManager.LayoutType.LAYOUT_TYPE_FLIGHT,
            style: liveViewManager.FlightLayoutStyle.STYLE_FLIGHT_BALANCE,
            spaceType: liveViewManager.SpaceType.SPACE_TYPE_TEXT,
            firstTitle: win.startTime,
            firstContent: win.phase === 'ongoing' ? '已开课' : `第${s.startSection}节`,
            lastTitle: win.endTime,
            lastContent: win.phase === 'ongoing' ? '下课' : `第${s.endSection}节`,
            spaceText: spaceText,
            additionalText: `${s.courseName} · ${s.campus} ${s.location}`
          }
        },
        capsule: {
          type: liveViewManager.CapsuleType.CAPSULE_TYPE_TEXT,
          status: win.phase === 'ended' ? -1 : 1,
          backgroundColor: capsuleBg,
          title: capsuleTitle,
          isContentDisplayed: false
        }
      }
    };

    if (win.phase === 'ended') {
      await LiveViewService.dispatchStop(liveView);
    } else {
      await LiveViewService.dispatchStartOrUpdate(liveView);
    }
  }

  static async syncLibraryLiveView(ctx: common.Context | undefined, store: ShuYoStore): Promise<void> {
    if (!store.libraryLiveViewEnabled) {
      await LiveViewService.stopIfActive(ctx, LIBRARY_LIVE_VIEW_ID, '图书馆实况窗已关闭', '可在提醒页重新开启');
      return;
    }
    if (!await LiveViewService.isSystemLiveViewEnabled()) {
      return;
    }

    const cancelledLabel: string = AppPrefsService.str($r('app.string.lib_status_cancelled'));
    const checkedOutLabel: string = AppPrefsService.str($r('app.string.lib_status_checked_out'));
    const endedLabel: string = AppPrefsService.str($r('app.string.lib_status_ended'));
    const inUseLabel: string = AppPrefsService.str($r('app.string.lib_status_in_use'));

    const activeBooking: LibraryBookingRecord | undefined = store.libraryBookings.find(
      (b: LibraryBookingRecord) =>
        b.status !== cancelledLabel && b.status !== checkedOutLabel && b.status !== endedLabel
    );

    if (activeBooking === undefined) {
      await LiveViewService.stopIfActive(ctx, LIBRARY_LIVE_VIEW_ID, '本次自习已结束', '暂无进行中的座位预约');
      return;
    }

    const isInUse: boolean = activeBooking.status === inUseLabel;
    const times: Array<string> = LiveViewService.extractStartEndTimes(activeBooking.timeRange);
    const clickAction: WantAgent | undefined = await LiveViewService.buildClickWantAgent(
      ctx,
      LIBRARY_LIVE_VIEW_ID,
      JSON.stringify({ targetRoute: 'library' })
    );
    const keepSec: number = Math.max(0, Math.min(3600, store.liveViewKeepMinutes * 60));
    const seq: number = AppPrefsService.nextLiveViewSequence(ctx);

    const liveView: liveViewManager.LiveView = {
      id: LIBRARY_LIVE_VIEW_ID,
      event: LIVE_VIEW_EVENT_SCHEDULE,
      sequence: seq,
      isMute: store.reminderSoundMode === 2,
      liveViewData: {
        primary: {
          title: isInUse ? `入座学习中 · ${activeBooking.seatNo}号座` : `待签到 · ${activeBooking.seatNo}号座`,
          content: [{ text: `${activeBooking.venueName} ${activeBooking.areaName}` }],
          keepTime: keepSec,
          aliveTime: 14400,
          clickAction: clickAction,
          extensionData: {
            type: liveViewManager.ExtensionType.EXTENSION_TYPE_CAPSULE_TEXT,
            text: isInUse ? '使用中' : '待签到'
          },
          layoutData: {
            layoutType: liveViewManager.LayoutType.LAYOUT_TYPE_FLIGHT,
            style: liveViewManager.FlightLayoutStyle.STYLE_FLIGHT_BALANCE,
            spaceType: liveViewManager.SpaceType.SPACE_TYPE_TEXT,
            firstTitle: times[0],
            firstContent: isInUse ? '已签到' : '开始',
            lastTitle: times[1],
            lastContent: '结束',
            spaceText: isInUse ? '学习中' : '请按时签到',
            additionalText: `${activeBooking.venueName} · ${activeBooking.seatNo}号座`
          }
        },
        capsule: {
          type: liveViewManager.CapsuleType.CAPSULE_TYPE_TEXT,
          status: 1,
          backgroundColor: isInUse ? '#FF0D9488' : '#FFD97706',
          title: isInUse ? `使用中 · ${activeBooking.seatNo}座` : `待签到 · ${activeBooking.seatNo}座`,
          isContentDisplayed: false
        }
      }
    };

    await LiveViewService.dispatchStartOrUpdate(liveView);
  }

  private static resolveActiveCourseWindow(store: ShuYoStore): ActiveCourseWindow | undefined {
    const today: Array<CourseSession> = store.todaySessions;
    if (today.length === 0) {
      return undefined;
    }

    const now: Date = new Date();
    const nowMin: number = now.getHours() * 60 + now.getMinutes();
    const leadMin: number = store.liveViewLeadMinutes > 0 ? store.liveViewLeadMinutes : 15;
    const postStartMin: number = store.liveViewKeepMinutes > 0 ? store.liveViewKeepMinutes : 5;
    const totalWindowMin: number = Math.max(1, leadMin + postStartMin);

    for (let i = 0; i < today.length; i++) {
      const s: CourseSession = today[i];
      const nextS: CourseSession | undefined = i + 1 < today.length ? today[i + 1] : undefined;
      const startSlot: SectionTimeSlot = SHU_SECTION_SLOTS[Math.max(0, s.startSection - 1)];
      const endSlot: SectionTimeSlot = SHU_SECTION_SLOTS[Math.min(11, s.endSection - 1)];
      const startMin: number = LiveViewService.toMinutes(startSlot.startTime);
      const windowStartMin: number = startMin - leadMin;
      const windowEndMin: number = startMin + postStartMin;

      // 阶段一：课前提前窗口（默认上课前 15 分钟）
      if (nowMin >= windowStartMin && nowMin < startMin) {
        const untilStart: number = Math.max(1, startMin - nowMin);
        const elapsed: number = nowMin - windowStartMin;
        const pct: number = Math.max(5, Math.min(75, Math.round((elapsed / totalWindowMin) * 100)));
        const aliveSec: number = Math.max(60, Math.min(28800, (windowEndMin - nowMin) * 60));
        return {
          session: s,
          nextSession: nextS,
          phase: 'upcoming',
          startTime: startSlot.startTime,
          endTime: endSlot.endTime,
          remainMinutes: untilStart,
          progressPercent: pct,
          aliveSeconds: aliveSec
        };
      }

      // 阶段二：上课后窗口（默认开课后 5 分钟，单次总计运行 20 分钟）
      if (nowMin >= startMin && nowMin < windowEndMin) {
        const remain: number = Math.max(1, windowEndMin - nowMin);
        const elapsed: number = nowMin - windowStartMin;
        const pct: number = Math.max(76, Math.min(99, Math.round((elapsed / totalWindowMin) * 100)));
        return {
          session: s,
          nextSession: nextS,
          phase: 'ongoing',
          startTime: startSlot.startTime,
          endTime: endSlot.endTime,
          remainMinutes: remain,
          progressPercent: pct,
          aliveSeconds: Math.max(60, Math.min(28800, remain * 60))
        };
      }

      // 阶段三：超过开课后留存窗口自动结束收起
      if (nowMin >= windowEndMin && nowMin <= windowEndMin + 2) {
        return {
          session: s,
          nextSession: nextS,
          phase: 'ended',
          startTime: startSlot.startTime,
          endTime: endSlot.endTime,
          remainMinutes: 0,
          progressPercent: 100,
          aliveSeconds: 60
        };
      }
    }
    return undefined;
  }

  private static buildCourseCapsuleText(capsuleMode: number, win: ActiveCourseWindow): string {
    if (win.phase === 'ended') {
      return '已下课';
    }
    const locShort: string = win.session.location.length > 8
      ? win.session.location.substring(0, 8)
      : win.session.location;
    const nameShort: string = win.session.courseName.length > 6
      ? win.session.courseName.substring(0, 6)
      : win.session.courseName;

    if (capsuleMode === 2) {
      return win.phase === 'upcoming' ? `${win.remainMinutes}分后` : `剩${win.remainMinutes}分`;
    }
    if (capsuleMode === 1) {
      return win.phase === 'upcoming'
        ? `${nameShort} · ${win.remainMinutes}分`
        : `${nameShort} · 剩${win.remainMinutes}分`;
    }
    return win.phase === 'upcoming'
      ? `${win.remainMinutes}分后 · ${locShort}`
      : `上课中 · ${locShort}`;
  }

  private static async dispatchStartOrUpdate(liveView: liveViewManager.LiveView): Promise<void> {
    let exists: boolean = false;
    try {
      await liveViewManager.getActiveLiveView(liveView.id);
      exists = true;
    } catch (_e) {
      exists = false;
    }

    try {
      if (exists) {
        await liveViewManager.updateLiveView(liveView);
      } else {
        await liveViewManager.startLiveView(liveView);
      }
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      hilog.warn(DOMAIN, TAG, 'LiveView start/update skipped: code=%{public}d msg=%{public}s',
        err.code ?? -1, err.message ?? '');
    }
  }

  private static async dispatchStop(liveView: liveViewManager.LiveView): Promise<void> {
    try {
      await liveViewManager.getActiveLiveView(liveView.id);
    } catch (_e) {
      return;
    }
    try {
      await liveViewManager.stopLiveView(liveView);
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      hilog.warn(DOMAIN, TAG, 'LiveView stop skipped: code=%{public}d msg=%{public}s',
        err.code ?? -1, err.message ?? '');
    }
  }

  private static async stopIfActive(
    ctx: common.Context | undefined,
    id: number,
    title: string,
    desc: string
  ): Promise<void> {
    try {
      await liveViewManager.getActiveLiveView(id);
    } catch (_e) {
      return;
    }
    const stopView: liveViewManager.LiveView = {
      id: id,
      event: LIVE_VIEW_EVENT_SCHEDULE,
      sequence: AppPrefsService.nextLiveViewSequence(ctx),
      liveViewData: {
        primary: {
          title: title,
          content: [{ text: desc }],
          keepTime: 0
        },
        capsule: {
          type: liveViewManager.CapsuleType.CAPSULE_TYPE_TEXT,
          status: -1,
          title: '已结束'
        }
      }
    };
    await LiveViewService.dispatchStop(stopView);
  }

  private static async buildClickWantAgent(
    ctx: common.Context | undefined,
    requestCode: number,
    paramsJson: string
  ): Promise<WantAgent | undefined> {
    try {
      const pkgName: string = ctx?.applicationInfo?.name ?? 'hi.md.app';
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
        requestCode: requestCode,
        actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
      };
      return await wantAgent.getWantAgent(info);
    } catch (_e) {
      return undefined;
    }
  }

  private static toMinutes(hhmm: string): number {
    const parts: Array<string> = hhmm.split(':');
    const h: number = parts.length >= 1 ? Number(parts[0]) : 8;
    const m: number = parts.length >= 2 ? Number(parts[1]) : 0;
    return (isNaN(h) ? 8 : h) * 60 + (isNaN(m) ? 0 : m);
  }

  private static extractStartEndTimes(range: string): Array<string> {
    const matches: RegExpMatchArray | null = range.match(/\d{1,2}:\d{2}/g);
    if (matches !== null && matches.length >= 2) {
      return [matches[0], matches[1]];
    }
    return ['14:00', '18:00'];
  }
}
