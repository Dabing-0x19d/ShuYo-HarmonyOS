import { ShuYoStore } from '../data/ShuYoDemoStore';
import { LibraryBookingRecord, LibrarySeatItem } from '../model/ShuYoModels';
import { AppPrefsService } from './AppPrefsService';
import { ChaoxingLibraryClient } from './ChaoxingLibraryClient';
import {
  LibraryActionResult,
  LibraryAreaFetchResult,
  LibrarySeatFetchResult,
  LibraryVenueMeta,
  LiveLibraryAreaRef,
  SHU_LIBRARY_VENUES
} from './LibraryBookingTypes';
import { ShuSessionJar } from './ShuSessionJar';
import { ThereLibraryClient } from './ThereLibraryClient';

export {
  LibraryActionResult,
  LibraryAreaFetchResult,
  LibrarySeatFetchResult,
  LibraryVenueMeta,
  LiveLibraryAreaRef,
  SHU_LIBRARY_VENUES
};

/**
 * 上海大学图书馆预约统一调度门面（分派至 There 系统与超星系统）。
 */
export class LibraryBookingApiService {
  static activeLiveArea: LiveLibraryAreaRef | undefined = undefined;

  static async refreshVenueState(store: ShuYoStore): Promise<void> {
    if (!store.isLoggedIn) {
      return;
    }
    const slotLabel: string = store.activeLibrarySlotLabel;
    const areaRes = await LibraryBookingApiService.loadVenueAreasAndBookings(
      store.libraryVenueIndex,
      slotLabel,
      store.webVpnEnabled
    );
    if (areaRes.ok) {
      store.libraryBookings = areaRes.bookings;
      const area: LiveLibraryAreaRef | undefined = areaRes.areas[store.libraryAreaIndex] ?? areaRes.areas[0];
      LibraryBookingApiService.activeLiveArea = area;
      if (area !== undefined) {
        const seatRes = await LibraryBookingApiService.loadAreaSeats(
          store.libraryVenueIndex,
          area,
          slotLabel,
          store.webVpnEnabled
        );
        if (seatRes.ok && seatRes.seats.length > 0) {
          store.liveLibrarySeats = seatRes.seats;
          store.liveLibraryLoaded = true;
        }
      }
      store.dataRevision++;
    }
  }

  static parseSlotRange(slotLabel: string): Array<string> {
    const m: RegExpMatchArray | null = slotLabel.match(/(\d{2}:\d{2})\s*-\s*(\d{2}:\d{2})/);
    const isTomorrow: boolean = slotLabel.indexOf('明日') >= 0;
    const baseDate: Date = new Date(Date.now() + (isTomorrow ? 24 * 3600 * 1000 : 0));
    const dayStr: string = `${baseDate.getFullYear()}-${String(baseDate.getMonth() + 1).padStart(2, '0')}-${String(baseDate.getDate()).padStart(2, '0')}`;
    const start: string = m !== null ? m[1] : '08:30';
    const end: string = m !== null ? m[2] : '11:30';
    return [dayStr, start, end];
  }

  static async loadVenueAreasAndBookings(
    venueIndex: number,
    slotLabel: string,
    allowWebVpn: boolean
  ): Promise<LibraryAreaFetchResult> {
    if (!ShuSessionJar.hasSsoSession()) {
      return { ok: false, message: AppPrefsService.str($r('app.string.svc_lib_login_required')), areas: [], bookings: [] };
    }
    const venue: LibraryVenueMeta = SHU_LIBRARY_VENUES[venueIndex] ?? SHU_LIBRARY_VENUES[0];
    const parsedSlot: Array<string> = LibraryBookingApiService.parseSlotRange(slotLabel);
    if (venue.isChaoxing) {
      return await ChaoxingLibraryClient.loadAreasAndBookings(venue);
    }
    return await ThereLibraryClient.loadAreasAndBookings(venue, parsedSlot[0], allowWebVpn);
  }

  static async loadAreaSeats(
    venueIndex: number,
    area: LiveLibraryAreaRef,
    slotLabel: string,
    allowWebVpn: boolean
  ): Promise<LibrarySeatFetchResult> {
    const venue: LibraryVenueMeta = SHU_LIBRARY_VENUES[venueIndex] ?? SHU_LIBRARY_VENUES[0];
    const parsedSlot: Array<string> = LibraryBookingApiService.parseSlotRange(slotLabel);
    if (venue.isChaoxing || area.isChaoxing) {
      return await ChaoxingLibraryClient.loadSeats(area.areaId, parsedSlot[1], parsedSlot[2]);
    }
    return await ThereLibraryClient.loadAreaSeats(
      venue,
      area.areaId,
      parsedSlot[0],
      parsedSlot[1],
      parsedSlot[2],
      allowWebVpn
    );
  }

  static async submitBooking(
    venueIndex: number,
    area: LiveLibraryAreaRef,
    seat: LibrarySeatItem,
    slotLabel: string,
    allowWebVpn: boolean
  ): Promise<LibraryActionResult> {
    const venue: LibraryVenueMeta = SHU_LIBRARY_VENUES[venueIndex] ?? SHU_LIBRARY_VENUES[0];
    const parsedSlot: Array<string> = LibraryBookingApiService.parseSlotRange(slotLabel);
    if (venue.isChaoxing || area.isChaoxing) {
      return await ChaoxingLibraryClient.submitBooking(area.areaId, seat.seatNo, parsedSlot[1], parsedSlot[2]);
    }
    return await ThereLibraryClient.submitBooking(
      venue,
      area.areaId,
      seat.seatId,
      parsedSlot[0],
      parsedSlot[1],
      parsedSlot[2],
      allowWebVpn
    );
  }

  static async cancelBooking(rec: LibraryBookingRecord, allowWebVpn: boolean): Promise<LibraryActionResult> {
    if (rec.backend === 'chaoxing') {
      return await ChaoxingLibraryClient.cancelBooking(rec.id);
    }
    return await ThereLibraryClient.cancelBooking(rec.id, allowWebVpn);
  }

  static async signInBooking(rec: LibraryBookingRecord): Promise<LibraryActionResult> {
    if (rec.backend === 'chaoxing') {
      return await ChaoxingLibraryClient.signBooking(rec.id, rec.roomId ?? '', rec.seatNo);
    }
    return { ok: false, message: AppPrefsService.str($r('app.string.svc_lib_onsite_checkin')) };
  }

  static async finishOrSignbackBooking(rec: LibraryBookingRecord, allowWebVpn: boolean): Promise<LibraryActionResult> {
    if (rec.backend === 'chaoxing') {
      return await ChaoxingLibraryClient.signbackBooking(rec.id);
    }
    return await ThereLibraryClient.finishBooking(rec.id, allowWebVpn);
  }
}
