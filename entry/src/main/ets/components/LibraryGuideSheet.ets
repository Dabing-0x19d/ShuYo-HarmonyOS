import { util } from '@kit.ArkTS';
import { CARD_SHADOW } from '../common/ShuYoTheme';
import { ImmersiveSelect } from './ImmersiveSelect';

const LIB_GUIDE_TABS: Array<string> = ['预约规则', '常见问题', '座位分布图', '馆区平面图'];

export interface AreaOverviewItem {
  areaIndex: number;
  name: string;
  freeCount: number;
  totalCount: number;
}

@ComponentV2
export struct LibraryAreaOverviewCard {
  @Param @Require venueName: string;
  @Param @Require selectedAreaIndex: number;
  @Param @Require loading: boolean;
  @Param @Require items: Array<AreaOverviewItem>;
  @Param @Require accentHex: string;
  @Event onSelectArea: (areaIndex: number) => void = () => {};

  build() {
    Column({ space: 8 }) {
      Row() {
        Text(`${this.venueName} · 各区域余座`)
          .fontSize(13.5)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)
        if (this.loading) {
          LoadingProgress().width(16).height(16).color(this.accentHex)
        }
      }
      .width('100%')

      ForEach(this.items, (ov: AreaOverviewItem) => {
        Row({ space: 10 }) {
          Text(ov.name)
            .fontSize(13)
            .fontWeight(ov.areaIndex === this.selectedAreaIndex ? FontWeight.Bold : FontWeight.Medium)
            .fontColor(ov.areaIndex === this.selectedAreaIndex ? this.accentHex : $r('app.color.text_primary'))
            .layoutWeight(1)
          Text(`余 ${ov.freeCount} / ${ov.totalCount}`)
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor(ov.freeCount > 0 ? '#0D9488' : $r('app.color.text_tertiary'))
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 8, bottom: 8 })
        .borderRadius(10)
        .backgroundColor($r('app.color.surface_subtle'))
        .onClick(() => this.onSelectArea(ov.areaIndex))
      }, (ov: AreaOverviewItem) => `ov-${ov.areaIndex}-${ov.freeCount}`)
    }
    .width('100%')
    .padding(14)
    .borderRadius($r('app.float.radius_card'))
    .backgroundColor($r('app.color.card_bg'))
    .shadow(CARD_SHADOW)
  }
}

@ComponentV2
export struct LibraryGuideSheet {
  @Param @Require accentHex: string;
  @Param @Require immersiveEnabled: boolean;
  @Param @Require isDark: boolean;
  @Param @Require bottomInsetVp: number;

  @Local guideTabIdx: number = 0;
  @Local rulesLines: Array<string> = [];
  @Local qaLines: Array<string> = [];

  aboutToAppear(): void {
    void this.loadGuideTextsIfNeeded();
  }

  private async loadGuideTextsIfNeeded(): Promise<void> {
    if (this.rulesLines.length > 0 && this.qaLines.length > 0) {
      return;
    }
    const ctx = this.getUIContext().getHostContext();
    if (ctx === undefined) {
      return;
    }
    const decoder: util.TextDecoder = util.TextDecoder.create('utf-8');
    try {
      const rulesBytes: Uint8Array = await ctx.resourceManager.getRawFileContent('library_booking/rules.md');
      const rulesRaw: string = decoder.decodeToString(rulesBytes);
      this.rulesLines = rulesRaw.split('\n').map((l: string) => l.trim()).filter((l: string) => l.length > 0 && !l.startsWith('!['));
    } catch (_e) {
      this.rulesLines = ['暂无法读取本地预约规则'];
    }
    try {
      const qaBytes: Uint8Array = await ctx.resourceManager.getRawFileContent('library_booking/QA.md');
      const qaRaw: string = decoder.decodeToString(qaBytes);
      this.qaLines = qaRaw.split('\n').map((l: string) => l.trim()).filter((l: string) => l.length > 0 && !l.startsWith('!['));
    } catch (_e) {
      this.qaLines = ['暂无法读取本地常见问题'];
    }
  }

  build() {
    Scroll() {
      Column({ space: 14 }) {
        Row({ space: 10 }) {
          Text('查阅内容')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .layoutWeight(1)
          ImmersiveSelect({
            options: LIB_GUIDE_TABS,
            selectedIndex: this.guideTabIdx,
            accentHex: this.accentHex,
            immersiveEnabled: this.immersiveEnabled,
            isDark: this.isDark,
            compact: true,
            onSelectIndex: (idx: number) => {
              this.guideTabIdx = idx;
            }
          })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .padding({ left: 14, right: 14, top: 8, bottom: 8 })
        .borderRadius($r('app.float.radius_card'))
        .backgroundColor($r('app.color.sheet_card_bg'))
        .shadow(CARD_SHADOW)
        .clip(false)

        if (this.guideTabIdx === 2) {
          Image($rawfile('library_booking/seats.jpg'))
            .width('100%')
            .objectFit(ImageFit.Contain)
            .borderRadius($r('app.float.radius_card'))
        } else if (this.guideTabIdx === 3) {
          Image($rawfile('library_booking/lib_map.jpg'))
            .width('100%')
            .objectFit(ImageFit.Contain)
            .borderRadius($r('app.float.radius_card'))
        } else {
          Column({ space: 8 }) {
            ForEach(this.guideTabIdx === 0 ? this.rulesLines : this.qaLines, (line: string, idx: number) => {
              if (line.startsWith('#')) {
                Text(line.replace(/^#+\s*/, ''))
                  .fontSize(line.startsWith('##') ? 15 : 16.5)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.accentHex)
                  .width('100%')
                  .margin({ top: idx === 0 ? 0 : 8 })
              } else {
                Text(line)
                  .fontSize(13.5)
                  .lineHeight(21)
                  .fontColor($r('app.color.text_primary'))
                  .width('100%')
              }
            }, (line: string, idx: number) => `gd-${this.guideTabIdx}-${idx}`)
          }
          .width('100%')
          .padding(16)
          .borderRadius($r('app.float.radius_card'))
          .backgroundColor($r('app.color.sheet_card_bg'))
          .shadow(CARD_SHADOW)
        }
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 6, bottom: Math.max(28, this.bottomInsetVp + 18) })
      .clip(false)
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }
}
