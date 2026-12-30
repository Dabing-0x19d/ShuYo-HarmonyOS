import { i18n } from '@kit.LocalizationKit';

export interface LunarDateInfo {
  month: number; // 1..12
  day: number; // 1..30
  monthText: string;
  dayText: string;
  festival: string;
}

export interface HomeGreetingResult {
  greeting: string;
  formattedDate: string;
  lunarLabel: string;
  festivalName: string;
  isFestival: boolean;
}

const LUNAR_MONTH_NAMES: Array<string> = [
  '正月', '二月', '三月', '四月', '五月', '六月',
  '七月', '八月', '九月', '十月', '冬月', '腊月'
];

const LUNAR_DAY_NAMES: Array<string> = [
  '初一', '初二', '初三', '初四', '初五', '初六', '初七', '初八', '初九', '初十',
  '十一', '十二', '十三', '十四', '十五', '十六', '十七', '十八', '十九', '二十',
  '廿一', '廿二', '廿三', '廿四', '廿五', '廿六', '廿七', '廿八', '廿九', '三十'
];

const WEEKDAY_CHARS: Array<string> = ['日', '一', '二', '三', '四', '五', '六'];

const LATE_NIGHT_GREETINGS: Array<string> = [
  '夜深了，记得休息',
  '披星戴月，也别忘了好好睡觉',
  '夜色渐深，明天又是崭新开始'
];

const MORNING_GREETINGS: Array<string> = [
  '早上好，今天也顺利',
  '一日之计在于晨',
  '学习与生活，此刻渐入佳境',
  '早安，有个好心情',
  '保持节奏，灵感正发生'
];

const NOON_GREETINGS: Array<string> = [
  '快到中午啦',
  '忙碌过半，先好好吃顿午餐',
  '停下片刻，稍作休息'
];

const AFTERNOON_GREETINGS: Array<string> = [
  '下午好，保持节奏',
  '下午的悠闲时光～'
];

const EVENING_GREETINGS: Array<string> = [
  '晚上好，今天辛苦了',
  '忙碌一天，晚上放松一下',
  '晚风轻轻，愿你今晚好梦',
  '晚上好～'
];

/**
 * 农历、节气/传统节日及分时段随机问候语工具。
 * 基于 HarmonyOS 原生 @kit.LocalizationKit (`i18n.getCalendar('zh-Hans', 'chinese')`) 实现，
 * 零第三方库依赖，并对齐 ShuYo 的节日诗词与时段问候语池。
 */
export class GreetingLunarHelper {
  private static cachedDayKey: string = '';
  private static cachedPeriod: number = -1;
  private static cachedIsFestival: boolean = false;
  private static cachedGreeting: string = '';

  static getLunarDateInfo(date: Date): LunarDateInfo {
    let month1Based: number = 1;
    let day1Based: number = 1;
    let isChuxi: boolean = false;

    try {
      const cal: i18n.Calendar = i18n.getCalendar('zh-Hans', 'chinese');
      cal.setTime(date);
      month1Based = cal.get('month') + 1;
      day1Based = cal.get('date');

      // 判断除夕：明天为农历正月初一（自动兼容腊月廿九与腊月三十）
      const tomorrow: Date = new Date(date.getTime() + 24 * 60 * 60 * 1000);
      cal.setTime(tomorrow);
      if (cal.get('month') === 0 && cal.get('date') === 1) {
        isChuxi = true;
      }
    } catch (_err) {
      // 极端环境回退为空农历节日
      return {
        month: 0,
        day: 0,
        monthText: '',
        dayText: '',
        festival: ''
      };
    }

    const monthText: string = LUNAR_MONTH_NAMES[Math.max(0, Math.min(11, month1Based - 1))] ?? '';
    const dayText: string = LUNAR_DAY_NAMES[Math.max(0, Math.min(29, day1Based - 1))] ?? '';
    const festival: string = GreetingLunarHelper.detectFestival(date, month1Based, day1Based, isChuxi);

    return {
      month: month1Based,
      day: day1Based,
      monthText: monthText,
      dayText: dayText,
      festival: festival
    };
  }

