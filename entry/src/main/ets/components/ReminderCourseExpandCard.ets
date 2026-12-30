import { MaterialManager } from '../common/MaterialManager';
import { CARD_SHADOW, courseAccentColor } from '../common/ShuYoTheme';
import { SHU_SECTION_SLOTS, ShuYoStore } from '../data/ShuYoDemoStore';
import { CourseSession, SectionTimeSlot } from '../model/ShuYoModels';
import { ReminderService } from '../services/ReminderService';

const WEEKDAY_NAMES: Array<string> = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];

@ComponentV2
export struct ReminderCourseExpandCard {
  @Param @Require store: ShuYoStore;
  @Param @Require expanded: boolean;
  @Event onToggleExpand: () => void = () => {};
  @Event onPersistAndSyncAgents: () => void = () => {};

  private formatCourseSlot(session: CourseSession): string {
    const dayName: string = WEEKDAY_NAMES[Math.max(0, Math.min(6, session.weekday - 1))] ?? '';
    const startSlot: SectionTimeSlot = SHU_SECTION_SLOTS[Math.max(0, session.startSection - 1)];
    return `${dayName} 第${session.startSection}-${session.endSection}节 (${startSlot.startTime}) · ${session.location}`;
  }

  build() {
    Column() {
      Row({ space: 12 }) {
        SymbolGlyph($r('sys.symbol.calendar_1'))
          .fontColor([this.store.activeAccentHex])
          .fontSize(22)

        Text('按课程单独开关')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

        Text(`${ReminderService.countEnabledCourses(this.store)}/${this.store.currentBundle.sessions.length} 门`)
          .fontSize(13)
          .fontColor($r('app.color.text_secondary'))

        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(16)
          .fontColor([$r('app.color.icon_secondary')])
          .rotate({ angle: this.expanded ? 90 : 0 })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 15, bottom: 15 })
      .alignItems(VerticalAlign.Center)
      .onClick(() => this.onToggleExpand())

      if (this.expanded) {
        Column({ space: 10 }) {
          Divider().color($r('app.color.divider_color'))

          Row({ space: 8 }) {
            Text(`${this.store.currentBundle.termLabel} · 共 ${this.store.currentBundle.sessions.length} 门`)
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
              .layoutWeight(1)

            Text('全部开启')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.store.activeAccentHex)
              .padding({ left: 10, right: 10, top: 5, bottom: 5 })
              .borderRadius($r('app.float.radius_pill'))
              .backgroundColor($r('app.color.surface_subtle'))
              .onClick(() => {
                this.store.setAllCurrentBundleCourseReminders(true);
                this.onPersistAndSyncAgents();
              })

            Text('全部关闭')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_secondary'))
              .padding({ left: 10, right: 10, top: 5, bottom: 5 })
              .borderRadius($r('app.float.radius_pill'))
              .backgroundColor($r('app.color.surface_subtle'))
              .onClick(() => {
                this.store.setAllCurrentBundleCourseReminders(false);
                this.onPersistAndSyncAgents();
              })
          }
          .width('100%')

          if (this.store.currentBundle.sessions.length === 0) {
            Text('当前学期暂无课程')
              .fontSize(13)
              .fontColor($r('app.color.text_secondary'))
              .padding({ top: 6, bottom: 6 })
          } else {
            ForEach(this.store.currentBundle.sessions, (session: CourseSession) => {
              Row({ space: 10 }) {
                Column()
                  .width(4)
                  .height(32)
                  .borderRadius(2)
                  .backgroundColor(courseAccentColor(session.courseCode))

                Column({ space: 2 }) {
                  Text(session.courseName)
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.text_primary'))
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(this.formatCourseSlot(session))
                    .fontSize(11)
                    .fontColor($r('app.color.text_secondary'))
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                Toggle({ type: ToggleType.Switch, isOn: session.reminderEnabled })
                  .selectedColor(this.store.activeAccentHex)
                  .onChange((isOn: boolean) => {
                    if (session.reminderEnabled !== isOn) {
                      this.store.setCourseReminder(session.id, isOn);
                      this.onPersistAndSyncAgents();
                    }
                  })
                  .systemMaterial(MaterialManager.controlMaterial(this.store.immersiveEnabled))
              }
              .width('100%')
              .padding({ top: 4, bottom: 4 })
              .alignItems(VerticalAlign.Center)
            }, (session: CourseSession) => `${session.id}-${session.reminderEnabled}-${this.store.dataRevision}`)
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 14 })
      }
    }
    .width('100%')
    .borderRadius($r('app.float.radius_card'))
    .backgroundColor($r('app.color.card_bg'))
    .shadow(CARD_SHADOW)
    .clip(true)
  }
}
