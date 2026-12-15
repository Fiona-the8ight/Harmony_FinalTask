import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { formBindingData, formProvider } from '@kit.FormKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { DoseSlot, Medication, StoredState } from '../model/Medication';
import { StorageService } from './StorageService';

const FORM_REGISTRY: string = 'yaojiankang_form_registry';
const FORM_IDS_KEY: string = 'active_form_ids';

interface WidgetEventMessage {
  event?: string;
  action?: string;
  medId?: string;
  slotIndex?: number | string;
}

class FormDoseCandidate {
  med: Medication;
  slot: DoseSlot;
  slotIndex: number;
  minutes: number;

  constructor(med: Medication, slot: DoseSlot, slotIndex: number, minutes: number) {
    this.med = med;
    this.slot = slot;
    this.slotIndex = slotIndex;
    this.minutes = minutes;
  }
}

export class FormSnapshot {
  nextMed: string = '还没有用药计划';
  nextTime: string = '--:--';
  nextPeriod: string = '待添加';
  nextDose: string = '打开药渐康添加药物';
  nextStatus: string = '未安排';
  canTake: string = '0';
  takeMedId: string = '';
  takeSlotIndex: string = '0';
}

export class FormService {
  static binding(snapshot: FormSnapshot): formBindingData.FormBindingData {
    return formBindingData.createFormBindingData(snapshot);
  }

  static async registerForm(context: common.Context, formId: string): Promise<void> {
    if (formId.length === 0) {
      return;
    }
    const ids: string[] = await FormService.readFormIds(context);
    if (!ids.includes(formId)) {
      ids.push(formId);
      await FormService.writeFormIds(context, ids);
    }
  }

  static async unregisterForm(context: common.Context, formId: string): Promise<void> {
    const ids: string[] = await FormService.readFormIds(context);
    const remaining: string[] = ids.filter((item: string): boolean => item !== formId);
    await FormService.writeFormIds(context, remaining);
  }

  static async refreshForm(context: common.Context, formId: string): Promise<FormSnapshot> {
    const state: StoredState = await FormService.loadCurrentState(context);
    const snapshot: FormSnapshot = FormService.buildSnapshot(state);
    if (formId.length > 0) {
      try {
        await formProvider.updateForm(formId, FormService.binding(snapshot));
      } catch (error) {
        // 卡片已被桌面移除时更新会失败，不影响应用内数据。
      }
    }
    return snapshot;
  }

  static async updateAllForms(context: common.Context, state: StoredState): Promise<void> {
    const ids: string[] = await FormService.readFormIds(context);
    if (ids.length === 0) {
      return;
    }
    const snapshot: FormSnapshot = FormService.buildSnapshot(state);
    const data: formBindingData.FormBindingData = FormService.binding(snapshot);
    let updatedCount: number = 0;
    for (let i = 0; i < ids.length; i++) {
      try {
        await formProvider.updateForm(ids[i], data);
        updatedCount++;
      } catch (error) {
        hilog.warn(0x0000, 'YaoJianKangForm', 'UI updateForm failed: %{public}s', JSON.stringify(error));
      }
    }
    hilog.info(0x0000, 'YaoJianKangForm', 'updateAllForms total=%{public}d updated=%{public}d next=%{public}s',
      ids.length, updatedCount, snapshot.nextTime);
  }

  static async handleFormEvent(context: common.Context, message: string): Promise<FormSnapshot> {
    const snapshot: FormSnapshot = FormService.buildSnapshot(await FormService.loadCurrentState(context));
    let action: string = '';
    let medId: string = '';
    let slotIndex: number = -1;
    try {
      const parsed: WidgetEventMessage = JSON.parse(message) as WidgetEventMessage;
      action = parsed.event === undefined ? (parsed.action === undefined ? '' : parsed.action) : parsed.event;
      medId = parsed.medId === undefined ? '' : parsed.medId;
      if (parsed.slotIndex !== undefined) {
        slotIndex = typeof parsed.slotIndex === 'number' ? Math.floor(parsed.slotIndex) : parseInt(parsed.slotIndex, 10);
      }
    } catch (error) {
      if (message.trim() === 'take') {
        action = 'take';
      }
    }
    if (action !== 'take' || medId.length === 0 || slotIndex < 0 || isNaN(slotIndex)) {
      return snapshot;
    }
    return await FormService.takeMedication(context, medId, slotIndex);
  }

  private static async takeMedication(context: common.Context, medId: string, slotIndex: number): Promise<FormSnapshot> {
    const state: StoredState = await FormService.loadCurrentState(context);
    let changed: boolean = false;
    for (let i = 0; i < state.meds.length; i++) {
      const med: Medication = state.meds[i];
      if (med.id !== medId || med.paused || slotIndex < 0 || slotIndex >= med.slots.length) {
        continue;
      }
      const slot: DoseSlot = med.slots[slotIndex];
      if (slot.taken) {
        break;
      }
      slot.taken = true;
      if (med.stock >= 0) {
        med.stock = Math.round(Math.max(0, med.stock - FormService.doseValue(med.dose)) * 100) / 100;
      }
      changed = true;
      break;
    }
    if (changed) {
      await StorageService.save(context, state);
    }
    await FormService.updateAllForms(context, state);
    return FormService.buildSnapshot(state);
  }

