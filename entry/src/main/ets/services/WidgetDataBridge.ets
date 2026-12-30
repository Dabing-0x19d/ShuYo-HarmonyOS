import { common } from '@kit.AbilityKit';
import { AppStorageV2 } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { formBindingData, formProvider } from '@kit.FormKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { TermWeekHelper } from '../common/TermWeekHelper';
import { ShuYoStore } from '../data/ShuYoDemoStore';
import { createDemoScheduleBundles } from '../data/ShuYoFixtureData';
import { CourseSession, TermScheduleBundle } from '../model/ShuYoModels';
import {
  DayCardCourseItem,
  DayCardPayload,
  FORM_NAME_DAY,
  FORM_NAME_WEEK,
  UnifiedCardPayload,
  WeekCardPayload
} from '../widget/model/WidgetModels';
import {
  createDefaultWidgetStyle,
  WIDGET_STYLE_KEY,
  WidgetStyleData,
  WidgetStyleState
} from '../widget/model/WidgetStyleConfig';
import { AppPrefsService } from './AppPrefsService';
import { WidgetImageService } from './WidgetImageService';
import { WidgetPayloadBuilder } from './WidgetPayloadBuilder';

const DOMAIN = 0x0000;
const TAG = 'WidgetDataBridge';
const SNAPSHOT_FILE = 'shuyo_widget_snapshot_v1.json';
const REGISTRY_FILE = 'shuyo_widget_registry_v1.json';
const WEEKDAY_RES: Array<Resource> = [
  $r('app.string.weekday_mon'),
  $r('app.string.weekday_mon'),
  $r('app.string.weekday_tue'),
  $r('app.string.weekday_wed'),
  $r('app.string.weekday_thu'),
  $r('app.string.weekday_fri'),
  $r('app.string.weekday_sat'),
  $r('app.string.weekday_sun')
];
const BAND_PAIR_GROUPS: Array<Array<number>> = [[1, 3], [5, 7], [9, 11]];

export interface WidgetSnapshotData {
  accentHex: string;
  termKey?: string;
  termLabel: string;
  selectedWeek: number;
  weekPinnedManually?: boolean;
  refreshMode?: string;
  manualRefreshAt?: number;
  style?: WidgetStyleData;
  sessions: Array<CourseSession>;
}

export interface RegisteredFormMeta {
  formId: string;
  formName: string;
  dimension: number;
}

export interface BuiltFormBinding {
  binding: formBindingData.FormBindingData;
  openFile?: fs.File;
}

/**
 * 主应用与桌面卡片跨进程数据桥：
 * - 持久化课表、主题色与全部卡片外观配置（周末、非本周、格子高度/半径/边框、居中、背景图）
 * - 构建 FormBindingData 并按官方规范挂载 formImages fd（memory://）
 */
