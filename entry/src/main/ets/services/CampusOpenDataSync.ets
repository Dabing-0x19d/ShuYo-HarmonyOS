import { common } from '@kit.AbilityKit';
import { TermWeekHelper } from '../common/TermWeekHelper';
import { ShuYoStore } from '../data/ShuYoDemoStore';
import { AnnouncementItem, AnnouncementSourceItem, RateUnitItem } from '../model/ShuYoModels';
import { AcademicApiService, AcademicProgressSyncResult, AcademicScheduleSyncResult, AcademicTermRef } from './AcademicApiService';
import { AnnouncementApiService } from './AnnouncementApiService';
import { AppPrefsService } from './AppPrefsService';
import { CalendarApiService, CalendarArchiveEntry, LiveCalendarInfo } from './CalendarApiService';
import { ClassroomApiService, LiveClassroomFetchResult } from './ClassroomApiService';
import { CourseReviewApiService, RateHomePayload } from './CourseReviewApiService';
import { CustomCourseStoreService } from './CustomCourseStoreService';
import { LiveViewService } from './LiveViewService';
import { LiveOtpTokenResult, OtpTokenApiService } from './OtpTokenApiService';
import { ReminderService } from './ReminderService';
import { ShuEportalService } from './ShuEportalService';
import { ShuSessionJar } from './ShuSessionJar';
import { ShuYoBackendService } from './ShuYoBackendService';
import { ClientBootstrapData, ShuYoContentBackendService } from './ShuYoContentBackendService';
import { WebVpnGatewayService, WebVpnHandshakeResult } from './WebVpnGatewayService';
import { WidgetDataBridge } from './WidgetDataBridge';

/**
 * 上海大学全量在线校园 API 统一同步协调器：
 * - 开放免登录 API：公告（40源）、课评（home/search/lookup/rankings/colleges）、空教室（含 WebVPN 回退）、校历（今年+往年归档）、Bootstrap/系统公告/提示
 * - 登录态校园 API：SSO Cookie 罐、WebVPN 网关、本科生/研究生课表、学业进度与成绩排名、校园卡（含 90 天分片历史）、动态口令 OTP、图书馆双系统、ShuYo 学生身份与课评读写/云端分享
 */
export class CampusOpenDataSync {
  private static bootSynced: boolean = false;

  static async syncAllOnBoot(store: ShuYoStore, ctx?: common.Context): Promise<void> {
    if (CampusOpenDataSync.bootSynced) {
      return;
    }
    CampusOpenDataSync.bootSynced = true;
    ShuSessionJar.bindContext(ctx);
    ShuYoBackendService.bindContext(ctx);
    await Promise.all([
      ShuSessionJar.restoreFromPrefs(ctx),
      ShuYoBackendService.restoreStudentSession(ctx)
    ]);
    store.shuyoStudentVerified = ShuYoBackendService.getStudentToken().length > 0;
    store.webVpnConnected = ShuSessionJar.getWebVpnToken().length > 0;

    // 并行拉取开放数据 + 恢复门户登录态
    const results = await Promise.all([
      CampusOpenDataSync.syncAnnouncements(store),
      CampusOpenDataSync.syncCourseReviews(store),
      CampusOpenDataSync.syncBootstrap(store),
      ShuEportalService.restoreSession(ctx, store)
    ]);
    const restoredLogin: boolean = results[3];
    if (restoredLogin || (store.isLoggedIn && ShuSessionJar.hasSsoSession())) {
      await CampusOpenDataSync.syncAfterLogin(store, ctx);
    }
  }

  static async syncAfterLogin(store: ShuYoStore, ctx?: common.Context): Promise<void> {
    ShuSessionJar.bindContext(ctx);
    ShuYoBackendService.bindContext(ctx);

    // 1. 自动使用 eportal token / 教务 Cookie 换取 ShuYo 学生 Bearer Token（用于写课评、云端分享、实名反馈）
    const stuSession = await ShuYoBackendService.enrollStudentSession(
      store.studentId,
      store.eportalAccessToken,
      store.campusSystem
    );
    store.shuyoStudentVerified = stuSession !== undefined;
    if (stuSession !== undefined) {
      void ShuYoContentBackendService.reportPresenceHeartbeat();
    }

    // 2. 并行同步真实课表与学业进度/成绩排名
    await Promise.all([
      CampusOpenDataSync.syncAcademicSchedules(store, ctx),
      CampusOpenDataSync.syncAcademicProgress(store)
    ]);

    // 3. 用真实课表匹配 ShuYo 课评本学期课程单元
    if (store.currentBundle.sessions.length > 0) {
      const matched: Array<RateUnitItem> = await CourseReviewApiService.lookupScheduleUnits(
        store.currentBundle.sessions
      );
      if (matched.length > 0) {
        const matchedIds: Set<string> = new Set<string>(matched.map((u: RateUnitItem) => u.id));
        const others: Array<RateUnitItem> = store.rateUnits.filter(
          (u: RateUnitItem) => !u.inMySchedule && !matchedIds.has(u.id)
        );
        store.rateUnits = [...matched, ...others];
        store.dataRevision++;
      }
    }
  }

