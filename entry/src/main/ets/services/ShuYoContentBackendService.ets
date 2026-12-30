import { CourseSession, TermScheduleBundle } from '../model/ShuYoModels';
import { AppPrefsService } from './AppPrefsService';
import { HttpHelper } from './HttpHelper';
import { RcpFetchResult, ShuSessionJar } from './ShuSessionJar';
import {
  BackendActionResult,
  SHUYO_APP_BUILD,
  SHUYO_APP_DISPLAY_VERSION,
  SHUYO_APP_PLATFORM,
  SHUYO_APP_VERSION,
  ShuYoBackendService
} from './ShuYoBackendService';

export interface CloudShareCodeInfo {
  id: string;
  code: string;
  expiresAt: string;
  termLabel: string;
  includeNote: boolean;
}

export interface ResolvedCloudShare {
  ok: boolean;
  message: string;
  termLabel: string;
  digest: string;
  sessions: Array<CourseSession>;
}

export interface ShuyoContentRecord {
  id: string;
  title: string;
  content: string;
  plainSummary: string;
  level: string;
  publishedAt: string;
  kind: 'announcements' | 'tips';
}

export interface ClientReleaseRecord {
  version: string;
  build: number;
  notes: string;
  publishedAt: string;
}

export interface ClientBootstrapData {
  latestVersion: string;
  urgentTitle: string;
  urgentContent: string;
  webVpnUnavailable: boolean;
}

export interface ClientFeedbackRecord {
  id: string;
  category: string;
  content: string;
  status: string;
  reply: string;
  createdAt: string;
  lookupToken: string;
}

/**
 * ShuYo 后端业务内容接口（云端课表分享、系统公告、使用提示、Bootstrap、更新日志、意见反馈、心跳）。
 */
export class ShuYoContentBackendService {
  // ==================== 云端课表分享 ====================

  static async getCurrentShareCode(): Promise<CloudShareCodeInfo | undefined> {
    const token: string = ShuYoBackendService.getStudentToken();
    if (token.length === 0) {
      return undefined;
    }
    const res: RcpFetchResult = await ShuYoBackendService.sendApi('GET', '/api/v1/student/shares/current', token);
    const root: Record<string, Object> | undefined = HttpHelper.parseJsonObject(res.body);
    const data: Record<string, Object> | undefined =
      root !== undefined && typeof root['data'] === 'object' && root['data'] !== null
        ? root['data'] as Record<string, Object>
        : undefined;
    if (!res.ok || data === undefined) {
      return undefined;
    }
    const code: string = HttpHelper.strField(data, 'code');
    if (code.length === 0) {
      return undefined;
    }
    return {
      id: HttpHelper.strField(data, 'id'),
      code: code,
      expiresAt: HttpHelper.strField(data, 'expiresAt'),
      termLabel: HttpHelper.strField(data, 'termLabel'),
      includeNote: data['includeNote'] === true
    };
  }

