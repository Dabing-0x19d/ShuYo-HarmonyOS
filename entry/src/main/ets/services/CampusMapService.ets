import { abilityAccessCtrl, bundleManager, common, Permissions, Want } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { geoLocationManager } from '@kit.LocationKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppPrefsService } from './AppPrefsService';
import {
  CampusMapCampus,
  CampusMapCoordinate,
  CampusMapData,
  CampusMapLocationSnapshot,
  CampusMapNavOption,
  CampusMapPlace
} from '../model/CampusMapModels';

const DOMAIN = 0x0000;
const TAG = 'CampusMapService';

export interface CampusLocationResult {
  ok: boolean;
  location?: CampusMapLocationSnapshot;
  message: string;
  needSettings?: boolean;
}

/**
 * 校园地图服务：
 * 1. 从 rawfile/campus_map 加载离线 map_data.json 与三校区矢量 SVG（带内存缓存）
 * 2. 接入 @kit.LocationKit 真实定位权限申请、单次定位与持续定位追踪
 * 3. 检测并一键外呼鸿蒙端已安装的地图应用（高德、花瓣/系统导航、百度、腾讯）及网页兜底
 */
export class CampusMapService {
  private static cachedData: CampusMapData | undefined = undefined;
  private static cachedSvgs: Map<string, string> = new Map<string, string>();
  private static activeWatchCallback: ((loc: geoLocationManager.Location) => void) | undefined = undefined;

  static async loadMapData(ctx: common.Context): Promise<CampusMapData> {
    if (CampusMapService.cachedData !== undefined) {
      return CampusMapService.cachedData;
    }
    const bytes: Uint8Array = await ctx.resourceManager.getRawFileContent('campus_map/map_data.json');
    const decoder: util.TextDecoder = util.TextDecoder.create('utf-8');
    const text: string = decoder.decodeToString(bytes);
    const parsed: CampusMapData = JSON.parse(text) as CampusMapData;
    CampusMapService.cachedData = parsed;
    return parsed;
  }

  static async loadCampusSvg(ctx: common.Context, campus: CampusMapCampus): Promise<string> {
    const cached: string | undefined = CampusMapService.cachedSvgs.get(campus.id);
    if (cached !== undefined && cached.length > 0) {
      return cached;
    }
    const rawPath: string = `campus_map/maps/${campus.id}.svg`;
    const bytes: Uint8Array = await ctx.resourceManager.getRawFileContent(rawPath);
    const decoder: util.TextDecoder = util.TextDecoder.create('utf-8');
    const svgText: string = decoder.decodeToString(bytes);
    CampusMapService.cachedSvgs.set(campus.id, svgText);
    return svgText;
  }

