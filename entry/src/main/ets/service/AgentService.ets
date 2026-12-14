import { AgentReply, DraftMedication, IntentResult, Medication } from '../model/Medication';
import { DrugGuideRepository, MedicationGuide } from '../data/DrugGuide';
import { DeepSeekService } from './DeepSeekService';
import { LocalParser } from './LocalParser';

export class AgentService {
  static async process(text: string, meds: Medication[], apiKey: string): Promise<AgentReply> {
    let intent: IntentResult;
    let mode: string = 'offline';
    if (apiKey.trim().length > 0) {
      try {
        const names: string[] = [];
        for (let i = 0; i < meds.length; i++) {
          names.push(meds[i].name);
        }
        intent = await DeepSeekService.parseIntent(text, apiKey, names);
        if (intent.intent === 'unknown') {
          const localIntent: IntentResult = LocalParser.parse(text);
          if (localIntent.intent !== 'unknown') {
            intent = localIntent;
          }
        }
        mode = 'online';
      } catch (error) {
        intent = LocalParser.parse(text);
        mode = 'fallback';
      }
    } else {
      intent = LocalParser.parse(text);
    }
    return AgentService.runIntent(intent, text, meds, mode);
  }

  static chooseGuide(draft: DraftMedication, meds: Medication[], mode: string): AgentReply {
    const guide: MedicationGuide | null = DrugGuideRepository.findByKey(draft.guideKey);
    if (guide === null) {
      return AgentService.textReply('这个药不在演示说明书库里，我先不自动改用法。请拿药盒或处方问医生、药师。', mode);
    }
    const safe: DraftMedication = draft.clone();
    safe.dose = guide.usualDose;
    safe.frequency = guide.usualFrequency;
    safe.custom = false;
    safe.source = '说明书核对';
    return AgentService.advance(safe, meds, mode);
  }

  static confirmDoctor(draft: DraftMedication, meds: Medication[], mode: string): AgentReply {
    const safe: DraftMedication = draft.clone();
    safe.custom = true;
    safe.source = '医生确认';
    return AgentService.advance(safe, meds, mode);
  }

  static answerField(draft: DraftMedication, field: string, value: string,
                     meds: Medication[], mode: string): AgentReply {
    const next: DraftMedication = draft.clone();
    if (field === 'dose') {
      const normalizedDose: string = LocalParser.normalizeDose(value);
      if (normalizedDose.length === 0) {
        return AgentService.askAgain(draft, 'dose',
          '没太看懂这个用量。您可以直接点下面的选项，或者像药盒上那样写，例如“1 袋”“1 支”“5 毫升”。', mode);
      }
      next.dose = normalizedDose;
    } else if (field === 'frequency') {
      const normalizedFrequency: string = LocalParser.normalizeFrequency(value);
      if (normalizedFrequency.length === 0) {
        return AgentService.askAgain(draft, 'frequency',
          '一天吃几次？可以直接点下面的 1 次、2 次、3 次、4 次，也可以输入“一日两次”这样的话。', mode);
      }
      next.frequency = normalizedFrequency;
    } else if (field === 'schedule') {
      const periods: string[] = LocalParser.parsePeriods(value);
      const expected: number = LocalParser.frequencyCount(next.frequency);
      if (periods.length === 0 || (expected > 0 && periods.length !== expected)) {
        return AgentService.askAgain(draft, 'schedule',
          '您说的是每天 ' + expected.toString() + ' 次，需要选 ' + expected.toString() +
            ' 个时间点。请点下面最接近的一组，或按“早上、中午、晚上”这样输入。', mode);
      }
      next.periods = periods;
    } else if (field === 'meal') {
      next.timing = value;
    }

    if (!next.custom && (field === 'dose' || field === 'frequency') &&
      AgentService.hasMismatch(next)) {
      return AgentService.mismatchReply(next, meds, mode);
    }
    return AgentService.advance(next, meds, mode);
  }