  private static computeQingmingDay(year: number): number {
    // 2000-2099 年清明节气标准寿星公式（通常为 4 月 4 日或 5 日）
    if (year >= 2000 && year <= 2099) {
      const y: number = year - 2000;
      return Math.floor(y * 0.2422 + 4.81) - Math.floor(y / 4);
    }
    return 4;
  }

  private static detectFestival(date: Date, lunarMonth: number, lunarDay: number, isChuxi: boolean): string {
    if (isChuxi) {
      return '除夕';
    }
    if (lunarMonth === 1 && lunarDay === 1) {
      return '春节';
    }
    if (lunarMonth === 1 && lunarDay === 15) {
      return '元宵节';
    }
    if (lunarMonth === 5 && lunarDay === 5) {
      return '端午节';
    }
    if (lunarMonth === 7 && lunarDay === 7) {
      return '七夕';
    }
    if (lunarMonth === 8 && lunarDay === 15) {
      return '中秋节';
    }
    if (lunarMonth === 9 && lunarDay === 9) {
      return '重阳节';
    }
    if (lunarMonth === 12 && lunarDay === 8) {
      return '腊八节';
    }

    const solarMonth: number = date.getMonth() + 1;
    const solarDay: number = date.getDate();
    if (solarMonth === 4 && solarDay === GreetingLunarHelper.computeQingmingDay(date.getFullYear())) {
      return '清明';
    }
    const key: string = `${solarMonth}-${solarDay}`;
    if (key === '1-1') {
      return '元旦';
    }
    if (key === '2-14') {
      return '情人节';
    }
    if (key === '3-8') {
      return '妇女节';
    }
    if (key === '5-1') {
      return '劳动节';
    }
    if (key === '6-1') {
      return '儿童节';
    }
    if (key === '9-10') {
      return '教师节';
    }
    if (key === '10-1') {
      return '国庆节';
    }
    return '';
  }

  private static specialPoolForFestival(festival: string): Array<string> | undefined {
    if (festival === '除夕') {
      return [
        '冬尽今宵促，年开明日长。',
        '残腊即又尽，东风应渐闻。'
      ];
    }
    if (festival === '春节') {
      return [
        '爆竹声中一岁除，春风送暖入屠苏。',
        '不须迎向东郊去，春在千门万户中。',
        '松竹含新秋，轩窗有余清。',
        '愿得长如此，年年物候新。'
      ];
    }
    if (festival === '元宵节') {
      return [
        '今年元夜时，月与灯依旧。',
        '东风夜放花千树，更吹落、星如雨。'
      ];
    }
    if (festival === '清明') {
      return [
        '寄相思于草木，留期许在心间。',
        '燕子来时新社，梨花落后清明。'
      ];
    }
    if (festival === '端午节') {
      return [
        '端午安康，愿岁岁常欢愉。',
        '彩线轻缠红玉臂，小符斜挂绿云鬟。'
      ];
    }
    if (festival === '七夕') {
      return [
        '卧看牵牛织女星，愿今宵好梦。',
        '金风玉露一相逢，便胜却人间无数。'
      ];
    }
    if (festival === '中秋节') {
      return [
        '但愿人长久，千里共婵娟。',
        '海上生明月，天涯共此时。'
      ];
    }
    if (festival === '重阳节') {
      return [
        '岁岁重阳，今又重阳，愿秋日安康。'
      ];
    }
    if (festival === '腊八节') {
      return [
        '过了腊八就是年，记得喝碗热粥。'
      ];
    }
    if (festival === '元旦') {
      return [
        '新年快乐，愿新岁胜旧年！',
        '元气满满迎接新的一年！'
      ];
    }
    if (festival === '情人节') {
      return [
        '愿你被温柔和快乐包围',
        '今天也要好好爱自己'
      ];
    }
    if (festival === '妇女节') {
      return ['祝你自在明媚，闪闪发光'];
    }
    if (festival === '劳动节') {
      return ['劳动节快乐，愿努力都有收获！'];
    }
    if (festival === '儿童节') {
      return ['儿童节快乐，愿你永远保有童心！'];
    }
    if (festival === '教师节') {
      return ['教师节快乐，为老师送上一份祝福吧！'];
    }
    if (festival === '国庆节') {
      return ['盛世华诞，举国同庆'];
    }
    return undefined;
  }

