import { common } from '@kit.AbilityKit';
import { curves } from '@kit.ArkUI';
import { MaterialManager } from '../common/MaterialManager';
import { CARD_SHADOW } from '../common/ShuYoTheme';
import { ImmersiveSelect } from '../components/ImmersiveSelect';
import { CampusCardBillItem } from '../model/ShuYoModels';
import { AppPrefsService } from '../services/AppPrefsService';
import { WECOM_CAMPUS_CARD_SCHEME } from '../services/ShuEportalService';

interface WeeklySpendBar {
  dayLabel: string;
  dateLabel: string;
  amount: number;
  heightVp: number;
  colorHex: string;
}

const RAINBOW_COLORS: Array<string> = [
  '#EF4444',
  '#F97316',
  '#EAB308',
  '#22C55E',
  '#06B6D4',
  '#3B82F6',
  '#8B5CF6'
];

const WEEKDAY_SHORT: Array<string> = [
  AppPrefsService.str($r('app.string.weekday_short_sun')),
  AppPrefsService.str($r('app.string.weekday_short_mon')),
  AppPrefsService.str($r('app.string.weekday_short_tue')),
  AppPrefsService.str($r('app.string.weekday_short_wed')),
  AppPrefsService.str($r('app.string.weekday_short_thu')),
  AppPrefsService.str($r('app.string.weekday_short_fri')),
  AppPrefsService.str($r('app.string.weekday_short_sat'))
];

@ComponentV2
export struct CampusCardSheetContent {
  @Param @Require balance: number;
  @Param @Require statusText: string;
  @Param @Require studentId: string;
  @Param @Require bills: Array<CampusCardBillItem>;
  @Param accentHex: string = '#1668DC';
  @Param immersiveEnabled: boolean = true;
  @Param isDark: boolean = false;
  @Param bottomInsetVp: number = 0;
  @Param dataRevision: number = 0;
  @Event onRefreshCard: () => void = () => {};

  @Local typeIndex: number = 0;  // 0 = 全部, 1 = 消费, 2 = 充值
  @Local rangeIndex: number = 0; // 0 = 近7天, 1 = 近30天, 2 = 近一年, 3 = 全部, 4 = 自定义日期
  @Local customStartDate: Date = new Date(Date.now() - 14 * 24 * 3600 * 1000);
  @Local customEndDate: Date = new Date();
  @Local intervalSpend: number = 0;
  @Local intervalTopup: number = 0;
  @Local estimatedEndBalance: number = 0;
  @Local weeklyTotal: number = 0;
  @Local weeklyBars: Array<WeeklySpendBar> = [];
  @Local filteredBills: Array<CampusCardBillItem> = [];
  @Local activeBarPopupIdx: number = -1;

  private readonly rangeTransition: TransitionEffect = TransitionEffect.OPACITY
    .combine(TransitionEffect.translate({ y: -6 }));

  private readonly typeOptions: Array<string> = [
    AppPrefsService.str($r('app.string.card_type_all')),
    AppPrefsService.str($r('app.string.card_type_spend')),
    AppPrefsService.str($r('app.string.card_type_topup'))
  ];
  private readonly rangeOptions: Array<string> = [
    AppPrefsService.str($r('app.string.card_range_7d')),
    AppPrefsService.str($r('app.string.card_range_30d')),
    '近一年',
    AppPrefsService.str($r('app.string.card_range_all')),
    '自定义日期'
  ];

  aboutToAppear(): void {
    this.computeWeeklyBars();
    this.syncBills();
  }

  @Monitor('bills', 'dataRevision', 'balance')
  onBillsUpdated(): void {
    this.computeWeeklyBars();
    this.syncBills();
  }

  private formatYmd(d: Date): string {
    return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
  }

  private daysAgoOf(d: Date): number {
    const now: Date = new Date();
    const todayMidnight: number = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime();
    const targetMidnight: number = new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime();
    return Math.max(0, Math.round((todayMidnight - targetMidnight) / (24 * 3600 * 1000)));
  }

