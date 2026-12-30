import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';

const WEEK_ANCHOR_PREF = 'shuyo_week_anchor_v1';

interface SavedWeekAnchor {
  anchorWeek: number;
  anchorMondayMs: number;
}

/**
 * 学期教学周推算与用户手动校准工具（对齐 ShuYo ScheduleWeekState）：
 * - 兼容 YYYY:T 与 YYYY-T 两种学期键格式，精确映射上海大学三学期制（秋3 / 冬12 / 春16 / 夏32）
 * - 支持用户将任意周次「设为本周」，持久化 (anchorWeek, anchorMonday) 供主应用与桌面卡片跨周自动递增
 */
export class TermWeekHelper {
  private static anchorCache: Map<string, SavedWeekAnchor> = new Map<string, SavedWeekAnchor>();

  static mondayOfDate(d: Date): Date {
    const local: Date = new Date(d.getFullYear(), d.getMonth(), d.getDate());
    const jsDay: number = local.getDay(); // 0=周日, 1=周一..6=周六
    const offset: number = jsDay === 0 ? -6 : (1 - jsDay);
    return new Date(local.getFullYear(), local.getMonth(), local.getDate() + offset);
  }

  static restoreAnchorsSync(ctx: common.Context | undefined): void {
    if (ctx === undefined) {
      return;
    }
    try {
      const pref: preferences.Preferences = preferences.getPreferencesSync(ctx, { name: WEEK_ANCHOR_PREF });
      const raw: string = String(pref.getSync('anchors_json', ''));
      if (raw.length > 2) {
        const parsed: Object = JSON.parse(raw) as Object;
        if (parsed !== null && typeof parsed === 'object' && !Array.isArray(parsed)) {
          const rec: Record<string, Object> = parsed as Record<string, Object>;
          const keys: Array<string> = Object.keys(rec);
          for (let i = 0; i < keys.length; i++) {
            const k: string = keys[i];
            const v: Record<string, Object> = rec[k] as Record<string, Object>;
            const aw: number = Number(v['anchorWeek']);
            const am: number = Number(v['anchorMondayMs']);
            if (!isNaN(aw) && aw >= 1 && !isNaN(am) && am > 0) {
              TermWeekHelper.anchorCache.set(k, { anchorWeek: aw, anchorMondayMs: am });
            }
          }
        }
      }
    } catch (_e) {
      // ignore
    }
  }

  static saveCurrentWeekAnchor(ctx: common.Context | undefined, termKey: string, currentWeek: number): void {
    const monday: Date = TermWeekHelper.mondayOfDate(new Date());
    TermWeekHelper.anchorCache.set(termKey, {
      anchorWeek: Math.max(1, Math.min(20, currentWeek)),
      anchorMondayMs: monday.getTime()
    });
    if (ctx === undefined) {
      return;
    }
    try {
      const obj: Record<string, SavedWeekAnchor> = {};
      TermWeekHelper.anchorCache.forEach((val: SavedWeekAnchor, key: string) => {
        obj[key] = val;
      });
      const pref: preferences.Preferences = preferences.getPreferencesSync(ctx, { name: WEEK_ANCHOR_PREF });
      pref.putSync('anchors_json', JSON.stringify(obj));
      void pref.flush();
    } catch (_e) {
      // ignore
    }
  }

