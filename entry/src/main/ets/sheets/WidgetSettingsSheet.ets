import { common } from '@kit.AbilityKit';
import { AppStorageV2 } from '@kit.ArkUI';
import { CARD_SHADOW } from '../common/ShuYoTheme';
import { ImmersiveSelect } from '../components/ImmersiveSelect';
import { ImmersiveSlider } from '../components/ImmersiveSlider';
import { ShuYoStore } from '../data/ShuYoDemoStore';
import { AppPrefsService } from '../services/AppPrefsService';
import { WidgetDataBridge } from '../services/WidgetDataBridge';
import { WidgetImageService } from '../services/WidgetImageService';
import { createDefaultWidgetStyle, WIDGET_STYLE_KEY, WidgetStyleState } from '../widget/model/WidgetStyleConfig';

/**
 * 桌面卡片外观与刷新设置弹窗（bindSheet）：
 * - 支持周六周日开关、非本周课程开关、文字居中开关
 * - 支持格子高度、格子半径、格子边框沉浸光感滑块调节
 * - 支持系统图片选择器（PhotoViewPicker）自定义卡片背景图与清除背景
 * - 支持 24 小时自动刷新 / 仅手动刷新切换与立即同步
 */
@ComponentV2
export struct WidgetSettingsSheetContent {
  @Param @Require store: ShuYoStore;
  @Param @Require isDark: boolean;
  @Param bottomInsetVp: number = 28;
  @Event onNotify: (title: string, msg: string) => void = () => {};

  @Local styleState: WidgetStyleState = AppStorageV2.connect(
    WidgetStyleState,
    WIDGET_STYLE_KEY,
    () => new WidgetStyleState()
  ) as WidgetStyleState;
  @Local isPickingImage: boolean = false;
  @Local bgPreviewUri: string = '';

  private readonly refreshLabels: Array<string> = [
    AppPrefsService.str($r('app.string.widget_refresh_auto')),
    AppPrefsService.str($r('app.string.widget_refresh_manual'))
  ];

  aboutToAppear(): void {
    this.syncPreviewUri();
  }

  private syncPreviewUri(): void {
    const ctx: common.Context | undefined = this.getUIContext().getHostContext();
    if (ctx !== undefined && this.styleState.bgImageKey.length > 0 && WidgetImageService.hasBgImageFile(ctx)) {
      this.bgPreviewUri = `file://${WidgetImageService.bgFilePath(ctx)}`;
    } else {
      this.bgPreviewUri = '';
    }
  }

  private saveAndReload(forceManual: boolean = true): void {
    const ctx: common.Context | undefined = this.getUIContext().getHostContext();
    this.store.widgetRefreshMode = this.styleState.refreshMode;
    void AppPrefsService.saveWidgetStyle(ctx, this.styleState);
    WidgetDataBridge.syncSnapshotAndReloadForms(ctx, this.store, forceManual, this.styleState.toData());
  }

  private async handlePickBgImage(): Promise<void> {
    if (this.isPickingImage) {
      return;
    }
    const ctx: common.Context | undefined = this.getUIContext().getHostContext();
    if (ctx === undefined) {
      return;
    }
    this.isPickingImage = true;
    try {
      const freshKey: string = await WidgetImageService.pickAndSaveCardBackground(ctx);
      if (freshKey.length > 0) {
        this.styleState.bgImageKey = freshKey;
        this.syncPreviewUri();
        this.saveAndReload(true);
        this.onNotify(
          AppPrefsService.str($r('app.string.widget_bg_updated')),
          AppPrefsService.str($r('app.string.widget_synced_all'))
        );
      }
    } finally {
      this.isPickingImage = false;
    }
  }

  private handleClearBgImage(): void {
    const ctx: common.Context | undefined = this.getUIContext().getHostContext();
    if (ctx !== undefined) {
      WidgetImageService.clearCardBackground(ctx);
    }
    this.styleState.bgImageKey = '';
    this.bgPreviewUri = '';
    this.saveAndReload(true);
    this.onNotify(
      AppPrefsService.str($r('app.string.widget_bg_cleared')),
      AppPrefsService.str($r('app.string.widget_bg_restored'))
    );
  }

  private handleResetDefaults(): void {
    const ctx: common.Context | undefined = this.getUIContext().getHostContext();
    if (ctx !== undefined) {
      WidgetImageService.clearCardBackground(ctx);
    }
    this.styleState.applyData(createDefaultWidgetStyle());
    this.bgPreviewUri = '';
    this.saveAndReload(true);
    this.onNotify(
      AppPrefsService.str($r('app.string.widget_reset_done')),
      AppPrefsService.str($r('app.string.widget_all_refreshed'))
    );
  }

