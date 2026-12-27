import { formBindingData, FormExtensionAbility, formInfo } from '@kit.FormKit';
import { Want } from '@kit.AbilityKit';

export default class EntryFormAbility extends FormExtensionAbility {
  onAddForm(_want: Want): formBindingData.FormBindingData {
    const data: Record<string, Object> = {
      'title': '云析 · 极速解析',
      'subtitle': '10 大网盘 · 7 大视频平台',
      'badge': 'API 26'
    };
    return formBindingData.createFormBindingData(data);
  }

  onUpdateForm(_formId: string): void {
    // form refreshed by system scheduler
  }

  onAcquireFormState(_want: Want): formInfo.FormState {
    return formInfo.FormState.READY;
  }
}
