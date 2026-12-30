import { CourseSession, TermScheduleBundle } from '../model/ShuYoModels';
import { ShuAuthService } from './ShuAuthService';
import { RcpFetchResult, ShuSessionJar } from './ShuSessionJar';
import { CampusServiceKind, WebVpnGatewayService } from './WebVpnGatewayService';

export const JWXT_CLIENT_ID = 'Km5t225E8KECKQ6ZDm5K2P6aS2459Cua';
export const JWXT_REDIRECT_URI = 'https://jwxt.shu.edu.cn/sso/shulogin';
export const SCHEDULE_INDEX_PATH = '/jwglxt/kbcx/xskbcx_cxXskbcxIndex.html?gnmkdm=N2151&layout=default';
export const SCHEDULE_DATA_PATH = '/jwglxt/kbcx/xskbcx_cxXsgrkb.html?gnmkdm=N2151';

export interface AcademicTermRef {
  yearCode: string;
  termCode: string;
  academicYearName: string;
  termName: string;
  termKey: string;
  termLabel: string;
  rawYjsTerm?: string;
}

export interface AcademicScheduleSyncResult {
  ok: boolean;
  message: string;
  bundles: Array<TermScheduleBundle>;
  terms: Array<AcademicTermRef>;
  usedWebVpn: boolean;
}

export interface FallbackRunResult<T> {
  value: T | undefined;
  usedWebVpn: boolean;
}

/**
 * 本科生教务（jwxt.shu.edu.cn）会话建连、WebVPN 自动回退与通用周次位掩码解析器。
 */
export class AcademicTransportHelper {
  static isLoginRedirectHtml(body: string): boolean {
    const lower: string = body.toLowerCase();
    return lower.indexOf('/oauth2/login') >= 0 ||
      lower.indexOf('newsso.shu.edu.cn') >= 0 ||
      lower.indexOf('newsso-shu-edu-cn') >= 0 ||
      lower.indexOf('jwglxt/xtgl/login_slogin') >= 0 ||
      lower.indexOf('name="yhm"') >= 0;
  }

  static async establishUndergradSession(useWebVpn: boolean): Promise<boolean> {
    if (useWebVpn) {
      const vpn = await WebVpnGatewayService.ensureSession();
      if (!vpn.ok) {
        return false;
      }
    }
    const state: string = ShuSessionJar.randomHex(16);
    const callbackUrl: string = await ShuAuthService.authorizeOAuthClient(
      JWXT_CLIENT_ID,
      JWXT_REDIRECT_URI,
      'jw',
      state
    );
    if (callbackUrl.length === 0) {
      return false;
    }
    let currentUrl: string = useWebVpn
      ? WebVpnGatewayService.mapDirectUrlToWebVpn(CampusServiceKind.ACADEMIC, callbackUrl)
      : callbackUrl;

    const session = ShuSessionJar.createNoRedirectSession(10000, 15000);
    try {
      for (let hop = 0; hop < 10; hop++) {
        const res: RcpFetchResult = await ShuSessionJar.fetchWithSession(session, 'GET', currentUrl, {
          accept: 'text/html,application/xhtml+xml',
          attachWebVpnToken: useWebVpn
        });
        if (res.statusCode >= 300 && res.statusCode < 400 && res.location.length > 0) {
          let nextUrl: string = ShuSessionJar.resolveLocation(currentUrl, res.location);
          if (useWebVpn) {
            if (WebVpnGatewayService.isPortalRedirect(currentUrl, res.location)) {
              return false;
            }
            nextUrl = WebVpnGatewayService.mapDirectUrlToWebVpn(CampusServiceKind.ACADEMIC, nextUrl);
          }
          if (nextUrl.indexOf('/oauth2/login/') >= 0) {
            return false;
          }
          currentUrl = nextUrl;
          continue;
        }
        if (res.ok && currentUrl.indexOf('/jwglxt/') >= 0 && !AcademicTransportHelper.isLoginRedirectHtml(res.body)) {
          await ShuSessionJar.saveToPrefs();
          return true;
        }
        break;
      }
      await ShuSessionJar.saveToPrefs();
      return ShuSessionJar.buildCookieHeader(
        WebVpnGatewayService.serviceUrl(CampusServiceKind.ACADEMIC, '/jwglxt/', useWebVpn),
        false
      ).length > 0;
    } finally {
      session.close();
    }
  }

