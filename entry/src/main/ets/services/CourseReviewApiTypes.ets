import { RateUnitItem } from '../model/ShuYoModels';
import { AppPrefsService } from './AppPrefsService';
import { HttpHelper } from './HttpHelper';

export interface RateHomePayload {
  units: Array<RateUnitItem>;
  recentUnits: Array<RateUnitItem>;
  colleges: Array<string>;
  rankingKeys: Array<string>;
  rankingTitles: Array<string>;
}

export interface RateRankingPageResult {
  items: Array<RateUnitItem>;
  subcategories: Array<string>;
  hasMore: boolean;
}

export interface RateTeacherSummary {
  id: string;
  name: string;
  college: string;
  title: string;
  courseCount: number;
  averageScore: number;
  reviewCount: number;
}

export interface RateSearchBundle {
  units: Array<RateUnitItem>;
  teachers: Array<RateTeacherSummary>;
}

export interface RateStatOptionItem {
  label: string;
  count: number;
  percent: number;
  isTop: boolean;
}

export interface RateLiveStatSummary {
  title: string;
  topLabel: string;
  answered: number;
  options: Array<RateStatOptionItem>;
}

export interface RateQuestionOption {
  value: string;
  label: string;
}

export interface RateQuestionMeta {
  key: string;
  title: string;
  multi: boolean;
  maxSelections: number;
  options: Array<RateQuestionOption>;
}

/**
 * 课评接口 JSON 解析工具（从 CourseReviewApiService 拆分）。
 */
export class CourseReviewParser {
  static parseUnit(raw: Object, categoryHint: string): RateUnitItem | undefined {
    if (raw === null || typeof raw !== 'object') {
      return undefined;
    }
    const obj: Record<string, Object> = raw as Record<string, Object>;
    const id: string = HttpHelper.strField(obj, 'id');
    const courseObj: Record<string, Object> | undefined =
      obj['course'] !== undefined && typeof obj['course'] === 'object' ? obj['course'] as Record<string, Object> : undefined;
    const teacherObj: Record<string, Object> | undefined =
      obj['teacher'] !== undefined && typeof obj['teacher'] === 'object' ? obj['teacher'] as Record<string, Object> : undefined;
    const courseName: string = HttpHelper.strField(courseObj, 'name').trim();
    const teacherName: string = HttpHelper.strField(teacherObj, 'name').trim();
    if (id.length === 0 || courseName.length === 0) {
      return undefined;
    }
    const avg: number = HttpHelper.numField(obj, 'average', 0);
    const reviewCount: number = HttpHelper.numField(obj, 'reviewCount', 0);
    const gradingTag: string = avg >= 9.0
      ? AppPrefsService.str($r('app.string.grading_generous'))
      : (avg >= 7.8 ? AppPrefsService.str($r('app.string.grading_fair')) : AppPrefsService.str($r('app.string.grading_strict')));
    const tags: Array<string> = [];
    if (categoryHint.length > 0) {
      tags.push(categoryHint);
    }
    const teacherTitle: string = HttpHelper.strField(teacherObj, 'title');
    if (teacherTitle.length > 0) {
      tags.push(teacherTitle);
    }
    return {
      id: id,
      courseCode: HttpHelper.strField(courseObj, 'id', id),
      courseName: courseName,
      teacherId: HttpHelper.strField(teacherObj, 'id'),
      teacherName: teacherName.length > 0 ? teacherName : AppPrefsService.str($r('app.string.svc_teacher_default')),
      college: HttpHelper.strField(courseObj, 'college', AppPrefsService.str($r('app.string.shu_university'))),
      credits: HttpHelper.strField(courseObj, 'credits', '2.0'),
      averageScore: avg > 0 ? Number(avg.toFixed(1)) : 8.5,
      reviewCount: reviewCount,
      gradingTag: gradingTag,
      highlightTags: tags,
      inMySchedule: false,
      myOverall: 0,
      myGrading: gradingTag,
      myExperienceTags: []
    };
  }

  static parseUnitStats(data: Record<string, Object>): Array<RateLiveStatSummary> {
    const summaries: Array<RateLiveStatSummary> = [];
    if (!Array.isArray(data['stats'])) {
      return summaries;
    }
    const statsArr: Array<Object> = data['stats'] as Array<Object>;
    for (let i = 0; i < statsArr.length; i++) {
      const qObj: Record<string, Object> = statsArr[i] as Record<string, Object>;
      const title: string = HttpHelper.strField(qObj, 'title');
      const answered: number = HttpHelper.numField(qObj, 'answered', 0);
      if (title.length === 0 || answered <= 0 || !Array.isArray(qObj['options'])) {
        continue;
      }
      const opts: Array<Object> = qObj['options'] as Array<Object>;
      const parsedOpts: Array<RateStatOptionItem> = [];
      let topLabel: string = '';
      let maxCount: number = -1;
      for (let j = 0; j < opts.length; j++) {
        const oObj: Record<string, Object> = opts[j] as Record<string, Object>;
        const cnt: number = HttpHelper.numField(oObj, 'count', 0);
        const pct: number = HttpHelper.numField(oObj, 'percent', 0);
        const lbl: string = HttpHelper.strField(oObj, 'label');
        const isTop: boolean = oObj['top'] === true;
        if (lbl.length > 0 && cnt > 0) {
          parsedOpts.push({ label: lbl, count: cnt, percent: pct, isTop: isTop });
        }
        if (cnt > maxCount && lbl.length > 0) {
          maxCount = cnt;
          topLabel = `${lbl} (${pct}%)`;
        }
      }
      if (topLabel.length > 0) {
        summaries.push({ title: title, topLabel: topLabel, answered: answered, options: parsedOpts });
      }
    }
    return summaries;
  }
}
