import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { fileIo as fs } from '@kit.CoreFileKit';
import { ShuYoStore } from '../data/ShuYoDemoStore';
import { AnnouncementSourceItem } from '../model/ShuYoModels';

export const PREF_NAME: string = 'shuyo_app_prefs_v1';
const KEY_READ_ANNOUNCEMENT_IDS: string = 'read_announcement_ids';
const KEY_FOLLOWED_SOURCES: string = 'followed_announcement_sources';
const KEY_READ_GUIDE_IDS: string = 'read_guide_tip_ids';
const KEY_REMINDER_SETTINGS: string = 'reminder_center_settings_v1';
const KEY_COURSE_REMINDER_IDS: string = 'course_reminder_ids_v1';
const KEY_TRACKED_AGENT_IDS: string = 'tracked_agent_reminder_ids_v1';
const KEY_NOTIFIED_ANN_IDS: string = 'notified_announcement_ids_v1';
const KEY_LIVE_VIEW_SEQ: string = 'live_view_sequence_v1';
const KEY_PUSH_TOKEN: string = 'push_kit_token_v1';
const READ_IDS_FILE: string = 'shuyo_notice_read_v1.json';

export interface SavedReminderSettings {
  agentReminderEnabled: boolean;
  courseLeadMinutes: number;
  reminderSoundMode: number;
  reminderSnoozeMinutes: number;
  libraryReminderEnabled: boolean;
  libraryLeadMinutes: number;
  liveViewEnabled: boolean;
  libraryLiveViewEnabled: boolean;
  liveViewLeadMinutes: number;
  liveViewKeepMinutes: number;
  liveViewCapsuleMode: number;
  announcementNotifyEnabled: boolean;
  urgentNoticeNotifyEnabled: boolean;
  announcementScopeMode: number;
  quietHoursMode: number;
}

/**
 * 通知已读状态、关注来源、提醒设置与推送令牌持久化辅助类。
 */
export class AppNoticePrefsHelper {
  private static readIdsCache: Array<string> | undefined = undefined;

  static readStringArraySync(ctx: common.Context | undefined, key: string): Array<string> {
    if (ctx === undefined) {
      return [];
    }
    try {
      const pref: preferences.Preferences = preferences.getPreferencesSync(ctx, { name: PREF_NAME });
      const raw: string = String(pref.getSync(key, ''));
      if (raw.length > 2) {
        const parsed: Object = JSON.parse(raw) as Object;
        if (Array.isArray(parsed)) {
          const out: Array<string> = [];
          for (let i = 0; i < parsed.length; i++) {
            const s: string = String(parsed[i]).trim();
            if (s.length > 0) {
              out.push(s);
            }
          }
          return out;
        }
      }
    } catch (_e) { /* ignore */ }
    return [];
  }

  static async writeStringArray(ctx: common.Context | undefined, key: string, values: Array<string>): Promise<void> {
    if (ctx === undefined) {
      return;
    }
    try {
      const pref: preferences.Preferences = preferences.getPreferencesSync(ctx, { name: PREF_NAME });
      pref.putSync(key, JSON.stringify(values));
      await pref.flush();
    } catch (_err) { /* ignore */ }
  }

