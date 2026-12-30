import { RateUnitItem } from '../model/ShuYoModels';
import { AppPrefsService } from './AppPrefsService';
import { CourseReviewApiService } from './CourseReviewApiService';
import { HttpHelper } from './HttpHelper';
import { RcpFetchResult } from './ShuSessionJar';
import { SHUYO_APP_DISPLAY_VERSION, SHUYO_APP_PLATFORM } from './ShuYoBackendService';

export interface RateReviewSaveResult {
  ok: boolean;
  message: string;
}

export interface MyReviewDetailData {
  overall: number;
  singleAnswers: Record<string, string>;
  multiAnswers: Record<string, Array<string>>;
}

export interface RateFeedbackItem {
  id: string;
  kind: string;
  content: string;
  status: string;
  reply: string;
}

/**
 * ShuYo 课评学生鉴权读写与纠错反馈 API（需 Bearer Student Token）：
 * - GET    /api/v1/student/rate/reviews
 * - GET    /api/v1/student/rate/reviews/{unitId}
 * - PUT    /api/v1/student/rate/reviews/{unitId}
 * - DELETE /api/v1/student/rate/reviews/{unitId}
 * - GET    /api/v1/student/rate/feedback
 * - POST   /api/v1/student/rate/feedback
 * - GET    /api/v1/student/rate/feedback/{id}
 * - POST   /api/v1/student/rate/feedback/{id}/close
 */
export class CourseReviewStudentApi {
  static async fetchMyReviews(studentToken: string): Promise<Array<RateUnitItem>> {
    if (studentToken.length === 0) {
      return [];
    }
    const res: RcpFetchResult = await CourseReviewApiService.sendRateRequest(
      'GET',
      '/api/v1/student/rate/reviews',
      studentToken
    );
    const root: Record<string, Object> | undefined = HttpHelper.parseJsonObject(res.body);
    const data: Record<string, Object> | undefined =
      root !== undefined && typeof root['data'] === 'object' && root['data'] !== null
        ? root['data'] as Record<string, Object>
        : undefined;
    if (!res.ok || data === undefined || !Array.isArray(data['items'])) {
      return [];
    }
    const out: Array<RateUnitItem> = [];
    const items: Array<Object> = data['items'] as Array<Object>;
    for (let i = 0; i < items.length; i++) {
      const r: Record<string, Object> = items[i] as Record<string, Object>;
      const unitObj: Object | undefined = r['unit'];
      if (unitObj !== undefined && unitObj !== null && typeof unitObj === 'object') {
        const parsed: RateUnitItem | undefined = CourseReviewApiService.parseUnit(unitObj, AppPrefsService.str($r('app.string.svc_rate_my_review')));
        if (parsed !== undefined) {
          parsed.myOverall = HttpHelper.numField(r, 'overall', 4);
          out.push(parsed);
        }
      }
    }
    return out;
  }

  static async fetchMyReviewForUnit(studentToken: string, unitId: string): Promise<number> {
    if (studentToken.length === 0 || !unitId.startsWith('u_')) {
      return 0;
    }
    const res: RcpFetchResult = await CourseReviewApiService.sendRateRequest(
      'GET',
      `/api/v1/student/rate/reviews/${encodeURIComponent(unitId)}`,
      studentToken
    );
    const root: Record<string, Object> | undefined = HttpHelper.parseJsonObject(res.body);
    const data: Record<string, Object> | undefined =
      root !== undefined && typeof root['data'] === 'object' && root['data'] !== null
        ? root['data'] as Record<string, Object>
        : undefined;
    if (!res.ok || data === undefined) {
      return 0;
    }
    return HttpHelper.numField(data, 'overall', 0);
  }

