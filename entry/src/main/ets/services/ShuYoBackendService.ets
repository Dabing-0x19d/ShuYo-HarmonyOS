import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { CampusSystemMode } from '../model/ShuYoModels';
import { AppPrefsService } from './AppPrefsService';
import { HttpHelper } from './HttpHelper';
import { RcpFetchResult, ShuSessionJar } from './ShuSessionJar';

export const SHUYO_API_BASE = 'https://api.shuyo.work';
const STUDENT_PREF_NAME = 'shuyo_student_identity_v1';
export const SHUYO_APP_VERSION = '1.1.0';
export const SHUYO_APP_BUILD = 29;
export const SHUYO_APP_DISPLAY_VERSION = `${SHUYO_APP_VERSION}+${SHUYO_APP_BUILD}`;
export const SHUYO_APP_PLATFORM = 'openharmony';
export const SHUYO_DEVICE_LABEL = 'HarmonyDevice';

export interface StudentIdentitySession {
  token: string;
  studentId: string;
  maskedStudentId: string;
  expiresAt: string;
}

export interface StudentDataDeletionGrant {
  token: string;
  studentId: string;
  maskedStudentId: string;
  expiresAt: string;
}

export interface BackendActionResult {
  ok: boolean;
  message: string;
  id?: string;
}

/**
 * ShuYo 自建后端（https://api.shuyo.work）学生身份认证与底层请求服务：
 * - POST   /api/v1/student/sessions
 * - GET    /api/v1/student/session
 * - DELETE /api/v1/student/session
 * - POST   /api/v1/student/sessions/revoke-all
 * - POST   /api/v1/student/data-deletion/verify
 * - DELETE /api/v1/student/data
 */
export class ShuYoBackendService {
  private static activeSession: StudentIdentitySession | undefined = undefined;
  private static hostCtx: common.Context | undefined = undefined;

  static bindContext(ctx: common.Context | undefined): void {
    if (ctx !== undefined) {
      ShuYoBackendService.hostCtx = ctx;
    }
  }

  static getCurrentSession(): StudentIdentitySession | undefined {
    return ShuYoBackendService.activeSession;
  }

  static getStudentToken(): string {
    return ShuYoBackendService.activeSession?.token ?? '';
  }

  static async sendApi(
    method: 'GET' | 'POST' | 'PUT' | 'DELETE',
    path: string,
    token?: string,
    jsonBody?: string,
    extraHeaders?: Record<string, string>
  ): Promise<RcpFetchResult> {
    const headers: Record<string, string> = {};
    if (token !== undefined && token.length > 0) {
      headers['authorization'] = `Bearer ${token}`;
    }
    if (extraHeaders !== undefined) {
      const keys: Array<string> = Object.keys(extraHeaders);
      for (let i = 0; i < keys.length; i++) {
        headers[keys[i]] = extraHeaders[keys[i]];
      }
    }
    return await ShuSessionJar.fetch(method, `${SHUYO_API_BASE}${path}`, {
      accept: 'application/json',
      contentType: jsonBody !== undefined ? 'application/json; charset=utf-8' : undefined,
      body: jsonBody,
      headers: headers,
      captureCookies: false,
      connectMs: 8000,
      transferMs: 14000
    });
  }

  static async restoreStudentSession(ctx?: common.Context): Promise<StudentIdentitySession | undefined> {
    const targetCtx: common.Context | undefined = ctx ?? ShuYoBackendService.hostCtx;
    if (targetCtx !== undefined) {
      ShuYoBackendService.hostCtx = targetCtx;
    }
    if (targetCtx === undefined) {
      return ShuYoBackendService.activeSession;
    }
    try {
      const pref: preferences.Preferences = await preferences.getPreferences(targetCtx, STUDENT_PREF_NAME);
      const raw: string = (await pref.get('student_session', '')) as string;
      if (raw.length > 2) {
        const obj: Record<string, Object> | undefined = HttpHelper.parseJsonObject(raw);
        if (obj !== undefined) {
          const token: string = HttpHelper.strField(obj, 'token');
          const studentId: string = HttpHelper.strField(obj, 'studentId');
          const masked: string = HttpHelper.strField(obj, 'maskedStudentId');
          const expiresAt: string = HttpHelper.strField(obj, 'expiresAt');
          if (token.length > 0 && studentId.length > 0) {
            ShuYoBackendService.activeSession = {
              token: token,
              studentId: studentId,
              maskedStudentId: masked,
              expiresAt: expiresAt
            };
          }
        }
      }
    } catch (_e) {
      // ignore
    }
    return ShuYoBackendService.activeSession;
  }

