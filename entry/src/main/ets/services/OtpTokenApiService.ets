import { rcp } from '@kit.RemoteCommunicationKit';
import { AppPrefsService } from './AppPrefsService';
import { ShuAuthService } from './ShuAuthService';
import { RcpFetchResult, ShuSessionJar } from './ShuSessionJar';
import { CampusServiceKind, WebVpnGatewayService } from './WebVpnGatewayService';

const OTP_CLIENT_ID = '05Q1L8woQK5350aK1U5o5GKh411ar3h1';
// 双斜杠为学校 OAuth 服务端注册值，不可擅自折叠
const OTP_REDIRECT_URI = 'https://otp.shu.edu.cn//Callback.aspx';
const OTP_SCOPE = 'read write';
const OTP_LANDING_PATH = '/Default.aspx';

export interface LiveOtpTokenResult {
  ok: boolean;
  code: string;
  account: string;
  remainingSec: number;
  periodSec: number;
  usedWebVpn: boolean;
  message: string;
}

/**
 * 上海大学统一身份动态口令真实接口（https://otp.shu.edu.cn/，支持直连与 WebVPN 智能路由）：
 * - 若已持有 WebVPN 会话或此前直连超时，优先直走 WebVPN（省去 12s 防火墙黑洞超时）
 * - 复用同一 rcp.Session（TCP/TLS Keep-Alive）与 ASP.NET_SessionId，二次刷新仅需 1 次请求
 * - 合并并发请求，避免重复握手
 */
export class OtpTokenApiService {
  private static preferWebVpn: boolean = false;
  private static inFlight: Promise<LiveOtpTokenResult> | undefined = undefined;

  static resetTransportPreference(): void {
    OtpTokenApiService.preferWebVpn = false;
  }

  static fetchLiveToken(allowWebVpn: boolean): Promise<LiveOtpTokenResult> {
    if (OtpTokenApiService.inFlight !== undefined) {
      return OtpTokenApiService.inFlight;
    }
    const task: Promise<LiveOtpTokenResult> = OtpTokenApiService.runFetchLiveToken(allowWebVpn)
      .finally(() => {
        OtpTokenApiService.inFlight = undefined;
      });
    OtpTokenApiService.inFlight = task;
    return task;
  }

  private static async runFetchLiveToken(allowWebVpn: boolean): Promise<LiveOtpTokenResult> {
    if (!ShuSessionJar.hasSsoSession()) {
      return {
        ok: false,
        code: '',
        account: '',
        remainingSec: 30,
        periodSec: 30,
        usedWebVpn: false,
        message: AppPrefsService.str($r('app.string.svc_otp_login_required'))
      };
    }

    const hasVpnToken: boolean = ShuSessionJar.getWebVpnToken().length > 0;
    const startWithVpn: boolean = WebVpnGatewayService.shouldStartWithWebVpn(allowWebVpn) ||
      (allowWebVpn && OtpTokenApiService.preferWebVpn);

    if (startWithVpn) {
      // 1. 已有 WebVPN Token 直接尝试，跳过冗余的 user/info 预检
      if (hasVpnToken) {
        const fastVpn: LiveOtpTokenResult | undefined = await OtpTokenApiService.fetchOnTransport(true);
        if (fastVpn !== undefined && fastVpn.ok) {
          OtpTokenApiService.preferWebVpn = true;
          return fastVpn;
        }
      }
      // 2. Token 失效或尚未握手时补一次 WebVPN 会话建立
      const vpn = await WebVpnGatewayService.ensureSession(true);
      if (vpn.ok) {
        const vpnRes: LiveOtpTokenResult | undefined = await OtpTokenApiService.fetchOnTransport(true);
        if (vpnRes !== undefined && vpnRes.ok) {
          OtpTokenApiService.preferWebVpn = true;
          return vpnRes;
        }
      }
      // 3. 回退尝试校内直连（短超时）
      const fallbackDirect: LiveOtpTokenResult | undefined = await OtpTokenApiService.fetchOnTransport(false);
      if (fallbackDirect !== undefined && fallbackDirect.ok) {
        OtpTokenApiService.preferWebVpn = false;
        WebVpnGatewayService.markDirectSucceeded();
        return fallbackDirect;
      }
    } else {
      // 优先校内直连（2.2s 快速失败，避免校外 TLS 后黑洞干等 12s）
      const directRes: LiveOtpTokenResult | undefined = await OtpTokenApiService.fetchOnTransport(false);
      if (directRes !== undefined && directRes.ok) {
        OtpTokenApiService.preferWebVpn = false;
        WebVpnGatewayService.markDirectSucceeded();
        return directRes;
      }
      if (allowWebVpn) {
        OtpTokenApiService.preferWebVpn = true;
        WebVpnGatewayService.markDirectFailed();
        const vpn = await WebVpnGatewayService.ensureSession();
        if (vpn.ok) {
          const vpnRes: LiveOtpTokenResult | undefined = await OtpTokenApiService.fetchOnTransport(true);
          if (vpnRes !== undefined && vpnRes.ok) {
            return vpnRes;
          }
        }
      }
    }

    return {
      ok: false,
      code: '',
      account: '',
      remainingSec: 30,
      periodSec: 30,
      usedWebVpn: false,
      message: AppPrefsService.str($r('app.string.svc_otp_read_fail'))
    };
  }