  static async generateCloudShareCode(
    bundle: TermScheduleBundle,
    includeNote: boolean = false
  ): Promise<CloudShareCodeInfo | undefined> {
    const token: string = ShuYoBackendService.getStudentToken();
    if (token.length === 0) {
      return undefined;
    }
    const parts: Array<string> = bundle.termKey.split(':');
    const yearCode: string = parts[0] ?? '2026';
    const termCode: string = parts[1] ?? '3';
    const termPieces: Array<string> = bundle.termLabel.split(' ');
    const sessionsPayload: Array<Record<string, Object>> = bundle.sessions.map((s: CourseSession): Record<string, Object> => {
      const secArr: Array<number> = [];
      for (let n = s.startSection; n <= s.endSection; n++) {
        secArr.push(n);
      }
      const item: Record<string, Object> = {
        'courseName': s.courseName,
        'teacherName': s.teacherName,
        'campus': s.campus,
        'location': s.location,
        'credit': s.credit,
        'weekday': s.weekday,
        'sections': secArr,
        'weeks': s.weeks
      };
      if (includeNote) {
        item['note'] = s.hoursDetail;
      }
      return item;
    });
    const termObj: Record<string, string> = {
      'yearCode': yearCode,
      'termCode': termCode,
      'academicYearName': termPieces[0] ?? `${yearCode}-${Number(yearCode) + 1}`,
      'termName': termPieces[1] ?? '秋'
    };
    const untimedPayload: Array<Record<string, Object>> = (bundle.untimedCourses ?? []).map(
      (u: CourseSession): Record<string, Object> => {
        return {
          'courseName': u.courseName,
          'teacherName': u.teacherName,
          'campus': u.campus,
          'credit': u.credit,
          'weeks': u.weeks,
          'summary': u.hoursDetail.length > 0 ? u.hoursDetail : u.weeksText
        };
      }
    );
    const snapshotObj: Record<string, Object> = {
      'term': termObj,
      'sessions': sessionsPayload,
      'untimedCourses': untimedPayload
    };
    const payloadObj: Record<string, Object> = {
      'requestId': ShuSessionJar.randomHex(16),
      'includeNote': includeNote,
      'snapshot': snapshotObj
    };
    const body: string = JSON.stringify(payloadObj);
    const res: RcpFetchResult = await ShuYoBackendService.sendApi('POST', '/api/v1/student/shares', token, body);
    const root: Record<string, Object> | undefined = HttpHelper.parseJsonObject(res.body);
    const data: Record<string, Object> | undefined =
      root !== undefined && typeof root['data'] === 'object' && root['data'] !== null
        ? root['data'] as Record<string, Object>
        : undefined;
    const code: string = HttpHelper.strField(data, 'code');
    if (!res.ok || code.length === 0) {
      return undefined;
    }
    return {
      id: HttpHelper.strField(data, 'id'),
      code: code,
      expiresAt: HttpHelper.strField(data, 'expiresAt'),
      termLabel: HttpHelper.strField(data, 'termLabel', bundle.termLabel),
      includeNote: data !== undefined && data['includeNote'] === true
    };
  }

  static async destroyCloudShareCode(): Promise<boolean> {
    const token: string = ShuYoBackendService.getStudentToken();
    if (token.length === 0) {
      return false;
    }
    const res: RcpFetchResult = await ShuYoBackendService.sendApi('DELETE', '/api/v1/student/shares/current', token);
    return res.ok || res.statusCode === 204;
  }

  static async resolveCloudShareCode(code: string): Promise<ResolvedCloudShare> {
    const trimmed: string = code.trim();
    if (trimmed.length === 0) {
      return { ok: false, message: AppPrefsService.str($r('app.string.svc_content_enter_code')), termLabel: '', digest: '', sessions: [] };
    }
    const res: RcpFetchResult = await ShuYoBackendService.sendApi(
      'POST',
      '/api/v1/shares/resolve',
      undefined,
      JSON.stringify({ code: trimmed })
    );
    const root: Record<string, Object> | undefined = HttpHelper.parseJsonObject(res.body);
    const data: Record<string, Object> | undefined =
      root !== undefined && typeof root['data'] === 'object' && root['data'] !== null
        ? root['data'] as Record<string, Object>
        : undefined;
    const snap: Record<string, Object> | undefined =
      data !== undefined && typeof data['snapshot'] === 'object' && data['snapshot'] !== null
        ? data['snapshot'] as Record<string, Object>
        : undefined;
    if (!res.ok || snap === undefined || !Array.isArray(snap['sessions'])) {
      return { ok: false, message: HttpHelper.strField(root, 'error', AppPrefsService.str($r('app.string.svc_content_code_invalid'))), termLabel: '', digest: '', sessions: [] };
    }
    const termObj: Record<string, Object> | undefined =
      typeof snap['term'] === 'object' && snap['term'] !== null ? snap['term'] as Record<string, Object> : undefined;
    const termLabel: string = `${HttpHelper.strField(termObj, 'academicYearName')} ${HttpHelper.strField(termObj, 'termName')}`.trim();
    const rawSessions: Array<Object> = snap['sessions'] as Array<Object>;
    const sessions: Array<CourseSession> = [];
    for (let i = 0; i < rawSessions.length; i++) {
      const r: Record<string, Object> = rawSessions[i] as Record<string, Object>;
      const secRaw: Array<Object> = Array.isArray(r['sections']) ? r['sections'] as Array<Object> : [];
      const secs: Array<number> = secRaw.map((n: Object) => Number(n)).filter((n: number) => !isNaN(n) && n > 0);
      const weeksRaw: Array<Object> = Array.isArray(r['weeks']) ? r['weeks'] as Array<Object> : [];
      const weeks: Array<number> = weeksRaw.map((n: Object) => Number(n)).filter((n: number) => !isNaN(n) && n > 0);
      if (secs.length === 0) {
        continue;
      }
      sessions.push({
        id: `cloud-share-${i}`,
        courseCode: '',
        courseName: HttpHelper.strField(r, 'courseName', AppPrefsService.str($r('app.string.svc_prog_course_default'))),
        teacherName: HttpHelper.strField(r, 'teacherName'),
        location: HttpHelper.strField(r, 'location'),
        building: HttpHelper.strField(r, 'location'),
        weekday: HttpHelper.numField(r, 'weekday', 1),
        startSection: secs[0],
        endSection: secs[secs.length - 1],
        weeksText: weeks.length > 0 ? AppPrefsService.fmt($r('app.string.weeks_range_fmt'), String(weeks[0]), String(weeks[weeks.length - 1])) : '',
        weeks: weeks,
        credit: HttpHelper.strField(r, 'credit'),
        hoursDetail: HttpHelper.strField(r, 'note'),
        campus: HttpHelper.strField(r, 'campus'),
        reminderEnabled: false
      });
    }
    return {
      ok: true,
      message: AppPrefsService.fmt($r('app.string.svc_content_parsed_fmt'), sessions.length),
      termLabel: termLabel,
      digest: HttpHelper.strField(data, 'digest'),
      sessions: sessions
    };
  }

