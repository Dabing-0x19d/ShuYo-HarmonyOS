import { LibraryBookingRecord, LibrarySeatItem } from '../model/ShuYoModels';
import { AppPrefsService } from './AppPrefsService';
import { HttpHelper } from './HttpHelper';
import {
  LibraryActionResult,
  LibraryAreaFetchResult,
  LibrarySeatFetchResult,
  LibraryVenueMeta,
  LiveLibraryAreaRef
} from './LibraryBookingTypes';
import { ShuAuthService } from './ShuAuthService';
import { RcpFetchResult, ShuSessionJar } from './ShuSessionJar';

const CX_ORIGIN = 'https://office.chaoxing.com';
const CX_CLIENT_ID = 'mK5y895566T96v8Z52z5M3J85K8Miv38';
const CX_REDIRECT_URI = 'https://zhstsg-jx.5read.com/oauthlogin/loginByCodeSchoolid?schoolid=2434&type=xxt';
const CX_FID_ENC = '00bae7f2bdea485a';

/**
 * 上海大学超星图书馆座位预约客户端（office.chaoxing.com + 5read）：
 * 覆盖钱伟长图书馆、嘉定联合馆、延长文荟馆，支持选座、MD5 签名提交、取消、签到与退座。
 */
export class ChaoxingLibraryClient {
  private static todayDateStr(): string {
    const now: Date = new Date();
    return `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, '0')}-${String(now.getDate()).padStart(2, '0')}`;
  }

  private static indexUrl(): string {
    return `${CX_ORIGIN}/front/third/apps/seat/index?fidEnc=${CX_FID_ENC}`;
  }

