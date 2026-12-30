import { rcp } from '@kit.RemoteCommunicationKit';
import { CampusCardBillItem } from '../model/ShuYoModels';
import { AppPrefsService } from './AppPrefsService';
import { HttpHelper } from './HttpHelper';
import { EportalSyncResult, ShuEportalService } from './ShuEportalService';
import { getShuUserAgent, RcpFetchResult, ShuSessionJar } from './ShuSessionJar';
import { ShuSsoCrypto } from './ShuSsoCrypto';

const EPORTAL_AUTH_URL =
  'https://newsso.shu.edu.cn/oauth/authorize?response_type=code' +
  '&client_id=WUHWfrntnWYHZfzQ5QvXUCVy' +
  '&redirect_uri=https%3A%2F%2Feportal.shu.edu.cn%2Flogin&scope=1';
const NEWSSO_ORIGIN = 'https://newsso.shu.edu.cn';

export interface TwoStepMethodOption {
  method: string; // 'sms' | 'wecom'
  label: string;
  targetHint: string;
}

export interface ShuLoginOutcome {
  status: 'success' | 'two_step' | 'error';
  message: string;
  twoStepMethods?: Array<TwoStepMethodOption>;
  studentId?: string;
  studentName?: string;
  accessToken?: string;
  cardBalance?: number;
  cardStatus?: string;
  bills?: Array<CampusCardBillItem>;
}

interface PendingChallenge {
  loginUrl: string;
  params: string;
  username: string;
  encryptedPassword: string;
}

/**
 * 上海大学统一身份认证（newsso.shu.edu.cn）原生 RCP 协议客户端：
 * - 基于 HarmonyOS @kit.RemoteCommunicationKit (rcp) 禁用自动跳转并精准管理会话 Cookie
 * - 校内外直连可用，无需 WebVPN，支持 RSA-1024 密码加密与短信/企微二次验证
 */
export class ShuAuthService {
  private static cookieMap: Map<string, string> = new Map<string, string>();
  private static pendingChallenge: PendingChallenge | undefined = undefined;

  static resetMemorySession(): void {
    ShuAuthService.cookieMap.clear();
    ShuAuthService.pendingChallenge = undefined;
  }

  private static syncCookiesToJar(): void {
    ShuAuthService.cookieMap.forEach((val: string, key: string) => {
      if (key.length > 0 && val.length > 0) {
        ShuSessionJar.setCookie('newsso.shu.edu.cn', key, val, '/');
      }
    });
  }

  /**
   * 复用已持久化的 newsso SHU_OAUTH2 会话静默签发任意校内 OAuth 客户端授权回调地址。
   * 返回形如 `https://jwxt.shu.edu.cn/sso/shulogin?code=...` 的回调 URL，失败或需重登返回空串。
   */
  static async authorizeOAuthClient(
    clientId: string,
    redirectUri: string,
    scope: string,
    state: string = ''
  ): Promise<string> {
    if (!ShuSessionJar.hasSsoSession()) {
      return '';
    }
    const url: string =
      `${NEWSSO_ORIGIN}/oauth/authorize?response_type=code` +
      `&client_id=${encodeURIComponent(clientId)}` +
      `&redirect_uri=${encodeURIComponent(redirectUri)}` +
      `&scope=${encodeURIComponent(scope)}` +
      `&state=${encodeURIComponent(state)}`;
    const res: RcpFetchResult = await ShuSessionJar.fetch('GET', url, {
      accept: 'text/html,application/xhtml+xml,*/*;q=0.8',
      referer: NEWSSO_ORIGIN,
      origin: NEWSSO_ORIGIN,
      connectMs: 8000,
      transferMs: 12000
    });
    if (res.statusCode < 300 || res.statusCode >= 400 || res.location.length === 0) {
      return '';
    }
    if (res.location.indexOf('/oauth2/login/') >= 0) {
      return '';
    }
    return ShuSessionJar.resolveLocation(url, res.location);
  }

  /**
   * 复用已有 SHU_OAUTH2 会话静默刷新 eportal access_token。
   */
  static async refreshEportalTokenFromSso(expectedUid: string): Promise<EportalSyncResult | undefined> {
    const callbackUrl: string = await ShuAuthService.authorizeOAuthClient(
      'WUHWfrntnWYHZfzQ5QvXUCVy',
      'https://eportal.shu.edu.cn/login',
      '1',
      ''
    );
    if (callbackUrl.length === 0) {
      return undefined;
    }
    const codeMatch: RegExpMatchArray | null = callbackUrl.match(/[?&]code=([^&]+)/);
    const code: string = codeMatch !== null ? decodeURIComponent(codeMatch[1]) : '';
    if (code.length === 0) {
      return undefined;
    }
    return await ShuEportalService.exchangeCodeAndFetch(code, expectedUid);
  }

