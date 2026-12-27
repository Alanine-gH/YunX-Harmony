import { formBindingData, FormExtensionAbility, formInfo, formProvider } from '@kit.FormKit';
import { Want } from '@kit.AbilityKit';
import { HarmonyFeatureService } from '../common/HarmonyFeatureService';

export default class EntryFormAbility extends FormExtensionAbility {
  onAddForm(want: Want): formBindingData.FormBindingData {
    const params = want.parameters;
    if (params !== undefined) {
      const formId = String(params['formId'] ?? '');
      if (formId.length > 0) {
        HarmonyFeatureService.getInstance().registerFormId(formId);
      }
    }
    const data: Record<string, Object> = {
      'title': '云析 · 极速解析',
      'subtitle': '10 大网盘 · 7 大视频平台',
      'badge': 'API 26'
    };
    return formBindingData.createFormBindingData(data);
  }

  onUpdateForm(formId: string): void {
    // 系统调度刷新：保持默认内容；主进程下载进度变化时会主动调用 formProvider.updateForm 实时刷新
    const data: Record<string, Object> = {
      'title': '云析 · 极速解析',
      'subtitle': '10 大网盘 · 7 大视频平台',
      'badge': 'API 26'
    };
    formProvider.updateForm(formId, formBindingData.createFormBindingData(data)).catch(() => {});
  }

  onAcquireFormState(_want: Want): formInfo.FormState {
    return formInfo.FormState.READY;
  }
}
