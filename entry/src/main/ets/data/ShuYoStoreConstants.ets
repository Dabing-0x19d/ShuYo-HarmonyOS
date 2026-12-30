import { AcademicRankingInfo, LibraryBookingRecord, LibrarySeatItem } from '../model/ShuYoModels';
import { AppPrefsService } from '../services/AppPrefsService';

export const DEFAULT_FAVORITE_THEME_COLORS: Array<string> = [
  '#1668DC', '#0D9488', '#C2415C', '#4F46E5', '#D97706', '#059669'
];

export function getDefaultCampusNames(): Array<string> {
  return [
    AppPrefsService.str($r('app.string.campus_baoshan')),
    AppPrefsService.str($r('app.string.campus_yanchang')),
    AppPrefsService.str($r('app.string.campus_jiading'))
  ];
}

export function getDefaultClassroomBuildings(): Array<string> {
  return [
    AppPrefsService.str($r('app.string.building_all')),
    AppPrefsService.str($r('app.string.building_aj')),
    AppPrefsService.str($r('app.string.building_bj')),
    AppPrefsService.str($r('app.string.building_cj')),
    AppPrefsService.str($r('app.string.building_dj')),
    AppPrefsService.str($r('app.string.building_ej')),
    AppPrefsService.str($r('app.string.building_j'))
  ];
}

export function getDefaultClassroomSections(): Array<string> {
  return [
    AppPrefsService.str($r('app.string.section_opt_now')),
    AppPrefsService.str($r('app.string.section_opt_1_2')),
    AppPrefsService.str($r('app.string.section_opt_3_4')),
    AppPrefsService.str($r('app.string.section_opt_5_6')),
    AppPrefsService.str($r('app.string.section_opt_7_8')),
    AppPrefsService.str($r('app.string.section_opt_9_10')),
    AppPrefsService.str($r('app.string.section_opt_11_12'))
  ];
}

export function getDefaultClassroomTypes(): Array<string> {
  return [
    AppPrefsService.str($r('app.string.room_type_all')),
    AppPrefsService.str($r('app.string.room_type_normal')),
    AppPrefsService.str($r('app.string.room_type_study')),
    AppPrefsService.str($r('app.string.room_type_smart'))
  ];
}

export function getDefaultRateColleges(): Array<string> {
  return [
    AppPrefsService.str($r('app.string.college_all')),
    AppPrefsService.str($r('app.string.college_cs')),
    AppPrefsService.str($r('app.string.college_sci')),
    AppPrefsService.str($r('app.string.college_basic')),
    AppPrefsService.str($r('app.string.college_marx'))
  ];
}

export function getDefaultRateSortLabels(): Array<string> {
  return [
    AppPrefsService.str($r('app.string.rate_sort_score')),
    AppPrefsService.str($r('app.string.rate_sort_count')),
    AppPrefsService.str($r('app.string.rate_sort_grading'))
  ];
}

export function getDefaultLibraryVenues(): Array<string> {
  return [
    AppPrefsService.str($r('app.string.lib_venue_main')),
    AppPrefsService.str($r('app.string.lib_venue_24h')),
    AppPrefsService.str($r('app.string.lib_venue_yanchang_smart')),
    AppPrefsService.str($r('app.string.lib_venue_sci_art')),
    AppPrefsService.str($r('app.string.lib_venue_qwc')),
    AppPrefsService.str($r('app.string.lib_venue_jiading')),
    AppPrefsService.str($r('app.string.lib_venue_wenhui'))
  ];
}

export function getDefaultLibraryAreas(): Array<Array<string>> {
  return [
    [
      AppPrefsService.str($r('app.string.lib_area_main_e2')),
      AppPrefsService.str($r('app.string.lib_area_main_w2')),
      AppPrefsService.str($r('app.string.lib_area_main_s3'))
    ],
    [
      AppPrefsService.str($r('app.string.lib_area_24h_a')),
      AppPrefsService.str($r('app.string.lib_area_24h_b'))
    ],
    [AppPrefsService.str($r('app.string.lib_area_yc_smart'))],
    [AppPrefsService.str($r('app.string.lib_area_sci_art'))],
    [
      AppPrefsService.str($r('app.string.lib_area_qwc_outer')),
      AppPrefsService.str($r('app.string.lib_area_qwc_inner'))
    ],
    [
      AppPrefsService.str($r('app.string.lib_area_jd_1')),
      AppPrefsService.str($r('app.string.lib_area_jd_2'))
    ],
    [
      AppPrefsService.str($r('app.string.lib_area_wh_b')),
      AppPrefsService.str($r('app.string.lib_area_wh_c'))
    ]
  ];
}

export function getDefaultLibrarySlots(): Array<string> {
  return [
    AppPrefsService.str($r('app.string.lib_slot_today_1')),
    AppPrefsService.str($r('app.string.lib_slot_today_2')),
    AppPrefsService.str($r('app.string.lib_slot_today_3')),
    AppPrefsService.str($r('app.string.lib_slot_today_4')),
    AppPrefsService.str($r('app.string.lib_slot_tomorrow_1'))
  ];
}

export function createDefaultRankingInfo(): AcademicRankingInfo {
  return {
    termLabel: '学期1',
    collegeName: '学院1',
    majorName: '专业1',
    gpa: '0.00',
    collegeRank: 1,
    collegeCount: 100,
    majorRank: 1,
    majorCount: 30,
    plannedCourses: 10,
    passedCourses: 0,
    ongoingCourses: 0
  };
}

export function buildFallbackLibrarySeats(
  venueIndex: number,
  venueName: string,
  safeAreaIdx: number,
  areaName: string,
  slotText: string,
  bookings: Array<LibraryBookingRecord>
): Array<LibrarySeatItem> {
  const bookedStatus: string = AppPrefsService.str($r('app.string.lib_status_booked'));
  const bookedSeatNos: Array<string> = bookings
    .filter((b: LibraryBookingRecord) =>
      b.status === bookedStatus && b.venueName === venueName && b.areaName === areaName && b.timeRange === slotText
    )
    .map((b: LibraryBookingRecord) => b.seatNo);
  const seats: Array<LibrarySeatItem> = [];
  for (let i = 1; i <= 15; i++) {
    const seatNo: string = i < 10 ? `0${i}` : `${i}`;
    let status: string = 'free';
    if (bookedSeatNos.indexOf(seatNo) >= 0) {
      status = 'booked';
    } else if (i === 5) {
      status = 'disabled';
    } else if (i === 3 || i === 8 || i === 12) {
      status = 'busy';
    }
    seats.push({ seatId: `${venueIndex}-${safeAreaIdx}-${seatNo}`, seatNo: seatNo, status: status });
  }
  return seats;
}