  static async ensureLocationPermission(ctx: common.UIAbilityContext): Promise<boolean> {
    try {
      const atManager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
      const perms: Array<Permissions> = [
        'ohos.permission.APPROXIMATELY_LOCATION',
        'ohos.permission.LOCATION'
      ];
      const result = await atManager.requestPermissionsFromUser(ctx, perms);
      for (let i = 0; i < result.authResults.length; i++) {
        if (result.authResults[i] === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED) {
          return true;
        }
      }
      return false;
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'requestLocationPermission failed: %{private}s', JSON.stringify(err));
      return false;
    }
  }

  static async locateOnce(ctx: common.UIAbilityContext): Promise<CampusLocationResult> {
    try {
      const enabled: boolean = geoLocationManager.isLocationEnabled();
      if (!enabled) {
        return { ok: false, message: AppPrefsService.str($r('app.string.map_svc_enable_loc')), needSettings: true };
      }
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'isLocationEnabled check failed: %{private}s', JSON.stringify(err));
    }

    const granted: boolean = await CampusMapService.ensureLocationPermission(ctx);
    if (!granted) {
      return { ok: false, message: AppPrefsService.str($r('app.string.map_svc_no_perm')), needSettings: true };
    }

    try {
      const req: geoLocationManager.SingleLocationRequest = {
        locatingPriority: geoLocationManager.LocatingPriority.PRIORITY_ACCURACY,
        locatingTimeoutMs: 12000
      };
      const pos: geoLocationManager.Location = await geoLocationManager.getCurrentLocation(req);
      return {
        ok: true,
        location: {
          longitude: pos.longitude,
          latitude: pos.latitude,
          accuracy: pos.accuracy
        },
        message: AppPrefsService.str($r('app.string.map_svc_loc_ok'))
      };
    } catch (err) {
      const e: BusinessError = err as BusinessError;
      hilog.warn(DOMAIN, TAG, 'getCurrentLocation failed code=%{private}d msg=%{private}s', e.code, e.message);
      // 尝试回退读取最近一次系统缓存定位
      try {
        const last: geoLocationManager.Location = geoLocationManager.getLastLocation();
        if (Number.isFinite(last.longitude) && Number.isFinite(last.latitude)) {
          return {
            ok: true,
            location: {
              longitude: last.longitude,
              latitude: last.latitude,
              accuracy: last.accuracy
            },
            message: AppPrefsService.str($r('app.string.map_svc_last_loc'))
          };
        }
      } catch (_ignore) {
        // ignore fallback failure
      }
      if (e.code === 3301100) {
        return { ok: false, message: AppPrefsService.str($r('app.string.map_svc_switch_off')), needSettings: true };
      }
      if (e.code === 201) {
        return { ok: false, message: AppPrefsService.str($r('app.string.map_svc_perm_denied')), needSettings: true };
      }
      return { ok: false, message: AppPrefsService.str($r('app.string.map_svc_timeout')) };
    }
  }

  static startLocationWatch(onUpdate: (loc: CampusMapLocationSnapshot) => void): void {
    CampusMapService.stopLocationWatch();
    try {
      if (!geoLocationManager.isLocationEnabled()) {
        return;
      }
      const req: geoLocationManager.ContinuousLocationRequest = {
        interval: 4,
        locationScenario: geoLocationManager.UserActivityScenario.NAVIGATION
      };
      const cb = (pos: geoLocationManager.Location): void => {
        if (Number.isFinite(pos.longitude) && Number.isFinite(pos.latitude)) {
          onUpdate({
            longitude: pos.longitude,
            latitude: pos.latitude,
            accuracy: pos.accuracy
          });
        }
      };
      CampusMapService.activeWatchCallback = cb;
      geoLocationManager.on('locationChange', req, cb);
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'startLocationWatch skipped: %{private}s', JSON.stringify(err));
      CampusMapService.activeWatchCallback = undefined;
    }
  }

  static stopLocationWatch(): void {
    if (CampusMapService.activeWatchCallback === undefined) {
      return;
    }
    try {
      geoLocationManager.off('locationChange', CampusMapService.activeWatchCallback);
    } catch (_e) {
      // ignore
    }
    CampusMapService.activeWatchCallback = undefined;
  }

  static openAppLocationSettings(ctx: common.UIAbilityContext): void {
    try {
      const want: Want = {
        bundleName: 'com.huawei.hmos.settings',
        abilityName: 'com.huawei.hmos.settings.MainAbility',
        uri: 'application_info_entry',
        parameters: {
          pushParams: 'hi.shu.app'
        }
      };
      void ctx.startAbility(want);
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'openAppLocationSettings failed: %{private}s', JSON.stringify(err));
    }
  }

  private static canOpenSchemeSafe(probeUrl: string): boolean {
    try {
      return bundleManager.canOpenLink(probeUrl);
    } catch (_e) {
      return false;
    }
  }

  /**
   * 构建全部可选外呼导航目标（优先将已安装的鸿蒙原生地图应用排在最前）。
   */
  static buildNavigationOptions(place: CampusMapPlace): Array<CampusMapNavOption> {
    const coord: CampusMapCoordinate | undefined = place.navigation;
    if (coord === undefined) {
      return [];
    }
    const lat: string = coord.latitude.toFixed(6);
    const lon: string = coord.longitude.toFixed(6);
    const encName: string = encodeURIComponent(place.name);
    const encBaiduDest: string = encodeURIComponent(`latlng:${lat},${lon}|name:${place.name}`);

    const all: Array<CampusMapNavOption> = [
      {
        id: 'amap',
        label: AppPrefsService.str($r('app.string.map_app_amap')),
        installed: CampusMapService.canOpenSchemeSafe('amapuri://route/plan'),
        nativeUrl: `amapuri://route/plan?sourceApplication=ShuYo&dlat=${lat}&dlon=${lon}&dname=${encName}&dev=0&t=2`,
        webUrl: `https://uri.amap.com/navigation?to=${lon},${lat},${encName}&mode=walk&coordinate=gaode&callnative=1&src=ShuYo`
      },
      {
        id: 'petal',
        label: AppPrefsService.str($r('app.string.map_app_petal')),
        installed: CampusMapService.canOpenSchemeSafe('maps://routes') ||
          CampusMapService.canOpenSchemeSafe('systemnav://routeplan'),
        nativeUrl: CampusMapService.canOpenSchemeSafe('maps://routes')
          ? `maps://routes?daddr=${lat},${lon}(${encName})&type=walk`
          : `systemnav://routeplan?dlat=${lat}&dlon=${lon}&dname=${encName}&type=walk`,
        webUrl: `https://www.petalmaps.com/routes/?daddr=${lat},${lon}&type=walk`
      },
      {
        id: 'baidu',
        label: AppPrefsService.str($r('app.string.map_app_baidu')),
        installed: CampusMapService.canOpenSchemeSafe('baidumap://map/direction'),
        nativeUrl: `baidumap://map/direction?destination=${encBaiduDest}&mode=walking&coord_type=gcj02&src=hi.shu.app`,
        webUrl: `https://api.map.baidu.com/direction?destination=${encBaiduDest}&mode=walking&coord_type=gcj02&output=html&src=hi.shu.app`
      },
      {
        id: 'tencent',
        label: AppPrefsService.str($r('app.string.map_app_tencent')),
        installed: CampusMapService.canOpenSchemeSafe('qqmap://map/routeplan'),
        nativeUrl: `qqmap://map/routeplan?type=walk&to=${encName}&tocoord=${lat},${lon}&referer=ShuYo`,
        webUrl: `https://apis.map.qq.com/uri/v1/routeplan?type=walk&to=${encName}&tocoord=${lat},${lon}&referer=ShuYo`
      }
    ];

    all.sort((a: CampusMapNavOption, b: CampusMapNavOption) => {
      const ia: number = a.installed ? 0 : 1;
      const ib: number = b.installed ? 0 : 1;
      return ia - ib;
    });
    return all;
  }

  static async launchNavigation(
    ctx: common.UIAbilityContext,
    option: CampusMapNavOption
  ): Promise<boolean> {
    if (option.installed) {
      try {
        await ctx.openLink(option.nativeUrl, { appLinkingOnly: false });
        return true;
      } catch (err) {
        hilog.warn(DOMAIN, TAG, 'openLink native %{private}s failed: %{private}s', option.id, JSON.stringify(err));
      }
    }
    try {
      await ctx.openLink(option.webUrl, { appLinkingOnly: false });
      return true;
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'openLink web %{private}s failed: %{private}s', option.id, JSON.stringify(err));
      return false;
    }
  }
}
