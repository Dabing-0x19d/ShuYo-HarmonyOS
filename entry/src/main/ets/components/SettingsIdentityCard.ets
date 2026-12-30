import { curves } from '@kit.ArkUI';
import { AppNavBridge } from '../common/AppNavBridge';
import { CARD_SHADOW } from '../common/ShuYoTheme';
import { WindowEnvState } from '../common/WindowEnvState';
import { ShuYoStore } from '../data/ShuYoDemoStore';
import { CampusSystemMode } from '../model/ShuYoModels';
import { AppPrefsService } from '../services/AppPrefsService';
import { ImmersiveSelect } from './ImmersiveSelect';

@ComponentV2
export struct SettingsIdentityCard {
  @Param @Require store: ShuYoStore;
  @Param @Require env: WindowEnvState;
  @Event onPersistPrefs: () => void = () => {};
  @Event onNotify: (title: string, msg: string) => void = () => {};

  @Local nicknameDraft: string = '';
  @Local isEditingNickname: boolean = false;

  private readonly systemLabels: Array<string> = [
    AppPrefsService.str($r('app.string.system_undergrad')),
    AppPrefsService.str($r('app.string.system_graduate'))
  ];

  build() {
    Column({ space: 12 }) {
      Row() {
        Column({ space: 2 }) {
          Text(this.store.isLoggedIn
            ? this.store.displayName
            : (this.store.customNickname.trim().length > 0
              ? this.store.customNickname
              : $r('app.string.settings_not_logged_in')))
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
          Text(this.store.isLoggedIn
            ? $r('app.string.settings_id_campus_fmt', this.store.studentId, this.store.preferredCampusName)
            : $r('app.string.settings_login_hint'))
            .fontSize(12)
            .fontColor($r('app.color.text_secondary'))
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Button(this.store.isLoggedIn
          ? $r('app.string.settings_manage_account')
          : $r('app.string.settings_go_login'))
          .height(34)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(Color.White)
          .backgroundColor(this.store.activeAccentHex)
          .borderRadius($r('app.float.radius_pill'))
          .padding({ left: 14, right: 14 })
          .onClick(() => AppNavBridge.openLoginSheet())
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row({ space: 8 }) {
        Text(this.store.customNickname.trim().length > 0
          ? `昵称：${this.store.customNickname}`
          : '显示昵称：使用默认姓名')
          .fontSize(12.5)
          .fontColor($r('app.color.text_secondary'))
          .layoutWeight(1)
        Text(this.isEditingNickname ? '收起' : '修改昵称')
          .fontSize(12.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.store.activeAccentHex)
          .onClick(() => {
            if (!this.isEditingNickname) {
              this.nicknameDraft = this.store.customNickname;
            }
            const toggle = (): void => { this.isEditingNickname = !this.isEditingNickname; };
            if (this.env.isAnimationReduced) {
              toggle();
            } else {
              this.getUIContext().animateTo({ curve: curves.springMotion(0.36, 0.88) }, toggle);
            }
          })
      }
      .width('100%')

      if (this.isEditingNickname) {
        Row({ space: 8 }) {
          TextInput({ text: this.nicknameDraft, placeholder: '输入自定义昵称（留空恢复默认）' })
            .height(38)
            .layoutWeight(1)
            .borderRadius($r('app.float.radius_item'))
            .backgroundColor($r('app.color.surface_subtle'))
            .fontColor($r('app.color.text_primary'))
            .fontSize(13)
            .onChange((v: string) => {
              this.nicknameDraft = v;
            })

          Button('保存')
            .height(38)
            .fontSize(13)
            .fontColor(Color.White)
            .backgroundColor(this.store.activeAccentHex)
            .borderRadius($r('app.float.radius_pill'))
            .padding({ left: 14, right: 14 })
            .onClick(() => {
              this.store.customNickname = this.nicknameDraft.trim();
              this.isEditingNickname = false;
              this.onPersistPrefs();
              this.onNotify('显示昵称', this.store.customNickname.length > 0
                ? `已更新为「${this.store.customNickname}」`
                : '已恢复使用默认姓名');
            })
        }
        .width('100%')
      }

      Row({ space: 10 }) {
        ImmersiveSelect({
          options: this.systemLabels,
          selectedIndex: this.store.campusSystem === CampusSystemMode.UNDERGRADUATE ? 0 : 1,
          labelPrefix: AppPrefsService.str($r('app.string.settings_system_prefix')),
          accentHex: this.store.activeAccentHex,
          immersiveEnabled: this.store.immersiveEnabled,
          isDark: this.env.isDarkMode,
          compact: true,
          onSelectIndex: (idx: number) => {
            this.store.campusSystem = idx === 0
              ? CampusSystemMode.UNDERGRADUATE
              : CampusSystemMode.GRADUATE;
            const maxIdx: number = idx === 0 ? 4 : 2;
            if (this.store.startupTabIndex > maxIdx) {
              this.store.startupTabIndex = 0;
            }
            this.onPersistPrefs();
            this.onNotify(
              AppPrefsService.str($r('app.string.settings_system_switched')),
              idx === 0
                ? AppPrefsService.str($r('app.string.settings_undergrad_view'))
                : AppPrefsService.str($r('app.string.settings_graduate_view'))
            );
          }
        })

        ImmersiveSelect({
          options: this.store.campusNames,
          selectedIndex: this.store.preferredCampusIndex,
          labelPrefix: AppPrefsService.str($r('app.string.map_campus_prefix')),
          accentHex: this.store.activeAccentHex,
          immersiveEnabled: this.store.immersiveEnabled,
          isDark: this.env.isDarkMode,
          compact: true,
          onSelectIndex: (idx: number, val: string) => {
            this.store.preferredCampusIndex = idx;
            this.store.classroomCampusIndex = idx;
            this.onPersistPrefs();
            this.onNotify(AppPrefsService.str($r('app.string.settings_campus_switched')), val);
          }
        })
      }
      .width('100%')
      .padding({ top: 2, bottom: 2 })
      .clip(false)
    }
    .width('100%')
    .padding(16)
    .borderRadius($r('app.float.radius_card'))
    .backgroundColor($r('app.color.card_bg'))
    .shadow(CARD_SHADOW)
    .clip(false)
  }
}