  private static async persistStudentSession(session: StudentIdentitySession | undefined): Promise<void> {
    ShuYoBackendService.activeSession = session;
    if (ShuYoBackendService.hostCtx === undefined) {
      return;
    }
    try {
      const pref: preferences.Preferences = await preferences.getPreferences(
        ShuYoBackendService.hostCtx,
        STUDENT_PREF_NAME
      );
      if (session === undefined) {
        await pref.delete('student_session');
      } else {
        await pref.put('student_session', JSON.stringify(session));
      }
      await pref.flush();
    } catch (_e) {
      // ignore
    }
  }

  private static filterSchoolProofCookies(system: CampusSystemMode, rawHeader: string): string {
    if (rawHeader.trim().length === 0) {
      return '';
    }
    const parts: Array<string> = rawHeader.split(';');
    const kept: Array<string> = [];
    for (let i = 0; i < parts.length; i++) {
      const part: string = parts[i].trim();
      const eq: number = part.indexOf('=');
      if (eq < 1 || eq === part.length - 1) {
        continue;
      }
      const name: string = part.substring(0, eq).trim();
      if (system === CampusSystemMode.GRADUATE) {
        if (name === 'GS_SESSIONID') {
          kept.push(part);
        }
      } else {
        const lower: string = name.toLowerCase();
        if (lower !== 'shu_oauth2' && lower !== 'webvpn-token' && lower !== 'gs_sessionid') {
          kept.push(part);
        }
      }
    }
    return kept.join('; ');
  }

  static buildSchoolProof(
    system: CampusSystemMode,
    eportalToken: string
  ): Record<string, string> | undefined {
    if (eportalToken.trim().length > 0) {
      return { 'source': 'eportal', 'token': eportalToken.trim() };
    }
    if (system === CampusSystemMode.GRADUATE) {
      const yjsRaw: string = ShuSessionJar.buildCookieHeader(
        'https://yjs.shu.edu.cn/gsapp/sys/yjsemaphome/portal/index.do',
        false
      );
      const yjsCookie: string = ShuYoBackendService.filterSchoolProofCookies(system, yjsRaw);
      if (yjsCookie.length > 0) {
        return { 'source': 'yjs', 'cookie': yjsCookie };
      }
    } else {
      const jwxtRaw: string = ShuSessionJar.buildCookieHeader('https://jwxt.shu.edu.cn/jwglxt/', false);
      const jwxtCookie: string = ShuYoBackendService.filterSchoolProofCookies(system, jwxtRaw);
      if (jwxtCookie.length > 0) {
        return { 'source': 'jwxt', 'cookie': jwxtCookie };
      }
    }
    return undefined;
  }

  static async enrollStudentSession(
    studentId: string,
    eportalToken: string,
    system: CampusSystemMode = CampusSystemMode.UNDERGRADUATE
  ): Promise<StudentIdentitySession | undefined> {
    if (ShuYoBackendService.activeSession !== undefined &&
      ShuYoBackendService.activeSession.studentId === studentId &&
      ShuYoBackendService.activeSession.token.length > 0) {
      const stillValid: boolean = await ShuYoBackendService.checkCurrentSession();
      if (stillValid) {
        return ShuYoBackendService.activeSession;
      }
    }
    const proof: Record<string, string> | undefined = ShuYoBackendService.buildSchoolProof(system, eportalToken);
    if (proof === undefined || studentId.trim().length === 0) {
      return undefined;
    }
    const body: string = JSON.stringify({
      schoolSession: proof,
      expectedStudentId: studentId.trim(),
      deviceLabel: SHUYO_DEVICE_LABEL,
      userInitiated: true
    });
    const res: RcpFetchResult = await ShuYoBackendService.sendApi(
      'POST',
      '/api/v1/student/sessions',
      ShuYoBackendService.activeSession?.token,
      body
    );
    const root: Record<string, Object> | undefined = HttpHelper.parseJsonObject(res.body);
    const data: Record<string, Object> | undefined =
      root !== undefined && typeof root['data'] === 'object' && root['data'] !== null
        ? root['data'] as Record<string, Object>
        : undefined;
    const token: string = HttpHelper.strField(data, 'token');
    if (!res.ok || token.length === 0) {
      return undefined;
    }
    const created: StudentIdentitySession = {
      token: token,
      studentId: studentId.trim(),
      maskedStudentId: HttpHelper.strField(data, 'maskedStudentId', studentId.trim()),
      expiresAt: HttpHelper.strField(data, 'expiresAt')
    };
    await ShuYoBackendService.persistStudentSession(created);
    return created;
  }

