import { util } from '@kit.ArkTS';
import { rcp } from '@kit.RemoteCommunicationKit';
import { AppPrefsService } from './AppPrefsService';
import { HttpHelper } from './HttpHelper';
import { ShuLoginOutcome } from './ShuAuthService';
import { EportalSyncResult, ShuEportalService } from './ShuEportalService';
import { getShuUserAgent, ShuSessionJar } from './ShuSessionJar';

const WECOM_APP_ID = 'wxa8dea949443de641';
const WECOM_AGENT_ID = '1000059';
const WECOM_REDIRECT_URI = 'https://newsso.shu.edu.cn/oauth/wecom/qrcode';
const WECOM_QR_CONNECT = 'https://open.work.weixin.qq.com/wwopen/sso/qrConnect';
const WECOM_CONFIRM_BASE = 'https://open.work.weixin.qq.com/wwopen/sso/confirm2';
const WECOM_LONG_POLL = 'https://open.work.weixin.qq.com/wwopen/sso/l/qrConnect';
const WECOM_ORIGIN = 'https://open.work.weixin.qq.com';
const NEWSSO_ORIGIN = 'https://newsso.shu.edu.cn';
const EPORTAL_AUTH_URL =
  'https://newsso.shu.edu.cn/oauth/authorize?response_type=code' +
  '&client_id=WUHWfrntnWYHZfzQ5QvXUCVy' +
  '&redirect_uri=https%3A%2F%2Feportal.shu.edu.cn%2Flogin&scope=1';

export interface WeComQrSessionInfo {
  key: string;
  state: string;
  confirmUrl: string;
  wxWorkSchemeUrl: string;
}

export interface WeComPollResult {
  status: 'waiting' | 'scanned' | 'succeeded' | 'expired';
  authCode: string;
}

/**
 * 上海大学企业微信扫码登录原生服务（两阶段协议）：
 * 1. 拉取企微 qrConnect 会话 key，生成 confirm2 二维码链接与 wxwork:// 一键拉起链接
 * 2. 长轮询企微扫码状态（waiting -> scanned -> succeeded）
 * 3. 用 auth_code 换取 newsso SHU_OAUTH2 会话，再换取 eportal access_token 与真实校园卡数据
 */
export class WeComQrAuthService {
  private static createSession(transferMs: number = 12000): rcp.Session {
    return rcp.createSession({
      requestConfiguration: {
        transfer: {
          autoRedirect: false,
          timeout: { connectMs: 10000, transferMs: transferMs }
        }
      }
    });
  }

