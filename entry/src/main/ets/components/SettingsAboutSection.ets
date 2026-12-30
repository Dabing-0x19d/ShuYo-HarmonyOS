import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { pasteboard } from '@kit.BasicServicesKit';
import { CARD_SHADOW } from '../common/ShuYoTheme';
import { WindowEnvState } from '../common/WindowEnvState';
import { ShuYoStore } from '../data/ShuYoDemoStore';
import { HttpHelper } from '../services/HttpHelper';
import {
  SHUYO_APP_BUILD,
  SHUYO_APP_VERSION,
  ShuYoBackendService,
  StudentDataDeletionGrant
} from '../services/ShuYoBackendService';
import {
  ClientBootstrapData,
  ClientReleaseRecord,
  ShuYoContentBackendService
} from '../services/ShuYoContentBackendService';
import { buildAdaptiveSheetOptions } from '../sheets/SheetConfigHelper';
import { HdsServiceListCard, ShuYoSectionTitle } from './HdsCardComponents';
import { ImmersiveSelect } from './ImmersiveSelect';

interface ContributorItem {
  login: string;
  displayName: string;
  avatarUrl: string;
  profileUrl: string;
  commits: number;
  additions: number;
  deletions: number;
}

const ABOUT_SHEET_TABS: Array<string> = ['更新日志', '贡献者', '权限说明', '隐私与许可'];

/**
 * 设置页底部模块：云端数据注销（双步确认）+ 检查更新 + 更新日志/贡献者/权限与隐私许可 + GitHub 开源项目声明。
 */
@ComponentV2
export struct SettingsAboutSection {
  @Param @Require store: ShuYoStore;
  @Param @Require env: WindowEnvState;
  @Event onNotify: (title: string, msg: string) => void = () => {};

  @Local pendingDeleteGrant: StudentDataDeletionGrant | undefined = undefined;
  @Local isDeletingData: boolean = false;
  @Local isCheckingUpdate: boolean = false;
  @Local isAboutSheetVisible: boolean = false;
  @Local aboutTabIdx: number = 0;
  @Local releases: Array<ClientReleaseRecord> = [];
  @Local loadingReleases: boolean = false;
  @Local contributors: Array<ContributorItem> = [];

  private async openAboutSheet(tabIdx: number): Promise<void> {
    this.aboutTabIdx = tabIdx;
    this.isAboutSheetVisible = true;
    if (tabIdx === 0 && this.releases.length === 0) {
      await this.loadReleases();
    } else if (tabIdx === 1 && this.contributors.length === 0) {
      await this.loadContributors();
    }
  }

  private async loadReleases(): Promise<void> {
    if (this.loadingReleases) {
      return;
    }
    this.loadingReleases = true;
    try {
      this.releases = await ShuYoContentBackendService.fetchReleases();
    } finally {
      this.loadingReleases = false;
    }
  }

  private async loadContributors(): Promise<void> {
    const ctx = this.getUIContext().getHostContext();
    if (ctx === undefined) {
      return;
    }
    try {
      const bytes: Uint8Array = await ctx.resourceManager.getRawFileContent('contributors/contributors.json');
      const raw: string = util.TextDecoder.create('utf-8').decodeToString(bytes);
      const root: Record<string, Object> | undefined = HttpHelper.parseJsonObject(raw);
      if (root === undefined || !Array.isArray(root['contributors'])) {
        return;
      }
      const rows: Array<Object> = root['contributors'] as Array<Object>;
      const list: Array<ContributorItem> = [];
      for (let i = 0; i < rows.length; i++) {
        const r: Record<string, Object> = rows[i] as Record<string, Object>;
        const login: string = HttpHelper.strField(r, 'login');
        if (login.length === 0) {
          continue;
        }
        const name: string = HttpHelper.strField(r, 'name').trim();
        list.push({
          login: login,
          displayName: name.length > 0 ? name : login,
          avatarUrl: HttpHelper.strField(r, 'avatarUrl'),
          profileUrl: HttpHelper.strField(r, 'profileUrl', `https://github.com/${login}`),
          commits: HttpHelper.numField(r, 'commits', 0),
          additions: HttpHelper.numField(r, 'additions', 0),
          deletions: HttpHelper.numField(r, 'deletions', 0)
        });
      }
      this.contributors = list;
    } catch (_e) {
      // ignore
    }
  }

