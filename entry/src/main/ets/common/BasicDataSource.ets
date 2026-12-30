/**
 * 通用 LazyForEach 数据源，用于空教室、通知公告、课评排行与账单等查询列表的虚拟化复用与高性能刷新。
 */
export class BasicDataSource<T> implements IDataSource {
  private listeners: Array<DataChangeListener> = [];
  private items: Array<T> = [];

  constructor(initialItems: Array<T> = []) {
    this.items = [...initialItems];
  }

  totalCount(): number {
    return this.items.length;
  }

  getData(index: number): T {
    return this.items[index];
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (this.listeners.indexOf(listener) < 0) {
      this.listeners.push(listener);
    }
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    const idx: number = this.listeners.indexOf(listener);
    if (idx >= 0) {
      this.listeners.splice(idx, 1);
    }
  }

  reloadData(newItems: Array<T>): void {
    this.items = [...newItems];
    for (let i = 0; i < this.listeners.length; i++) {
      this.listeners[i].onDataReloaded();
    }
  }
}
