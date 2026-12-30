import { MaterialPresetMode } from '../common/MaterialManager';
import { resolvePalette } from '../common/ShuYoTheme';
import { TermWeekHelper } from '../common/TermWeekHelper';
import {
  AcademicRankingInfo,
  AnnouncementItem,
  AnnouncementSourceItem,
  CalendarMilestoneItem,
  CampusCardBillItem,
  CampusLandmarkItem,
  CampusSystemMode,
  ClassroomItem,
  CourseSession,
  HomeModuleItem,
  LibraryBookingRecord,
  LibrarySeatItem,
  ProgressModuleNode,
  RateUnitItem,
  SavedFriendSchedule,
  SectionTimeSlot,
  TermScheduleBundle
} from '../model/ShuYoModels';
import {
  createDemoAnnouncements,
  createDemoCalendarMilestones,
  createDemoCampusCardBills,
  createDemoClassrooms,
  createDemoLandmarks,
  createDemoProgressModules,
  createDemoRateUnits,
  createDemoScheduleBundles,
  SHU_SECTION_SLOTS
} from './ShuYoFixtureData';
import {
  buildFallbackLibrarySeats,
  createDefaultRankingInfo,
  DEFAULT_FAVORITE_THEME_COLORS,
  getDefaultCampusNames,
  getDefaultClassroomBuildings,
  getDefaultClassroomSections,
  getDefaultClassroomTypes,
  getDefaultLibraryAreas,
  getDefaultLibrarySlots,
  getDefaultLibraryVenues,
  getDefaultRateColleges,
  getDefaultRateSortLabels
} from './ShuYoStoreConstants';
import { AnnouncementApiService } from '../services/AnnouncementApiService';
import { AcademicTermRef } from '../services/AcademicTransportHelper';
import { AppPrefsService } from '../services/AppPrefsService';
import { RealSessionBackup, ShuYoStoreSessionHelper } from './ShuYoStoreSessionHelper';

export const SHUYO_STORE_KEY: string = 'shuyo_demo_store_v1';
export { SHU_SECTION_SLOTS };

@ObservedV2
export class ShuYoStore {
  @Trace campusSystem: CampusSystemMode = CampusSystemMode.UNDERGRADUATE;
  @Trace isDemoMode: boolean = true;
  @Trace isLoggedIn: boolean = false;
  @Trace studentId: string = '00000001';
  @Trace studentName: string = AppPrefsService.str($r('app.string.default_student_name'));
  @Trace customNickname: string = '';
  @Trace eportalAccessToken: string = '';

  get displayName(): string {
    const nick: string = this.customNickname.trim();
    return nick.length > 0 ? nick : this.studentName;
  }
  @Trace preferredCampusIndex: number = 0;
  @Trace webVpnEnabled: boolean = true;
  @Trace campusSkyEnabled: boolean = true;
  @Trace widgetRefreshMode: string = 'auto24h'; // 'auto24h' | 'manual'
  @Trace paletteId: string = 'shu_blue';
  @Trace customAccentHex: string = '';
  @Trace favoriteThemeColors: Array<string> = [...DEFAULT_FAVORITE_THEME_COLORS];
  @Trace pointLightEnabled: boolean = true;
  @Trace pointLightBright: boolean = true;
  @Trace pointLightIntensity: number = 1.6;
  @Trace materialPreset: MaterialPresetMode = MaterialPresetMode.EXQUISITE;
  @Trace immersiveEnabled: boolean = true;

  // 提醒中心：代理提醒、实况窗与通知公告开关及微调配置
  @Trace agentReminderEnabled: boolean = false;
  @Trace courseLeadMinutes: number = 15;
  @Trace reminderSoundMode: number = 0; // 0:响铃与振动 1:仅振动 2:静音横幅
  @Trace reminderSnoozeMinutes: number = 5; // 0:不重复 5 / 10
  @Trace libraryReminderEnabled: boolean = false;
  @Trace libraryLeadMinutes: number = 15; // 10 / 15 / 30
  @Trace courseReminderIds: Array<string> = [];

  @Trace liveViewEnabled: boolean = false;
  @Trace libraryLiveViewEnabled: boolean = false;
  @Trace liveViewLeadMinutes: number = 15; // 10 / 15 / 30 / 0(仅上课中)
  @Trace liveViewKeepMinutes: number = 5; // 0 / 5 / 15 / 30
  @Trace liveViewCapsuleMode: number = 0; // 0:时间与教室 1:课程与倒计时 2:仅倒计时

