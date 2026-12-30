import { util } from '@kit.ArkTS';
import { AppPrefsService } from './AppPrefsService';
import { HttpHelper } from './HttpHelper';
import { RcpFetchResult, ShuSessionJar } from './ShuSessionJar';

const WEBVPN_ORIGIN = 'https://webvpn.shu.edu.cn';
const WEBVPN_CALLBACK = 'https://webvpn.shu.edu.cn/callback/oauth2';
const WEBVPN_EXTERNAL_ID_FALLBACK = 'YJrvSXWl';

export enum CampusServiceKind {
  ACADEMIC = 'academic',
  CLASSROOM = 'classroom',
  OTP = 'otp',
  THERE = 'there',
  GRADUATE = 'graduate',
  CAMPUS_CARD = 'campus_card'
}

export interface WebVpnHandshakeResult {
  ok: boolean;
  message: string;
}

/**
 * 上海大学 WebVPN 网关认证与双通道路由服务（对应 ShuYo webvpn_gateway_service / campus_service_route）：
 * - GET  /api/access/authentication/list?type=0
 * - POST /api/access/auth/start
 * - GET  newsso/oauth/authorize -> /callback/oauth2
 * - POST /api/access/auth/finish
 * - GET  /api/access/user/info
 * - 为教务、空教室、动态口令、There 图书馆提供直连 / WebVPN 代理域名切换
 */
export class WebVpnGatewayService {
  private static lastValidatedAtMs: number = 0;
  private static preferWebVpnFlag: boolean = false;

  static shouldStartWithWebVpn(allowWebVpn: boolean): boolean {
    if (!allowWebVpn || !ShuSessionJar.hasSsoSession()) {
      return false;
    }
    return WebVpnGatewayService.preferWebVpnFlag || ShuSessionJar.getWebVpnToken().length > 0;
  }

  static markDirectFailed(): void {
    WebVpnGatewayService.preferWebVpnFlag = true;
  }

  static markDirectSucceeded(): void {
    WebVpnGatewayService.preferWebVpnFlag = false;
  }

  static directHost(service: CampusServiceKind): string {
    if (service === CampusServiceKind.ACADEMIC) {
      return 'jwxt.shu.edu.cn';
    }
    if (service === CampusServiceKind.CLASSROOM) {
      return 'classroom.cc.shu.edu.cn';
    }
    if (service === CampusServiceKind.OTP) {
      return 'otp.shu.edu.cn';
    }
    if (service === CampusServiceKind.THERE) {
      return 'there.shu.edu.cn';
    }
    if (service === CampusServiceKind.GRADUATE) {
      return 'yjs.shu.edu.cn';
    }
    return 'eportal.shu.edu.cn';
  }

  static webVpnHost(service: CampusServiceKind): string {
    if (service === CampusServiceKind.ACADEMIC) {
      return 'https-jwxt-shu-edu-cn-443.webvpn.shu.edu.cn';
    }
    if (service === CampusServiceKind.CLASSROOM) {
      return 'https-classroom-cc-shu-edu-cn-443.webvpn.shu.edu.cn';
    }
    if (service === CampusServiceKind.OTP) {
      return 'https-otp-shu-edu-cn-443.webvpn.shu.edu.cn';
    }
    if (service === CampusServiceKind.THERE) {
      return 'https-there-shu-edu-cn-443.webvpn.shu.edu.cn';
    }
    return WebVpnGatewayService.directHost(service);
  }

  static supportsWebVpn(service: CampusServiceKind): boolean {
    return service === CampusServiceKind.ACADEMIC ||
      service === CampusServiceKind.CLASSROOM ||
      service === CampusServiceKind.OTP ||
      service === CampusServiceKind.THERE;
  }

