import { CampusSystemMode, CourseSession, TermScheduleBundle } from '../model/ShuYoModels';
import { AcademicProgressApiService, AcademicProgressSyncResult } from './AcademicProgressApiService';
import {
  AcademicScheduleSyncResult,
  AcademicTermRef,
  AcademicTransportHelper,
  SCHEDULE_DATA_PATH,
  SCHEDULE_INDEX_PATH
} from './AcademicTransportHelper';
import { AppPrefsService } from './AppPrefsService';
import { GraduateScheduleApiService } from './GraduateScheduleApiService';
import { HttpHelper } from './HttpHelper';
import { RcpFetchResult, ShuSessionJar } from './ShuSessionJar';

export { AcademicProgressSyncResult, AcademicScheduleSyncResult, AcademicTermRef };

interface ParsedSelectOption {
  val: string;
  label: string;
  selected: boolean;
}

/**
 * 上海大学教务系统统一入口（本科生课表、研究生课表、学业进度与成绩排名）。
 */
export class AcademicApiService {
  static async syncSchedules(
    system: CampusSystemMode,
    studentId: string,
    allowWebVpn: boolean
  ): Promise<AcademicScheduleSyncResult> {
    if (!ShuSessionJar.hasSsoSession()) {
      return { ok: false, message: AppPrefsService.str($r('app.string.svc_acad_login_required')), bundles: [], terms: [], usedWebVpn: false };
    }
    if (system === CampusSystemMode.GRADUATE) {
      return await GraduateScheduleApiService.syncGraduateSchedules(studentId);
    }

    const res = await AcademicTransportHelper.executeUndergradWithFallback<AcademicScheduleSyncResult>(
      allowWebVpn,
      async (useWebVpn: boolean): Promise<AcademicScheduleSyncResult | undefined> => {
        const idxRes: RcpFetchResult = await AcademicTransportHelper.sendUndergradRequest(
          'GET',
          SCHEDULE_INDEX_PATH,
          useWebVpn
        );
        if (!idxRes.ok || AcademicTransportHelper.isLoginRedirectHtml(idxRes.body)) {
          return undefined;
        }
        const terms: Array<AcademicTermRef> = AcademicApiService.parseUndergradTermCatalog(idxRes.body);
        if (terms.length === 0) {
          return undefined;
        }
        const targets: Array<AcademicTermRef> = terms.slice(0, 3);
        const bundles: Array<TermScheduleBundle> = [];
        for (let i = 0; i < targets.length; i++) {
          const t: AcademicTermRef = targets[i];
          const bundle: TermScheduleBundle | undefined = await AcademicApiService.fetchUndergradScheduleForTerm(
            t,
            useWebVpn
          );
          if (bundle !== undefined && (bundle.sessions.length > 0 || i === 0)) {
            bundles.push(bundle);
          }
        }
        if (bundles.length === 0) {
          return undefined;
        }
        return {
          ok: true,
          message: AppPrefsService.fmt(
            $r('app.string.svc_acad_synced_fmt'),
            bundles[0].termLabel,
            bundles[0].sessions.length,
            useWebVpn ? AppPrefsService.str($r('app.string.svc_acad_webvpn_suffix')) : ''
          ),
          bundles: bundles,
          terms: terms,
          usedWebVpn: useWebVpn
        };
      }
    );

    if (res.value !== undefined) {
      return res.value;
    }
    return {
      ok: false,
      message: AppPrefsService.str($r('app.string.svc_acad_connect_fail')),
      bundles: [],
      terms: [],
      usedWebVpn: false
    };
  }

  static async syncAcademicProgressAndRanking(
    expectedStudentId: string,
    allowWebVpn: boolean
  ): Promise<AcademicProgressSyncResult> {
    return await AcademicProgressApiService.syncProgressAndRanking(expectedStudentId, allowWebVpn);
  }

