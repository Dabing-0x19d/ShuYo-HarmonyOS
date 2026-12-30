import { LibraryBookingRecord, LibrarySeatItem } from '../model/ShuYoModels';
import { AppPrefsService } from './AppPrefsService';
import { HttpHelper } from './HttpHelper';
import {
  LibraryActionResult,
  LibraryAreaFetchResult,
  LibrarySeatFetchResult,
  LibraryVenueMeta,
  LiveLibraryAreaRef,
  SHU_LIBRARY_VENUES
} from './LibraryBookingTypes';
import { ShuAuthService } from './ShuAuthService';
import { RcpFetchResult, ShuSessionJar } from './ShuSessionJar';
import { CampusServiceKind, WebVpnGatewayService } from './WebVpnGatewayService';

const THERE_CLIENT_ID = 'eDrd-M0i0WoSWRxk7ShDC1n-fbS7jRvi';
const THERE_REDIRECT_URI = 'https://there.shu.edu.cn/login-oauth2';

/**
 * 上海大学 There 图书馆预约系统客户端（https://there.shu.edu.cn，支持 WebVPN 自动回退）：
 * 覆盖校本部图书馆、24H学习空间、延长智能中心、科学与艺术中心。
 */
export class ThereLibraryClient {
  private static roomCache: Map<string, Record<string, Object>> = new Map<string, Record<string, Object>>();
  private static useWebVpnFlag: boolean = false;
  private static profileId: string = '';
  private static profileName: string = '';
  private static venueSessionIds: Map<string, string> = new Map<string, string>();

  private static extractAuthenticityToken(url: string, useWebVpn: boolean): string {
    const cookieHeader: string = ShuSessionJar.buildCookieHeader(url, useWebVpn);
    if (cookieHeader.length === 0) {
      return '';
    }
    const parts: Array<string> = cookieHeader.split(';');
    for (let i = 0; i < parts.length; i++) {
      const trimmed: string = parts[i].trim();
      if (!trimmed.startsWith('authenticityToken=')) {
        continue;
      }
      const raw: string = trimmed.substring('authenticityToken='.length);
      if (raw.length === 0) {
        return '';
      }
      try {
        const decoded: string = decodeURIComponent(raw);
        if (decoded.length > 0 && decoded.indexOf('\r') < 0 && decoded.indexOf('\n') < 0) {
          return decoded;
        }
      } catch (_e) {
        return '';
      }
    }
    return '';
  }