  private static runIntent(intent: IntentResult, text: string, meds: Medication[], mode: string): AgentReply {
    if (intent.intent === 'ask_combination') {
      const guides: MedicationGuide[] = AgentService.resolveGuides(intent, text);
      if (guides.length < 2) {
        return AgentService.textReply(
          '我暂时只认出其中一种药。为了不猜错，请把两种药的完整药名都告诉我，或者拿着药盒问医生、药师。',
          mode);
      }
      const overlap: string[] = DrugGuideRepository.overlapIngredients(guides);
      if (overlap.length > 0) {
        const detail: string = '重复成分：' + overlap.join('、') +
          '。演示说明书中这些成分重复，叠加可能超量，不建议自行同时服用。' +
          DrugGuideRepository.DEMO_DISCLAIMER;
        return new AgentReply('risk',
          '先别一起吃。' + guides[0].name + ' 和 ' + guides[1].name +
            ' 含有相同成分，叠加可能超量。拿不准时，先问医生或药师最稳妥。',
          mode, '', null, guides[0].name, '', '', '', detail);
      }
      return AgentService.textReply(
        '演示说明书里没有查到这两种药的相同成分，但这不代表可以放心同服。' +
          '如果您正在长期用药，请把两种药的药盒拿给医生或药师确认。' + DrugGuideRepository.DEMO_DISCLAIMER,
        mode);
    }

    if (intent.intent === 'unknown_combination') {
      return AgentService.textReply(
        '我只认出了「' + intent.drugName + '」，另一种药不在演示说明书库里。' +
          '我不能靠猜来判断能否一起服用，请核对另一种药的药盒或咨询医生、药师。',
        mode);
    }

    if (intent.intent !== 'add_medication') {
      return AgentService.textReply(
        '我还没听清要加什么药。您可以直接说：“阿托伐他汀，晚上一片”，' +
          '“999 感冒灵，一天三次”，或者问：“感冒灵和泰诺能一起吃吗？”',
        mode);
    }

    const guide: MedicationGuide | null = DrugGuideRepository.findByText(intent.drugName);
    const fallbackGuide: MedicationGuide | null = guide === null ? DrugGuideRepository.findByText(text) : guide;
    if (fallbackGuide === null) {
      return AgentService.textReply(
        '这个药不在演示说明书库里，我不能替你判断用法。请以药盒说明书和医生处方为准，' +
          '拿不准时咨询医生或药师。',
        mode);
    }

    for (let i = 0; i < meds.length; i++) {
      if (meds[i].id === fallbackGuide.key) {
        const summary: string = meds[i].name + '：' + AgentService.scheduleSummary(meds[i]) +
          '，每次 ' + meds[i].dose + '，' + meds[i].timing + '，' + meds[i].frequency + '。';
        return new AgentReply('already',
          '这个药您已经在药单里了，不用重复加。' + summary,
          mode, '', null, fallbackGuide.name, fallbackGuide.usualDose,
          fallbackGuide.usualFrequency, fallbackGuide.timingNote, '');
      }
    }

    const dose: string = AgentService.normalizeOrRaw(intent.dose, true);
    const frequency: string = AgentService.normalizeOrRaw(intent.frequency, false);
    const periods: string[] = LocalParser.parsePeriods(intent.timeOfDay);
    const draft: DraftMedication = new DraftMedication(
      fallbackGuide.key,
      fallbackGuide.name,
      fallbackGuide.shortName,
      dose,
      frequency,
      periods,
      AgentService.normalizeMeal(intent.mealTiming),
      false,
      '说明书核对'
    );

    if (AgentService.hasMismatch(draft)) {
      return AgentService.mismatchReply(draft, meds, mode);
    }
    return AgentService.advance(draft, meds, mode);
  }

  private static advance(draft: DraftMedication, meds: Medication[], mode: string): AgentReply {
    const guide: MedicationGuide | null = DrugGuideRepository.findByKey(draft.guideKey);
    if (guide === null) {
      return AgentService.textReply('这个药不在演示说明书库里，我先不自动记用法。请核对药盒或咨询医生、药师。', mode);
    }

    if (draft.dose.length === 0) {
      return new AgentReply('askField',
        '好，药名我记住了。您一次吃多少？可以是半片、1 片、1 袋、1 粒、1 支，' +
          '或者按量杯刻度写多少毫升。看药盒上怎么写的就怎么选，也可以直接打字。',
        mode, 'dose', draft, guide.name, guide.usualDose, guide.usualFrequency, guide.timingNote, '');
    }
    if (draft.frequency.length === 0) {
      return new AgentReply('askField',
        '医生让您每天吃几次？一天 2 次、3 次都有可能，点下面最接近的，或直接输入“一日两次”。',
        mode, 'frequency', draft, guide.name, guide.usualDose, guide.usualFrequency, guide.timingNote, '');
    }
    if (draft.periods.length === 0) {
      const count: number = LocalParser.frequencyCount(draft.frequency);
      const prompt: string = count <= 1 ?
        '一般是早上、中午、下午、晚上还是睡前吃？' :
        '一天 ' + count.toString() + ' 次，您一般安排在什么时候？点下面最接近的一组，或直接输入。';
      return new AgentReply('askField', prompt, mode, 'schedule', draft,
        guide.name, guide.usualDose, guide.usualFrequency, guide.timingNote, '');
    }
    if (draft.timing.length === 0) {
      return new AgentReply('askField',
        '医生有没有交代饭前吃、饭后吃、随餐，还是没特别交代？',
        mode, 'meal', draft, guide.name, guide.usualDose, guide.usualFrequency, guide.timingNote, '');
    }
    return new AgentReply('confirm',
      '我按说明书和您说的内容记好了，请看一眼对不对。',
      mode, '', draft, guide.name, guide.usualDose, guide.usualFrequency, guide.timingNote, '');
  }

  private static askAgain(draft: DraftMedication, field: string, message: string, mode: string): AgentReply {
    const guide: MedicationGuide | null = DrugGuideRepository.findByKey(draft.guideKey);
    const guideName: string = guide === null ? '' : guide.name;
    const guideDose: string = guide === null ? '' : guide.usualDose;
    const guideFrequency: string = guide === null ? '' : guide.usualFrequency;
    const guideNote: string = guide === null ? '' : guide.timingNote;
    return new AgentReply('askField', message, mode, field, draft, guideName, guideDose, guideFrequency,
      guideNote, '');
  }