  // ==================== 系统公告、使用提示、Bootstrap、版本、反馈、心跳 ====================

  static async fetchContentList(kind: 'announcements' | 'tips'): Promise<Array<ShuyoContentRecord>> {
    const path: string = kind === 'announcements'
      ? `/api/v1/announcements?platform=ios&build=${SHUYO_APP_BUILD}`
      : '/api/v1/tips';
    const res: RcpFetchResult = await ShuYoBackendService.sendApi('GET', path);
    const root: Record<string, Object> | undefined = HttpHelper.parseJsonObject(res.body);
    if (!res.ok || root === undefined || !Array.isArray(root['data'])) {
      return [];
    }
    const rows: Array<Object> = root['data'] as Array<Object>;
    const list: Array<ShuyoContentRecord> = [];
    for (let i = 0; i < rows.length; i++) {
      const r: Record<string, Object> = rows[i] as Record<string, Object>;
      const id: string = HttpHelper.strField(r, 'id');
      const title: string = HttpHelper.strField(r, 'title').trim();
      if (id.length === 0 || title.length === 0) {
        continue;
      }
      list.push({
        id: id,
        title: title,
        content: HttpHelper.strField(r, 'content'),
        plainSummary: HttpHelper.strField(r, 'plainSummary'),
        level: HttpHelper.strField(r, 'level', 'normal'),
        publishedAt: HttpHelper.strField(r, 'publishedAt', HttpHelper.strField(r, 'createdAt')),
        kind: kind
      });
    }
    return list;
  }