  static async sendUndergradRequest(
    method: 'GET' | 'POST',
    path: string,
    useWebVpn: boolean,
    formBody?: string,
    refererPath?: string,
    allowRelogin: boolean = true
  ): Promise<RcpFetchResult> {
    const url: string = WebVpnGatewayService.serviceUrl(CampusServiceKind.ACADEMIC, path, useWebVpn);
    const referer: string = WebVpnGatewayService.serviceUrl(
      CampusServiceKind.ACADEMIC,
      refererPath ?? SCHEDULE_INDEX_PATH,
      useWebVpn
    );
    const isForm: boolean = method === 'POST';
    let res: RcpFetchResult = await ShuSessionJar.fetch(method, url, {
      accept: isForm ? 'application/json, text/javascript, */*; q=0.01' : 'text/html,application/xhtml+xml',
      referer: referer,
      contentType: isForm ? 'application/x-www-form-urlencoded;charset=UTF-8' : undefined,
      headers: isForm ? { 'x-requested-with': 'XMLHttpRequest' } : undefined,
      body: formBody,
      attachWebVpnToken: useWebVpn,
      connectMs: useWebVpn ? 7000 : 2000,
      transferMs: useWebVpn ? 12000 : 3000
    });

    const needsAuth: boolean = res.statusCode === 302 || res.statusCode === 301 ||
      res.statusCode === 401 || res.statusCode === 403 || res.statusCode === 901 ||
      (res.ok && AcademicTransportHelper.isLoginRedirectHtml(res.body));

    if (needsAuth && allowRelogin && ShuSessionJar.hasSsoSession()) {
      const established: boolean = await AcademicTransportHelper.establishUndergradSession(useWebVpn);
      if (established) {
        res = await ShuSessionJar.fetch(method, url, {
          accept: isForm ? 'application/json, text/javascript, */*; q=0.01' : 'text/html,application/xhtml+xml',
          referer: referer,
          contentType: isForm ? 'application/x-www-form-urlencoded;charset=UTF-8' : undefined,
          headers: isForm ? { 'x-requested-with': 'XMLHttpRequest' } : undefined,
          body: formBody,
          attachWebVpnToken: useWebVpn,
          connectMs: 8000,
          transferMs: 15000
        });
      }
    }
    return res;
  }

  static async executeUndergradWithFallback<T>(
    allowWebVpn: boolean,
    runner: (useWebVpn: boolean) => Promise<T | undefined>
  ): Promise<FallbackRunResult<T>> {
    if (WebVpnGatewayService.shouldStartWithWebVpn(allowWebVpn)) {
      const fastVpn: T | undefined = await runner(true);
      if (fastVpn !== undefined) {
        return { value: fastVpn, usedWebVpn: true };
      }
      const vpn = await WebVpnGatewayService.ensureSession(true);
      if (vpn.ok) {
        const vpnVal: T | undefined = await runner(true);
        if (vpnVal !== undefined) {
          return { value: vpnVal, usedWebVpn: true };
        }
      }
      const fallbackDirect: T | undefined = await runner(false);
      if (fallbackDirect !== undefined) {
        WebVpnGatewayService.markDirectSucceeded();
        return { value: fallbackDirect, usedWebVpn: false };
      }
      return { value: undefined, usedWebVpn: false };
    }
    const directVal: T | undefined = await runner(false);
    if (directVal !== undefined) {
      WebVpnGatewayService.markDirectSucceeded();
      return { value: directVal, usedWebVpn: false };
    }
    if (allowWebVpn) {
      WebVpnGatewayService.markDirectFailed();
      const vpn = await WebVpnGatewayService.ensureSession();
      if (vpn.ok) {
        const vpnVal: T | undefined = await runner(true);
        if (vpnVal !== undefined) {
          return { value: vpnVal, usedWebVpn: true };
        }
      }
    }
    return { value: undefined, usedWebVpn: false };
  }

  static parseBitmask(raw: Object | undefined, maxBits: number): Array<number> {
    const mask: number = typeof raw === 'number' ? raw : Number(raw ?? 0);
    if (isNaN(mask) || mask <= 0) {
      return [];
    }
    const out: Array<number> = [];
    for (let i = 0; i < maxBits; i++) {
      if ((mask & (1 << i)) !== 0) {
        out.push(i + 1);
      }
    }
    return out;
  }

  static parseWeeksText(text: string): Array<number> {
    const norm: string = text.replace(/，/g, ',').replace(/、/g, ',').replace(/\s+/g, '');
    if (norm.length === 0) {
      return [];
    }
    const oddOnly: boolean = norm.indexOf('单') >= 0;
    const evenOnly: boolean = norm.indexOf('双') >= 0;
    const set: Set<number> = new Set<number>();
    const rangeRegex: RegExp = /(\d+)-(\d+)/g;
    let rm: RegExpExecArray | null = rangeRegex.exec(norm);
    while (rm !== null) {
      const s: number = Number(rm[1]);
      const e: number = Number(rm[2]);
      for (let w = s; w <= e && w <= 32; w++) {
        if (w > 0 && (!oddOnly || w % 2 === 1) && (!evenOnly || w % 2 === 0)) {
          set.add(w);
        }
      }
      rm = rangeRegex.exec(norm);
    }
    const stripped: string = norm.replace(/\d+-\d+/g, '');
    const singleRegex: RegExp = /\d+/g;
    let sm: RegExpExecArray | null = singleRegex.exec(stripped);
    while (sm !== null) {
      const w: number = Number(sm[0]);
      if (w > 0 && w <= 32 && (!oddOnly || w % 2 === 1) && (!evenOnly || w % 2 === 0)) {
        set.add(w);
      }
      sm = singleRegex.exec(stripped);
    }
    return Array.from(set).sort((a: number, b: number) => a - b);
  }

  static termNameByCode(code: string): string {
    if (code === '3') {
      return '秋';
    }
    if (code === '12') {
      return '冬';
    }
    if (code === '16') {
      return '春';
    }
    if (code === '32') {
      return '夏';
    }
    return code;
  }
}