  @Builder
  private toggleRow(label: ResourceStr, isOn: boolean, onChange: (val: boolean) => void) {
    Row() {
      Text(label)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .layoutWeight(1)
      Toggle({ type: ToggleType.Switch, isOn: isOn })
        .selectedColor(this.store.activeAccentHex)
        .onChange((val: boolean) => {
          onChange(val);
        })
    }
    .width('100%')
    .padding({ top: 4, bottom: 4 })
    .alignItems(VerticalAlign.Center)
  }

  build() {
    List({ space: 12 }) {
      // 1. 显示内容与对齐开关
      ListItem() {
        Column({ space: 8 }) {
          this.toggleRow($r('app.string.widget_show_weekend'), this.styleState.showWeekend, (v: boolean) => {
            this.styleState.showWeekend = v;
            this.saveAndReload(true);
          })

          Divider().color($r('app.color.divider_color'))

          this.toggleRow($r('app.string.widget_show_non_current'), this.styleState.showNonCurrentWeek, (v: boolean) => {
            this.styleState.showNonCurrentWeek = v;
            this.saveAndReload(true);
          })

          Divider().color($r('app.color.divider_color'))

          this.toggleRow($r('app.string.widget_center_text'), this.styleState.centerText, (v: boolean) => {
            this.styleState.centerText = v;
            this.saveAndReload(true);
          })

          Divider().color($r('app.color.divider_color'))

          this.toggleRow($r('app.string.widget_transparent_empty'), this.styleState.transparentEmptyCell, (v: boolean) => {
            this.styleState.transparentEmptyCell = v;
            this.saveAndReload(true);
          })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 10, bottom: 10 })
        .borderRadius($r('app.float.radius_card'))
        .backgroundColor($r('app.color.sheet_card_bg'))
        .shadow(CARD_SHADOW)
      }

      // 2. 格子几何尺寸滑块（高度、圆角半径、边框宽度）
      ListItem() {
        Column({ space: 12 }) {
          Column({ space: 4 }) {
            Row() {
              Text($r('app.string.widget_cell_height'))
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
              Blank()
              Text(`${Math.round(this.styleState.cellHeight)} vp`)
                .fontSize(12)
                .fontColor(this.store.activeAccentHex)
            }
            .width('100%')

            ImmersiveSlider({
              value: this.styleState.cellHeight,
              min: 36,
              max: 84,
              step: 2,
              accentHex: this.store.activeAccentHex,
              immersiveEnabled: this.store.immersiveEnabled,
              onValueChange: (val: number, mode: SliderChangeMode) => {
                this.styleState.cellHeight = Math.round(val);
                if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
                  this.saveAndReload(true);
                }
              }
            })
          }

          Column({ space: 4 }) {
            Row() {
              Text($r('app.string.widget_cell_radius'))
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
              Blank()
              Text(`${Math.round(this.styleState.cellRadius)} vp`)
                .fontSize(12)
                .fontColor(this.store.activeAccentHex)
            }
            .width('100%')

            ImmersiveSlider({
              value: this.styleState.cellRadius,
              min: 0,
              max: 16,
              step: 1,
              accentHex: this.store.activeAccentHex,
              immersiveEnabled: this.store.immersiveEnabled,
              onValueChange: (val: number, mode: SliderChangeMode) => {
                this.styleState.cellRadius = Math.round(val);
                if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
                  this.saveAndReload(true);
                }
              }
            })
          }

          Column({ space: 4 }) {
            Row() {
              Text($r('app.string.widget_cell_border'))
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
              Blank()
              Text(this.styleState.cellBorderWidth <= 0
                ? $r('app.string.widget_no_border')
                : `${this.styleState.cellBorderWidth.toFixed(1)} vp`)
                .fontSize(12)
                .fontColor(this.store.activeAccentHex)
            }
            .width('100%')

            ImmersiveSlider({
              value: this.styleState.cellBorderWidth * 2,
              min: 0,
              max: 5,
              step: 1,
              accentHex: this.store.activeAccentHex,
              immersiveEnabled: this.store.immersiveEnabled,
              onValueChange: (val: number, mode: SliderChangeMode) => {
                this.styleState.cellBorderWidth = Number((Math.round(val) / 2).toFixed(1));
                if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
                  this.saveAndReload(true);
                }
              }
            })
          }

