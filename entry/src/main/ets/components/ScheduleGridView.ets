import { CARD_SHADOW, courseAccentColor } from '../common/ShuYoTheme';
import { SHU_SECTION_SLOTS } from '../data/ShuYoFixtureData';
import { CourseSession, SectionTimeSlot } from '../model/ShuYoModels';

interface BandDayColumn {
  colKey: string;
  weekday: number;
  merged: boolean;
  top: CourseSession | undefined;
  topIsNonCurrent: boolean;
  bottom: CourseSession | undefined;
  bottomIsNonCurrent: boolean;
}

interface HalfDayBandRow {
  bandKey: string;
  topLabel: string;
  topTime: string;
  bottomLabel: string;
  bottomTime: string;
  columns: Array<BandDayColumn>;
}

const BAND_PAIRS: Array<Array<number>> = [
  [1, 3], // 上午 1-2 与 3-4
  [5, 7], // 下午 5-6 与 7-8
  [9, 11] // 晚上 9-10 与 11-12
];

/**
 * 公共周课表二维网格组件（周一至周日 × 第1至12节）：
 * - 完整支持多彩显示、随机配色种子、显示教师/学分/备注、显示非本周课程（灰显标注）
 * - 同课程在相邻两小节自动合并为通高色块
 */
@ComponentV2
export struct ScheduleGridView {
  @Param @Require sessions: Array<CourseSession>;
  @Param allTermSessions: Array<CourseSession> = [];
  @Param currentWeek: number = 1;
  @Param isWide: boolean = false;
  @Param accentHex: string = '#1668DC';
  @Param colorful: boolean = true;
  @Param showTeacher: boolean = true;
  @Param showCredit: boolean = false;
  @Param showNote: boolean = false;
  @Param showNonCurrentWeek: boolean = false;
  @Param colorSeed: number = 0;
  @Event onSelectCourse: (course: CourseSession) => void = () => {};

  private readonly weekdayLabels: Array<Resource> = [
    $r('app.string.weekday_mon'),
    $r('app.string.weekday_tue'),
    $r('app.string.weekday_wed'),
    $r('app.string.weekday_thu'),
    $r('app.string.weekday_fri'),
    $r('app.string.weekday_sat'),
    $r('app.string.weekday_sun')
  ];

  private todayDayIndex(): number {
    const d: number = new Date().getDay();
    return d === 0 ? 6 : d - 1;
  }

  private slotHeight(): number {
    return this.isWide ? 96 : 84;
  }

  private slotGap(): number {
    return 6;
  }

  private bandHeight(): number {
    return this.slotHeight() * 2 + this.slotGap();
  }

  private slotRangeText(pairStart: number): string {
    const first: SectionTimeSlot = SHU_SECTION_SLOTS[pairStart - 1];
    const second: SectionTimeSlot = SHU_SECTION_SLOTS[pairStart];
    return `${first.startTime}\n${second.endTime}`;
  }

  private findSessionAt(list: Array<CourseSession>, weekday: number, pairStart: number): CourseSession | undefined {
    for (let i = 0; i < list.length; i++) {
      const s: CourseSession = list[i];
      if (s.weekday === weekday && s.startSection <= pairStart + 1 && s.endSection >= pairStart) {
        return s;
      }
    }
    return undefined;
  }

  private isSameCourse(a: CourseSession | undefined, b: CourseSession | undefined): boolean {
    if (a === undefined || b === undefined) {
      return false;
    }
    if (a.id === b.id) {
      return true;
    }
    return a.courseName === b.courseName &&
      (a.courseCode === b.courseCode || a.location === b.location);
  }

  private blockBgColor(session: CourseSession, isNonCurrent: boolean): string {
    if (isNonCurrent) {
      return '#9CA3AF';
    }
    if (!this.colorful) {
      return this.accentHex;
    }
    return courseAccentColor(session.courseCode || session.courseName, this.colorSeed);
  }

