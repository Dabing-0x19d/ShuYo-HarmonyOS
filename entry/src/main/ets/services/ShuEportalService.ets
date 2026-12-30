import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { rcp } from '@kit.RemoteCommunicationKit';
import { ShuYoStore } from '../data/ShuYoDemoStore';
import { CampusCardBillItem, CampusSystemMode } from '../model/ShuYoModels';
import { AppPrefsService } from './AppPrefsService';
import { HttpHelper } from './HttpHelper';
import { getShuUserAgent } from './ShuSessionJar';

const PREF_NAME = 'shuyo_auth_session_v1';
const EPORTAL_ORIGIN = 'https://eportal.shu.edu.cn';
const MAX_BILL_CHUNK_DAYS = 90;

export const WECOM_CAMPUS_CARD_SCHEME =
  'wxwork://jump?target=jump_to_third_app&businessid=5629500339709576';

export interface EportalUserProfile {
  userId: string;
  userName: string;
}

export interface EportalSyncResult {
  ok: boolean;
  studentId: string;
  studentName: string;
  accessToken: string;
  cardBalance?: number;
  cardStatus?: string;
  bills?: Array<CampusCardBillItem>;
  message: string;
}

/**
 * 上海大学 eportal 门户会话同步与持久化服务（全接口对齐 ShuYo campus_card_service）：
 * - POST /api/Identity/User/Login
 * - GET  /api/Identity/User/GetUserInfo
 * - GET  /api/Identity/SchoolCard/GetCardPersonInfo
 * - GET  /api/Identity/SchoolCard/GetCardBillInfo（支持任意天数 90 天自动分片拉取）
 */
export class ShuEportalService {
  private static createSession(): rcp.Session {
    return rcp.createSession({
      requestConfiguration: {
        transfer: {
          autoRedirect: false,
          timeout: { connectMs: 10000, transferMs: 12000 }
        }
      }
    });
  }

  private static formatDay(d: Date): string {
    return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
  }

  static async exchangeCodeAndFetch(code: string, expectedUid: string): Promise<EportalSyncResult> {
    const session: rcp.Session = ShuEportalService.createSession();
    try {
      const headers: rcp.RequestHeaders = {
        'accept': 'application/json',
        'user-agent': getShuUserAgent(),
        'content-length': '0'
      };
      const loginReq: rcp.Request = new rcp.Request(
        `${EPORTAL_ORIGIN}/api/Identity/User/Login?code=${encodeURIComponent(code)}`,
        'POST',
        headers,
        ''
      );
      const loginResp: rcp.Response = await session.fetch(loginReq);
      const loginRoot: Record<string, Object> | undefined =
        HttpHelper.parseJsonObject(loginResp.toString() ?? '');
      const data: Record<string, Object> | undefined =
        loginRoot !== undefined && typeof loginRoot['data'] === 'object' && loginRoot['data'] !== null
          ? loginRoot['data'] as Record<string, Object>
          : undefined;
      const accessToken: string = HttpHelper.strField(data, 'access_token');
      const userId: string = HttpHelper.strField(data, 'userid', expectedUid);
      if (accessToken.length === 0) {
        return {
          ok: false,
          studentId: expectedUid,
          studentName: AppPrefsService.str($r('app.string.default_student_name')),
          accessToken: '',
          message: AppPrefsService.str($r('app.string.svc_portal_token_fail'))
        };
      }
      return await ShuEportalService.fetchCardAndProfile(accessToken, userId, 30);
    } catch (_e) {
      return {
        ok: false,
        studentId: expectedUid,
        studentName: AppPrefsService.str($r('app.string.default_student_name')),
        accessToken: '',
        message: AppPrefsService.str($r('app.string.svc_portal_connect_fail'))
      };
    } finally {
      session.close();
    }
  }

  /**
   * 校验门户用户信息（GET /api/Identity/User/GetUserInfo），用于补充姓名/学号。
   */
  static async fetchUserInfo(accessToken: string): Promise<EportalUserProfile | undefined> {
    if (accessToken.length === 0) {
      return undefined;
    }
    const session: rcp.Session = ShuEportalService.createSession();
    try {
      const resp: rcp.Response = await session.fetch(new rcp.Request(
        `${EPORTAL_ORIGIN}/api/Identity/User/GetUserInfo?access_token=${encodeURIComponent(accessToken)}`,
        'GET',
        { 'accept': 'application/json', 'user-agent': getShuUserAgent() }
      ));
      const root: Record<string, Object> | undefined = HttpHelper.parseJsonObject(resp.toString() ?? '');
      const data: Record<string, Object> | undefined =
        root !== undefined && typeof root['data'] === 'object' && root['data'] !== null
          ? root['data'] as Record<string, Object>
          : undefined;
      if (data === undefined) {
        return undefined;
      }
      return {
        userId: HttpHelper.strField(data, 'userId', HttpHelper.strField(data, 'userid')),
        userName: HttpHelper.strField(data, 'userName', HttpHelper.strField(data, 'name'))
      };
    } catch (_e) {
      return undefined;
    } finally {
      session.close();
    }
  }

