import { curves, LengthMetrics } from '@kit.ArkUI';
import { HdsNavigation, HdsNavigationTitleMode } from '@kit.UIDesignKit';
import { MaterialManager } from '../common/MaterialManager';
import { CARD_SHADOW } from '../common/ShuYoTheme';
import { WindowEnvState } from '../common/WindowEnvState';
import {
  HdsServiceListCard,
  HdsSwitchListCard,
  ShuYoMetricTile
} from '../components/HdsCardComponents';
import { ImmersiveSelect } from '../components/ImmersiveSelect';
import { ShuYoStore } from '../data/ShuYoDemoStore';
import { ProgressCourseItem, ProgressModuleNode } from '../model/ShuYoModels';
import { AppPrefsService } from '../services/AppPrefsService';
import { CampusOpenDataSync } from '../services/CampusOpenDataSync';
import { buildAdaptiveSheetOptions } from '../sheets/SheetConfigHelper';

@ComponentV2
export struct ProgressTabPage {
  @Param @Require store: ShuYoStore;
  @Param @Require env: WindowEnvState;
  @Event onOpenSettings: () => void = () => {};
  @Event onNotify: (title: string, msg: string) => void = () => {};

  private readonly navPathStack: NavPathStack = new NavPathStack();
  private readonly scroller: Scroller = new Scroller();
  private readonly moduleTransition: TransitionEffect = TransitionEffect.OPACITY
    .combine(TransitionEffect.translate({ y: -6 }));

  @Local statusFilterIndex: number = 0;
  @Local searchKeyword: string = '';
  @Local collapsedModuleIds: Array<string> = [];
  @Local isDisplaySheetVisible: boolean = false;
  @Local isRefreshing: boolean = false;

  private readonly statusOptions: Array<string> = [
    AppPrefsService.str($r('app.string.progress_status_all')),
    AppPrefsService.str($r('app.string.progress_status_passed')),
    AppPrefsService.str($r('app.string.progress_status_ongoing')),
    AppPrefsService.str($r('app.string.progress_status_unstarted'))
  ];

  private persistPrivacyPrefs(): void {
    void AppPrefsService.savePreferences(this.getUIContext().getHostContext(), this.store);
  }

  private toggleModuleCollapsed(modId: string): void {
    const apply = (): void => {
      const idx: number = this.collapsedModuleIds.indexOf(modId);
      if (idx >= 0) {
        this.collapsedModuleIds = this.collapsedModuleIds.filter((id: string) => id !== modId);
      } else {
        this.collapsedModuleIds = [...this.collapsedModuleIds, modId];
      }
    };
    if (this.env.isAnimationReduced) {
      apply();
    } else {
      this.getUIContext().animateTo({ curve: curves.springMotion(0.38, 0.88) }, apply);
    }
  }

  private isModuleCollapsed(modId: string): boolean {
    return this.collapsedModuleIds.indexOf(modId) >= 0;
  }

  private filterCourses(courses: Array<ProgressCourseItem>): Array<ProgressCourseItem> {
    const kw: string = this.searchKeyword.trim().toLowerCase();
    const target: string = this.statusOptions[this.statusFilterIndex];
    return courses.filter((c: ProgressCourseItem) => {
      if (this.statusFilterIndex !== 0 && c.status !== target) {
        return false;
      }
      if (kw.length > 0) {
        return c.name.toLowerCase().indexOf(kw) >= 0 || c.code.toLowerCase().indexOf(kw) >= 0;
      }
      return true;
    });
  }

  private async handleRefreshProgress(): Promise<void> {
    this.isRefreshing = true;
    try {
      const res = await CampusOpenDataSync.syncAcademicProgress(this.store);
      this.onNotify(AppPrefsService.str($r('app.string.progress_sync_notify_title')), res.message);
    } finally {
      this.isRefreshing = false;
    }
  }

  @Builder
  private progressDisplaySheetBuilder() {
    Scroll() {
      Column({ space: 12 }) {
        HdsSwitchListCard({
          primaryText: '显示绩点（GPA）',
          secondaryText: '关闭时以 * 隐藏保护隐私',
          symbolRes: $r('sys.symbol.graduationcap_fill'),
          accentHex: this.store.activeAccentHex,
          immersiveEnabled: this.store.immersiveEnabled,
          checked: this.store.progressShowGpa,
          onCheckedChange: (isOn: boolean) => {
            this.store.progressShowGpa = isOn;
            this.persistPrivacyPrefs();
          }
        })

        HdsSwitchListCard({
          primaryText: '显示专业与学院排名',
          secondaryText: '关闭时隐藏排名具体数字',
          symbolRes: $r('sys.symbol.star'),
          accentHex: this.store.activeAccentHex,
          immersiveEnabled: this.store.immersiveEnabled,
          checked: this.store.progressShowRanking,
          onCheckedChange: (isOn: boolean) => {
            this.store.progressShowRanking = isOn;
            this.persistPrivacyPrefs();
          }
        })
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 6, bottom: Math.max(28, this.env.bottomInsetVp + 18) })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }

