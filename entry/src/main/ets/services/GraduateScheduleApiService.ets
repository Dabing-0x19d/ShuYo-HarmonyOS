import { CourseSession, TermScheduleBundle } from '../model/ShuYoModels';
import { AcademicScheduleSyncResult, AcademicTermRef } from './AcademicTransportHelper';
import { AppPrefsService } from './AppPrefsService';
import { HttpHelper } from './HttpHelper';
import { RcpFetchResult, ShuSessionJar } from './ShuSessionJar';

const YJS_ORIGIN = 'https://yjs.shu.edu.cn';
const YJS_PORTAL_URL = `${YJS_ORIGIN}/gsapp/sys/yjsemaphome/portal/index.do`;
const YJS_USER_INFO_URL = `${YJS_ORIGIN}/gsapp/sys/yjsemaphome/modules/pubWork/getUserInfo.do`;
const YJS_MODULE_ENTRY_URL = `${YJS_ORIGIN}/gsapp/sys/wdkbapp/*default/index.do`;
const YJS_CATALOG_URL = `${YJS_ORIGIN}/gsapp/sys/wdkbapp/modules/xskcb/kfdxnxqcx.do`;
const YJS_SCHEDULE_URL = `${YJS_ORIGIN}/gsapp/sys/wdkbapp/modules/xskcb/xspkjgcx.do`;

/**
 * 上海大学研究生教务系统（yjs.shu.edu.cn）SSO 建连与课表拉取服务。
 */
export class GraduateScheduleApiService {
  private static async establishGraduateSession(): Promise<boolean> {
    const session = ShuSessionJar.createNoRedirectSession(10000, 15000);
    try {
      let currentUrl: string = YJS_PORTAL_URL;
      for (let hop = 0; hop < 12; hop++) {
        const res: RcpFetchResult = await ShuSessionJar.fetchWithSession(session, 'GET', currentUrl, {
          accept: 'text/html,application/xhtml+xml,*/*;q=0.8'
        });
        if (res.statusCode >= 300 && res.statusCode < 400 && res.location.length > 0) {
          const nextUrl: string = ShuSessionJar.resolveLocation(currentUrl, res.location);
          if (nextUrl.indexOf('/oauth2/login/') >= 0) {
            return false;
          }
          currentUrl = nextUrl;
          continue;
        }
        if (res.ok && currentUrl.indexOf('yjs.shu.edu.cn') >= 0) {
          await ShuSessionJar.saveToPrefs();
          return true;
        }
        break;
      }
      return false;
    } finally {
      session.close();
    }
  }

