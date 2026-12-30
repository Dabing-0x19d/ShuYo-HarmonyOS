import { CARD_SHADOW } from '../common/ShuYoTheme';
import { SHU_SECTION_SLOTS } from '../data/ShuYoFixtureData';
import { ClassroomCourseEntry, ClassroomItem, SectionTimeSlot } from '../model/ShuYoModels';

@ComponentV2
export struct ClassroomDetailSheetContent {
  @Param @Require classroom: ClassroomItem;
  @Param accentHex: string = '#1668DC';

  build() {
    Scroll() {
      Column({ space: 14 }) {
        Row() {
          Column({ space: 4 }) {
            Text(this.classroom.roomName)
              .fontSize(22)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_primary'))
            Text(`${this.classroom.campusName} · ${this.classroom.buildingName} · ${this.classroom.floorName}`)
              .fontSize(13)
              .fontColor($r('app.color.text_secondary'))
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          Column({ space: 2 }) {
            Text(this.classroom.roomType)
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.accentHex)
            Text($r('app.string.seat_count_fmt', this.classroom.seats))
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
          }
          .padding({ left: 12, right: 12, top: 8, bottom: 8 })
          .borderRadius(14)
          .backgroundColor($r('app.color.surface_subtle'))
        }
        .width('100%')
        .padding(16)
        .borderRadius($r('app.float.radius_card'))
        .backgroundColor($r('app.color.sheet_card_bg'))
        .shadow(CARD_SHADOW)

        if (this.classroom.courses !== undefined && this.classroom.courses.length > 0) {
          Text(`当日排课安排（${this.classroom.courses.length} 门）`)
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
            .width('100%')

          Column({ space: 8 }) {
            ForEach(this.classroom.courses, (c: ClassroomCourseEntry, idx: number) => {
              Row({ space: 10 }) {
                Text(`第${c.startSection}-${c.endSection}节`)
                  .fontSize(12)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.accentHex)
                  .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                  .borderRadius(8)
                  .backgroundColor($r('app.color.surface_subtle'))

                Column({ space: 2 }) {
                  Text(c.courseName)
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.text_primary'))
                  if (c.teacherName.length > 0 || c.weeksText.length > 0) {
                    Text(`${c.teacherName}${c.teacherName.length > 0 && c.weeksText.length > 0 ? ' · ' : ''}${c.weeksText}`)
                      .fontSize(11.5)
                      .fontColor($r('app.color.text_secondary'))
                  }
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
              }
              .width('100%')
              .padding(12)
              .borderRadius(12)
              .backgroundColor($r('app.color.sheet_card_bg'))
            }, (c: ClassroomCourseEntry, idx: number) => `cc-${idx}-${c.startSection}-${c.courseName}`)
          }
          .width('100%')
        }

        Text($r('app.string.classroom_12_periods'))
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .width('100%')

        GridRow({ columns: 3, gutter: { x: 8, y: 8 } }) {
          ForEach(SHU_SECTION_SLOTS, (slot: SectionTimeSlot) => {
            GridCol() {
              Column({ space: 4 }) {
                Text($r('app.string.section_single_fmt', slot.index))
                  .fontSize(13)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.classroom.occupiedSections.indexOf(slot.index) >= 0
                    ? $r('app.color.text_tertiary')
                    : '#0D9488')
                Text(`${slot.startTime}-${slot.endTime}`)
                  .fontSize(10)
                  .fontColor($r('app.color.text_secondary'))
                Text(this.classroom.occupiedSections.indexOf(slot.index) >= 0
                  ? $r('app.string.classroom_status_occupied')
                  : $r('app.string.classroom_status_free'))
                  .fontSize(11)
                  .fontColor(this.classroom.occupiedSections.indexOf(slot.index) >= 0
                    ? $r('app.color.text_tertiary')
                    : '#0D9488')
              }
              .width('100%')
              .padding({ top: 10, bottom: 10, left: 6, right: 6 })
              .borderRadius(12)
              .backgroundColor($r('app.color.sheet_card_bg'))
            }
          }, (slot: SectionTimeSlot) => `slot-${slot.index}`)
        }
        .width('100%')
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
}