  static restoreReminderSettingsSync(ctx: common.Context, pref: preferences.Preferences, store: ShuYoStore): void {
    const rawReminder: string = String(pref.getSync(KEY_REMINDER_SETTINGS, ''));
    if (rawReminder.length > 2) {
      try {
        const parsed: SavedReminderSettings = JSON.parse(rawReminder) as SavedReminderSettings;
        if (typeof parsed.agentReminderEnabled === 'boolean') { store.agentReminderEnabled = parsed.agentReminderEnabled; }
        if (typeof parsed.courseLeadMinutes === 'number') { store.courseLeadMinutes = parsed.courseLeadMinutes; }
        if (typeof parsed.reminderSoundMode === 'number') { store.reminderSoundMode = parsed.reminderSoundMode; }
        if (typeof parsed.reminderSnoozeMinutes === 'number') { store.reminderSnoozeMinutes = parsed.reminderSnoozeMinutes; }
        if (typeof parsed.libraryReminderEnabled === 'boolean') { store.libraryReminderEnabled = parsed.libraryReminderEnabled; }
        if (typeof parsed.libraryLeadMinutes === 'number') { store.libraryLeadMinutes = parsed.libraryLeadMinutes; }
        if (typeof parsed.liveViewEnabled === 'boolean') { store.liveViewEnabled = parsed.liveViewEnabled; }
        if (typeof parsed.libraryLiveViewEnabled === 'boolean') { store.libraryLiveViewEnabled = parsed.libraryLiveViewEnabled; }
        if (typeof parsed.liveViewLeadMinutes === 'number') { store.liveViewLeadMinutes = parsed.liveViewLeadMinutes; }
        if (typeof parsed.liveViewKeepMinutes === 'number') { store.liveViewKeepMinutes = parsed.liveViewKeepMinutes; }
        if (typeof parsed.liveViewCapsuleMode === 'number') { store.liveViewCapsuleMode = parsed.liveViewCapsuleMode; }
        if (typeof parsed.announcementNotifyEnabled === 'boolean') { store.announcementNotifyEnabled = parsed.announcementNotifyEnabled; }
        if (typeof parsed.urgentNoticeNotifyEnabled === 'boolean') { store.urgentNoticeNotifyEnabled = parsed.urgentNoticeNotifyEnabled; }
        if (typeof parsed.announcementScopeMode === 'number') { store.announcementScopeMode = parsed.announcementScopeMode; }
        if (typeof parsed.quietHoursMode === 'number') { store.quietHoursMode = parsed.quietHoursMode; }
      } catch (_remErr) { /* ignore */ }
    }
    store.courseReminderIds = AppNoticePrefsHelper.readStringArraySync(ctx, KEY_COURSE_REMINDER_IDS);
    store.applySavedCourseReminderIds();
  }

  private static loadReadIdsFromDisk(ctx: common.Context | undefined): Array<string> {
    if (ctx === undefined) {
      return [];
    }
    try {
      const path: string = `${ctx.filesDir}/${READ_IDS_FILE}`;
      if (fs.accessSync(path)) {
        const raw: string = fs.readTextSync(path);
        if (raw.length >= 2) {
          const parsed: Object = JSON.parse(raw) as Object;
          if (Array.isArray(parsed)) {
            const out: Array<string> = [];
            for (let i = 0; i < parsed.length; i++) {
              const s: string = String(parsed[i]).trim();
              if (s.length > 0) {
                out.push(s);
              }
            }
            return out;
          }
        }
      }
    } catch (_e) { /* fallback */ }
    return AppNoticePrefsHelper.readStringArraySync(ctx, KEY_READ_ANNOUNCEMENT_IDS);
  }

  private static saveReadIdsToDisk(ctx: common.Context | undefined, values: Array<string>): void {
    AppNoticePrefsHelper.readIdsCache = values;
    if (ctx === undefined) {
      return;
    }
    try {
      const path: string = `${ctx.filesDir}/${READ_IDS_FILE}`;
      const file: fs.File = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      try {
        fs.writeSync(file.fd, JSON.stringify(values));
      } finally {
        fs.closeSync(file);
      }
    } catch (_err) { /* ignore */ }
  }

  static getReadAnnouncementIds(ctx: common.Context | undefined): Array<string> {
    if (AppNoticePrefsHelper.readIdsCache !== undefined) {
      return AppNoticePrefsHelper.readIdsCache;
    }
    const loaded: Array<string> = AppNoticePrefsHelper.loadReadIdsFromDisk(ctx);
    AppNoticePrefsHelper.readIdsCache = loaded;
    return loaded;
  }

