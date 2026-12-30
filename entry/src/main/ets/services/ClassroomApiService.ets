import { rcp } from '@kit.RemoteCommunicationKit';
import { ClassroomCourseEntry, ClassroomItem } from '../model/ShuYoModels';
import { AppPrefsService } from './AppPrefsService';
import { HttpHelper } from './HttpHelper';
import { RcpFetchResult, ShuSessionJar } from './ShuSessionJar';
import { CampusServiceKind, WebVpnGatewayService } from './WebVpnGatewayService';

export interface LiveBuildingRef {
  id: number;
  name: string;
  campusName: string;
}

export interface LiveClassroomFetchResult {
  ok: boolean;
  message: string;
  currentSection: number;
  usedWebVpn: boolean;
  buildings: Array<LiveBuildingRef>;
  rooms: Array<ClassroomItem>;
}

/**
 * 上海大学空教室实时接口（智能直连 / WebVPN 路由，复用 Keep-Alive 连接与教学楼缓存）：
 * - POST /build/findSearchRoomSearchForm
 * - POST /course/findSection
 * - POST /build/findBuildRoomType (buildId, courseDate)
 */
export class ClassroomApiService {
  private static cachedBuildings: Array<LiveBuildingRef> = [];

  static getCachedBuildings(): Array<LiveBuildingRef> {
    return ClassroomApiService.cachedBuildings;
  }

  static formatDateParam(daysOffset: number = 0): string {
    const target: Date = new Date(Date.now() + daysOffset * 24 * 3600 * 1000);
    return `${target.getFullYear()}-${target.getMonth() + 1}-${target.getDate()}`;
  }

  private static async postEndpointWithSession(
    session: rcp.Session,
    path: string,
    formBody: string,
    useWebVpn: boolean
  ): Promise<Record<string, Object> | undefined> {
    const url: string = WebVpnGatewayService.serviceUrl(CampusServiceKind.CLASSROOM, path, useWebVpn);
    const origin: string = WebVpnGatewayService.serviceUrl(CampusServiceKind.CLASSROOM, '/', useWebVpn).replace(/\/$/, '');
    const res: RcpFetchResult = await ShuSessionJar.fetchWithSession(session, 'POST', url, {
      accept: 'application/json, text/javascript, */*; q=0.01',
      referer: origin,
      contentType: 'application/x-www-form-urlencoded; charset=utf-8',
      headers: { 'x-requested-with': 'XMLHttpRequest' },
      body: formBody,
      attachWebVpnToken: useWebVpn
    });
    if (!res.ok) {
      return undefined;
    }
    const root: Record<string, Object> | undefined = HttpHelper.parseJsonObject(res.body);
    if (root === undefined || HttpHelper.numField(root, 'code', 0) !== 200) {
      return undefined;
    }
    return root;
  }

