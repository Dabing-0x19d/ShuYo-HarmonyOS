import { Configuration, Want } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { formBindingData, FormExtensionAbility, formInfo, formProvider } from '@kit.FormKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppPrefsService } from '../services/AppPrefsService';
import { BuiltFormBinding, RegisteredFormMeta, WidgetDataBridge } from '../services/WidgetDataBridge';

const DOMAIN = 0x0000;
const TAG = 'EntryFormAbility';

/**
 * SHU友 桌面卡片扩展能力（管理周日程网格卡片与今日日程列表卡片生命周期、背景图 fd 传递与刷新）。
 */
export default class EntryFormAbility extends FormExtensionAbility {
  onAddForm(want: Want): formBindingData.FormBindingData {
    AppPrefsService.bindContext(this.context);
    const formId: string = String(want.parameters?.[formInfo.FormParam.IDENTITY_KEY] ?? '');
    const formName: string = String(want.parameters?.[formInfo.FormParam.NAME_KEY] ?? '');
    const dimension: number = Number(want.parameters?.[formInfo.FormParam.DIMENSION_KEY] ?? 3);

    if (formId.length > 0 && formName.length > 0) {
      WidgetDataBridge.registerForm(this.context, formId, formName, dimension);
    }
    // 按官方规范：onAddForm 同步返回 FormBindingData，openFile fd 由系统在扩展进程释放时回收
    const built: BuiltFormBinding = WidgetDataBridge.buildBindingDataForForm(this.context, formName, dimension);
    return built.binding;
  }

  onCastToNormalForm(_formId: string): void {
  }

  onUpdateForm(formId: string): void {
    AppPrefsService.bindContext(this.context);
    if (!WidgetDataBridge.shouldAllowScheduledUpdate(this.context)) {
      return;
    }
    void this.pushFreshData(formId);
  }

  onFormEvent(formId: string, _message: string): void {
    AppPrefsService.bindContext(this.context);
    void this.pushFreshData(formId);
  }

  onRemoveForm(formId: string): void {
    WidgetDataBridge.unregisterForm(this.context, formId);
  }

  onConfigurationUpdate(_config: Configuration): void {
    // 卡片色彩使用语义色资源 $r('app.color.*')，自动适配深浅色
  }

  onAcquireFormState(_want: Want): formInfo.FormState {
    return formInfo.FormState.READY;
  }

  private async pushFreshData(formId: string): Promise<void> {
    const meta: RegisteredFormMeta | undefined = WidgetDataBridge.findFormMeta(this.context, formId);
    const formName: string = meta !== undefined ? meta.formName : '';
    const dimension: number = meta !== undefined ? meta.dimension : 3;
    const built: BuiltFormBinding = WidgetDataBridge.buildBindingDataForForm(this.context, formName, dimension);
    try {
      await formProvider.updateForm(formId, built.binding);
    } catch (err) {
      const e: BusinessError = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'updateForm failed id=%{private}s err=%{private}s', formId, JSON.stringify(e));
    } finally {
      if (built.openFile !== undefined) {
        try {
          fs.closeSync(built.openFile);
        } catch (_e) {
          // ignore close error
        }
      }
    }
  }
}
