import { common } from '@kit.AbilityKit';
import { uniformTypeDescriptor } from '@kit.ArkData';
import { fileIo, fileUri } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { systemShare } from '@kit.ShareKit';
import { SHU_SECTION_SLOTS } from '../data/ShuYoDemoStore';
import { CourseSession, SectionTimeSlot, TermScheduleBundle } from '../model/ShuYoModels';
import { AppPrefsService } from './AppPrefsService';

const DOMAIN = 0x0023;
const TAG = 'ScheduleIcsExport';

export interface IcsExportResult {
  ok: boolean;
  eventCount: number;
  message: string;
}

/**
 * 标准 RFC 5545 日历日程（.ics）导出与鸿蒙系统分享服务：
 * - 生成含 Asia/Shanghai 时区定义与课前 15 分钟提醒的标准 .ics 文件
 * - 通过 @kit.ShareKit（systemShare）拉起系统分享面板，可直接导入系统日历或分享给好友
 */
export class ScheduleIcsExportService {
  static async exportAndShare(
    context: common.UIAbilityContext,
    bundle: TermScheduleBundle,
    currentWeek: number
  ): Promise<IcsExportResult> {
    if (bundle.sessions.length === 0) {
      return { ok: false, eventCount: 0, message: AppPrefsService.str($r('app.string.svc_ics_empty')) };
    }

    const built: BuiltIcsPayload = ScheduleIcsExportService.buildIcsContent(bundle, currentWeek);
    if (built.eventCount === 0) {
      return { ok: false, eventCount: 0, message: AppPrefsService.str($r('app.string.svc_ics_none_generated')) };
    }

    try {
      const safeTerm: string = bundle.termKey.replace(/[^A-Za-z0-9_-]/g, '_');
      const fileName: string = `SHU_${safeTerm}_schedule.ics`;
      const filePath: string = `${context.filesDir}/${fileName}`;
      const file: fileIo.File = fileIo.openSync(
        filePath,
        fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC | fileIo.OpenMode.READ_WRITE
      );
      try {
        fileIo.writeSync(file.fd, built.content);
      } finally {
        fileIo.closeSync(file.fd);
      }

      const uri: string = fileUri.getUriFromPath(filePath);
      const utd: string = uniformTypeDescriptor.getUniformDataTypeByFilenameExtension(
        '.ics',
        uniformTypeDescriptor.UniformDataType.CALENDAR
      ) || uniformTypeDescriptor.UniformDataType.ICS;

      const sharedData: systemShare.SharedData = new systemShare.SharedData({
        utd: utd,
        uri: uri,
        title: AppPrefsService.fmt($r('app.string.svc_ics_title_fmt'), bundle.termLabel),
        description: AppPrefsService.fmt($r('app.string.svc_ics_desc_fmt'), built.eventCount)
      });
      const controller: systemShare.ShareController = new systemShare.ShareController(sharedData);
      await controller.show(context, {
        selectionMode: systemShare.SelectionMode.SINGLE,
        previewMode: systemShare.SharePreviewMode.DETAIL
      });

      return {
        ok: true,
        eventCount: built.eventCount,
        message: AppPrefsService.fmt($r('app.string.svc_ics_done_fmt'), built.eventCount)
      };
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'exportAndShare failed: %{private}s', JSON.stringify(err));
      return { ok: false, eventCount: 0, message: AppPrefsService.str($r('app.string.svc_ics_share_fail')) };
    }
  }

  private static resolveTermStartMonday(bundle: TermScheduleBundle, currentWeek: number): Date {
    const now: Date = new Date();
    const todayMidnight: Date = new Date(now.getFullYear(), now.getMonth(), now.getDate());
    const jsDay: number = todayMidnight.getDay();
    const offsetToMon: number = jsDay === 0 ? 6 : jsDay - 1;
    const thisWeekMonday: Date = new Date(todayMidnight.getTime() - offsetToMon * 24 * 3600 * 1000);
    const weekShift: number = Math.max(1, currentWeek) - 1;
    if (bundle.termKey.length > 0) {
      return new Date(thisWeekMonday.getTime() - weekShift * 7 * 24 * 3600 * 1000);
    }
    return thisWeekMonday;
  }

  private static escapeIcs(raw: string): string {
    return raw
      .replace(/\\/g, '\\\\')
      .replace(/;/g, '\\;')
      .replace(/,/g, '\\,')
      .replace(/\r?\n/g, '\\n');
  }

  private static fmtDateTime(d: Date, hhmm: string): string {
    const parts: Array<string> = hhmm.split(':');
    const hh: string = (parts[0] ?? '08').padStart(2, '0');
    const mm: string = (parts[1] ?? '00').padStart(2, '0');
    const yyyy: string = String(d.getFullYear());
    const mo: string = String(d.getMonth() + 1).padStart(2, '0');
    const dd: string = String(d.getDate()).padStart(2, '0');
    return `${yyyy}${mo}${dd}T${hh}${mm}00`;
  }

  private static fmtUtcStamp(): string {
    const now: Date = new Date();
    const yyyy: string = String(now.getUTCFullYear());
    const mo: string = String(now.getUTCMonth() + 1).padStart(2, '0');
    const dd: string = String(now.getUTCDate()).padStart(2, '0');
    const hh: string = String(now.getUTCHours()).padStart(2, '0');
    const mi: string = String(now.getUTCMinutes()).padStart(2, '0');
    const ss: string = String(now.getUTCSeconds()).padStart(2, '0');
    return `${yyyy}${mo}${dd}T${hh}${mi}${ss}Z`;
  }

  private static buildIcsContent(bundle: TermScheduleBundle, currentWeek: number): BuiltIcsPayload {
    const termMonday: Date = ScheduleIcsExportService.resolveTermStartMonday(bundle, currentWeek);
    const dtStamp: string = ScheduleIcsExportService.fmtUtcStamp();
    const lines: Array<string> = [
      'BEGIN:VCALENDAR',
      'VERSION:2.0',
      'PRODID:-//SHUYo//HarmonyOS Schedule//ZH',
      'CALSCALE:GREGORIAN',
      'METHOD:PUBLISH',
      `X-WR-CALNAME:${ScheduleIcsExportService.escapeIcs(AppPrefsService.fmt($r('app.string.svc_ics_calname_fmt'), bundle.termLabel))}`,
      'X-WR-TIMEZONE:Asia/Shanghai',
      'BEGIN:VTIMEZONE',
      'TZID:Asia/Shanghai',
      'BEGIN:STANDARD',
      'DTSTART:19700101T000000',
      'TZOFFSETFROM:+0800',
      'TZOFFSETTO:+0800',
      'TZNAME:CST',
      'END:STANDARD',
      'END:VTIMEZONE'
    ];

    let count: number = 0;
    for (let i = 0; i < bundle.sessions.length; i++) {
      const s: CourseSession = bundle.sessions[i];
      const startSlot: SectionTimeSlot = SHU_SECTION_SLOTS[Math.max(0, s.startSection - 1)] ?? SHU_SECTION_SLOTS[0];
      const endSlot: SectionTimeSlot = SHU_SECTION_SLOTS[Math.max(0, s.endSection - 1)] ?? startSlot;
      const desc: string = AppPrefsService.fmt(
        $r('app.string.svc_ics_event_desc_fmt'),
        s.teacherName,
        s.courseCode,
        s.weeksText,
        s.credit
      );

      for (let w = 0; w < s.weeks.length; w++) {
        const weekNo: number = s.weeks[w];
        const dayOffset: number = (weekNo - 1) * 7 + (s.weekday - 1);
        const eventDate: Date = new Date(termMonday.getTime() + dayOffset * 24 * 3600 * 1000);
        lines.push('BEGIN:VEVENT');
        lines.push(`UID:shuyo-${bundle.termKey}-${s.id}-w${weekNo}@hi.shu.app`);
        lines.push(`DTSTAMP:${dtStamp}`);
        lines.push(`DTSTART;TZID=Asia/Shanghai:${ScheduleIcsExportService.fmtDateTime(eventDate, startSlot.startTime)}`);
        lines.push(`DTEND;TZID=Asia/Shanghai:${ScheduleIcsExportService.fmtDateTime(eventDate, endSlot.endTime)}`);
        lines.push(`SUMMARY:${ScheduleIcsExportService.escapeIcs(s.courseName)}`);
        lines.push(`LOCATION:${ScheduleIcsExportService.escapeIcs(`${s.location} · ${s.campus}`)}`);
        lines.push(`DESCRIPTION:${ScheduleIcsExportService.escapeIcs(desc)}`);
        if (s.reminderEnabled) {
          lines.push('BEGIN:VALARM');
          lines.push('ACTION:DISPLAY');
          lines.push('TRIGGER:-PT15M');
          lines.push(`DESCRIPTION:${ScheduleIcsExportService.escapeIcs(AppPrefsService.fmt($r('app.string.svc_ics_alarm_fmt'), s.courseName, s.location))}`);
          lines.push('END:VALARM');
        }
        lines.push('END:VEVENT');
        count++;
      }
    }

    lines.push('END:VCALENDAR');
    return { content: lines.join('\r\n') + '\r\n', eventCount: count };
  }
}

interface BuiltIcsPayload {
  content: string;
  eventCount: number;
}