  @Trace announcementNotifyEnabled: boolean = false;
  @Trace urgentNoticeNotifyEnabled: boolean = false;
  @Trace announcementScopeMode: number = 0; // 0:仅已关注来源 1:全部校园公告
  @Trace quietHoursMode: number = 1; // 0:关闭 1:22:00-08:00 2:23:00-07:30

  get activeAccentHex(): string {
    if (this.customAccentHex.length >= 7) {
      return this.customAccentHex;
    }
    return resolvePalette(this.paletteId).accentHex;
  }

  @Trace selectedTermIndex: number = 0;
  @Trace selectedWeek: number = 1;
  @Trace primaryTermKey: string = '';
  @Trace availableAcademicTerms: Array<AcademicTermRef> = [];
  @Trace scheduleViewIsList: boolean = false;
  @Trace scheduleBundles: Array<TermScheduleBundle> = [];

  @Trace rankingInfo: AcademicRankingInfo = createDefaultRankingInfo();
  @Trace progressModules: Array<ProgressModuleNode> = [];

  @Trace classroomCampusIndex: number = 0;
  @Trace classroomBuildingIndex: number = 0;
  @Trace classroomSectionIndex: number = 0;
  @Trace classroomTypeIndex: number = 0;
  @Trace classrooms: Array<ClassroomItem> = [];

  @Trace announcementSources: Array<AnnouncementSourceItem> = [];
  @Trace announcements: Array<AnnouncementItem> = [];
  @Trace unreadNoticeCount: number = 2;

  @Trace rateUnits: Array<RateUnitItem> = [];
  @Trace rateRecentUnits: Array<RateUnitItem> = [];
  @Trace rateCollegeIndex: number = 0;
  @Trace rateSortIndex: number = 0;
  @Trace rateScheduleCollapsed: boolean = false;
  @Trace rateRecentCollapsed: boolean = false;
  @Trace rateFeaturedCollapsed: boolean = false;

  // 课表显示设置与随机配色（对齐 ShuYo AcademicScheduleDisplaySettings）
  @Trace scheduleColorful: boolean = true;
  @Trace scheduleShowTeacher: boolean = true;
  @Trace scheduleShowCredit: boolean = false;
  @Trace scheduleShowNote: boolean = false;
  @Trace scheduleShowNonCurrentWeek: boolean = false;
  @Trace scheduleColorSeed: number = 0;
  @Trace savedFriendSchedules: Array<SavedFriendSchedule> = [];

  // 学业显示隐私设置（对齐 ShuYo AcademicProgressDisplaySettings）
  @Trace progressShowGpa: boolean = false;
  @Trace progressShowRanking: boolean = false;

  // 启动显示、深浅色主题模式与首页模块自定义
  @Trace startupTabIndex: number = 0; // 0:首页 1:课评 2:提醒 3:学业 4:日程
  @Trace colorModePref: number = 0; // 0:跟随系统 1:浅色 2:深色
  @Trace expandedHomeHeader: boolean = false; // false:默认样式 true:标题样式
  @Trace onboardingCompleted: boolean = false;
  @Trace demoModeEnabled: boolean = false; // 独立演示模式开关（支持登录态无损暂存后切换演示预览）
  @Trace latestCloudVersion: string = '';
  @Trace homeModules: Array<HomeModuleItem> = [
    { id: 'metrics', title: '核心指标（今日课程 / 校园卡 / 空教室 / 口令）', visible: true },
    { id: 'announcements', title: '校园通知公告', visible: true },
    { id: 'library', title: '图书馆预约', visible: true },
    { id: 'campus_map', title: '校园地图', visible: true },
    { id: 'calendar', title: '教学校历', visible: true },
    { id: 'schedule_share', title: '课表分享与对比', visible: true },
    { id: 'shuyo_content', title: '使用提示与反馈', visible: true }
  ];

  @Trace campusCardBalance: number = 0.00;
  @Trace campusCardStatus: string = AppPrefsService.str($r('app.string.status_normal'));
  @Trace campusCardBills: Array<CampusCardBillItem> = [];

  @Trace libraryVenueIndex: number = 0;
  @Trace libraryAreaIndex: number = 0;
  @Trace librarySlotIndex: number = 0;
  @Trace libraryDayOffset: number = 0; // 0 = 今日, 1 = 明日
  @Trace libraryStartTime: string = '08:30';
  @Trace libraryEndTime: string = '11:30';
  @Trace libraryBookings: Array<LibraryBookingRecord> = [];

  get activeLibrarySlotLabel(): string {
    const dayPrefix: string = this.libraryDayOffset === 1 ? '明日' : '今日';
    return `${dayPrefix} ${this.libraryStartTime}-${this.libraryEndTime}`;
  }

