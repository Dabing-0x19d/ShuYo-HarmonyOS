import { LibraryBookingRecord, LibrarySeatItem } from '../model/ShuYoModels';

export interface LibraryVenueMeta {
  id: string;
  label: string;
  roomType: string;
  mobilePath: string;
  showChecks: boolean;
  isChaoxing: boolean;
  chaoxingKeyword: string;
}

export const SHU_LIBRARY_VENUES: Array<LibraryVenueMeta> = [
  { id: 'library', label: '校本部图书馆', roomType: 'LIB_SEAT', mobilePath: '/mobile/libseat', showChecks: true, isChaoxing: false, chaoxingKeyword: '' },
  { id: 'studySpace', label: '24H学习空间', roomType: 'STATION', mobilePath: '/mobile/seat2021', showChecks: true, isChaoxing: false, chaoxingKeyword: '' },
  { id: 'yanchang', label: '延长智能中心', roomType: 'SEAT', mobilePath: '/mobile/seat-mgr', showChecks: false, isChaoxing: false, chaoxingKeyword: '' },
  { id: 'scienceArt', label: '科学与艺术中心', roomType: 'CS_SEAT', mobilePath: '/mobile/csseat', showChecks: false, isChaoxing: false, chaoxingKeyword: '' },
  { id: 'qianweichang', label: '钱伟长图书馆', roomType: 'CX_QWC', mobilePath: '', showChecks: false, isChaoxing: true, chaoxingKeyword: '钱伟长' },
  { id: 'jiading', label: '嘉定联合馆', roomType: 'CX_JD', mobilePath: '', showChecks: false, isChaoxing: true, chaoxingKeyword: '嘉定' },
  { id: 'wenhui', label: '延长文荟馆', roomType: 'CX_WH', mobilePath: '', showChecks: false, isChaoxing: true, chaoxingKeyword: '文荟' }
];

export interface LiveLibraryAreaRef {
  areaId: string;
  name: string;
  venueId: string;
  isChaoxing: boolean;
}

export interface LibraryActionResult {
  ok: boolean;
  message: string;
  bookingId?: string;
}

export interface LibraryAreaFetchResult {
  ok: boolean;
  message: string;
  areas: Array<LiveLibraryAreaRef>;
  bookings: Array<LibraryBookingRecord>;
}

export interface LibrarySeatFetchResult {
  ok: boolean;
  message: string;
  seats: Array<LibrarySeatItem>;
}