  static async fetchMyReviewDetail(studentToken: string, unitId: string): Promise<MyReviewDetailData | undefined> {
    if (studentToken.length === 0 || !unitId.startsWith('u_')) {
      return undefined;
    }
    const res: RcpFetchResult = await CourseReviewApiService.sendRateRequest(
      'GET',
      `/api/v1/student/rate/reviews/${encodeURIComponent(unitId)}`,
      studentToken
    );
    const root: Record<string, Object> | undefined = HttpHelper.parseJsonObject(res.body);
    const data: Record<string, Object> | undefined =
      root !== undefined && typeof root['data'] === 'object' && root['data'] !== null
        ? root['data'] as Record<string, Object>
        : undefined;
    if (!res.ok || data === undefined) {
      return undefined;
    }
    const overall: number = HttpHelper.numField(data, 'overall', 0);
    const singleAnswers: Record<string, string> = {};
    const multiAnswers: Record<string, Array<string>> = {};
    const ansObj: Object | undefined = data['answers'];
    if (ansObj !== undefined && ansObj !== null && typeof ansObj === 'object') {
      const rec: Record<string, Object> = ansObj as Record<string, Object>;
      const keys: Array<string> = Object.keys(rec);
      for (let i = 0; i < keys.length; i++) {
        const k: string = keys[i];
        const v: Object = rec[k];
        if (typeof v === 'string') {
          singleAnswers[k] = v;
        } else if (Array.isArray(v)) {
          const arr: Array<string> = [];
          const rawArr: Array<Object> = v as Array<Object>;
          for (let j = 0; j < rawArr.length; j++) {
            if (typeof rawArr[j] === 'string') {
              arr.push(rawArr[j] as string);
            }
          }
          multiAnswers[k] = arr;
        }
      }
    }
    return { overall: overall, singleAnswers: singleAnswers, multiAnswers: multiAnswers };
  }

  static async saveReviewAnswers(
    studentToken: string,
    unitId: string,
    overall: number,
    singleAnswers: Record<string, string>,
    multiAnswers: Record<string, Array<string>>
  ): Promise<RateReviewSaveResult> {
    if (studentToken.length === 0) {
      return { ok: false, message: AppPrefsService.str($r('app.string.svc_rate_need_verify')) };
    }
    if (!unitId.startsWith('u_')) {
      return { ok: false, message: AppPrefsService.str($r('app.string.svc_rate_demo_unsupported')) };
    }
    const answers: Record<string, Object> = {};
    const sKeys: Array<string> = Object.keys(singleAnswers);
    for (let i = 0; i < sKeys.length; i++) {
      const k: string = sKeys[i];
      if (singleAnswers[k].length > 0) {
        answers[k] = singleAnswers[k];
      }
    }
    const mKeys: Array<string> = Object.keys(multiAnswers);
    for (let i = 0; i < mKeys.length; i++) {
      const k: string = mKeys[i];
      if (multiAnswers[k].length > 0) {
        answers[k] = multiAnswers[k];
      }
    }
    const body: string = JSON.stringify({
      overall: Math.max(1, Math.min(5, overall)),
      answers: answers
    });
    const res: RcpFetchResult = await CourseReviewApiService.sendRateRequest(
      'PUT',
      `/api/v1/student/rate/reviews/${encodeURIComponent(unitId)}`,
      studentToken,
      body
    );
    if (res.ok) {
      return { ok: true, message: AppPrefsService.str($r('app.string.svc_rate_submit_ok')) };
    }
    const root: Record<string, Object> | undefined = HttpHelper.parseJsonObject(res.body);
    return { ok: false, message: HttpHelper.strField(root, 'error', AppPrefsService.str($r('app.string.svc_rate_submit_fail'))) };
  }

  static async saveReview(
    studentToken: string,
    unitId: string,
    overall: number,
    gradingLabel: string,
    tags: Array<string>
  ): Promise<RateReviewSaveResult> {
    if (studentToken.length === 0) {
      return { ok: false, message: AppPrefsService.str($r('app.string.svc_rate_need_verify')) };
    }
    if (!unitId.startsWith('u_')) {
      return { ok: false, message: AppPrefsService.str($r('app.string.svc_rate_demo_unsupported')) };
    }
    const answers: Record<string, Object> = {};
    if (gradingLabel.length > 0) {
      answers['grading'] = gradingLabel;
    }
    if (tags.length > 0) {
      answers['experience'] = tags;
    }
    const body: string = JSON.stringify({
      overall: Math.max(1, Math.min(5, overall)),
      answers: answers
    });
    const res: RcpFetchResult = await CourseReviewApiService.sendRateRequest(
      'PUT',
      `/api/v1/student/rate/reviews/${encodeURIComponent(unitId)}`,
      studentToken,
      body
    );
    if (res.ok) {
      return { ok: true, message: AppPrefsService.str($r('app.string.svc_rate_submit_ok')) };
    }
    const root: Record<string, Object> | undefined = HttpHelper.parseJsonObject(res.body);
    return { ok: false, message: HttpHelper.strField(root, 'error', AppPrefsService.str($r('app.string.svc_rate_submit_fail'))) };
  }