  @Trace landmarks: Array<CampusLandmarkItem> = [];
  @Trace calendarMilestones: Array<CalendarMilestoneItem> = [];

  @Trace otpCode: string = '000000';
  @Trace otpRemainingSec: number = 30;
  @Trace dataRevision: number = 0;

  // 开放免登录校园 API 实时同步状态
  @Trace liveAnnouncementsLoaded: boolean = false;
  @Trace isLoadingAnnouncements: boolean = false;
  @Trace liveRateLoaded: boolean = false;
  @Trace isLoadingRate: boolean = false;
  @Trace liveClassroomLoaded: boolean = false;
  @Trace isLoadingClassrooms: boolean = false;
  @Trace liveClassroomHint: string = '';
  @Trace liveCalendarLoaded: boolean = false;
  @Trace isLoadingCalendar: boolean = false;
  @Trace liveCalendarTitle: string = AppPrefsService.str($r('app.string.live_calendar_default_title'));
  @Trace liveCalendarImages: Array<string> = [];
  @Trace liveCalendarPdfUrl: string = '';

  // 登录态实时 API 同步状态（教务、学业、OTP、WebVPN、ShuYo 学生身份、Bootstrap 公告）
  @Trace liveScheduleLoaded: boolean = false;
  @Trace liveProgressLoaded: boolean = false;
  @Trace liveOtpLoaded: boolean = false;
  @Trace webVpnConnected: boolean = false;
  @Trace shuyoStudentVerified: boolean = false;
  @Trace urgentNoticeTitle: string = '';
  @Trace urgentNoticeContent: string = '';
  @Trace classroomDayOffset: number = 0;
  @Trace liveLibrarySeats: Array<LibrarySeatItem> = [];
  @Trace liveLibraryLoaded: boolean = false;

  readonly campusNames: Array<string> = getDefaultCampusNames();
  @Trace classroomBuildings: Array<string> = getDefaultClassroomBuildings();
  readonly classroomSectionLabels: Array<string> = getDefaultClassroomSections();
  readonly classroomTypes: Array<string> = getDefaultClassroomTypes();
  @Trace rateColleges: Array<string> = getDefaultRateColleges();
  readonly rateSortLabels: Array<string> = getDefaultRateSortLabels();
  readonly libraryVenues: Array<string> = getDefaultLibraryVenues();
  @Trace libraryAreas: Array<Array<string>> = getDefaultLibraryAreas();
  readonly libraryTimeSlots: Array<string> = getDefaultLibrarySlots();

  constructor() {
    this.scheduleBundles = createDemoScheduleBundles(this.studentName, this.studentId);
    this.selectedWeek = TermWeekHelper.computeCurrentWeek(this.scheduleBundles[0].termKey);
    this.progressModules = createDemoProgressModules();
    this.classrooms = createDemoClassrooms();
    this.announcementSources = AnnouncementApiService.buildDefaultSources();
    this.announcements = createDemoAnnouncements();
    this.rateUnits = createDemoRateUnits();
    this.campusCardBills = createDemoCampusCardBills();
    this.landmarks = createDemoLandmarks();
    this.calendarMilestones = createDemoCalendarMilestones();
    this.libraryBookings = [];
    this.refreshOtpCode();
  }

  get preferredCampusName(): string {
    return this.campusNames[this.preferredCampusIndex] ?? AppPrefsService.str($r('app.string.campus_baoshan'));
  }

  get currentBundle(): TermScheduleBundle {
    const idx: number = Math.max(0, Math.min(this.selectedTermIndex, this.scheduleBundles.length - 1));
    return this.scheduleBundles[idx];
  }

  get currentWeekSessions(): Array<CourseSession> {
    return this.currentBundle.sessions.filter((item: CourseSession) =>
      item.weeks.indexOf(this.selectedWeek) >= 0
    );
  }

  get todaySessions(): Array<CourseSession> {
    const jsDay: number = new Date().getDay();
    const weekday: number = jsDay === 0 ? 7 : jsDay;
    const todayList: Array<CourseSession> = this.currentWeekSessions.filter(
      (item: CourseSession) => item.weekday === weekday
    );
    if (todayList.length > 0 || this.isLoggedIn) {
      return todayList.sort((a: CourseSession, b: CourseSession) => a.startSection - b.startSection);
    }
    return this.currentWeekSessions
      .filter((item: CourseSession) => item.weekday === 2)
      .sort((a: CourseSession, b: CourseSession) => a.startSection - b.startSection);
  }

