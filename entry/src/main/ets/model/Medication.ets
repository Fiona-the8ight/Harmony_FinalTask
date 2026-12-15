export function timeForPeriod(period: string): string {
  if (period === '早上') {
    return '08:00';
  }
  if (period === '中午') {
    return '12:00';
  }
  if (period === '下午') {
    return '16:00';
  }
  if (period === '晚上') {
    return '20:00';
  }
  if (period === '睡前') {
    return '21:00';
  }
  return '09:00';
}

export class DoseSlot {
  time: string;
  period: string;
  taken: boolean;
  reminderId: number;

  constructor(time: string, period: string, taken: boolean, reminderId: number) {
    this.time = time;
    this.period = period;
    this.taken = taken;
    this.reminderId = reminderId;
  }

  cloneWithTaken(value: boolean): DoseSlot {
    return new DoseSlot(this.time, this.period, value, this.reminderId);
  }

  cloneWithReminder(id: number): DoseSlot {
    return new DoseSlot(this.time, this.period, this.taken, id);
  }
}

export class Medication {
  id: string;
  name: string;
  shortName: string;
  dose: string;
  frequency: string;
  timing: string;
  source: string;
  custom: boolean;
  slots: DoseSlot[];
  allowedDoses: string[] = [];
  allowedFrequencies: string[] = [];
  usualDose: string = '';
  usualFrequency: string = '';
  timingNote: string = '';
  aiReference: boolean = false;
  stock: number = -1;
  paused: boolean = false;
  tags: string[] = [];

  constructor(id: string, name: string, shortName: string, dose: string, frequency: string,
              timing: string, source: string, custom: boolean, slots: DoseSlot[]) {
    this.id = id;
    this.name = name;
    this.shortName = shortName;
    this.dose = dose;
    this.frequency = frequency;
    this.timing = timing;
    this.source = source;
    this.custom = custom;
    this.slots = slots;
  }

  cloneWithSlotTaken(index: number, value: boolean): Medication {
    const nextSlots: DoseSlot[] = this.slots.map((slot: DoseSlot, i: number): DoseSlot => {
      return i === index ? slot.cloneWithTaken(value) : slot;
    });
    const next: Medication = new Medication(this.id, this.name, this.shortName, this.dose,
      this.frequency, this.timing, this.source, this.custom, nextSlots);
    next.allowedDoses = this.allowedDoses.slice();
    next.allowedFrequencies = this.allowedFrequencies.slice();
    next.usualDose = this.usualDose;
    next.usualFrequency = this.usualFrequency;
    next.timingNote = this.timingNote;
    next.aiReference = this.aiReference;
    next.stock = this.stock;
    next.paused = this.paused;
    next.tags = this.tags.slice();
    return next;
  }

  cloneWithSlots(slots: DoseSlot[]): Medication {
    const next: Medication = new Medication(this.id, this.name, this.shortName, this.dose,
      this.frequency, this.timing, this.source, this.custom, slots);
    next.allowedDoses = this.allowedDoses.slice();
    next.allowedFrequencies = this.allowedFrequencies.slice();
    next.usualDose = this.usualDose;
    next.usualFrequency = this.usualFrequency;
    next.timingNote = this.timingNote;
    next.aiReference = this.aiReference;
    next.stock = this.stock;
    next.paused = this.paused;
    next.tags = this.tags.slice();
    return next;
  }

  cloneWithStock(stock: number): Medication {
    const next: Medication = this.cloneWithSlots(this.slots.slice());
    next.stock = stock;
    return next;
  }

  cloneWithPaused(paused: boolean): Medication {
    const next: Medication = this.cloneWithSlots(this.slots.slice());
    next.paused = paused;
    return next;
  }

  cloneWithTags(tags: string[]): Medication {
    const next: Medication = this.cloneWithSlots(this.slots.slice());
    next.tags = tags.slice();
    return next;
  }
}

export class DraftMedication {
  guideKey: string;
  name: string;
  shortName: string;
  dose: string;
  frequency: string;
  periods: string[];
  timing: string;
  custom: boolean;
  source: string;
  allowedDoses: string[] = [];
  allowedFrequencies: string[] = [];
  usualDose: string = '';
  usualFrequency: string = '';
  timingNote: string = '';
  aiReference: boolean = false;
  aiIntroShown: boolean = false;

