import { MaterialManager } from '../common/MaterialManager';
import { CARD_SHADOW, courseAccentColor } from '../common/ShuYoTheme';
import { SHU_SECTION_SLOTS } from '../data/ShuYoFixtureData';
import { CourseSession, SectionTimeSlot } from '../model/ShuYoModels';
import { AppPrefsService } from '../services/AppPrefsService';

@ComponentV2
export struct CourseDetailSheetContent {
  @Param @Require session: CourseSession;
  @Param accentHex: string = '#1668DC';
  @Param immersiveEnabled: boolean = true;
  @Param showRateButton: boolean = true;
  @Event onToggleReminder: (courseId: string) => void = () => {};
  @Event onOpenRate: (courseCode: string, courseName: string) => void = () => {};

  private timeSpanText(): string {
    const startSlot: SectionTimeSlot = SHU_SECTION_SLOTS[Math.max(0, this.session.startSection - 1)];
    const endSlot: SectionTimeSlot = SHU_SECTION_SLOTS[Math.min(11, this.session.endSection - 1)];
    return AppPrefsService.fmt(
      $r('app.string.section_span_fmt'),
      this.session.startSection,
      this.session.endSection,
      startSlot.startTime,
      endSlot.endTime
    );
  }

  private weekdayName(): string {
    const keys: Array<Resource> = [
      $r('app.string.weekday_full_mon'),
      $r('app.string.weekday_full_mon'),
      $r('app.string.weekday_full_tue'),
      $r('app.string.weekday_full_wed'),
      $r('app.string.weekday_full_thu'),
      $r('app.string.weekday_full_fri'),
      $r('app.string.weekday_full_sat'),
      $r('app.string.weekday_full_sun')
    ];
    return AppPrefsService.str(keys[this.session.weekday] ?? keys[1]);
  }

  build() {
    Scroll() {
      Column({ space: 14 }) {
        // 课程头卡片
        Row({ space: 12 }) {
          Column()
            .width(6)
            .height(48)
            .borderRadius(3)
            .backgroundColor(courseAccentColor(this.session.courseCode))

          Column({ space: 4 }) {
            Text(this.session.courseName)
              .fontSize(19)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_primary'))
            Text($r('app.string.course_detail_meta_fmt', this.session.courseCode, this.session.credit, this.session.campus))
              .fontSize(13)
              .fontColor($r('app.color.text_secondary'))
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
        }
        .width('100%')
        .padding(14)
        .borderRadius($r('app.float.radius_card'))
        .backgroundColor($r('app.color.sheet_card_bg'))
        .shadow(CARD_SHADOW)

        // 详细信息列表
        Column({ space: 10 }) {
          this.infoRow($r('app.string.course_detail_teacher'), this.session.teacherName)
          this.infoRow($r('app.string.course_detail_room'), `${this.session.location}（${this.session.building}）`)
          this.infoRow($r('app.string.course_detail_time'), `${this.weekdayName()} ${this.timeSpanText()}`)
          this.infoRow($r('app.string.course_detail_weeks'), this.session.weeksText)
          this.infoRow($r('app.string.course_detail_hours'), this.session.hoursDetail)
        }
        .width('100%')
        .padding(16)
        .borderRadius($r('app.float.radius_card'))
        .backgroundColor($r('app.color.sheet_card_bg'))
        .shadow(CARD_SHADOW)

        // 上课提醒 Toggle（全页支持沉浸光感）
        Row() {
          Column({ space: 2 }) {
            Text($r('app.string.course_detail_reminder'))
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
            Text($r('app.string.course_detail_reminder_desc'))
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          Toggle({ type: ToggleType.Switch, isOn: this.session.reminderEnabled })
            .selectedColor(this.accentHex)
            .onChange(() => this.onToggleReminder(this.session.id))
            .systemMaterial(MaterialManager.controlMaterial(this.immersiveEnabled))
        }
        .width('100%')
        .padding(16)
        .borderRadius($r('app.float.radius_card'))
        .backgroundColor($r('app.color.sheet_card_bg'))
        .shadow(CARD_SHADOW)

        if (this.showRateButton) {
          Button($r('app.string.course_detail_view_rate'))
            .width('100%')
            .height(44)
            .borderRadius(22)
            .backgroundColor(this.accentHex)
            .fontColor(Color.White)
            .fontWeight(FontWeight.Medium)
            .onClick(() => this.onOpenRate(this.session.courseCode, this.session.courseName))
        }
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 4, bottom: 28 })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .nestedScroll({
      scrollForward: NestedScrollMode.PARENT_FIRST,
      scrollBackward: NestedScrollMode.SELF_FIRST
    })
  }

  @Builder
  private infoRow(label: ResourceStr, value: string) {
    Row() {
      Text(label)
        .fontSize(13)
        .fontColor($r('app.color.text_secondary'))
        .width(76)
      Text(value)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .layoutWeight(1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }
}
