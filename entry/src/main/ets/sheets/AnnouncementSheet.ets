import { common } from '@kit.AbilityKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { CARD_SHADOW } from '../common/ShuYoTheme';
import { HdsServiceListCard, HdsSwitchListCard } from '../components/HdsCardComponents';
import { AnnouncementContentBlock, AnnouncementItem, AnnouncementSourceItem } from '../model/ShuYoModels';
import { AnnouncementApiService } from '../services/AnnouncementApiService';
import { AppPrefsService } from '../services/AppPrefsService';

@ComponentV2
export struct AnnouncementDetailSheetContent {
  @Param @Require item: AnnouncementItem;
  @Param accentHex: string = '#1668DC';
  @Event onNotify: (title: string, msg: string) => void = () => {};

  @Local private blocks: Array<AnnouncementContentBlock> = [];
  @Local private loadingDetail: boolean = false;
  @Local private previewImageUrl: string = '';

  aboutToAppear(): void {
    this.blocks = this.item.paragraphs.map((p: string): AnnouncementContentBlock => ({
      kind: 'text',
      text: p
    }));
    const url: string = this.item.articleUrl ?? '';
    if (url.length > 0) {
      this.loadingDetail = true;
      void AnnouncementApiService.fetchArticleBlocks(url).then((rows: Array<AnnouncementContentBlock>) => {
        if (rows.length > 0) {
          this.blocks = rows;
        }
        this.loadingDetail = false;
      });
    }
  }

  private openUrlExternal(title: string, url: string): void {
    if (url.length === 0) {
      return;
    }
    const uiCtx: common.UIAbilityContext | undefined =
      this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (uiCtx !== undefined) {
      uiCtx.openLink(url, { appLinkingOnly: false }).catch(() => {
        try {
          const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, url);
          pasteboard.getSystemPasteboard().setDataSync(data);
        } catch (_e) { /* ignore */ }
        this.onNotify(title, '已复制链接到剪贴板');
      });
    }
  }

  build() {
    Stack() {
      Scroll() {
        Column({ space: 14 }) {
          Text(this.item.title)
            .fontSize(19)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
            .lineHeight(26)

          Row({ space: 10 }) {
            Text(this.item.sourceName)
              .fontSize(12)
              .fontColor(this.accentHex)
              .padding({ left: 10, right: 10, top: 4, bottom: 4 })
              .borderRadius(10)
              .backgroundColor($r('app.color.surface_subtle'))

            Text(`${this.item.department}${this.item.dateText.length > 0 ? ' · ' + this.item.dateText : ''}`)
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
          }
          .width('100%')

          Divider().color($r('app.color.divider_color'))

          if (this.loadingDetail) {
            Row({ space: 8 }) {
              LoadingProgress().width(18).height(18).color(this.accentHex)
              Text($r('app.string.ann_loading_body'))
                .fontSize(13)
                .fontColor($r('app.color.text_secondary'))
            }
          }

          ForEach(this.blocks, (block: AnnouncementContentBlock, idx: number) => {
            if (block.kind === 'image' && (block.url ?? '').length > 0) {
              Image(block.url ?? '')
                .width('100%')
                .objectFit(ImageFit.Contain)
                .borderRadius($r('app.float.radius_item'))
                .backgroundColor($r('app.color.surface_subtle'))
                .onClick(() => {
                  this.previewImageUrl = block.url ?? '';
                })
            } else if (block.kind === 'link' && (block.url ?? '').length > 0) {
              Row({ space: 10 }) {
                SymbolGlyph($r('sys.symbol.paperclip'))
                  .fontSize(18)
                  .fontColor([this.accentHex])
                Text(block.text.length > 0 ? block.text : '查看附件')
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.accentHex)
                  .layoutWeight(1)
                SymbolGlyph($r('sys.symbol.chevron_right'))
                  .fontSize(14)
                  .fontColor([$r('app.color.icon_secondary')])
              }
              .width('100%')
              .padding(12)
              .borderRadius($r('app.float.radius_item'))
              .backgroundColor($r('app.color.sheet_card_bg'))
              .onClick(() => this.openUrlExternal(block.text, block.url ?? ''))
            } else if (block.kind === 'table' && block.rows !== undefined && block.rows.length > 0) {
              Scroll() {
                Column({ space: 1 }) {
                  ForEach(block.rows, (rowCells: Array<string>, rIdx: number) => {
                    Row({ space: 8 }) {
                      ForEach(rowCells, (cell: string, cIdx: number) => {
                        Text(cell)
                          .fontSize(12)
                          .fontWeight(rIdx === 0 ? FontWeight.Bold : FontWeight.Regular)
                          .fontColor($r('app.color.text_primary'))
                          .constraintSize({ minWidth: 72, maxWidth: 180 })
                          .padding({ left: 8, right: 8, top: 6, bottom: 6 })
                      }, (_c: string, cIdx: number) => `c-${rIdx}-${cIdx}`)
                    }
                    .backgroundColor(rIdx % 2 === 0 ? $r('app.color.sheet_card_bg') : $r('app.color.surface_subtle'))
                  }, (_r: Array<string>, rIdx: number) => `r-${idx}-${rIdx}`)
                }
                .borderRadius(10)
                .clip(true)
              }
              .scrollable(ScrollDirection.Horizontal)
              .scrollBar(BarState.Off)
              .width('100%')
            } else if (block.text.length > 0) {
              Text(block.text)
                .fontSize(15)
                .fontColor($r('app.color.text_primary'))
                .lineHeight(24)
                .width('100%')
                .copyOption(CopyOptions.LocalDevice)
            }
          }, (_b: AnnouncementContentBlock, idx: number) => `blk-${idx}-${this.blocks.length}`)

          if ((this.item.articleUrl ?? '').length > 0) {
            Button('在浏览器中打开原文')
              .width('100%')
              .height(42)
              .margin({ top: 6 })
              .borderRadius($r('app.float.radius_pill'))
              .backgroundColor($r('app.color.sheet_card_bg'))
              .fontColor(this.accentHex)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .shadow(CARD_SHADOW)
              .onClick(() => this.openUrlExternal('公告原文', this.item.articleUrl ?? ''))
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 20, right: 20, top: 4, bottom: 28 })
      }
      .width('100%')
      .height('100%')
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .nestedScroll({
        scrollForward: NestedScrollMode.PARENT_FIRST,
        scrollBackward: NestedScrollMode.SELF_FIRST
      })

      if (this.previewImageUrl.length > 0) {
        Stack({ alignContent: Alignment.TopEnd }) {
          Image(this.previewImageUrl)
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Contain)
            .onClick(() => {
              this.previewImageUrl = '';
            })

          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.xmark')).fontSize(18).fontColor([Color.White])
          }
          .width(40)
          .height(40)
          .margin({ top: 16, right: 16 })
          .backgroundColor('#88000000')
          .onClick(() => {
            this.previewImageUrl = '';
          })
        }
        .width('100%')
        .height('100%')
        .backgroundColor('#E6000000')
      }
    }
    .width('100%')
    .height('100%')
  }
}