  private static async fetchOnTransport(useWebVpn: boolean): Promise<LiveOtpTokenResult | undefined> {
    const connectMs: number = useWebVpn ? 6000 : 1800;
    const transferMs: number = useWebVpn ? 8000 : 2200;
    const session = ShuSessionJar.createNoRedirectSession(connectMs, transferMs);
    try {
      // 复用单一 Keep-Alive 会话直接探测 Default.aspx（若已有 ASP.NET_SessionId，一次请求直接出码）
      const landingUrl: string = WebVpnGatewayService.serviceUrl(CampusServiceKind.OTP, OTP_LANDING_PATH, useWebVpn);
      const probe: RcpFetchResult = await ShuSessionJar.fetchWithSession(session, 'GET', landingUrl, {
        accept: 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
        headers: { 'accept-language': 'zh-CN,zh;q=0.9' },
        attachWebVpnToken: useWebVpn
      });

      // 网络不可达或 WebVPN 门户拦截（token 过期）立刻中止，不浪费后续请求
      if (probe.statusCode === 0) {
        return undefined;
      }
      if (useWebVpn && WebVpnGatewayService.isPortalRedirect(landingUrl, probe.location)) {
        return undefined;
      }

      const directParsed: LiveOtpTokenResult | undefined = OtpTokenApiService.parseOtpHtml(
        probe.body,
        probe.refreshHeader,
        useWebVpn
      );
      if (directParsed !== undefined) {
        return directParsed;
      }

      // 提取预热跳转中的 state
      let state: string = OtpTokenApiService.extractState(probe.location, probe.body);
      if (state.length === 0 && probe.location.length > 0) {
        const nextUrl: string = useWebVpn
          ? WebVpnGatewayService.mapDirectUrlToWebVpn(
            CampusServiceKind.OTP,
            ShuSessionJar.resolveLocation(landingUrl, probe.location)
          )
          : ShuSessionJar.resolveLocation(landingUrl, probe.location);
        const step2: RcpFetchResult = await ShuSessionJar.fetchWithSession(session, 'GET', nextUrl, {
          accept: 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
          headers: { 'accept-language': 'zh-CN,zh;q=0.9' },
          referer: ShuSessionJar.extractHost(nextUrl) === 'newsso.shu.edu.cn' ? 'https://newsso.shu.edu.cn' : undefined,
          origin: ShuSessionJar.extractHost(nextUrl) === 'newsso.shu.edu.cn' ? 'https://newsso.shu.edu.cn' : undefined,
          attachWebVpnToken: useWebVpn
        });
        if (step2.statusCode === 0) {
          return undefined;
        }
        const parsed2: LiveOtpTokenResult | undefined = OtpTokenApiService.parseOtpHtml(
          step2.body,
          step2.refreshHeader,
          useWebVpn
        );
        if (parsed2 !== undefined) {
          return parsed2;
        }
        state = OtpTokenApiService.extractState(step2.location, step2.body);
      }

      // 用 SHU_OAUTH2 静默换取 Callback.aspx?code=...
      const callbackUrl: string = await ShuAuthService.authorizeOAuthClient(
        OTP_CLIENT_ID,
        OTP_REDIRECT_URI,
        OTP_SCOPE,
        state
      );
      if (callbackUrl.length === 0) {
        return undefined;
      }

      const startUrl: string = useWebVpn
        ? WebVpnGatewayService.mapDirectUrlToWebVpn(CampusServiceKind.OTP, callbackUrl)
        : callbackUrl;
      let landed: RcpFetchResult = await OtpTokenApiService.followOtpRedirects(session, startUrl, useWebVpn);
      let token: LiveOtpTokenResult | undefined = OtpTokenApiService.parseOtpHtml(
        landed.body,
        landed.refreshHeader,
        useWebVpn
      );
      if (token !== undefined) {
        await ShuSessionJar.saveToPrefs();
        return token;
      }

      // 若未直接落在 Default.aspx，再显式请求一次落地页
      landed = await OtpTokenApiService.followOtpRedirects(session, landingUrl, useWebVpn);
      token = OtpTokenApiService.parseOtpHtml(landed.body, landed.refreshHeader, useWebVpn);
      if (token !== undefined) {
        await ShuSessionJar.saveToPrefs();
        return token;
      }
      return undefined;
    } catch (_err) {
      return undefined;
    } finally {
      session.close();
    }
  }

