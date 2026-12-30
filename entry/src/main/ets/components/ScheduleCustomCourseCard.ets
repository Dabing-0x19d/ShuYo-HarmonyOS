import { LengthMetrics } from '@kit.ArkUI';
import { CARD_SHADOW } from '../common/ShuYoTheme';
import { ShuYoStore } from '../data/ShuYoDemoStore';
import { CourseSession } from '../model/ShuYoModels';
import { AppPrefsService } from '../services/AppPrefsService';
import { CustomCourseStoreService } from '../services/CustomCourseStoreService';
import { WidgetDataBridge } from '../services/WidgetDataBridge';
import { ImmersiveSelect } from './ImmersiveSelect';

/**
 * 课表分享页内的自定义加课表单与管理卡片（支持单双周/起止周、本地持久化、编辑与删除）。
 */
@ComponentV2
export struct ScheduleCustomCourseCard {
  @Param @Require store: ShuYoStore;
  @Param @Require weekdayNames: Array<string>;
  @Param @Require sectionPairLabels: Array<string>;
  @Param @Require isDark: boolean;
  @Event onNotify: (title: string, msg: string) => void = () => {};

  @Local customName: string = '';
  @Local customRoom: string = '';
  @Local customTeacher: string = '';
  @Local customDayIndex: number = 0;
  @Local customPairIndex: number = 0;
  @Local startWeekIndex: number = 0;
  @Local endWeekIndex: number = 15;
  @Local weekModeIndex: number = 0;
  @Local editingId: string = '';

  private readonly weekOptions: Array<string> = [
    '第1周', '第2周', '第3周', '第4周', '第5周', '第6周', '第7周', '第8周',
    '第9周', '第10周', '第11周', '第12周', '第13周', '第14周', '第15周', '第16周'
  ];
  private readonly weekModeOptions: Array<string> = ['每周', '单周', '双周'];

  private resetForm(): void {
    this.editingId = '';
    this.customName = '';
    this.customRoom = '';
    this.customTeacher = '';
    this.customDayIndex = 0;
    this.customPairIndex = 0;
    this.startWeekIndex = 0;
    this.endWeekIndex = 15;
    this.weekModeIndex = 0;
  }

  private startEdit(session: CourseSession): void {
    this.editingId = session.id;
    this.customName = session.courseName;
    this.customRoom = session.location;
    this.customTeacher = session.teacherName;
    this.customDayIndex = Math.max(0, Math.min(6, session.weekday - 1));
    this.customPairIndex = Math.max(0, Math.min(5, Math.floor((session.startSection - 1) / 2)));
    const firstW: number = session.weeks.length > 0 ? session.weeks[0] : 1;
    const lastW: number = session.weeks.length > 0 ? session.weeks[session.weeks.length - 1] : 16;
    this.startWeekIndex = Math.max(0, Math.min(15, firstW - 1));
    this.endWeekIndex = Math.max(0, Math.min(15, lastW - 1));
    this.weekModeIndex = session.weeksText.indexOf('(单)') >= 0 ? 1 : (session.weeksText.indexOf('(双)') >= 0 ? 2 : 0);
  }

  private deleteCourse(courseId: string): void {
    const ctx = this.getUIContext().getHostContext();
    CustomCourseStoreService.remove(ctx, this.store, courseId);
    if (this.editingId === courseId) {
      this.resetForm();
    }
    WidgetDataBridge.syncSnapshotAndReloadForms(ctx, this.store, true);
    this.onNotify('自定义课程', '已删除该课程并同步桌面卡片');
  }

  private submitForm(): void {
    if (this.customName.trim().length === 0) {
      this.onNotify(
        AppPrefsService.str($r('app.string.share_enter_course_title')),
        AppPrefsService.str($r('app.string.share_enter_course_msg'))
      );
      return;
    }
    const startSec: number = this.customPairIndex * 2 + 1;
    const endSec: number = startSec + 1;
    const spec = CustomCourseStoreService.buildWeekSpec(
      this.startWeekIndex + 1,
      this.endWeekIndex + 1,
      this.weekModeIndex
    );
    const isEdit: boolean = this.editingId.length > 0;
    const session: CourseSession = {
      id: isEdit ? this.editingId : `custom-${Date.now()}`,
      courseCode: `CUSTOM${Math.floor(Math.random() * 900 + 100)}`,
      courseName: this.customName.trim(),
      teacherName: this.customTeacher.trim().length > 0 ? this.customTeacher.trim() : AppPrefsService.str($r('app.string.custom_label')),
      location: this.customRoom.trim().length > 0 ? this.customRoom.trim() : this.store.preferredCampusName,
      building: this.customRoom.trim(),
      weekday: Math.max(1, Math.min(7, this.customDayIndex + 1)),
      startSection: startSec,
      endSection: endSec,
      weeksText: spec.weeksText,
      weeks: spec.weeks,
      credit: AppPrefsService.str($r('app.string.custom_label')),
      hoursDetail: AppPrefsService.str($r('app.string.manual_add_label')),
      campus: this.store.preferredCampusName,
      reminderEnabled: false
    };
    const ctx = this.getUIContext().getHostContext();
    CustomCourseStoreService.upsert(ctx, this.store, session, this.store.currentBundle.termKey);
    WidgetDataBridge.syncSnapshotAndReloadForms(ctx, this.store, true);
    const savedName: string = session.courseName;
    this.resetForm();
    this.onNotify(
      isEdit ? '已更新课程' : AppPrefsService.str($r('app.string.share_added_title')),
      isEdit ? `${savedName} 已保存` : AppPrefsService.fmt($r('app.string.share_added_fmt'), savedName)
    );
  }

