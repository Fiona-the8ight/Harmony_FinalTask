import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { DoseSlot, Medication, StoredState } from '../model/Medication';

const PREF_STORE: string = 'biecuocuo_store';
const PREF_STATE: string = 'state_v1';

interface RawDoseSlot {
  time?: string;
  period?: string;
  taken?: boolean;
  reminderId?: number;
}

interface RawMedication {
  id?: string;
  name?: string;
  shortName?: string;
  dose?: string;
  frequency?: string;
  timing?: string;
  source?: string;
  custom?: boolean;
  allowedDoses?: string[];
  allowedFrequencies?: string[];
  usualDose?: string;
  usualFrequency?: string;
  timingNote?: string;
  aiReference?: boolean;
  stock?: number;
  paused?: boolean;
  tags?: string[];
  slots?: RawDoseSlot[];
  // 兼容旧版单时间点数据
  time?: string;
  period?: string;
  taken?: boolean;
  reminderId?: number;
}

interface RawStoredState {
  meds?: RawMedication[];
  questions?: string[];
  apiKey?: string;
  lastDayKey?: string;
}

export class StorageService {
  static async load(context: common.Context): Promise<StoredState> {
    try {
      const store: preferences.Preferences = await preferences.getPreferences(context, PREF_STORE);
      const rawValue: preferences.ValueType = await store.get(PREF_STATE, '');
      if (typeof rawValue !== 'string' || rawValue.length === 0) {
        return new StoredState([], [], '');
      }
      const parsed: RawStoredState = JSON.parse(rawValue) as RawStoredState;
      const rawMeds: RawMedication[] = parsed.meds === undefined ? [] : parsed.meds;
      const meds: Medication[] = [];
      for (let i = 0; i < rawMeds.length; i++) {
        const raw: RawMedication = rawMeds[i];
        const slots: DoseSlot[] = [];
        if (raw.slots !== undefined && raw.slots.length > 0) {
          for (let j = 0; j < raw.slots.length; j++) {
            const s: RawDoseSlot = raw.slots[j];
            slots.push(new DoseSlot(
              s.time === undefined ? '08:00' : s.time,
              s.period === undefined ? '早上' : s.period,
              s.taken === true,
              s.reminderId === undefined ? -1 : s.reminderId
            ));
          }
        } else {
          slots.push(new DoseSlot(
            raw.time === undefined ? '08:00' : raw.time,
            raw.period === undefined ? '早上' : raw.period,
            raw.taken === true,
            raw.reminderId === undefined ? -1 : raw.reminderId
          ));
        }
        const med: Medication = new Medication(
          raw.id === undefined ? ('med-' + i.toString()) : raw.id,
          raw.name === undefined ? '' : raw.name,
          raw.shortName === undefined ? '' : raw.shortName,
          raw.dose === undefined ? '' : raw.dose,
          raw.frequency === undefined ? '' : raw.frequency,
          raw.timing === undefined ? '' : raw.timing,
          raw.source === undefined ? '说明书核对' : raw.source,
          raw.custom === true,
          slots
        );
        med.allowedDoses = raw.allowedDoses === undefined ? [] : raw.allowedDoses;
        med.allowedFrequencies = raw.allowedFrequencies === undefined ? [] : raw.allowedFrequencies;
        med.usualDose = raw.usualDose === undefined ? '' : raw.usualDose;
        med.usualFrequency = raw.usualFrequency === undefined ? '' : raw.usualFrequency;
        med.timingNote = raw.timingNote === undefined ? '' : raw.timingNote;
        med.aiReference = raw.aiReference === true;
        med.stock = raw.stock === undefined ? -1 : raw.stock;
        med.paused = raw.paused === true;
        const tags: string[] = [];
        if (raw.tags !== undefined) {
          for (let k = 0; k < raw.tags.length; k++) {
            const tag: string = raw.tags[k].trim();
            if (tag.length > 0 && !tags.includes(tag)) {
              tags.push(tag);
            }
          }
        }
        med.tags = tags;
        meds.push(med);
      }
      const questions: string[] = parsed.questions === undefined ? [] : parsed.questions;
      const apiKey: string = parsed.apiKey === undefined ? '' : parsed.apiKey;
      const lastDayKey: string = parsed.lastDayKey === undefined ? '' : parsed.lastDayKey;
      return new StoredState(meds, questions, apiKey, lastDayKey);
    } catch (error) {
      return new StoredState([], [], '');
    }
  }

  static async save(context: common.Context, state: StoredState): Promise<void> {
    try {
      const store: preferences.Preferences = await preferences.getPreferences(context, PREF_STORE);
      await store.put(PREF_STATE, JSON.stringify(state));
      await store.flush();
    } catch (error) {
      // 原型阶段静默失败；页面仍可正常操作，下一次修改会再次尝试持久化。
    }
  }

  static async clear(context: common.Context): Promise<void> {
    try {
      const store: preferences.Preferences = await preferences.getPreferences(context, PREF_STORE);
      await store.put(PREF_STATE, '');
      await store.flush();
    } catch (error) {
      // ignore
    }
  }
}