  static async fetchLiveClassrooms(
    allowWebVpn: boolean = true,
    daysOffset: number = 0,
    targetBuildingName: string = AppPrefsService.str($r('app.string.building_all')),
    targetCampusName: string = ''
  ): Promise<LiveClassroomFetchResult> {
    const t0: number = Date.now();
    const dateParam: string = ClassroomApiService.formatDateParam(daysOffset);

    const runOnTransport = async (useWebVpn: boolean): Promise<LiveClassroomFetchResult | undefined> => {
      const connectMs: number = useWebVpn ? 6000 : 1800;
      const transferMs: number = useWebVpn ? 8000 : 2200;
      const session = ShuSessionJar.createNoRedirectSession(connectMs, transferMs);
      try {
        let allBuildings: Array<LiveBuildingRef> = ClassroomApiService.cachedBuildings;
        let curSection: number = 1;

        if (allBuildings.length === 0) {
          const metaResults = await Promise.all([
            ClassroomApiService.postEndpointWithSession(session, '/build/findSearchRoomSearchForm', '', useWebVpn),
            ClassroomApiService.postEndpointWithSession(session, '/course/findSection', '', useWebVpn)
          ]);
          const formRoot = metaResults[0];
          const secRoot = metaResults[1];
          if (formRoot === undefined) {
            return undefined;
          }
          const formData: Record<string, Object> | undefined =
            formRoot['data'] !== undefined && typeof formRoot['data'] === 'object'
              ? formRoot['data'] as Record<string, Object>
              : undefined;
          allBuildings = ClassroomApiService.parseBuildings(formData);
          if (allBuildings.length === 0) {
            return undefined;
          }
          ClassroomApiService.cachedBuildings = allBuildings;
          if (secRoot !== undefined && typeof secRoot['data'] === 'object' && secRoot['data'] !== null) {
            curSection = Math.max(1, HttpHelper.numField(secRoot['data'] as Record<string, Object>, 'curSection', 1));
          }
        } else {
          const secRoot = await ClassroomApiService.postEndpointWithSession(session, '/course/findSection', '', useWebVpn);
          if (secRoot === undefined) {
            return undefined;
          }
          if (typeof secRoot['data'] === 'object' && secRoot['data'] !== null) {
            curSection = Math.max(1, HttpHelper.numField(secRoot['data'] as Record<string, Object>, 'curSection', 1));
          }
        }

        let targets: Array<LiveBuildingRef> = allBuildings;
        if (targetBuildingName.length > 0 && targetBuildingName !== AppPrefsService.str($r('app.string.building_all'))) {
          const exact: Array<LiveBuildingRef> = allBuildings.filter(
            (b: LiveBuildingRef) => b.name === targetBuildingName
          );
          if (exact.length > 0) {
            targets = exact;
          }
        } else if (targetCampusName.length > 0) {
          const byCampus: Array<LiveBuildingRef> = allBuildings.filter(
            (b: LiveBuildingRef) => b.campusName === targetCampusName
          );
          if (byCampus.length > 0) {
            targets = byCampus;
          }
        }

        // 复用同一 Keep-Alive 连接分批并发拉取
        const rooms: Array<ClassroomItem> = [];
        for (let start = 0; start < targets.length; start += 6) {
          const chunk: Array<LiveBuildingRef> = targets.slice(start, start + 6);
          const batches: Array<Array<ClassroomItem>> = await Promise.all(
            chunk.map((b: LiveBuildingRef) => ClassroomApiService.fetchBuildingRooms(session, b, dateParam, useWebVpn))
          );
          for (let i = 0; i < batches.length; i++) {
            for (let j = 0; j < batches[i].length; j++) {
              rooms.push(batches[i][j]);
            }
          }
        }

        if (rooms.length === 0) {
          return undefined;
        }
        return {
          ok: true,
          message: AppPrefsService.fmt(
            $r('app.string.svc_cls_synced_fmt'),
            rooms.length,
            useWebVpn ? AppPrefsService.str($r('app.string.svc_acad_webvpn_suffix')) : ''
          ),
          currentSection: curSection,
          usedWebVpn: useWebVpn,
          buildings: allBuildings,
          rooms: rooms
        };
      } finally {
        session.close();
      }
    };

    const startWithVpn: boolean = WebVpnGatewayService.shouldStartWithWebVpn(allowWebVpn);
    if (startWithVpn) {
      if (ShuSessionJar.getWebVpnToken().length > 0) {
        const fastVpn = await runOnTransport(true);
        if (fastVpn !== undefined) {
          return fastVpn;
        }
      }
      const vpn = await WebVpnGatewayService.ensureSession(true);
      if (vpn.ok) {
        const vpnRes = await runOnTransport(true);
        if (vpnRes !== undefined) {
          return vpnRes;
        }
      }
      const fallbackDirect = await runOnTransport(false);
      if (fallbackDirect !== undefined) {
        WebVpnGatewayService.markDirectSucceeded();
        return fallbackDirect;
      }
    } else {
      const directRes = await runOnTransport(false);
      if (directRes !== undefined) {
        WebVpnGatewayService.markDirectSucceeded();
        return directRes;
      }
      if (allowWebVpn && ShuSessionJar.hasSsoSession()) {
        WebVpnGatewayService.markDirectFailed();
        const vpn = await WebVpnGatewayService.ensureSession();
        if (vpn.ok) {
          const vpnRes = await runOnTransport(true);
          if (vpnRes !== undefined) {
            return vpnRes;
          }
        }
      }
    }

    return {
      ok: false,
      message: ClassroomApiService.timeWindowHint(),
      currentSection: 1,
      usedWebVpn: false,
      buildings: ClassroomApiService.cachedBuildings,
      rooms: []
    };
  }

