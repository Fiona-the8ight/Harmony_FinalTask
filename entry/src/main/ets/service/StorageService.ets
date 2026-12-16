import { preferences, relationalStore } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { DoseSlot, Medication, StoredState } from '../model/Medication';

// 旧版单进程存储：只用于首次升级时迁移，成功后立即清空，避免残留旧 Key。
const PREF_STORE: string = 'biecuocuo_store';
const PREF_STATE: string = 'state_v1';

// UIAbility 与 FormExtensionAbility 运行在不同进程，必须使用支持跨进程访问的 RDB。
const DB_NAME: string = 'yaojiankang_state.db';
const DB_CONFIG: relationalStore.StoreConfig = {
  name: DB_NAME,
  securityLevel: relationalStore.SecurityLevel.S2
};
const CREATE_STATE_TABLE: string = 'CREATE TABLE IF NOT EXISTS app_state (id INTEGER PRIMARY KEY, payload TEXT NOT NULL)';
const READ_STATE_ROWS: string = 'SELECT id, payload FROM app_state WHERE id IN (0, 1, 2)';
const UPSERT_STATE: string = 'INSERT OR REPLACE INTO app_state (id, payload) VALUES (?, ?)';
const INSERT_META: string = 'INSERT OR IGNORE INTO app_state (id, payload) VALUES (?, ?)';
const DELETE_STATE: string = 'DELETE FROM app_state WHERE id = ?';
const ROW_STATE: number = 1;
const ROW_META: number = 0;
const ROW_LEGACY_CLEARED: number = 2;
const META_MIGRATED: string = 'migrated';
const META_LEGACY_CLEARED: string = 'cleared';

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
      const store: relationalStore.RdbStore = await StorageService.openStore(context);
      const resultSet: relationalStore.ResultSet = await store.querySql(READ_STATE_ROWS);
      let raw: string = '';
      let migrated: boolean = false;
      let legacyCleared: boolean = false;
      try {
        while (resultSet.goToNextRow()) {
          const rowId: number = resultSet.getLong(0);
          const payload: string = resultSet.getString(1);
          if (rowId === ROW_STATE) {
            raw = payload;
          } else if (rowId === ROW_META && payload === META_MIGRATED) {
            migrated = true;
          } else if (rowId === ROW_LEGACY_CLEARED && payload === META_LEGACY_CLEARED) {
            legacyCleared = true;
          }
        }
      } finally {
        resultSet.close();
      }
      if (raw.length > 0) {
        if (!legacyCleared) {
          if (await StorageService.clearLegacy(context)) {
            await StorageService.markLegacyCleared(store);
          }
        }
        return StorageService.decode(raw);
      }
      if (migrated) {
        return new StoredState([], [], '');
      }

      // 首次从旧版 Preferences 迁移，保留原状态（含用药与 Key），不丢失用户数据。
      const legacyRaw: string = await StorageService.readLegacyRaw(context);
      if (legacyRaw.length > 0) {
        const state: StoredState = StorageService.decode(legacyRaw);
        const stateArgs: Array<relationalStore.ValueType> = [ROW_STATE, legacyRaw];
        await store.executeSql(UPSERT_STATE, stateArgs);
        await StorageService.markMigrated(store);
        if (await StorageService.clearLegacy(context)) {
          await StorageService.markLegacyCleared(store);
        }
        return state;
      }
      await StorageService.markMigrated(store);
      await StorageService.markLegacyCleared(store);
      return new StoredState([], [], '');
    } catch (error) {
      // 数据库异常时仅作只读兜底；正常升级完成后旧 Preferences 不再包含最新状态。
      const legacyRaw: string = await StorageService.readLegacyRaw(context);
      if (legacyRaw.length > 0) {
        try {
          return StorageService.decode(legacyRaw);
        } catch (parseError) {
          return new StoredState([], [], '');
        }
      }
      return new StoredState([], [], '');
    }
  }

  static async save(context: common.Context, state: StoredState): Promise<void> {
    try {
      const store: relationalStore.RdbStore = await StorageService.openStore(context);
      await StorageService.markMigrated(store);
      const args: Array<relationalStore.ValueType> = [ROW_STATE, JSON.stringify(state)];
      await store.executeSql(UPSERT_STATE, args);
    } catch (error) {
      // 原型阶段静默失败；页面仍可正常操作，下一次修改会再次尝试持久化。
    }
  }

  static async clear(context: common.Context): Promise<void> {
    try {
      const store: relationalStore.RdbStore = await StorageService.openStore(context);
      const args: Array<relationalStore.ValueType> = [ROW_STATE];
      await store.executeSql(DELETE_STATE, args);
      await StorageService.markMigrated(store);
      if (await StorageService.clearLegacy(context)) {
        await StorageService.markLegacyCleared(store);
      }
    } catch (error) {
      // ignore
    }
  }

  private static async openStore(context: common.Context): Promise<relationalStore.RdbStore> {
    const store: relationalStore.RdbStore = await relationalStore.getRdbStore(context, DB_CONFIG);
    await store.executeSql(CREATE_STATE_TABLE);
    return store;
  }

  private static async markMigrated(store: relationalStore.RdbStore): Promise<void> {
    const args: Array<relationalStore.ValueType> = [ROW_META, META_MIGRATED];
    await store.executeSql(INSERT_META, args);
  }

  private static async markLegacyCleared(store: relationalStore.RdbStore): Promise<void> {
    const args: Array<relationalStore.ValueType> = [ROW_LEGACY_CLEARED, META_LEGACY_CLEARED];
    await store.executeSql(INSERT_META, args);
  }

  private static async readLegacyRaw(context: common.Context): Promise<string> {
    try {
      const store: preferences.Preferences = await preferences.getPreferences(context, PREF_STORE);
      const rawValue: preferences.ValueType = await store.get(PREF_STATE, '');
      return typeof rawValue === 'string' ? rawValue : '';
    } catch (error) {
      return '';
    }
  }

  private static async clearLegacy(context: common.Context): Promise<boolean> {
    try {
      const store: preferences.Preferences = await preferences.getPreferences(context, PREF_STORE);
      await store.put(PREF_STATE, '');
      await store.flush();
      return true;
    } catch (error) {
      // 旧存储清理失败不影响 RDB 中的新状态；下一次显式清除会再次尝试。
      return false;
    }
  }

  private static decode(rawValue: string): StoredState {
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
  }
}