  /**
   * 根据学期键（如 `2025:3`、`2025:12`、`2025:16`、`2026:3`、`2026:12`）推算开学第一周周一。
   */
  static termStartDate(termKey: string): Date {
    const norm: string = termKey.replace('-', ':').trim();
    const parts: Array<string> = norm.split(':');
    const yearCode: number = parts.length >= 1 ? Number(parts[0]) : 0;
    const termCode: string = parts.length >= 2 ? parts[1] : '';

    // 精确校历基准（上海大学 2024–2027 学年三学期制）
    if (norm === '2025:3') {
      return new Date(2025, 8, 8); // 2025-09-08
    }
    if (norm === '2025:12') {
      return new Date(2025, 11, 1); // 2025-12-01
    }
    if (norm === '2025:16') {
      return new Date(2026, 2, 30); // 2026-03-30
    }
    if (norm === '2025:32') {
      return new Date(2026, 5, 22); // 2026-06-22
    }
    if (norm === '2026:3') {
      return new Date(2026, 8, 7); // 2026-09-07
    }
    if (norm === '2026:12') {
      return new Date(2026, 10, 30); // 2026-11-30
    }
    if (norm === '2026:16') {
      return new Date(2027, 2, 29); // 2027-03-29
    }
    if (norm === '2026:32') {
      return new Date(2027, 5, 21); // 2027-06-21
    }

    if (!isNaN(yearCode) && yearCode >= 2020) {
      if (termCode === '3') {
        return TermWeekHelper.firstMondayOnOrAfter(yearCode, 9, 1);
      }
      if (termCode === '12') {
        return TermWeekHelper.firstMondayOnOrAfter(yearCode, 11, 25);
      }
      if (termCode === '16') {
        return TermWeekHelper.firstMondayOnOrAfter(yearCode + 1, 3, 25);
      }
      if (termCode === '32') {
        return TermWeekHelper.firstMondayOnOrAfter(yearCode + 1, 6, 18);
      }
    }

    const now: Date = new Date();
    const y: number = now.getFullYear();
    const m: number = now.getMonth() + 1;
    if (m >= 9 && m <= 11) {
      return TermWeekHelper.firstMondayOnOrAfter(y, 9, 1);
    }
    if (m === 12 || m <= 2) {
      return TermWeekHelper.firstMondayOnOrAfter(m === 12 ? y : y - 1, 11, 25);
    }
    return TermWeekHelper.firstMondayOnOrAfter(y, 3, 25);
  }

  private static firstMondayOnOrAfter(year: number, month1Based: number, dayOfMonth: number): Date {
    const d: Date = new Date(year, month1Based - 1, dayOfMonth);
    const day: number = d.getDay();
    const offset: number = day === 1 ? 0 : (day === 0 ? 1 : 8 - day);
    return new Date(year, month1Based - 1, dayOfMonth + offset);
  }

  /**
   * 计算当前教学周（优先使用用户手动校准锚点；若超出该学期实际最大有课周则自动定位回第 1 周，避免空白课表）。
   */
  static computeCurrentWeek(termKey: string, maxWeeks: number = 16, actualMaxCourseWeek: number = 0): number {
    const todayMonday: Date = TermWeekHelper.mondayOfDate(new Date());
    const saved: SavedWeekAnchor | undefined = TermWeekHelper.anchorCache.get(termKey);
    if (saved !== undefined) {
      const diffWeeks: number = Math.round((todayMonday.getTime() - saved.anchorMondayMs) / (7 * 24 * 3600 * 1000));
      const computed: number = saved.anchorWeek + diffWeeks;
      return Math.max(1, Math.min(maxWeeks, computed));
    }

    const start: Date = TermWeekHelper.termStartDate(termKey);
    const startMonday: Date = TermWeekHelper.mondayOfDate(start);
    const diffDays: number = Math.floor((todayMonday.getTime() - startMonday.getTime()) / (24 * 3600 * 1000));
    if (diffDays < 0) {
      return 1;
    }
    const rawWeek: number = Math.floor(diffDays / 7) + 1;
    const effectiveLimit: number = actualMaxCourseWeek > 0 ? actualMaxCourseWeek : maxWeeks;
    if (rawWeek > effectiveLimit) {
      return 1;
    }
    return Math.max(1, Math.min(maxWeeks, rawWeek));
  }

  static isTodayInsideTerm(termKey: string, termDurationWeeks: number = 12): boolean {
    const start: Date = TermWeekHelper.termStartDate(termKey);
    const now: Date = new Date();
    const diffDays: number = Math.floor((now.getTime() - start.getTime()) / (24 * 3600 * 1000));
    return diffDays >= -7 && diffDays <= termDurationWeeks * 7;
  }
}