  private static mismatchReply(draft: DraftMedication, meds: Medication[], mode: string): AgentReply {
    const guide: MedicationGuide | null = DrugGuideRepository.findByKey(draft.guideKey);
    if (guide === null) {
      return AgentService.textReply('这个药不在演示说明书库里，我不能替你判断用法。', mode);
    }
    return new AgentReply('mismatch',
      '等一下，和演示说明书里的常见用法对不上。先别急着记，拿出药盒对一下。',
      mode, '', draft, guide.name, guide.usualDose, guide.usualFrequency, guide.timingNote, '');
  }

  private static hasMismatch(draft: DraftMedication): boolean {
    const guide: MedicationGuide | null = DrugGuideRepository.findByKey(draft.guideKey);
    if (guide === null || draft.custom) {
      return false;
    }
    if (draft.dose.length > 0 && !AgentService.doseAllowed(guide, draft.dose)) {
      return true;
    }
    if (draft.frequency.length > 0 && !AgentService.frequencyAllowed(guide, draft.frequency)) {
      return true;
    }
    return false;
  }

  private static doseAllowed(guide: MedicationGuide, claimed: string): boolean {
    for (let i = 0; i < guide.allowedDoses.length; i++) {
      if (AgentService.sameDoseValue(guide.allowedDoses[i], claimed)) {
        return true;
      }
    }
    return false;
  }

  private static sameDoseValue(allowed: string, claimed: string): boolean {
    const claimedNorm: string = LocalParser.normalizeDose(claimed);
    if (claimedNorm.length === 0) {
      return false;
    }
    if (LocalParser.normalizeDose(allowed) === claimedNorm) {
      return true;
    }
    const mainText: string = allowed.replace(/[（(][^）)]*[）)]/g, '');
    if (LocalParser.normalizeDose(mainText) === claimedNorm) {
      return true;
    }
    const paren: RegExpMatchArray | null = allowed.match(/[（(]([^）)]+)[）)]/);
    if (paren !== null && LocalParser.normalizeDose(paren[1]) === claimedNorm) {
      return true;
    }
    const claimedMain: string = claimed.replace(/[（(][^）)]*[）)]/g, '');
    return LocalParser.normalizeDose(claimedMain) === LocalParser.normalizeDose(allowed);
  }

  private static frequencyAllowed(guide: MedicationGuide, claimed: string): boolean {
    const claimedNorm: string = LocalParser.normalizeFrequency(claimed);
    if (claimedNorm.length === 0) {
      return false;
    }
    for (let i = 0; i < guide.allowedFrequencies.length; i++) {
      const allowedNorm: string = LocalParser.normalizeFrequency(guide.allowedFrequencies[i]);
      if (allowedNorm === claimedNorm) {
        return true;
      }
    }
    return false;
  }

  private static normalizeOrRaw(value: string, isDose: boolean): string {
    const trimmed: string = value.trim();
    if (trimmed.length === 0) {
      return '';
    }
    const normalized: string = isDose ? LocalParser.normalizeDose(trimmed) : LocalParser.normalizeFrequency(trimmed);
    return normalized.length > 0 ? normalized : trimmed;
  }

  private static normalizeMeal(value: string): string {
    if (value.includes('饭前') || value.includes('餐前')) {
      return '饭前';
    }
    if (value.includes('饭后') || value.includes('餐后')) {
      return '饭后';
    }
    if (value.includes('随餐')) {
      return '随餐';
    }
    if (value.includes('没特别') || value.includes('未特别') || value.includes('不记得') ||
      value.includes('忘了') || value.includes('都行')) {
      return '未特别交代';
    }
    return value;
  }

  private static scheduleSummary(med: Medication): string {
    if (med.slots.length === 0) {
      return '按医嘱';
    }
    const parts: string[] = [];
    for (let i = 0; i < med.slots.length; i++) {
      parts.push(med.slots[i].period + ' ' + med.slots[i].time);
    }
    return parts.join('、');
  }

  private static resolveGuides(intent: IntentResult, text: string): MedicationGuide[] {
    const result: MedicationGuide[] = [];
    for (let i = 0; i < intent.drugNames.length; i++) {
      const guide: MedicationGuide | null = DrugGuideRepository.findByText(intent.drugNames[i]);
      if (guide !== null && AgentService.indexOfGuide(result, guide.key) < 0) {
        result.push(guide);
      }
    }
    if (result.length < 2) {
      const found: MedicationGuide[] = DrugGuideRepository.findManyByText(text);
      for (let i = 0; i < found.length; i++) {
        if (AgentService.indexOfGuide(result, found[i].key) < 0) {
          result.push(found[i]);
        }
      }
    }
    return result;
  }

  private static indexOfGuide(guides: MedicationGuide[], key: string): number {
    for (let i = 0; i < guides.length; i++) {
      if (guides[i].key === key) {
        return i;
      }
    }
    return -1;
  }

  private static textReply(message: string, mode: string): AgentReply {
    return new AgentReply('text', message, mode, '', null, '', '', '', '', '');
  }
}
