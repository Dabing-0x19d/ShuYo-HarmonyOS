import { CARD_SHADOW } from '../common/ShuYoTheme';
import { TermWeekHelper } from '../common/TermWeekHelper';
import { WindowEnvState } from '../common/WindowEnvState';
import { ShuYoStore } from '../data/ShuYoDemoStore';
import { AcademicTermRef } from '../services/AcademicTransportHelper';
import { AppPrefsService } from '../services/AppPrefsService';
import { HdsServiceListCard, HdsSwitchListCard, ShuYoSectionTitle } from './HdsCardComponents';
import { ImmersiveSelect } from './ImmersiveSelect';

@ComponentV2
export struct ScheduleDisplaySheet {
  @Param @Require store: ShuYoStore;
  @Param @Require env: WindowEnvState;
  @Param @Require weekLabels: Array<string>;
  @Param @Require unloadedHistoricalTerms: Array<AcademicTermRef>;
  @Param @Require selectedHistTermIdx: number;
  @Param @Require isLoadingHistTerm: boolean;

  @Event onSyncScheduleWidgets: (withReminders: boolean) => void = () => {};
  @Event onSelectHistTermIdx: (idx: number) => void = () => {};
  @Event onLoadHistoricalTerm: () => void = () => {};
  @Event onOpenScheduleShare: () => void = () => {};
  @Event onExportIcs: () => void = () => {};
  @Event onNotify: (title: string, msg: string) => void = () => {};