  private static createNoRedirectSession(): rcp.Session {
    return rcp.createSession({
      requestConfiguration: {
        transfer: {
          autoRedirect: false,
          timeout: { connectMs: 10000, transferMs: 12000 }
        }
      }
    });
  }

  private static buildCookieHeader(): string {
    const pairs: Array<string> = [];
    ShuAuthService.cookieMap.forEach((val: string, key: string) => {
      if (key.length > 0 && val.length > 0) {
        pairs.push(`${key}=${val}`);
      }
    });
    return pairs.join('; ');
  }

  private static captureCookies(resp: rcp.Response): void {
    const cookies: Array<rcp.ResponseCookie> | undefined = resp.cookies;
    if (cookies !== undefined) {
      for (let i = 0; i < cookies.length; i++) {
        const c: rcp.ResponseCookie = cookies[i];
        if (c.name !== undefined && c.name.length > 0 && c.value !== undefined) {
          ShuAuthService.cookieMap.set(c.name, c.value);
        }
      }
    }
    const rawSetCookie: string | Array<string> | undefined = resp.headers['set-cookie'];
    if (typeof rawSetCookie === 'string') {
      ShuAuthService.parseCookieLine(rawSetCookie);
    } else if (Array.isArray(rawSetCookie)) {
      for (let i = 0; i < rawSetCookie.length; i++) {
        ShuAuthService.parseCookieLine(rawSetCookie[i]);
      }
    }
  }

  private static parseCookieLine(line: string): void {
    const firstPart: string = line.split(';')[0]?.trim() ?? '';
    const eq: number = firstPart.indexOf('=');
    if (eq > 0) {
      const k: string = firstPart.substring(0, eq).trim();
      const v: string = firstPart.substring(eq + 1).trim();
      if (k.length > 0 && v.length > 0) {
        ShuAuthService.cookieMap.set(k, v);
      }
    }
  }

  private static resolveLocation(baseUrl: string, location: string): string {
    if (location.startsWith('https://') || location.startsWith('http://')) {
      return location.replace(/^http:\/\/([^/]*\.shu\.edu\.cn)/i, 'https://$1');
    }
    const originMatch: RegExpMatchArray | null = baseUrl.match(/^(https?:\/\/[^/]+)/i);
    const origin: string = originMatch !== null ? originMatch[1] : NEWSSO_ORIGIN;
    return location.startsWith('/') ? `${origin}${location}` : `${origin}/${location}`;
  }

  private static extractLocation(resp: rcp.Response): string {
    const loc: string | undefined = resp.headers.location;
    return typeof loc === 'string' ? loc : '';
  }

  private static async sendRaw(
    session: rcp.Session,
    method: 'GET' | 'POST',
    url: string,
    jsonBody?: string,
    referer?: string
  ): Promise<rcp.Response> {
    const headers: rcp.RequestHeaders = {
      'accept': 'application/json, text/plain, */*',
      'user-agent': getShuUserAgent()
    };
    const ck: string = ShuAuthService.buildCookieHeader();
    if (ck.length > 0) {
      headers['cookie'] = ck;
    }
    if (referer !== undefined && referer.length > 0) {
      headers['referer'] = referer;
      const originMatch: RegExpMatchArray | null = referer.match(/^(https?:\/\/[^/]+)/i);
      if (originMatch !== null) {
        headers['origin'] = originMatch[1];
      }
    }
    if (jsonBody !== undefined) {
      headers['content-type'] = 'application/json; charset=utf-8';
    } else if (method === 'POST') {
      headers['content-length'] = '0';
    }
    const req: rcp.Request = new rcp.Request(url, method, headers, jsonBody);
    const resp: rcp.Response = await session.fetch(req);
    ShuAuthService.captureCookies(resp);
    return resp;
  }

