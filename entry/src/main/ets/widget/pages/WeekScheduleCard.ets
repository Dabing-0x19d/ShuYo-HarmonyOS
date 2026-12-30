import { WeekCardBandColumn, WeekCardGridCell, WeekCardGridRow } from '../model/WidgetModels';

const DAY_LABELS_SEVEN: Array<string> = ['一', '二', '三', '四', '五', '六', '日'];
const DAY_LABELS_FIVE: Array<string> = ['一', '二', '三', '四', '五'];

/**
 * 桌面「周日程 · 网格」服务卡片（6*4 全景网格，使用 @form List 满高铺底可滑动）。
 * - 同课程在 1-2/3-4、5-6/7-8、9-10/11-12 相同时自动合并为通高一大节
 * - 支持全部自定义卡片样式（含彩色格子透明度）与点击直达应用「日程 · 网格视图」
 */
@Entry
@ComponentV2
struct WeekScheduleCard {
  @Local accentHex: string = '#1668DC';
  @Local termLabel: string = '2026-2027 秋';
  @Local weekNumber: number = 1;
  @Local weekLabel: string = '第 1 周';
  @Local todayWeekday: number = 1;
  @Local weekCourseCount: number = 0;
  @Local dimension: number = 7; // 7 = 6*4
  @Local showWeekend: boolean = true;
  @Local cellHeight: number = 54;
  @Local cellRadius: number = 6;
  @Local cellBorderWidth: number = 0;
  @Local cellOpacity: number = 1.0;
  @Local centerText: boolean = false;
  @Local transparentEmptyCell: boolean = false;
  @Local hasBgImage: boolean = false;
  @Local bgImgName: string = '';
  @Local gridRows: Array<WeekCardGridRow> = [];

  private slotHeight(): number {
    const base: number = this.cellHeight > 0 ? this.cellHeight : 54;
    return Math.max(base, Math.round(base * 1.12));
  }

  private slotGap(): number {
    return 4;
  }

  private bandHeight(): number {
    return this.slotHeight() * 2 + this.slotGap();
  }

  private activeDayLabels(): Array<string> {
    return this.showWeekend ? DAY_LABELS_SEVEN : DAY_LABELS_FIVE;
  }

  private hasCustomBg(): boolean {
    return this.hasBgImage && (this.bgImgName ?? '').length > 0;
  }

  private toHex2(val: number): string {
    const clamped: number = Math.max(0, Math.min(255, Math.round(val)));
    const hex: string = clamped.toString(16).toUpperCase();
    return hex.length < 2 ? `0${hex}` : hex;
  }

  private coloredCellBg(hex: string, isNonCurrent: boolean): string {
    const rawOp: number = typeof this.cellOpacity === 'number' && this.cellOpacity > 0 ? this.cellOpacity : 1.0;
    const baseOp: number = Math.max(0.15, Math.min(1.0, rawOp));
    const effectiveOp: number = isNonCurrent ? Math.max(0.15, baseOp * 0.62) : baseOp;
    const alphaHex: string = this.toHex2(effectiveOp * 255);
    const cleaned: string = (hex ?? '#1668DC').trim();
    if (cleaned.startsWith('#') && cleaned.length === 7) {
      return `#${alphaHex}${cleaned.substring(1)}`;
    }
    if (cleaned.startsWith('#') && cleaned.length === 9) {
      return `#${alphaHex}${cleaned.substring(3)}`;
    }
    return `#${alphaHex}1668DC`;
  }

  private safeColumns(band: WeekCardGridRow): Array<WeekCardBandColumn> {
    if (band !== undefined && Array.isArray(band.columns)) {
      return band.columns;
    }
    return [];
  }

  private safeCell(cell: WeekCardGridCell | undefined): WeekCardGridCell {
    if (cell !== undefined) {
      return cell;
    }
    return {
      key: 'empty',
      courseName: '',
      location: '',
      colorHex: '',
      occupied: false,
      isNonCurrentWeek: false
    };
  }