  get nextCourseHint(): string {
    const list: Array<CourseSession> = this.todaySessions;
    if (list.length === 0) {
      return AppPrefsService.str($r('app.string.no_course_today'));
    }
    const first: CourseSession = list[0];
    const slot: SectionTimeSlot = SHU_SECTION_SLOTS[Math.max(0, first.startSection - 1)];
    return `${first.courseName} · ${first.location} · ${slot.startTime}`;
  }

  get latestFollowedAnnouncement(): AnnouncementItem | undefined {
    const followedIds: Array<string> = this.announcementSources
      .filter((s: AnnouncementSourceItem) => s.followed)
      .map((s: AnnouncementSourceItem) => s.id);
    for (let i = 0; i < this.announcements.length; i++) {
      if (followedIds.indexOf(this.announcements[i].sourceId) >= 0) {
        return this.announcements[i];
      }
    }
    return this.announcements.length > 0 ? this.announcements[0] : undefined;
  }

  selectedClassroomTargetSections(): Array<number> {
    return ShuYoStoreSessionHelper.resolveTargetSections(this.classroomSectionIndex);
  }

  get filteredClassrooms(): Array<ClassroomItem> {
    return ShuYoStoreSessionHelper.filterClassrooms(this);
  }

  get filteredRateUnits(): Array<RateUnitItem> {
    return ShuYoStoreSessionHelper.filterRateUnits(this);
  }

  get currentLibraryAreaNames(): Array<string> {
    return this.libraryAreas[this.libraryVenueIndex] ?? this.libraryAreas[0];
  }

  getLibrarySeats(): Array<LibrarySeatItem> {
    if (this.liveLibraryLoaded && this.liveLibrarySeats.length > 0) {
      return this.liveLibrarySeats;
    }
    const venueName: string = this.libraryVenues[this.libraryVenueIndex] ?? AppPrefsService.str($r('app.string.lib_venue_main'));
    const areaList: Array<string> = this.currentLibraryAreaNames;
    const safeAreaIdx: number = Math.min(this.libraryAreaIndex, areaList.length - 1);
    const areaName: string = areaList[safeAreaIdx];
    const slotText: string = this.activeLibrarySlotLabel;
    return buildFallbackLibrarySeats(
      this.libraryVenueIndex,
      venueName,
      safeAreaIdx,
      areaName,
      slotText,
      this.libraryBookings
    );
  }

  toggleCourseReminder(courseId: string): boolean {
    const sessions: Array<CourseSession> = this.currentBundle.sessions;
    for (let i = 0; i < sessions.length; i++) {
      if (sessions[i].id === courseId) {
        const next: boolean = !sessions[i].reminderEnabled;
        sessions[i].reminderEnabled = next;
        this.syncCourseReminderIdList(courseId, next);
        this.dataRevision++;
        return next;
      }
    }
    return false;
  }

  setCourseReminder(courseId: string, enabled: boolean): void {
    const sessions: Array<CourseSession> = this.currentBundle.sessions;
    for (let i = 0; i < sessions.length; i++) {
      if (sessions[i].id === courseId) {
        sessions[i].reminderEnabled = enabled;
        this.syncCourseReminderIdList(courseId, enabled);
        this.dataRevision++;
        return;
      }
    }
  }

  setAllCurrentBundleCourseReminders(enabled: boolean): void {
    const sessions: Array<CourseSession> = this.currentBundle.sessions;
    const nextIds: Array<string> = [];
    for (let i = 0; i < sessions.length; i++) {
      sessions[i].reminderEnabled = enabled;
      if (enabled) {
        nextIds.push(sessions[i].id);
      }
    }
    this.courseReminderIds = nextIds;
    this.dataRevision++;
  }

  applySavedCourseReminderIds(): void {
    const enabledSet: Set<string> = new Set<string>(this.courseReminderIds);
    for (let b = 0; b < this.scheduleBundles.length; b++) {
      const sessions: Array<CourseSession> = this.scheduleBundles[b].sessions;
      for (let i = 0; i < sessions.length; i++) {
        if (enabledSet.has(sessions[i].id)) {
          sessions[i].reminderEnabled = true;
        }
      }
    }
  }

  private syncCourseReminderIdList(courseId: string, enabled: boolean): void {
    const idx: number = this.courseReminderIds.indexOf(courseId);
    if (enabled && idx < 0) {
      this.courseReminderIds = [...this.courseReminderIds, courseId];
    } else if (!enabled && idx >= 0) {
      this.courseReminderIds = this.courseReminderIds.filter((id: string) => id !== courseId);
    }
  }