  static async startPasswordLogin(username: string, password: string): Promise<ShuLoginOutcome> {
    const uid: string = username.trim();
    if (uid.length < 4 || password.length === 0) {
      return { status: 'error', message: AppPrefsService.str($r('app.string.svc_auth_bad_input')) };
    }
    ShuAuthService.resetMemorySession();

    const session: rcp.Session = ShuAuthService.createNoRedirectSession();
    try {
      let currentUrl: string = EPORTAL_AUTH_URL;
      let loginUrl: string = '';
      for (let step = 0; step < 10; step++) {
        const resp: rcp.Response = await ShuAuthService.sendRaw(session, 'GET', currentUrl);
        const loc: string = ShuAuthService.extractLocation(resp);
        if (resp.statusCode >= 300 && resp.statusCode < 400 && loc.length > 0) {
          const nextUrl: string = ShuAuthService.resolveLocation(currentUrl, loc);
          if (nextUrl.indexOf('/oauth2/login/') >= 0) {
            loginUrl = nextUrl;
            await ShuAuthService.sendRaw(session, 'GET', loginUrl);
            break;
          }
          if (nextUrl.indexOf('eportal.shu.edu.cn/login') >= 0 && nextUrl.indexOf('code=') >= 0) {
            return await ShuAuthService.finishWithEportalCallback(nextUrl, uid);
          }
          currentUrl = nextUrl;
        } else {
          if (currentUrl.indexOf('/oauth2/login/') >= 0) {
            loginUrl = currentUrl;
          }
          break;
        }
      }

      const marker: string = '/oauth2/login/';
      const idx: number = loginUrl.indexOf(marker);
      if (idx < 0) {
        return { status: 'error', message: AppPrefsService.str($r('app.string.svc_auth_sso_unreachable')) };
      }
      const params: string = loginUrl.substring(idx + marker.length).split('?')[0];
      if (params.length === 0) {
        return { status: 'error', message: AppPrefsService.str($r('app.string.svc_auth_parse_fail')) };
      }

      const encryptedPassword: string = await ShuSsoCrypto.encryptPassword(password);
      const loginBody: string = JSON.stringify({
        username: uid,
        password: encryptedPassword,
        tenantId: '上海大学',
        params: params
      });
      const authResp: rcp.Response = await ShuAuthService.sendRaw(
        session,
        'POST',
        `${NEWSSO_ORIGIN}/oauth/userLogin`,
        loginBody,
        loginUrl
      );
      const authJson: Record<string, Object> | undefined =
        HttpHelper.parseJsonObject(authResp.toString() ?? '');
      const msgCode: string = HttpHelper.strField(authJson, 'message');
      if (msgCode !== 'success') {
        return { status: 'error', message: ShuAuthService.mapErrorMessage(msgCode) };
      }

      if (authJson !== undefined && authJson['twoStepRequired'] === true) {
        ShuAuthService.pendingChallenge = {
          loginUrl: loginUrl,
          params: params,
          username: uid,
          encryptedPassword: encryptedPassword
        };
        return {
          status: 'two_step',
          message: AppPrefsService.str($r('app.string.svc_auth_two_step_needed')),
          twoStepMethods: ShuAuthService.parseTwoStepMethods(authJson['twoStepMethods'])
        };
      }

      const redirectUri: string = HttpHelper.strField(authJson, 'redirectUri');
      const targetUrl: string = redirectUri.length > 0
        ? ShuAuthService.resolveLocation(loginUrl, redirectUri)
        : EPORTAL_AUTH_URL;
      return await ShuAuthService.followToEportalCallback(session, targetUrl, uid);
    } catch (_err) {
      return { status: 'error', message: AppPrefsService.str($r('app.string.svc_auth_timeout')) };
    } finally {
      session.close();
    }
  }

  static async sendTwoStepCode(method: string): Promise<ShuLoginOutcome> {
    const ch: PendingChallenge | undefined = ShuAuthService.pendingChallenge;
    if (ch === undefined) {
      return { status: 'error', message: AppPrefsService.str($r('app.string.svc_auth_session_expired')) };
    }
    const session: rcp.Session = ShuAuthService.createNoRedirectSession();
    try {
      const resp: rcp.Response = await ShuAuthService.sendRaw(
        session,
        'POST',
        `${NEWSSO_ORIGIN}/oauth/twoStep/send`,
        JSON.stringify({ method: method }),
        ch.loginUrl
      );
      const json: Record<string, Object> | undefined = HttpHelper.parseJsonObject(resp.toString() ?? '');
      const msgCode: string = HttpHelper.strField(json, 'message');
      if (msgCode !== 'success') {
        return { status: 'error', message: ShuAuthService.mapErrorMessage(msgCode) };
      }
      return { status: 'two_step', message: AppPrefsService.str($r('app.string.svc_auth_code_sent')) };
    } catch (_e) {
      return { status: 'error', message: AppPrefsService.str($r('app.string.svc_auth_code_send_fail')) };
    } finally {
      session.close();
    }
  }

