import { formBindingData, FormExtensionAbility, formInfo } from '@kit.FormKit';
import { Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { FormService, FormSnapshot } from '../service/FormService';

export default class EntryFormAbility extends FormExtensionAbility {
  onAddForm(want: Want): formBindingData.FormBindingData {
    const rawId: Object | undefined = want.parameters === undefined ? undefined :
      want.parameters[formInfo.FormParam.IDENTITY_KEY];
    const formId: string = typeof rawId === 'string' ? rawId : '';
    if (formId.length > 0) {
      FormService.registerForm(this.context, formId).then(() => {
        return FormService.refreshForm(this.context, formId);
      }).catch((error: Object) => {
        hilog.error(0x0000, 'YaoJianKangForm', 'onAddForm refresh failed: %{public}s', JSON.stringify(error));
      });
    }
    return FormService.binding(new FormSnapshot());
  }

  onCastToNormalForm(formId: string): void {
  }

  onUpdateForm(formId: string, wantParams?: Record<string, Object>): void {
    FormService.refreshForm(this.context, formId).catch((error: Object) => {
      hilog.error(0x0000, 'YaoJianKangForm', 'onUpdateForm failed: %{public}s', JSON.stringify(error));
    });
  }

  onChangeFormVisibility(newStatus: Record<string, number>): void {
  }

  onFormEvent(formId: string, message: string): void {
    FormService.handleFormEvent(this.context, message).catch((error: Object) => {
      hilog.error(0x0000, 'YaoJianKangForm', 'onFormEvent failed: %{public}s', JSON.stringify(error));
    });
  }

  onRemoveForm(formId: string): void {
    FormService.unregisterForm(this.context, formId).catch((error: Object) => {
      hilog.warn(0x0000, 'YaoJianKangForm', 'onRemoveForm cleanup failed: %{public}s', JSON.stringify(error));
    });
  }

  onAcquireFormState(want: Want): formInfo.FormState {
    return formInfo.FormState.READY;
  }
}
