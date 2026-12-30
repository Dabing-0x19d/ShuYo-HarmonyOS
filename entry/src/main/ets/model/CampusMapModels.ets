/**
 * 开源版 SHUMap 离线三校区地图数据模型、WGS-84→GCJ-02 纠偏与仿射投影工具。
 * 与 ShuYo Flutter 版 `campus_map.dart` 保持完全一致的数据格式与算法。
 */

export interface CampusMapPoint {
  x: number;
  y: number;
}

export interface CampusMapView {
  center: CampusMapPoint;
  zoom: number;
}

export interface CampusMapCoordinate {
  longitude: number;
  latitude: number;
}

export interface CampusMapGeoTransform {
  a: number;
  b: number;
  c: number;
  d: number;
  e: number;
  f: number;
}

export interface CampusMapMetersPerUnit {
  x: number;
  y: number;
}

export interface CampusMapFact {
  label: string;
  value: string;
}

export interface CampusMapCampus {
  id: string;
  name: string;
  asset: string;
  viewBox: Array<number>;
  geoTransform: CampusMapGeoTransform;
  metersPerMapUnit: CampusMapMetersPerUnit;
  initialView: CampusMapView;
  backgroundColor: string;
}

export interface CampusMapPlace {
  id: string;
  campusId: string;
  name: string;
  kind: string;
  address: string;
  description: string;
  aliases: Array<string>;
  featureIds: Array<string>;
  facts: Array<CampusMapFact>;
  point?: CampusMapPoint;
  navigation?: CampusMapCoordinate;
}

export interface CampusMapData {
  schemaVersion: number;
  version: string;
  publishedAt: string;
  campuses: Array<CampusMapCampus>;
  places: Array<CampusMapPlace>;
}

export interface CampusMapLocationSnapshot {
  longitude: number;
  latitude: number;
  accuracy: number;
}

export interface CanvasLocationPayload {
  x: number;
  y: number;
  accuracy: number;
}

export interface CanvasPlacePayload {
  id: string;
  featureIds: Array<string>;
  point?: CampusMapPoint;
}

export interface CanvasLoadPayload {
  campusId: string;
  svg: string;
  viewBox: Array<number>;
  initialView: CampusMapView;
  backgroundColor: string;
  debug: boolean;
  places: Array<CanvasPlacePayload>;
  bottomInset: number;
  cachedGestures: boolean;
  active: boolean;
}

export interface CanvasUpdatePayload {
  selectedId: string | null;
  location: CanvasLocationPayload | null;
  accent: string;
  bottomInset: number;
  focusPoint: CampusMapPoint | null;
  active: boolean;
  focus: boolean;
}

export interface ScoredCampusPlace {
  place: CampusMapPlace;
  score: number;
}

export interface CampusMapNavOption {
  id: string;
  label: string;
  installed: boolean;
  nativeUrl: string;
  webUrl: string;
}

/**
 * 将设备 WGS-84 坐标转为国内地图使用的 GCJ-02 坐标（与 SHUMap shared/geo-transform.mjs 一致）。
 */
export function campusMapWgs84ToGcj02(longitude: number, latitude: number): CampusMapCoordinate {
  if (longitude < 72.004 || longitude > 137.8347 || latitude < 0.8293 || latitude > 55.8271) {
    return { longitude: longitude, latitude: latitude };
  }
  const a: number = 6378245.0;
  const ee: number = 0.006693421622965943;
  const x: number = longitude - 105.0;
  const y: number = latitude - 35.0;
  let dLat: number = -100.0 + 2.0 * x + 3.0 * y + 0.2 * y * y + 0.1 * x * y + 0.2 * Math.sqrt(Math.abs(x));
  let dLng: number = 300.0 + x + 2.0 * y + 0.1 * x * x + 0.1 * x * y + 0.1 * Math.sqrt(Math.abs(x));
  const common: number = (20.0 * Math.sin(6.0 * x * Math.PI) + 20.0 * Math.sin(2.0 * x * Math.PI)) * 2.0 / 3.0;
  dLat += common +
    (20.0 * Math.sin(y * Math.PI) + 40.0 * Math.sin(y / 3.0 * Math.PI)) * 2.0 / 3.0 +
    (160.0 * Math.sin(y / 12.0 * Math.PI) + 320.0 * Math.sin(y * Math.PI / 30.0)) * 2.0 / 3.0;
  dLng += common +
    (20.0 * Math.sin(x * Math.PI) + 40.0 * Math.sin(x / 3.0 * Math.PI)) * 2.0 / 3.0 +
    (150.0 * Math.sin(x / 12.0 * Math.PI) + 300.0 * Math.sin(x / 30.0 * Math.PI)) * 2.0 / 3.0;
  const radLat: number = latitude / 180.0 * Math.PI;
  const sinLat: number = Math.sin(radLat);
  const magic: number = 1.0 - ee * sinLat * sinLat;
  const sqrtMagic: number = Math.sqrt(magic);
  dLat = dLat * 180.0 / ((a * (1.0 - ee)) / (magic * sqrtMagic) * Math.PI);
  dLng = dLng * 180.0 / (a / sqrtMagic * Math.cos(radLat) * Math.PI);
  return {
    longitude: longitude + dLng,
    latitude: latitude + dLat
  };
}

export function projectCoordinateToCampus(campus: CampusMapCampus, coord: CampusMapCoordinate): CampusMapPoint {
  const t: CampusMapGeoTransform = campus.geoTransform;
  return {
    x: t.a * coord.longitude + t.b * coord.latitude + t.c,
    y: t.d * coord.longitude + t.e * coord.latitude + t.f
  };
}