  toggleAnnouncementSource(sourceId: string): void {
    this.announcementSources = this.announcementSources.map((src: AnnouncementSourceItem) => {
      if (src.id === sourceId) {
        return { id: src.id, name: src.name, followed: !src.followed };
      }
      return src;
    });
    this.dataRevision++;
  }

  submitCourseReview(unitId: string, overall: number, grading: string, tags: Array<string>): void {
    this.rateUnits = ShuYoStoreSessionHelper.submitReview(this.rateUnits, unitId, overall, grading, tags);
    this.dataRevision++;
  }

  reserveLibrarySeat(seatNo: string): LibraryBookingRecord {
    const rec: LibraryBookingRecord = ShuYoStoreSessionHelper.createLibraryBookingRecord(this, seatNo);
    this.libraryBookings = [rec, ...this.libraryBookings];
    this.dataRevision++;
    return rec;
  }

  cancelLibraryBooking(bookingId: string): void {
    this.libraryBookings = ShuYoStoreSessionHelper.cancelBookingById(this.libraryBookings, bookingId);
    this.dataRevision++;
  }

  private realSessionSnapshot: RealSessionBackup | undefined = undefined;

  applyRealLogin(
    studentId: string,
    studentName: string,
    accessToken: string,
    cardBalance?: number,
    cardStatus?: string,
    bills?: Array<CampusCardBillItem>
  ): void {
    this.realSessionSnapshot = undefined;
    this.isLoggedIn = true;
    this.isDemoMode = false;
    this.demoModeEnabled = false;
    this.studentId = studentId;
    this.studentName = studentName;
    this.eportalAccessToken = accessToken;
    this.liveOtpLoaded = false;
    this.otpCode = '------';
    if (cardBalance !== undefined && !isNaN(cardBalance)) {
      this.campusCardBalance = cardBalance;
    }
    if (cardStatus !== undefined && cardStatus.length > 0) {
      this.campusCardStatus = cardStatus;
    }
    if (bills !== undefined && bills.length > 0) {
      this.campusCardBills = bills;
    }
    this.dataRevision++;
  }

  setIndependentDemoMode(enabled: boolean): boolean {
    if (enabled === this.demoModeEnabled) {
      return false;
    }
    if (enabled) {
      if (this.isLoggedIn && this.realSessionSnapshot === undefined) {
        this.realSessionSnapshot = ShuYoStoreSessionHelper.captureRealSession(this);
      }
      ShuYoStoreSessionHelper.applyDemoPreviewData(this);
      return true;
    }
    this.demoModeEnabled = false;
    const snap: RealSessionBackup | undefined = this.realSessionSnapshot;
    if (snap !== undefined) {
      this.realSessionSnapshot = undefined;
      ShuYoStoreSessionHelper.restoreRealSession(this, snap);
      return true;
    }
    this.isDemoMode = !this.isLoggedIn;
    this.dataRevision++;
    return true;
  }

  get hasSuspendedRealSession(): boolean {
    return this.realSessionSnapshot !== undefined;
  }

  logoutToDemo(): void {
    this.realSessionSnapshot = undefined;
    this.isLoggedIn = false;
    this.isDemoMode = true;
    this.demoModeEnabled = false;
    this.studentId = '00000001';
    this.studentName = AppPrefsService.str($r('app.string.default_student_name'));
    this.eportalAccessToken = '';
    this.liveScheduleLoaded = false;
    this.liveProgressLoaded = false;
    this.liveOtpLoaded = false;
    this.webVpnConnected = false;
    this.shuyoStudentVerified = false;
    this.liveLibraryLoaded = false;
    this.liveLibrarySeats = [];
    this.libraryBookings = [];
    this.scheduleBundles = createDemoScheduleBundles(this.studentName, this.studentId);
    this.progressModules = createDemoProgressModules();
    this.campusCardBalance = 0.00;
    this.campusCardStatus = AppPrefsService.str($r('app.string.status_normal'));
    this.campusCardBills = createDemoCampusCardBills();
    this.refreshOtpCode();
    this.dataRevision++;
  }

  refreshOtpCode(): void {
    const nowSec: number = Math.floor(Date.now() / 1000);
    const period: number = 30;
    const rotation: number = Math.floor(nowSec / period);
    const remaining: number = period - (nowSec % period);
    const raw: number = ((rotation * 2654435761) >>> 0) % 1000000;
    this.otpCode = raw.toString().padStart(6, '0');
    this.otpRemainingSec = remaining;
  }
}