  build() {
    Column({ space: 10 }) {
      TextInput({ text: this.customName, placeholder: $r('app.string.share_custom_name_ph') })
        .height(42)
        .borderRadius($r('app.float.radius_item'))
        .backgroundColor($r('app.color.surface_subtle'))
        .fontColor($r('app.color.text_primary'))
        .onChange((v: string) => { this.customName = v; })

      Row({ space: 10 }) {
        TextInput({ text: this.customRoom, placeholder: $r('app.string.share_custom_room_ph') })
          .height(42)
          .layoutWeight(1)
          .borderRadius($r('app.float.radius_item'))
          .backgroundColor($r('app.color.surface_subtle'))
          .fontColor($r('app.color.text_primary'))
          .onChange((v: string) => { this.customRoom = v; })
        TextInput({ text: this.customTeacher, placeholder: $r('app.string.share_custom_teacher_ph') })
          .height(42)
          .layoutWeight(1)
          .borderRadius($r('app.float.radius_item'))
          .backgroundColor($r('app.color.surface_subtle'))
          .fontColor($r('app.color.text_primary'))
          .onChange((v: string) => { this.customTeacher = v; })
      }
      .width('100%')

      Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
        ImmersiveSelect({
          options: this.weekdayNames,
          selectedIndex: this.customDayIndex,
          accentHex: this.store.activeAccentHex,
          immersiveEnabled: this.store.immersiveEnabled,
          isDark: this.isDark,
          compact: true,
          onSelectIndex: (idx: number) => { this.customDayIndex = idx; }
        })
        ImmersiveSelect({
          options: this.sectionPairLabels,
          selectedIndex: this.customPairIndex,
          accentHex: this.store.activeAccentHex,
          immersiveEnabled: this.store.immersiveEnabled,
          isDark: this.isDark,
          compact: true,
          onSelectIndex: (idx: number) => { this.customPairIndex = idx; }
        })
        ImmersiveSelect({
          options: this.weekOptions,
          selectedIndex: this.startWeekIndex,
          labelPrefix: '起',
          accentHex: this.store.activeAccentHex,
          immersiveEnabled: this.store.immersiveEnabled,
          isDark: this.isDark,
          compact: true,
          onSelectIndex: (idx: number) => { this.startWeekIndex = idx; }
        })
        ImmersiveSelect({
          options: this.weekOptions,
          selectedIndex: this.endWeekIndex,
          labelPrefix: '止',
          accentHex: this.store.activeAccentHex,
          immersiveEnabled: this.store.immersiveEnabled,
          isDark: this.isDark,
          compact: true,
          onSelectIndex: (idx: number) => { this.endWeekIndex = idx; }
        })
        ImmersiveSelect({
          options: this.weekModeOptions,
          selectedIndex: this.weekModeIndex,
          accentHex: this.store.activeAccentHex,
          immersiveEnabled: this.store.immersiveEnabled,
          isDark: this.isDark,
          compact: true,
          onSelectIndex: (idx: number) => { this.weekModeIndex = idx; }
        })
      }
      .width('100%')
      .padding({ top: 2, bottom: 2 })
      .clip(false)

      Row({ space: 8 }) {
        Button(this.editingId.length > 0 ? '保存课程修改' : $r('app.string.share_add_btn'))
          .layoutWeight(1)
          .height(42)
          .borderRadius($r('app.float.radius_pill'))
          .backgroundColor(this.store.activeAccentHex)
          .fontColor(Color.White)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .onClick(() => this.submitForm())

        if (this.editingId.length > 0) {
          Button('取消')
            .height(42)
            .padding({ left: 16, right: 16 })
            .borderRadius($r('app.float.radius_pill'))
            .backgroundColor($r('app.color.surface_subtle'))
            .fontColor($r('app.color.text_secondary'))
            .fontSize(13)
            .onClick(() => this.resetForm())
        }
      }
      .width('100%')

      if (CustomCourseStoreService.listForCurrentBundle(this.store).length > 0) {
        Divider().color($r('app.color.divider_color')).margin({ top: 4, bottom: 2 })

        Text(`已保存的自定义课程（${CustomCourseStoreService.listForCurrentBundle(this.store).length}）`)
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')

        ForEach(CustomCourseStoreService.listForCurrentBundle(this.store), (item: CourseSession) => {
          Row({ space: 8 }) {
            Column({ space: 2 }) {
              Text(item.courseName)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
              Text(`${this.weekdayNames[Math.max(0, item.weekday - 1)] ?? ''} ${item.startSection}-${item.endSection}节 · ${item.weeksText} · ${item.location}`)
                .fontSize(11)
                .fontColor($r('app.color.text_secondary'))
                .maxLines(1)
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)

            Text('编辑')
              .fontSize(12)
              .fontColor(this.store.activeAccentHex)
              .padding({ left: 10, right: 10, top: 5, bottom: 5 })
              .borderRadius(12)
              .backgroundColor($r('app.color.surface_subtle'))
              .onClick(() => this.startEdit(item))

            Text('删除')
              .fontSize(12)
              .fontColor('#DC2626')
              .padding({ left: 10, right: 10, top: 5, bottom: 5 })
              .borderRadius(12)
              .backgroundColor('#FEE2E2')
              .onClick(() => this.deleteCourse(item.id))
          }
          .width('100%')
          .padding(10)
          .borderRadius($r('app.float.radius_item'))
          .backgroundColor($r('app.color.surface_subtle'))
        }, (item: CourseSession) => `${item.id}-${item.courseName}-${item.weeksText}-${item.weekday}-${item.startSection}-${this.store.dataRevision}`)
      }
    }
    .width('100%')
    .padding(16)
    .borderRadius($r('app.float.radius_card'))
    .backgroundColor($r('app.color.card_bg'))
    .shadow(CARD_SHADOW)
    .clip(false)
  }
}