  private static periodForHour(hour: number): number {
    if (hour < 5 || hour >= 23) {
      return 0; // lateNight
    }
    if (hour < 11) {
      return 1; // morning
    }
    if (hour < 14) {
      return 2; // noon
    }
    if (hour < 18) {
      return 3; // afternoon
    }
    return 4; // evening
  }

  private static poolForPeriod(period: number): Array<string> {
    if (period === 0) {
      return LATE_NIGHT_GREETINGS;
    }
    if (period === 1) {
      return MORNING_GREETINGS;
    }
    if (period === 2) {
      return NOON_GREETINGS;
    }
    if (period === 3) {
      return AFTERNOON_GREETINGS;
    }
    return EVENING_GREETINGS;
  }

  /**
   * 针对长诗词问候语在最靠近中点的中文逗号处折行，适配标题样式大字号排版。
   */
  static formatExpandedGreeting(text: string): string {
    if (text.length <= 12) {
      return text;
    }
    const mid: number = text.length / 2;
    let bestIdx: number = -1;
    let bestDist: number = 999;
    let idx: number = text.indexOf('，');
    while (idx >= 0 && idx < text.length - 1) {
      const dist: number = Math.abs(idx + 1 - mid);
      if (dist < bestDist) {
        bestDist = dist;
        bestIdx = idx;
      }
      idx = text.indexOf('，', idx + 1);
    }
    if (bestIdx < 0) {
      return text;
    }
    return `${text.substring(0, bestIdx + 1)}\n${text.substring(bestIdx + 1)}`;
  }

  static getHomeGreeting(now?: Date): HomeGreetingResult {
    const time: Date = now ?? new Date();
    const dayKey: string = `${time.getFullYear()}-${time.getMonth() + 1}-${time.getDate()}`;
    const period: number = GreetingLunarHelper.periodForHour(time.getHours());
    const lunar: LunarDateInfo = GreetingLunarHelper.getLunarDateInfo(time);
    const specialPool: Array<string> | undefined = lunar.festival.length > 0
      ? GreetingLunarHelper.specialPoolForFestival(lunar.festival)
      : undefined;
    const isFestival: boolean = specialPool !== undefined;

    let greeting: string = '';
    if (
      GreetingLunarHelper.cachedGreeting.length > 0 &&
      GreetingLunarHelper.cachedDayKey === dayKey &&
      (GreetingLunarHelper.cachedIsFestival === isFestival) &&
      (isFestival || GreetingLunarHelper.cachedPeriod === period)
    ) {
      greeting = GreetingLunarHelper.cachedGreeting;
    } else {
      const pool: Array<string> = specialPool ?? GreetingLunarHelper.poolForPeriod(period);
      const pickedIdx: number = Math.floor(Math.random() * pool.length);
      greeting = pool[Math.max(0, Math.min(pool.length - 1, pickedIdx))];
      GreetingLunarHelper.cachedDayKey = dayKey;
      GreetingLunarHelper.cachedPeriod = period;
      GreetingLunarHelper.cachedIsFestival = isFestival;
      GreetingLunarHelper.cachedGreeting = greeting;
    }

    const weekdayChar: string = WEEKDAY_CHARS[time.getDay()] ?? '';
    const formattedDate: string = `${time.getMonth() + 1} 月 ${time.getDate()} 日　星期${weekdayChar}`;
    const lunarLabel: string = lunar.monthText.length > 0
      ? (lunar.festival.length > 0
        ? `${lunar.festival} · 农历${lunar.monthText}${lunar.dayText}`
        : `农历${lunar.monthText}${lunar.dayText}`)
      : lunar.festival;

    return {
      greeting: greeting,
      formattedDate: formattedDate,
      lunarLabel: lunarLabel,
      festivalName: lunar.festival,
      isFestival: isFestival
    };
  }
}