@ComponentV2
export struct AnnouncementSourcesSheetContent {
  @Param @Require sources: Array<AnnouncementSourceItem>;
  @Param accentHex: string = '#1668DC';
  @Param bottomInsetVp: number = 28;
  @Event onToggleSource: (sourceId: string) => void = () => {};
  @Event onSetAllFollowed: (followed: boolean) => void = () => {};

  build() {
    Scroll() {
      Column({ space: 10 }) {
        HdsServiceListCard({
          primaryText: AppPrefsService.str($r('app.string.ann_follow_all')),
          secondaryText: '',
          symbolRes: $r('sys.symbol.checkmark'),
          accentHex: this.accentHex,
          showArrow: false,
          onCardClick: () => this.onSetAllFollowed(true)
        })

        HdsServiceListCard({
          primaryText: AppPrefsService.str($r('app.string.ann_unfollow_all')),
          secondaryText: '',
          symbolRes: $r('sys.symbol.xmark'),
          accentHex: '#DC2626',
          showArrow: false,
          onCardClick: () => this.onSetAllFollowed(false)
        })

        ForEach(this.sources, (src: AnnouncementSourceItem) => {
          HdsSwitchListCard({
            primaryText: src.name,
            secondaryText: '',
            symbolRes: $r('sys.symbol.bell_fill'),
            accentHex: this.accentHex,
            checked: src.followed,
            onCheckedChange: () => this.onToggleSource(src.id)
          })
        }, (src: AnnouncementSourceItem) => `${src.id}-${src.followed}`)
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 4, bottom: Math.max(32, this.bottomInsetVp + 24) })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .nestedScroll({
      scrollForward: NestedScrollMode.PARENT_FIRST,
      scrollBackward: NestedScrollMode.SELF_FIRST
    })
  }
}