  static recomputeUnreadCount(ctx: common.Context | undefined, store: ShuYoStore): void {
    const readSet: Set<string> = new Set<string>(AppNoticePrefsHelper.getReadAnnouncementIds(ctx));
    const followedIds: Array<string> = store.announcementSources
      .filter((s: AnnouncementSourceItem) => s.followed)
      .map((s: AnnouncementSourceItem) => s.id);
    let unread: number = 0;
    for (let i = 0; i < store.announcements.length; i++) {
      const item = store.announcements[i];
      if (followedIds.indexOf(item.sourceId) >= 0 && !readSet.has(item.id)) {
        unread++;
      }
    }
    store.unreadNoticeCount = unread;
  }

  static restoreNoticeStateSync(ctx: common.Context | undefined, store: ShuYoStore): void {
    if (ctx !== undefined) {
      try {
        const pref: preferences.Preferences = preferences.getPreferencesSync(ctx, { name: PREF_NAME });
        const rawSources: string = String(pref.getSync(KEY_FOLLOWED_SOURCES, ''));
        if (rawSources.length >= 2) {
          const parsed: Object = JSON.parse(rawSources) as Object;
          if (Array.isArray(parsed)) {
            const followedSet: Set<string> = new Set<string>();
            for (let i = 0; i < parsed.length; i++) {
              followedSet.add(String(parsed[i]));
            }
            store.announcementSources = store.announcementSources.map(
              (s: AnnouncementSourceItem): AnnouncementSourceItem => ({
                id: s.id,
                name: s.name,
                followed: followedSet.has(s.id)
              })
            );
          }
        }
      } catch (_e) { /* ignore */ }
    }
    AppNoticePrefsHelper.recomputeUnreadCount(ctx, store);
  }

  static async markAnnouncementRead(ctx: common.Context | undefined, store: ShuYoStore, id: string): Promise<void> {
    if (id.length === 0) {
      return;
    }
    const existing: Array<string> = AppNoticePrefsHelper.getReadAnnouncementIds(ctx);
    if (existing.indexOf(id) < 0) {
      AppNoticePrefsHelper.saveReadIdsToDisk(ctx, [id, ...existing].slice(0, 2000));
    }
    AppNoticePrefsHelper.recomputeUnreadCount(ctx, store);
    store.dataRevision++;
  }

  static async markAllAnnouncementsRead(ctx: common.Context | undefined, store: ShuYoStore): Promise<void> {
    const existing: Array<string> = AppNoticePrefsHelper.getReadAnnouncementIds(ctx);
    const merged: Array<string> = [];
    const seen: Set<string> = new Set<string>();
    for (let i = 0; i < store.announcements.length; i++) {
      const id: string = store.announcements[i].id;
      if (!seen.has(id)) { seen.add(id); merged.push(id); }
    }
    for (let i = 0; i < existing.length; i++) {
      const id: string = existing[i];
      if (!seen.has(id)) { seen.add(id); merged.push(id); }
    }
    AppNoticePrefsHelper.saveReadIdsToDisk(ctx, merged.slice(0, 2000));
    store.unreadNoticeCount = 0;
    store.dataRevision++;
  }

  static async saveFollowedSources(ctx: common.Context | undefined, store: ShuYoStore): Promise<void> {
    const followedIds: Array<string> = store.announcementSources
      .filter((s: AnnouncementSourceItem) => s.followed)
      .map((s: AnnouncementSourceItem) => s.id);
    await AppNoticePrefsHelper.writeStringArray(ctx, KEY_FOLLOWED_SOURCES, followedIds);
    AppNoticePrefsHelper.recomputeUnreadCount(ctx, store);
    store.dataRevision++;
  }

  static getReadGuideIds(ctx: common.Context | undefined): Array<string> {
    return AppNoticePrefsHelper.readStringArraySync(ctx, KEY_READ_GUIDE_IDS);
  }

  static async saveReadGuideIds(ctx: common.Context | undefined, ids: Array<string>): Promise<void> {
    await AppNoticePrefsHelper.writeStringArray(ctx, KEY_READ_GUIDE_IDS, ids);
  }