  static async fetchBootstrap(): Promise<ClientBootstrapData | undefined> {
    const res: RcpFetchResult = await ShuYoBackendService.sendApi(
      'GET',
      `/api/v1/bootstrap?protocol=2&platform=${SHUYO_APP_PLATFORM}&build=${SHUYO_APP_BUILD}`
    );
    const root: Record<string, Object> | undefined = HttpHelper.parseJsonObject(res.body);
    if (!res.ok || root === undefined) {
      return undefined;
    }
    const data: Record<string, Object> =
      typeof root['data'] === 'object' && root['data'] !== null ? root['data'] as Record<string, Object> : root;
    const updateObj: Record<string, Object> | undefined =
      typeof data['update'] === 'object' && data['update'] !== null
        ? data['update'] as Record<string, Object>
        : undefined;
    const updateLatestObj: Record<string, Object> | undefined =
      updateObj !== undefined && typeof updateObj['latest'] === 'object' && updateObj['latest'] !== null
        ? updateObj['latest'] as Record<string, Object>
        : undefined;
    const versionObj: Record<string, Object> | undefined =
      typeof data['version'] === 'object' && data['version'] !== null
        ? data['version'] as Record<string, Object>
        : undefined;
    const latestObj: Record<string, Object> | undefined =
      typeof data['latestRelease'] === 'object' && data['latestRelease'] !== null
        ? data['latestRelease'] as Record<string, Object>
        : undefined;
    const urgentObj: Record<string, Object> | undefined =
      typeof data['urgentAnnouncement'] === 'object' && data['urgentAnnouncement'] !== null
        ? data['urgentAnnouncement'] as Record<string, Object>
        : (typeof data['latestAnnouncement'] === 'object' && data['latestAnnouncement'] !== null
          ? data['latestAnnouncement'] as Record<string, Object>
          : undefined);
    const vpnObj: Record<string, Object> | undefined =
      typeof data['webVpnStatus'] === 'object' && data['webVpnStatus'] !== null
        ? data['webVpnStatus'] as Record<string, Object>
        : undefined;
    const resolvedLatestVersion: string = HttpHelper.strField(
      updateLatestObj,
      'version',
      HttpHelper.strField(
        versionObj,
        'latestVersion',
        HttpHelper.strField(latestObj, 'version', SHUYO_APP_VERSION)
      )
    );
    const vpnStatus: string = HttpHelper.strField(vpnObj, 'status', HttpHelper.strField(vpnObj, 'state'));
    return {
      latestVersion: resolvedLatestVersion,
      urgentTitle: HttpHelper.strField(urgentObj, 'title'),
      urgentContent: HttpHelper.strField(urgentObj, 'plainSummary', HttpHelper.strField(urgentObj, 'content')),
      webVpnUnavailable: vpnStatus === 'unavailable'
    };
  }

  static async fetchReleases(): Promise<Array<ClientReleaseRecord>> {
    const res: RcpFetchResult = await ShuYoBackendService.sendApi('GET', '/api/v1/releases');
    const root: Record<string, Object> | undefined = HttpHelper.parseJsonObject(res.body);
    if (!res.ok || root === undefined || !Array.isArray(root['data'])) {
      return [];
    }
    return (root['data'] as Array<Object>).map((item: Object): ClientReleaseRecord => {
      const r: Record<string, Object> = item as Record<string, Object>;
      return {
        version: HttpHelper.strField(r, 'version'),
        build: HttpHelper.numField(r, 'buildNumber', HttpHelper.numField(r, 'build', 0)),
        notes: HttpHelper.strField(r, 'notes', HttpHelper.strField(r, 'changelog')),
        publishedAt: HttpHelper.strField(r, 'publishedAt', HttpHelper.strField(r, 'createdAt'))
      };
    });
  }

  private static extractFeedbackReply(r: Record<string, Object>): string {
    const repliesRaw: Object | undefined = r['replies'];
    if (Array.isArray(repliesRaw) && repliesRaw.length > 0) {
      const replies: Array<Object> = repliesRaw as Array<Object>;
      const msgs: Array<string> = [];
      for (let i = 0; i < replies.length; i++) {
        const entry: Object = replies[i];
        if (entry !== null && typeof entry === 'object') {
          const msg: string = HttpHelper.strField(entry as Record<string, Object>, 'message').trim();
          if (msg.length > 0) {
            msgs.push(msg);
          }
        }
      }
      if (msgs.length > 0) {
        return msgs.join('\n');
      }
    }
    return HttpHelper.strField(r, 'reply');
  }