  static async syncBootstrap(store: ShuYoStore): Promise<void> {
    const boot: ClientBootstrapData | undefined = await ShuYoContentBackendService.fetchBootstrap();
    if (boot !== undefined) {
      store.latestCloudVersion = boot.latestVersion;
      store.urgentNoticeTitle = boot.urgentTitle;
      store.urgentNoticeContent = boot.urgentContent;
      store.dataRevision++;
      void ReminderService.checkAndNotifyUrgentNotice(undefined, store);
    }
  }

  static async syncAcademicSchedules(
    store: ShuYoStore,
    ctx?: common.Context
  ): Promise<AcademicScheduleSyncResult> {
    TermWeekHelper.restoreAnchorsSync(ctx);
    const res: AcademicScheduleSyncResult = await AcademicApiService.syncSchedules(
      store.campusSystem,
      store.studentId,
      store.webVpnEnabled
    );
    if (res.ok && res.bundles.length > 0) {
      store.scheduleBundles = res.bundles;
      if (res.terms.length > 0) {
        store.availableAcademicTerms = res.terms;
      }
      // 优先选择用户指定的常用学期，其次当前日期所在有课学期，最后第一个有课学期
      let bestIdx: number = 0;
      let foundPreferred: boolean = false;
      if (store.primaryTermKey.length > 0) {
        for (let i = 0; i < res.bundles.length; i++) {
          if (res.bundles[i].termKey === store.primaryTermKey) {
            bestIdx = i;
            foundPreferred = true;
            break;
          }
        }
      }
      if (!foundPreferred) {
        for (let i = 0; i < res.bundles.length; i++) {
          if (res.bundles[i].sessions.length > 0 && TermWeekHelper.isTodayInsideTerm(res.bundles[i].termKey, 12)) {
            bestIdx = i;
            foundPreferred = true;
            break;
          }
        }
      }
      if (!foundPreferred) {
        for (let i = 0; i < res.bundles.length; i++) {
          if (res.bundles[i].sessions.length > 0) {
            bestIdx = i;
            break;
          }
        }
      }
      store.selectedTermIndex = bestIdx;
      const activeBundle = res.bundles[bestIdx];
      let maxCourseWeek: number = 0;
      for (let i = 0; i < activeBundle.sessions.length; i++) {
        const wList: Array<number> = activeBundle.sessions[i].weeks;
        for (let j = 0; j < wList.length; j++) {
          if (wList[j] > maxCourseWeek) {
            maxCourseWeek = wList[j];
          }
        }
      }
      store.selectedWeek = TermWeekHelper.computeCurrentWeek(activeBundle.termKey, 16, maxCourseWeek);
      store.liveScheduleLoaded = true;
      store.webVpnConnected = res.usedWebVpn || ShuSessionJar.getWebVpnToken().length > 0;
      CustomCourseStoreService.mergeIntoStore(ctx, store);
      store.applySavedCourseReminderIds();
      store.dataRevision++;
      WidgetDataBridge.syncSnapshotAndReloadForms(ctx, store, true);
      void ReminderService.syncAllReminders(ctx, store, false);
      void LiveViewService.syncCourseLiveView(ctx, store);
    }
    return res;
  }

  static async loadHistoricalTermSchedule(
    store: ShuYoStore,
    term: AcademicTermRef,
    ctx?: common.Context
  ): Promise<boolean> {
    const bundle = await AcademicApiService.fetchSingleUndergradTermWithFallback(term, store.webVpnEnabled);
    if (bundle === undefined) {
      return false;
    }
    const existingIdx: number = store.scheduleBundles.findIndex((b) => b.termKey === term.termKey);
    if (existingIdx >= 0) {
      const updated = [...store.scheduleBundles];
      updated[existingIdx] = bundle;
      store.scheduleBundles = updated;
      store.selectedTermIndex = existingIdx;
    } else {
      store.scheduleBundles = [...store.scheduleBundles, bundle];
      store.selectedTermIndex = store.scheduleBundles.length - 1;
    }
    store.selectedWeek = TermWeekHelper.computeCurrentWeek(bundle.termKey, 16);
    CustomCourseStoreService.mergeIntoStore(ctx, store);
    store.dataRevision++;
    return true;
  }

