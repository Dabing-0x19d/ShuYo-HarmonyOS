import { pasteboard } from '@kit.BasicServicesKit';
import { MaterialPresetMode } from '../common/MaterialManager';
import { WindowEnvState } from '../common/WindowEnvState';
import { ShuYoStore } from '../data/ShuYoDemoStore';
import {
  ActiveSheetKind,
  AnnouncementItem,
  AnnouncementSourceItem,
  CampusSystemMode,
  ClassroomItem,
  CourseSession,
  LibraryBookingRecord,
  LibrarySeatItem,
  RateUnitItem
} from '../model/ShuYoModels';
import { AppPrefsService } from '../services/AppPrefsService';
import { CampusOpenDataSync } from '../services/CampusOpenDataSync';
import { CourseReviewStudentApi } from '../services/CourseReviewStudentApi';
import { LibraryBookingApiService } from '../services/LibraryBookingApiService';
import { LiveViewService } from '../services/LiveViewService';
import { ReminderService } from '../services/ReminderService';
import { ShuEportalService } from '../services/ShuEportalService';
import { ShuYoBackendService } from '../services/ShuYoBackendService';
import { WidgetDataBridge } from '../services/WidgetDataBridge';
import { AccountStyleSheetContent } from './AccountStyleSheet';
import { AnnouncementDetailSheetContent, AnnouncementSourcesSheetContent } from './AnnouncementSheet';
import { CampusCardSheetContent } from './CampusCardSheet';
import { ClassroomDetailSheetContent } from './ClassroomDetailSheet';
import { CourseDetailSheetContent } from './CourseDetailSheet';
import { LibraryReserveSheetContent } from './LibraryReserveSheet';
import { OtpTokenSheetContent } from './OtpTokenSheet';
import { RateDetailSheetContent } from './RateDetailSheet';
import { ShuLoginSheetContent } from './ShuLoginSheet';

/**
 * 统一 bindSheet 内容分发组件，将所有半模态视图集中解耦管理。
 */
@ComponentV2
export struct SheetHostContent {
  @Param @Require sheetKind: ActiveSheetKind;
  @Param @Require store: ShuYoStore;
  @Param @Require env: WindowEnvState;
  @Param selectedCourse: CourseSession | undefined = undefined;
  @Param selectedRateUnit: RateUnitItem | undefined = undefined;
  @Param selectedAnnouncement: AnnouncementItem | undefined = undefined;
  @Param selectedClassroom: ClassroomItem | undefined = undefined;
  @Param selectedSeatNo: string = '';

  @Event onCloseSheet: () => void = () => {};
  @Event onJumpRateByCode: (courseCode: string, courseName: string) => void = () => {};
  @Event onNotify: (title: string, msg: string) => void = () => {};

  private persistPrefs(): void {
    const ctx = this.getUIContext().getHostContext();
    void AppPrefsService.savePreferences(ctx, this.store);
    WidgetDataBridge.syncSnapshotAndReloadForms(ctx, this.store);
  }