  @Computed
  get bandRows(): Array<HalfDayBandRow> {
    const rows: Array<HalfDayBandRow> = [];
    const cfgSig: string = `${this.colorful ? 1 : 0}${this.showTeacher ? 1 : 0}${this.showCredit ? 1 : 0}${this.showNote ? 1 : 0}${this.showNonCurrentWeek ? 1 : 0}-${this.colorSeed}`;
    for (let b = 0; b < BAND_PAIRS.length; b++) {
      const topStart: number = BAND_PAIRS[b][0];
      const botStart: number = BAND_PAIRS[b][1];
      const cols: Array<BandDayColumn> = [];
      let sig: string = cfgSig;
      for (let wd = 1; wd <= 7; wd++) {
        let topSess: CourseSession | undefined = this.findSessionAt(this.sessions, wd, topStart);
        let topNonCur: boolean = false;
        if (topSess === undefined && this.showNonCurrentWeek && this.allTermSessions.length > 0) {
          topSess = this.findSessionAt(this.allTermSessions, wd, topStart);
          topNonCur = topSess !== undefined;
        }
        let botSess: CourseSession | undefined = this.findSessionAt(this.sessions, wd, botStart);
        let botNonCur: boolean = false;
        if (botSess === undefined && this.showNonCurrentWeek && this.allTermSessions.length > 0) {
          botSess = this.findSessionAt(this.allTermSessions, wd, botStart);
          botNonCur = botSess !== undefined;
        }
        const merged: boolean = topNonCur === botNonCur && this.isSameCourse(topSess, botSess);
        const tId: string = topSess !== undefined ? `${topSess.id}-${topNonCur ? 'n' : 'c'}` : 'e';
        const bId: string = botSess !== undefined ? `${botSess.id}-${botNonCur ? 'n' : 'c'}` : 'e';
        const colKey: string = `${topStart}-${wd}-${merged ? 'M' : 'S'}-${tId}-${bId}-${cfgSig}`;
        sig += `|${colKey}`;
        cols.push({
          colKey: colKey,
          weekday: wd,
          merged: merged,
          top: topSess,
          topIsNonCurrent: topNonCur,
          bottom: botSess,
          bottomIsNonCurrent: botNonCur
        });
      }
      rows.push({
        bandKey: `band-${topStart}-${sig}`,
        topLabel: `${topStart}-${topStart + 1}`,
        topTime: this.slotRangeText(topStart),
        bottomLabel: `${botStart}-${botStart + 1}`,
        bottomTime: this.slotRangeText(botStart),
        columns: cols
      });
    }
    return rows;
  }