  static async syncAcademicProgress(store: ShuYoStore): Promise<AcademicProgressSyncResult> {
    const res: AcademicProgressSyncResult = await AcademicApiService.syncAcademicProgressAndRanking(
      store.studentId,
      store.webVpnEnabled
    );
    if (res.ok) {
      if (res.modules.length > 0) {
        store.progressModules = res.modules;
      }
      if (res.ranking !== undefined) {
        store.rankingInfo = res.ranking;
      } else if (res.gpa.length > 0) {
        store.rankingInfo = {
          termLabel: store.rankingInfo.termLabel,
          collegeName: store.rankingInfo.collegeName,
          majorName: store.rankingInfo.majorName,
          gpa: res.gpa,
          collegeRank: store.rankingInfo.collegeRank,
          collegeCount: store.rankingInfo.collegeCount,
          majorRank: store.rankingInfo.majorRank,
          majorCount: store.rankingInfo.majorCount,
          plannedCourses: res.plannedCourses > 0 ? res.plannedCourses : store.rankingInfo.plannedCourses,
          passedCourses: res.passedCourses > 0 ? res.passedCourses : store.rankingInfo.passedCourses,
          ongoingCourses: res.ongoingCourses > 0 ? res.ongoingCourses : store.rankingInfo.ongoingCourses
        };
      }
      store.liveProgressLoaded = true;
      store.dataRevision++;
    }
    return res;
  }

  static async syncLiveOtp(store: ShuYoStore): Promise<LiveOtpTokenResult> {
    const res: LiveOtpTokenResult = await OtpTokenApiService.fetchLiveToken(store.webVpnEnabled);
    if (res.ok && res.code.length === 6) {
      store.otpCode = res.code;
      store.otpRemainingSec = res.remainingSec;
      store.liveOtpLoaded = true;
      store.webVpnConnected = res.usedWebVpn || store.webVpnConnected;
      store.dataRevision++;
    }
    return res;
  }

  static async connectWebVpn(store: ShuYoStore): Promise<WebVpnHandshakeResult> {
    const res = await WebVpnGatewayService.ensureSession();
    store.webVpnConnected = res.ok;
    store.dataRevision++;
    return res;
  }

  static async syncAnnouncements(
    store: ShuYoStore,
    extraSourceIds: Array<string> = [],
    forceRefresh: boolean = false
  ): Promise<number> {
    store.isLoadingAnnouncements = true;
    try {
      const targetIds: Array<string> = store.announcementSources
        .filter((s: AnnouncementSourceItem) => s.followed)
        .map((s: AnnouncementSourceItem) => s.id);
      for (let i = 0; i < extraSourceIds.length; i++) {
        if (targetIds.indexOf(extraSourceIds[i]) < 0) {
          targetIds.push(extraSourceIds[i]);
        }
      }
      const liveItems: Array<AnnouncementItem> =
        await AnnouncementApiService.fetchLiveAnnouncements(targetIds, forceRefresh);
      if (liveItems.length > 0) {
        const replacedSet: Set<string> = new Set<string>(targetIds);
        const existingLive: Array<AnnouncementItem> = store.liveAnnouncementsLoaded ? store.announcements : [];
        store.announcements = AnnouncementApiService.mergeAndDedupe(existingLive, liveItems, replacedSet);
        store.liveAnnouncementsLoaded = true;
        AppPrefsService.recomputeUnreadCount(undefined, store);
        store.dataRevision++;
        void ReminderService.checkAndNotifyAnnouncements(undefined, store, false);
        return liveItems.length;
      }
      return 0;
    } finally {
      store.isLoadingAnnouncements = false;
    }
  }