  private static async fetchBuildingRooms(
    session: rcp.Session,
    building: LiveBuildingRef,
    dateParam: string,
    useWebVpn: boolean
  ): Promise<Array<ClassroomItem>> {
    const body: string = `buildId=${building.id}&courseDate=${encodeURIComponent(dateParam)}`;
    const root = await ClassroomApiService.postEndpointWithSession(session, '/build/findBuildRoomType', body, useWebVpn);
    if (root === undefined) {
      return [];
    }
    const data: Record<string, Object> | undefined =
      root['data'] !== undefined && typeof root['data'] === 'object'
        ? root['data'] as Record<string, Object>
        : undefined;
    if (data === undefined || !Array.isArray(data['floorList'])) {
      return [];
    }
    const floors: Array<Object> = data['floorList'] as Array<Object>;
    const rooms: Array<ClassroomItem> = [];
    for (let i = 0; i < floors.length; i++) {
      const fObj: Record<string, Object> = floors[i] as Record<string, Object>;
      const floorName: string = HttpHelper.strField(
        fObj,
        'name',
        HttpHelper.strField(fObj, 'text', AppPrefsService.str($r('app.string.svc_cls_floor_default')))
      );
      if (!Array.isArray(fObj['children'])) {
        continue;
      }
      const children: Array<Object> = fObj['children'] as Array<Object>;
      for (let j = 0; j < children.length; j++) {
        const rObj: Record<string, Object> = children[j] as Record<string, Object>;
        const roomId: number = HttpHelper.numField(rObj, 'id', 0);
        const roomName: string = HttpHelper.strField(rObj, 'name', HttpHelper.strField(rObj, 'text'));
        if (roomId <= 0 || roomName.length === 0) {
          continue;
        }
        const occupied: Array<number> = [];
        const courses: Array<ClassroomCourseEntry> = [];
        if (Array.isArray(rObj['roomCourseList'])) {
          const courseList: Array<Object> = rObj['roomCourseList'] as Array<Object>;
          for (let k = 0; k < courseList.length; k++) {
            const cObj: Record<string, Object> = courseList[k] as Record<string, Object>;
            const startSec: number = HttpHelper.numField(cObj, 'startSection', 0);
            const endSec: number = HttpHelper.numField(cObj, 'endSection', 0);
            for (let s = startSec; s <= endSec && s <= 12; s++) {
              if (s > 0 && occupied.indexOf(s) < 0) {
                occupied.push(s);
              }
            }
            const cName: string = HttpHelper.strField(
              cObj,
              'courseName',
              HttpHelper.strField(cObj, 'name', HttpHelper.strField(cObj, 'kcmc'))
            ).trim();
            const tName: string = HttpHelper.strField(
              cObj,
              'teacherName',
              HttpHelper.strField(cObj, 'jsmc')
            ).trim();
            const wText: string = HttpHelper.strField(cObj, 'weekStr', HttpHelper.strField(cObj, 'zcd')).trim();
            if (startSec > 0 && endSec >= startSec) {
              courses.push({
                courseName: cName.length > 0 ? cName : '已排课',
                teacherName: tName,
                startSection: startSec,
                endSection: endSec,
                weeksText: wText
              });
            }
          }
        }
        courses.sort((a: ClassroomCourseEntry, b: ClassroomCourseEntry) => a.startSection - b.startSection);
        rooms.push({
          id: `live-${roomId}`,
          roomName: roomName,
          buildingName: building.name,
          campusName: building.campusName,
          floorName: floorName,
          roomType: HttpHelper.strField(rObj, 'typeName', AppPrefsService.str($r('app.string.room_type_normal'))) ||
            AppPrefsService.str($r('app.string.room_type_normal')),
          seats: HttpHelper.numField(rObj, 'seatCount', 60) || 60,
          occupiedSections: occupied,
          courses: courses
        });
      }
    }
    return rooms;
  }

  private static parseBuildings(formData: Record<string, Object> | undefined): Array<LiveBuildingRef> {
    if (formData === undefined || !Array.isArray(formData['buildList'])) {
      return [];
    }
    const raw: Array<Object> = formData['buildList'] as Array<Object>;
    const list: Array<LiveBuildingRef> = [];
    for (let i = 0; i < raw.length; i++) {
      const bObj: Record<string, Object> = raw[i] as Record<string, Object>;
      const id: number = HttpHelper.numField(bObj, 'id', 0);
      const name: string = HttpHelper.strField(bObj, 'name').trim();
      const campusId: number = HttpHelper.numField(bObj, 'campusId', HttpHelper.numField(bObj, 'parentNodeId', 3));
      if (id <= 0 || name.length === 0) {
        continue;
      }
      list.push({
        id: id,
        name: name,
        campusName: ClassroomApiService.mapCampusName(campusId)
      });
    }
    return list;
  }

  private static mapCampusName(campusId: number): string {
    if (campusId === 398) {
      return AppPrefsService.str($r('app.string.campus_yanchang'));
    }
    if (campusId === 574) {
      return AppPrefsService.str($r('app.string.campus_jiading'));
    }
    return AppPrefsService.str($r('app.string.campus_baoshan'));
  }

  private static timeWindowHint(): string {
    const hour: number = new Date().getHours();
    if (hour >= 23 || hour < 7) {
      return AppPrefsService.str($r('app.string.svc_cls_night_hint'));
    }
    return AppPrefsService.str($r('app.string.svc_cls_offline_hint'));
  }
}
