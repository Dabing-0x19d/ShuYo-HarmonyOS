import { courseAccentColor } from '../common/ShuYoTheme';
import { SHU_SECTION_SLOTS } from '../data/ShuYoFixtureData';
import { CourseSession, SectionTimeSlot } from '../model/ShuYoModels';
import {
  DayCardCourseItem,
  WeekCardBandColumn,
  WeekCardGridCell,
  WeekCardGridRow
} from '../widget/model/WidgetModels';
import { AppPrefsService } from './AppPrefsService';

const BAND_PAIR_GROUPS: Array<Array<number>> = [[1, 3], [5, 7], [9, 11]];

/**
 * 桌面卡片列表与合并网格行载荷构造器（从 WidgetDataBridge 拆分，保持单文件 <= 500 行）。
 */
export class WidgetPayloadBuilder {
  static buildDayItems(weekList: Array<CourseSession>, weekday: number): Array<DayCardCourseItem> {
    const todayList: Array<CourseSession> = weekList
      .filter((s: CourseSession) => s.weekday === weekday)
      .sort((a: CourseSession, b: CourseSession) => a.startSection - b.startSection);
    return todayList.map((c: CourseSession): DayCardCourseItem => {
      const startSlot: SectionTimeSlot | undefined = SHU_SECTION_SLOTS[Math.max(0, c.startSection - 1)];
      const endSlot: SectionTimeSlot | undefined = SHU_SECTION_SLOTS[Math.max(0, c.endSection - 1)];
      const timeRange: string = startSlot !== undefined && endSlot !== undefined
        ? `${startSlot.startTime}-${endSlot.endTime}`
        : '';
      return {
        id: c.id,
        courseName: c.courseName,
        sectionText: AppPrefsService.fmt($r('app.string.section_range_short_fmt'), c.startSection, c.endSection),
        timeRange: timeRange,
        location: c.location,
        teacherName: c.teacherName,
        colorHex: courseAccentColor(c.courseCode)
      };
    });
  }

  private static buildSlotCell(
    allSessions: Array<CourseSession>,
    weekList: Array<CourseSession>,
    day: number,
    pairStart: number,
    showNonCurrentWeek: boolean
  ): WeekCardGridCell {
    let hit: CourseSession | undefined = undefined;
    let isNonCurrent: boolean = false;
    for (let i = 0; i < weekList.length; i++) {
      const s: CourseSession = weekList[i];
      if (s.weekday === day && s.startSection <= pairStart + 1 && s.endSection >= pairStart) {
        hit = s;
        break;
      }
    }
    if (hit === undefined && showNonCurrentWeek) {
      for (let i = 0; i < allSessions.length; i++) {
        const s: CourseSession = allSessions[i];
        if (s.weekday === day && s.startSection <= pairStart + 1 && s.endSection >= pairStart) {
          hit = s;
          isNonCurrent = true;
          break;
        }
      }
    }
    if (hit !== undefined) {
      return {
        key: `${pairStart}-${day}-${hit.id}-${isNonCurrent ? 'n' : 'c'}`,
        courseName: isNonCurrent
          ? AppPrefsService.fmt($r('app.string.widget_non_current_prefix'), hit.courseName)
          : hit.courseName,
        location: hit.location,
        colorHex: isNonCurrent ? '#8A94A6' : courseAccentColor(hit.courseCode),
        occupied: true,
        isNonCurrentWeek: isNonCurrent
      };
    }
    return {
      key: `${pairStart}-${day}-empty`,
      courseName: '',
      location: '',
      colorHex: '',
      occupied: false,
      isNonCurrentWeek: false
    };
  }

  static buildGridRows(
    allSessions: Array<CourseSession>,
    weekList: Array<CourseSession>,
    showWeekend: boolean,
    showNonCurrentWeek: boolean
  ): Array<WeekCardGridRow> {
    const maxDay: number = showWeekend ? 7 : 5;
    const rows: Array<WeekCardGridRow> = [];
    for (let b = 0; b < BAND_PAIR_GROUPS.length; b++) {
      const topStart: number = BAND_PAIR_GROUPS[b][0];
      const botStart: number = BAND_PAIR_GROUPS[b][1];
      const topSlot: SectionTimeSlot | undefined = SHU_SECTION_SLOTS[topStart - 1];
      const botSlot: SectionTimeSlot | undefined = SHU_SECTION_SLOTS[botStart - 1];
      const columns: Array<WeekCardBandColumn> = [];
      for (let day = 1; day <= maxDay; day++) {
        const topCell: WeekCardGridCell = WidgetPayloadBuilder.buildSlotCell(
          allSessions, weekList, day, topStart, showNonCurrentWeek
        );
        const botCell: WeekCardGridCell = WidgetPayloadBuilder.buildSlotCell(
          allSessions, weekList, day, botStart, showNonCurrentWeek
        );
        const merged: boolean = topCell.occupied && botCell.occupied &&
          topCell.courseName === botCell.courseName &&
          topCell.location === botCell.location &&
          topCell.isNonCurrentWeek === botCell.isNonCurrentWeek;
        columns.push({
          colKey: `col-${topStart}-${day}-${merged ? 'm' : 's'}-${topCell.key}-${botCell.key}`,
          merged: merged,
          top: topCell,
          bottom: botCell
        });
      }
      rows.push({
        rowKey: `band-${topStart}-${maxDay}-${columns.map((c: WeekCardBandColumn) => c.colKey).join('|')}`,
        sectionLabel: `${topStart}-${topStart + 1}`,
        timeStart: topSlot !== undefined ? topSlot.startTime : '',
        bottomSectionLabel: `${botStart}-${botStart + 1}`,
        bottomTimeStart: botSlot !== undefined ? botSlot.startTime : '',
        columns: columns
      });
    }
    return rows;
  }
}