  private static async followOtpRedirects(
    session: rcp.Session,
    startUrl: string,
    useWebVpn: boolean
  ): Promise<RcpFetchResult> {
    let currentUrl: string = startUrl;
    let lastRes: RcpFetchResult = {
      ok: false,
      statusCode: 0,
      body: '',
      location: '',
      refreshHeader: '',
      etag: '',
      finalUrl: startUrl
    };
    for (let hop = 0; hop < 6; hop++) {
      const isSsoHost: boolean = ShuSessionJar.extractHost(currentUrl) === 'newsso.shu.edu.cn';
      lastRes = await ShuSessionJar.fetchWithSession(session, 'GET', currentUrl, {
        accept: 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
        headers: { 'accept-language': 'zh-CN,zh;q=0.9' },
        referer: isSsoHost ? 'https://newsso.shu.edu.cn' : undefined,
        origin: isSsoHost ? 'https://newsso.shu.edu.cn' : undefined,
        attachWebVpnToken: useWebVpn
      });
      if (lastRes.statusCode === 0) {
        break;
      }
      if (lastRes.statusCode >= 300 && lastRes.statusCode < 400 && lastRes.location.length > 0) {
        let next: string = ShuSessionJar.resolveLocation(currentUrl, lastRes.location);
        if (useWebVpn) {
          if (WebVpnGatewayService.isPortalRedirect(currentUrl, lastRes.location)) {
            break;
          }
          next = WebVpnGatewayService.mapDirectUrlToWebVpn(CampusServiceKind.OTP, next);
        }
        currentUrl = next;
        continue;
      }
      const refreshUrlMatch: RegExpMatchArray | null = lastRes.refreshHeader.match(/url\s*=\s*([^\s;]+)/i);
      if (refreshUrlMatch !== null && refreshUrlMatch[1].length > 0) {
        let next: string = ShuSessionJar.resolveLocation(currentUrl, refreshUrlMatch[1]);
        if (useWebVpn) {
          next = WebVpnGatewayService.mapDirectUrlToWebVpn(CampusServiceKind.OTP, next);
        }
        currentUrl = next;
        continue;
      }
      break;
    }
    return lastRes;
  }

  private static extractState(location: string, body: string): string {
    const locMatch: RegExpMatchArray | null = location.match(/[?&]state=([^&]+)/i);
    if (locMatch !== null && locMatch[1].length > 0) {
      return decodeURIComponent(locMatch[1]);
    }
    const bodyMatch: RegExpMatchArray | null = body.match(/[?&]state=([^&"'\s]+)/i);
    if (bodyMatch !== null && bodyMatch[1].length > 0) {
      return decodeURIComponent(bodyMatch[1]);
    }
    return '';
  }

  private static parseOtpHtml(
    html: string,
    refreshHeader: string,
    useWebVpn: boolean
  ): LiveOtpTokenResult | undefined {
    const codeMatch: RegExpMatchArray | null = html.match(
      /id=["']DataList1_LabelNum_\d+["'][^>]*>\s*(\d{4,8})\s*</i
    );
    if (codeMatch === null || codeMatch[1].length !== 6) {
      return undefined;
    }
    const accMatch: RegExpMatchArray | null = html.match(
      /id=["']DataList1_LabelAccount_\d+["'][^>]*>\s*([^<]*?)\s*</i
    );
    const periodMatch: RegExpMatchArray | null = html.match(/const\s+totalSeconds\s*=\s*(\d+)\s*;/);
    const remMatch: RegExpMatchArray | null = html.match(/let\s+remainingSeconds\s*=\s*(\d+)\s*;/);
    const period: number = periodMatch !== null ? Math.max(10, Number(periodMatch[1])) : 30;
    const headerSec: number = /^\d+$/.test(refreshHeader.trim()) ? Number(refreshHeader.trim()) : -1;
    const scriptSec: number = remMatch !== null ? Number(remMatch[1]) : -1;
    const remaining: number = Math.max(1, Math.min(period, headerSec >= 0 ? headerSec : (scriptSec >= 0 ? scriptSec : period)));
    return {
      ok: true,
      code: codeMatch[1],
      account: accMatch !== null ? accMatch[1].trim() : '',
      remainingSec: remaining,
      periodSec: period,
      usedWebVpn: useWebVpn,
      message: AppPrefsService.fmt(
        $r('app.string.svc_otp_synced_fmt'),
        useWebVpn ? AppPrefsService.str($r('app.string.svc_acad_webvpn_suffix')) : ''
      )
    };
  }
}
