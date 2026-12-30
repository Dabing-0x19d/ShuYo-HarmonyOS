import { CARD_SHADOW } from '../common/ShuYoTheme';
import { LibraryBookingRecord } from '../model/ShuYoModels';
import { AppPrefsService } from '../services/AppPrefsService';
import { LibraryBookingApiService } from '../services/LibraryBookingApiService';

@ComponentV2
export struct LibraryReserveSheetContent {
  @Param @Require venueName: string;
  @Param @Require areaName: string;
  @Param @Require timeRange: string;
  @Param @Require seatNo: string;
  @Param @Require bookings: Array<LibraryBookingRecord>;
  @Param accentHex: string = '#1668DC';
  @Event onConfirmReserve: (seatNo: string) => void = () => {};
  @Event onCancelBooking: (bookingId: string) => void = () => {};
  @Event onNotifyAction: (title: string, msg: string) => void = () => {};
  @Event onRefreshBookings: () => void = () => {};

  build() {
    Scroll() {
      Column({ space: 14 }) {
        if (this.seatNo.length > 0) {
          Column({ space: 10 }) {
            Text($r('app.string.lib_confirm_seat_fmt', this.seatNo))
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_primary'))
            Text(`${this.venueName} · ${this.areaName}`)
              .fontSize(14)
              .fontColor($r('app.color.text_secondary'))
            Text($r('app.string.lib_slot_fmt', this.timeRange))
              .fontSize(13)
              .fontColor(this.accentHex)

            Button($r('app.string.lib_book_now_fmt', this.seatNo))
              .width('100%')
              .height(42)
              .borderRadius(21)
              .backgroundColor(this.accentHex)
              .fontColor(Color.White)
              .margin({ top: 4 })
              .onClick(() => this.onConfirmReserve(this.seatNo))
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding(16)
          .borderRadius($r('app.float.radius_card'))
          .backgroundColor($r('app.color.sheet_card_bg'))
          .shadow(CARD_SHADOW)
        }

        Text($r('app.string.lib_recent_bookings'))
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .width('100%')

        ForEach(this.bookings, (rec: LibraryBookingRecord) => {
          Row({ space: 12 }) {
            Column({ space: 3 }) {
              Text($r('app.string.lib_booking_item_fmt', rec.venueName, rec.areaName, rec.seatNo))
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
              Text(`${rec.day} · ${rec.timeRange}`)
                .fontSize(12)
                .fontColor($r('app.color.text_secondary'))
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)

            Row({ space: 6 }) {
              if (rec.canSign === true) {
                Button($r('app.string.lib_checkin_btn'))
                  .height(30)
                  .fontSize(11)
                  .borderRadius(15)
                  .backgroundColor(this.accentHex)
                  .fontColor(Color.White)
                  .onClick(() => {
                    void LibraryBookingApiService.signInBooking(rec).then((r) => {
                      this.onNotifyAction(AppPrefsService.str($r('app.string.lib_checkin_title')), r.message);
                      if (r.ok) {
                        this.onRefreshBookings();
                      }
                    });
                  })
              }
              if (rec.canFinish === true) {
                Button($r('app.string.lib_checkout_btn'))
                  .height(30)
                  .fontSize(11)
                  .borderRadius(15)
                  .backgroundColor('#FEF3C7')
                  .fontColor('#B45309')
                  .onClick(() => {
                    void LibraryBookingApiService.finishOrSignbackBooking(rec, true).then((r) => {
                      this.onNotifyAction(AppPrefsService.str($r('app.string.lib_checkout_title')), r.message);
                      if (r.ok) {
                        this.onRefreshBookings();
                      }
                    });
                  })
              }
              if (rec.status === AppPrefsService.str($r('app.string.lib_status_booked')) ||
                rec.status === AppPrefsService.str($r('app.string.lib_status_pending_checkin')) ||
                rec.canCancel === true) {
                Button($r('app.string.lib_cancel_btn'))
                  .height(30)
                  .fontSize(11)
                  .borderRadius(15)
                  .backgroundColor('#FEE2E2')
                  .fontColor('#DC2626')
                  .onClick(() => this.onCancelBooking(rec.id))
              } else if (rec.canFinish !== true && rec.canSign !== true) {
                Text(rec.status)
                  .fontSize(12)
                  .fontColor($r('app.color.text_tertiary'))
              }
            }
          }
          .width('100%')
          .padding(14)
          .borderRadius($r('app.float.radius_item'))
          .backgroundColor($r('app.color.sheet_card_bg'))
        }, (rec: LibraryBookingRecord) => `${rec.id}-${rec.status}`)
      }
      .width('100%')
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
  }
}
