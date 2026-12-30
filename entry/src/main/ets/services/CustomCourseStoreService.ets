import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { ShuYoStore } from '../data/ShuYoDemoStore';
import { CourseSession, TermScheduleBundle } from '../model/ShuYoModels';

const PREF_NAME = 'shuyo_custom_courses_v1';
const KEY_ITEMS = 'items_json';

export interface SavedCustomCourse {
  termKey: string;
  session: CourseSession;
}

export interface WeekSpecResult {
  weeks: Array<number>;
  weeksText: string;
}

/**
 * 自定义课程本地持久化服务：
 * - 独立于教务课表同步保存，重启或刷新教务课表后自动合并保留
 * - 支持新增、编辑、删除与单双周/起止周生成
 */
export class CustomCourseStoreService {
  private static boundCtx: common.Context | undefined = undefined;

  static bindContext(ctx?: common.Context): void {
    if (ctx !== undefined) {
      CustomCourseStoreService.boundCtx = ctx;
    }
  }

  static buildWeekSpec(startWeek: number, endWeek: number, modeIndex: number): WeekSpecResult {
    const s: number = Math.max(1, Math.min(16, Math.min(startWeek, endWeek)));
    const e: number = Math.max(s, Math.min(16, Math.max(startWeek, endWeek)));
    const weeks: Array<number> = [];
    for (let w = s; w <= e; w++) {
      if (modeIndex === 1 && w % 2 === 0) {
        continue;
      }
      if (modeIndex === 2 && w % 2 === 1) {
        continue;
      }
      weeks.push(w);
    }
    if (weeks.length === 0) {
      weeks.push(s);
    }
    const suffix: string = modeIndex === 1 ? '(单)' : (modeIndex === 2 ? '(双)' : '');
    const text: string = s === e ? `第${s}周${suffix}` : `${s}-${e}周${suffix}`;
    return { weeks: weeks, weeksText: text };
  }

  static loadSync(ctx?: common.Context): Array<SavedCustomCourse> {
    const targetCtx: common.Context | undefined = ctx ?? CustomCourseStoreService.boundCtx;
    if (targetCtx !== undefined) {
      CustomCourseStoreService.boundCtx = targetCtx;
    }
    if (targetCtx === undefined) {
      return [];
    }
    try {
      const pref: preferences.Preferences = preferences.getPreferencesSync(targetCtx, { name: PREF_NAME });
      const raw: string = String(pref.getSync(KEY_ITEMS, ''));
      if (raw.length > 2) {
        const parsed: Object = JSON.parse(raw) as Object;
        if (Array.isArray(parsed)) {
          const out: Array<SavedCustomCourse> = [];
          for (let i = 0; i < parsed.length; i++) {
            const entry: SavedCustomCourse = parsed[i] as SavedCustomCourse;
            if (entry !== undefined && entry.session !== undefined &&
              typeof entry.session.id === 'string' && entry.session.id.startsWith('custom-')) {
              out.push(entry);
            }
          }
          return out;
        }
      }
    } catch (_err) {
      // ignore
    }
    return [];
  }

  private static saveSync(ctx: common.Context | undefined, list: Array<SavedCustomCourse>): void {
    const targetCtx: common.Context | undefined = ctx ?? CustomCourseStoreService.boundCtx;
    if (targetCtx !== undefined) {
      CustomCourseStoreService.boundCtx = targetCtx;
    }
    if (targetCtx === undefined) {
      return;
    }
    try {
      const pref: preferences.Preferences = preferences.getPreferencesSync(targetCtx, { name: PREF_NAME });
      pref.putSync(KEY_ITEMS, JSON.stringify(list));
      void pref.flush();
    } catch (_err) {
      // ignore
    }
  }

  static mergeIntoStore(ctx: common.Context | undefined, store: ShuYoStore): void {
    const saved: Array<SavedCustomCourse> = CustomCourseStoreService.loadSync(ctx);
    if (saved.length === 0 || store.scheduleBundles.length === 0) {
      return;
    }
    const nextBundles: Array<TermScheduleBundle> = store.scheduleBundles.map(
      (b: TermScheduleBundle): TermScheduleBundle => ({
        termKey: b.termKey,
        termLabel: b.termLabel,
        studentName: b.studentName,
        studentId: b.studentId,
        majorName: b.majorName,
        sessions: b.sessions.filter((s: CourseSession) => !s.id.startsWith('custom-'))
      })
    );
    const fallbackIdx: number = Math.max(0, Math.min(store.selectedTermIndex, nextBundles.length - 1));
    for (let i = 0; i < saved.length; i++) {
      const item: SavedCustomCourse = saved[i];
      let targetIdx: number = nextBundles.findIndex((b: TermScheduleBundle) => b.termKey === item.termKey);
      if (targetIdx < 0) {
        targetIdx = fallbackIdx;
      }
      nextBundles[targetIdx].sessions.push(item.session);
    }
    store.scheduleBundles = nextBundles;
    store.dataRevision++;
  }

  static listForCurrentBundle(store: ShuYoStore): Array<CourseSession> {
    return store.currentBundle.sessions.filter((s: CourseSession) => s.id.startsWith('custom-'));
  }

  static upsert(
    ctx: common.Context | undefined,
    store: ShuYoStore,
    session: CourseSession,
    termKey: string
  ): void {
    const saved: Array<SavedCustomCourse> = CustomCourseStoreService.loadSync(ctx)
      .filter((it: SavedCustomCourse) => it.session.id !== session.id);
    saved.push({ termKey: termKey, session: session });
    CustomCourseStoreService.saveSync(ctx, saved);
    CustomCourseStoreService.mergeIntoStore(ctx, store);
  }

  static remove(ctx: common.Context | undefined, store: ShuYoStore, courseId: string): void {
    const saved: Array<SavedCustomCourse> = CustomCourseStoreService.loadSync(ctx)
      .filter((it: SavedCustomCourse) => it.session.id !== courseId);
    CustomCourseStoreService.saveSync(ctx, saved);
    store.scheduleBundles = store.scheduleBundles.map(
      (b: TermScheduleBundle): TermScheduleBundle => ({
        termKey: b.termKey,
        termLabel: b.termLabel,
        studentName: b.studentName,
        studentId: b.studentId,
        majorName: b.majorName,
        sessions: b.sessions.filter((s: CourseSession) => s.id !== courseId)
      })
    );
    store.dataRevision++;
  }
}