  constructor(guideKey: string, name: string, shortName: string, dose: string, frequency: string,
              periods: string[], timing: string, custom: boolean, source: string) {
    this.guideKey = guideKey;
    this.name = name;
    this.shortName = shortName;
    this.dose = dose;
    this.frequency = frequency;
    this.periods = periods;
    this.timing = timing;
    this.custom = custom;
    this.source = source;
  }

  clone(): DraftMedication {
    const next: DraftMedication = new DraftMedication(this.guideKey, this.name, this.shortName, this.dose,
      this.frequency, this.periods.slice(), this.timing, this.custom, this.source);
    next.allowedDoses = this.allowedDoses.slice();
    next.allowedFrequencies = this.allowedFrequencies.slice();
    next.usualDose = this.usualDose;
    next.usualFrequency = this.usualFrequency;
    next.timingNote = this.timingNote;
    next.aiReference = this.aiReference;
    next.aiIntroShown = this.aiIntroShown;
    return next;
  }

  toMedication(): Medication {
    const slots: DoseSlot[] = this.periods.map((period: string): DoseSlot => {
      return new DoseSlot(timeForPeriod(period), period, false, -1);
    });
    const med: Medication = new Medication(this.guideKey, this.name, this.shortName, this.dose,
      this.frequency, this.timing, this.source, this.custom, slots);
    med.allowedDoses = this.allowedDoses.slice();
    med.allowedFrequencies = this.allowedFrequencies.slice();
    med.usualDose = this.usualDose;
    med.usualFrequency = this.usualFrequency;
    med.timingNote = this.timingNote;
    med.aiReference = this.aiReference;
    if (this.shortName.trim().length > 0) {
      med.tags = [this.shortName.trim()];
    }
    return med;
  }
}

export class MedicationProfile {
  name: string;
  shortName: string;
  allowedDoses: string[];
  allowedFrequencies: string[];
  usualDose: string;
  usualFrequency: string;
  timingNote: string;
  aiReference: boolean;

  constructor(name: string, shortName: string, allowedDoses: string[], allowedFrequencies: string[],
              usualDose: string, usualFrequency: string, timingNote: string, aiReference: boolean) {
    this.name = name;
    this.shortName = shortName;
    this.allowedDoses = allowedDoses;
    this.allowedFrequencies = allowedFrequencies;
    this.usualDose = usualDose;
    this.usualFrequency = usualFrequency;
    this.timingNote = timingNote;
    this.aiReference = aiReference;
  }
}

export class IntentResult {
  intent: string;
  drugName: string;
  drugNames: string[];
  dose: string;
  frequency: string;
  timeOfDay: string;
  mealTiming: string;

  constructor(intent: string, drugName: string, drugNames: string[], dose: string, frequency: string,
              timeOfDay: string, mealTiming: string) {
    this.intent = intent;
    this.drugName = drugName;
    this.drugNames = drugNames;
    this.dose = dose;
    this.frequency = frequency;
    this.timeOfDay = timeOfDay;
    this.mealTiming = mealTiming;
  }
}

export class AgentReply {
  type: string;
  message: string;
  mode: string;
  field: string;
  draft: DraftMedication | null;
  guideName: string;
  guideDose: string;
  guideFrequency: string;
  guideNote: string;
  riskDetail: string;

  constructor(type: string, message: string, mode: string, field: string,
              draft: DraftMedication | null, guideName: string, guideDose: string,
              guideFrequency: string, guideNote: string, riskDetail: string) {
    this.type = type;
    this.message = message;
    this.mode = mode;
    this.field = field;
    this.draft = draft;
    this.guideName = guideName;
    this.guideDose = guideDose;
    this.guideFrequency = guideFrequency;
    this.guideNote = guideNote;
    this.riskDetail = riskDetail;
  }
}

export class ChatItem {
  role: string;
  text: string;

  constructor(role: string, text: string) {
    this.role = role;
    this.text = text;
  }
}

export class StoredState {
  meds: Medication[];
  questions: string[];
  apiKey: string;
  lastDayKey: string;

  constructor(meds: Medication[], questions: string[], apiKey: string, lastDayKey: string = '') {
    this.meds = meds;
    this.questions = questions;
    this.apiKey = apiKey;
    this.lastDayKey = lastDayKey;
  }
}
