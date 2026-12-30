import { DayCardCourseItem } from '../model/WidgetModels';

/**
 * 桌面「今日日程 · 列表」服务卡片（支持 2*2 / 2*4，列表满高直达底边可滑动）。
 * - 支持自定义卡片样式：格子高度、格子圆角、格子边框、文字居中、自定义背景图（memory://）
 * - 点击卡片任意区域直达应用「日程 · 列表视图（今日课表）」
 */
@Entry
@ComponentV2
struct DayScheduleCard {
  @Local accentHex: string = '#1668DC';
  @Local termLabel: string = '';
  @Local weekLabel: string = '';
  @Local todayHeader: string = '';
  @Local dateShort: string = '';
  @Local courseCountText: string = '';
  @Local dimension: number = 3; // 2 = 2*2, 3 = 2*4
  @Local cellHeight: number = 54;
  @Local cellRadius: number = 10;
  @Local cellBorderWidth: number = 0;
  @Local cellOpacity: number = 1.0;
  @Local centerText: boolean = false;
  @Local hasBgImage: boolean = false;
  @Local bgImgName: string = '';
  @Local dayItems: Array<DayCardCourseItem> = [];

  private isSmallSquare(): boolean {
    return this.dimension === 2;
  }

  private isTall(): boolean {
    return this.dimension === 7;
  }

  private hasCustomBg(): boolean {
    return this.hasBgImage && this.bgImgName.length > 0;
  }

  private itemMinHeight(): number {
    const base: number = this.cellHeight > 0 ? this.cellHeight : 54;
    if (this.isSmallSquare()) {
      return Math.max(38, Math.round(base * 0.78));
    }
    if (this.isTall()) {
      return Math.max(52, Math.round(base * 1.05));
    }
    return Math.max(44, Math.round(base * 0.92));
  }

  private toHex2(val: number): string {
    const clamped: number = Math.max(0, Math.min(255, Math.round(val)));
    const hex: string = clamped.toString(16).toUpperCase();
    return hex.length < 2 ? `0${hex}` : hex;
  }

  private itemBgWithAlpha(): ResourceColor {
    const rawOp: number = typeof this.cellOpacity === 'number' && this.cellOpacity > 0 ? this.cellOpacity : 1.0;
    const op: number = Math.max(0.15, Math.min(1.0, rawOp));
    if (this.hasCustomBg()) {
      const aHex: string = this.toHex2(op * 0.55 * 255);
      return `#${aHex}000000`;
    }
    if (op >= 0.99) {
      return $r('app.color.card_elevated_bg');
    }
    const aHex: string = this.toHex2(op * 255);
    return `#${aHex}F3F5F9`;
  }