  static async syncSingleAnnouncementSource(
    store: ShuYoStore,
    sourceId: string,
    forceRefresh: boolean = false
  ): Promise<number> {
    store.isLoadingAnnouncements = true;
    try {
      const liveItems: Array<AnnouncementItem> =
        await AnnouncementApiService.fetchLiveAnnouncements([sourceId], forceRefresh);
      if (liveItems.length > 0) {
        const replacedSet: Set<string> = new Set<string>([sourceId]);
        const existingLive: Array<AnnouncementItem> = store.liveAnnouncementsLoaded ? store.announcements : [];
        store.announcements = AnnouncementApiService.mergeAndDedupe(existingLive, liveItems, replacedSet);
        store.liveAnnouncementsLoaded = true;
        AppPrefsService.recomputeUnreadCount(undefined, store);
        store.dataRevision++;
        return liveItems.length;
      }
      return 0;
    } finally {
      store.isLoadingAnnouncements = false;
    }
  }

  static async syncCourseReviews(store: ShuYoStore): Promise<number> {
    store.isLoadingRate = true;
    try {
      const payload: RateHomePayload | undefined = await CourseReviewApiService.fetchRateHome();
      if (payload !== undefined && payload.units.length > 0) {
        const scheduleUnits: Array<RateUnitItem> = store.rateUnits.filter(
          (u: RateUnitItem) => u.inMySchedule
        );
        const existingIds: Set<string> = new Set<string>(scheduleUnits.map((u: RateUnitItem) => u.id));
        const merged: Array<RateUnitItem> = [...scheduleUnits];
        for (let i = 0; i < payload.units.length; i++) {
          if (!existingIds.has(payload.units[i].id)) {
            merged.push(payload.units[i]);
          }
        }
        store.rateUnits = merged;
        if (payload.recentUnits.length > 0) {
          store.rateRecentUnits = payload.recentUnits;
        }
        if (payload.colleges.length > 1) {
          store.rateColleges = payload.colleges;
          store.rateCollegeIndex = 0;
        }
        store.liveRateLoaded = true;
        store.dataRevision++;
        return payload.units.length;
      }
      return 0;
    } finally {
      store.isLoadingRate = false;
    }
  }

  static async syncClassrooms(
    store: ShuYoStore,
    daysOffset: number = 0,
    buildingName: string = AppPrefsService.str($r('app.string.building_all'))
  ): Promise<LiveClassroomFetchResult> {
    store.isLoadingClassrooms = true;
    try {
      const campusName: string = store.campusNames[store.classroomCampusIndex] ?? AppPrefsService.str($r('app.string.campus_baoshan'));
      const result: LiveClassroomFetchResult = await ClassroomApiService.fetchLiveClassrooms(
        store.webVpnEnabled,
        daysOffset,
        buildingName,
        campusName
      );
      store.liveClassroomHint = result.message;
      if (result.ok && result.rooms.length > 0) {
        store.classrooms = result.rooms;
        const buildings: Array<string> = [AppPrefsService.str($r('app.string.building_all'))];
        for (let i = 0; i < result.buildings.length; i++) {
          if (result.buildings[i].campusName === campusName && buildings.indexOf(result.buildings[i].name) < 0) {
            buildings.push(result.buildings[i].name);
          }
        }
        for (let i = 0; i < result.rooms.length; i++) {
          const bName: string = result.rooms[i].buildingName;
          if (buildings.indexOf(bName) < 0) {
            buildings.push(bName);
          }
        }
        store.classroomBuildings = buildings;
        if (store.classroomBuildingIndex >= buildings.length) {
          store.classroomBuildingIndex = 0;
        }
        store.liveClassroomLoaded = true;
        store.dataRevision++;
      }
      return result;
    } finally {
      store.isLoadingClassrooms = false;
    }
  }

  static async syncCalendar(
    store: ShuYoStore,
    customUrl?: string,
    customTitle?: string
  ): Promise<boolean> {
    store.isLoadingCalendar = true;
    try {
      const info: LiveCalendarInfo | undefined = customUrl !== undefined && customUrl.length > 0
        ? await CalendarApiService.fetchCalendarByUrl(customUrl, customTitle ?? AppPrefsService.str($r('app.string.svc_cal_shu_title')))
        : await CalendarApiService.fetchCurrentCalendar();
      if (info !== undefined) {
        store.liveCalendarTitle = info.title;
        store.liveCalendarImages = info.imageUrls;
        store.liveCalendarPdfUrl = info.pdfUrl;
        store.liveCalendarLoaded = true;
        store.dataRevision++;
        return true;
      }
      return false;
    } finally {
      store.isLoadingCalendar = false;
    }
  }

  static async fetchCalendarArchives(): Promise<Array<CalendarArchiveEntry>> {
    return await CalendarApiService.fetchArchiveEntries();
  }
}