  private openGridSchedule(): void {
    postCardAction(this, {
      action: 'router',
      abilityName: 'EntryAbility',
      params: {
        targetTab: 'schedule',
        scheduleMode: 'grid'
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

      Column({ space: 5 }) {
        Row({ space: 6 }) {
          Row({ space: 5 }) {
            SymbolGlyph($r('sys.symbol.square_grid_2x2'))
              .fontSize(14)
              .fontColor([this.hasCustomBg() ? Color.White : this.accentHex])
            Text('周日程')
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.hasCustomBg() ? Color.White : $r('app.color.text_primary'))
            Text(this.weekLabel)
              .fontSize(10)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .borderRadius(8)
              .backgroundColor(this.accentHex)
          }
          .alignItems(VerticalAlign.Center)

          Blank()

          Text(`${this.termLabel} · ${this.weekCourseCount} 节`)
            .fontSize(10)
            .fontColor(this.hasCustomBg() ? '#E6FFFFFF' : $r('app.color.text_secondary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .width('100%')
        .onClick(() => this.openGridSchedule())

        Row({ space: 3 }) {
          Text('节次')
            .width(28)
            .fontSize(9)
            .fontColor(this.hasCustomBg() ? '#CCFFFFFF' : $r('app.color.text_tertiary'))
            .textAlign(TextAlign.Center)

          ForEach(this.activeDayLabels(), (dayName: string, idx: number) => {
            Text(`周${dayName}`)
              .layoutWeight(1)
              .fontSize(10)
              .fontWeight(idx + 1 === this.todayWeekday ? FontWeight.Bold : FontWeight.Medium)
              .fontColor(idx + 1 === this.todayWeekday
                ? (this.hasCustomBg() ? Color.White : this.accentHex)
                : (this.hasCustomBg() ? '#D9FFFFFF' : $r('app.color.text_secondary')))
              .textAlign(TextAlign.Center)
              .padding({ top: 3, bottom: 3 })
              .borderRadius(6)
              .backgroundColor(idx + 1 === this.todayWeekday
                ? (this.hasCustomBg() ? '#40FFFFFF' : $r('app.color.surface_subtle'))
                : Color.Transparent)
          }, (dayName: string) => `${this.showWeekend ? '7' : '5'}-${dayName}`)
        }
        .width('100%')
        .onClick(() => this.openGridSchedule())

        if (!Array.isArray(this.gridRows) || this.gridRows.length === 0) {
          Column({ space: 4 }) {
            SymbolGlyph($r('sys.symbol.calendar_1'))
              .fontSize(24)
              .fontColor([this.hasCustomBg() ? '#CCFFFFFF' : $r('app.color.icon_secondary')])
            Text('本周暂无排课')
              .fontSize(11)
              .fontColor(this.hasCustomBg() ? '#E6FFFFFF' : $r('app.color.text_secondary'))
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
          .onClick(() => this.openGridSchedule())
        } else {
          List({ space: this.slotGap() }) {
            ForEach(this.gridRows, (band: WeekCardGridRow) => {
              ListItem() {
                Row({ space: 3 }) {
                  Column({ space: this.slotGap() }) {
                    Column({ space: 1 }) {
                      Text(band.sectionLabel ?? '')
                        .fontSize(9)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.hasCustomBg() ? '#E6FFFFFF' : $r('app.color.text_secondary'))
                      if ((band.timeStart ?? '').length > 0) {
                        Text(band.timeStart ?? '')
                          .fontSize(7)
                          .fontColor(this.hasCustomBg() ? '#B3FFFFFF' : $r('app.color.text_tertiary'))
                      }
                    }
                    .width('100%')
                    .height(this.slotHeight())
                    .justifyContent(FlexAlign.Center)

                    Column({ space: 1 }) {
                      Text(band.bottomSectionLabel ?? '')
                        .fontSize(9)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.hasCustomBg() ? '#E6FFFFFF' : $r('app.color.text_secondary'))
                      if ((band.bottomTimeStart ?? '').length > 0) {
                        Text(band.bottomTimeStart ?? '')
                          .fontSize(7)
                          .fontColor(this.hasCustomBg() ? '#B3FFFFFF' : $r('app.color.text_tertiary'))
                      }
                    }
                    .width('100%')
                    .height(this.slotHeight())
                    .justifyContent(FlexAlign.Center)
                  }
                  .width(28)
                  .height(this.bandHeight())

                  ForEach(this.safeColumns(band), (col: WeekCardBandColumn) => {
                    Column({ space: this.slotGap() }) {
                      if (col.merged && this.safeCell(col.top).occupied) {
                        Column({ space: 2 }) {
                          Text(this.safeCell(col.top).courseName)
                            .fontSize(9)
                            .fontWeight(FontWeight.Bold)
                            .fontColor(Color.White)
                            .textAlign(this.centerText ? TextAlign.Center : TextAlign.Start)
                            .width('100%')
                            .maxLines(5)
                            .textOverflow({ overflow: TextOverflow.Ellipsis })
                          if ((this.safeCell(col.top).location ?? '').length > 0) {
                            Text(this.safeCell(col.top).location)
                              .fontSize(8)
                              .fontColor('#E6FFFFFF')
                              .textAlign(this.centerText ? TextAlign.Center : TextAlign.Start)
                              .width('100%')
                              .maxLines(1)
                              .textOverflow({ overflow: TextOverflow.Ellipsis })
                          }
                        }
                        .width('100%')
                        .height(this.bandHeight())
                        .padding({ left: 4, right: 3, top: 4, bottom: 4 })
                        .borderRadius(this.cellRadius)
                        .border(this.cellBorderWidth > 0 ? {
                          width: this.cellBorderWidth,
                          color: this.safeCell(col.top).isNonCurrentWeek ? '#66FFFFFF' : '#80FFFFFF'
                        } : { width: 0 })
                        .alignItems(this.centerText ? HorizontalAlign.Center : HorizontalAlign.Start)
                        .justifyContent(this.centerText ? FlexAlign.Center : FlexAlign.SpaceBetween)
                        .backgroundColor(
                          this.coloredCellBg(this.safeCell(col.top).colorHex, this.safeCell(col.top).isNonCurrentWeek)
                        )
                        .opacity(this.safeCell(col.top).isNonCurrentWeek ? 0.8 : 1.0)
                      } else {
                        // 上半节（1-2 / 5-6 / 9-10）
                        if (this.safeCell(col.top).occupied) {
                          Column({ space: 2 }) {
                            Text(this.safeCell(col.top).courseName)
                              .fontSize(9)
                              .fontWeight(FontWeight.Bold)
                              .fontColor(Color.White)
                              .textAlign(this.centerText ? TextAlign.Center : TextAlign.Start)
                              .width('100%')
                              .maxLines(3)
                              .textOverflow({ overflow: TextOverflow.Ellipsis })
                            if ((this.safeCell(col.top).location ?? '').length > 0) {
                              Text(this.safeCell(col.top).location)
                                .fontSize(8)
                                .fontColor('#E6FFFFFF')
                                .textAlign(this.centerText ? TextAlign.Center : TextAlign.Start)
                                .width('100%')
                                .maxLines(1)
                                .textOverflow({ overflow: TextOverflow.Ellipsis })
                            }
                          }
                          .width('100%')
                          .height(this.slotHeight())
                          .padding({ left: 4, right: 3, top: 3, bottom: 3 })
                          .borderRadius(this.cellRadius)
                          .border(this.cellBorderWidth > 0 ? {
                            width: this.cellBorderWidth,
                            color: this.safeCell(col.top).isNonCurrentWeek ? '#66FFFFFF' : '#80FFFFFF'
                          } : { width: 0 })
                          .alignItems(this.centerText ? HorizontalAlign.Center : HorizontalAlign.Start)
                          .justifyContent(this.centerText ? FlexAlign.Center : FlexAlign.SpaceBetween)
                          .backgroundColor(
                            this.coloredCellBg(this.safeCell(col.top).colorHex, this.safeCell(col.top).isNonCurrentWeek)
                          )
                          .opacity(this.safeCell(col.top).isNonCurrentWeek ? 0.8 : 1.0)
                        } else {
                          Column()
                            .width('100%')
                            .height(this.slotHeight())
                            .borderRadius(this.cellRadius)
                            .border(!this.transparentEmptyCell && this.cellBorderWidth > 0 ? {
                              width: Math.min(this.cellBorderWidth, 1),
                              color: this.hasCustomBg() ? '#33FFFFFF' : $r('app.color.divider_color')
                            } : { width: 0 })
                            .backgroundColor(this.transparentEmptyCell
                              ? Color.Transparent
                              : (this.hasCustomBg() ? '#26FFFFFF' : $r('app.color.card_elevated_bg')))
                            .opacity(this.transparentEmptyCell ? 1.0 : (this.hasCustomBg() ? 0.85 : 0.65))
                        }

                        // 下半节（3-4 / 7-8 / 11-12）
                        if (this.safeCell(col.bottom).occupied) {
                          Column({ space: 2 }) {
                            Text(this.safeCell(col.bottom).courseName)
                              .fontSize(9)
                              .fontWeight(FontWeight.Bold)
                              .fontColor(Color.White)
                              .textAlign(this.centerText ? TextAlign.Center : TextAlign.Start)
                              .width('100%')
                              .maxLines(3)
                              .textOverflow({ overflow: TextOverflow.Ellipsis })
                            if ((this.safeCell(col.bottom).location ?? '').length > 0) {
                              Text(this.safeCell(col.bottom).location)
                                .fontSize(8)
                                .fontColor('#E6FFFFFF')
                                .textAlign(this.centerText ? TextAlign.Center : TextAlign.Start)
                                .width('100%')
                                .maxLines(1)
                                .textOverflow({ overflow: TextOverflow.Ellipsis })
                            }
                          }
                          .width('100%')
                          .height(this.slotHeight())
                          .padding({ left: 4, right: 3, top: 3, bottom: 3 })
                          .borderRadius(this.cellRadius)
                          .border(this.cellBorderWidth > 0 ? {
                            width: this.cellBorderWidth,
                            color: this.safeCell(col.bottom).isNonCurrentWeek ? '#66FFFFFF' : '#80FFFFFF'
                          } : { width: 0 })
                          .alignItems(this.centerText ? HorizontalAlign.Center : HorizontalAlign.Start)
                          .justifyContent(this.centerText ? FlexAlign.Center : FlexAlign.SpaceBetween)
                          .backgroundColor(
                            this.coloredCellBg(
                              this.safeCell(col.bottom).colorHex,
                              this.safeCell(col.bottom).isNonCurrentWeek
                            )
                          )
                          .opacity(this.safeCell(col.bottom).isNonCurrentWeek ? 0.8 : 1.0)
                        } else {
                          Column()
                            .width('100%')
                            .height(this.slotHeight())
                            .borderRadius(this.cellRadius)
                            .border(!this.transparentEmptyCell && this.cellBorderWidth > 0 ? {
                              width: Math.min(this.cellBorderWidth, 1),
                              color: this.hasCustomBg() ? '#33FFFFFF' : $r('app.color.divider_color')
                            } : { width: 0 })
                            .backgroundColor(this.transparentEmptyCell
                              ? Color.Transparent
                              : (this.hasCustomBg() ? '#26FFFFFF' : $r('app.color.card_elevated_bg')))
                            .opacity(this.transparentEmptyCell ? 1.0 : (this.hasCustomBg() ? 0.85 : 0.65))
                        }
                      }
                    }
                    .layoutWeight(1)
                    .height(this.bandHeight())
                  }, (col: WeekCardBandColumn) => `${col.colKey}-${Math.round((this.cellOpacity ?? 1) * 100)}`)
                }
                .width('100%')
                .height(this.bandHeight())
                .alignItems(VerticalAlign.Top)
                .onClick(() => this.openGridSchedule())
              }
            }, (band: WeekCardGridRow) => `${band.rowKey}-${Math.round((this.cellOpacity ?? 1) * 100)}`)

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