          Column({ space: 4 }) {
            Row() {
              Text($r('app.string.widget_cell_opacity'))
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
              Blank()
              Text(`${Math.round(this.styleState.cellOpacity * 100)}%`)
                .fontSize(12)
                .fontColor(this.store.activeAccentHex)
            }
            .width('100%')

            ImmersiveSlider({
              value: Math.round(this.styleState.cellOpacity * 100),
              min: 15,
              max: 100,
              step: 5,
              accentHex: this.store.activeAccentHex,
              immersiveEnabled: this.store.immersiveEnabled,
              onValueChange: (val: number, mode: SliderChangeMode) => {
                this.styleState.cellOpacity = Number((Math.round(val) / 100).toFixed(2));
                if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
                  this.saveAndReload(true);
                }
              }
            })
          }
        }
        .width('100%')
        .padding(16)
        .borderRadius($r('app.float.radius_card'))
        .backgroundColor($r('app.color.sheet_card_bg'))
        .shadow(CARD_SHADOW)
      }

      // 3. 卡片背景图片（系统图片选择器）
      ListItem() {
        Column({ space: 12 }) {
          Row() {
            Text($r('app.string.widget_bg_image'))
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
            Blank()
            Text(this.bgPreviewUri.length > 0 ? $r('app.string.widget_bg_custom') : $r('app.string.widget_bg_default'))
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
          }
          .width('100%')

          if (this.bgPreviewUri.length > 0) {
            Image(this.bgPreviewUri)
              .width('100%')
              .height(108)
              .objectFit(ImageFit.Cover)
              .borderRadius($r('app.float.radius_item'))
          }

          Row({ space: 10 }) {
            Button(this.isPickingImage ? $r('app.string.widget_processing') : $r('app.string.widget_pick_bg'))
              .layoutWeight(1)
              .height(40)
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
              .backgroundColor(this.store.activeAccentHex)
              .borderRadius($r('app.float.radius_pill'))
              .enabled(!this.isPickingImage)
              .onClick(() => {
                void this.handlePickBgImage();
              })

            if (this.bgPreviewUri.length > 0) {
              Button($r('app.string.widget_clear_bg'))
                .height(40)
                .fontSize(13)
                .fontColor('#DC2626')
                .backgroundColor($r('app.color.surface_subtle'))
                .borderRadius($r('app.float.radius_pill'))
                .padding({ left: 16, right: 16 })
                .onClick(() => this.handleClearBgImage())
            }
          }
          .width('100%')
        }
        .width('100%')
        .padding(16)
        .borderRadius($r('app.float.radius_card'))
        .backgroundColor($r('app.color.sheet_card_bg'))
        .shadow(CARD_SHADOW)
      }

      // 4. 刷新方式与重置
      ListItem() {
        Column({ space: 12 }) {
          Row({ space: 10 }) {
            Text($r('app.string.widget_refresh_freq'))
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
              .layoutWeight(1)

            ImmersiveSelect({
              options: this.refreshLabels,
              selectedIndex: this.styleState.refreshMode === 'manual' ? 1 : 0,
              accentHex: this.store.activeAccentHex,
              immersiveEnabled: this.store.immersiveEnabled,
              isDark: this.isDark,
              compact: true,
              onSelectIndex: (idx: number) => {
                this.styleState.refreshMode = idx === 1 ? 'manual' : 'auto24h';
                this.saveAndReload(false);
                this.onNotify(
                  AppPrefsService.str($r('app.string.widget_refresh_mode_title')),
                  idx === 1
                    ? AppPrefsService.str($r('app.string.widget_refresh_manual'))
                    : AppPrefsService.str($r('app.string.widget_refresh_auto'))
                );
              }
            })
          }
          .width('100%')
          .padding({ top: 2, bottom: 2 })
          .clip(false)

          Row({ space: 10 }) {
            Button($r('app.string.widget_refresh_now'))
              .layoutWeight(1)
              .height(40)
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.store.activeAccentHex)
              .backgroundColor($r('app.color.surface_subtle'))
              .borderRadius($r('app.float.radius_pill'))
              .onClick(() => {
                this.saveAndReload(true);
                this.onNotify(
                  AppPrefsService.str($r('app.string.widget_manual_refreshed')),
                  AppPrefsService.str($r('app.string.widget_both_synced'))
                );
              })

            Button($r('app.string.widget_reset_btn'))
              .height(40)
              .fontSize(13)
              .fontColor($r('app.color.text_secondary'))
              .backgroundColor($r('app.color.surface_subtle'))
              .borderRadius($r('app.float.radius_pill'))
              .padding({ left: 16, right: 16 })
              .onClick(() => this.handleResetDefaults())
          }
          .width('100%')
        }
        .width('100%')
        .padding(16)
        .borderRadius($r('app.float.radius_card'))
        .backgroundColor($r('app.color.sheet_card_bg'))
        .shadow(CARD_SHADOW)
        .clip(false)
      }
      .clip(false)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20, top: 4 })
    .contentEndOffset(Math.max(32, this.bottomInsetVp + 28))
    .clip(false)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .nestedScroll({
      scrollForward: NestedScrollMode.PARENT_FIRST,
      scrollBackward: NestedScrollMode.SELF_FIRST
    })
  }
}
