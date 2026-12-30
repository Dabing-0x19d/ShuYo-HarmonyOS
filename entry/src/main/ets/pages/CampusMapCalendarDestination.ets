import { common } from '@kit.AbilityKit';
import { AppStorageV2, LengthMetrics } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { HdsNavDestination, HdsNavDestinationTitleMode } from '@kit.UIDesignKit';
import { AppNavBridge } from '../common/AppNavBridge';
import { MaterialManager } from '../common/MaterialManager';
import { CARD_SHADOW } from '../common/ShuYoTheme';
import { WINDOW_ENV_KEY, WindowEnvState } from '../common/WindowEnvState';
import { CampusMapPlaceSheet } from '../components/CampusMapPlaceSheet';
import { CampusMapTopBar } from '../components/CampusMapTopBar';
import { SHUYO_STORE_KEY, ShuYoStore } from '../data/ShuYoDemoStore';
import {
  CampusMapCampus,
  CampusMapData,
  CampusMapLocationSnapshot,
  CampusMapNavOption,
  CampusMapPlace,
  CampusMapPoint,
  campusMapWgs84ToGcj02,
  campusNameById,
  findCampusAtLocation,
  projectCoordinateToCampus,
  resolveInitialCampus,
  searchCampusPlaces
} from '../model/CampusMapModels';
import { CampusMapCanvasBridge, CanvasBridgeMessage } from '../services/CampusMapCanvasBridge';
import { CampusLocationResult, CampusMapService } from '../services/CampusMapService';

const DOMAIN = 0x0000;
const TAG = 'CampusMapPage';

@Builder
export function CampusMapCalendarDestinationBuilder() {
  CampusMapCalendarDestination({
    store: AppStorageV2.connect(ShuYoStore, SHUYO_STORE_KEY, () => new ShuYoStore()) as ShuYoStore,
    env: AppStorageV2.connect(WindowEnvState, WINDOW_ENV_KEY, () => new WindowEnvState()) as WindowEnvState,
    onNotify: (t: string, m: string) => AppNavBridge.notify(t, m)
  })
}

/**
 * 校园地图页（离线三校区矢量 SVG + canvas.html + map_data.json）：
 * - ArkWeb 渲染矢量底图，支持缩放拖动与建筑点击高亮
 * - 接入 @kit.LocationKit 真实定位蓝点、跨校区地标搜索聚焦与一键外呼导航
 */
@ComponentV2
export struct CampusMapCalendarDestination {
  @Param @Require store: ShuYoStore;
  @Param @Require env: WindowEnvState;
  @Event onNotify: (title: string, msg: string) => void = () => {};

  private navPathStack: NavPathStack | undefined = undefined;
  private readonly canvasBridge: CampusMapCanvasBridge = new CampusMapCanvasBridge((raw: string) => {
    this.handleCanvasMessage(raw);
  });

  @Local mapData: CampusMapData | undefined = undefined;
  @Local activeCampus: CampusMapCampus | undefined = undefined;
  @Local selectedCampusIdx: number = 0;
  @Local campusNames: Array<string> = ['宝山校区', '延长校区', '嘉定校区'];
  @Local selectedPlace: CampusMapPlace | undefined = undefined;
  @Local navOptions: Array<CampusMapNavOption> = [];
  @Local searchKeyword: string = '';
  @Local isSearching: boolean = false;
  @Local isLocating: boolean = false;
  @Local isLoadingAsset: boolean = true;
  @Local loadError: string = '';
  @Local webReady: boolean = false;
  @Local detailHeightVp: number = 0;
  @Local currentLocation: CampusMapLocationSnapshot | undefined = undefined;

  private activeSvgText: string = '';
  private pendingFocusPoint: CampusMapPoint | undefined = undefined;
  private focusRevision: number = 0;
  private campusSwitchSeq: number = 0;

  aboutToAppear(): void {
    void this.initMapAssets();
  }

  aboutToDisappear(): void {
    CampusMapService.stopLocationWatch();
  }

  private getUiAbilityContext(): common.UIAbilityContext | undefined {
    try {
      return this.getUIContext().getHostContext() as common.UIAbilityContext;
    } catch (_e) {
      return undefined;
    }
  }