  /**
   * 按 90 天为上限自动分片拉取消费流水（对齐开源版 90 天接口限制）。
   */
  static async fetchBillsInDays(accessToken: string, totalDays: number = 30): Promise<Array<CampusCardBillItem>> {
    if (accessToken.length === 0) {
      return [];
    }
    const clampedDays: number = Math.max(1, Math.min(365, totalDays));
    const now: Date = new Date();
    const todayStart: number = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime();
    const minStartMs: number = todayStart - (clampedDays - 1) * 24 * 3600 * 1000;
    const session: rcp.Session = ShuEportalService.createSession();
    const headers: rcp.RequestHeaders = { 'accept': 'application/json', 'user-agent': getShuUserAgent() };
    const bills: Array<CampusCardBillItem> = [];
    const seenKeys: Set<string> = new Set<string>();

    try {
      let rangeEndMs: number = todayStart;
      while (rangeEndMs >= minStartMs) {
        const chunkStartMs: number = Math.max(minStartMs, rangeEndMs - (MAX_BILL_CHUNK_DAYS - 1) * 24 * 3600 * 1000);
        const startStr: string = ShuEportalService.formatDay(new Date(chunkStartMs));
        const endStr: string = ShuEportalService.formatDay(new Date(rangeEndMs));
        const billUrl: string =
          `${EPORTAL_ORIGIN}/api/Identity/SchoolCard/GetCardBillInfo` +
          `?access_token=${encodeURIComponent(accessToken)}&StartDate=${startStr}&EndDate=${endStr}`;
        const billResp: rcp.Response = await session.fetch(new rcp.Request(billUrl, 'GET', headers));
        const billRoot: Record<string, Object> | undefined = HttpHelper.parseJsonObject(billResp.toString() ?? '');
        if (billRoot !== undefined && typeof billRoot['data'] === 'object' && billRoot['data'] !== null) {
          const d: Record<string, Object> = billRoot['data'] as Record<string, Object>;
          if (Array.isArray(d['bills'])) {
            const rawBills: Array<Object> = d['bills'] as Array<Object>;
            for (let i = 0; i < rawBills.length; i++) {
              const bObj: Record<string, Object> = rawBills[i] as Record<string, Object>;
              const merchant: string = HttpHelper.strField(bObj, 'billname').trim();
              const payTime: string = HttpHelper.strField(bObj, 'paytime').trim();
              const amt: number = HttpHelper.numField(bObj, 'amount', 0);
              const dedup: string = `${payTime}|${merchant}|${amt}`;
              if (merchant.length > 0 && !seenKeys.has(dedup)) {
                seenKeys.add(dedup);
                let diffDays: number = 0;
                const dm: RegExpMatchArray | null = payTime.match(/(\d{4})[-/](\d{1,2})[-/](\d{1,2})/);
                if (dm !== null) {
                  const parsed: number = new Date(Number(dm[1]), Number(dm[2]) - 1, Number(dm[3])).getTime();
                  diffDays = Math.max(0, Math.round((todayStart - parsed) / (24 * 3600 * 1000)));
                }
                bills.push({
                  id: `live-bill-${bills.length}-${payTime}`,
                  merchant: merchant,
                  payTime: payTime,
                  amount: amt,
                  daysAgo: diffDays
                });
              }
            }
          }
        }
        rangeEndMs = chunkStartMs - 24 * 3600 * 1000;
      }
      return bills;
    } catch (_e) {
      return bills;
    } finally {
      session.close();
    }
  }