  static serviceUrl(service: CampusServiceKind, path: string, useWebVpn: boolean): string {
    const host: string = useWebVpn && WebVpnGatewayService.supportsWebVpn(service)
      ? WebVpnGatewayService.webVpnHost(service)
      : WebVpnGatewayService.directHost(service);
    let normalizedPath: string = path.startsWith('/') ? path : `/${path}`;
    if (useWebVpn && normalizedPath.startsWith('//')) {
      normalizedPath = normalizedPath.replace(/^\/+/, '/');
    }
    return `https://${host}${normalizedPath}`;
  }

  private static legacyWebVpnHosts(service: CampusServiceKind): Array<string> {
    if (service === CampusServiceKind.ACADEMIC) {
      return ['http-jwxt-shu-edu-cn-80.webvpn.shu.edu.cn'];
    }
    if (service === CampusServiceKind.THERE) {
      return ['http-there-shu-edu-cn-80.webvpn.shu.edu.cn'];
    }
    return [];
  }

  static mapDirectUrlToWebVpn(service: CampusServiceKind, rawUrl: string): string {
    if (!WebVpnGatewayService.supportsWebVpn(service)) {
      return rawUrl;
    }
    const direct: string = WebVpnGatewayService.directHost(service);
    const proxy: string = WebVpnGatewayService.webVpnHost(service);
    const legacy: Array<string> = WebVpnGatewayService.legacyWebVpnHosts(service);
    const host: string = ShuSessionJar.extractHost(rawUrl);
    if (host !== direct && host !== proxy && legacy.indexOf(host) < 0) {
      return rawUrl;
    }
    const m: RegExpMatchArray | null = rawUrl.match(/^https?:\/\/[^/?#]+(.*)$/i);
    let rest: string = m !== null && m[1] !== undefined ? m[1] : '/';
    if (rest.startsWith('//')) {
      rest = rest.replace(/^\/+/, '/');
    }
    return `https://${proxy}${rest}`;
  }

  static isPortalRedirect(baseUrl: string, location: string): boolean {
    if (location.length === 0) {
      return false;
    }
    const resolved: string = ShuSessionJar.resolveLocation(baseUrl, location);
    return ShuSessionJar.extractHost(resolved) === 'webvpn.shu.edu.cn';
  }

  static async validateSession(): Promise<boolean> {
    if (ShuSessionJar.getWebVpnToken().length === 0) {
      return false;
    }
    const res: RcpFetchResult = await ShuSessionJar.fetch(
      'GET',
      `${WEBVPN_ORIGIN}/api/access/user/info`,
      {
        referer: `${WEBVPN_ORIGIN}/site-nav/`,
        connectMs: 6000,
        transferMs: 8000
      }
    );
    if (!res.ok) {
      return false;
    }
    const root: Record<string, Object> | undefined = HttpHelper.parseJsonObject(res.body);
    if (root === undefined || HttpHelper.numField(root, 'code', -1) !== 0) {
      return false;
    }
    const data: Record<string, Object> | undefined =
      root['data'] !== undefined && typeof root['data'] === 'object' && root['data'] !== null
        ? root['data'] as Record<string, Object>
        : undefined;
    const uid: string = HttpHelper.strField(data, 'userId');
    const valid: boolean = uid.length > 0 && uid !== '0';
    if (valid) {
      WebVpnGatewayService.lastValidatedAtMs = Date.now();
    }
    return valid;
  }

  static async ensureSession(forceRevalidate: boolean = false): Promise<WebVpnHandshakeResult> {
    if (!forceRevalidate &&
      ShuSessionJar.getWebVpnToken().length > 0 &&
      Date.now() - WebVpnGatewayService.lastValidatedAtMs < 180000) {
      return { ok: true, message: AppPrefsService.str($r('app.string.svc_vpn_valid')) };
    }
    if (await WebVpnGatewayService.validateSession()) {
      return { ok: true, message: AppPrefsService.str($r('app.string.svc_vpn_valid')) };
    }
    return await WebVpnGatewayService.establishSessionFromSso();
  }

  private static encodeWebVpnState(externalId: string): string {
    const raw: string = JSON.stringify({
      externalId: externalId
    });
    const encoder: util.TextEncoder = util.TextEncoder.create('utf-8');
    return new util.Base64Helper().encodeToStringSync(encoder.encodeInto(raw));
  }

  private static extractExternalId(body: string): string {
    const root: Record<string, Object> | undefined = HttpHelper.parseJsonObject(body);
    if (root === undefined || root['data'] === undefined || typeof root['data'] !== 'object') {
      return WEBVPN_EXTERNAL_ID_FALLBACK;
    }
    const dataObj: Record<string, Object> = root['data'] as Record<string, Object>;
    const listRaw: Object | undefined = dataObj['list'] ?? dataObj['items'] ?? root['data'];
    if (Array.isArray(listRaw)) {
      const list: Array<Object> = listRaw as Array<Object>;
      for (let i = 0; i < list.length; i++) {
        const item: Record<string, Object> = list[i] as Record<string, Object>;
        if (HttpHelper.strField(item, 'authType') === '5') {
          const extId: string = HttpHelper.strField(item, 'externalId');
          if (extId.length > 0) {
            return extId;
          }
        }
      }
      for (let i = 0; i < list.length; i++) {
        const item: Record<string, Object> = list[i] as Record<string, Object>;
        const extId: string = HttpHelper.strField(item, 'externalId', HttpHelper.strField(item, 'id'));
        const name: string = HttpHelper.strField(item, 'name') + HttpHelper.strField(item, 'type');
        if (extId.length > 0 && (name.indexOf('oauth') >= 0 || name.indexOf('统一') >= 0 || i === 0)) {
          return extId;
        }
      }
    }
    return WEBVPN_EXTERNAL_ID_FALLBACK;
  }

  static async establishSessionFromSso(): Promise<WebVpnHandshakeResult> {
    if (!ShuSessionJar.hasSsoSession()) {
      return { ok: false, message: AppPrefsService.str($r('app.string.svc_vpn_need_login')) };
    }
    const session = ShuSessionJar.createNoRedirectSession(10000, 14000);
    try {
      // 1. 拉取认证方式，解析 externalId
      const listRes: RcpFetchResult = await ShuSessionJar.fetchWithSession(
        session,
        'GET',
        `${WEBVPN_ORIGIN}/api/access/authentication/list?type=0`,
        { referer: `${WEBVPN_ORIGIN}/auth/login`, origin: WEBVPN_ORIGIN }
      );
      const externalId: string = listRes.ok
        ? WebVpnGatewayService.extractExternalId(listRes.body)
        : WEBVPN_EXTERNAL_ID_FALLBACK;
      const state: string = WebVpnGatewayService.encodeWebVpnState(externalId);

      // 2. 启动 OAuth 授权
      const startRes: RcpFetchResult = await ShuSessionJar.fetchWithSession(
        session,
        'POST',
        `${WEBVPN_ORIGIN}/api/access/auth/start`,
        {
          referer: `${WEBVPN_ORIGIN}/auth/login`,
          origin: WEBVPN_ORIGIN,
          contentType: 'application/json; charset=utf-8',
          body: JSON.stringify({
            externalId: externalId,
            data: JSON.stringify({
              callbackUrl: WEBVPN_CALLBACK,
              state: state
            })
          })
        }
      );
      const startRoot: Record<string, Object> | undefined = HttpHelper.parseJsonObject(startRes.body);
      if (startRoot === undefined || HttpHelper.numField(startRoot, 'code', -1) !== 0) {
        return { ok: false, message: AppPrefsService.str($r('app.string.svc_vpn_start_fail')) };
      }
      const startData: Record<string, Object> | undefined =
        typeof startRoot['data'] === 'object' && startRoot['data'] !== null
          ? startRoot['data'] as Record<string, Object>
          : undefined;
      const actionObj: Record<string, Object> | undefined =
        startData !== undefined && typeof startData['action'] === 'object' && startData['action'] !== null
          ? startData['action'] as Record<string, Object>
          : undefined;
      let loginUrl: string = HttpHelper.strField(actionObj, 'login_url');
      if (loginUrl.length === 0) {
        return { ok: false, message: AppPrefsService.str($r('app.string.svc_vpn_no_url')) };
      }
      // 将可能存在的 webvpn 代理 SSO 域名规整为直连 newsso
      loginUrl = loginUrl.replace(
        /^https?:\/\/https-newsso-shu-edu-cn-443\.webvpn\.shu\.edu\.cn/i,
        'https://newsso.shu.edu.cn'
      );

      // 3. 携带 SHU_OAUTH2 访问 newsso/oauth/authorize 换取 code
      const authRes: RcpFetchResult = await ShuSessionJar.fetchWithSession(session, 'GET', loginUrl, {
        accept: 'text/html,application/xhtml+xml,*/*;q=0.8',
        referer: 'https://newsso.shu.edu.cn',
        origin: 'https://newsso.shu.edu.cn'
      });
      if (authRes.statusCode < 300 || authRes.statusCode >= 400 || authRes.location.length === 0) {
        return { ok: false, message: AppPrefsService.str($r('app.string.svc_vpn_auth_fail')) };
      }
      if (authRes.location.indexOf('/oauth2/login/') >= 0) {
        return { ok: false, message: AppPrefsService.str($r('app.string.svc_vpn_sso_expired')) };
      }
      const callbackUrl: string = ShuSessionJar.resolveLocation(loginUrl, authRes.location);
      const codeMatch: RegExpMatchArray | null = callbackUrl.match(/[?&]code=([^&]+)/);
      const code: string = codeMatch !== null ? decodeURIComponent(codeMatch[1]) : '';
      if (code.length === 0) {
        return { ok: false, message: AppPrefsService.str($r('app.string.svc_vpn_no_callback')) };
      }

      // 4. 调用 auth/finish 写入 webvpn-token
      const deviceId: string = await ShuSessionJar.getOrCreateWebVpnDeviceId();
      const finishRes: RcpFetchResult = await ShuSessionJar.fetchWithSession(
        session,
        'POST',
        `${WEBVPN_ORIGIN}/api/access/auth/finish`,
        {
          referer: WEBVPN_CALLBACK,
          origin: WEBVPN_ORIGIN,
          contentType: 'application/json; charset=utf-8',
          body: JSON.stringify({
            externalId: externalId,
            data: JSON.stringify({
              callbackUrl: WEBVPN_CALLBACK,
              code: code,
              deviceId: deviceId,
              state: state
            })
          })
        }
      );
      const finishRoot: Record<string, Object> | undefined = HttpHelper.parseJsonObject(finishRes.body);
      if (finishRoot === undefined || HttpHelper.numField(finishRoot, 'code', -1) !== 0) {
        return { ok: false, message: AppPrefsService.str($r('app.string.svc_vpn_issue_fail')) };
      }

      // 5. 校验 /api/access/user/info 并落盘 Cookie 罐
      const infoRes: RcpFetchResult = await ShuSessionJar.fetchWithSession(
        session,
        'GET',
        `${WEBVPN_ORIGIN}/api/access/user/info`,
        { referer: `${WEBVPN_ORIGIN}/site-nav/`, origin: WEBVPN_ORIGIN }
      );
      const infoRoot: Record<string, Object> | undefined = HttpHelper.parseJsonObject(infoRes.body);
      if (infoRoot === undefined || HttpHelper.numField(infoRoot, 'code', -1) !== 0) {
        return { ok: false, message: AppPrefsService.str($r('app.string.svc_vpn_verify_fail')) };
      }
      WebVpnGatewayService.lastValidatedAtMs = Date.now();
      await ShuSessionJar.saveToPrefs();
      return { ok: true, message: AppPrefsService.str($r('app.string.svc_vpn_connected')) };
    } catch (_err) {
      return { ok: false, message: AppPrefsService.str($r('app.string.svc_vpn_timeout')) };
    } finally {
      session.close();
    }
  }
}
