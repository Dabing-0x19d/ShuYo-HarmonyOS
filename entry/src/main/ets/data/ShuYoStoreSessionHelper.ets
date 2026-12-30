import { TermWeekHelper } from '../common/TermWeekHelper';
import {
  AcademicRankingInfo,
  CampusCardBillItem,
  ClassroomItem,
  LibraryBookingRecord,
  ProgressModuleNode,
  RateUnitItem,
  TermScheduleBundle
} from '../model/ShuYoModels';
import { AppPrefsService } from '../services/AppPrefsService';
import {
  createDemoCampusCardBills,
  createDemoProgressModules,
  createDemoScheduleBundles
} from './ShuYoFixtureData';
import { createDefaultRankingInfo } from './ShuYoStoreConstants';
import { ShuYoStore } from './ShuYoDemoStore';

export interface RealSessionBackup {
  studentId: string;
  studentName: string;
  eportalAccessToken: string;
  scheduleBundles: Array<TermScheduleBundle>;
  progressModules: Array<ProgressModuleNode>;
  rankingInfo: AcademicRankingInfo;
  campusCardBalance: number;
  campusCardStatus: string;
  campusCardBills: Array<CampusCardBillItem>;
  libraryBookings: Array<LibraryBookingRecord>;
  liveScheduleLoaded: boolean;
  liveProgressLoaded: boolean;
  liveOtpLoaded: boolean;
  webVpnConnected: boolean;
  shuyoStudentVerified: boolean;
}

/**
 * ShuYoStore 查询过滤、会话暂存与独立演示模式切换辅助类。
 */
export class ShuYoStoreSessionHelper {
  static resolveTargetSections(sectionIndex: number): Array<number> {
    if (sectionIndex === 0) {
      const now: Date = new Date();
      const mins: number = now.getHours() * 60 + now.getMinutes();
      if (mins < 580) { return [1, 2]; }
      if (mins < 700) { return [3, 4]; }
      if (mins < 880) { return [5, 6]; }
      if (mins < 1000) { return [7, 8]; }
      if (mins < 1180) { return [9, 10]; }
      return [11, 12];
    }
    const sectionPairs: Array<Array<number>> = [[1, 2], [1, 2], [3, 4], [5, 6], [7, 8], [9, 10], [11, 12]];
    return sectionPairs[sectionIndex] ?? [1, 2];
  }

  static filterClassrooms(store: ShuYoStore): Array<ClassroomItem> {
    const allBuildings: string = AppPrefsService.str($r('app.string.building_all'));
    const allTypes: string = AppPrefsService.str($r('app.string.room_type_all'));
    const campus: string = store.campusNames[store.classroomCampusIndex] ?? store.campusNames[0] ?? '';
    const building: string = store.classroomBuildings[store.classroomBuildingIndex] ?? allBuildings;
    const roomType: string = store.classroomTypes[store.classroomTypeIndex] ?? allTypes;
    const targetSections: Array<number> = ShuYoStoreSessionHelper.resolveTargetSections(store.classroomSectionIndex);

    return store.classrooms.filter((room: ClassroomItem) => {
      if (room.campusName !== campus) { return false; }
      if (building !== allBuildings && room.buildingName !== building) { return false; }
      if (roomType !== allTypes && room.roomType !== roomType) { return false; }
      for (let i = 0; i < targetSections.length; i++) {
        if (room.occupiedSections.indexOf(targetSections[i]) >= 0) {
          return false;
        }
      }
      return true;
    });
  }

  static filterRateUnits(store: ShuYoStore): Array<RateUnitItem> {
    const allColleges: string = AppPrefsService.str($r('app.string.college_all'));
    const generousTag: string = AppPrefsService.str($r('app.string.grading_generous'));
    const fairTag: string = AppPrefsService.str($r('app.string.grading_fair'));
    const college: string = store.rateColleges[store.rateCollegeIndex] ?? allColleges;
    const list: Array<RateUnitItem> = store.rateUnits.filter((item: RateUnitItem) =>
      college === allColleges || item.college === college
    );
    if (store.rateSortIndex === 1) {
      return [...list].sort((a: RateUnitItem, b: RateUnitItem) => b.reviewCount - a.reviewCount);
    }
    if (store.rateSortIndex === 2) {
      return [...list].sort((a: RateUnitItem, b: RateUnitItem) => {
        const sA: number = a.gradingTag === generousTag ? 3 : (a.gradingTag === fairTag ? 2 : 1);
        const sB: number = b.gradingTag === generousTag ? 3 : (b.gradingTag === fairTag ? 2 : 1);
        return sB !== sA ? sB - sA : b.averageScore - a.averageScore;
      });
    }
    return [...list].sort((a: RateUnitItem, b: RateUnitItem) => b.averageScore - a.averageScore);
  }