  static async fetchSingleUndergradTermWithFallback(
    term: AcademicTermRef,
    allowWebVpn: boolean
  ): Promise<TermScheduleBundle | undefined> {
    if (!ShuSessionJar.hasSsoSession()) {
      return undefined;
    }
    const res = await AcademicTransportHelper.executeUndergradWithFallback<TermScheduleBundle>(
      allowWebVpn,
      async (useWebVpn: boolean): Promise<TermScheduleBundle | undefined> => {
        return await AcademicApiService.fetchUndergradScheduleForTerm(term, useWebVpn);
      }
    );
    return res.value;
  }

  static async fetchUndergradScheduleForTerm(
    term: AcademicTermRef,
    useWebVpn: boolean
  ): Promise<TermScheduleBundle | undefined> {
    const form: string = ShuSessionJar.buildFormBody({
      'xnm': term.yearCode,
      'xqm': term.termCode,
      'kzlx': 'ck',
      'xsdm': '',
      'kclbdm': '',
      'kclxdm': ''
    });
    const res: RcpFetchResult = await AcademicTransportHelper.sendUndergradRequest(
      'POST',
      SCHEDULE_DATA_PATH,
      useWebVpn,
      form,
      SCHEDULE_INDEX_PATH
    );
    if (!res.ok || AcademicTransportHelper.isLoginRedirectHtml(res.body)) {
      return undefined;
    }
    return AcademicApiService.parseUndergradScheduleJson(res.body, term);
  }

