import { CourseSession, RateUnitItem } from '../model/ShuYoModels';
import { AppPrefsService } from './AppPrefsService';
import {
  CourseReviewParser,
  RateHomePayload,
  RateLiveStatSummary,
  RateQuestionMeta,
  RateQuestionOption,
  RateRankingPageResult,
  RateSearchBundle,
  RateStatOptionItem,
  RateTeacherSummary
} from './CourseReviewApiTypes';
import { HttpHelper, HttpTextResult } from './HttpHelper';
import { RcpFetchResult, ShuSessionJar } from './ShuSessionJar';

export const RATE_API_BASE = 'https://api.shuyo.work';
export {
  RateHomePayload,
  RateLiveStatSummary,
  RateQuestionMeta,
  RateQuestionOption,
  RateRankingPageResult,
  RateSearchBundle,
  RateStatOptionItem,
  RateTeacherSummary
};

/**
 * ShuYo 课评公开读取 API（覆盖全部 9 个公开读接口 + 查询缓存与子分类/教师解析）：
 * - GET  /api/v1/rate/questions
 * - GET  /api/v1/rate/home
 * - GET  /api/v1/rate/search?q=...
 * - GET  /api/v1/rate/courses/{id}
 * - GET  /api/v1/rate/teachers/{id}
 * - GET  /api/v1/rate/units/{id}
 * - GET  /api/v1/rate/rankings/{category}?sub=&page=
 * - GET  /api/v1/rate/colleges/{college}/courses
 * - POST /api/v1/rate/units/lookup
 */
export class CourseReviewApiService {
  private static cachedQuestions: Array<RateQuestionMeta> = [];
  private static searchCache: Map<string, RateSearchBundle> = new Map<string, RateSearchBundle>();
  private static collegeCache: Map<string, Array<RateUnitItem>> = new Map<string, Array<RateUnitItem>>();

  static clearQueryCache(): void {
    CourseReviewApiService.searchCache.clear();
    CourseReviewApiService.collegeCache.clear();
  }

  static async sendRateRequest(
    method: 'GET' | 'POST' | 'PUT' | 'DELETE',
    path: string,
    token?: string,
    jsonBody?: string
  ): Promise<RcpFetchResult> {
    const headers: Record<string, string> = {};
    if (token !== undefined && token.length > 0) {
      headers['authorization'] = `Bearer ${token}`;
    }
    return await ShuSessionJar.fetch(method, `${RATE_API_BASE}${path}`, {
      accept: 'application/json',
      contentType: jsonBody !== undefined ? 'application/json; charset=utf-8' : undefined,
      body: jsonBody,
      headers: headers,
      captureCookies: false,
      connectMs: 8000,
      transferMs: 12000
    });
  }

  static async fetchQuestions(): Promise<Array<RateQuestionMeta>> {
    if (CourseReviewApiService.cachedQuestions.length > 0) {
      return CourseReviewApiService.cachedQuestions;
    }
    const res: HttpTextResult = await HttpHelper.getText(`${RATE_API_BASE}/api/v1/rate/questions`, 'application/json');
    if (!res.ok) {
      return [];
    }
    const root: Record<string, Object> | undefined = HttpHelper.parseJsonObject(res.body);
    const data: Record<string, Object> | undefined =
      root !== undefined && typeof root['data'] === 'object' && root['data'] !== null
        ? root['data'] as Record<string, Object>
        : undefined;
    if (data === undefined || !Array.isArray(data['questions'])) {
      return [];
    }
    const out: Array<RateQuestionMeta> = [];
    const list: Array<Object> = data['questions'] as Array<Object>;
    for (let i = 0; i < list.length; i++) {
      const q: Record<string, Object> = list[i] as Record<string, Object>;
      const opts: Array<RateQuestionOption> = [];
      if (Array.isArray(q['options'])) {
        const rawOpts: Array<Object> = q['options'] as Array<Object>;
        for (let j = 0; j < rawOpts.length; j++) {
          const o: Record<string, Object> = rawOpts[j] as Record<string, Object>;
          const optVal: string = HttpHelper.strField(o, 'key', HttpHelper.strField(o, 'value', HttpHelper.strField(o, 'id')));
          const optLbl: string = HttpHelper.strField(o, 'label');
          if (optVal.length > 0 && optLbl.length > 0) {
            opts.push({ value: optVal, label: optLbl });
          }
        }
      }
      const maxSel: number = HttpHelper.numField(q, 'maxSelections', HttpHelper.numField(q, 'max_selections', 0));
      out.push({
        key: HttpHelper.strField(q, 'key', HttpHelper.strField(q, 'id')),
        title: HttpHelper.strField(q, 'title'),
        multi: q['multiple'] === true || q['multi'] === true || HttpHelper.strField(q, 'type') === 'multi',
        maxSelections: maxSel > 0 ? maxSel : 0,
        options: opts
      });
    }
    CourseReviewApiService.cachedQuestions = out;
    return out;
  }