  static captureRealSession(store: ShuYoStore): RealSessionBackup {
    return {
      studentId: store.studentId,
      studentName: store.studentName,
      eportalAccessToken: store.eportalAccessToken,
      scheduleBundles: store.scheduleBundles,
      progressModules: store.progressModules,
      rankingInfo: store.rankingInfo,
      campusCardBalance: store.campusCardBalance,
      campusCardStatus: store.campusCardStatus,
      campusCardBills: store.campusCardBills,
      libraryBookings: store.libraryBookings,
      liveScheduleLoaded: store.liveScheduleLoaded,
      liveProgressLoaded: store.liveProgressLoaded,
      liveOtpLoaded: store.liveOtpLoaded,
      webVpnConnected: store.webVpnConnected,
      shuyoStudentVerified: store.shuyoStudentVerified
    };
  }

  static applyDemoPreviewData(store: ShuYoStore): void {
    store.demoModeEnabled = true;
    store.isDemoMode = true;
    store.isLoggedIn = false;
    store.studentId = '22120001';
    store.studentName = AppPrefsService.str($r('app.string.default_student_name'));
    store.liveScheduleLoaded = false;
    store.liveProgressLoaded = false;
    store.liveOtpLoaded = false;
    store.scheduleBundles = createDemoScheduleBundles(store.studentName, store.studentId);
    store.selectedTermIndex = 0;
    store.selectedWeek = TermWeekHelper.computeCurrentWeek(store.scheduleBundles[0].termKey);
    store.progressModules = createDemoProgressModules();
    store.rankingInfo = createDefaultRankingInfo();
    store.campusCardBalance = 128.60;
    store.campusCardStatus = AppPrefsService.str($r('app.string.status_normal'));
    store.campusCardBills = createDemoCampusCardBills();
    store.refreshOtpCode();
    store.dataRevision++;
  }

  static restoreRealSession(store: ShuYoStore, snap: RealSessionBackup): void {
    store.isLoggedIn = true;
    store.isDemoMode = false;
    store.studentId = snap.studentId;
    store.studentName = snap.studentName;
    store.eportalAccessToken = snap.eportalAccessToken;
    store.scheduleBundles = snap.scheduleBundles;
    store.selectedTermIndex = 0;
    store.progressModules = snap.progressModules;
    store.rankingInfo = snap.rankingInfo;
    store.campusCardBalance = snap.campusCardBalance;
    store.campusCardStatus = snap.campusCardStatus;
    store.campusCardBills = snap.campusCardBills;
    store.libraryBookings = snap.libraryBookings;
    store.liveScheduleLoaded = snap.liveScheduleLoaded;
    store.liveProgressLoaded = snap.liveProgressLoaded;
    store.liveOtpLoaded = snap.liveOtpLoaded;
    store.webVpnConnected = snap.webVpnConnected;
    store.shuyoStudentVerified = snap.shuyoStudentVerified;
    store.dataRevision++;
  }

  static submitReview(
    units: Array<RateUnitItem>,
    unitId: string,
    overall: number,
    grading: string,
    tags: Array<string>
  ): Array<RateUnitItem> {
    return units.map((item: RateUnitItem) => {
      if (item.id !== unitId) {
        return item;
      }
      const isNew: boolean = item.myOverall === 0;
      const newCount: number = isNew ? item.reviewCount + 1 : item.reviewCount;
      const newAvg: number = Number(
        ((item.averageScore * item.reviewCount + (overall + 5)) / (item.reviewCount + 1)).toFixed(1)
      );
      return {
        id: item.id,
        courseCode: item.courseCode,
        courseName: item.courseName,
        teacherName: item.teacherName,
        college: item.college,
        credits: item.credits,
        averageScore: newAvg,
        reviewCount: newCount,
        gradingTag: grading.length > 0 ? grading : item.gradingTag,
        highlightTags: tags.length > 0 ? tags : item.highlightTags,
        inMySchedule: item.inMySchedule,
        myOverall: overall,
        myGrading: grading,
        myExperienceTags: tags
      };
    });
  }

  static createLibraryBookingRecord(store: ShuYoStore, seatNo: string): LibraryBookingRecord {
    const venueName: string = store.libraryVenues[store.libraryVenueIndex] ?? AppPrefsService.str($r('app.string.lib_venue_main'));
    const areaList: Array<string> = store.currentLibraryAreaNames;
    const areaName: string = areaList[Math.min(store.libraryAreaIndex, areaList.length - 1)];
    const now: Date = new Date(Date.now() + store.libraryDayOffset * 24 * 3600 * 1000);
    const dayStr: string = `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, '0')}-${String(now.getDate()).padStart(2, '0')}`;
    return {
      id: `bk-${Date.now()}`,
      venueName: venueName,
      areaName: areaName,
      seatNo: seatNo,
      day: dayStr,
      timeRange: store.activeLibrarySlotLabel,
      status: AppPrefsService.str($r('app.string.lib_status_booked'))
    };
  }

  static cancelBookingById(bookings: Array<LibraryBookingRecord>, bookingId: string): Array<LibraryBookingRecord> {
    return bookings.map((b: LibraryBookingRecord) => b.id === bookingId
      ? {
          id: b.id, venueName: b.venueName, areaName: b.areaName,
          seatNo: b.seatNo, day: b.day, timeRange: b.timeRange,
          status: AppPrefsService.str($r('app.string.lib_status_cancelled'))
        }
      : b
    );
  }
}