  private openListSchedule(): void {
    postCardAction(this, {
      action: 'router',
      abilityName: 'EntryAbility',
      params: {
        targetTab: 'schedule',
        scheduleMode: 'list'
      }
    });
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.hasCustomBg()) {
        Image(`memory://${this.bgImgName}`)
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Cover)
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor('#59000000')
      }

      Column({ space: this.isSmallSquare() ? 6 : 7 }) {
        // 极简顶部标题栏
        Row({ space: 6 }) {
          Row({ space: 5 }) {
            SymbolGlyph($r('sys.symbol.list_bullet'))
              .fontSize(14)
              .fontColor([this.hasCustomBg() ? Color.White : this.accentHex])
            Text(this.todayHeader.length > 0
              ? (this.isSmallSquare() && this.dateShort.length > 0 ? this.dateShort : this.todayHeader)
              : $r('app.string.widget_today_header'))
              .fontSize(this.isSmallSquare() ? 12 : 13)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.hasCustomBg() ? Color.White : $r('app.color.text_primary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .layoutWeight(1)
          .alignItems(VerticalAlign.Center)

          Text(this.isSmallSquare() ? this.courseCountText : `${this.weekLabel} · ${this.courseCountText}`)
            .fontSize(10)
            .fontColor(this.hasCustomBg() ? '#E6FFFFFF' : $r('app.color.text_secondary'))
        }
        .width('100%')
        .onClick(() => this.openListSchedule())

        // 满高直达底边的可滑动今日课程列表
        if (this.dayItems.length === 0) {
          Column({ space: 6 }) {
            SymbolGlyph($r('sys.symbol.calendar_1'))
              .fontSize(this.isSmallSquare() ? 22 : 28)
              .fontColor([this.hasCustomBg() ? '#CCFFFFFF' : $r('app.color.icon_secondary')])
            Text($r('app.string.no_course_today'))
              .fontSize(this.isSmallSquare() ? 11 : 12)
              .fontColor(this.hasCustomBg() ? '#E6FFFFFF' : $r('app.color.text_secondary'))
          }
          .width('100%')
          .layoutWeight(1)
          .margin({ bottom: 10 })
          .justifyContent(FlexAlign.Center)
          .borderRadius(this.cellRadius)
          .backgroundColor(this.hasCustomBg() ? '#33FFFFFF' : $r('app.color.card_elevated_bg'))
          .onClick(() => this.openListSchedule())
        } else {
          List({ space: this.isSmallSquare() ? 5 : (this.isTall() ? 8 : 6) }) {
            ForEach(this.dayItems, (course: DayCardCourseItem) => {
              ListItem() {
                Row({ space: 8 }) {
                  Column()
                    .width(3.5)
                    .height(this.isSmallSquare() ? 26 : (this.isTall() ? 38 : 32))
                    .borderRadius(2)
                    .backgroundColor(course.colorHex)

                  Column({ space: this.isTall() ? 3 : 2 }) {
                    Text(course.courseName)
                      .fontSize(this.isSmallSquare() ? 11 : (this.isTall() ? 13 : 12))
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.hasCustomBg() ? Color.White : $r('app.color.text_primary'))
                      .textAlign(this.centerText ? TextAlign.Center : TextAlign.Start)
                      .width('100%')
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                    Text(this.isSmallSquare()
                      ? `${course.timeRange} · ${course.location}`
                      : `${course.sectionText} ${course.timeRange} · ${course.location}`)
                      .fontSize(this.isSmallSquare() ? 9 : (this.isTall() ? 11 : 10))
                      .fontColor(this.hasCustomBg() ? '#D9FFFFFF' : $r('app.color.text_secondary'))
                      .textAlign(this.centerText ? TextAlign.Center : TextAlign.Start)
                      .width('100%')
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                  }
                  .alignItems(this.centerText ? HorizontalAlign.Center : HorizontalAlign.Start)
                  .layoutWeight(1)

                  if (!this.isSmallSquare() && course.teacherName.length > 0) {
                    Text(course.teacherName)
                      .fontSize(this.isTall() ? 11 : 10)
                      .fontColor(this.hasCustomBg() ? '#F2FFFFFF' : this.accentHex)
                      .maxLines(1)
                  }
                }
                .width('100%')
                .constraintSize({ minHeight: this.itemMinHeight() })
                .padding({
                  left: 10,
                  right: 10,
                  top: this.isSmallSquare() ? 5 : 7,
                  bottom: this.isSmallSquare() ? 5 : 7
                })
                .borderRadius(this.cellRadius)
                .border(this.cellBorderWidth > 0 ? {
                  width: this.cellBorderWidth,
                  color: this.hasCustomBg() ? '#66FFFFFF' : $r('app.color.divider_color')
                } : { width: 0 })
                .backgroundColor(this.itemBgWithAlpha())
                .alignItems(VerticalAlign.Center)
                .onClick(() => this.openListSchedule())
              }
            }, (course: DayCardCourseItem) => `day-${course.id}-${Math.round((this.cellOpacity ?? 1) * 100)}`)

            ListItem() {
              Column().width('100%').height(10)
            }
          }
          .width('100%')
          .layoutWeight(1)
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
        }
      }
      .width('100%')
      .height('100%')
      .padding({ left: 10, right: 10, top: 10, bottom: 0 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.card_bg'))
  }
}