  static async deleteReview(studentToken: string, unitId: string): Promise<RateReviewSaveResult> {
    if (studentToken.length === 0) {
      return { ok: false, message: AppPrefsService.str($r('app.string.svc_rate_need_verify_short')) };
    }
    const res: RcpFetchResult = await CourseReviewApiService.sendRateRequest(
      'DELETE',
      `/api/v1/student/rate/reviews/${encodeURIComponent(unitId)}`,
      studentToken
    );
    if (res.ok || res.statusCode === 204) {
      return { ok: true, message: AppPrefsService.str($r('app.string.svc_rate_delete_ok')) };
    }
    const root: Record<string, Object> | undefined = HttpHelper.parseJsonObject(res.body);
    return { ok: false, message: HttpHelper.strField(root, 'error', AppPrefsService.str($r('app.string.svc_rate_delete_fail'))) };
  }

  static async listRateFeedback(studentToken: string): Promise<Array<RateFeedbackItem>> {
    if (studentToken.length === 0) {
      return [];
    }
    const res: RcpFetchResult = await CourseReviewApiService.sendRateRequest(
      'GET',
      '/api/v1/student/rate/feedback',
      studentToken
    );
    const root: Record<string, Object> | undefined = HttpHelper.parseJsonObject(res.body);
    if (!res.ok || root === undefined || !Array.isArray(root['data'])) {
      return [];
    }
    return (root['data'] as Array<Object>).map((item: Object): RateFeedbackItem => {
      const r: Record<string, Object> = item as Record<string, Object>;
      return {
        id: HttpHelper.strField(r, 'id'),
        kind: HttpHelper.strField(r, 'kind'),
        content: HttpHelper.strField(r, 'content'),
        status: HttpHelper.strField(r, 'status', 'open'),
        reply: HttpHelper.strField(r, 'reply')
      };
    });
  }

  static async submitRateFeedback(
    studentToken: string,
    kind: string,
    content: string,
    unitId: string = '',
    courseId: string = ''
  ): Promise<RateReviewSaveResult> {
    if (studentToken.length === 0) {
      return { ok: false, message: '请先完成 ShuYo 学生身份认证' };
    }
    const payload: Record<string, string> = {
      'kind': kind,
      'content': content.trim(),
      'appVersion': SHUYO_APP_DISPLAY_VERSION,
      'platform': SHUYO_APP_PLATFORM
    };
    if (unitId.length > 0) {
      payload['unitId'] = unitId;
    } else if (courseId.length > 0) {
      payload['courseId'] = courseId;
    }
    const res: RcpFetchResult = await CourseReviewApiService.sendRateRequest(
      'POST',
      '/api/v1/student/rate/feedback',
      studentToken,
      JSON.stringify(payload)
    );
    if (res.ok) {
      return { ok: true, message: AppPrefsService.str($r('app.string.svc_rate_feedback_ok')) };
    }
    const root: Record<string, Object> | undefined = HttpHelper.parseJsonObject(res.body);
    return { ok: false, message: HttpHelper.strField(root, 'error', AppPrefsService.str($r('app.string.svc_rate_feedback_fail'))) };
  }

  static async fetchRateFeedback(studentToken: string, id: string): Promise<RateFeedbackItem | undefined> {
    if (studentToken.length === 0) {
      return undefined;
    }
    const res: RcpFetchResult = await CourseReviewApiService.sendRateRequest(
      'GET',
      `/api/v1/student/rate/feedback/${encodeURIComponent(id)}`,
      studentToken
    );
    const root: Record<string, Object> | undefined = HttpHelper.parseJsonObject(res.body);
    const data: Record<string, Object> | undefined =
      root !== undefined && typeof root['data'] === 'object' && root['data'] !== null
        ? root['data'] as Record<string, Object>
        : undefined;
    if (!res.ok || data === undefined) {
      return undefined;
    }
    return {
      id: HttpHelper.strField(data, 'id', id),
      kind: HttpHelper.strField(data, 'kind'),
      content: HttpHelper.strField(data, 'content'),
      status: HttpHelper.strField(data, 'status', 'open'),
      reply: HttpHelper.strField(data, 'reply')
    };
  }

  static async closeRateFeedback(studentToken: string, id: string): Promise<boolean> {
    if (studentToken.length === 0) {
      return false;
    }
    const res: RcpFetchResult = await CourseReviewApiService.sendRateRequest(
      'POST',
      `/api/v1/student/rate/feedback/${encodeURIComponent(id)}/close`,
      studentToken
    );
    return res.ok;
  }
}
