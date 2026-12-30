import { SavedFriendSchedule } from '../model/ShuYoModels';

export interface ShareSlotItem {
  d: number;
  s: number;
  e: number;
  n: string;
}

export interface CompareMatrixRow {
  pairStart: number;
  label: string;
  cells: Array<boolean>;
}

export interface CompareMatrixResult {
  matrix: Array<CompareMatrixRow>;
  freeLabels: Array<string>;
}

function isBusyAtSlot(slots: Array<ShareSlotItem>, day: number, pairStart: number): boolean {
  for (let i = 0; i < slots.length; i++) {
    if (slots[i].d === day && slots[i].s <= pairStart + 1 && slots[i].e >= pairStart) {
      return true;
    }
  }
  return false;
}

export function buildCommonFreeMatrix(
  mySlots: Array<ShareSlotItem>,
  friendSlots: Array<ShareSlotItem>,
  weekdayNames: Array<string>
): CompareMatrixResult {
  const freeLabels: Array<string> = [];
  const matrix: Array<CompareMatrixRow> = [];
  const pairs: Array<number> = [1, 3, 5, 7, 9];
  for (let p = 0; p < pairs.length; p++) {
    const ps: number = pairs[p];
    const cells: Array<boolean> = [];
    for (let day = 1; day <= 5; day++) {
      const bothFree: boolean = !isBusyAtSlot(mySlots, day, ps) && !isBusyAtSlot(friendSlots, day, ps);
      cells.push(bothFree);
      if (bothFree) {
        freeLabels.push(`${weekdayNames[day - 1] ?? ''} 第${ps}-${ps + 1}节`);
      }
    }
    matrix.push({ pairStart: ps, label: `${ps}-${ps + 1}`, cells: cells });
  }
  return { matrix: matrix, freeLabels: freeLabels };
}

@ComponentV2
export struct ScheduleFriendCompareSection {
  @Param @Require savedFriends: Array<SavedFriendSchedule>;
  @Param @Require friendOwnerName: string;
  @Param @Require compareMatrix: Array<CompareMatrixRow>;
  @Param @Require weekdayNames: Array<string>;
  @Param @Require accentHex: string;

  @Event onCompareFriend: (friend: SavedFriendSchedule) => void = () => {};
  @Event onRemoveFriend: (id: string) => void = () => {};

  build() {
    Column({ space: 10 }) {
      if (this.savedFriends.length > 0) {
        Column({ space: 6 }) {
          Text(`已保存好友课表（${this.savedFriends.length}）`)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_secondary'))
            .width('100%')

          ForEach(this.savedFriends, (f: SavedFriendSchedule) => {
            Row({ space: 8 }) {
              Column({ space: 2 }) {
                Text(f.ownerName)
                  .fontSize(13)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.text_primary'))
                Text(`${f.termLabel} · ${f.sessions.length} 门课 · ${f.savedAt}`)
                  .fontSize(11)
                  .fontColor($r('app.color.text_tertiary'))
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
              .onClick(() => this.onCompareFriend(f))

              Text('对比')
                .fontSize(12)
                .fontColor(this.accentHex)
                .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                .borderRadius(10)
                .backgroundColor($r('app.color.surface_subtle'))
                .onClick(() => this.onCompareFriend(f))

              Text('删除')
                .fontSize(12)
                .fontColor('#DC2626')
                .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                .borderRadius(10)
                .backgroundColor('#FEE2E2')
                .onClick(() => this.onRemoveFriend(f.id))
            }
            .width('100%')
            .padding(10)
            .borderRadius($r('app.float.radius_item'))
            .backgroundColor($r('app.color.surface_subtle'))
          }, (f: SavedFriendSchedule) => `${f.id}-${f.savedAt}`)
        }
        .width('100%')
      }

      if (this.friendOwnerName.length > 0 && this.compareMatrix.length > 0) {
        Text($r('app.string.share_common_slots_fmt', this.friendOwnerName))
          .fontSize(12)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .width('100%')
          .margin({ top: 4 })

        Column({ space: 4 }) {
          Row({ space: 4 }) {
            Text('节次').width(42).fontSize(10).fontColor($r('app.color.text_tertiary')).textAlign(TextAlign.Center)
            ForEach([0, 1, 2, 3, 4], (dIdx: number) => {
              Text(this.weekdayNames[dIdx] ?? '')
                .layoutWeight(1)
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_secondary'))
                .textAlign(TextAlign.Center)
            }, (dIdx: number) => `hd-${dIdx}`)
          }
          .width('100%')

          ForEach(this.compareMatrix, (row: CompareMatrixRow) => {
            Row({ space: 4 }) {
              Text(row.label)
                .width(42)
                .fontSize(10)
                .fontColor($r('app.color.text_secondary'))
                .textAlign(TextAlign.Center)
              ForEach(row.cells, (isFree: boolean, cIdx: number) => {
                Text(isFree ? '空闲' : '有课')
                  .layoutWeight(1)
                  .height(28)
                  .fontSize(10.5)
                  .fontWeight(isFree ? FontWeight.Bold : FontWeight.Regular)
                  .fontColor(isFree ? '#0D9488' : $r('app.color.text_tertiary'))
                  .textAlign(TextAlign.Center)
                  .borderRadius(8)
                  .backgroundColor(isFree ? '#1A0D9488' : $r('app.color.surface_subtle'))
              }, (_c: boolean, cIdx: number) => `${row.pairStart}-${cIdx}-${this.friendOwnerName}`)
            }
            .width('100%')
          }, (row: CompareMatrixRow) => `m-${row.pairStart}-${this.friendOwnerName}`)
        }
        .width('100%')
      }
    }
    .width('100%')
  }
}