  build() {
    Column() {
      if (this.sheetKind === ActiveSheetKind.COURSE_DETAIL && this.selectedCourse !== undefined) {
        CourseDetailSheetContent({
          session: this.selectedCourse,
          accentHex: this.store.activeAccentHex,
          immersiveEnabled: this.store.immersiveEnabled,
          showRateButton: this.store.campusSystem === CampusSystemMode.UNDERGRADUATE,
          onToggleReminder: (courseId: string) => {
            const enabled: boolean = this.store.toggleCourseReminder(courseId);
            const ctx = this.getUIContext().getHostContext();
            void AppPrefsService.saveReminderSettings(ctx, this.store);
            if (this.store.agentReminderEnabled) {
              void ReminderService.syncAllReminders(ctx, this.store, false);
            }
            this.onNotify(
              enabled
                ? AppPrefsService.str($r('app.string.host_reminder_on'))
                : AppPrefsService.str($r('app.string.host_reminder_off')),
              this.selectedCourse?.courseName ?? ''
            );
          },
          onOpenRate: (code: string, name: string) => this.onJumpRateByCode(code, name)
        })
      } else if (this.sheetKind === ActiveSheetKind.CAMPUS_CARD) {
        CampusCardSheetContent({
          balance: this.store.campusCardBalance,
          statusText: this.store.campusCardStatus,
          studentId: this.store.studentId,
          bills: this.store.campusCardBills,
          accentHex: this.store.activeAccentHex,
          immersiveEnabled: this.store.immersiveEnabled,
          isDark: this.env.isDarkMode,
          bottomInsetVp: this.env.bottomInsetVp,
          dataRevision: this.store.dataRevision,
          onRefreshCard: () => {
            if (this.store.isLoggedIn && this.store.eportalAccessToken.length > 0) {
              void ShuEportalService.fetchCardAndProfile(this.store.eportalAccessToken, this.store.studentId, 180)
                .then((res) => {
                  if (res.ok) {
                    this.store.applyRealLogin(
                      res.studentId,
                      res.studentName,
                      res.accessToken,
                      res.cardBalance,
                      res.cardStatus,
                      res.bills
                    );
                    this.onNotify(
                      AppPrefsService.str($r('app.string.host_card_synced')),
                      AppPrefsService.fmt($r('app.string.host_card_bal_fmt'), this.store.campusCardBalance.toFixed(2))
                    );
                  } else {
                    this.onNotify(AppPrefsService.str($r('app.string.host_card_sync_fail')), res.message);
                  }
                });
            } else {
              this.onNotify(
                AppPrefsService.str($r('app.string.home_campus_card')),
                AppPrefsService.str($r('app.string.host_card_login_hint'))
              );
            }
          }
        })
      } else if (this.sheetKind === ActiveSheetKind.OTP_TOKEN) {
        OtpTokenSheetContent({
          code: this.store.otpCode,
          remainingSec: this.store.otpRemainingSec,
          studentId: this.store.studentId,
          accentHex: this.store.activeAccentHex,
          pointLightEnabled: this.store.pointLightEnabled,
          onRefreshNow: () => {
            if (this.store.isLoggedIn) {
              void CampusOpenDataSync.syncLiveOtp(this.store).then((res) => {
                this.onNotify(
                  AppPrefsService.str($r('app.string.nav_otp_token')),
                  res.ok ? `${res.code}（${res.message}）` : res.message
                );
              });
            } else {
              this.store.refreshOtpCode();
              this.onNotify(
                AppPrefsService.str($r('app.string.host_demo_otp_refreshed')),
                AppPrefsService.fmt($r('app.string.host_demo_otp_fmt'), this.store.otpCode)
              );
            }
          },
          onCopyCode: (code: string) => {
            try {
              const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, code);
              pasteboard.getSystemPasteboard().setDataSync(data);
            } catch (_e) {
              // ignore
            }
            this.onNotify(
              AppPrefsService.str($r('app.string.host_otp_copied')),
              AppPrefsService.fmt($r('app.string.host_otp_copied_fmt'), code, this.store.otpRemainingSec)
            );
          }
        })
      } else if (this.sheetKind === ActiveSheetKind.RATE_DETAIL && this.selectedRateUnit !== undefined) {
        RateDetailSheetContent({
          unit: this.selectedRateUnit,
          accentHex: this.store.activeAccentHex,
          immersiveEnabled: this.store.immersiveEnabled,
          isDark: this.env.isDarkMode,
          isAnimationReduced: this.env.isAnimationReduced,
          onNotify: (t: string, m: string) => this.onNotify(t, m),
          onSubmitReview: (
            unitId: string,
            overall: number,
            grading: string,
            tags: Array<string>,
            singleAnswers?: Record<string, string>,
            multiAnswers?: Record<string, Array<string>>
          ) => {
            this.store.submitCourseReview(unitId, overall, grading, tags);
            this.onCloseSheet();
            const token: string = ShuYoBackendService.getStudentToken();
            if (token.length > 0 && unitId.startsWith('u_')) {
              const savePromise = (singleAnswers !== undefined || multiAnswers !== undefined)
                ? CourseReviewStudentApi.saveReviewAnswers(
                  token,
                  unitId,
                  overall,
                  singleAnswers ?? {},
                  multiAnswers ?? {}
                )
                : CourseReviewStudentApi.saveReview(token, unitId, overall, grading, tags);
              void savePromise.then((r) => {
                this.onNotify(AppPrefsService.str($r('app.string.rate_sync_title')), r.message);
              });
            } else {
              this.onNotify(
                AppPrefsService.str($r('app.string.host_rate_saved_local')),
                AppPrefsService.str($r('app.string.host_rate_saved_hint'))
              );
            }
          },
          onDeleteReview: (unitId: string) => {
            const token: string = ShuYoBackendService.getStudentToken();
            void CourseReviewStudentApi.deleteReview(token, unitId).then((r) => {
              this.onCloseSheet();
              this.onNotify(AppPrefsService.str($r('app.string.host_rate_deleted')), r.message);
            });
          }
        })
      } else if (this.sheetKind === ActiveSheetKind.ANNOUNCEMENT_DETAIL && this.selectedAnnouncement !== undefined) {
        AnnouncementDetailSheetContent({
          item: this.selectedAnnouncement,
          accentHex: this.store.activeAccentHex,
          onNotify: (t: string, m: string) => this.onNotify(t, m)
        })
      } else if (this.sheetKind === ActiveSheetKind.ANNOUNCEMENT_SOURCES) {
        AnnouncementSourcesSheetContent({
          sources: this.store.announcementSources,
          accentHex: this.store.activeAccentHex,
          bottomInsetVp: this.env.bottomInsetVp,
          onToggleSource: (sourceId: string) => {
            this.store.toggleAnnouncementSource(sourceId);
            void AppPrefsService.saveFollowedSources(this.getUIContext().getHostContext(), this.store);
            void CampusOpenDataSync.syncAnnouncements(this.store, [sourceId], false);
          },
          onSetAllFollowed: (followed: boolean) => {
            this.store.announcementSources = this.store.announcementSources.map(
              (src: AnnouncementSourceItem): AnnouncementSourceItem => ({
                id: src.id,
                name: src.name,
                followed: followed
              })
            );
            void AppPrefsService.saveFollowedSources(this.getUIContext().getHostContext(), this.store);
            if (followed) {
              const allIds: Array<string> = this.store.announcementSources.map((s: AnnouncementSourceItem) => s.id);
              void CampusOpenDataSync.syncAnnouncements(this.store, allIds, false);
            }
            this.onNotify(
              AppPrefsService.str($r('app.string.host_ann_sources')),
              followed
                ? AppPrefsService.str($r('app.string.host_ann_followed_all'))
                : AppPrefsService.str($r('app.string.host_ann_unfollowed_all'))
            );
          }
        })
      } else if (this.sheetKind === ActiveSheetKind.LIBRARY_RESERVE) {
        LibraryReserveSheetContent({
          venueName: this.store.libraryVenues[this.store.libraryVenueIndex] ?? AppPrefsService.str($r('app.string.lib_venue_main')),
          areaName: this.store.currentLibraryAreaNames[this.store.libraryAreaIndex] ?? AppPrefsService.str($r('app.string.lib_area_main_e2')),
          timeRange: this.store.activeLibrarySlotLabel,
          seatNo: this.selectedSeatNo,
          bookings: this.store.libraryBookings,
          accentHex: this.store.activeAccentHex,
          onConfirmReserve: (seatNo: string) => {
            const liveArea = LibraryBookingApiService.activeLiveArea;
            const liveSeat: LibrarySeatItem | undefined = this.store.liveLibrarySeats.find(
              (s: LibrarySeatItem) => s.seatNo === seatNo
            );
            if (this.store.liveLibraryLoaded && liveArea !== undefined && liveSeat !== undefined) {
              const slotLabel: string = this.store.activeLibrarySlotLabel;
              this.onCloseSheet();
              void LibraryBookingApiService.submitBooking(
                this.store.libraryVenueIndex,
                liveArea,
                liveSeat,
                slotLabel,
                this.store.webVpnEnabled
              ).then((res) => {
                this.onNotify(AppPrefsService.str($r('app.string.nav_library_booking')), res.message);
                if (res.ok) {
                  void LibraryBookingApiService.refreshVenueState(this.store).then(() => {
                    const ctx = this.getUIContext().getHostContext();
                    void ReminderService.syncAllReminders(ctx, this.store, false);
                    void LiveViewService.syncLibraryLiveView(ctx, this.store);
                  });
                }
              });
              return;
            }
            const rec = this.store.reserveLibrarySeat(seatNo);
            const ctx = this.getUIContext().getHostContext();
            void ReminderService.syncAllReminders(ctx, this.store, false);
            void LiveViewService.syncLibraryLiveView(ctx, this.store);
            this.onCloseSheet();
            this.onNotify(
              AppPrefsService.str($r('app.string.host_seat_booked_ok')),
              AppPrefsService.fmt($r('app.string.host_seat_booked_fmt'), rec.venueName, rec.seatNo)
            );
          },
          onCancelBooking: (bookingId: string) => {
            const target: LibraryBookingRecord | undefined = this.store.libraryBookings.find(
              (b: LibraryBookingRecord) => b.id === bookingId
            );
            if (target !== undefined && (target.backend === 'there' || target.backend === 'chaoxing')) {
              void LibraryBookingApiService.cancelBooking(target, this.store.webVpnEnabled).then((res) => {
                if (res.ok) {
                  this.store.cancelLibraryBooking(bookingId);
                  void LibraryBookingApiService.refreshVenueState(this.store).then(() => {
                    const ctx = this.getUIContext().getHostContext();
                    void ReminderService.syncAllReminders(ctx, this.store, false);
                    void LiveViewService.syncLibraryLiveView(ctx, this.store);
                  });
                }
                this.onNotify(AppPrefsService.str($r('app.string.nav_library_booking')), res.message);
              });
            } else {
              this.store.cancelLibraryBooking(bookingId);
              const ctx = this.getUIContext().getHostContext();
              void ReminderService.syncAllReminders(ctx, this.store, false);
              void LiveViewService.syncLibraryLiveView(ctx, this.store);
              this.onNotify(
                AppPrefsService.str($r('app.string.host_booking_cancelled')),
                AppPrefsService.str($r('app.string.host_seat_released'))
              );
            }
          },
          onNotifyAction: (t: string, m: string) => this.onNotify(t, m),
          onRefreshBookings: () => {
            void LibraryBookingApiService.refreshVenueState(this.store);
          }
        })
      } else if (this.sheetKind === ActiveSheetKind.CLASSROOM_DETAIL && this.selectedClassroom !== undefined) {
        ClassroomDetailSheetContent({
          classroom: this.selectedClassroom,
          accentHex: this.store.activeAccentHex
        })
      } else if (this.sheetKind === ActiveSheetKind.SHU_LOGIN) {
        ShuLoginSheetContent({
          store: this.store,
          isDark: this.env.isDarkMode,
          onLoginSuccess: () => this.onCloseSheet(),
          onNotify: (t: string, m: string) => this.onNotify(t, m)
        })
      } else if (this.sheetKind === ActiveSheetKind.ACCOUNT_AND_STYLE) {
        AccountStyleSheetContent({
          studentName: this.store.studentName,
          studentId: this.store.studentId,
          campusSystem: this.store.campusSystem,
          preferredCampusIndex: this.store.preferredCampusIndex,
          campusNames: this.store.campusNames,
          webVpnEnabled: this.store.webVpnEnabled,
          skyEnabled: this.store.campusSkyEnabled,
          immersiveEnabled: this.store.immersiveEnabled,
          pointLightEnabled: this.store.pointLightEnabled,
          pointLightBright: this.store.pointLightBright,
          materialPreset: this.store.materialPreset,
          paletteId: this.store.paletteId,
          activeAccentHex: this.store.activeAccentHex,
          favoriteColors: this.store.favoriteThemeColors,
          isDark: this.env.isDarkMode,
          onSystemChange: (mode: CampusSystemMode) => {
            this.store.campusSystem = mode;
            this.persistPrefs();
          },
          onCampusChange: (idx: number) => {
            this.store.preferredCampusIndex = idx;
            this.store.classroomCampusIndex = idx;
            this.persistPrefs();
          },
          onWebVpnChange: (enabled: boolean) => {
            this.store.webVpnEnabled = enabled;
            this.persistPrefs();
          },
          onSkyChange: (enabled: boolean) => {
            this.store.campusSkyEnabled = enabled;
            this.persistPrefs();
          },
          onImmersiveChange: (enabled: boolean) => {
            this.store.immersiveEnabled = enabled;
          },
          onPointLightChange: (enabled: boolean) => {
            this.store.pointLightEnabled = enabled;
          },
          onToggleLightBright: () => {
            this.store.pointLightBright = !this.store.pointLightBright;
          },
          onPresetChange: (preset: MaterialPresetMode) => {
            this.store.materialPreset = preset;
          },
          onPaletteChange: (pid: string) => {
            this.store.paletteId = pid;
            this.store.customAccentHex = '';
            this.persistPrefs();
          },
          onCustomColorChange: (hex: string) => {
            this.store.customAccentHex = hex;
            this.persistPrefs();
          },
          onFavoritesUpdate: (list: Array<string>) => {
            this.store.favoriteThemeColors = list;
            this.persistPrefs();
          }
        })
      }
    }
    .width('100%')
    .height('100%')
  }
}