  private openDatePicker(isStart: boolean): void {
    const today: Date = new Date();
    const minDate: Date = new Date(today.getFullYear() - 2, today.getMonth(), today.getDate());
    try {
      this.getUIContext().showDatePickerDialog({
        start: minDate,
        end: today,
        selected: isStart ? this.customStartDate : this.customEndDate,
        onDateAccept: (val: Date) => {
          if (isStart) {
            this.customStartDate = val;
            if (this.customStartDate.getTime() > this.customEndDate.getTime()) {
              this.customEndDate = val;
            }
          } else {
            this.customEndDate = val;
            if (this.customEndDate.getTime() < this.customStartDate.getTime()) {
              this.customStartDate = val;
            }
          }
          this.syncBills();
        }
      });
    } catch (_e) {
      // ignore if dialog unavailable
    }
  }

  private computeWeeklyBars(): void {
    const totals: Array<number> = [0, 0, 0, 0, 0, 0, 0];
    for (let i = 0; i < this.bills.length; i++) {
      const b: CampusCardBillItem = this.bills[i];
      if (b.amount > 0 && b.daysAgo >= 0 && b.daysAgo <= 6) {
        const idx: number = 6 - b.daysAgo;
        totals[idx] += b.amount;
      }
    }
    let maxVal: number = 0;
    let sum: number = 0;
    for (let i = 0; i < 7; i++) {
      sum += totals[i];
      if (totals[i] > maxVal) {
        maxVal = totals[i];
      }
    }
    this.weeklyTotal = sum;

    const now: Date = new Date();
    const bars: Array<WeeklySpendBar> = [];
    for (let i = 0; i < 7; i++) {
      const daysBack: number = 6 - i;
      const d: Date = new Date(now.getTime() - daysBack * 24 * 3600 * 1000);
      const wShort: string = WEEKDAY_SHORT[d.getDay()];
      const label: string = daysBack === 0 ? AppPrefsService.str($r('app.string.today_short')) : wShort;
      const dateStr: string = daysBack === 0
        ? AppPrefsService.fmt($r('app.string.today_weekday_fmt'), wShort)
        : AppPrefsService.fmt($r('app.string.month_day_weekday_fmt'), d.getMonth() + 1, d.getDate(), wShort);
      const amt: number = totals[i];
      const h: number = maxVal > 0 && amt > 0 ? Math.max(10, Math.round((amt / maxVal) * 72)) : 6;
      bars.push({
        dayLabel: label,
        dateLabel: dateStr,
        amount: amt,
        heightVp: h,
        colorHex: RAINBOW_COLORS[i]
      });
    }
    this.weeklyBars = bars;
  }

  private syncBills(): void {
    let minDaysAgo: number = 0;
    let maxDaysAgo: number = 7;
    if (this.rangeIndex === 1) {
      maxDaysAgo = 30;
    } else if (this.rangeIndex === 2) {
      maxDaysAgo = 365;
    } else if (this.rangeIndex === 3) {
      maxDaysAgo = 9999;
    } else if (this.rangeIndex === 4) {
      const dStart: number = this.daysAgoOf(this.customStartDate);
      const dEnd: number = this.daysAgoOf(this.customEndDate);
      minDaysAgo = Math.min(dStart, dEnd);
      maxDaysAgo = Math.max(dStart, dEnd);
    }

    // 反推区间结束日当天的余额快照（当前余额 + 结束日之后发生的净变动）
    let estBal: number = this.balance;
    if (minDaysAgo > 0) {
      for (let i = 0; i < this.bills.length; i++) {
        if (this.bills[i].daysAgo < minDaysAgo) {
          estBal += this.bills[i].amount;
        }
      }
    }
    this.estimatedEndBalance = Math.max(0, Number(estBal.toFixed(2)));

    const filtered: Array<CampusCardBillItem> = this.bills.filter((b: CampusCardBillItem) => {
      if (b.daysAgo < minDaysAgo || b.daysAgo > maxDaysAgo) {
        return false;
      }
      if (this.typeIndex === 1) {
        return b.amount > 0;
      }
      if (this.typeIndex === 2) {
        return b.amount < 0;
      }
      return true;
    });
    let spendSum: number = 0;
    let topupSum: number = 0;
    for (let i = 0; i < filtered.length; i++) {
      if (filtered[i].amount > 0) {
        spendSum += filtered[i].amount;
      } else if (filtered[i].amount < 0) {
        topupSum += Math.abs(filtered[i].amount);
      }
    }
    this.intervalSpend = spendSum;
    this.intervalTopup = topupSum;
    this.filteredBills = filtered;
  }