export function isPointInCampus(campus: CampusMapCampus, pt: CampusMapPoint): boolean {
  if (campus.viewBox.length < 4) {
    return false;
  }
  return pt.x >= campus.viewBox[0] &&
    pt.x <= campus.viewBox[0] + campus.viewBox[2] &&
    pt.y >= campus.viewBox[1] &&
    pt.y <= campus.viewBox[1] + campus.viewBox[3];
}

export function buildCanvasLocation(
  campus: CampusMapCampus,
  loc: CampusMapLocationSnapshot | undefined
): CanvasLocationPayload | null {
  if (loc === undefined) {
    return null;
  }
  const gcj: CampusMapCoordinate = campusMapWgs84ToGcj02(loc.longitude, loc.latitude);
  const pt: CampusMapPoint = projectCoordinateToCampus(campus, gcj);
  if (!isPointInCampus(campus, pt)) {
    return null;
  }
  const metersPerUnit: number = campus.metersPerMapUnit.x > 0 ? campus.metersPerMapUnit.x : 1.0;
  const accUnits: number = Number.isFinite(loc.accuracy) && loc.accuracy > 0 ? loc.accuracy / metersPerUnit : 0;
  return {
    x: pt.x,
    y: pt.y,
    accuracy: accUnits
  };
}

export function findCampusAtLocation(
  data: CampusMapData,
  loc: CampusMapLocationSnapshot
): CampusMapCampus | undefined {
  const gcj: CampusMapCoordinate = campusMapWgs84ToGcj02(loc.longitude, loc.latitude);
  for (let i = 0; i < data.campuses.length; i++) {
    const c: CampusMapCampus = data.campuses[i];
    if (isPointInCampus(c, projectCoordinateToCampus(c, gcj))) {
      return c;
    }
  }
  return undefined;
}

export function normalizeCampusMapSearch(raw: string): string {
  let out: string = '';
  for (let i = 0; i < raw.length; i++) {
    const code: number = raw.charCodeAt(i);
    if (code >= 0xff01 && code <= 0xff5e) {
      out += String.fromCharCode(code - 0xfee0);
    } else {
      out += raw.charAt(i);
    }
  }
  return out.toLowerCase().replace(/[\s\u3000（）()]+/g, '');
}

export function campusNameById(data: CampusMapData, campusId: string): string {
  for (let i = 0; i < data.campuses.length; i++) {
    if (data.campuses[i].id === campusId) {
      return data.campuses[i].name;
    }
  }
  return campusId;
}

export function searchCampusPlaces(
  data: CampusMapData,
  query: string,
  preferredCampusId: string
): Array<CampusMapPlace> {
  const keyword: string = normalizeCampusMapSearch(query);
  if (keyword.length === 0) {
    return [];
  }
  const scored: Array<ScoredCampusPlace> = [];
  for (let i = 0; i < data.places.length; i++) {
    const place: CampusMapPlace = data.places[i];
    const nameNorm: string = normalizeCampusMapSearch(place.name);
    let aliasExact: boolean = false;
    let aliasHit: boolean = false;
    for (let j = 0; j < place.aliases.length; j++) {
      const aNorm: string = normalizeCampusMapSearch(place.aliases[j]);
      if (aNorm === keyword) {
        aliasExact = true;
      } else if (aNorm.indexOf(keyword) >= 0) {
        aliasHit = true;
      }
    }
    let score: number = -1;
    if (nameNorm === keyword) {
      score = 0;
    } else if (aliasExact) {
      score = 1;
    } else if (nameNorm.startsWith(keyword)) {
      score = 2;
    } else if (nameNorm.indexOf(keyword) >= 0) {
      score = 3;
    } else if (aliasHit) {
      score = 4;
    } else if (normalizeCampusMapSearch(place.kind).indexOf(keyword) >= 0) {
      score = 5;
    } else {
      let detailHay: string = place.description;
      for (let f = 0; f < place.facts.length; f++) {
        detailHay += ` ${place.facts[f].value}`;
      }
      if (normalizeCampusMapSearch(detailHay).indexOf(keyword) >= 0) {
        score = 6;
      } else {
        const addrHay: string = `${campusNameById(data, place.campusId)}${place.address}`;
        if (normalizeCampusMapSearch(addrHay).indexOf(keyword) >= 0) {
          score = 7;
        }
      }
    }
    if (score >= 0) {
      scored.push({ place: place, score: score });
    }
  }
  scored.sort((a: ScoredCampusPlace, b: ScoredCampusPlace) => {
    if (a.score !== b.score) {
      return a.score - b.score;
    }
    const ca: number = a.place.campusId === preferredCampusId ? 0 : 1;
    const cb: number = b.place.campusId === preferredCampusId ? 0 : 1;
    if (ca !== cb) {
      return ca - cb;
    }
    return a.place.name.localeCompare(b.place.name);
  });
  const results: Array<CampusMapPlace> = [];
  const limit: number = Math.min(scored.length, 60);
  for (let i = 0; i < limit; i++) {
    results.push(scored[i].place);
  }
  return results;
}

export function resolveInitialCampus(data: CampusMapData, preferredName: string): CampusMapCampus {
  const normPref: string = preferredName.replace('主区', '校区');
  for (let i = 0; i < data.campuses.length; i++) {
    const c: CampusMapCampus = data.campuses[i];
    if (c.name === preferredName || c.name === normPref || c.id === preferredName) {
      return c;
    }
  }
  return data.campuses[0];
}