export class WidgetDataBridge {
  private static writeJsonFile(ctx: common.Context, fileName: string, content: string): void {
    try {
      const path: string = `${ctx.filesDir}/${fileName}`;
      const file: fs.File = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      try {
        fs.writeSync(file.fd, content);
      } finally {
        fs.closeSync(file);
      }
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'writeJsonFile %{private}s failed: %{private}s', fileName, JSON.stringify(err));
    }
  }

  private static readJsonFile(ctx: common.Context, fileName: string): string {
    try {
      const path: string = `${ctx.filesDir}/${fileName}`;
      if (!fs.accessSync(path)) {
        return '';
      }
      return fs.readTextSync(path);
    } catch (_err) {
      return '';
    }
  }

  private static resolveCurrentStyle(explicitStyle?: WidgetStyleData): WidgetStyleData {
    if (explicitStyle !== undefined) {
      return explicitStyle;
    }
    try {
      const connected: WidgetStyleState = AppStorageV2.connect(
        WidgetStyleState,
        WIDGET_STYLE_KEY,
        () => new WidgetStyleState()
      ) as WidgetStyleState;
      return connected.toData();
    } catch (_e) {
      return createDefaultWidgetStyle();
    }
  }

  static saveSnapshotFromStore(
    ctx: common.Context | undefined,
    store: ShuYoStore,
    isManualTrigger: boolean = false,
    explicitStyle?: WidgetStyleData
  ): void {
    if (ctx === undefined) {
      return;
    }
    const styleData: WidgetStyleData = WidgetDataBridge.resolveCurrentStyle(explicitStyle);
    const bundle: TermScheduleBundle = store.currentBundle;
    const snap: WidgetSnapshotData = {
      accentHex: store.activeAccentHex,
      termKey: bundle.termKey,
      termLabel: bundle.termLabel,
      selectedWeek: store.selectedWeek,
      refreshMode: styleData.refreshMode,
      manualRefreshAt: isManualTrigger ? Date.now() : 0,
      style: styleData,
      sessions: bundle.sessions
    };
    WidgetDataBridge.writeJsonFile(ctx, SNAPSHOT_FILE, JSON.stringify(snap));
  }

  static syncSnapshotAndReloadForms(
    ctx: common.Context | undefined,
    store: ShuYoStore,
    forceManual: boolean = false,
    explicitStyle?: WidgetStyleData
  ): void {
    if (ctx === undefined) {
      return;
    }
    const styleData: WidgetStyleData = WidgetDataBridge.resolveCurrentStyle(explicitStyle);
    WidgetDataBridge.saveSnapshotFromStore(ctx, store, forceManual, styleData);
    if (!forceManual && styleData.refreshMode === 'manual') {
      return;
    }
    // 1. 直接向已注册的每个桌面卡片 formId 推送最新 FormBindingData（立即生效）
    const registry: Array<RegisteredFormMeta> = WidgetDataBridge.loadRegistry(ctx);
    for (let i = 0; i < registry.length; i++) {
      const meta: RegisteredFormMeta = registry[i];
      void WidgetDataBridge.pushUpdateToSingleForm(ctx, meta);
    }
    // 2. 同时触发 reloadAllForms 作为兜底刷新
    try {
      const uiCtx: common.UIAbilityContext = ctx as common.UIAbilityContext;
      formProvider.reloadAllForms(uiCtx).catch((err: BusinessError) => {
        hilog.warn(DOMAIN, TAG, 'reloadAllForms skipped: %{private}d %{private}s', err.code, err.message);
      });
    } catch (_e) {
      // ignore on unsupported context
    }
  }

  private static async pushUpdateToSingleForm(ctx: common.Context, meta: RegisteredFormMeta): Promise<void> {
    const built: BuiltFormBinding = WidgetDataBridge.buildBindingDataForForm(ctx, meta.formName, meta.dimension);
    try {
      await formProvider.updateForm(meta.formId, built.binding);
    } catch (err) {
      const e: BusinessError = err as BusinessError;
      hilog.warn(DOMAIN, TAG, 'updateForm failed id=%{private}s code=%{private}d', meta.formId, e.code);
      if (e.code === 16501001) {
        WidgetDataBridge.unregisterForm(ctx, meta.formId);
      }
    } finally {
      if (built.openFile !== undefined) {
        try {
          fs.closeSync(built.openFile);
        } catch (_e) {
          // ignore
        }
      }
    }
  }

  static shouldAllowScheduledUpdate(ctx: common.Context): boolean {
    const snap: WidgetSnapshotData = WidgetDataBridge.loadSnapshot(ctx);
    const mode: string = snap.style?.refreshMode ?? snap.refreshMode ?? 'auto24h';
    if (mode === 'manual') {
      const manualAt: number = snap.manualRefreshAt ?? 0;
      return manualAt > 0 && Math.abs(Date.now() - manualAt) < 15000;
    }
    return true;
  }

  static loadSnapshot(ctx: common.Context): WidgetSnapshotData {
    const raw: string = WidgetDataBridge.readJsonFile(ctx, SNAPSHOT_FILE);
    if (raw.length > 2) {
      try {
        const parsed: WidgetSnapshotData = JSON.parse(raw) as WidgetSnapshotData;
        if (parsed !== undefined && Array.isArray(parsed.sessions) && parsed.termLabel.length > 0) {
          return parsed;
        }
      } catch (_e) {
        // fallback below
      }
    }
    const demoBundles: Array<TermScheduleBundle> = createDemoScheduleBundles('用户1', '00000001');
    const first: TermScheduleBundle = demoBundles[0];
    const savedAccent: string = AppPrefsService.readSavedAccentSync(ctx);
    return {
      accentHex: savedAccent.length >= 7 ? savedAccent : '#1668DC',
      termKey: first.termKey,
      termLabel: first.termLabel,
      selectedWeek: TermWeekHelper.computeCurrentWeek(first.termKey),
      style: createDefaultWidgetStyle(),
      sessions: first.sessions
    };
  }

  static registerForm(ctx: common.Context, formId: string, formName: string, dimension: number): void {
    const list: Array<RegisteredFormMeta> = WidgetDataBridge.loadRegistry(ctx);
    const filtered: Array<RegisteredFormMeta> = list.filter((m: RegisteredFormMeta) => m.formId !== formId);
    filtered.push({ formId: formId, formName: formName, dimension: dimension });
    WidgetDataBridge.writeJsonFile(ctx, REGISTRY_FILE, JSON.stringify(filtered));
  }

  static unregisterForm(ctx: common.Context, formId: string): void {
    const list: Array<RegisteredFormMeta> = WidgetDataBridge.loadRegistry(ctx);
    const filtered: Array<RegisteredFormMeta> = list.filter((m: RegisteredFormMeta) => m.formId !== formId);
    WidgetDataBridge.writeJsonFile(ctx, REGISTRY_FILE, JSON.stringify(filtered));
  }

  static findFormMeta(ctx: common.Context, formId: string): RegisteredFormMeta | undefined {
    const list: Array<RegisteredFormMeta> = WidgetDataBridge.loadRegistry(ctx);
    for (let i = 0; i < list.length; i++) {
      if (list[i].formId === formId) {
        return list[i];
      }
    }
    return undefined;
  }

  private static loadRegistry(ctx: common.Context): Array<RegisteredFormMeta> {
    const raw: string = WidgetDataBridge.readJsonFile(ctx, REGISTRY_FILE);
    if (raw.length > 2) {
      try {
        const arr: Object = JSON.parse(raw) as Object;
        if (Array.isArray(arr)) {
          return arr as Array<RegisteredFormMeta>;
        }
      } catch (_e) {
        // ignore
      }
    }
    return [];
  }

  private static todayWeekday(): number {
    const d: number = new Date().getDay();
    return d === 0 ? 7 : d;
  }

  private static formatDateShort(): string {
    const now: Date = new Date();
    return `${now.getMonth() + 1}/${now.getDate()}`;
  }

  private static weekSessions(snap: WidgetSnapshotData): Array<CourseSession> {
    return snap.sessions.filter((s: CourseSession) => s.weeks.indexOf(snap.selectedWeek) >= 0);
  }

  static buildBindingDataForForm(ctx: common.Context, formName: string, dimension: number): BuiltFormBinding {
    const snap: WidgetSnapshotData = WidgetDataBridge.loadSnapshot(ctx);
    const style: WidgetStyleData = snap.style ?? createDefaultWidgetStyle();
    const weekList: Array<CourseSession> = WidgetDataBridge.weekSessions(snap);
    const today: number = WidgetDataBridge.todayWeekday();
    const dateShort: string = WidgetDataBridge.formatDateShort();

    let openFile: fs.File | undefined = undefined;
    let hasBgImage: boolean = false;
    let bgImgName: string = '';
    let formImages: Record<string, number> | undefined = undefined;

    if (style.bgImageKey.length > 0 && WidgetImageService.hasBgImageFile(ctx)) {
      try {
        openFile = fs.openSync(WidgetImageService.bgFilePath(ctx), fs.OpenMode.READ_ONLY);
        bgImgName = style.bgImageKey;
        const map: Record<string, number> = {};
        map[bgImgName] = openFile.fd;
        formImages = map;
        hasBgImage = true;
      } catch (err) {
        hilog.warn(DOMAIN, TAG, 'open bg image failed: %{private}s', JSON.stringify(err));
      }
    }

    if (formName === FORM_NAME_WEEK) {
      const payload: WeekCardPayload = {
        accentHex: snap.accentHex,
        termLabel: snap.termLabel,
        weekNumber: snap.selectedWeek,
        weekLabel: AppPrefsService.fmt($r('app.string.week_num_fmt'), snap.selectedWeek),
        todayWeekday: today,
        weekCourseCount: weekList.length,
        dimension: dimension > 0 ? dimension : 7,
        showWeekend: style.showWeekend,
        cellHeight: style.cellHeight,
        cellRadius: style.cellRadius,
        cellBorderWidth: style.cellBorderWidth,
        cellOpacity: typeof style.cellOpacity === 'number' ? style.cellOpacity : 1.0,
        centerText: style.centerText,
        transparentEmptyCell: style.transparentEmptyCell,
        hasBgImage: hasBgImage,
        bgImgName: bgImgName,
        formImages: formImages,
        gridRows: WidgetPayloadBuilder.buildGridRows(
          snap.sessions,
          weekList,
          style.showWeekend,
          style.showNonCurrentWeek
        )
      };
      return { binding: formBindingData.createFormBindingData(payload), openFile: openFile };
    }

    if (formName === FORM_NAME_DAY) {
      const items: Array<DayCardCourseItem> = WidgetPayloadBuilder.buildDayItems(weekList, today);
      const todayWdName: string = AppPrefsService.str(WEEKDAY_RES[today] ?? WEEKDAY_RES[1]);
      const payload: DayCardPayload = {
        accentHex: snap.accentHex,
        termLabel: snap.termLabel,
        weekLabel: AppPrefsService.fmt($r('app.string.week_num_fmt'), snap.selectedWeek),
        todayHeader: AppPrefsService.fmt($r('app.string.widget_today_header_fmt'), todayWdName),
        dateShort: dateShort,
        courseCountText: AppPrefsService.fmt($r('app.string.course_count_fmt'), items.length),
        dimension: dimension > 0 ? dimension : 3,
        cellHeight: style.cellHeight,
        cellRadius: style.cellRadius,
        cellBorderWidth: style.cellBorderWidth,
        cellOpacity: typeof style.cellOpacity === 'number' ? style.cellOpacity : 1.0,
        centerText: style.centerText,
        hasBgImage: hasBgImage,
        bgImgName: bgImgName,
        formImages: formImages,
        dayItems: items
      };
      return { binding: formBindingData.createFormBindingData(payload), openFile: openFile };
    }

    const dayItems: Array<DayCardCourseItem> = WidgetPayloadBuilder.buildDayItems(weekList, today);
    const todayWdName: string = AppPrefsService.str(WEEKDAY_RES[today] ?? WEEKDAY_RES[1]);
    const unified: UnifiedCardPayload = {
      accentHex: snap.accentHex,
      termLabel: snap.termLabel,
      weekNumber: snap.selectedWeek,
      weekLabel: AppPrefsService.fmt($r('app.string.week_num_fmt'), snap.selectedWeek),
      todayWeekday: today,
      todayHeader: AppPrefsService.fmt($r('app.string.widget_today_header_fmt'), todayWdName),
      dateShort: dateShort,
      courseCountText: AppPrefsService.fmt($r('app.string.course_count_fmt'), dayItems.length),
      weekCourseCount: weekList.length,
      dimension: dimension > 0 ? dimension : 3,
      showWeekend: style.showWeekend,
      cellHeight: style.cellHeight,
      cellRadius: style.cellRadius,
      cellBorderWidth: style.cellBorderWidth,
      cellOpacity: typeof style.cellOpacity === 'number' ? style.cellOpacity : 1.0,
      centerText: style.centerText,
      transparentEmptyCell: style.transparentEmptyCell,
      hasBgImage: hasBgImage,
      bgImgName: bgImgName,
      formImages: formImages,
      dayItems: dayItems,
      gridRows: WidgetPayloadBuilder.buildGridRows(
        snap.sessions,
        weekList,
        style.showWeekend,
        style.showNonCurrentWeek
      )
    };
    return { binding: formBindingData.createFormBindingData(unified), openFile: openFile };
  }
}