  static async syncGraduateSchedules(studentId: string): Promise<AcademicScheduleSyncResult> {
    let userRes: RcpFetchResult = await ShuSessionJar.fetch('POST', YJS_USER_INFO_URL, {
      accept: 'application/json, text/javascript, */*; q=0.01',
      referer: YJS_PORTAL_URL,
      origin: YJS_ORIGIN,
      headers: { 'x-requested-with': 'XMLHttpRequest' }
    });
    let userRoot: Record<string, Object> | undefined = HttpHelper.parseJsonObject(userRes.body);
    let userData: Record<string, Object> | undefined =
      userRoot !== undefined && typeof userRoot['data'] === 'object' && userRoot['data'] !== null
        ? userRoot['data'] as Record<string, Object>
        : undefined;
    if (userData === undefined || HttpHelper.strField(userData, 'userId').length === 0) {
      const ok: boolean = await GraduateScheduleApiService.establishGraduateSession();
      if (!ok) {
        return {
          ok: false,
          message: AppPrefsService.str($r('app.string.svc_grad_auth_fail')),
          bundles: [],
          terms: [],
          usedWebVpn: false
        };
      }
      userRes = await ShuSessionJar.fetch('POST', YJS_USER_INFO_URL, {
        accept: 'application/json, text/javascript, */*; q=0.01',
        referer: YJS_PORTAL_URL,
        origin: YJS_ORIGIN,
        headers: { 'x-requested-with': 'XMLHttpRequest' }
      });
      userRoot = HttpHelper.parseJsonObject(userRes.body);
      userData = userRoot !== undefined && typeof userRoot['data'] === 'object' && userRoot['data'] !== null
        ? userRoot['data'] as Record<string, Object>
        : undefined;
    }
    const yjsUid: string = HttpHelper.strField(userData, 'userId', studentId);
    const yjsName: string = HttpHelper.strField(userData, 'userName', AppPrefsService.str($r('app.string.default_graduate_name')));

    await ShuSessionJar.fetch('GET', YJS_MODULE_ENTRY_URL, {
      accept: 'text/html,application/xhtml+xml,*/*;q=0.8',
      referer: YJS_PORTAL_URL
    });

    const catRes: RcpFetchResult = await ShuSessionJar.fetch('POST', YJS_CATALOG_URL, {
      accept: 'application/json, text/javascript, */*; q=0.01',
      referer: YJS_MODULE_ENTRY_URL,
      origin: YJS_ORIGIN,
      contentType: 'application/x-www-form-urlencoded; charset=utf-8',
      headers: { 'x-requested-with': 'XMLHttpRequest' }
    });
    const catRows: Array<Record<string, Object>> = GraduateScheduleApiService.extractYjsRows(catRes.body, 'kfdxnxqcx');
    const terms: Array<AcademicTermRef> = [];
    const seen: Set<string> = new Set<string>();
    const mapYjsTerm = (suffix: string): Array<string> => {
      if (suffix === '1') {
        return ['3', '秋'];
      }
      if (suffix === '2') {
        return ['12', '冬'];
      }
      if (suffix === '3') {
        return ['16', '春'];
      }
      return ['32', '夏'];
    };
    for (let i = 0; i < catRows.length; i++) {
      const raw: string = HttpHelper.strField(catRows[i], 'XNXQDM');
      if (/^\d{4}[1-4]$/.test(raw)) {
        const y: string = raw.substring(0, 4);
        const mapped: Array<string> = mapYjsTerm(raw.substring(4));
        const key: string = `${y}:${mapped[0]}`;
        if (!seen.has(key)) {
          seen.add(key);
          terms.push({
            yearCode: y,
            termCode: mapped[0],
            academicYearName: `${y}-${Number(y) + 1}`,
            termName: mapped[1],
            termKey: key,
            termLabel: `${y}-${Number(y) + 1} ${mapped[1]}`,
            rawYjsTerm: raw
          });
        }
      }
    }
    if (terms.length === 0) {
      return { ok: false, message: AppPrefsService.str($r('app.string.svc_grad_no_terms')), bundles: [], terms: [], usedWebVpn: false };
    }

    const bundles: Array<TermScheduleBundle> = [];
    for (let tIdx = 0; tIdx < terms.length && tIdx < 4; tIdx++) {
      const term: AcademicTermRef = terms[tIdx];
      const form: string = ShuSessionJar.buildFormBody({
        'XNXQDM': term.rawYjsTerm ?? '',
        '*order': '-ZCBH'
      });
      const schRes: RcpFetchResult = await ShuSessionJar.fetch('POST', YJS_SCHEDULE_URL, {
        accept: 'application/json, text/javascript, */*; q=0.01',
        referer: YJS_MODULE_ENTRY_URL,
        origin: YJS_ORIGIN,
        contentType: 'application/x-www-form-urlencoded; charset=utf-8',
        headers: { 'x-requested-with': 'XMLHttpRequest' },
        body: form
      });
      const rows: Array<Record<string, Object>> = GraduateScheduleApiService.extractYjsRows(schRes.body, 'xspkjgcx');
      const rawSessions: Array<CourseSession> = [];
      for (let i = 0; i < rows.length; i++) {
        const r: Record<string, Object> = rows[i];
        const name: string = HttpHelper.strField(r, 'KCMC').trim();
        const startSec: number = HttpHelper.numField(r, 'KSJCDM', 0);
        const endSec: number = HttpHelper.numField(r, 'JSJCDM', 0);
        const weekday: number = HttpHelper.numField(r, 'XQ', 0);
        const mask: string = HttpHelper.strField(r, 'ZCBH');
        if (name.length === 0 || startSec <= 0 || endSec < startSec || weekday < 1 || weekday > 7) {
          continue;
        }
        const weeks: Array<number> = [];
        for (let b = 0; b < mask.length; b++) {
          if (mask.charAt(b) === '1') {
            weeks.push(b + 1);
          }
        }
        if (weeks.length === 0) {
          continue;
        }
        const loc: string = HttpHelper.strField(r, 'JASMC', HttpHelper.strField(r, 'JXDD', AppPrefsService.str($r('app.string.svc_room_tbd'))));
        rawSessions.push({
          id: `yjs-${HttpHelper.strField(r, 'KCDM', String(i))}-${weekday}-${startSec}-${i}`,
          courseCode: HttpHelper.strField(r, 'KCDM', `YJS${i}`),
          courseName: name,
          teacherName: HttpHelper.strField(r, 'RKJS', HttpHelper.strField(r, 'JSXM', AppPrefsService.str($r('app.string.svc_teacher_default')))),
          location: loc,
          building: loc,
          weekday: weekday,
          startSection: startSec,
          endSection: endSec,
          weeksText: HttpHelper.strField(r, 'ZCMC', AppPrefsService.fmt($r('app.string.weeks_range_fmt'), String(weeks[0]), String(weeks[weeks.length - 1]))),
          weeks: weeks,
          credit: HttpHelper.strField(r, 'XF', '2.0'),
          hoursDetail: AppPrefsService.str($r('app.string.svc_grad_course_hours')),
          campus: HttpHelper.strField(r, 'XQMC', AppPrefsService.str($r('app.string.campus_baoshan'))),
          reminderEnabled: false
        });
      }
      // 合并同一课程在同一天、同教室、同周次的连续单节排课（如第9节 + 第10节 -> 第9-10节）
      rawSessions.sort((a: CourseSession, b: CourseSession) =>
        a.weekday !== b.weekday ? a.weekday - b.weekday : a.startSection - b.startSection
      );
      const merged: Array<CourseSession> = [];
      for (let i = 0; i < rawSessions.length; i++) {
        const cur: CourseSession = rawSessions[i];
        let combined: boolean = false;
        for (let j = merged.length - 1; j >= 0; j--) {
          const prev: CourseSession = merged[j];
          if (prev.weekday === cur.weekday &&
            prev.courseCode === cur.courseCode &&
            prev.courseName === cur.courseName &&
            prev.location === cur.location &&
            prev.weeks.join(',') === cur.weeks.join(',') &&
            cur.startSection <= prev.endSection + 1) {
            if (cur.endSection > prev.endSection) {
              prev.endSection = cur.endSection;
            }
            combined = true;
            break;
          }
        }
        if (!combined) {
          merged.push(cur);
        }
      }
      bundles.push({
        termKey: term.termKey,
        termLabel: term.termLabel,
        studentName: yjsName,
        studentId: yjsUid,
        majorName: AppPrefsService.str($r('app.string.svc_grad_major')),
        sessions: merged
      });
    }
    return {
      ok: true,
      message: AppPrefsService.fmt($r('app.string.svc_grad_synced_fmt'), bundles[0].termLabel, bundles[0].sessions.length),
      bundles: bundles,
      terms: terms,
      usedWebVpn: false
    };
  }

  private static extractYjsRows(body: string, actionName: string): Array<Record<string, Object>> {
    const root: Record<string, Object> | undefined = HttpHelper.parseJsonObject(body);
    if (root === undefined || typeof root['datas'] !== 'object' || root['datas'] === null) {
      return [];
    }
    const datas: Record<string, Object> = root['datas'] as Record<string, Object>;
    const actionObj: Record<string, Object> | undefined =
      typeof datas[actionName] === 'object' && datas[actionName] !== null
        ? datas[actionName] as Record<string, Object>
        : undefined;
    if (actionObj === undefined || !Array.isArray(actionObj['rows'])) {
      return [];
    }
    return (actionObj['rows'] as Array<Object>).map((o: Object) => o as Record<string, Object>);
  }
}