  private static parseUndergradTermCatalog(html: string): Array<AcademicTermRef> {
    const parseOptions = (selectId: string): Array<ParsedSelectOption> => {
      const selRegex: RegExp = new RegExp(`<select[^>]*id=["']${selectId}["'][^>]*>([\\s\\S]*?)<\\/select>`, 'i');
      const selMatch: RegExpMatchArray | null = html.match(selRegex);
      if (selMatch === null) {
        return [];
      }
      const out: Array<ParsedSelectOption> = [];
      const optRegex: RegExp = /<option([^>]*)>([\s\S]*?)<\/option>/gi;
      let m: RegExpExecArray | null = optRegex.exec(selMatch[1]);
      while (m !== null) {
        const attrs: string = m[1];
        const vMatch: RegExpMatchArray | null = attrs.match(/value=["']([^"']*)["']/i);
        const val: string = vMatch !== null ? vMatch[1].trim() : '';
        const label: string = HttpHelper.decodeHtmlEntities(m[2].replace(/<[^>]+>/g, '')).trim();
        const selected: boolean = /\bselected\b/i.test(attrs);
        if (val.length > 0) {
          out.push({ val: val, label: label.length > 0 ? label : val, selected: selected });
        }
        m = optRegex.exec(selMatch[1]);
      }
      return out;
    };

    const years: Array<ParsedSelectOption> = parseOptions('xnm');
    const sems: Array<ParsedSelectOption> = parseOptions('xqm');
    let curYear: string = '';
    let curYearLabel: string = '';
    for (let i = 0; i < years.length; i++) {
      if (years[i].selected) {
        curYear = years[i].val;
        curYearLabel = years[i].label;
        break;
      }
    }
    if (curYear.length === 0) {
      const ym: RegExpMatchArray | null = html.match(/name=["']xnm["'][^>]*value=["']([^"']+)["']/i);
      curYear = ym !== null ? ym[1].trim() : (years.length > 0 ? years[0].val : '');
      curYearLabel = curYear.length > 0 ? `${curYear}-${Number(curYear) + 1}` : '';
    }
    let curSem: string = '';
    let curSemLabel: string = '';
    for (let i = 0; i < sems.length; i++) {
      if (sems[i].selected) {
        curSem = sems[i].val;
        curSemLabel = sems[i].label;
        break;
      }
    }
    if (curSem.length === 0) {
      const sm: RegExpMatchArray | null = html.match(/name=["']xqm["'][^>]*value=["']([^"']+)["']/i);
      curSem = sm !== null ? sm[1].trim() : (sems.length > 0 ? sems[0].val : '3');
      curSemLabel = AcademicTransportHelper.termNameByCode(curSem);
    }

    const results: Array<AcademicTermRef> = [];
    const seen: Set<string> = new Set<string>();
    const pushTerm = (yCode: string, yName: string, tCode: string, tName: string): void => {
      const cleanT: string = tName.replace(/[（(].*$/, '').trim() || AcademicTransportHelper.termNameByCode(tCode);
      const cleanY: string = yName.length > 0 ? yName : `${yCode}-${Number(yCode) + 1}`;
      const key: string = `${yCode}:${tCode}`;
      if (yCode.length > 0 && tCode.length > 0 && !seen.has(key)) {
        seen.add(key);
        results.push({
          yearCode: yCode,
          termCode: tCode,
          academicYearName: cleanY,
          termName: cleanT,
          termKey: key,
          termLabel: `${cleanY} ${cleanT}`
        });
      }
    };

    pushTerm(curYear, curYearLabel, curSem, curSemLabel);
    const curYNum: number = Number(curYear) || new Date().getFullYear();
    for (let i = 0; i < years.length; i++) {
      const yn: number = Number(years[i].val) || 0;
      if (Math.abs(yn - curYNum) > 4) {
        continue;
      }
      for (let j = 0; j < sems.length; j++) {
        pushTerm(years[i].val, years[i].label, sems[j].val, sems[j].label);
      }
    }
    return results;
  }

  private static parseUndergradScheduleJson(body: string, term: AcademicTermRef): TermScheduleBundle | undefined {
    const root: Record<string, Object> | undefined = HttpHelper.parseJsonObject(body);
    if (root === undefined || !Array.isArray(root['kbList'])) {
      return undefined;
    }
    const xsxx: Record<string, Object> | undefined =
      typeof root['xsxx'] === 'object' && root['xsxx'] !== null
        ? root['xsxx'] as Record<string, Object>
        : undefined;
    const studentName: string = HttpHelper.strField(xsxx, 'XM', AppPrefsService.str($r('app.string.default_student_name')));
    const studentId: string = HttpHelper.strField(xsxx, 'XH');
    const majorName: string = HttpHelper.strField(xsxx, 'ZYMC', HttpHelper.strField(xsxx, 'BJMC', AppPrefsService.str($r('app.string.shu_university'))));

    const kbList: Array<Object> = root['kbList'] as Array<Object>;
    const sessions: Array<CourseSession> = [];
    const untimedCourses: Array<CourseSession> = [];
    const seenUntimed: Set<string> = new Set<string>();
    for (let i = 0; i < kbList.length; i++) {
      const row: Record<string, Object> = kbList[i] as Record<string, Object>;
      const name: string = HttpHelper.strField(row, 'kcmc').trim();
      if (name.length === 0) {
        continue;
      }
      const code: string = HttpHelper.strField(row, 'kch_id', HttpHelper.strField(row, 'kch', `SHU${i}`));
      const location: string = HttpHelper.strField(row, 'cdmc', AppPrefsService.str($r('app.string.svc_room_tbd')));
      const teacher: string = HttpHelper.strField(row, 'xm', HttpHelper.strField(row, 'jsxm', AppPrefsService.str($r('app.string.svc_teacher_default'))));
      const campus: string = HttpHelper.strField(row, 'xqmc', AppPrefsService.str($r('app.string.campus_baoshan')));
      const credit: string = HttpHelper.strField(row, 'xf', '2.0');
      const note: string = HttpHelper.strField(row, 'xkbz', HttpHelper.strField(row, 'jxb_id'));
      const zcd: string = HttpHelper.strField(row, 'zcd');

      let sections: Array<number> = AcademicTransportHelper.parseBitmask(row['oldjc'], 16);
      if (sections.length === 0) {
        const jcText: string = HttpHelper.strField(row, 'jcs', HttpHelper.strField(row, 'jc'));
        const jm: RegExpMatchArray | null = jcText.match(/(\d+)(?:\s*-\s*(\d+))?/);
        if (jm !== null) {
          const s1: number = Number(jm[1]);
          const s2: number = jm[2] !== undefined ? Number(jm[2]) : s1;
          for (let s = s1; s <= s2 && s <= 12; s++) {
            if (s > 0) {
              sections.push(s);
            }
          }
        }
      }
      if (sections.length === 0) {
        const uKey: string = `${code}|${name}|${teacher}`;
        if (!seenUntimed.has(uKey)) {
          seenUntimed.add(uKey);
          untimedCourses.push({
            id: `untimed-kb-${code}-${i}`,
            courseCode: code,
            courseName: name,
            teacherName: teacher,
            location: location,
            building: location,
            weekday: 1,
            startSection: 1,
            endSection: 2,
            weeksText: zcd.length > 0 ? zcd : '未安排固定时间',
            weeks: [],
            credit: credit,
            hoursDetail: note.length > 0 ? note : AppPrefsService.fmt($r('app.string.credit_fmt'), credit),
            campus: campus,
            reminderEnabled: false
          });
        }
        continue;
      }
      let weeks: Array<number> = AcademicTransportHelper.parseBitmask(row['oldzc'], 32);
      if (weeks.length === 0) {
        weeks = AcademicTransportHelper.parseWeeksText(zcd);
      }
      if (weeks.length === 0) {
        weeks = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10];
      }
      const weekday: number = HttpHelper.numField(row, 'xqj', 1);
      const buildingMatch: RegExpMatchArray | null = location.match(/^([A-Za-z]+\d?|[^\d]+)/);
      sessions.push({
        id: `${HttpHelper.strField(row, 'jxb_id', code)}-${weekday}-${sections[0]}-${i}`,
        courseCode: code,
        courseName: name,
        teacherName: teacher,
        location: location,
        building: buildingMatch !== null ? buildingMatch[1] : location,
        weekday: Math.max(1, Math.min(7, weekday)),
        startSection: sections[0],
        endSection: sections[sections.length - 1],
        weeksText: zcd.length > 0 ? zcd : AppPrefsService.fmt($r('app.string.weeks_range_fmt'), String(weeks[0]), String(weeks[weeks.length - 1])),
        weeks: weeks,
        credit: credit,
        hoursDetail: note.length > 0 ? note : AppPrefsService.fmt($r('app.string.credit_fmt'), credit),
        campus: campus,
        reminderEnabled: false
      });
    }

    // 解析实践课 / 未排时间课程（sjkList）
    if (Array.isArray(root['sjkList'])) {
      const sjkList: Array<Object> = root['sjkList'] as Array<Object>;
      for (let i = 0; i < sjkList.length; i++) {
        const row: Record<string, Object> = sjkList[i] as Record<string, Object>;
        const name: string = HttpHelper.strField(row, 'kcmc', HttpHelper.strField(row, 'sjkcgs')).trim();
        if (name.length === 0) {
          continue;
        }
        const teacher: string = HttpHelper.strField(row, 'jsxm', HttpHelper.strField(row, 'xm', AppPrefsService.str($r('app.string.svc_teacher_default'))));
        const code: string = HttpHelper.strField(row, 'kch_id', HttpHelper.strField(row, 'kch', `SJK${i}`));
        const uKey: string = `${code}|${name}|${teacher}`;
        if (seenUntimed.has(uKey)) {
          continue;
        }
        seenUntimed.add(uKey);
        const credit: string = HttpHelper.strField(row, 'xf', '');
        const weeksText: string = HttpHelper.strField(row, 'qsjsz', HttpHelper.strField(row, 'zcd', '实践 / 未排固定时间'));
        untimedCourses.push({
          id: `untimed-sjk-${code}-${i}`,
          courseCode: code,
          courseName: name,
          teacherName: teacher,
          location: '实践/未排教室',
          building: '',
          weekday: 1,
          startSection: 1,
          endSection: 2,
          weeksText: weeksText,
          weeks: [],
          credit: credit,
          hoursDetail: HttpHelper.strField(row, 'sjkcgs', credit.length > 0 ? `${credit}学分` : '未排时间课程'),
          campus: AppPrefsService.str($r('app.string.campus_baoshan')),
          reminderEnabled: false
        });
      }
    }

    return {
      termKey: term.termKey,
      termLabel: term.termLabel,
      studentName: studentName,
      studentId: studentId,
      majorName: majorName,
      sessions: sessions,
      untimedCourses: untimedCourses
    };
  }
}
