import { WindowEnvState } from '../common/WindowEnvState';
import { ShuYoStore } from '../data/ShuYoDemoStore';
import {
  AnnouncementItem,
  CampusSystemMode,
  CourseSession,
  RateUnitItem,
  SubPageRoute
} from '../model/ShuYoModels';
import { HomeTabPage } from './HomeTabPage';
import { ProgressTabPage } from './ProgressTabPage';
import { RateTabPage } from './RateTabPage';
import { ReminderTabPage } from './ReminderTabPage';
import { ScheduleTabPage } from './ScheduleTabPage';

@ComponentV2
export struct MainTabContentHost {
  @Param @Require activeTabIndex: number;
  @Param @Require store: ShuYoStore;
  @Param @Require env: WindowEnvState;

  @Event onOpenRoute: (route: SubPageRoute) => void = () => {};
  @Event onSwitchToSchedule: () => void = () => {};
  @Event onOpenCampusCardSheet: () => void = () => {};
  @Event onOpenOtpSheet: () => void = () => {};
  @Event onOpenLoginSheet: () => void = () => {};
  @Event onOpenAnnouncementSheet: (item: AnnouncementItem) => void = () => {};
  @Event onOpenAnnouncementSources: () => void = () => {};
  @Event onSelectRateUnit: (unit: RateUnitItem) => void = () => {};
  @Event onSelectCourse: (course: CourseSession) => void = () => {};
  @Event onNotify: (title: string, msg: string) => void = () => {};

  private reminderTabIndex(): number {
    return this.store.campusSystem === CampusSystemMode.UNDERGRADUATE ? 2 : 1;
  }

  build() {
    if (this.activeTabIndex === 0) {
      HomeTabPage({
        store: this.store,
        env: this.env,
        onOpenRoute: (route: SubPageRoute) => this.onOpenRoute(route),
        onSwitchToSchedule: () => this.onSwitchToSchedule(),
        onOpenCampusCardSheet: () => this.onOpenCampusCardSheet(),
        onOpenOtpSheet: () => this.onOpenOtpSheet(),
        onOpenLoginSheet: () => this.onOpenLoginSheet(),
        onOpenAnnouncementSheet: (item: AnnouncementItem) => this.onOpenAnnouncementSheet(item)
      })
    } else if (this.store.campusSystem === CampusSystemMode.UNDERGRADUATE && this.activeTabIndex === 1) {
      RateTabPage({
        store: this.store,
        env: this.env,
        onSelectRateUnit: (unit: RateUnitItem) => this.onSelectRateUnit(unit),
        onOpenSettings: () => this.onOpenRoute(SubPageRoute.SETTINGS),
        onNotify: (t: string, m: string) => this.onNotify(t, m)
      })
    } else if (this.activeTabIndex === this.reminderTabIndex()) {
      ReminderTabPage({
        store: this.store,
        env: this.env,
        onOpenRoute: (route: SubPageRoute) => this.onOpenRoute(route),
        onOpenAnnouncementSources: () => this.onOpenAnnouncementSources(),
        onSwitchToSchedule: () => this.onSwitchToSchedule(),
        onOpenSettings: () => this.onOpenRoute(SubPageRoute.SETTINGS),
        onNotify: (t: string, m: string) => this.onNotify(t, m)
      })
    } else if (this.store.campusSystem === CampusSystemMode.UNDERGRADUATE && this.activeTabIndex === 3) {
      ProgressTabPage({
        store: this.store,
        env: this.env,
        onOpenSettings: () => this.onOpenRoute(SubPageRoute.SETTINGS),
        onNotify: (t: string, m: string) => this.onNotify(t, m)
      })
    } else {
      ScheduleTabPage({
        store: this.store,
        env: this.env,
        onSelectCourse: (course: CourseSession) => this.onSelectCourse(course),
        onOpenScheduleShare: () => this.onOpenRoute(SubPageRoute.SCHEDULE_SHARE),
        onOpenSettings: () => this.onOpenRoute(SubPageRoute.SETTINGS),
        onNotify: (t: string, m: string) => this.onNotify(t, m)
      })
    }
  }
}
