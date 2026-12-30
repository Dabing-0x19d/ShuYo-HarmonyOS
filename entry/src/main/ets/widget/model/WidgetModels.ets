/**
 * 桌面卡片轻量化纯数据模型（供卡片 UI 与 FormExtensionAbility 共用，不含重模块依赖）。
 */
export interface DayCardCourseItem {
  id: string;
  courseName: string;
  sectionText: string;
  timeRange: string;
  location: string;
  teacherName: string;
  colorHex: string;
}

export interface WeekCardGridCell {
  key: string;
  courseName: string;
  location: string;
  colorHex: string;
  occupied: boolean;
  isNonCurrentWeek: boolean;
}

export interface WeekCardBandColumn {
  colKey: string;
  merged: boolean;
  top: WeekCardGridCell;
  bottom: WeekCardGridCell;
}

export interface WeekCardGridRow {
  rowKey: string;
  sectionLabel: string;
  timeStart: string;
  bottomSectionLabel: string;
  bottomTimeStart: string;
  columns: Array<WeekCardBandColumn>;
}

export interface DayCardPayload {
  accentHex: string;
  termLabel: string;
  weekLabel: string;
  todayHeader: string;
  dateShort: string;
  courseCountText: string;
  dimension: number;
  cellHeight: number;
  cellRadius: number;
  cellBorderWidth: number;
  cellOpacity: number;
  centerText: boolean;
  hasBgImage: boolean;
  bgImgName: string;
  formImages?: Record<string, number>;
  dayItems: Array<DayCardCourseItem>;
}

export interface WeekCardPayload {
  accentHex: string;
  termLabel: string;
  weekNumber: number;
  weekLabel: string;
  todayWeekday: number;
  weekCourseCount: number;
  dimension: number;
  showWeekend: boolean;
  cellHeight: number;
  cellRadius: number;
  cellBorderWidth: number;
  cellOpacity: number;
  centerText: boolean;
  transparentEmptyCell: boolean;
  hasBgImage: boolean;
  bgImgName: string;
  formImages?: Record<string, number>;
  gridRows: Array<WeekCardGridRow>;
}

export interface UnifiedCardPayload {
  accentHex: string;
  termLabel: string;
  weekNumber: number;
  weekLabel: string;
  todayWeekday: number;
  todayHeader: string;
  dateShort: string;
  courseCountText: string;
  weekCourseCount: number;
  dimension: number;
  showWeekend: boolean;
  cellHeight: number;
  cellRadius: number;
  cellBorderWidth: number;
  cellOpacity: number;
  centerText: boolean;
  transparentEmptyCell: boolean;
  hasBgImage: boolean;
  bgImgName: string;
  formImages?: Record<string, number>;
  dayItems: Array<DayCardCourseItem>;
  gridRows: Array<WeekCardGridRow>;
}

export const FORM_NAME_WEEK: string = 'week_schedule_card';
export const FORM_NAME_DAY: string = 'day_schedule_card';