  static async fetchCardAndProfile(
    accessToken: string,
    studentId: string,
    billDays: number = 30
  ): Promise<EportalSyncResult> {
    const session: rcp.Session = ShuEportalService.createSession();
    try {
      const headers: rcp.RequestHeaders = {
        'accept': 'application/json',
        'user-agent': getShuUserAgent()
      };
      let studentName: string = AppPrefsService.str($r('app.string.default_student_name'));
      let resolvedId: string = studentId;
      let cardBalance: number | undefined = undefined;
      let cardStatus: string | undefined = undefined;

      const cardReq: rcp.Request = new rcp.Request(
        `${EPORTAL_ORIGIN}/api/Identity/SchoolCard/GetCardPersonInfo?access_token=${encodeURIComponent(accessToken)}`,
        'GET',
        headers
      );
      const cardResp: rcp.Response = await session.fetch(cardReq);
      const cardRoot: Record<string, Object> | undefined =
        HttpHelper.parseJsonObject(cardResp.toString() ?? '');
      if (cardRoot !== undefined && typeof cardRoot['data'] === 'object' && cardRoot['data'] !== null) {
        const d: Record<string, Object> = cardRoot['data'] as Record<string, Object>;
        const sc: Record<string, Object> | undefined =
          typeof d['schoolCard'] === 'object' && d['schoolCard'] !== null
            ? d['schoolCard'] as Record<string, Object>
            : undefined;
        if (sc !== undefined) {
          const pName: string = HttpHelper.strField(sc, 'PersonName').trim();
          if (pName.length > 0) {
            studentName = pName;
          }
          cardBalance = HttpHelper.numField(sc, 'ZhangHYE', 0);
          cardStatus = HttpHelper.strField(sc, 'CardStatus', AppPrefsService.str($r('app.string.status_normal')));
        }
      }

      if (studentName === AppPrefsService.str($r('app.string.default_student_name')) || resolvedId.length === 0) {
        const profile = await ShuEportalService.fetchUserInfo(accessToken);
        if (profile !== undefined) {
          if (profile.userName.length > 0) {
            studentName = profile.userName;
          }
          if (resolvedId.length === 0 && profile.userId.length > 0) {
            resolvedId = profile.userId;
          }
        }
      }

      const bills: Array<CampusCardBillItem> = await ShuEportalService.fetchBillsInDays(accessToken, billDays);
      return {
        ok: true,
        studentId: resolvedId,
        studentName: studentName,
        accessToken: accessToken,
        cardBalance: cardBalance,
        cardStatus: cardStatus,
        bills: bills,
        message: AppPrefsService.fmt($r('app.string.svc_portal_welcome_fmt'), studentName)
      };
    } catch (_e) {
      return {
        ok: true,
        studentId: studentId,
        studentName: AppPrefsService.str($r('app.string.default_student_name')),
        accessToken: accessToken,
        message: AppPrefsService.str($r('app.string.login_success_title'))
      };
    } finally {
      session.close();
    }
  }

  static async saveSession(ctx: common.Context | undefined, store: ShuYoStore): Promise<void> {
    if (ctx === undefined) {
      return;
    }
    try {
      const pref: preferences.Preferences = await preferences.getPreferences(ctx, PREF_NAME);
      await pref.put('logged_in', store.isLoggedIn);
      await pref.put('student_id', store.studentId);
      await pref.put('student_name', store.studentName);
      await pref.put('access_token', store.eportalAccessToken);
      await pref.put('campus_system', store.campusSystem);
      await pref.flush();
    } catch (_e) {
      // ignore
    }
  }

  static async restoreSession(ctx: common.Context | undefined, store: ShuYoStore): Promise<boolean> {
    if (ctx === undefined) {
      return false;
    }
    try {
      const pref: preferences.Preferences = await preferences.getPreferences(ctx, PREF_NAME);
      const loggedIn: boolean = (await pref.get('logged_in', false)) as boolean;
      const uid: string = (await pref.get('student_id', '')) as string;
      const name: string = (await pref.get('student_name', '')) as string;
      const token: string = (await pref.get('access_token', '')) as string;
      const sys: string = (await pref.get('campus_system', CampusSystemMode.UNDERGRADUATE)) as string;
      if (loggedIn && uid.length > 0 && token.length > 0) {
        store.campusSystem = sys === CampusSystemMode.GRADUATE
          ? CampusSystemMode.GRADUATE
          : CampusSystemMode.UNDERGRADUATE;
        store.applyRealLogin(uid, name.length > 0 ? name : AppPrefsService.str($r('app.string.default_student_name')), token);
        const refreshed: EportalSyncResult = await ShuEportalService.fetchCardAndProfile(token, uid, 30);
        if (refreshed.ok) {
          store.applyRealLogin(
            uid,
            refreshed.studentName,
            token,
            refreshed.cardBalance,
            refreshed.cardStatus,
            refreshed.bills
          );
        }
        return true;
      }
    } catch (_e) {
      // ignore
    }
    return false;
  }

  static async clearSavedSession(ctx: common.Context | undefined): Promise<void> {
    if (ctx === undefined) {
      return;
    }
    try {
      const pref: preferences.Preferences = await preferences.getPreferences(ctx, PREF_NAME);
      await pref.clear();
      await pref.flush();
    } catch (_e) {
      // ignore
    }
  }
}