  build() {
    Column({ space: this.slotGap() }) {
      Row({ space: 4 }) {
        Text($r('app.string.section_header'))
          .width(this.isWide ? 56 : 42)
          .fontSize(11)
          .fontColor($r('app.color.text_tertiary'))
          .textAlign(TextAlign.Center)

        ForEach(this.weekdayLabels, (dayLabel: Resource, idx: number) => {
          Text(dayLabel)
            .layoutWeight(1)
            .fontSize(this.isWide ? 13 : 12)
            .fontWeight(idx === this.todayDayIndex() ? FontWeight.Bold : FontWeight.Medium)
            .fontColor(idx === this.todayDayIndex() ? this.accentHex : $r('app.color.text_primary'))
            .textAlign(TextAlign.Center)
            .padding({ top: 6, bottom: 6 })
            .borderRadius(10)
            .backgroundColor(idx === this.todayDayIndex() ? $r('app.color.surface_subtle') : Color.Transparent)
        }, (_dayLabel: Resource, idx: number) => `wd-${idx}`)
      }
      .width('100%')

      ForEach(this.bandRows, (band: HalfDayBandRow) => {
        Row({ space: 4 }) {
          Column({ space: this.slotGap() }) {
            Column({ space: 2 }) {
              Text(band.topLabel)
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
              Text(band.topTime)
                .fontSize(9)
                .fontColor($r('app.color.text_tertiary'))
                .textAlign(TextAlign.Center)
            }
            .width('100%')
            .height(this.slotHeight())
            .justifyContent(FlexAlign.Center)

            Column({ space: 2 }) {
              Text(band.bottomLabel)
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
              Text(band.bottomTime)
                .fontSize(9)
                .fontColor($r('app.color.text_tertiary'))
                .textAlign(TextAlign.Center)
            }
            .width('100%')
            .height(this.slotHeight())
            .justifyContent(FlexAlign.Center)
          }
          .width(this.isWide ? 56 : 42)
          .height(this.bandHeight())

          ForEach(band.columns, (col: BandDayColumn) => {
            if (col.merged && col.top !== undefined) {
              this.courseBlockBuilder(col.top, this.bandHeight(), true, col.topIsNonCurrent)
            } else {
              Column({ space: this.slotGap() }) {
                if (col.top !== undefined) {
                  this.courseBlockBuilder(col.top, this.slotHeight(), false, col.topIsNonCurrent)
                } else {
                  this.emptyCellBuilder(this.slotHeight())
                }
                if (col.bottom !== undefined) {
                  this.courseBlockBuilder(col.bottom, this.slotHeight(), false, col.bottomIsNonCurrent)
                } else {
                  this.emptyCellBuilder(this.slotHeight())
                }
              }
              .layoutWeight(1)
              .height(this.bandHeight())
            }
          }, (col: BandDayColumn) => col.colKey)
        }
        .width('100%')
        .height(this.bandHeight())
        .alignItems(VerticalAlign.Top)
      }, (band: HalfDayBandRow) => band.bandKey)
    }
    .width('100%')
    .padding(12)
    .borderRadius($r('app.float.radius_card'))
    .backgroundColor($r('app.color.card_bg'))
    .shadow(CARD_SHADOW)
  }

  @Builder
  private emptyCellBuilder(h: number) {
    Column()
      .width('100%')
      .height(h)
      .borderRadius($r('app.float.radius_chip'))
      .backgroundColor($r('app.color.card_elevated_bg'))
      .opacity(0.65)
  }

  @Builder
  private courseBlockBuilder(session: CourseSession, h: number, isMerged: boolean, isNonCurrent: boolean) {
    Column({ space: 2 }) {
      Text(isNonCurrent ? `[非本周]${session.courseName}` : session.courseName)
        .fontSize(this.isWide ? 12 : 10)
        .fontWeight(FontWeight.Bold)
        .fontColor(Color.White)
        .maxLines(isMerged ? 4 : (this.isWide ? 2 : 3))
        .textOverflow({ overflow: TextOverflow.Ellipsis })

      Column({ space: 1 }) {
        if (session.location.length > 0) {
          Text(session.location)
            .fontSize(this.isWide ? 10 : 8)
            .fontColor('#E6FFFFFF')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }

        if (this.showTeacher && session.teacherName.length > 0) {
          Text(session.teacherName)
            .fontSize(this.isWide ? 9 : 8)
            .fontColor('#CCFFFFFF')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }

        if (this.showCredit && session.credit.length > 0) {
          Text(`${session.credit}学分`)
            .fontSize(this.isWide ? 9 : 7.5)
            .fontColor('#B8FFFFFF')
            .maxLines(1)
        }

        if (this.showNote && session.hoursDetail.length > 0) {
          Text(session.hoursDetail)
            .fontSize(this.isWide ? 8.5 : 7.5)
            .fontColor('#B8FFFFFF')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .alignItems(HorizontalAlign.Start)
    }
    .layoutWeight(isMerged ? 1 : 0)
    .width(isMerged ? undefined : '100%')
    .height(h)
    .padding({ left: 5, right: 4, top: 6, bottom: 5 })
    .borderRadius($r('app.float.radius_chip'))
    .backgroundColor(this.blockBgColor(session, isNonCurrent))
    .opacity(isNonCurrent ? 0.72 : 1)
    .alignItems(HorizontalAlign.Start)
    .justifyContent(FlexAlign.SpaceBetween)
    .onClick(() => this.onSelectCourse(session))
  }
}
