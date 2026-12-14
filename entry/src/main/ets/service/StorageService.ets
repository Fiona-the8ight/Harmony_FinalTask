import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { Medication, StoredState } from '../model/Medication';

const PREF_STORE: string = 'biecuocuo_store';
const PREF_STATE: string = 'state_v1';

export class StorageService {
  static async load(context: common.UIAbilityContext): Promise<StoredState> {
    try {
      const store: preferences.Preferences = await preferences.getPreferences(context, PREF_STORE);
      const rawValue: preferences.ValueType = await store.get(PREF_STATE, '');
      if (typeof rawValue !== 'string' || rawValue.length === 0) {
        return new StoredState([], [], '');
      }
      const parsed: StoredState = JSON.parse(rawValue) as StoredState;
      const rawMeds: Medication[] = parsed.meds === undefined ? [] : parsed.meds;
      const meds: Medication[] = [];
      for (let i = 0; i < rawMeds.length; i++) {
        const m: Medication = rawMeds[i];
        meds.push(new Medication(
          m.id,
          m.name,
          m.shortName === undefined ? '' : m.shortName,
          m.dose,
          m.frequency,
          m.time,
          m.period,
          m.timing,
          m.source === undefined ? '说明书核对' : m.source,
          m.custom === true,
          m.taken === true,
          m.reminderId === undefined ? -1 : m.reminderId
        ));
      }
      const questions: string[] = parsed.questions === undefined ? [] : parsed.questions;
      const apiKey: string = parsed.apiKey === undefined ? '' : parsed.apiKey;
      return new StoredState(meds, questions, apiKey);
    } catch (error) {
      return new StoredState([], [], '');
    }
  }

  static async save(context: common.UIAbilityContext, state: StoredState): Promise<void> {
    try {
      const store: preferences.Preferences = await preferences.getPreferences(context, PREF_STORE);
      await store.put(PREF_STATE, JSON.stringify(state));
      await store.flush();
    } catch (error) {
      // 原型阶段静默失败；页面仍可正常操作，下一次修改会再次尝试持久化。
    }
  }

  static async clear(context: common.UIAbilityContext): Promise<void> {
    try {
      const store: preferences.Preferences = await preferences.getPreferences(context, PREF_STORE);
      await store.put(PREF_STATE, '');
      await store.flush();
    } catch (error) {
      // ignore
    }
  }
}
