import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { ShuYoStore } from '../data/ShuYoDemoStore';
import { CampusSystemMode, HomeModuleItem, SavedFriendSchedule } from '../model/ShuYoModels';
import { createDefaultWidgetStyle, WidgetStyleData, WidgetStyleState } from '../widget/model/WidgetStyleConfig';
import { AppNoticePrefsHelper, PREF_NAME } from './AppNoticePrefsHelper';

const KEY_CUSTOM_ACCENT = 'custom_accent_hex';
const KEY_PALETTE_ID = 'palette_id';
const KEY_FAVORITE_COLORS = 'favorite_theme_colors';
const KEY_CAMPUS_SYSTEM = 'campus_system';
const KEY_PREFERRED_CAMPUS = 'preferred_campus_index';
const KEY_CAMPUS_SKY = 'campus_sky_enabled';
const KEY_WEB_VPN = 'web_vpn_enabled';
const KEY_WIDGET_REFRESH = 'widget_refresh_mode';
const KEY_WIDGET_STYLE = 'widget_style_json';
const KEY_EXTRA_PREFS = 'extra_ui_prefs_v1';
const KEY_HOME_MODULES = 'home_modules_v1';
const KEY_SAVED_FRIENDS = 'saved_friend_schedules_v1';
const KEY_COLOR_MODE = 'app_color_mode_v1';

interface SavedExtraPrefs {
  rateScheduleCollapsed?: boolean;
  rateRecentCollapsed?: boolean;
  rateFeaturedCollapsed?: boolean;
  scheduleColorful?: boolean;
  scheduleShowTeacher?: boolean;
  scheduleShowCredit?: boolean;
  scheduleShowNote?: boolean;
  scheduleShowNonCurrentWeek?: boolean;
  scheduleColorSeed?: number;
  progressShowGpa?: boolean;
  progressShowRanking?: boolean;
  startupTabIndex?: number;
  colorModePref?: number;
  customNickname?: string;
  primaryTermKey?: string;
  expandedHomeHeader?: boolean;
  onboardingCompleted?: boolean;
  demoModeEnabled?: boolean;
}

/**
 * 应用外观与偏好持久化服务（@kit.ArkData preferences）：
 * 通知/提醒与推送令牌读写已委托至 AppNoticePrefsHelper。
 */
export class AppPrefsService {
  private static boundContext: common.Context | undefined = undefined;

  static bindContext(ctx: common.Context): void {
    AppPrefsService.boundContext = ctx;
  }

  static str(res: Resource): string {
    const c: common.Context | undefined = AppPrefsService.boundContext;
    if (c === undefined) {
      return '';
    }
    try {
      return c.resourceManager.getStringSync(res.id);
    } catch (_e) {
      return '';
    }
  }

  static fmt(
    res: Resource,
    arg1: string | number,
    arg2?: string | number,
    arg3?: string | number,
    arg4?: string | number
  ): string {
    const c: common.Context | undefined = AppPrefsService.boundContext;
    if (c === undefined) {
      return '';
    }
    try {
      if (arg4 !== undefined && arg3 !== undefined && arg2 !== undefined) {
        return c.resourceManager.getStringSync(res.id, arg1, arg2, arg3, arg4);
      }
      if (arg3 !== undefined && arg2 !== undefined) {
        return c.resourceManager.getStringSync(res.id, arg1, arg2, arg3);
      }
      if (arg2 !== undefined) {
        return c.resourceManager.getStringSync(res.id, arg1, arg2);
      }
      return c.resourceManager.getStringSync(res.id, arg1);
    } catch (_e) {
      return '';
    }
  }

  private static resolveContext(ctx?: common.Context): common.Context | undefined {
    return ctx ?? AppPrefsService.boundContext;
  }