  build() {
    HdsNavigation(this.navPathStack) {
      Refresh({ refreshing: this.isRefreshing!! }) {
        Scroll(this.scroller) {
          Column({ space: 14 }) {
            GridRow({ columns: { sm: 2, md: 2, lg: 4 }, gutter: { x: 12, y: 12 } }) {
              GridCol() {
                ShuYoMetricTile({
                  label: 'GPA',
                  valueText: this.store.progressShowGpa ? this.store.rankingInfo.gpa : '*',
                  hintText: this.store.progressShowGpa ? this.store.rankingInfo.termLabel : '点击显示',
                  symbolRes: $r('sys.symbol.graduationcap_fill'),
                  accentHex: this.store.activeAccentHex,
                  onTap: () => {
                    this.store.progressShowGpa = !this.store.progressShowGpa;
                    this.persistPrivacyPrefs();
                  }
                })
              }
              GridCol() {
                ShuYoMetricTile({
                  label: AppPrefsService.str($r('app.string.progress_major_rank')),
                  valueText: this.store.progressShowRanking
                    ? `${this.store.rankingInfo.majorRank} / ${this.store.rankingInfo.majorCount}`
                    : '*',
                  hintText: this.store.progressShowRanking ? this.store.rankingInfo.majorName : '点击显示',
                  symbolRes: $r('sys.symbol.star'),
                  accentHex: this.store.activeAccentHex,
                  onTap: () => {
                    this.store.progressShowRanking = !this.store.progressShowRanking;
                    this.persistPrivacyPrefs();
                  }
                })
              }
              GridCol() {
                ShuYoMetricTile({
                  label: AppPrefsService.str($r('app.string.progress_college_rank')),
                  valueText: this.store.progressShowRanking
                    ? `${this.store.rankingInfo.collegeRank} / ${this.store.rankingInfo.collegeCount}`
                    : '*',
                  hintText: this.store.progressShowRanking ? this.store.rankingInfo.collegeName : '点击显示',
                  symbolRes: $r('sys.symbol.building_fill'),
                  accentHex: this.store.activeAccentHex,
                  onTap: () => {
                    this.store.progressShowRanking = !this.store.progressShowRanking;
                    this.persistPrivacyPrefs();
                  }
                })
              }
              GridCol() {
                ShuYoMetricTile({
                  label: AppPrefsService.str($r('app.string.progress_study_progress')),
                  valueText: `${this.store.rankingInfo.passedCourses}/${this.store.rankingInfo.plannedCourses}`,
                  hintText: AppPrefsService.fmt($r('app.string.progress_ongoing_fmt'), this.store.rankingInfo.ongoingCourses),
                  symbolRes: $r('sys.symbol.checkmark_circle_fill_1'),
                  accentHex: this.store.activeAccentHex
                })
              }
            }
            .width('100%')
            .padding({ top: 4, bottom: 4 })
            .clip(false)

            Search({ value: this.searchKeyword, placeholder: '搜索培养方案课程名或课程号…' })
              .height(40)
              .backgroundColor($r('app.color.card_bg'))
              .borderRadius($r('app.float.radius_pill'))
              .shadow(CARD_SHADOW)
              .onChange((val: string) => {
                this.searchKeyword = val;
              })

            Row() {
              Text($r('app.string.progress_plan_title'))
                .fontSize(16)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.text_primary'))
              Blank()
              ImmersiveSelect({
                options: this.statusOptions,
                selectedIndex: this.statusFilterIndex,
                accentHex: this.store.activeAccentHex,
                immersiveEnabled: this.store.immersiveEnabled,
                isDark: this.env.isDarkMode,
                compact: true,
                onSelectIndex: (idx: number) => {
                  this.statusFilterIndex = idx;
                }
              })
            }
            .width('100%')
            .padding({ top: 4, bottom: 4 })
            .clip(false)

            ForEach(this.store.progressModules, (mod: ProgressModuleNode) => {
              Column({ space: 10 }) {
                Row({ space: 8 }) {
                  Text(AppPrefsService.fmt(
                    $r('app.string.progress_module_title_fmt'),
                    mod.name,
                    String(mod.earnedCredits),
                    String(mod.requiredCredits)
                  ))
                    .fontSize(15)
                    .fontWeight(FontWeight.Bold)
                    .fontColor($r('app.color.text_primary'))
                    .layoutWeight(1)

                  Text(`${this.filterCourses(mod.courses).length} 门`)
                    .fontSize(12)
                    .fontColor($r('app.color.text_secondary'))

                  SymbolGlyph($r('sys.symbol.chevron_right'))
                    .fontSize(14)
                    .fontColor([$r('app.color.icon_secondary')])
                    .rotate({ angle: this.isModuleCollapsed(mod.id) ? 0 : 90 })
                }
                .width('100%')
                .padding({ top: 4, bottom: 2 })
                .onClick(() => this.toggleModuleCollapsed(mod.id))

                Progress({
                  value: mod.earnedCredits,
                  total: Math.max(1, mod.requiredCredits),
                  type: ProgressType.Linear
                })
                  .width('100%')
                  .color(this.store.activeAccentHex)
                  .style({ strokeWidth: 6 })

                if (!this.isModuleCollapsed(mod.id)) {
                  GridRow({ columns: { sm: 1, md: 2, lg: 2 }, gutter: { x: 12, y: 8 } }) {
                    ForEach(this.filterCourses(mod.courses), (course: ProgressCourseItem) => {
                      GridCol() {
                        HdsServiceListCard({
                          primaryText: course.name,
                          secondaryText: AppPrefsService.fmt(
                            $r('app.string.progress_course_detail_fmt'),
                            course.nature,
                            course.credits,
                            course.termLabel
                          ),
                          symbolRes: course.status === AppPrefsService.str($r('app.string.progress_status_passed'))
                            ? $r('sys.symbol.checkmark_circle_fill_1')
                            : $r('sys.symbol.doc_text'),
                          accentHex: course.status === AppPrefsService.str($r('app.string.progress_status_passed'))
                            ? '#0D9488'
                            : this.store.activeAccentHex,
                          suffixText: course.grade !== '-' ? `${course.grade} (${course.gradePoint})` : course.status,
                          showArrow: false,
                          onCardClick: () => {
                            this.onNotify(
                              course.name,
                              `${course.code} · ${course.credits}学分 · ${course.status}${course.grade !== '-' ? ' · 成绩 ' + course.grade : ''}`
                            );
                          }
                        })
                      }
                    }, (course: ProgressCourseItem) => `${mod.id}-${course.code}`)
                  }
                  .width('100%')
                  .transition(this.moduleTransition)
                }
              }
              .width('100%')
            }, (mod: ProgressModuleNode) => `${mod.id}-${this.statusFilterIndex}-${this.searchKeyword}-${this.isModuleCollapsed(mod.id) ? 0 : 1}`)
          }
          .width('100%')
          .constraintSize({ maxWidth: this.env.contentMaxWidth })
          .padding({
            top: this.env.topAvoidPadding,
            bottom: this.env.bottomAvoidPadding,
            left: this.env.horizontalPadding,
            right: this.env.horizontalPadding
          })
          .clip(false)
        }
        .width('100%')
        .height('100%')
        .align(Alignment.Top)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .backgroundColor($r('app.color.page_bg'))
      }
      .onRefreshing(() => {
        void this.handleRefreshProgress();
      })
      .width('100%')
      .height('100%')
    }
    .mode(NavigationMode.Stack)
    .titleMode(HdsNavigationTitleMode.MINI)
    .hideBackButton(true)
    .backgroundColor($r('app.color.page_bg'))
    .titleBar({
      avoidLayoutSafeArea: true,
      padding: {
        start: LengthMetrics.vp(this.env.horizontalPadding),
        end: LengthMetrics.vp(this.env.effectiveTitleEndPadding)
      },
      style: MaterialManager.hdsTitleBarStyle(this.store.materialPreset),
      content: {
        title: {
          mainTitle: $r('app.string.tab_progress')
        },
        menu: {
          value: [
            {
              content: {
                icon: $r('sys.symbol.slider_horizontal_2'),
                label: '显示设置',
                action: () => {
                  this.isDisplaySheetVisible = true;
                }
              }
            },
            {
              content: {
                icon: $r('sys.symbol.arrow_clockwise'),
                label: $r('app.string.progress_sync_menu'),
                action: () => {
                  void this.handleRefreshProgress();
                }
              }
            },
            {
              content: {
                icon: $r('sys.symbol.gearshape'),
                label: $r('app.string.nav_settings'),
                action: () => this.onOpenSettings()
              }
            }
          ]
        }
      }
    })
    .bindToScrollable([this.scroller])
    .bindSheet(
      this.isDisplaySheetVisible!!,
      this.progressDisplaySheetBuilder(),
      buildAdaptiveSheetOptions(
        '学业显示设置',
        '控制绩点与排名的默认显示状态',
        this.env,
        this.store.immersiveEnabled,
        this.store.activeAccentHex,
        () => {
          this.isDisplaySheetVisible = false;
        },
        false
      )
    )
    .width('100%')
    .height(LayoutPolicy.matchParent)
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
  }
}