  build() {
    List({ space: 10 }) {
      ListItem() {
        Column({ space: 14 }) {
          Column({ space: 10 }) {
            Row() {
              Text($r('app.string.card_title_fmt', this.studentId))
                .fontSize(13)
                .fontColor('#E6FFFFFF')
              Blank()
              Text($r('app.string.card_status_fmt', this.statusText))
                .fontSize(12)
                .fontColor(Color.White)
                .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                .borderRadius($r('app.float.radius_chip'))
                .backgroundColor('#33FFFFFF')
            }
            .width('100%')

            Row({ space: 6 }) {
              Text('¥')
                .fontSize(20)
                .fontWeight(FontWeight.Medium)
                .fontColor(Color.White)
              Text(this.balance.toFixed(2))
                .fontSize(34)
                .fontWeight(FontWeight.Bold)
                .fontColor(Color.White)
            }
            .alignItems(VerticalAlign.Bottom)

            Row({ space: 8 }) {
              Text(`支出 ¥${this.intervalSpend.toFixed(2)}${this.intervalTopup > 0 ? ' · 充值 ¥' + this.intervalTopup.toFixed(2) : ''}`)
                .fontSize(12)
                .fontColor('#CCFFFFFF')
                .maxLines(1)
                .layoutWeight(1)
              Text($r('app.string.card_wecom_topup'))
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(Color.White)
                .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                .borderRadius($r('app.float.radius_chip'))
                .backgroundColor('#26FFFFFF')
                .onClick(() => {
                  const uiCtx = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
                  if (uiCtx !== undefined) {
                    void uiCtx.openLink(WECOM_CAMPUS_CARD_SCHEME).catch(() => {});
                  }
                })
              Text($r('app.string.card_sync_balance'))
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(Color.White)
                .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                .borderRadius($r('app.float.radius_chip'))
                .backgroundColor('#33FFFFFF')
                .onClick(() => this.onRefreshCard())
            }
            .width('100%')
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding(18)
          .borderRadius($r('app.float.radius_card'))
          .backgroundColor(this.accentHex)
          .shadow(CARD_SHADOW)

          // 一周七色彩虹消费趋势柱状图
          Column({ space: 12 }) {
            Row() {
              Text($r('app.string.card_weekly_trend'))
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.text_primary'))
              Blank()
              Text($r('app.string.card_weekly_total_fmt', this.weeklyTotal.toFixed(1)))
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.accentHex)
            }
            .width('100%')

            Row() {
              ForEach(this.weeklyBars, (bar: WeeklySpendBar, idx: number) => {
                Column({ space: 6 }) {
                  Column() {
                    Blank()
                    Column()
                      .width(this.activeBarPopupIdx === idx ? 20 : 16)
                      .height(bar.heightVp)
                      .borderRadius(9)
                      .backgroundColor(bar.colorHex)
                  }
                  .height(74)
                  .justifyContent(FlexAlign.End)

                  Text(bar.dayLabel)
                    .fontSize(11)
                    .fontWeight(idx === 6 || this.activeBarPopupIdx === idx ? FontWeight.Bold : FontWeight.Regular)
                    .fontColor(idx === 6 || this.activeBarPopupIdx === idx
                      ? $r('app.color.text_primary')
                      : $r('app.color.text_secondary'))
                }
                .layoutWeight(1)
                .padding({ top: 4, bottom: 2 })
                .alignItems(HorizontalAlign.Center)
                .onClick(() => {
                  this.activeBarPopupIdx = this.activeBarPopupIdx === idx ? -1 : idx;
                })
                .bindPopup(this.activeBarPopupIdx === idx, {
                  message: AppPrefsService.fmt($r('app.string.card_bar_toast_fmt'), bar.dateLabel, bar.amount.toFixed(2)),
                  placement: Placement.Top,
                  autoCancel: true,
                  enableArrow: true,
                  systemMaterial: MaterialManager.popupMaterial(this.immersiveEnabled, bar.colorHex),
                  onStateChange: (e) => {
                    if (!e.isVisible && this.activeBarPopupIdx === idx) {
                      this.activeBarPopupIdx = -1;
                    }
                  }
                })
              }, (_b: WeeklySpendBar, idx: number) => `bar-${idx}-${this.weeklyTotal}`)
            }
            .width('100%')
            .alignItems(VerticalAlign.Bottom)
          }
          .width('100%')
          .padding(16)
          .borderRadius($r('app.float.radius_card'))
          .backgroundColor($r('app.color.sheet_card_bg'))
          .shadow(CARD_SHADOW)

          Row({ space: 10 }) {
            ImmersiveSelect({
              options: this.typeOptions,
              selectedIndex: this.typeIndex,
              accentHex: this.accentHex,
              immersiveEnabled: this.immersiveEnabled,
              isDark: this.isDark,
              compact: true,
              onSelectIndex: (idx: number) => {
                this.typeIndex = idx;
                this.syncBills();
              }
            })

            ImmersiveSelect({
              options: this.rangeOptions,
              selectedIndex: this.rangeIndex,
              accentHex: this.accentHex,
              immersiveEnabled: this.immersiveEnabled,
              isDark: this.isDark,
              compact: true,
              onSelectIndex: (idx: number) => {
                this.getUIContext().animateTo({ curve: curves.springMotion(0.36, 0.88) }, () => {
                  this.rangeIndex = idx;
                });
                this.syncBills();
              }
            })

            Blank()

            Text(`${this.filteredBills.length} 笔`)
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
          .padding({ top: 4, bottom: 4 })
          .clip(false)

          // 自定义日期范围与末日余额推算面板
          if (this.rangeIndex === 4) {
            Column({ space: 8 }) {
              Row({ space: 8 }) {
                Button(`起 ${this.formatYmd(this.customStartDate)}`)
                  .layoutWeight(1)
                  .height(36)
                  .fontSize(12.5)
                  .fontColor($r('app.color.text_primary'))
                  .backgroundColor($r('app.color.surface_subtle'))
                  .borderRadius($r('app.float.radius_pill'))
                  .onClick(() => this.openDatePicker(true))

                Text('至')
                  .fontSize(12)
                  .fontColor($r('app.color.text_tertiary'))

                Button(`止 ${this.formatYmd(this.customEndDate)}`)
                  .layoutWeight(1)
                  .height(36)
                  .fontSize(12.5)
                  .fontColor($r('app.color.text_primary'))
                  .backgroundColor($r('app.color.surface_subtle'))
                  .borderRadius($r('app.float.radius_pill'))
                  .onClick(() => this.openDatePicker(false))
              }
              .width('100%')

              Row() {
                Text(`截至 ${this.formatYmd(this.customEndDate)} 余额推算`)
                  .fontSize(12)
                  .fontColor($r('app.color.text_secondary'))
                Blank()
                Text(`¥${this.estimatedEndBalance.toFixed(2)}`)
                  .fontSize(13)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.accentHex)
              }
              .width('100%')
            }
            .width('100%')
            .padding(12)
            .borderRadius($r('app.float.radius_card'))
            .backgroundColor($r('app.color.sheet_card_bg'))
            .transition(this.rangeTransition)
          }
        }
        .width('100%')
        .clip(false)
      }
      .clip(false)

      Repeat<CampusCardBillItem>(this.filteredBills)
        .each((ri: RepeatItem<CampusCardBillItem>) => {
          ListItem() {
            Row() {
              Column({ space: 3 }) {
                Text(ri.item.merchant)
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.text_primary'))
                Text(ri.item.payTime)
                  .fontSize(12)
                  .fontColor($r('app.color.text_secondary'))
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              Text(ri.item.amount > 0 ? `-¥${ri.item.amount.toFixed(2)}` : `+¥${Math.abs(ri.item.amount).toFixed(2)}`)
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor(ri.item.amount > 0 ? $r('app.color.text_primary') : '#0D9488')
            }
            .width('100%')
            .padding({ left: 14, right: 14, top: 12, bottom: 12 })
            .borderRadius($r('app.float.radius_item'))
            .backgroundColor($r('app.color.sheet_card_bg'))
          }
        })
        .key((bill: CampusCardBillItem) => `${bill.id}-${bill.amount}`)
        .virtualScroll({ totalCount: this.filteredBills.length, reusable: true })
    }
    .width('100%')
    .height('100%')
    .cachedCount(8)
    .clip(false)
    .contentEndOffset(Math.max(32, this.bottomInsetVp + 28))
    .padding({ left: 20, right: 20, top: 4, bottom: 0 })
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .nestedScroll({
      scrollForward: NestedScrollMode.PARENT_FIRST,
      scrollBackward: NestedScrollMode.SELF_FIRST
    })
  }
}