  private async handleCheckUpdate(): Promise<void> {
    if (this.isCheckingUpdate) {
      return;
    }
    this.isCheckingUpdate = true;
    try {
      const boot: ClientBootstrapData | undefined = await ShuYoContentBackendService.fetchBootstrap();
      if (boot === undefined) {
        this.onNotify('检查更新', '无法连接更新服务，请稍后重试');
        return;
      }
      this.store.latestCloudVersion = boot.latestVersion;
      if (boot.latestVersion.length > 0 && boot.latestVersion !== SHUYO_APP_VERSION) {
        this.onNotify('发现新版本', `最新上游版本 v${boot.latestVersion}（当前 v${SHUYO_APP_VERSION}）`);
      } else {
        this.onNotify('检查更新', `当前已是最新版本 v${SHUYO_APP_VERSION}`);
      }
    } finally {
      this.isCheckingUpdate = false;
    }
  }

  private async requestCloudDataDeletion(): Promise<void> {
    if (this.isDeletingData) {
      return;
    }
    this.isDeletingData = true;
    try {
      const grant = await ShuYoBackendService.beginDataDeletion(
        this.store.studentId,
        this.store.eportalAccessToken,
        this.store.campusSystem
      );
      if (grant !== undefined) {
        this.pendingDeleteGrant = grant;
        this.onNotify('云端数据注销', '已校验身份，请点击下方按钮最终确认');
      } else {
        this.onNotify('云端数据注销', '请先登录校园账号后再操作');
      }
    } finally {
      this.isDeletingData = false;
    }
  }

  private async confirmCloudDataDeletion(): Promise<void> {
    if (this.pendingDeleteGrant === undefined || this.isDeletingData) {
      return;
    }
    this.isDeletingData = true;
    try {
      const res = await ShuYoBackendService.completeDataDeletion(this.pendingDeleteGrant.token);
      if (res.ok) {
        this.pendingDeleteGrant = undefined;
        this.store.shuyoStudentVerified = false;
      }
      this.onNotify('云端数据注销', res.message);
    } finally {
      this.isDeletingData = false;
    }
  }