  private static async loadCurrentState(context: common.Context): Promise<StoredState> {
    const state: StoredState = await StorageService.load(context);
    if (state.meds.length === 0) {
      return state;
    }
    const today: string = FormService.localDayKey();
    if (state.lastDayKey !== today) {
      state.meds = state.meds.map((med: Medication): Medication => {
        const freshSlots: DoseSlot[] = med.slots.map((slot: DoseSlot): DoseSlot => {
          return new DoseSlot(slot.time, slot.period, false, slot.reminderId);
        });
        return med.cloneWithSlots(freshSlots);
      });
      state.lastDayKey = today;
      await StorageService.save(context, state);
    }
    return state;
  }

  private static buildSnapshot(state: StoredState): FormSnapshot {
    const snapshot: FormSnapshot = new FormSnapshot();
    const candidates: FormDoseCandidate[] = [];
    let activeMedicineCount: number = 0;
    for (let i = 0; i < state.meds.length; i++) {
      const med: Medication = state.meds[i];
      if (med.paused) {
        continue;
      }
      activeMedicineCount++;
      for (let j = 0; j < med.slots.length; j++) {
        const slot: DoseSlot = med.slots[j];
        if (!slot.taken) {
          candidates.push(new FormDoseCandidate(med, slot, j, FormService.timeRank(slot.time)));
        }
      }
    }
    if (candidates.length === 0) {
      if (activeMedicineCount > 0) {
        snapshot.nextMed = '今日用药已完成';
        snapshot.nextTime = '✓';
        snapshot.nextPeriod = '今天';
        snapshot.nextDose = '下一次提醒会在明天继续';
        snapshot.nextStatus = '已完成';
      } else if (state.meds.length > 0) {
        snapshot.nextMed = '当前没有待服用的药';
        snapshot.nextPeriod = '已暂停';
        snapshot.nextDose = '打开药渐康恢复或添加药物';
        snapshot.nextStatus = '暂无提醒';
      }
      return snapshot;
    }
    candidates.sort((left: FormDoseCandidate, right: FormDoseCandidate): number => left.minutes - right.minutes);
    const next: FormDoseCandidate = candidates[0];
    const now: Date = new Date();
    const nowMinutes: number = now.getHours() * 60 + now.getMinutes();
    snapshot.nextMed = next.med.name;
    snapshot.nextTime = next.slot.time;
    snapshot.nextPeriod = next.slot.period;
    snapshot.nextDose = next.med.dose + ' · ' + next.med.timing;
    snapshot.nextStatus = nowMinutes >= next.minutes ? '该服药了' : '下一次';
    snapshot.canTake = '1';
    snapshot.takeMedId = next.med.id;
    snapshot.takeSlotIndex = next.slotIndex.toString();
    return snapshot;
  }

  private static timeRank(time: string): number {
    if (!/^\d{2}:\d{2}$/.test(time)) {
      return 9999;
    }
    return parseInt(time.slice(0, 2), 10) * 60 + parseInt(time.slice(3, 5), 10);
  }

  private static doseValue(dose: string): number {
    const text: string = dose.trim();
    if (text.startsWith('半')) {
      return 0.5;
    }
    const match: RegExpMatchArray | null = text.match(/^([0-9]+(?:\.[0-9]+)?)/);
    if (match === null) {
      return 1;
    }
    const value: number = parseFloat(match[1]);
    return isNaN(value) ? 1 : value;
  }

  private static localDayKey(): string {
    const now: Date = new Date();
    const month: string = (now.getMonth() + 1).toString().padStart(2, '0');
    const day: string = now.getDate().toString().padStart(2, '0');
    return now.getFullYear().toString() + '-' + month + '-' + day;
  }

  private static async readFormIds(context: common.Context): Promise<string[]> {
    try {
      const store: preferences.Preferences = await preferences.getPreferences(context, FORM_REGISTRY);
      const raw: preferences.ValueType = await store.get(FORM_IDS_KEY, '[]');
      if (typeof raw !== 'string') {
        return [];
      }
      return JSON.parse(raw) as string[];
    } catch (error) {
      return [];
    }
  }

  private static async writeFormIds(context: common.Context, ids: string[]): Promise<void> {
    try {
      const store: preferences.Preferences = await preferences.getPreferences(context, FORM_REGISTRY);
      await store.put(FORM_IDS_KEY, JSON.stringify(ids));
      await store.flush();
    } catch (error) {
      // 注册表写入失败不阻塞卡片展示。
    }
  }
}