  private async initMapAssets(): Promise<void> {
    const ctx: common.UIAbilityContext | undefined = this.getUiAbilityContext();
    if (ctx === undefined) {
      this.loadError = '无法获取应用上下文';
      this.isLoadingAsset = false;
      return;
    }
    this.isLoadingAsset = true;
    this.loadError = '';
    try {
      const data: CampusMapData = await CampusMapService.loadMapData(ctx);
      this.mapData = data;
      this.campusNames = data.campuses.map((c: CampusMapCampus) => c.name);
      const prefName: string = this.store.campusNames[this.store.preferredCampusIndex] ?? '宝山校区';
      await this.switchCampus(resolveInitialCampus(data, prefName), false);
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'initMapAssets failed: %{private}s', JSON.stringify(err));
      this.loadError = '离线校园地图数据读取失败';
    } finally {
      this.isLoadingAsset = false;
    }
  }

  private async switchCampus(campus: CampusMapCampus, preserveSelection: boolean): Promise<void> {
    const ctx: common.UIAbilityContext | undefined = this.getUiAbilityContext();
    if (ctx === undefined || this.mapData === undefined) {
      return;
    }
    const seq: number = ++this.campusSwitchSeq;
    for (let i = 0; i < this.mapData.campuses.length; i++) {
      if (this.mapData.campuses[i].id === campus.id) {
        this.selectedCampusIdx = i;
        break;
      }
    }
    const sameLoaded: boolean = this.activeCampus?.id === campus.id && this.activeSvgText.length > 0;
    this.activeCampus = campus;
    if (!preserveSelection) {
      this.selectedPlace = undefined;
      this.navOptions = [];
      this.pendingFocusPoint = undefined;
      this.detailHeightVp = 0;
    }
    if (!sameLoaded) {
      this.isLoadingAsset = true;
      try {
        const svg: string = await CampusMapService.loadCampusSvg(ctx, campus);
        if (seq !== this.campusSwitchSeq) {
          return;
        }
        this.activeSvgText = svg;
        this.canvasBridge.loadedCampusId = '';
      } catch (err) {
        hilog.error(DOMAIN, TAG, 'loadCampusSvg failed: %{private}s', JSON.stringify(err));
        if (seq === this.campusSwitchSeq) {
          this.loadError = '校区矢量底图加载失败';
        }
        return;
      } finally {
        if (seq === this.campusSwitchSeq) {
          this.isLoadingAsset = false;
        }
      }
    }
    this.syncWebCanvas();
  }

  private handleCanvasMessage(raw: string): void {
    try {
      const msg: CanvasBridgeMessage = JSON.parse(raw) as CanvasBridgeMessage;
      if (msg.type === 'ready') {
        this.webReady = true;
        this.canvasBridge.webReady = true;
        this.canvasBridge.loadedCampusId = '';
        this.syncWebCanvas();
      } else if (msg.type === 'place' && typeof msg.id === 'string' && this.mapData !== undefined) {
        for (let i = 0; i < this.mapData.places.length; i++) {
          if (this.mapData.places[i].id === msg.id) {
            this.selectPlace(this.mapData.places[i], false);
            break;
          }
        }
      } else if (msg.type === 'background') {
        if (this.selectedPlace !== undefined) {
          this.closeSelectedPlace();
        } else if (this.isSearching) {
          this.isSearching = false;
        }
      } else if (msg.type === 'error') {
        this.loadError = '地图画布渲染异常';
      }
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'handleCanvasMessage parse failed: %{private}s', JSON.stringify(err));
    }
  }

  private syncWebCanvas(): void {
    this.canvasBridge.sync(
      this.mapData,
      this.activeCampus,
      this.activeSvgText,
      this.selectedPlace,
      this.currentLocation,
      this.store.activeAccentHex,
      this.detailHeightVp,
      this.pendingFocusPoint,
      this.focusRevision,
      this.isSearching
    );
  }

  private selectPlace(place: CampusMapPlace, needFocus: boolean): void {
    this.selectedPlace = place;
    this.navOptions = CampusMapService.buildNavigationOptions(place);
    this.isSearching = false;
    this.searchKeyword = '';
    this.pendingFocusPoint = undefined;
    if (needFocus) {
      this.focusRevision++;
    }
    if (this.mapData !== undefined) {
      for (let i = 0; i < this.mapData.campuses.length; i++) {
        if (this.mapData.campuses[i].id === place.campusId) {
          void this.switchCampus(this.mapData.campuses[i], true);
          return;
        }
      }
    }
    this.syncWebCanvas();
  }

  private closeSelectedPlace(): void {
    this.selectedPlace = undefined;
    this.navOptions = [];
    this.detailHeightVp = 0;
    this.pendingFocusPoint = undefined;
    this.syncWebCanvas();
  }

  private async handleLocateMe(): Promise<void> {
    if (this.isLocating || this.mapData === undefined) {
      return;
    }
    const ctx: common.UIAbilityContext | undefined = this.getUiAbilityContext();
    if (ctx === undefined) {
      return;
    }
    this.isLocating = true;
    try {
      const res: CampusLocationResult = await CampusMapService.locateOnce(ctx);
      if (!res.ok || res.location === undefined) {
        this.onNotify('定位提示', res.message);
        if (res.needSettings) {
          CampusMapService.openAppLocationSettings(ctx);
        }
        return;
      }
      const loc: CampusMapLocationSnapshot = res.location;
      this.currentLocation = loc;
      CampusMapService.startLocationWatch((next: CampusMapLocationSnapshot) => {
        this.currentLocation = next;
        this.syncWebCanvas();
      });
      const hitCampus: CampusMapCampus | undefined = findCampusAtLocation(this.mapData, loc);
      if (hitCampus === undefined) {
        this.syncWebCanvas();
        this.onNotify('定位成功', '当前位置不在上海大学三校区地图范围内');
        return;
      }
      const gcj = campusMapWgs84ToGcj02(loc.longitude, loc.latitude);
      this.selectedPlace = undefined;
      this.navOptions = [];
      this.isSearching = false;
      this.detailHeightVp = 0;
      this.pendingFocusPoint = projectCoordinateToCampus(hitCampus, gcj);
      this.focusRevision++;
      await this.switchCampus(hitCampus, true);
      this.onNotify(
        hitCampus.name,
        loc.accuracy > 100 ? `已定位（精度约 ${Math.round(loc.accuracy)} 米，仅供参考）` : '已定位到当前位置'
      );
    } finally {
      this.isLocating = false;
    }
  }

  private async handleLaunchNav(opt: CampusMapNavOption): Promise<void> {
    const ctx: common.UIAbilityContext | undefined = this.getUiAbilityContext();
    if (ctx === undefined) {
      return;
    }
    const ok: boolean = await CampusMapService.launchNavigation(ctx, opt);
    if (!ok) {
      this.onNotify('导航拉起失败', `无法打开${opt.label}，请检查应用或浏览器状态`);
    }
  }

  private currentSearchResults(): Array<CampusMapPlace> {
    if (this.mapData === undefined || this.searchKeyword.trim().length === 0) {
      return [];
    }
    return searchCampusPlaces(this.mapData, this.searchKeyword, this.activeCampus?.id ?? 'baoshan');
  }

  build() {
    HdsNavDestination() {
      Stack({ alignContent: Alignment.TopStart }) {
        Web({ src: $rawfile('campus_map/canvas.html'), controller: this.canvasBridge.webController })
          .width('100%')
          .height('100%')
          .backgroundColor(this.activeCampus?.backgroundColor ?? '#EAEADF')
          .javaScriptAccess(true)
          .domStorageAccess(true)
          .fileAccess(true)
          .zoomAccess(false)
          .javaScriptProxy({
            object: this.canvasBridge.jsBridge,
            name: 'ShuyoMap',
            methodList: ['postMessage'],
            controller: this.canvasBridge.webController
          })
          .onLoadIntercept((event) => {
            const url: string = event.data.getRequestUrl();
            return !(url === 'about:blank' || url.indexOf('campus_map/canvas.html') >= 0);
          })
          .onPageEnd(() => {
            if (!this.webReady) {
              this.webReady = true;
              this.canvasBridge.webReady = true;
              this.syncWebCanvas();
            }
          })

        if (this.loadError.length > 0) {
          Column({ space: 10 }) {
            SymbolGlyph($r('sys.symbol.map')).fontSize(36).fontColor([$r('app.color.icon_secondary')])
            Text(this.loadError).fontSize(14).fontColor($r('app.color.text_secondary'))
            Button('重新加载').type(ButtonType.Capsule).backgroundColor(this.store.activeAccentHex)
              .onClick(() => { void this.initMapAssets(); })
          }
          .width('100%').height('100%').justifyContent(FlexAlign.Center).backgroundColor($r('app.color.page_bg'))
        } else if (this.isLoadingAsset || !this.webReady) {
          Column({ space: 8 }) {
            LoadingProgress().width(34).height(34).color(this.store.activeAccentHex)
            Text('正在加载离线矢量校园地图…').fontSize(12).fontColor($r('app.color.text_secondary'))
          }
          .padding({ left: 18, right: 18, top: 12, bottom: 12 }).borderRadius(16)
          .backgroundColor($r('app.color.card_bg')).shadow(CARD_SHADOW)
          .position({ x: '50%', y: '50%' }).markAnchor({ x: '50%', y: '50%' })
        }

        Column() {
          CampusMapTopBar({
            campusNames: this.campusNames,
            selectedCampusIdx: this.selectedCampusIdx,
            accentHex: this.store.activeAccentHex,
            immersiveEnabled: this.store.immersiveEnabled,
            isDark: this.env.isDarkMode,
            searchKeyword: this.searchKeyword,
            isSearching: this.isSearching,
            mapData: this.mapData,
            searchResults: this.currentSearchResults(),
            onSelectCampus: (idx: number) => {
              this.isSearching = false;
              if (this.mapData !== undefined && idx >= 0 && idx < this.mapData.campuses.length) {
                void this.switchCampus(this.mapData.campuses[idx], false);
              }
            },
            onFocusSearch: () => { this.isSearching = true; this.syncWebCanvas(); },
            onChangeKeyword: (val: string) => { this.searchKeyword = val; this.isSearching = true; this.syncWebCanvas(); },
            onSubmitSearch: () => {
              const hits: Array<CampusMapPlace> = this.currentSearchResults();
              if (hits.length > 0) { this.selectPlace(hits[0], true); }
            },
            onCancelSearch: () => { this.searchKeyword = ''; this.isSearching = false; this.syncWebCanvas(); },
            onSelectPlace: (place: CampusMapPlace) => this.selectPlace(place, true)
          })
        }
        .width('100%')
        .padding({ top: this.env.topAvoidPadding + 4, left: this.env.horizontalPadding, right: this.env.horizontalPadding })
        .clip(false)

        if (!this.isSearching) {
          Column({ space: 10 }) {
            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.arrow_clockwise')).fontSize(18).fontColor([$r('app.color.text_primary')])
            }
            .width(44).height(44).backgroundColor($r('app.color.card_bg')).shadow(CARD_SHADOW)
            .onClick(() => {
              this.canvasBridge.loadedCampusId = '';
              this.pendingFocusPoint = undefined;
              this.syncWebCanvas();
            })

            Button({ type: ButtonType.Circle }) {
              if (this.isLocating) {
                LoadingProgress().width(20).height(20).color(this.store.activeAccentHex)
              } else {
                SymbolGlyph($r('sys.symbol.map_badge_local')).fontSize(20)
                  .fontColor([this.currentLocation !== undefined ? this.store.activeAccentHex : $r('app.color.text_primary')])
              }
            }
            .width(44).height(44).backgroundColor($r('app.color.card_bg')).shadow(CARD_SHADOW)
            .onClick(() => { void this.handleLocateMe(); })
          }
          .position({ right: 16, bottom: (this.selectedPlace !== undefined ? this.detailHeightVp : this.env.bottomInsetVp) + 18 })
        }

        if (this.selectedPlace !== undefined && this.mapData !== undefined) {
          Column() {
            CampusMapPlaceSheet({
              place: this.selectedPlace,
              campusName: campusNameById(this.mapData, this.selectedPlace.campusId),
              accentHex: this.store.activeAccentHex,
              bottomInsetVp: this.env.bottomInsetVp,
              navOptions: this.navOptions,
              onClose: () => this.closeSelectedPlace(),
              onLaunchNav: (opt: CampusMapNavOption) => { void this.handleLaunchNav(opt); },
              onHeightMeasured: (h: number) => {
                if (Math.abs(h - this.detailHeightVp) > 1) {
                  this.detailHeightVp = h;
                  this.syncWebCanvas();
                }
              }
            })
          }
          .width('100%').position({ left: 0, bottom: 0 })
        }
      }
      .width('100%').height('100%')
    }
    .titleMode(HdsNavDestinationTitleMode.MINI)
    .hideBackButton(false)
    .backgroundColor(this.activeCampus?.backgroundColor ?? '#EAEADF')
    .titleBar({
      avoidLayoutSafeArea: true,
      padding: { start: LengthMetrics.vp(this.env.horizontalPadding), end: LengthMetrics.vp(this.env.effectiveTitleEndPadding) },
      style: MaterialManager.hdsTitleBarStyle(this.store.materialPreset),
      content: { title: { mainTitle: '校园地图' } }
    })
    .height(LayoutPolicy.matchParent)
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
    .onReady((ctx: NavDestinationContext) => { this.navPathStack = ctx.pathStack; })
    .onBackPressed((): boolean => {
      if (this.isSearching) { this.isSearching = false; this.searchKeyword = ''; this.syncWebCanvas(); return true; }
      if (this.selectedPlace !== undefined) { this.closeSelectedPlace(); return true; }
      this.navPathStack?.pop();
      return true;
    })
  }
}