  static async checkCurrentSession(): Promise<boolean> {
    const token: string = ShuYoBackendService.getStudentToken();
    if (token.length === 0) {
      return false;
    }
    const res: RcpFetchResult = await ShuYoBackendService.sendApi('GET', '/api/v1/student/session', token);
    if (res.statusCode === 401) {
      await ShuYoBackendService.persistStudentSession(undefined);
      return false;
    }
    return res.ok;
  }

  static async signOutStudentSession(): Promise<void> {
    const token: string = ShuYoBackendService.getStudentToken();
    await ShuYoBackendService.persistStudentSession(undefined);
    if (token.length > 0) {
      await ShuYoBackendService.sendApi('DELETE', '/api/v1/student/session', token);
    }
  }

  static async revokeAllStudentDevices(): Promise<BackendActionResult> {
    const token: string = ShuYoBackendService.getStudentToken();
    if (token.length === 0) {
      return { ok: false, message: AppPrefsService.str($r('app.string.svc_backend_not_verified')) };
    }
    const res: RcpFetchResult = await ShuYoBackendService.sendApi(
      'POST',
      '/api/v1/student/sessions/revoke-all',
      token
    );
    if (res.ok) {
      await ShuYoBackendService.persistStudentSession(undefined);
      return { ok: true, message: AppPrefsService.str($r('app.string.svc_backend_revoke_ok')) };
    }
    return { ok: false, message: AppPrefsService.str($r('app.string.svc_backend_revoke_fail')) };
  }

  static async beginDataDeletion(
    studentId: string,
    eportalToken: string,
    system: CampusSystemMode
  ): Promise<StudentDataDeletionGrant | undefined> {
    const proof: Record<string, string> | undefined = ShuYoBackendService.buildSchoolProof(system, eportalToken);
    if (proof === undefined) {
      return undefined;
    }
    const res: RcpFetchResult = await ShuYoBackendService.sendApi(
      'POST',
      '/api/v1/student/data-deletion/verify',
      undefined,
      JSON.stringify({ schoolSession: proof, expectedStudentId: studentId })
    );
    const root: Record<string, Object> | undefined = HttpHelper.parseJsonObject(res.body);
    const data: Record<string, Object> | undefined =
      root !== undefined && typeof root['data'] === 'object' && root['data'] !== null
        ? root['data'] as Record<string, Object>
        : undefined;
    const grantToken: string = HttpHelper.strField(data, 'token');
    if (!res.ok || grantToken.length === 0) {
      return undefined;
    }
    return {
      token: grantToken,
      studentId: studentId,
      maskedStudentId: HttpHelper.strField(data, 'maskedStudentId', studentId),
      expiresAt: HttpHelper.strField(data, 'expiresAt')
    };
  }

  static async completeDataDeletion(grantToken: string): Promise<BackendActionResult> {
    const res: RcpFetchResult = await ShuYoBackendService.sendApi(
      'DELETE',
      '/api/v1/student/data',
      undefined,
      JSON.stringify({ token: grantToken })
    );
    if (res.ok) {
      await ShuYoBackendService.persistStudentSession(undefined);
      return { ok: true, message: AppPrefsService.str($r('app.string.svc_backend_purge_ok')) };
    }
    return { ok: false, message: AppPrefsService.str($r('app.string.svc_backend_purge_fail')) };
  }
}