  static async fetchRateHome(): Promise<RateHomePayload | undefined> {
    const res: HttpTextResult = await HttpHelper.getText(`${RATE_API_BASE}/api/v1/rate/home`, 'application/json');
    if (!res.ok) {
      return undefined;
    }
    const root: Record<string, Object> | undefined = HttpHelper.parseJsonObject(res.body);
    if (root === undefined || root['data'] === undefined || typeof root['data'] !== 'object') {
      return undefined;
    }
    const data: Record<string, Object> = root['data'] as Record<string, Object>;
    const units: Array<RateUnitItem> = [];
    const recentUnits: Array<RateUnitItem> = [];
    const seen: Set<string> = new Set<string>();
    const rankingKeys: Array<string> = [];
    const rankingTitles: Array<string> = [];

    if (Array.isArray(data['rankings'])) {
      const rankings: Array<Object> = data['rankings'] as Array<Object>;
      for (let i = 0; i < rankings.length; i++) {
        const rankObj: Record<string, Object> = rankings[i] as Record<string, Object>;
        const key: string = HttpHelper.strField(rankObj, 'key');
        const title: string = HttpHelper.strField(rankObj, 'title');
        if (key.length > 0 && title.length > 0) {
          rankingKeys.push(key);
          rankingTitles.push(title);
        }
        if (Array.isArray(rankObj['items'])) {
          const items: Array<Object> = rankObj['items'] as Array<Object>;
          for (let j = 0; j < items.length; j++) {
            const parsed: RateUnitItem | undefined = CourseReviewApiService.parseUnit(items[j], title);
            if (parsed !== undefined && !seen.has(parsed.id)) {
              seen.add(parsed.id);
              units.push(parsed);
            }
          }
        }
      }
    }

    if (Array.isArray(data['recent'])) {
      const recentList: Array<Object> = data['recent'] as Array<Object>;
      for (let i = 0; i < recentList.length; i++) {
        const parsed: RateUnitItem | undefined = CourseReviewApiService.parseUnit(
          recentList[i],
          AppPrefsService.str($r('app.string.svc_rate_recent_hot'))
        );
        if (parsed !== undefined) {
          recentUnits.push(parsed);
          if (!seen.has(parsed.id)) {
            seen.add(parsed.id);
            units.push(parsed);
          }
        }
      }
    }

    const colleges: Array<string> = [AppPrefsService.str($r('app.string.college_all'))];
    if (Array.isArray(data['colleges'])) {
      const rawColleges: Array<Object> = data['colleges'] as Array<Object>;
      for (let i = 0; i < rawColleges.length; i++) {
        const cObj: Record<string, Object> = rawColleges[i] as Record<string, Object>;
        const name: string = HttpHelper.strField(cObj, 'name').trim();
        if (name.length > 0 && colleges.indexOf(name) < 0) {
          colleges.push(name);
        }
      }
    }
    return units.length > 0
      ? {
          units: units,
          recentUnits: recentUnits,
          colleges: colleges,
          rankingKeys: rankingKeys,
          rankingTitles: rankingTitles
        }
      : undefined;
  }

