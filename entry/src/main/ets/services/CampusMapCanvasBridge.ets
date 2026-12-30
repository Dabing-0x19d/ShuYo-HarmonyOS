import { webview } from '@kit.ArkWeb';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  buildCanvasLocation,
  CampusMapCampus,
  CampusMapData,
  CampusMapLocationSnapshot,
  CampusMapPlace,
  CampusMapPoint,
  CanvasLoadPayload,
  CanvasPlacePayload,
  CanvasUpdatePayload
} from '../model/CampusMapModels';

const DOMAIN = 0x0000;
const TAG = 'CampusMapCanvas';

export interface CanvasBridgeMessage {
  type?: string;
  id?: string;
}

export class ShuyoMapJsBridge {
  private readonly handler: (raw: string) => void;

  constructor(handler: (raw: string) => void) {
    this.handler = handler;
  }

  postMessage(raw: string): void {
    this.handler(raw);
  }
}

/**
 * 封装 ArkWeb 画布与 canvas.html 的双向桥接命令与载荷构建。
 */
export class CampusMapCanvasBridge {
  readonly webController: webview.WebviewController = new webview.WebviewController();
  readonly jsBridge: ShuyoMapJsBridge;
  webReady: boolean = false;
  loadedCampusId: string = '';
  appliedFocusRevision: number = -1;

  constructor(onMessage: (raw: string) => void) {
    this.jsBridge = new ShuyoMapJsBridge(onMessage);
  }

  private buildCampusPlacesPayload(mapData: CampusMapData, campusId: string): Array<CanvasPlacePayload> {
    const out: Array<CanvasPlacePayload> = [];
    for (let i = 0; i < mapData.places.length; i++) {
      const p: CampusMapPlace = mapData.places[i];
      if (p.campusId === campusId) {
        out.push({ id: p.id, featureIds: p.featureIds, point: p.point });
      }
    }
    return out;
  }

  private normalizeCssAccent(hex: string): string {
    const cleaned: string = hex.trim();
    if (cleaned.startsWith('#') && cleaned.length === 9) {
      return `#${cleaned.substring(3)}`;
    }
    return cleaned.startsWith('#') && cleaned.length === 7 ? cleaned : '#1668DC';
  }

  sync(
    mapData: CampusMapData | undefined,
    campus: CampusMapCampus | undefined,
    svgText: string,
    selectedPlace: CampusMapPlace | undefined,
    currentLocation: CampusMapLocationSnapshot | undefined,
    accentHex: string,
    detailHeightVp: number,
    focusPoint: CampusMapPoint | undefined,
    focusRevision: number,
    isSearching: boolean
  ): void {
    if (!this.webReady || mapData === undefined || campus === undefined || svgText.length === 0) {
      return;
    }
    const bottomInset: number = selectedPlace !== undefined ? Math.max(0, detailHeightVp) : 0;
    if (this.loadedCampusId !== campus.id) {
      const loadPayload: CanvasLoadPayload = {
        campusId: campus.id,
        svg: svgText,
        viewBox: campus.viewBox,
        initialView: campus.initialView,
        backgroundColor: campus.backgroundColor,
        debug: false,
        places: this.buildCampusPlacesPayload(mapData, campus.id),
        bottomInset: bottomInset,
        cachedGestures: true,
        active: !isSearching
      };
      this.loadedCampusId = campus.id;
      this.appliedFocusRevision = -1;
      this.runMethod('load', JSON.stringify(loadPayload));
    }
    const shouldFocus: boolean = this.appliedFocusRevision !== focusRevision;
    const updatePayload: CanvasUpdatePayload = {
      selectedId: selectedPlace !== undefined ? selectedPlace.id : null,
      location: buildCanvasLocation(campus, currentLocation),
      accent: this.normalizeCssAccent(accentHex),
      bottomInset: bottomInset,
      focusPoint: focusPoint !== undefined ? focusPoint : null,
      active: !isSearching,
      focus: shouldFocus
    };
    this.appliedFocusRevision = focusRevision;
    this.runMethod('update', JSON.stringify(updatePayload));
  }

  private runMethod(method: string, jsonPayload: string): void {
    try {
      void this.webController.runJavaScript(`window.campusMap && window.campusMap.${method}(${jsonPayload});`);
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'runMethod %{private}s failed: %{private}s', method, JSON.stringify(err));
    }
  }
}
