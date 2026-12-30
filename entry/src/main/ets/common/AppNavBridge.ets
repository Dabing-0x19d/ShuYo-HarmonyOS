import { AnnouncementItem, ClassroomItem } from '../model/ShuYoModels';

export interface NavBridgeCallbacks {
  onSelectClassroom: (room: ClassroomItem) => void;
  onOpenAnnouncementDetail: (item: AnnouncementItem) => void;
  onOpenAnnouncementSources: () => void;
  onSelectLibrarySeat: (seatNo: string) => void;
  onOpenMyLibraryBookings: () => void;
  onOpenLoginSheet: () => void;
  onNotify: (title: string, msg: string) => void;
}

/**
 * 系统路由表（router_map.json）二级页共享回调桥接：
 * 由 Index 在挂载时注册，供各 HdsNavDestination Builder 统一触发 bindSheet 与沉浸 Toast。
 */
export class AppNavBridge {
  private static callbacks: NavBridgeCallbacks | undefined = undefined;

  static register(cb: NavBridgeCallbacks): void {
    AppNavBridge.callbacks = cb;
  }

  static openClassroomDetail(room: ClassroomItem): void {
    AppNavBridge.callbacks?.onSelectClassroom(room);
  }

  static openAnnouncementDetail(item: AnnouncementItem): void {
    AppNavBridge.callbacks?.onOpenAnnouncementDetail(item);
  }

  static openAnnouncementSources(): void {
    AppNavBridge.callbacks?.onOpenAnnouncementSources();
  }

  static openLibrarySeat(seatNo: string): void {
    AppNavBridge.callbacks?.onSelectLibrarySeat(seatNo);
  }

  static openMyLibraryBookings(): void {
    AppNavBridge.callbacks?.onOpenMyLibraryBookings();
  }

  static openLoginSheet(): void {
    AppNavBridge.callbacks?.onOpenLoginSheet();
  }

  static notify(title: string, msg: string): void {
    AppNavBridge.callbacks?.onNotify(title, msg);
  }
}