  static async submitFeedback(title: string, content: string, contact: string = ''): Promise<BackendActionResult> {
    const token: string = ShuYoBackendService.getStudentToken();
    const deviceId: string = token.length > 0 ? '' : await ShuSessionJar.getOrCreateWebVpnDeviceId();
    const payload: string = JSON.stringify({
      title: title.trim(),
      content: content.trim(),
      contact: contact.trim(),
      deviceId: deviceId,
      appVersion: SHUYO_APP_DISPLAY_VERSION,
      platform: SHUYO_APP_PLATFORM
    });
    const path: string = token.length > 0 ? '/api/v1/student/feedback' : '/api/v1/feedback';
    const res: RcpFetchResult = await ShuYoBackendService.sendApi('POST', path, token.length > 0 ? token : undefined, payload);
    const root: Record<string, Object> | undefined = HttpHelper.parseJsonObject(res.body);
    const data: Record<string, Object> | undefined =
      root !== undefined && typeof root['data'] === 'object' && root['data'] !== null
        ? root['data'] as Record<string, Object>
        : root;
    if (res.ok) {
      return { ok: true, message: AppPrefsService.str($r('app.string.svc_content_fb_ok')), id: HttpHelper.strField(data, 'id') };
    }
    return { ok: false, message: HttpHelper.strField(root, 'error', AppPrefsService.str($r('app.string.svc_content_fb_fail'))) };
  }

  static async listStudentFeedback(): Promise<Array<ClientFeedbackRecord>> {
    const token: string = ShuYoBackendService.getStudentToken();
    if (token.length === 0) {
      return [];
    }
    const res: RcpFetchResult = await ShuYoBackendService.sendApi('GET', '/api/v1/student/feedback', token);
    const root: Record<string, Object> | undefined = HttpHelper.parseJsonObject(res.body);
    if (!res.ok || root === undefined || !Array.isArray(root['data'])) {
      return [];
    }
    return (root['data'] as Array<Object>).map((item: Object): ClientFeedbackRecord => {
      const r: Record<string, Object> = item as Record<string, Object>;
      return {
        id: HttpHelper.strField(r, 'id'),
        category: HttpHelper.strField(r, 'title', HttpHelper.strField(r, 'category', AppPrefsService.str($r('app.string.svc_content_fb_cat')))),
        content: HttpHelper.strField(r, 'content'),
        status: HttpHelper.strField(r, 'status', 'open'),
        reply: ShuYoContentBackendService.extractFeedbackReply(r),
        createdAt: HttpHelper.strField(r, 'createdAt'),
        lookupToken: ''
      };
    });
  }

  static async fetchFeedbackDetail(id: string, lookupToken?: string): Promise<ClientFeedbackRecord | undefined> {
    const studentToken: string = ShuYoBackendService.getStudentToken();
    const res: RcpFetchResult = studentToken.length > 0
      ? await ShuYoBackendService.sendApi('GET', `/api/v1/student/feedback/${encodeURIComponent(id)}`, studentToken)
      : await ShuYoBackendService.sendApi(
        'GET',
        `/api/v1/feedback/${encodeURIComponent(id)}`,
        undefined,
        undefined,
        lookupToken !== undefined ? { 'x-feedback-token': lookupToken } : undefined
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
      category: HttpHelper.strField(data, 'title', HttpHelper.strField(data, 'category', AppPrefsService.str($r('app.string.svc_content_fb_cat')))),
      content: HttpHelper.strField(data, 'content'),
      status: HttpHelper.strField(data, 'status', 'open'),
      reply: ShuYoContentBackendService.extractFeedbackReply(data),
      createdAt: HttpHelper.strField(data, 'createdAt'),
      lookupToken: lookupToken ?? ''
    };
  }

  static async closeStudentFeedback(id: string): Promise<boolean> {
    const token: string = ShuYoBackendService.getStudentToken();
    if (token.length === 0) {
      return false;
    }
    const res: RcpFetchResult = await ShuYoBackendService.sendApi(
      'POST',
      `/api/v1/student/feedback/${encodeURIComponent(id)}/close`,
      token
    );
    return res.ok;
  }

  static async reportPresenceHeartbeat(): Promise<void> {
    const token: string = ShuYoBackendService.getStudentToken();
    if (token.length === 0) {
      return;
    }
    await ShuYoBackendService.sendApi(
      'POST',
      '/api/v1/student/presence/heartbeat',
      token,
      JSON.stringify({ appVersion: SHUYO_APP_VERSION, appBuild: SHUYO_APP_BUILD, platform: SHUYO_APP_PLATFORM })
    );
  }
}