  static async searchBundle(keyword: string): Promise<RateSearchBundle> {
    const trimmed: string = keyword.trim();
    if (trimmed.length === 0) {
      return { units: [], teachers: [] };
    }
    const cacheKey: string = trimmed.toLowerCase();
    const cached: RateSearchBundle | undefined = CourseReviewApiService.searchCache.get(cacheKey);
    if (cached !== undefined) {
      return cached;
    }

    const res: HttpTextResult = await HttpHelper.getText(
      `${RATE_API_BASE}/api/v1/rate/search?q=${encodeURIComponent(trimmed)}`,
      'application/json'
    );
    if (!res.ok) {
      return { units: [], teachers: [] };
    }
    const root: Record<string, Object> | undefined = HttpHelper.parseJsonObject(res.body);
    const data: Record<string, Object> | undefined =
      root !== undefined && typeof root['data'] === 'object' && root['data'] !== null
        ? root['data'] as Record<string, Object>
        : undefined;
    if (data === undefined) {
      return { units: [], teachers: [] };
    }

    const list: Array<RateUnitItem> = [];
    const teachers: Array<RateTeacherSummary> = [];
    const seen: Set<string> = new Set<string>();

    if (Array.isArray(data['units'])) {
      const rawUnits: Array<Object> = data['units'] as Array<Object>;
      for (let i = 0; i < rawUnits.length; i++) {
        const item: RateUnitItem | undefined = CourseReviewApiService.parseUnit(
          rawUnits[i],
          AppPrefsService.str($r('app.string.svc_rate_live_search'))
        );
        if (item !== undefined && !seen.has(item.id)) {
          seen.add(item.id);
          list.push(item);
        }
      }
    }
    if (Array.isArray(data['courses'])) {
      const rawCourses: Array<Object> = data['courses'] as Array<Object>;
      for (let i = 0; i < rawCourses.length; i++) {
        const c: Record<string, Object> = rawCourses[i] as Record<string, Object>;
        const cid: string = HttpHelper.strField(c, 'id');
        const cname: string = HttpHelper.strField(c, 'name');
        if (cid.length === 0 || cname.length === 0 || seen.has(cid)) {
          continue;
        }
        seen.add(cid);
        const avg: number = HttpHelper.numField(c, 'average', 0);
        list.push({
          id: cid,
          courseCode: cid,
          courseName: cname,
          teacherName: AppPrefsService.fmt($r('app.string.svc_rate_teacher_cnt_fmt'), HttpHelper.numField(c, 'teacherCount', 1)),
          college: HttpHelper.strField(c, 'college', AppPrefsService.str($r('app.string.shu_university'))),
          credits: HttpHelper.strField(c, 'credits', '2.0'),
          averageScore: avg > 0 ? Number(avg.toFixed(1)) : 8.5,
          reviewCount: HttpHelper.numField(c, 'reviewCount', 0),
          gradingTag: AppPrefsService.str($r('app.string.grading_fair')),
          highlightTags: [],
          inMySchedule: false,
          myOverall: 0,
          myGrading: '',
          myExperienceTags: []
        });
      }
    }
    if (Array.isArray(data['teachers'])) {
      const rawTeachers: Array<Object> = data['teachers'] as Array<Object>;
      for (let i = 0; i < rawTeachers.length; i++) {
        const tWrap: Record<string, Object> = rawTeachers[i] as Record<string, Object>;
        const tObj: Record<string, Object> =
          typeof tWrap['teacher'] === 'object' && tWrap['teacher'] !== null
            ? tWrap['teacher'] as Record<string, Object>
            : tWrap;
        const tid: string = HttpHelper.strField(tObj, 'id');
        const tname: string = HttpHelper.strField(tObj, 'name').trim();
        if (tid.length === 0 || tname.length === 0) {
          continue;
        }
        const avg: number = HttpHelper.numField(tWrap, 'average', 0);
        teachers.push({
          id: tid,
          name: tname,
          college: HttpHelper.strField(tObj, 'college'),
          title: HttpHelper.strField(tObj, 'title'),
          courseCount: HttpHelper.numField(tWrap, 'courseCount', 0),
          averageScore: avg > 0 ? Number(avg.toFixed(1)) : 0,
          reviewCount: HttpHelper.numField(tWrap, 'reviewCount', 0)
        });
      }
    }

    const bundle: RateSearchBundle = { units: list, teachers: teachers };
    if (CourseReviewApiService.searchCache.size >= 32) {
      CourseReviewApiService.searchCache.clear();
    }
    CourseReviewApiService.searchCache.set(cacheKey, bundle);
    return bundle;
  }

  static async searchUnits(keyword: string): Promise<Array<RateUnitItem>> {
    const bundle: RateSearchBundle = await CourseReviewApiService.searchBundle(keyword);
    return bundle.units;
  }

