export const WIDGET_STYLE_KEY: string = 'shuyo_widget_style_state_v1';

/**
 * 桌面卡片自定义外观与刷新配置（纯 JSON 序列化结构，供主应用与 FormExtensionAbility 共享）。
 */
export interface WidgetStyleData {
  showWeekend: boolean;
  showNonCurrentWeek: boolean;
  cellHeight: number;
  cellRadius: number;
  cellBorderWidth: number;
  cellOpacity: number;
  centerText: boolean;
  transparentEmptyCell: boolean;
  bgImageKey: string;
  refreshMode: string; // 'auto24h' | 'manual'
}

export function createDefaultWidgetStyle(): WidgetStyleData {
  return {
    showWeekend: true,
    showNonCurrentWeek: false,
    cellHeight: 54,
    cellRadius: 6,
    cellBorderWidth: 0,
    cellOpacity: 1.0,
    centerText: false,
    transparentEmptyCell: false,
    bgImageKey: '',
    refreshMode: 'auto24h'
  };
}

/**
 * 主应用内响应式卡片设置状态（通过 AppStorageV2 共享，不增加 ShuYoStore 体积）。
 */
@ObservedV2
export class WidgetStyleState {
  @Trace showWeekend: boolean = true;
  @Trace showNonCurrentWeek: boolean = false;
  @Trace cellHeight: number = 54;
  @Trace cellRadius: number = 6;
  @Trace cellBorderWidth: number = 0;
  @Trace cellOpacity: number = 1.0;
  @Trace centerText: boolean = false;
  @Trace transparentEmptyCell: boolean = false;
  @Trace bgImageKey: string = '';
  @Trace refreshMode: string = 'auto24h';

  toData(): WidgetStyleData {
    return {
      showWeekend: this.showWeekend,
      showNonCurrentWeek: this.showNonCurrentWeek,
      cellHeight: this.cellHeight,
      cellRadius: this.cellRadius,
      cellBorderWidth: this.cellBorderWidth,
      cellOpacity: this.cellOpacity,
      centerText: this.centerText,
      transparentEmptyCell: this.transparentEmptyCell,
      bgImageKey: this.bgImageKey,
      refreshMode: this.refreshMode
    };
  }

  applyData(data: WidgetStyleData): void {
    this.showWeekend = data.showWeekend;
    this.showNonCurrentWeek = data.showNonCurrentWeek;
    this.cellHeight = Math.max(36, Math.min(84, data.cellHeight));
    this.cellRadius = Math.max(0, Math.min(16, data.cellRadius));
    this.cellBorderWidth = Math.max(0, Math.min(2.5, data.cellBorderWidth));
    const rawOp: number = typeof data.cellOpacity === 'number' && !isNaN(data.cellOpacity) ? data.cellOpacity : 1.0;
    this.cellOpacity = Math.max(0.15, Math.min(1.0, rawOp));
    this.centerText = data.centerText;
    this.transparentEmptyCell = data.transparentEmptyCell;
    this.bgImageKey = data.bgImageKey;
    this.refreshMode = data.refreshMode === 'manual' ? 'manual' : 'auto24h';
  }
}