  static applyColorMode(ctx: common.Context | undefined, modePref: number): void {
    const targetCtx: common.Context | undefined = AppPrefsService.resolveContext(ctx);
    if (targetCtx === undefined) {
      return;
    }
    try {
      const mode: ConfigurationConstant.ColorMode = modePref === 1
        ? ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT
        : (modePref === 2
          ? ConfigurationConstant.ColorMode.COLOR_MODE_DARK
          : ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
      targetCtx.getApplicationContext().setColorMode(mode);
    } catch (_e) {
      // ignore
    }
  }

  static readSavedColorModeSync(ctx: common.Context | undefined): number {
    const targetCtx: common.Context | undefined = AppPrefsService.resolveContext(ctx);
    if (targetCtx === undefined) {
      return 0;
    }
    try {
      const pref: preferences.Preferences = preferences.getPreferencesSync(targetCtx, { name: PREF_NAME });
      const val: number = Number(pref.getSync(KEY_COLOR_MODE, 0));
      return val === 1 || val === 2 ? val : 0;
    } catch (_e) {
      return 0;
    }
  }

  static readSavedAccentSync(ctx: common.Context | undefined): string {
    const targetCtx: common.Context | undefined = AppPrefsService.resolveContext(ctx);
    if (targetCtx === undefined) {
      return '';
    }
    try {
      const pref: preferences.Preferences = preferences.getPreferencesSync(targetCtx, { name: PREF_NAME });
      const savedHex: string = String(pref.getSync(KEY_CUSTOM_ACCENT, '')).trim();
      return savedHex.length >= 7 && savedHex.startsWith('#') ? savedHex : '';
    } catch (_e) {
      return '';
    }
  }

  static restoreWidgetStyleSync(ctx: common.Context | undefined, styleState: WidgetStyleState): void {
    const targetCtx: common.Context | undefined = AppPrefsService.resolveContext(ctx);
    if (targetCtx === undefined) {
      return;
    }
    try {
      const pref: preferences.Preferences = preferences.getPreferencesSync(targetCtx, { name: PREF_NAME });
      const raw: string = String(pref.getSync(KEY_WIDGET_STYLE, ''));
      if (raw.length > 2) {
        const parsed: WidgetStyleData = JSON.parse(raw) as WidgetStyleData;
        const def: WidgetStyleData = createDefaultWidgetStyle();
        styleState.applyData({
          showWeekend: typeof parsed.showWeekend === 'boolean' ? parsed.showWeekend : def.showWeekend,
          showNonCurrentWeek: typeof parsed.showNonCurrentWeek === 'boolean'
            ? parsed.showNonCurrentWeek
            : def.showNonCurrentWeek,
          cellHeight: typeof parsed.cellHeight === 'number' ? parsed.cellHeight : def.cellHeight,
          cellRadius: typeof parsed.cellRadius === 'number' ? parsed.cellRadius : def.cellRadius,
          cellBorderWidth: typeof parsed.cellBorderWidth === 'number' ? parsed.cellBorderWidth : def.cellBorderWidth,
          cellOpacity: typeof parsed.cellOpacity === 'number' ? parsed.cellOpacity : def.cellOpacity,
          centerText: typeof parsed.centerText === 'boolean' ? parsed.centerText : def.centerText,
          transparentEmptyCell: typeof parsed.transparentEmptyCell === 'boolean'
            ? parsed.transparentEmptyCell
            : def.transparentEmptyCell,
          bgImageKey: typeof parsed.bgImageKey === 'string' ? parsed.bgImageKey : def.bgImageKey,
          refreshMode: typeof parsed.refreshMode === 'string' ? parsed.refreshMode : def.refreshMode
        });
      }
    } catch (_err) {
      // ignore
    }
  }

  static async saveWidgetStyle(ctx: common.Context | undefined, styleState: WidgetStyleState): Promise<void> {
    const targetCtx: common.Context | undefined = AppPrefsService.resolveContext(ctx);
    if (targetCtx === undefined) {
      return;
    }
    try {
      const pref: preferences.Preferences = preferences.getPreferencesSync(targetCtx, { name: PREF_NAME });
      pref.putSync(KEY_WIDGET_STYLE, JSON.stringify(styleState.toData()));
      pref.putSync(KEY_WIDGET_REFRESH, styleState.refreshMode);
      await pref.flush();
    } catch (_err) {
      // ignore
    }
  }

  static restorePreferencesSync(ctx: common.Context | undefined, store: ShuYoStore): void {
    const targetCtx: common.Context | undefined = AppPrefsService.resolveContext(ctx);
    if (targetCtx === undefined) {
      return;
    }
    try {
      const pref: preferences.Preferences = preferences.getPreferencesSync(targetCtx, { name: PREF_NAME });

      const savedHex: string = String(pref.getSync(KEY_CUSTOM_ACCENT, '')).trim();
      if (savedHex.length >= 7 && savedHex.startsWith('#')) {
        store.customAccentHex = savedHex;
      }

      const savedPalette: string = String(pref.getSync(KEY_PALETTE_ID, store.paletteId)).trim();
      if (savedPalette.length > 0) {
        store.paletteId = savedPalette;
      }

      const savedFavJson: string = String(pref.getSync(KEY_FAVORITE_COLORS, ''));
      if (savedFavJson.length > 2) {
        try {
          const parsed: Object = JSON.parse(savedFavJson) as Object;
          if (Array.isArray(parsed)) {
            const cleaned: Array<string> = [];
            for (let i = 0; i < parsed.length; i++) {
              const item: string = String(parsed[i]).trim();
              if (item.length >= 7 && item.startsWith('#')) {
                cleaned.push(item);
              }
            }
            if (cleaned.length > 0) {
              store.favoriteThemeColors = cleaned;
            }
          }
        } catch (_parseErr) {
          // ignore corrupted favorite list
        }
      }

      const savedSys: string = String(pref.getSync(KEY_CAMPUS_SYSTEM, store.campusSystem));
      if (savedSys === CampusSystemMode.GRADUATE || savedSys === CampusSystemMode.UNDERGRADUATE) {
        store.campusSystem = savedSys as CampusSystemMode;
      }

      const savedCampus: number = Number(pref.getSync(KEY_PREFERRED_CAMPUS, store.preferredCampusIndex));
      if (!isNaN(savedCampus) && savedCampus >= 0 && savedCampus < store.campusNames.length) {
        store.preferredCampusIndex = savedCampus;
        store.classroomCampusIndex = savedCampus;
      }

      store.campusSkyEnabled = Boolean(pref.getSync(KEY_CAMPUS_SKY, store.campusSkyEnabled));
      store.webVpnEnabled = Boolean(pref.getSync(KEY_WEB_VPN, store.webVpnEnabled));
      const savedRefresh: string = String(pref.getSync(KEY_WIDGET_REFRESH, 'auto24h'));
      store.widgetRefreshMode = savedRefresh === 'manual' ? 'manual' : 'auto24h';

      AppNoticePrefsHelper.restoreReminderSettingsSync(targetCtx, pref, store);

      // 恢复课表显示项、学业隐私、启动页、深浅色与首页布局
      const rawExtra: string = String(pref.getSync(KEY_EXTRA_PREFS, ''));
      if (rawExtra.length > 2) {
        try {
          const ex: SavedExtraPrefs = JSON.parse(rawExtra) as SavedExtraPrefs;
          if (typeof ex.rateScheduleCollapsed === 'boolean') {
            store.rateScheduleCollapsed = ex.rateScheduleCollapsed;
          }
          if (typeof ex.rateRecentCollapsed === 'boolean') {
            store.rateRecentCollapsed = ex.rateRecentCollapsed;
          }
          if (typeof ex.rateFeaturedCollapsed === 'boolean') {
            store.rateFeaturedCollapsed = ex.rateFeaturedCollapsed;
          }
          if (typeof ex.scheduleColorful === 'boolean') {
            store.scheduleColorful = ex.scheduleColorful;
          }
          if (typeof ex.scheduleShowTeacher === 'boolean') {
            store.scheduleShowTeacher = ex.scheduleShowTeacher;
          }
          if (typeof ex.scheduleShowCredit === 'boolean') {
            store.scheduleShowCredit = ex.scheduleShowCredit;
          }
          if (typeof ex.scheduleShowNote === 'boolean') {
            store.scheduleShowNote = ex.scheduleShowNote;
          }
          if (typeof ex.scheduleShowNonCurrentWeek === 'boolean') {
            store.scheduleShowNonCurrentWeek = ex.scheduleShowNonCurrentWeek;
          }
          if (typeof ex.scheduleColorSeed === 'number' && !isNaN(ex.scheduleColorSeed)) {
            store.scheduleColorSeed = ex.scheduleColorSeed;
          }
          if (typeof ex.progressShowGpa === 'boolean') {
            store.progressShowGpa = ex.progressShowGpa;
          }
          if (typeof ex.progressShowRanking === 'boolean') {
            store.progressShowRanking = ex.progressShowRanking;
          }
          if (typeof ex.startupTabIndex === 'number' && !isNaN(ex.startupTabIndex)) {
            store.startupTabIndex = Math.max(0, Math.min(4, ex.startupTabIndex));
          }
          if (typeof ex.colorModePref === 'number' && (ex.colorModePref === 0 || ex.colorModePref === 1 || ex.colorModePref === 2)) {
            store.colorModePref = ex.colorModePref;
          }
          if (typeof ex.customNickname === 'string') {
            store.customNickname = ex.customNickname;
          }
          if (typeof ex.primaryTermKey === 'string') {
            store.primaryTermKey = ex.primaryTermKey;
          }
          if (typeof ex.expandedHomeHeader === 'boolean') {
            store.expandedHomeHeader = ex.expandedHomeHeader;
          }
          if (typeof ex.onboardingCompleted === 'boolean') {
            store.onboardingCompleted = ex.onboardingCompleted;
          }
          if (typeof ex.demoModeEnabled === 'boolean' && ex.demoModeEnabled) {
            store.setIndependentDemoMode(true);
          }
        } catch (_exErr) {
          // ignore
        }
      }

      const rawHomeMods: string = String(pref.getSync(KEY_HOME_MODULES, ''));
      if (rawHomeMods.length > 2) {
        try {
          const parsedMods: Object = JSON.parse(rawHomeMods) as Object;
          if (Array.isArray(parsedMods) && parsedMods.length > 0) {
            const cleanedMods: Array<HomeModuleItem> = [];
            for (let i = 0; i < parsedMods.length; i++) {
              const m: Record<string, Object> = parsedMods[i] as Record<string, Object>;
              const id: string = typeof m['id'] === 'string' ? m['id'] as string : '';
              const title: string = typeof m['title'] === 'string' ? m['title'] as string : '';
              const visible: boolean = m['visible'] !== false;
              if (id.length > 0 && title.length > 0) {
                cleanedMods.push({ id: id, title: title, visible: visible });
              }
            }
            if (cleanedMods.length > 0) {
              store.homeModules = cleanedMods;
            }
          }
        } catch (_hmErr) {
          // ignore
        }
      }

      const rawFriends: string = String(pref.getSync(KEY_SAVED_FRIENDS, ''));
      if (rawFriends.length > 2) {
        try {
          const parsedFriends: Object = JSON.parse(rawFriends) as Object;
          if (Array.isArray(parsedFriends)) {
            store.savedFriendSchedules = parsedFriends as Array<SavedFriendSchedule>;
          }
        } catch (_frErr) {
          // ignore
        }
      }

      store.dataRevision++;
    } catch (_err) {
      // ignore
    }
  }

  static async savePreferences(ctx: common.Context | undefined, store: ShuYoStore): Promise<void> {
    const targetCtx: common.Context | undefined = AppPrefsService.resolveContext(ctx);
    if (targetCtx === undefined) {
      return;
    }
    try {
      const pref: preferences.Preferences = preferences.getPreferencesSync(targetCtx, { name: PREF_NAME });
      pref.putSync(KEY_CUSTOM_ACCENT, store.customAccentHex);
      pref.putSync(KEY_PALETTE_ID, store.paletteId);
      pref.putSync(KEY_FAVORITE_COLORS, JSON.stringify(store.favoriteThemeColors));
      pref.putSync(KEY_CAMPUS_SYSTEM, store.campusSystem);
      pref.putSync(KEY_PREFERRED_CAMPUS, store.preferredCampusIndex);
      pref.putSync(KEY_CAMPUS_SKY, store.campusSkyEnabled);
      pref.putSync(KEY_WEB_VPN, store.webVpnEnabled);
      pref.putSync(KEY_WIDGET_REFRESH, store.widgetRefreshMode);
      pref.putSync(KEY_COLOR_MODE, store.colorModePref);
      const extraPayload: SavedExtraPrefs = {
        rateScheduleCollapsed: store.rateScheduleCollapsed,
        rateRecentCollapsed: store.rateRecentCollapsed,
        rateFeaturedCollapsed: store.rateFeaturedCollapsed,
        scheduleColorful: store.scheduleColorful,
        scheduleShowTeacher: store.scheduleShowTeacher,
        scheduleShowCredit: store.scheduleShowCredit,
        scheduleShowNote: store.scheduleShowNote,
        scheduleShowNonCurrentWeek: store.scheduleShowNonCurrentWeek,
        scheduleColorSeed: store.scheduleColorSeed,
        progressShowGpa: store.progressShowGpa,
        progressShowRanking: store.progressShowRanking,
        startupTabIndex: store.startupTabIndex,
        colorModePref: store.colorModePref,
        customNickname: store.customNickname,
        primaryTermKey: store.primaryTermKey,
        expandedHomeHeader: store.expandedHomeHeader,
        onboardingCompleted: store.onboardingCompleted,
        demoModeEnabled: store.demoModeEnabled
      };
      pref.putSync(KEY_EXTRA_PREFS, JSON.stringify(extraPayload));
      pref.putSync(KEY_HOME_MODULES, JSON.stringify(store.homeModules));
      pref.putSync(KEY_SAVED_FRIENDS, JSON.stringify(store.savedFriendSchedules));
      await pref.flush();
    } catch (_err) {
      // ignore
    }
  }

  static getReadAnnouncementIds(ctx?: common.Context): Array<string> {
    return AppNoticePrefsHelper.getReadAnnouncementIds(AppPrefsService.resolveContext(ctx));
  }

  static recomputeUnreadCount(ctx: common.Context | undefined, store: ShuYoStore): void {
    AppNoticePrefsHelper.recomputeUnreadCount(AppPrefsService.resolveContext(ctx), store);
  }

  static restoreNoticeStateSync(ctx: common.Context | undefined, store: ShuYoStore): void {
    AppNoticePrefsHelper.restoreNoticeStateSync(AppPrefsService.resolveContext(ctx), store);
  }

  static async markAnnouncementRead(
    ctx: common.Context | undefined,
    store: ShuYoStore,
    announcementId: string
  ): Promise<void> {
    await AppNoticePrefsHelper.markAnnouncementRead(AppPrefsService.resolveContext(ctx), store, announcementId);
  }

  static async markAllAnnouncementsRead(ctx: common.Context | undefined, store: ShuYoStore): Promise<void> {
    await AppNoticePrefsHelper.markAllAnnouncementsRead(AppPrefsService.resolveContext(ctx), store);
  }

  static async saveFollowedSources(ctx: common.Context | undefined, store: ShuYoStore): Promise<void> {
    await AppNoticePrefsHelper.saveFollowedSources(AppPrefsService.resolveContext(ctx), store);
  }

  static getReadGuideIds(ctx?: common.Context): Array<string> {
    return AppNoticePrefsHelper.getReadGuideIds(AppPrefsService.resolveContext(ctx));
  }

  static async saveReadGuideIds(ctx: common.Context | undefined, ids: Array<string>): Promise<void> {
    await AppNoticePrefsHelper.saveReadGuideIds(AppPrefsService.resolveContext(ctx), ids);
  }

  static async saveReminderSettings(ctx: common.Context | undefined, store: ShuYoStore): Promise<void> {
    await AppNoticePrefsHelper.saveReminderSettings(AppPrefsService.resolveContext(ctx), store);
  }

  static getTrackedAgentReminderIds(ctx?: common.Context): Array<number> {
    return AppNoticePrefsHelper.getTrackedAgentReminderIds(AppPrefsService.resolveContext(ctx));
  }

  static async saveTrackedAgentReminderIds(ctx: common.Context | undefined, ids: Array<number>): Promise<void> {
    await AppNoticePrefsHelper.saveTrackedAgentReminderIds(AppPrefsService.resolveContext(ctx), ids);
  }

  static getNotifiedAnnouncementIds(ctx?: common.Context): Array<string> {
    return AppNoticePrefsHelper.getNotifiedAnnouncementIds(AppPrefsService.resolveContext(ctx));
  }

  static async saveNotifiedAnnouncementIds(ctx: common.Context | undefined, ids: Array<string>): Promise<void> {
    await AppNoticePrefsHelper.saveNotifiedAnnouncementIds(AppPrefsService.resolveContext(ctx), ids);
  }

  static nextLiveViewSequence(ctx?: common.Context): number {
    return AppNoticePrefsHelper.nextLiveViewSequence(AppPrefsService.resolveContext(ctx));
  }

  static getPushTokenSync(ctx?: common.Context): string {
    return AppNoticePrefsHelper.getPushTokenSync(AppPrefsService.resolveContext(ctx));
  }

  static async savePushToken(ctx: common.Context | undefined, token: string): Promise<void> {
    await AppNoticePrefsHelper.savePushToken(AppPrefsService.resolveContext(ctx), token);
  }
}