  static async fetchRankingPage(
    category: string,
    sub: string = '',
    page: number = 1
  ): Promise<RateRankingPageResult> {
    const query: string = sub.length > 0 ? `?sub=${encodeURIComponent(sub)}&page=${page}` : `?page=${page}`;
    const res: HttpTextResult = await HttpHelper.getText(
      `${RATE_API_BASE}/api/v1/rate/rankings/${encodeURIComponent(category)}${query}`,
      'application/json'
    );
    if (!res.ok) {
      return { items: [], subcategories: [], hasMore: false };
    }
    const root: Record<string, Object> | undefined = HttpHelper.parseJsonObject(res.body);
    const data: Record<string, Object> | undefined =
      root !== undefined && typeof root['data'] === 'object' && root['data'] !== null
        ? root['data'] as Record<string, Object>
        : undefined;
    if (data === undefined || !Array.isArray(data['items'])) {
      return { items: [], subcategories: [], hasMore: false };
    }
    const out: Array<RateUnitItem> = [];
    const items: Array<Object> = data['items'] as Array<Object>;
    for (let i = 0; i < items.length; i++) {
      const parsed: RateUnitItem | undefined = CourseReviewApiService.parseUnit(items[i], category);
      if (parsed !== undefined) {
        out.push(parsed);
      }
    }
    const subs: Array<string> = [];
    if (Array.isArray(data['subcategories'])) {
      const rawSubs: Array<Object> = data['subcategories'] as Array<Object>;
      for (let i = 0; i < rawSubs.length; i++) {
        const s: string = String(rawSubs[i]).trim();
        if (s.length > 0 && subs.indexOf(s) < 0) {
          subs.push(s);
        }
      }
    }
    const hasMore: boolean = typeof data['hasMore'] === 'boolean'
      ? data['hasMore'] as boolean
      : out.length >= 15;
    return { items: out, subcategories: subs, hasMore: hasMore };
  }

  static async fetchRanking(category: string, sub: string = '', page: number = 1): Promise<Array<RateUnitItem>> {
    const res: RateRankingPageResult = await CourseReviewApiService.fetchRankingPage(category, sub, page);
    return res.items;
  }

  static async fetchCollegeCourses(college: string, forceRefresh: boolean = false): Promise<Array<RateUnitItem>> {
    if (!forceRefresh) {
      const cached: Array<RateUnitItem> | undefined = CourseReviewApiService.collegeCache.get(college);
      if (cached !== undefined && cached.length > 0) {
        return cached;
      }
    }
    const res: HttpTextResult = await HttpHelper.getText(
      `${RATE_API_BASE}/api/v1/rate/colleges/${encodeURIComponent(college)}/courses`,
      'application/json'
    );
    if (!res.ok) {
      return [];
    }
    const root: Record<string, Object> | undefined = HttpHelper.parseJsonObject(res.body);
    const data: Record<string, Object> | undefined =
      root !== undefined && typeof root['data'] === 'object' && root['data'] !== null
        ? root['data'] as Record<string, Object>
        : undefined;
    if (data === undefined || !Array.isArray(data['courses'])) {
      return [];
    }
    const list: Array<Object> = data['courses'] as Array<Object>;
    const out: Array<RateUnitItem> = [];
    for (let i = 0; i < list.length; i++) {
      const c: Record<string, Object> = list[i] as Record<string, Object>;
      const id: string = HttpHelper.strField(c, 'id');
      const name: string = HttpHelper.strField(c, 'name');
      if (id.length === 0 || name.length === 0) {
        continue;
      }
      const avg: number = HttpHelper.numField(c, 'average', 0);
      out.push({
        id: id,
        courseCode: id,
        courseName: name,
        teacherName: AppPrefsService.fmt($r('app.string.svc_rate_teacher_cnt_fmt'), HttpHelper.numField(c, 'teacherCount', 1)),
        college: college,
        credits: HttpHelper.strField(c, 'credits', '2.0'),
        averageScore: avg > 0 ? Number(avg.toFixed(1)) : 8.5,
        reviewCount: HttpHelper.numField(c, 'reviewCount', 0),
        gradingTag: avg >= 9.0
          ? AppPrefsService.str($r('app.string.grading_generous'))
          : (avg >= 7.8 ? AppPrefsService.str($r('app.string.grading_fair')) : AppPrefsService.str($r('app.string.grading_strict'))),
        highlightTags: [college],
        inMySchedule: false,
        myOverall: 0,
        myGrading: AppPrefsService.str($r('app.string.grading_fair')),
        myExperienceTags: []
      });
    }
    CourseReviewApiService.collegeCache.set(college, out);
    return out;
  }