  private openExternalUrl(title: string, url: string): void {
    const uiCtx: common.UIAbilityContext | undefined =
      this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (uiCtx !== undefined) {
      uiCtx.openLink(url, { appLinkingOnly: false }).catch(() => {
        try {
          const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, url);
          pasteboard.getSystemPasteboard().setDataSync(data);
        } catch (_e) { /* ignore */ }
        this.onNotify(title, `已复制链接：${url}`);
      });
    }
  }

  @Builder
  private infoCardItem(title: string, desc: string) {
    Column({ space: 4 }) {
      Text(title)
        .fontSize(14)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary'))
      Text(desc)
        .fontSize(12.5)
        .lineHeight(19)
        .fontColor($r('app.color.text_secondary'))
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(14)
    .borderRadius($r('app.float.radius_item'))
    .backgroundColor($r('app.color.sheet_card_bg'))
  }

  @Builder
  private aboutDetailSheetBuilder() {
    Scroll() {
      Column({ space: 12 }) {
        Row({ space: 10 }) {
          Text('查看内容')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .layoutWeight(1)
          ImmersiveSelect({
            options: ABOUT_SHEET_TABS,
            selectedIndex: this.aboutTabIdx,
            accentHex: this.store.activeAccentHex,
            immersiveEnabled: this.store.immersiveEnabled,
            isDark: this.env.isDarkMode,
            compact: true,
            onSelectIndex: (idx: number) => {
              this.aboutTabIdx = idx;
              if (idx === 0 && this.releases.length === 0) {
                void this.loadReleases();
              } else if (idx === 1 && this.contributors.length === 0) {
                void this.loadContributors();
              }
            }
          })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .padding({ left: 14, right: 14, top: 8, bottom: 8 })
        .borderRadius($r('app.float.radius_card'))
        .backgroundColor($r('app.color.sheet_card_bg'))
        .shadow(CARD_SHADOW)
        .clip(false)

        if (this.aboutTabIdx === 0) {
          if (this.loadingReleases) {
            Row() {
              LoadingProgress().width(28).height(28).color(this.store.activeAccentHex)
            }
            .width('100%')
            .justifyContent(FlexAlign.Center)
            .padding(24)
          } else if (this.releases.length === 0) {
            Text('暂无云端更新日志记录')
              .fontSize(13)
              .fontColor($r('app.color.text_secondary'))
              .width('100%')
              .textAlign(TextAlign.Center)
              .padding(24)
          } else {
            ForEach(this.releases, (rel: ClientReleaseRecord) => {
              Column({ space: 6 }) {
                Row() {
                  Text(`ShuYo v${rel.version}`)
                    .fontSize(15)
                    .fontWeight(FontWeight.Bold)
                    .fontColor($r('app.color.text_primary'))
                  Blank()
                  if (rel.version === SHUYO_APP_VERSION || rel.build === SHUYO_APP_BUILD) {
                    Text('当前版本')
                      .fontSize(11)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(Color.White)
                      .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                      .borderRadius(10)
                      .backgroundColor(this.store.activeAccentHex)
                  } else if (rel.publishedAt.length > 0) {
                    Text(rel.publishedAt.substring(0, 10))
                      .fontSize(11)
                      .fontColor($r('app.color.text_tertiary'))
                  }
                }
                .width('100%')

                if (rel.notes.length > 0) {
                  Text(rel.notes)
                    .fontSize(13)
                    .lineHeight(20)
                    .fontColor($r('app.color.text_secondary'))
                    .width('100%')
                }
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
              .padding(14)
              .borderRadius($r('app.float.radius_item'))
              .backgroundColor($r('app.color.sheet_card_bg'))
            }, (rel: ClientReleaseRecord) => `rel-${rel.version}-${rel.build}`)
          }
        } else if (this.aboutTabIdx === 1) {
          ForEach(this.contributors, (c: ContributorItem) => {
            Row({ space: 12 }) {
              Image(c.avatarUrl)
                .width(40)
                .height(40)
                .borderRadius(20)
                .backgroundColor($r('app.color.surface_subtle'))
              Column({ space: 3 }) {
                Text(`${c.displayName} (@${c.login})`)
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.text_primary'))
                  .maxLines(1)
                Text(`${c.commits} 次提交 · +${c.additions} / -${c.deletions}`)
                  .fontSize(11.5)
                  .fontColor($r('app.color.text_secondary'))
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              SymbolGlyph($r('sys.symbol.chevron_right'))
                .fontSize(15)
                .fontColor([$r('app.color.icon_secondary')])
            }
            .width('100%')
            .padding(12)
            .borderRadius($r('app.float.radius_item'))
            .backgroundColor($r('app.color.sheet_card_bg'))
            .onClick(() => this.openExternalUrl(c.displayName, c.profileUrl))
          }, (c: ContributorItem) => `ctb-${c.login}`)
        } else if (this.aboutTabIdx === 2) {
          this.infoCardItem('网络访问（INTERNET）', '用于连接上海大学统一身份认证、教务、校园卡、空教室、图书馆及 ShuYo 公开接口。')
          this.infoCardItem('代理提醒与通知（PUBLISH_AGENT_REMINDER）', '用于在您主动开启课前提醒、图书馆签到提醒与关注公告通知时准点发送系统提醒。')
          this.infoCardItem('位置信息（LOCATION / APPROXIMATELY_LOCATION）', '仅在校园地图页点击定位按钮时获取当前位置以标注蓝点，不在后台采集。')
        } else {
          this.infoCardItem('隐私政策说明', '所有校园账号密码、SSO Cookie 与 eportal 令牌仅保存在本机 HarmonyOS 应用沙箱中，不会上传至第三方服务器。仅当您主动使用课评写入、云端课表分享或提交反馈时，才会通过学生身份校验接口与 api.shuyo.work 通信。')
          this.infoCardItem('使用条款', '本应用面向上海大学在校师生提供便捷校园信息聚合，请勿用于高频抓取或自动化刷课。校内数据准确度以学校官方系统为准。')
          this.infoCardItem('第三方开源许可', '1. shuosc/ShuYo（GNU General Public License v3.0）\n2. northleftt/SHUMap 离线矢量校园地图数据\n3. HarmonyOS ArkUI / UIDesignKit 系统组件')
        }
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 6, bottom: Math.max(28, this.env.bottomInsetVp + 18) })
      .clip(false)
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }

  build() {
    Column({ space: 14 }) {
      if (this.store.isLoggedIn || this.store.shuyoStudentVerified) {
        HdsServiceListCard({
          primaryText: '注销 ShuYo 云端数据',
          secondaryText: '永久清除云端课评、分享码与学生身份会话',
          symbolRes: $r('sys.symbol.trash'),
          accentHex: '#DC2626',
          suffixText: this.isDeletingData ? '校验中…' : '申请清除',
          onCardClick: () => {
            void this.requestCloudDataDeletion();
          }
        })

        if (this.pendingDeleteGrant !== undefined) {
          Column({ space: 10 }) {
            Text(`高风险操作确认（${this.pendingDeleteGrant.maskedStudentId}）`)
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
              .fontColor('#DC2626')
            Text('确认后将永久删除你在 ShuYo 云端的全部课程评价、分享码和反馈记录，且不可撤销。')
              .fontSize(12)
              .lineHeight(18)
              .fontColor($r('app.color.text_secondary'))
            Row({ space: 10 }) {
              Button('取消')
                .layoutWeight(1)
                .height(36)
                .fontSize(13)
                .borderRadius(18)
                .backgroundColor($r('app.color.surface_subtle'))
                .fontColor($r('app.color.text_secondary'))
                .onClick(() => {
                  this.pendingDeleteGrant = undefined;
                })
              Button(this.isDeletingData ? '注销中…' : '确认永久注销')
                .layoutWeight(1)
                .height(36)
                .fontSize(13)
                .fontWeight(FontWeight.Bold)
                .borderRadius(18)
                .backgroundColor('#DC2626')
                .fontColor(Color.White)
                .enabled(!this.isDeletingData)
                .onClick(() => {
                  void this.confirmCloudDataDeletion();
                })
            }
            .width('100%')
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding(14)
          .borderRadius($r('app.float.radius_card'))
          .backgroundColor($r('app.color.card_bg'))
          .border({ width: 1, color: '#DC2626' })
        }
      }

      ShuYoSectionTitle({
        title: '关于软件',
        accentHex: this.store.activeAccentHex
      })

      Column({ space: 8 }) {
        Row({ space: 10 }) {
          Stack() {
            SymbolGlyph($r('sys.symbol.graduationcap_fill'))
              .fontSize(22)
              .fontColor([Color.White])
          }
          .width(42)
          .height(42)
          .borderRadius(12)
          .backgroundColor(this.store.activeAccentHex)

          Column({ space: 2 }) {
            Text('SHU友（ShuYo 鸿蒙原生版）')
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_primary'))
            Text(`v${SHUYO_APP_VERSION}+${SHUYO_APP_BUILD} · 基于开源项目构建 · GPL-3.0 协议`)
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Text('本应用依据上海大学开源社区项目 ShuYo（shuosc/ShuYo）接口规范与设计理念以 HarmonyOS ArkTS 原生实现，离线矢量校园地图数据源自开源项目 SHUMap（northleftt/SHUMap）。所有校园账号凭证仅保存在本机沙箱。')
          .fontSize(12)
          .lineHeight(18)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
      }
      .width('100%')
      .padding(16)
      .borderRadius($r('app.float.radius_card'))
      .backgroundColor($r('app.color.card_bg'))
      .shadow(CARD_SHADOW)

      HdsServiceListCard({
        primaryText: '更新日志',
        secondaryText: '查看 ShuYo 各版本更新内容',
        symbolRes: $r('sys.symbol.doc_text'),
        accentHex: this.store.activeAccentHex,
        onCardClick: () => {
          void this.openAboutSheet(0);
        }
      })

      HdsServiceListCard({
        primaryText: '检查更新',
        secondaryText: this.store.latestCloudVersion.length > 0
          ? `上游最新 v${this.store.latestCloudVersion}`
          : `当前版本 v${SHUYO_APP_VERSION}`,
        symbolRes: $r('sys.symbol.arrow_clockwise'),
        accentHex: this.store.activeAccentHex,
        suffixText: this.isCheckingUpdate ? '检查中…' : '检查',
        onCardClick: () => {
          void this.handleCheckUpdate();
        }
      })

      HdsServiceListCard({
        primaryText: '开源贡献者',
        secondaryText: 'GitHub · shuosc/ShuYo Contributors',
        symbolRes: $r('sys.symbol.person_2'),
        accentHex: this.store.activeAccentHex,
        onCardClick: () => {
          void this.openAboutSheet(1);
        }
      })

      HdsServiceListCard({
        primaryText: '权限说明、隐私政策与开源许可',
        secondaryText: '了解权限用途、数据边界与第三方协议',
        symbolRes: $r('sys.symbol.checkmark_shield'),
        accentHex: this.store.activeAccentHex,
        onCardClick: () => {
          void this.openAboutSheet(2);
        }
      })

      HdsServiceListCard({
        primaryText: 'GitHub 开源项目 · ShuYo',
        secondaryText: 'https://github.com/shuosc/ShuYo',
        symbolRes: $r('sys.symbol.link'),
        accentHex: this.store.activeAccentHex,
        suffixText: 'GPL-3.0',
        onCardClick: () => this.openExternalUrl('GitHub · ShuYo', 'https://github.com/shuosc/ShuYo')
      })

      HdsServiceListCard({
        primaryText: '开源校园地图 · SHUMap',
        secondaryText: 'https://github.com/northleftt/SHUMap',
        symbolRes: $r('sys.symbol.map'),
        accentHex: this.store.activeAccentHex,
        suffixText: 'GitHub',
        onCardClick: () => this.openExternalUrl('GitHub · SHUMap', 'https://github.com/northleftt/SHUMap')
      })
    }
    .width('100%')
    .bindSheet(
      this.isAboutSheetVisible!!,
      this.aboutDetailSheetBuilder(),
      buildAdaptiveSheetOptions(
        '关于 ShuYo',
        '更新日志、贡献者与隐私合规说明',
        this.env,
        this.store.immersiveEnabled,
        this.store.activeAccentHex,
        () => {
          this.isAboutSheetVisible = false;
        },
        false
      )
    )
  }
}
