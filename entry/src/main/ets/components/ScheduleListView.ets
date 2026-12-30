import { CARD_SHADOW, courseAccentColor } from '../common/ShuYoTheme';
import { SHU_SECTION_SLOTS } from '../data/ShuYoDemoStore';
import { CourseSession, SectionTimeSlot } from '../model/ShuYoModels';
import { AppPrefsService } from '../services/AppPrefsService';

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

/**
 * 课程表列表视图组件：仅展示当天（今日）课表。
 */
@ComponentV2
export struct ScheduleListView {
  @Param @Require sessions: Array<CourseSession>;
  @Param @Require accentHex: string;
  @Event onSelectCourse: (session: CourseSession) => void = () => {};

  private todayWeekday(): number {
    const jsDay: number = new Date().getDay();
    return jsDay === 0 ? 7 : jsDay;
  }

  private todaySessions(): Array<CourseSession> {
    const today: number = this.todayWeekday();
    return this.sessions
      .filter((s: CourseSession) => s.weekday === today)
      .sort((a: CourseSession, b: CourseSession) => a.startSection - b.startSection);
  }

  private slotRangeText(course: CourseSession): string {
    const startSlot: SectionTimeSlot | undefined = SHU_SECTION_SLOTS[Math.max(0, course.startSection - 1)];
    const endSlot: SectionTimeSlot | undefined = SHU_SECTION_SLOTS[Math.max(0, course.endSection - 1)];
    const timePart: string = startSlot !== undefined && endSlot !== undefined
      ? `${startSlot.startTime}–${endSlot.endTime}`
      : '';
    return AppPrefsService.fmt($r('app.string.section_time_fmt'), course.startSection, course.endSection, timePart);
  }

  build() {
    Column({ space: 10 }) {
      Row() {
        Text($r('app.string.today_schedule_fmt', WEEKDAY_RES[this.todayWeekday()]))
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
        Blank()
        Text($r('app.string.course_count_fmt', this.todaySessions().length))
          .fontSize(12)
          .fontColor($r('app.color.text_secondary'))
      }
      .width('100%')
      .padding({ left: 4, right: 4 })

      if (this.todaySessions().length === 0) {
        Column({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.calendar_1'))
            .fontSize(36)
            .fontColor([$r('app.color.icon_secondary')])
          Text($r('app.string.no_course_today'))
            .fontSize(14)
            .fontColor($r('app.color.text_secondary'))
        }
        .width('100%')
        .padding(36)
        .borderRadius($r('app.float.radius_card'))
        .backgroundColor($r('app.color.card_bg'))
        .shadow(CARD_SHADOW)
      } else {
        ForEach(this.todaySessions(), (course: CourseSession) => {
          Row({ space: 12 }) {
            Column()
              .width(4)
              .height(44)
              .borderRadius(2)
              .backgroundColor(courseAccentColor(course.courseCode))

            Column({ space: 4 }) {
              Text(course.courseName)
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              Text(`${this.slotRangeText(course)} · ${course.location}`)
                .fontSize(12)
                .fontColor($r('app.color.text_secondary'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)

            Text(course.teacherName)
              .fontSize(12)
              .fontColor(this.accentHex)
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 12, bottom: 12 })
          .borderRadius($r('app.float.radius_card'))
          .backgroundColor($r('app.color.card_bg'))
          .onClick(() => this.onSelectCourse(course))
        }, (course: CourseSession) => `today-${course.id}`)
      }
    }
    .width('100%')
  }
}