  build() {
    Scroll() {
      Column({ space: 12 }) {
        ShuYoSectionTitle({
          title: '课表显示项',
          accentHex: this.store.activeAccentHex
        })

        HdsSwitchListCard({
          primaryText: '多彩显示',
          secondaryText: '按课程自动区分主题色块',
          symbolRes: $r('sys.symbol.paintpalette'),
          accentHex: this.store.activeAccentHex,
          immersiveEnabled: this.store.immersiveEnabled,
          checked: this.store.scheduleColorful,
          onCheckedChange: (isOn: boolean) => {
            this.store.scheduleColorful = isOn;
            this.onSyncScheduleWidgets(false);
          }
        })

        HdsSwitchListCard({
          primaryText: '显示授课教师',
          secondaryText: '',
          symbolRes: $r('sys.symbol.person'),
          accentHex: this.store.activeAccentHex,
          immersiveEnabled: this.store.immersiveEnabled,
          checked: this.store.scheduleShowTeacher,
          onCheckedChange: (isOn: boolean) => {
            this.store.scheduleShowTeacher = isOn;
            this.onSyncScheduleWidgets(false);
          }
        })

        HdsSwitchListCard({
          primaryText: '显示课程学分',
          secondaryText: '',
          symbolRes: $r('sys.symbol.graduationcap'),
          accentHex: this.store.activeAccentHex,
          immersiveEnabled: this.store.immersiveEnabled,
          checked: this.store.scheduleShowCredit,
          onCheckedChange: (isOn: boolean) => {
            this.store.scheduleShowCredit = isOn;
            this.onSyncScheduleWidgets(false);
          }
        })

        HdsSwitchListCard({
          primaryText: '显示课程备注',
          secondaryText: '',
          symbolRes: $r('sys.symbol.doc_text'),
          accentHex: this.store.activeAccentHex,
          immersiveEnabled: this.store.immersiveEnabled,
          checked: this.store.scheduleShowNote,
          onCheckedChange: (isOn: boolean) => {
            this.store.scheduleShowNote = isOn;
            this.onSyncScheduleWidgets(false);
          }
        })

        HdsSwitchListCard({
          primaryText: '显示非本周课程',
          secondaryText: '以灰色浅色块展示其他周次排课',
          symbolRes: $r('sys.symbol.calendar'),
          accentHex: this.store.activeAccentHex,
          immersiveEnabled: this.store.immersiveEnabled,
          checked: this.store.scheduleShowNonCurrentWeek,
          onCheckedChange: (isOn: boolean) => {
            this.store.scheduleShowNonCurrentWeek = isOn;
            this.onSyncScheduleWidgets(false);
          }
        })

        HdsServiceListCard({
          primaryText: '随机课程配色',
          secondaryText: '重新打乱本学期各课程色块颜色',
          symbolRes: $r('sys.symbol.shuffle'),
          accentHex: this.store.activeAccentHex,
          suffixText: '换一组',
          onCardClick: () => {
            this.store.scheduleColorSeed++;
            this.onSyncScheduleWidgets(false);
            this.onNotify('课表配色', '已切换新的课程配色方案');
          }
        })

        ShuYoSectionTitle({
          title: '学期管理、校准与分享',
          accentHex: this.store.activeAccentHex
        })

        HdsServiceListCard({
          primaryText: '将当前学期设为常用课表',
          secondaryText: `${this.store.currentBundle.termLabel}（用于首页摘要、桌面卡片与代理提醒）`,
          symbolRes: $r('sys.symbol.star'),
          accentHex: this.store.activeAccentHex,
          suffixText: this.store.primaryTermKey === this.store.currentBundle.termKey ? '已设为常用' : '设为常用',
          onCardClick: () => {
            this.store.primaryTermKey = this.store.currentBundle.termKey;
            this.onSyncScheduleWidgets(true);
            this.onNotify('常用学期', `已将 ${this.store.currentBundle.termLabel} 设为常用课表`);
          }
        })

        if (this.unloadedHistoricalTerms.length > 0) {
          Row({ space: 8 }) {
            ImmersiveSelect({
              options: this.unloadedHistoricalTerms.map((t: AcademicTermRef) => t.termLabel),
              selectedIndex: Math.min(this.selectedHistTermIdx, this.unloadedHistoricalTerms.length - 1),
              labelPrefix: '历史学期',
              accentHex: this.store.activeAccentHex,
              immersiveEnabled: this.store.immersiveEnabled,
              isDark: this.env.isDarkMode,
              compact: true,
              onSelectIndex: (idx: number) => this.onSelectHistTermIdx(idx)
            })
            Blank()
            Button(this.isLoadingHistTerm ? '加载中…' : '拉取')
              .height(36)
              .fontSize(13)
              .fontColor(Color.White)
              .backgroundColor(this.store.activeAccentHex)
              .borderRadius($r('app.float.radius_pill'))
              .padding({ left: 14, right: 14 })
              .enabled(!this.isLoadingHistTerm)
              .onClick(() => this.onLoadHistoricalTerm())
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
          .padding({ left: 14, right: 14, top: 10, bottom: 10 })
          .borderRadius($r('app.float.radius_card'))
          .backgroundColor($r('app.color.sheet_card_bg'))
          .shadow(CARD_SHADOW)
          .clip(false)
        }

        Row({ space: 10 }) {
          Column({ space: 2 }) {
            Text('将今天设为本学期第几周')
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
            Text('校准后主界面与桌面卡片跨周自动递增')
              .fontSize(11.5)
              .fontColor($r('app.color.text_secondary'))
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          ImmersiveSelect({
            options: this.weekLabels,
            selectedIndex: Math.max(0, this.store.selectedWeek - 1),
            accentHex: this.store.activeAccentHex,
            immersiveEnabled: this.store.immersiveEnabled,
            isDark: this.env.isDarkMode,
            compact: true,
            onSelectIndex: (idx: number) => {
              const targetWeek: number = idx + 1;
              this.store.selectedWeek = targetWeek;
              TermWeekHelper.saveCurrentWeekAnchor(
                this.getUIContext().getHostContext(),
                this.store.currentBundle.termKey,
                targetWeek
              );
              this.onSyncScheduleWidgets(true);
              this.onNotify('教学周已校准', `本周已设为第 ${targetWeek} 周`);
            }
          })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .padding({ left: 16, right: 16, top: 12, bottom: 12 })
        .borderRadius($r('app.float.radius_card'))
        .backgroundColor($r('app.color.sheet_card_bg'))
        .shadow(CARD_SHADOW)
        .clip(false)

        HdsServiceListCard({
          primaryText: '分享、对比与自定义加课',
          secondaryText: '生成云端分享码、空档对比或添加课程',
          symbolRes: $r('sys.symbol.share'),
          accentHex: this.store.activeAccentHex,
          onCardClick: () => this.onOpenScheduleShare()
        })

        HdsServiceListCard({
          primaryText: AppPrefsService.str($r('app.string.schedule_export_ics')),
          secondaryText: '导出为标准 .ics 日历文件',
          symbolRes: $r('sys.symbol.calendar_1'),
          accentHex: this.store.activeAccentHex,
          onCardClick: () => this.onExportIcs()
        })
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 6, bottom: Math.max(28, this.env.bottomInsetVp + 18) })
      .clip(false)
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }
}