  private static async ensureSession(): Promise<boolean> {
    const check: RcpFetchResult = await ShuSessionJar.fetch('GET', ChaoxingLibraryClient.indexUrl(), {
      accept: 'application/json, text/javascript, */*; q=0.01',
      referer: ChaoxingLibraryClient.indexUrl(),
      headers: { 'X-Requested-With': 'XMLHttpRequest' }
    });
    if (check.ok && check.body.indexOf('userLoginInfo') >= 0 && check.body.indexOf('"uid"') >= 0) {
      return true;
    }

    const callbackUrl: string = await ShuAuthService.authorizeOAuthClient(
      CX_CLIENT_ID,
      CX_REDIRECT_URI,
      '',
      ''
    );
    if (callbackUrl.length === 0) {
      return false;
    }
    const session = ShuSessionJar.createNoRedirectSession(12000, 20000);
    try {
      let currentUrl: string = callbackUrl.replace(/^http:\/\//i, 'https://');
      for (let hop = 0; hop < 10; hop++) {
        const isServiceHost: boolean = ShuSessionJar.extractHost(currentUrl) === 'office.chaoxing.com';
        const res: RcpFetchResult = await ShuSessionJar.fetchWithSession(session, 'GET', currentUrl, {
          accept: isServiceHost
            ? 'application/json, text/javascript, */*; q=0.01'
            : 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
          referer: isServiceHost ? ChaoxingLibraryClient.indexUrl() : undefined,
          headers: isServiceHost ? { 'X-Requested-With': 'XMLHttpRequest' } : undefined
        });
        if (res.statusCode >= 300 && res.statusCode < 400 && res.location.length > 0) {
          currentUrl = ShuSessionJar.resolveLocation(currentUrl, res.location)
            .replace(/^http:\/\/([^/]*(?:chaoxing\.com|5read\.com))/i, 'https://$1');
          continue;
        }
        break;
      }
      await ShuSessionJar.saveToPrefs();
      const verify: RcpFetchResult = await ShuSessionJar.fetchWithSession(
        session,
        'GET',
        ChaoxingLibraryClient.indexUrl(),
        {
          accept: 'application/json, text/javascript, */*; q=0.01',
          referer: ChaoxingLibraryClient.indexUrl(),
          headers: { 'X-Requested-With': 'XMLHttpRequest' }
        }
      );
      return verify.ok && verify.body.indexOf('userLoginInfo') >= 0;
    } finally {
      session.close();
    }
  }

  private static async cxApi(
    method: 'GET' | 'POST',
    path: string,
    formBody?: string,
    referer?: string
  ): Promise<Record<string, Object> | undefined> {
    const res: RcpFetchResult = await ShuSessionJar.fetch(method, `${CX_ORIGIN}${path}`, {
      accept: 'application/json, text/javascript, */*; q=0.01',
      referer: referer ?? ChaoxingLibraryClient.indexUrl(),
      origin: formBody !== undefined ? CX_ORIGIN : undefined,
      contentType: formBody !== undefined ? 'application/x-www-form-urlencoded; charset=UTF-8' : undefined,
      body: formBody,
      headers: { 'X-Requested-With': 'XMLHttpRequest' },
      connectMs: 12000,
      transferMs: 25000
    });
    if (!res.ok) {
      return undefined;
    }
    return HttpHelper.parseJsonObject(res.body);
  }

  static async loadAreasAndBookings(venue: LibraryVenueMeta): Promise<LibraryAreaFetchResult> {
    const authed: boolean = await ChaoxingLibraryClient.ensureSession();
    if (!authed) {
      return { ok: false, message: AppPrefsService.fmt($r('app.string.svc_cx_auth_fail_fmt'), venue.label), areas: [], bookings: [] };
    }
    const day: string = ChaoxingLibraryClient.todayDateStr();
    const cxBatch = await Promise.all([
      ChaoxingLibraryClient.cxApi('GET', `/data/apps/seat/index?fidEnc=${CX_FID_ENC}&r=${Date.now()}`),
      ChaoxingLibraryClient.cxApi(
        'GET',
        `/data/apps/seat/room/list?time=&cpage=1&pageSize=100&firstLevelName=&secondLevelName=&thirdLevelName=&day=${encodeURIComponent(day)}&deptIdEnc=${CX_FID_ENC}`
      )
    ]);
    const homeRoot: Record<string, Object> | undefined = cxBatch[0];
    const roomsRoot: Record<string, Object> | undefined = cxBatch[1];

    const areas: Array<LiveLibraryAreaRef> = [];
    const rData: Record<string, Object> | undefined =
      roomsRoot !== undefined && typeof roomsRoot['data'] === 'object' && roomsRoot['data'] !== null
        ? roomsRoot['data'] as Record<string, Object>
        : undefined;
    if (rData !== undefined && Array.isArray(rData['seatRoomList'])) {
      const list: Array<Object> = rData['seatRoomList'] as Array<Object>;
      for (let i = 0; i < list.length; i++) {
        const room: Record<string, Object> = list[i] as Record<string, Object>;
        const id: string = HttpHelper.strField(room, 'id');
        const first: string = HttpHelper.strField(room, 'firstLevelName');
        const second: string = HttpHelper.strField(room, 'secondLevelName');
        const third: string = HttpHelper.strField(room, 'thirdLevelName');
        const full: string = `${first} ${second} ${third}`.trim();
        if (id.length === 0) {
          continue;
        }
        if (venue.chaoxingKeyword.length === 0 || full.indexOf(venue.chaoxingKeyword) >= 0) {
          const shortName: string = `${second} ${third}`.trim() || full;
          areas.push({ areaId: id, name: shortName, venueId: venue.id, isChaoxing: true });
        }
      }
    }

    const bookings: Array<LibraryBookingRecord> = [];
    const hData: Record<string, Object> | undefined =
      homeRoot !== undefined && typeof homeRoot['data'] === 'object' && homeRoot['data'] !== null
        ? homeRoot['data'] as Record<string, Object>
        : undefined;
    const appendCxList = (rawList: Object | undefined): void => {
      if (!Array.isArray(rawList)) {
        return;
      }
      const arr: Array<Object> = rawList as Array<Object>;
      for (let i = 0; i < arr.length; i++) {
        const item: Record<string, Object> = arr[i] as Record<string, Object>;
        const bid: string = HttpHelper.strField(item, 'id');
        const statusNum: number = HttpHelper.numField(item, 'status', 0);
        const statusLabel: string = statusNum === 0
          ? AppPrefsService.str($r('app.string.lib_status_pending_checkin'))
          : (statusNum === 1 ? AppPrefsService.str($r('app.string.lib_status_in_use')) : AppPrefsService.str($r('app.string.lib_status_ended')));
        bookings.push({
          id: bid,
          venueName: venue.label,
          areaName: HttpHelper.strField(item, 'roomName', HttpHelper.strField(item, 'secondLevelName', venue.label)),
          seatNo: HttpHelper.strField(item, 'seatNum', '001'),
          day: HttpHelper.strField(item, 'today', day),
          timeRange: `${HttpHelper.strField(item, 'startTime')} - ${HttpHelper.strField(item, 'endTime')}`.trim(),
          status: statusLabel,
          backend: 'chaoxing',
          roomId: HttpHelper.strField(item, 'roomId'),
          canCancel: statusNum === 0,
          canSign: statusNum === 0,
          canFinish: statusNum === 1
        });
      }
    };
    if (hData !== undefined) {
      appendCxList(hData['curReserves']);
      appendCxList(hData['nearReserves']);
    }

    return {
      ok: areas.length > 0,
      message: areas.length > 0
        ? AppPrefsService.fmt($r('app.string.svc_cx_areas_ok_fmt'), venue.label, areas.length)
        : AppPrefsService.fmt($r('app.string.svc_cx_areas_empty_fmt'), venue.label),
      areas: areas,
      bookings: bookings
    };
  }

  static async loadSeats(roomId: string, start: string, end: string): Promise<LibrarySeatFetchResult> {
    const day: string = ChaoxingLibraryClient.todayDateStr();
    const infoRoot = await ChaoxingLibraryClient.cxApi(
      'POST',
      '/data/apps/seat/room/info',
      ShuSessionJar.buildFormBody({ 'id': roomId, 'toDay': day, 'fidEnc': CX_FID_ENC, 'queryReserve': 'true' })
    );
    const infoData: Record<string, Object> | undefined =
      infoRoot !== undefined && typeof infoRoot['data'] === 'object' && infoRoot['data'] !== null
        ? infoRoot['data'] as Record<string, Object>
        : undefined;
    const seatRoom: Record<string, Object> | undefined =
      infoData !== undefined && typeof infoData['seatRoom'] === 'object' && infoData['seatRoom'] !== null
        ? infoData['seatRoom'] as Record<string, Object>
        : undefined;
    const capacity: number = HttpHelper.numField(seatRoom, 'capacity', 0);
    const firstNum: number = Math.max(1, HttpHelper.numField(seatRoom, 'startSeatNum', 1));
    if (capacity <= 0) {
      return { ok: false, message: AppPrefsService.str($r('app.string.svc_cx_seats_empty')), seats: [] };
    }

    const usedRoot = await ChaoxingLibraryClient.cxApi(
      'POST',
      '/data/apps/seat/getusedseatnums',
      ShuSessionJar.buildFormBody({
        'roomId': roomId,
        'startTime': start,
        'endTime': end,
        'day': day,
        'fidEnc': CX_FID_ENC
      })
    );
    const usedSet: Set<string> = new Set<string>();
    const usedData: Record<string, Object> | undefined =
      usedRoot !== undefined && typeof usedRoot['data'] === 'object' && usedRoot['data'] !== null
        ? usedRoot['data'] as Record<string, Object>
        : undefined;
    if (usedData !== undefined && Array.isArray(usedData['seatReserves'])) {
      const list: Array<Object> = usedData['seatReserves'] as Array<Object>;
      for (let i = 0; i < list.length; i++) {
        const sObj: Record<string, Object> = list[i] as Record<string, Object>;
        const rawNum: string = HttpHelper.strField(sObj, 'seatNum').trim();
        const numVal: number = Number(rawNum);
        const norm: string = !isNaN(numVal) && numVal > 0 ? String(numVal).padStart(3, '0') : rawNum;
        if (norm.length > 0) {
          usedSet.add(norm);
        }
      }
    }

    const seats: Array<LibrarySeatItem> = [];
    for (let n = firstNum; n < firstNum + capacity && seats.length < 180; n++) {
      const padded: string = String(n).padStart(3, '0');
      seats.push({
        seatId: `${roomId}-${padded}`,
        seatNo: padded,
        status: usedSet.has(padded) ? 'busy' : 'free'
      });
    }
    const freeCnt: number = seats.filter((s: LibrarySeatItem) => s.status === 'free').length;
    return { ok: true, message: AppPrefsService.fmt($r('app.string.svc_cx_seats_count_fmt'), seats.length, freeCnt), seats: seats };
  }

  static async submitBooking(
    roomId: string,
    seatNum: string,
    start: string,
    end: string
  ): Promise<LibraryActionResult> {
    const day: string = ChaoxingLibraryClient.todayDateStr();
    const selectUrl: string =
      `${CX_ORIGIN}/front/third/apps/seat/select?deptIdEnc=${CX_FID_ENC}&id=${encodeURIComponent(roomId)}&day=${encodeURIComponent(day)}&backLevel=2&fidEnc=${CX_FID_ENC}`;
    const selRes: RcpFetchResult = await ShuSessionJar.fetch('GET', selectUrl, {
      accept: 'application/json, text/javascript, */*; q=0.01',
      referer: ChaoxingLibraryClient.indexUrl(),
      headers: { 'X-Requested-With': 'XMLHttpRequest' }
    });
    const saltMatch: RegExpMatchArray | null = selRes.body.match(/id=["']submit_enc["']\s+value=["']([^"']+)["']/i);
    if (saltMatch === null || saltMatch[1].trim().length === 0) {
      return { ok: false, message: AppPrefsService.str($r('app.string.svc_cx_no_salt')) };
    }
    const salt: string = saltMatch[1].trim();
    const numVal: number = Number(seatNum);
    const paddedSeat: string = !isNaN(numVal) && numVal > 0 ? String(numVal).padStart(3, '0') : seatNum.trim();

    const plain: string =
      `[captcha=][day=${day}][deptIdEnc=${CX_FID_ENC}][endTime=${end}]` +
      `[roomId=${roomId}][seatNum=${paddedSeat}][startTime=${start}][wyToken=][${salt}]`;
    const enc: string = await ShuSessionJar.digestHex('MD5', plain);
    const form: string = ShuSessionJar.buildFormBody({
      'captcha': '',
      'day': day,
      'deptIdEnc': CX_FID_ENC,
      'endTime': end,
      'roomId': roomId,
      'seatNum': paddedSeat,
      'startTime': start,
      'wyToken': '',
      'enc': enc
    });
    const resp = await ChaoxingLibraryClient.cxApi('POST', '/data/apps/seat/submit', form, selectUrl);
    if (resp !== undefined && resp['success'] === true) {
      const data: Record<string, Object> | undefined =
        typeof resp['data'] === 'object' && resp['data'] !== null ? resp['data'] as Record<string, Object> : undefined;
      const rev: Record<string, Object> | undefined =
        data !== undefined && typeof data['seatReserve'] === 'object' && data['seatReserve'] !== null
          ? data['seatReserve'] as Record<string, Object>
          : undefined;
      return { ok: true, message: AppPrefsService.str($r('app.string.svc_cx_book_ok')), bookingId: HttpHelper.strField(rev, 'id') };
    }
    return { ok: false, message: HttpHelper.strField(resp, 'msg', HttpHelper.strField(resp, 'message', AppPrefsService.str($r('app.string.svc_cx_book_fail')))) };
  }

  static async cancelBooking(reserveId: string): Promise<LibraryActionResult> {
    const resp = await ChaoxingLibraryClient.cxApi('GET', `/data/apps/seat/cancel?id=${encodeURIComponent(reserveId)}`);
    const ok: boolean = resp !== undefined && resp['success'] === true;
    return { ok: ok, message: ok ? AppPrefsService.str($r('app.string.svc_cx_cancel_ok')) : HttpHelper.strField(resp, 'msg', AppPrefsService.str($r('app.string.svc_cx_cancel_fail'))) };
  }

  static async signBooking(reserveId: string, roomId: string, seatNum: string): Promise<LibraryActionResult> {
    const numVal: number = Number(seatNum);
    const padded: string = !isNaN(numVal) && numVal > 0 ? String(numVal).padStart(3, '0') : seatNum;
    const querySeat: string = !isNaN(numVal) && numVal > 0 ? String(numVal) : seatNum;
    if (roomId.length > 0) {
      await ChaoxingLibraryClient.cxApi(
        'GET',
        `/data/apps/seat/check/exist?seatNum=${encodeURIComponent(padded)}&roomId=${encodeURIComponent(roomId)}`
      );
      const codeUrl: string = `${CX_ORIGIN}/front/apps/seat/code?id=${encodeURIComponent(roomId)}&seatNum=${encodeURIComponent(querySeat)}`;
      await ShuSessionJar.fetch('GET', codeUrl, {
        accept: 'application/json, text/javascript, */*; q=0.01',
        referer: ChaoxingLibraryClient.indexUrl(),
        headers: { 'X-Requested-With': 'XMLHttpRequest' }
      });
      await ChaoxingLibraryClient.cxApi(
        'GET',
        `/data/apps/seat/reserve/info?id=${encodeURIComponent(roomId)}&seatNum=${encodeURIComponent(querySeat)}`,
        undefined,
        codeUrl
      );
      await ChaoxingLibraryClient.cxApi('POST', '/api/data/apps/reserve/wx/location', '', codeUrl);
      await ChaoxingLibraryClient.cxApi(
        'GET',
        `/data/apps/seat/address?deptId=35480&roomId=${encodeURIComponent(roomId)}`,
        undefined,
        codeUrl
      );
      const signRes = await ChaoxingLibraryClient.cxApi(
        'GET',
        `/data/apps/seat/sign?id=${encodeURIComponent(reserveId)}`,
        undefined,
        codeUrl
      );
      const ok: boolean = signRes !== undefined && signRes['success'] === true;
      return { ok: ok, message: ok ? AppPrefsService.str($r('app.string.svc_cx_sign_ok')) : HttpHelper.strField(signRes, 'msg', AppPrefsService.str($r('app.string.svc_cx_sign_fail'))) };
    }
    const direct = await ChaoxingLibraryClient.cxApi(
      'GET',
      `/data/apps/seat/sign?id=${encodeURIComponent(reserveId)}`,
      undefined,
      `${CX_ORIGIN}/front/apps/seat/code`
    );
    const ok: boolean = direct !== undefined && direct['success'] === true;
    return { ok: ok, message: ok ? AppPrefsService.str($r('app.string.svc_cx_sign_ok')) : HttpHelper.strField(direct, 'msg', AppPrefsService.str($r('app.string.svc_cx_sign_fail'))) };
  }

  static async signbackBooking(reserveId: string): Promise<LibraryActionResult> {
    const resp = await ChaoxingLibraryClient.cxApi(
      'POST',
      '/data/apps/seat/signback',
      ShuSessionJar.buildFormBody({ 'id': reserveId })
    );
    const ok: boolean = resp !== undefined && resp['success'] === true;
    return { ok: ok, message: ok ? AppPrefsService.str($r('app.string.svc_cx_finish_ok')) : HttpHelper.strField(resp, 'msg', AppPrefsService.str($r('app.string.svc_cx_finish_fail'))) };
  }
}