  private static encodeRedeemState(): string {
    const rawJson: string = JSON.stringify({
      responseType: 'code',
      clientId: 'Km5t225E8KECKQ6ZDm5K2P6aS2459Cua',
      clientName: '本科生教务系统',
      scope: 'jw',
      redirectUri: 'https://jwxt.shu.edu.cn/sso/shulogin',
      state: ''
    });
    const encoder: util.TextEncoder = util.TextEncoder.create('utf-8');
    const bytes: Uint8Array = encoder.encodeInto(rawJson);
    const b64: string = new util.Base64Helper().encodeToStringSync(bytes);
    return b64.replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/g, '');
  }

  static async startQrSession(): Promise<WeComQrSessionInfo | undefined> {
    const state: string = WeComQrAuthService.encodeRedeemState();
    const url: string =
      `${WECOM_QR_CONNECT}?appid=${WECOM_APP_ID}&agentid=${WECOM_AGENT_ID}` +
      `&redirect_uri=${encodeURIComponent(WECOM_REDIRECT_URI)}` +
      `&state=${encodeURIComponent(state)}&lang=zh&version=1.2.7&login_type=jssdk`;
    const session: rcp.Session = WeComQrAuthService.createSession(10000);
    try {
      const headers: rcp.RequestHeaders = {
        'accept': 'text/html,application/xhtml+xml,*/*;q=0.8',
        'user-agent': getShuUserAgent(),
        'referer': WECOM_QR_CONNECT,
        'origin': WECOM_ORIGIN
      };
      const resp: rcp.Response = await session.fetch(new rcp.Request(url, 'GET', headers));
      const body: string = resp.toString() ?? '';
      const match: RegExpMatchArray | null = body.match(/qrImg\?key=([0-9a-fA-F]+)/);
      if (match === null || match[1].length === 0) {
        return undefined;
      }
      const key: string = match[1];
      const confirmUrl: string = `${WECOM_CONFIRM_BASE}?k=${key}&notretry=yes`;
      return {
        key: key,
        state: state,
        confirmUrl: confirmUrl,
        wxWorkSchemeUrl: `wxwork://sso/jump?url=${encodeURIComponent(confirmUrl)}`
      };
    } catch (_err) {
      return undefined;
    } finally {
      session.close();
    }
  }

  static async pollOnce(key: string): Promise<WeComPollResult> {
    const url: string =
      `${WECOM_LONG_POLL}?callback=jsonpCallback&key=${encodeURIComponent(key)}` +
      `&redirect_uri=${encodeURIComponent(WECOM_REDIRECT_URI)}` +
      `&appid=${WECOM_APP_ID}&_=${Date.now()}`;
    const session: rcp.Session = WeComQrAuthService.createSession(45000);
    try {
      const headers: rcp.RequestHeaders = {
        'accept': 'text/javascript, application/javascript, application/ecmascript, */*; q=0.01',
        'user-agent': getShuUserAgent(),
        'referer': WECOM_QR_CONNECT,
        'origin': WECOM_ORIGIN,
        'x-requested-with': 'XMLHttpRequest'
      };
      const resp: rcp.Response = await session.fetch(new rcp.Request(url, 'GET', headers));
      const body: string = resp.toString() ?? '';
      const match: RegExpMatchArray | null = body.match(/jsonpCallback\((\{.*?\})\)/);
      if (match === null) {
        return { status: 'waiting', authCode: '' };
      }
      const json: Record<string, Object> | undefined = HttpHelper.parseJsonObject(match[1]);
      const st: string = HttpHelper.strField(json, 'status');
      const code: string = HttpHelper.strField(json, 'auth_code');
      if (st === 'QRCODE_SCAN_SUCC' && code.length > 0) {
        return { status: 'succeeded', authCode: code };
      }
      if (st === 'QRCODE_SCAN_ING' || st === 'QRCODE_SCAN_SUCC') {
        return { status: 'scanned', authCode: '' };
      }
      if (st === 'QRCODE_SCAN_ERR' || st === 'QRCODE_SCAN_OVERDUE' || st === 'QRCODE_SCAN_CANCEL') {
        return { status: 'expired', authCode: '' };
      }
      return { status: 'waiting', authCode: '' };
    } catch (_e) {
      return { status: 'waiting', authCode: '' };
    } finally {
      session.close();
    }
  }

  static async redeemToEportal(authCode: string, state: string): Promise<ShuLoginOutcome> {
    const session: rcp.Session = WeComQrAuthService.createSession(12000);
    const cookies: Map<string, string> = new Map<string, string>();
    const capture = (resp: rcp.Response): void => {
      if (resp.cookies !== undefined) {
        for (let i = 0; i < resp.cookies.length; i++) {
          const c: rcp.ResponseCookie = resp.cookies[i];
          if (c.name !== undefined && c.name.length > 0 && c.value !== undefined) {
            cookies.set(c.name, c.value);
          }
        }
      }
      const raw: string | Array<string> | undefined = resp.headers['set-cookie'];
      const lines: Array<string> = typeof raw === 'string' ? [raw] : (Array.isArray(raw) ? raw : []);
      for (let i = 0; i < lines.length; i++) {
        const part: string = lines[i].split(';')[0]?.trim() ?? '';
        const eq: number = part.indexOf('=');
        if (eq > 0) {
          cookies.set(part.substring(0, eq).trim(), part.substring(eq + 1).trim());
        }
      }
    };
    const cookieHeader = (): string => {
      const pairs: Array<string> = [];
      cookies.forEach((v: string, k: string) => {
        if (k.length > 0 && v.length > 0) {
          pairs.push(`${k}=${v}`);
        }
      });
      return pairs.join('; ');
    };

    try {
      // 阶段一：用企微 auth_code 换取 newsso SHU_OAUTH2 会话
      const redeemUrl: string =
        `${NEWSSO_ORIGIN}/oauth/wecom/qrcode?code=${encodeURIComponent(authCode)}` +
        `&state=${encodeURIComponent(state)}&appid=${WECOM_APP_ID}`;
      const r1: rcp.Response = await session.fetch(new rcp.Request(redeemUrl, 'GET', {
        'accept': 'text/html,application/xhtml+xml,*/*;q=0.8',
        'user-agent': getShuUserAgent(),
        'referer': NEWSSO_ORIGIN,
        'origin': NEWSSO_ORIGIN
      }));
      capture(r1);
      const loc1: string = r1.headers.location ?? '';
      if (r1.statusCode < 300 || r1.statusCode >= 400 || loc1.indexOf('wecomAuthFailed') >= 0) {
        return { status: 'error', message: AppPrefsService.str($r('app.string.svc_wecom_auth_fail')) };
      }

      // 将 SHU_OAUTH2 等 SSO Cookie 持久化写入全局 ShuSessionJar，供教务/图书馆/OTP/WebVPN 复用
      cookies.forEach((v: string, k: string) => {
        if (k.length > 0 && v.length > 0) {
          ShuSessionJar.setCookie('newsso.shu.edu.cn', k, v, '/');
        }
      });
      await ShuSessionJar.saveToPrefs();

      // 阶段二：用 SSO 会话换取 eportal 门户授权码
      const ck: string = cookieHeader();
      const authHeaders: rcp.RequestHeaders = {
        'accept': 'text/html,application/xhtml+xml,*/*;q=0.8',
        'user-agent': getShuUserAgent(),
        'referer': NEWSSO_ORIGIN,
        'origin': NEWSSO_ORIGIN
      };
      if (ck.length > 0) {
        authHeaders['cookie'] = ck;
      }
      const r2: rcp.Response = await session.fetch(new rcp.Request(EPORTAL_AUTH_URL, 'GET', authHeaders));
      const loc2: string = r2.headers.location ?? '';
      const codeMatch: RegExpMatchArray | null = loc2.match(/[?&]code=([^&]+)/);
      const eportalCode: string = codeMatch !== null ? decodeURIComponent(codeMatch[1]) : '';
      if (eportalCode.length === 0) {
        return { status: 'error', message: AppPrefsService.str($r('app.string.svc_wecom_no_code')) };
      }

      const synced: EportalSyncResult = await ShuEportalService.exchangeCodeAndFetch(eportalCode, '');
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
    } catch (_err) {
      return { status: 'error', message: AppPrefsService.str($r('app.string.svc_wecom_timeout')) };
    } finally {
      session.close();
    }
  }
}