  static async saveReminderSettings(ctx: common.Context | undefined, store: ShuYoStore): Promise<void> {
    if (ctx === undefined) {
      return;
    }
    try {
      const pref: preferences.Preferences = preferences.getPreferencesSync(ctx, { name: PREF_NAME });
      const payload: SavedReminderSettings = {
        agentReminderEnabled: store.agentReminderEnabled,
        courseLeadMinutes: store.courseLeadMinutes,
        reminderSoundMode: store.reminderSoundMode,
        reminderSnoozeMinutes: store.reminderSnoozeMinutes,
        libraryReminderEnabled: store.libraryReminderEnabled,
        libraryLeadMinutes: store.libraryLeadMinutes,
        liveViewEnabled: store.liveViewEnabled,
        libraryLiveViewEnabled: store.libraryLiveViewEnabled,
        liveViewLeadMinutes: store.liveViewLeadMinutes,
        liveViewKeepMinutes: store.liveViewKeepMinutes,
        liveViewCapsuleMode: store.liveViewCapsuleMode,
        announcementNotifyEnabled: store.announcementNotifyEnabled,
        urgentNoticeNotifyEnabled: store.urgentNoticeNotifyEnabled,
        announcementScopeMode: store.announcementScopeMode,
        quietHoursMode: store.quietHoursMode
      };
      pref.putSync(KEY_REMINDER_SETTINGS, JSON.stringify(payload));
      pref.putSync(KEY_COURSE_REMINDER_IDS, JSON.stringify(store.courseReminderIds));
      await pref.flush();
    } catch (_err) { /* ignore */ }
  }

  static getTrackedAgentReminderIds(ctx: common.Context | undefined): Array<number> {
    const raw: Array<string> = AppNoticePrefsHelper.readStringArraySync(ctx, KEY_TRACKED_AGENT_IDS);
    const out: Array<number> = [];
    for (let i = 0; i < raw.length; i++) {
      const n: number = Number(raw[i]);
      if (!isNaN(n) && n >= 0) { out.push(n); }
    }
    return out;
  }

  static async saveTrackedAgentReminderIds(ctx: common.Context | undefined, ids: Array<number>): Promise<void> {
    await AppNoticePrefsHelper.writeStringArray(ctx, KEY_TRACKED_AGENT_IDS, ids.map((n: number) => String(n)));
  }

  static getNotifiedAnnouncementIds(ctx: common.Context | undefined): Array<string> {
    return AppNoticePrefsHelper.readStringArraySync(ctx, KEY_NOTIFIED_ANN_IDS);
  }

  static async saveNotifiedAnnouncementIds(ctx: common.Context | undefined, ids: Array<string>): Promise<void> {
    await AppNoticePrefsHelper.writeStringArray(ctx, KEY_NOTIFIED_ANN_IDS, ids.slice(0, 500));
  }

  static nextLiveViewSequence(ctx: common.Context | undefined): number {
    let nextSeq: number = Math.floor(Date.now() / 1000) % 1000000;
    if (ctx === undefined) {
      return Math.max(1, nextSeq);
    }
    try {
      const pref: preferences.Preferences = preferences.getPreferencesSync(ctx, { name: PREF_NAME });
      const prev: number = Number(pref.getSync(KEY_LIVE_VIEW_SEQ, 0));
      nextSeq = (!isNaN(prev) && prev > 0) ? prev + 1 : 1;
      pref.putSync(KEY_LIVE_VIEW_SEQ, nextSeq);
      void pref.flush();
    } catch (_err) { /* ignore */ }
    return Math.max(1, nextSeq);
  }

  static getPushTokenSync(ctx: common.Context | undefined): string {
    if (ctx === undefined) { return ''; }
    try {
      const pref: preferences.Preferences = preferences.getPreferencesSync(ctx, { name: PREF_NAME });
      return String(pref.getSync(KEY_PUSH_TOKEN, '')).trim();
    } catch (_err) { return ''; }
  }

  static async savePushToken(ctx: common.Context | undefined, token: string): Promise<void> {
    if (ctx === undefined || token.length === 0) { return; }
    try {
      const pref: preferences.Preferences = preferences.getPreferencesSync(ctx, { name: PREF_NAME });
      pref.putSync(KEY_PUSH_TOKEN, token);
      await pref.flush();
    } catch (_err) { /* ignore */ }
  }
}
