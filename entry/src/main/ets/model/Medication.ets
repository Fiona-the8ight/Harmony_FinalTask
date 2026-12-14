export class Medication {
  id: string;
  name: string;
  shortName: string;
  dose: string;
  frequency: string;
  time: string;
  period: string;
  timing: string;
  source: string;
  custom: boolean;
  taken: boolean;
  reminderId: number;

  constructor(id: string, name: string, shortName: string, dose: string, frequency: string,
              time: string, period: string, timing: string, source: string, custom: boolean,
              taken: boolean, reminderId: number) {
    this.id = id;
    this.name = name;
    this.shortName = shortName;
    this.dose = dose;
    this.frequency = frequency;
    this.time = time;
    this.period = period;
    this.timing = timing;
    this.source = source;
    this.custom = custom;
    this.taken = taken;
    this.reminderId = reminderId;
  }

  cloneWithTaken(value: boolean): Medication {
    return new Medication(this.id, this.name, this.shortName, this.dose, this.frequency, this.time,
      this.period, this.timing, this.source, this.custom, value, this.reminderId);
  }

  cloneWithReminder(id: number): Medication {
    return new Medication(this.id, this.name, this.shortName, this.dose, this.frequency, this.time,
      this.period, this.timing, this.source, this.custom, this.taken, id);
  }
}

export class DraftMedication {
  guideKey: string;
  name: string;
  shortName: string;
  dose: string;
  frequency: string;
  time: string;
  period: string;
  timing: string;
  custom: boolean;
  source: string;

  constructor(guideKey: string, name: string, shortName: string, dose: string, frequency: string,
              time: string, period: string, timing: string, custom: boolean, source: string) {
    this.guideKey = guideKey;
    this.name = name;
    this.shortName = shortName;
    this.dose = dose;
    this.frequency = frequency;
    this.time = time;
    this.period = period;
    this.timing = timing;
    this.custom = custom;
    this.source = source;
  }

  clone(): DraftMedication {
    return new DraftMedication(this.guideKey, this.name, this.shortName, this.dose, this.frequency,
      this.time, this.period, this.timing, this.custom, this.source);
  }

  toMedication(): Medication {
    return new Medication(this.guideKey, this.name, this.shortName, this.dose, this.frequency,
      this.time, this.period, this.timing, this.source, this.custom, false, -1);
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

  constructor(meds: Medication[], questions: string[], apiKey: string) {
    this.meds = meds;
    this.questions = questions;
    this.apiKey = apiKey;
  }
}