  private static extractMobileSessionId(html: string): string {
    const match: RegExpMatchArray | null =
      html.match(/\bsessionId\s*[=:]\s*"((?:\\.|[^"\\])*)"/) ??
      html.match(/\bsessionId\s*[=:]\s*'((?:\\.|[^'\\])*)'/) ??
      html.match(/["']sessionId["']\s*:\s*"((?:\\.|[^"\\])*)"/) ??
      html.match(/["']sessionId["']\s*:\s*'((?:\\.|[^'\\])*)'/);
    if (match === null || match[1] === undefined) {
      return '';
    }
    const candidate: string = match[1].trim();
    if (candidate.indexOf('\r') >= 0 || candidate.indexOf('\n') >= 0) {
      return '';
    }
    return candidate;
  }

  private static isWeChatRedirect(res: RcpFetchResult): boolean {
    if (res.statusCode < 300 || res.statusCode >= 400 || res.location.length === 0) {
      return false;
    }
    const host: string = ShuSessionJar.extractHost(res.location);
    return host === 'open.weixin.qq.com' || host === 'https-open-weixin-qq-com-443.webvpn.shu.edu.cn';
  }

  private static async primeVenueSession(
    venue: LibraryVenueMeta,
    useWebVpn: boolean
  ): Promise<void> {
    const origin: string = WebVpnGatewayService.serviceUrl(CampusServiceKind.THERE, '/', useWebVpn).replace(/\/$/, '');
    const mobileUrl: string = `${origin}${venue.mobilePath || '/mobile/libseat'}`;
    let pageRes: RcpFetchResult = await ShuSessionJar.fetch('GET', mobileUrl, {
      accept: 'application/json,text/html,*/*',
      headers: { 'X-Requested-With': 'com.tencent.wework' },
      attachWebVpnToken: useWebVpn
    });
    if (ThereLibraryClient.isWeChatRedirect(pageRes)) {
      pageRes = await ShuSessionJar.fetch('GET', mobileUrl, {
        accept: 'application/json,text/html,*/*',
        attachWebVpnToken: useWebVpn
      });
    }
    if (pageRes.ok && pageRes.body.length > 0) {
      const sid: string = ThereLibraryClient.extractMobileSessionId(pageRes.body);
      ThereLibraryClient.venueSessionIds.set(venue.id, sid);
    }
  }

  private static async establishSession(useWebVpn: boolean): Promise<boolean> {
    if (useWebVpn) {
      const vpn = await WebVpnGatewayService.ensureSession();
      if (!vpn.ok) {
        return false;
      }
    }
    const loginEntry: string = WebVpnGatewayService.serviceUrl(CampusServiceKind.THERE, '/login?from=web', useWebVpn);
    const prep: RcpFetchResult = await ShuSessionJar.fetch('GET', loginEntry, {
      accept: 'application/json,text/html,*/*',
      attachWebVpnToken: useWebVpn
    });
    const stateMatch: RegExpMatchArray | null = prep.location.match(/[?&]state=([^&]+)/);
    const state: string = stateMatch !== null ? decodeURIComponent(stateMatch[1]) : ShuSessionJar.randomHex(16);

    const callbackUrl: string = await ShuAuthService.authorizeOAuthClient(
      THERE_CLIENT_ID,
      THERE_REDIRECT_URI,
      '1',
      state
    );
    if (callbackUrl.length === 0) {
      return false;
    }
    let currentUrl: string = useWebVpn
      ? WebVpnGatewayService.mapDirectUrlToWebVpn(CampusServiceKind.THERE, callbackUrl)
      : callbackUrl;
    const session = ShuSessionJar.createNoRedirectSession(10000, 14000);
    try {
      for (let hop = 0; hop < 8; hop++) {
        const res: RcpFetchResult = await ShuSessionJar.fetchWithSession(session, 'GET', currentUrl, {
          accept: 'application/json,text/html,*/*',
          attachWebVpnToken: useWebVpn
        });
        if (res.statusCode >= 300 && res.statusCode < 400 && res.location.length > 0) {
          let next: string = ShuSessionJar.resolveLocation(currentUrl, res.location);
          if (useWebVpn) {
            next = WebVpnGatewayService.mapDirectUrlToWebVpn(CampusServiceKind.THERE, next);
          }
          currentUrl = next;
          continue;
        }
        break;
      }
      await ShuSessionJar.saveToPrefs();
      return true;
    } finally {
      session.close();
    }
  }

  private static async sendApi(
    method: 'GET' | 'POST' | 'PUT' | 'DELETE',
    path: string,
    useWebVpn: boolean,
    venue: LibraryVenueMeta,
    jsonBody?: string,
    allowRelogin: boolean = true
  ): Promise<RcpFetchResult> {
    const url: string = WebVpnGatewayService.serviceUrl(CampusServiceKind.THERE, path, useWebVpn);
    const origin: string = WebVpnGatewayService.serviceUrl(CampusServiceKind.THERE, '/', useWebVpn).replace(/\/$/, '');
    const referer: string = `${origin}${venue.mobilePath || '/mobile/libseat'}`;
    const buildHeaders = (): Record<string, string> => {
      const headers: Record<string, string> = {
        'x-room-type': venue.roomType,
        'x-hys-platform': 'UNDEFINE',
        'x-lang': 'zh',
        'X-Requested-With': 'com.tencent.wework'
      };
      const sessionId: string = ThereLibraryClient.venueSessionIds.get(venue.id) ?? '';
      if (sessionId.length > 0) {
        headers['x-hys-session'] = sessionId;
      }
      if (method !== 'GET' && path.startsWith('/api/')) {
        const csrfToken: string = ThereLibraryClient.extractAuthenticityToken(url, useWebVpn);
        if (csrfToken.length > 0) {
          headers['x-authenticity-token'] = csrfToken;
        }
      }
      return headers;
    };
    let res: RcpFetchResult = await ShuSessionJar.fetch(method, url, {
      accept: 'application/json,text/html,*/*',
      referer: referer,
      origin: method !== 'GET' ? origin : undefined,
      contentType: 'application/json',
      body: jsonBody,
      headers: buildHeaders(),
      attachWebVpnToken: useWebVpn
    });
    if ((res.statusCode === 401 || res.statusCode === 302) && allowRelogin) {
      const ok: boolean = await ThereLibraryClient.establishSession(useWebVpn);
      if (ok) {
        await ThereLibraryClient.primeVenueSession(venue, useWebVpn);
        res = await ShuSessionJar.fetch(method, url, {
          accept: 'application/json,text/html,*/*',
          referer: referer,
          origin: method !== 'GET' ? origin : undefined,
          contentType: 'application/json',
          body: jsonBody,
          headers: buildHeaders(),
          attachWebVpnToken: useWebVpn
        });
      }
    }
    return res;
  }

  static async loadAreasAndBookings(
    venue: LibraryVenueMeta,
    day: string,
    allowWebVpn: boolean
  ): Promise<LibraryAreaFetchResult> {
    const tryTransport = async (useWebVpn: boolean): Promise<LibraryAreaFetchResult | undefined> => {
      const profRes: RcpFetchResult = await ThereLibraryClient.sendApi('GET', '/api/v3/my/profile', useWebVpn, venue);
      const profRoot: Record<string, Object> | undefined = HttpHelper.parseJsonObject(profRes.body);
      const profData: Record<string, Object> | undefined =
        profRoot !== undefined && typeof profRoot['data'] === 'object' && profRoot['data'] !== null
          ? profRoot['data'] as Record<string, Object>
          : undefined;
      if (!profRes.ok || profData === undefined || profData['isAnonymous'] === true) {
        return undefined;
      }
      ThereLibraryClient.useWebVpnFlag = useWebVpn;
      ThereLibraryClient.profileId = HttpHelper.strField(profData, 'id');
      ThereLibraryClient.profileName = HttpHelper.strField(profData, 'name', AppPrefsService.str($r('app.string.default_student_name')));

      const thereBatch: Array<RcpFetchResult> = await Promise.all([
        ThereLibraryClient.sendApi(
          'GET',
          `/api/v3/booking-status/areas?begin=${encodeURIComponent(day)}&end=${encodeURIComponent(day)}`,
          useWebVpn,
          venue,
          undefined,
          false
        ),
        ThereLibraryClient.sendApi('GET', '/api/v3/my/bookings/recent', useWebVpn, venue, undefined, false),
        ThereLibraryClient.sendApi(
          'GET',
          `/api/v3/booking-status/overview?day=${encodeURIComponent(day)}`,
          useWebVpn,
          venue,
          undefined,
          false
        )
      ]);
      const areasRes: RcpFetchResult = thereBatch[0];
      const recentRes: RcpFetchResult = thereBatch[1];

      const areas: Array<LiveLibraryAreaRef> = [];
      const aRoot: Record<string, Object> | undefined = HttpHelper.parseJsonObject(areasRes.body);
      if (aRoot !== undefined && Array.isArray(aRoot['data'])) {
        const list: Array<Object> = aRoot['data'] as Array<Object>;
        for (let i = 0; i < list.length; i++) {
          const obj: Record<string, Object> = list[i] as Record<string, Object>;
          const id: string = HttpHelper.strField(obj, 'id');
          const name: string = HttpHelper.strField(obj, 'name').trim();
          if (id.length > 0 && name.length > 0) {
            areas.push({ areaId: id, name: name, venueId: venue.id, isChaoxing: false });
          }
        }
      }

      const bookings: Array<LibraryBookingRecord> = [];
      const rRoot: Record<string, Object> | undefined = HttpHelper.parseJsonObject(recentRes.body);
      if (rRoot !== undefined && Array.isArray(rRoot['data'])) {
        const list: Array<Object> = rRoot['data'] as Array<Object>;
        for (let i = 0; i < list.length && i < 20; i++) {
          const b: Record<string, Object> = list[i] as Record<string, Object>;
          const bid: string = HttpHelper.strField(b, 'id');
          const roomObj: Record<string, Object> | undefined =
            typeof b['room'] === 'object' && b['room'] !== null ? b['room'] as Record<string, Object> : undefined;
          const areaObj: Record<string, Object> | undefined =
            typeof b['area'] === 'object' && b['area'] !== null ? b['area'] as Record<string, Object> : undefined;
          const statusRaw: string = HttpHelper.strField(b, 'status', 'booked');
          const statusLabel: string = statusRaw.indexOf('cancel') >= 0
            ? AppPrefsService.str($r('app.string.lib_status_cancelled'))
            : (statusRaw.indexOf('finish') >= 0 || statusRaw.indexOf('close') >= 0
              ? AppPrefsService.str($r('app.string.lib_status_checked_out'))
              : AppPrefsService.str($r('app.string.lib_status_booked')));
          const abilities: Array<string> = Array.isArray(b['abilities'])
            ? (b['abilities']) as Array<string>
            : [];
          bookings.push({
            id: bid,
            venueName: venue.label,
            areaName: HttpHelper.strField(areaObj, 'name', HttpHelper.strField(b, 'areaName', venue.label)),
            seatNo: HttpHelper.strField(roomObj, 'name', HttpHelper.strField(b, 'roomName', AppPrefsService.str($r('app.string.svc_there_seat_default')))),
            day: HttpHelper.strField(b, 'startDate', day),
            timeRange: `${HttpHelper.strField(b, 'startTime')} - ${HttpHelper.strField(b, 'endTime')}`.trim(),
            status: statusLabel,
            backend: 'there',
            canCancel: abilities.indexOf('cancel') >= 0 || statusLabel === AppPrefsService.str($r('app.string.lib_status_booked')),
            canFinish: abilities.indexOf('close') >= 0
          });
        }
      }
      return {
        ok: true,
        message: AppPrefsService.fmt(
          $r('app.string.svc_there_connected_fmt'),
          venue.label,
          useWebVpn ? AppPrefsService.str($r('app.string.svc_acad_webvpn_suffix')) : ''
        ),
        areas: areas,
        bookings: bookings
      };
    };

    const direct: LibraryAreaFetchResult | undefined = await tryTransport(false);
    if (direct !== undefined) {
      return direct;
    }
    if (allowWebVpn) {
      const vpn = await WebVpnGatewayService.ensureSession();
      if (vpn.ok) {
        const proxied: LibraryAreaFetchResult | undefined = await tryTransport(true);
        if (proxied !== undefined) {
          return proxied;
        }
      }
    }
    return { ok: false, message: AppPrefsService.fmt($r('app.string.svc_there_offline_fmt'), venue.label), areas: [], bookings: [] };
  }

  static async loadAreaSeats(
    venue: LibraryVenueMeta,
    areaId: string,
    day: string,
    start: string,
    end: string,
    allowWebVpn: boolean
  ): Promise<LibrarySeatFetchResult> {
    const useWebVpn: boolean = ThereLibraryClient.useWebVpnFlag && allowWebVpn;
    const beginParam: string = `${day} ${start}`;
    const endParam: string = `${day} ${end}`;
    const res: RcpFetchResult = await ThereLibraryClient.sendApi(
      'GET',
      `/api/v3/booking-status/areas/${encodeURIComponent(areaId)}?begin=${encodeURIComponent(beginParam)}&end=${encodeURIComponent(endParam)}`,
      useWebVpn,
      venue
    );
    const root: Record<string, Object> | undefined = HttpHelper.parseJsonObject(res.body);
    const data: Record<string, Object> | undefined =
      root !== undefined && typeof root['data'] === 'object' && root['data'] !== null
        ? root['data'] as Record<string, Object>
        : undefined;
    if (!res.ok || data === undefined || !Array.isArray(data['rooms'])) {
      return { ok: false, message: AppPrefsService.str($r('app.string.svc_there_seats_fail')), seats: [] };
    }
    const rooms: Array<Object> = data['rooms'] as Array<Object>;
    const seats: Array<LibrarySeatItem> = [];
    for (let i = 0; i < rooms.length; i++) {
      const r: Record<string, Object> = rooms[i] as Record<string, Object>;
      const rid: string = HttpHelper.strField(r, 'id');
      const rName: string = HttpHelper.strField(r, 'name', String(i + 1));
      if (rid.length === 0) {
        continue;
      }
      ThereLibraryClient.roomCache.set(rid, r);
      let status: string = 'free';
      if (r['isBooked'] === true) {
        status = 'booked';
      } else if (r['disabled'] === true) {
        status = 'disabled';
      } else if (r['isBusy'] === true) {
        status = 'busy';
      }
      seats.push({ seatId: rid, seatNo: rName, status: status });
    }
    return { ok: true, message: AppPrefsService.fmt($r('app.string.svc_there_seats_cnt_fmt'), seats.length), seats: seats };
  }

  static async submitBooking(
    venue: LibraryVenueMeta,
    areaId: string,
    roomId: string,
    day: string,
    start: string,
    end: string,
    allowWebVpn: boolean
  ): Promise<LibraryActionResult> {
    const useWebVpn: boolean = ThereLibraryClient.useWebVpnFlag && allowWebVpn;
    await ThereLibraryClient.loadAreaSeats(venue, areaId, day, start, end, allowWebVpn);
    const roomObj: Record<string, Object> | undefined = ThereLibraryClient.roomCache.get(roomId);
    if (roomObj === undefined) {
      return { ok: false, message: AppPrefsService.str($r('app.string.svc_there_seat_expired')) };
    }
    const timeSlot: Record<string, string> = {
      'startDate': day,
      'startTime': start,
      'endDate': day,
      'endTime': end
    };
    const timesArr: Array<Record<string, string>> = [timeSlot];
    const roomsArr: Array<Record<string, Object>> = [roomObj];
    const membersArr: Array<string> = ThereLibraryClient.profileId.length > 0 ? [ThereLibraryClient.profileId] : [];
    const bodyObj: Record<string, Object> = {
      'rooms': roomsArr,
      'times': timesArr,
      'subject': ThereLibraryClient.profileName || AppPrefsService.str($r('app.string.nav_library_booking')),
      'meetingMembers': membersArr
    };
    const payload: string = JSON.stringify(bodyObj);
    const res: RcpFetchResult = await ThereLibraryClient.sendApi('POST', '/api/v3/bookings', useWebVpn, venue, payload);
    const root: Record<string, Object> | undefined = HttpHelper.parseJsonObject(res.body);
    if (res.ok && root !== undefined && Array.isArray(root['data']) && (root['data'] as Array<Object>).length > 0) {
      const first: Record<string, Object> = (root['data'] as Array<Object>)[0] as Record<string, Object>;
      return { ok: true, message: AppPrefsService.str($r('app.string.svc_there_book_ok')), bookingId: HttpHelper.strField(first, 'id') };
    }
    return { ok: false, message: HttpHelper.strField(root, 'message', HttpHelper.strField(root, 'error', AppPrefsService.str($r('app.string.svc_there_book_fail')))) };
  }

  static async cancelBooking(bookingId: string, allowWebVpn: boolean): Promise<LibraryActionResult> {
    const useWebVpn: boolean = ThereLibraryClient.useWebVpnFlag && allowWebVpn;
    const venue: LibraryVenueMeta = SHU_LIBRARY_VENUES[0];
    await ThereLibraryClient.sendApi('GET', `/api/v3/bookings/${encodeURIComponent(bookingId)}`, useWebVpn, venue);
    const res: RcpFetchResult = await ThereLibraryClient.sendApi(
      'DELETE',
      `/api/v3/bookings/${encodeURIComponent(bookingId)}/cancel`,
      useWebVpn,
      venue
    );
    return { ok: res.ok, message: res.ok ? AppPrefsService.str($r('app.string.svc_there_cancel_ok')) : AppPrefsService.str($r('app.string.svc_there_cancel_fail')) };
  }

  static async finishBooking(bookingId: string, allowWebVpn: boolean): Promise<LibraryActionResult> {
    const useWebVpn: boolean = ThereLibraryClient.useWebVpnFlag && allowWebVpn;
    const venue: LibraryVenueMeta = SHU_LIBRARY_VENUES[0];
    await ThereLibraryClient.sendApi('GET', `/api/v3/bookings/${encodeURIComponent(bookingId)}`, useWebVpn, venue);
    const res: RcpFetchResult = await ThereLibraryClient.sendApi(
      'PUT',
      `/api/v3/bookings/${encodeURIComponent(bookingId)}/finish`,
      useWebVpn,
      venue
    );
    return { ok: res.ok, message: res.ok ? AppPrefsService.str($r('app.string.svc_there_finish_ok')) : AppPrefsService.str($r('app.string.svc_there_finish_fail')) };
  }
}
