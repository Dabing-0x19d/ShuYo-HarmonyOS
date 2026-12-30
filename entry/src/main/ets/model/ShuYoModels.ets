export enum CampusSystemMode {
  UNDERGRADUATE = 'undergraduate',
  GRADUATE = 'graduate'
}

export interface CourseSession {
  id: string;
  courseCode: string;
  courseName: string;
  teacherName: string;
  location: string;
  building: string;
  weekday: number; // 1 = 周一 .. 7 = 周日
  startSection: number; // 1..12
  endSection: number; // 1..12
  weeksText: string;
  weeks: Array<number>;
  credit: string;
  hoursDetail: string;
  campus: string;
  reminderEnabled: boolean;
}

export interface SectionTimeSlot {
  index: number;
  startTime: string;
  endTime: string;
}

export interface TermScheduleBundle {
  termKey: string;
  termLabel: string;
  studentName: string;
  studentId: string;
  majorName: string;
  sessions: Array<CourseSession>;
  untimedCourses?: Array<CourseSession>;
}

export interface ProgressCourseItem {
  code: string;
  name: string;
  status: string; // '已通过' | '修读中' | '未修读'
  credits: string;
  grade: string;
  gradePoint: string;
  termLabel: string;
  nature: string;
}

export interface ProgressModuleNode {
  id: string;
  name: string;
  requiredCredits: number;
  earnedCredits: number;
  courses: Array<ProgressCourseItem>;
}

export interface AcademicRankingInfo {
  termLabel: string;
  collegeName: string;
  majorName: string;
  gpa: string;
  collegeRank: number;
  collegeCount: number;
  majorRank: number;
  majorCount: number;
  plannedCourses: number;
  passedCourses: number;
  ongoingCourses: number;
}

export interface ClassroomCourseEntry {
  courseName: string;
  teacherName: string;
  startSection: number;
  endSection: number;
  weeksText: string;
}

export interface ClassroomItem {
  id: string;
  roomName: string;
  buildingName: string;
  campusName: string;
  floorName: string;
  roomType: string;
  seats: number;
  occupiedSections: Array<number>; // 被占用的节次 1..12
  courses?: Array<ClassroomCourseEntry>;
}

export interface AnnouncementContentBlock {
  kind: 'text' | 'image' | 'link' | 'table';
  text: string;
  url?: string;
  rows?: Array<Array<string>>;
}

export interface AnnouncementItem {
  id: string;
  title: string;
  sourceId: string;
  sourceName: string;
  dateText: string;
  department: string;
  summary: string;
  paragraphs: Array<string>;
  articleUrl?: string;
}

export interface ScheduleDisplaySettings {
  colorful: boolean;
  showTeacher: boolean;
  showCredit: boolean;
  showNote: boolean;
  showNonCurrentWeek: boolean;
  colorSeed: number;
}

export interface SavedFriendSchedule {
  id: string;
  ownerName: string;
  termLabel: string;
  code: string;
  savedAt: string;
  sessions: Array<CourseSession>;
}

export interface HomeModuleItem {
  id: string;
  title: string;
  visible: boolean;
}

export interface AnnouncementSourceItem {
  id: string;
  name: string;
  followed: boolean;
}

export interface CampusCardBillItem {
  id: string;
  merchant: string;
  payTime: string;
  amount: number; // 正数消费，负数充值
  daysAgo: number;
}

export interface RateUnitItem {
  id: string;
  courseCode: string;
  courseName: string;
  teacherId?: string;
  teacherName: string;
  college: string;
  credits: string;
  averageScore: number; // 0.0 - 10.0
  reviewCount: number;
  gradingTag: string; // '给分宽松' | '给分合理' | '要求严格'
  highlightTags: Array<string>;
  inMySchedule: boolean;
  myOverall: number; // 0 未评，1..5 已评
  myGrading: string;
  myExperienceTags: Array<string>;
}

export interface LibrarySeatItem {
  seatId: string;
  seatNo: string;
  status: string; // 'free' | 'busy' | 'disabled' | 'booked'
}

export interface LibraryBookingRecord {
  id: string;
  venueName: string;
  areaName: string;
  seatNo: string;
  day: string;
  timeRange: string;
  status: string; // '已预约' | '待签到' | '使用中' | '已取消' | '已退座'
  backend?: string; // 'there' | 'chaoxing' | 'local'
  roomId?: string;
  canCancel?: boolean;
  canSign?: boolean;
  canFinish?: boolean;
}

export interface CampusLandmarkItem {
  id: string;
  name: string;
  campus: string;
  category: string;
  walkHint: string;
  description: string;
}

export interface CalendarMilestoneItem {
  weekRange: string;
  dateRange: string;
  title: string;
  detail: string;
}

export enum SubPageRoute {
  CLASSROOM = 'classroom',
  ANNOUNCEMENTS = 'announcements',
  LIBRARY = 'library',
  CAMPUS_MAP = 'campus_map',
  CALENDAR = 'academic_calendar',
  SCHEDULE_SHARE = 'schedule_share',
  SHUYO_CONTENT = 'shuyo_content',
  SETTINGS = 'settings',
  LOGIN = 'login'
}

export enum ActiveSheetKind {
  NONE = 'none',
  COURSE_DETAIL = 'course_detail',
  CAMPUS_CARD = 'campus_card',
  OTP_TOKEN = 'otp_token',
  RATE_DETAIL = 'rate_detail',
  ANNOUNCEMENT_DETAIL = 'announcement_detail',
  ANNOUNCEMENT_SOURCES = 'announcement_sources',
  LIBRARY_RESERVE = 'library_reserve',
  ACCOUNT_AND_STYLE = 'account_and_style',
  CLASSROOM_DETAIL = 'classroom_detail',
  SHU_LOGIN = 'shu_login'
}
