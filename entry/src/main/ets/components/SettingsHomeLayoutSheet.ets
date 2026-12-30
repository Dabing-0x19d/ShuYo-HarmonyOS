import { curves } from '@kit.ArkUI';
import { MaterialManager } from '../common/MaterialManager';
import { WindowEnvState } from '../common/WindowEnvState';
import { ShuYoStore } from '../data/ShuYoDemoStore';
import { HomeModuleItem } from '../model/ShuYoModels';

@ComponentV2
export struct SettingsHomeLayoutSheet {
  @Param @Require store: ShuYoStore;
  @Param @Require env: WindowEnvState;
  @Event onPersistPrefs: () => void = () => {};
  @Event onNotify: (title: string, msg: string) => void = () => {};

  private moveHomeModule(idx: number, delta: number): void {
    const target: number = idx + delta;
    if (target < 0 || target >= this.store.homeModules.length) {
      return;
    }
    const next: Array<HomeModuleItem> = [...this.store.homeModules];
    const tmp: HomeModuleItem = next[idx];
    next[idx] = next[target];
    next[target] = tmp;
    const apply = (): void => {
      this.store.homeModules = next;
    };
    if (this.env.isAnimationReduced) {
      apply();
    } else {
      this.getUIContext().animateTo({ curve: curves.springMotion(0.36, 0.88) }, apply);
    }
    this.onPersistPrefs();
  }

  private toggleHomeModuleVisible(id: string, visible: boolean): void {
    this.store.homeModules = this.store.homeModules.map((m: HomeModuleItem): HomeModuleItem =>
      m.id === id ? { id: m.id, title: m.title, visible: visible } : m
    );
    this.onPersistPrefs();
  }

  private resetDefaultHomeLayout(): void {
    this.store.homeModules = [
      { id: 'metrics', title: '核心指标（今日课程 / 校园卡 / 空教室 / 口令）', visible: true },
      { id: 'announcements', title: '校园通知公告', visible: true },
      { id: 'library', title: '图书馆预约', visible: true },
      { id: 'campus_map', title: '校园地图', visible: true },
      { id: 'calendar', title: '教学校历', visible: true },
      { id: 'schedule_share', title: '课表分享与对比', visible: true },
      { id: 'shuyo_content', title: '使用提示与反馈', visible: true }
    ];
    this.onPersistPrefs();
    this.onNotify('首页布局', '已恢复默认模块排序与显示');
  }

  build() {
    Scroll() {
      Column({ space: 10 }) {
        ForEach(this.store.homeModules, (mod: HomeModuleItem, idx: number) => {
          Row({ space: 8 }) {
            Toggle({ type: ToggleType.Switch, isOn: mod.visible })
              .selectedColor(this.store.activeAccentHex)
              .onChange((isOn: boolean) => {
                if (isOn !== mod.visible) {
                  this.toggleHomeModuleVisible(mod.id, isOn);
                }
              })
              .systemMaterial(MaterialManager.controlMaterial(this.store.immersiveEnabled))

            Text(mod.title)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(mod.visible ? $r('app.color.text_primary') : $r('app.color.text_tertiary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)

            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.chevron_up'))
                .fontSize(14)
                .fontColor([idx > 0 ? $r('app.color.text_primary') : $r('app.color.text_tertiary')])
            }
            .width(30)
            .height(30)
            .backgroundColor($r('app.color.surface_subtle'))
            .enabled(idx > 0)
            .onClick(() => this.moveHomeModule(idx, -1))

            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.chevron_down'))
                .fontSize(14)
                .fontColor([idx < this.store.homeModules.length - 1
                  ? $r('app.color.text_primary')
                  : $r('app.color.text_tertiary')])
            }
            .width(30)
            .height(30)
            .backgroundColor($r('app.color.surface_subtle'))
            .enabled(idx < this.store.homeModules.length - 1)
            .onClick(() => this.moveHomeModule(idx, 1))
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 10, bottom: 10 })
          .borderRadius($r('app.float.radius_item'))
          .backgroundColor($r('app.color.sheet_card_bg'))
          .alignItems(VerticalAlign.Center)
        }, (mod: HomeModuleItem, idx: number) => `${mod.id}-${idx}-${mod.visible ? 1 : 0}`)

        Button('恢复默认布局')
          .width('100%')
          .height(42)
          .margin({ top: 6 })
          .borderRadius($r('app.float.radius_pill'))
          .backgroundColor($r('app.color.surface_subtle'))
          .fontColor(this.store.activeAccentHex)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .onClick(() => this.resetDefaultHomeLayout())
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 6, bottom: Math.max(28, this.env.bottomInsetVp + 18) })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }
}