  static async fetchCourseDetail(courseId: string): Promise<Array<RateUnitItem>> {
    return await CourseReviewApiService.fetchEntityUnits(`/api/v1/rate/courses/${encodeURIComponent(courseId)}`);
  }

  static async fetchTeacherDetail(teacherId: string): Promise<Array<RateUnitItem>> {
    return await CourseReviewApiService.fetchEntityUnits(`/api/v1/rate/teachers/${encodeURIComponent(teacherId)}`);
  }

  private static async fetchEntityUnits(path: string): Promise<Array<RateUnitItem>> {
    const res: HttpTextResult = await HttpHelper.getText(`${RATE_API_BASE}${path}`, 'application/json');
    if (!res.ok) {
      return [];
    }
    const root: Record<string, Object> | undefined = HttpHelper.parseJsonObject(res.body);
    const data: Record<string, Object> | undefined =
      root !== undefined && typeof root['data'] === 'object' && root['data'] !== null
        ? root['data'] as Record<string, Object>
        : undefined;
    if (data === undefined || !Array.isArray(data['units'])) {
      return [];
    }
    const out: Array<RateUnitItem> = [];
    const arr: Array<Object> = data['units'] as Array<Object>;
    for (let i = 0; i < arr.length; i++) {
      const u: RateUnitItem | undefined = CourseReviewApiService.parseUnit(arr[i], '');
      if (u !== undefined) {
        out.push(u);
      }
    }
    return out;
  }

  static async lookupScheduleUnits(sessions: Array<CourseSession>): Promise<Array<RateUnitItem>> {
    if (sessions.length === 0) {
      return [];
    }
    const seen: Set<string> = new Set<string>();
    const itemsPayload: Array<Record<string, string>> = [];
    for (let i = 0; i < sessions.length; i++) {
      const s: CourseSession = sessions[i];
      const key: string = `${s.courseCode}|${s.courseName}|${s.teacherName}`;
      if (seen.has(key) || s.courseName.length === 0) {
        continue;
      }
      seen.add(key);
      itemsPayload.push({ 'courseCode': s.courseCode, 'courseName': s.courseName, 'teacherName': s.teacherName });
    }
    if (itemsPayload.length === 0) {
      return [];
    }
    const res: RcpFetchResult = await CourseReviewApiService.sendRateRequest(
      'POST',
      '/api/v1/rate/units/lookup',
      undefined,
      JSON.stringify({ items: itemsPayload })
    );
    const root: Record<string, Object> | undefined = HttpHelper.parseJsonObject(res.body);
    if (!res.ok || root === undefined || !Array.isArray(root['data'])) {
      return [];
    }
    const results: Array<RateUnitItem> = [];
    const rows: Array<Object> = root['data'] as Array<Object>;
    for (let i = 0; i < rows.length; i++) {
      const r: Record<string, Object> = rows[i] as Record<string, Object>;
      const unitObj: Object | undefined = r['unit'];
      if (unitObj !== undefined && unitObj !== null && typeof unitObj === 'object') {
        const parsed: RateUnitItem | undefined = CourseReviewApiService.parseUnit(
          unitObj,
          AppPrefsService.str($r('app.string.rate_this_term_schedule'))
        );
        if (parsed !== undefined) {
          parsed.inMySchedule = true;
          results.push(parsed);
        }
      }
    }
    return results;
  }

  static async fetchUnitStats(unitId: string): Promise<Array<RateLiveStatSummary>> {
    if (!unitId.startsWith('u_')) {
      return [];
    }
    const res: HttpTextResult = await HttpHelper.getText(`${RATE_API_BASE}/api/v1/rate/units/${encodeURIComponent(unitId)}`, 'application/json');
    if (!res.ok) {
      return [];
    }
    const root: Record<string, Object> | undefined = HttpHelper.parseJsonObject(res.body);
    if (root === undefined || root['data'] === undefined || typeof root['data'] !== 'object') {
      return [];
    }
    return CourseReviewParser.parseUnitStats(root['data'] as Record<string, Object>);
  }

  static parseUnit(raw: Object, categoryHint: string): RateUnitItem | undefined {
    return CourseReviewParser.parseUnit(raw, categoryHint);
  }
}