  static async verifyTwoStepCode(method: string, code: string): Promise<ShuLoginOutcome> {
    const ch: PendingChallenge | undefined = ShuAuthService.pendingChallenge;
    if (ch === undefined) {
      return { status: 'error', message: AppPrefsService.str($r('app.string.svc_auth_session_expired')) };
    }
    const session: rcp.Session = ShuAuthService.createNoRedirectSession();
    try {
      const payload: string = JSON.stringify({
        username: ch.username,
        password: ch.encryptedPassword,
        tenantId: '上海大学',
        params: ch.params,
        code: code.trim(),
        method: method
      });
      const resp: rcp.Response = await ShuAuthService.sendRaw(
        session,
        'POST',
        `${NEWSSO_ORIGIN}/oauth/twoStep/verify`,
        payload,
        ch.loginUrl
      );
      const json: Record<string, Object> | undefined = HttpHelper.parseJsonObject(resp.toString() ?? '');
      const msgCode: string = HttpHelper.strField(json, 'message');
      if (msgCode !== 'success') {
        return { status: 'error', message: ShuAuthService.mapErrorMessage(msgCode) };
      }
      const redirectUri: string = HttpHelper.strField(json, 'redirectUri');
      const targetUrl: string = redirectUri.length > 0
        ? ShuAuthService.resolveLocation(ch.loginUrl, redirectUri)
        : EPORTAL_AUTH_URL;
      ShuAuthService.pendingChallenge = undefined;
      return await ShuAuthService.followToEportalCallback(session, targetUrl, ch.username);
    } catch (_e) {
      return { status: 'error', message: AppPrefsService.str($r('app.string.svc_auth_verify_err')) };
    } finally {
      session.close();
    }
  }

  private static async followToEportalCallback(
    session: rcp.Session,
    startUrl: string,
    expectedUid: string
  ): Promise<ShuLoginOutcome> {
    let url: string = startUrl;
    for (let step = 0; step < 10; step++) {
      if (url.indexOf('eportal.shu.edu.cn/login') >= 0 && url.indexOf('code=') >= 0) {
        return await ShuAuthService.finishWithEportalCallback(url, expectedUid);
      }
      const resp: rcp.Response = await ShuAuthService.sendRaw(session, 'GET', url);
      const loc: string = ShuAuthService.extractLocation(resp);
      if (resp.statusCode >= 300 && resp.statusCode < 400 && loc.length > 0) {
        url = ShuAuthService.resolveLocation(url, loc);
      } else {
        break;
      }
    }
    return { status: 'error', message: AppPrefsService.str($r('app.string.svc_auth_no_portal_code')) };
  }

  private static async finishWithEportalCallback(
    callbackUrl: string,
    expectedUid: string
  ): Promise<ShuLoginOutcome> {
    ShuAuthService.syncCookiesToJar();
    await ShuSessionJar.saveToPrefs();
    const codeMatch: RegExpMatchArray | null = callbackUrl.match(/[?&]code=([^&]+)/);
    const code: string = codeMatch !== null ? decodeURIComponent(codeMatch[1]) : '';
    if (code.length === 0) {
      return { status: 'error', message: AppPrefsService.str($r('app.string.svc_auth_missing_code')) };
    }
    const synced: EportalSyncResult = await ShuEportalService.exchangeCodeAndFetch(code, expectedUid);
    if (!synced.ok) {
      return { status: 'error', message: synced.message };
    }
    return {
      status: 'success',
      message: synced.message,
      studentId: synced.studentId,
      studentName: synced.studentName,
      accessToken: synced.accessToken,
      cardBalance: synced.cardBalance,
      cardStatus: synced.cardStatus,
      bills: synced.bills
    };
  }

  private static parseTwoStepMethods(raw: Object | undefined): Array<TwoStepMethodOption> {
    const out: Array<TwoStepMethodOption> = [];
    if (raw !== undefined && raw !== null && typeof raw === 'object') {
      const map: Record<string, Object> = raw as Record<string, Object>;
      const keys: Array<string> = Object.keys(map);
      for (let i = 0; i < keys.length; i++) {
        const k: string = keys[i];
        const hint: string = HttpHelper.strField(map, k);
        if (k === 'sms') {
          out.push({ method: 'sms', label: AppPrefsService.str($r('app.string.login_sms_code')), targetHint: hint });
        } else if (k === 'wecom') {
          out.push({ method: 'wecom', label: AppPrefsService.str($r('app.string.svc_auth_wecom_code')), targetHint: hint });
        }
      }
    }
    if (out.length === 0) {
      out.push({ method: 'sms', label: AppPrefsService.str($r('app.string.login_sms_code')), targetHint: '' });
    }
    return out;
  }

  private static mapErrorMessage(code: string): string {
    if (code === 'badPassword') {
      return AppPrefsService.str($r('app.string.svc_auth_bad_pwd'));
    }
    if (code === 'userNotFound') {
      return AppPrefsService.str($r('app.string.svc_auth_no_user'));
    }
    if (code === 'badCode' || code === 'invalidCode') {
      return AppPrefsService.str($r('app.string.svc_auth_bad_code'));
    }
    if (code === 'tooManyAttempts') {
      return AppPrefsService.str($r('app.string.svc_auth_too_many'));
    }
    return code.length > 0
      ? AppPrefsService.fmt($r('app.string.svc_auth_failed_code_fmt'), code)
      : AppPrefsService.str($r('app.string.svc_auth_unavailable'));
  }
}
