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
      next.dose = value;
    } else if (field === 'frequency') {
      next.frequency = value;
    } else if (field === 'time') {
      next.period = value;
      next.time = AgentService.reminderTime(value);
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
        '我还没听清要加什么药。您可以直接说：“阿托伐他汀钙片，晚上吃一片”，' +
          '或者问：“感冒灵和泰诺能一起吃吗？”',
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
        const summary: string = meds[i].name + '：' + meds[i].period + ' ' + meds[i].time +
          '，' + meds[i].dose + '，' + meds[i].timing + '。';
        return new AgentReply('already',
          '这个药您已经在药单里了，不用重复加。' + summary,
          mode, '', null, fallbackGuide.name, fallbackGuide.usualDose,
          fallbackGuide.usualFrequency, fallbackGuide.timingNote, '');
      }
    }

    const draft: DraftMedication = new DraftMedication(
      fallbackGuide.key,
      fallbackGuide.name,
      fallbackGuide.shortName,
      intent.dose,
      intent.frequency,
      '',
      '',
      intent.mealTiming,
      false,
      '说明书核对'
    );
    if (intent.timeOfDay.length > 0) {
      draft.period = intent.timeOfDay;
      draft.time = AgentService.reminderTime(intent.timeOfDay);
    }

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
        '好，药名我记住了。您一次吃几片？可以看药盒或处方上的字。',
        mode, 'dose', draft, guide.name, guide.usualDose, guide.usualFrequency, guide.timingNote, '');
    }
    if (draft.frequency.length === 0) {
      return new AgentReply('askField',
        '医生让您每天吃几次？',
        mode, 'frequency', draft, guide.name, guide.usualDose, guide.usualFrequency, guide.timingNote, '');
    }
    if (draft.time.length === 0) {
      return new AgentReply('askField',
        '一般是早上、中午、下午、晚上还是睡前吃？',
        mode, 'time', draft, guide.name, guide.usualDose, guide.usualFrequency, guide.timingNote, '');
    }
    if (draft.timing.length === 0) {
      return new AgentReply('askField',
        '医生有没有交代饭前吃、饭后吃，还是没特别交代？',
        mode, 'meal', draft, guide.name, guide.usualDose, guide.usualFrequency, guide.timingNote, '');
    }
    return new AgentReply('confirm',
      '我按说明书和您说的内容记好了，请看一眼对不对。',
      mode, '', draft, guide.name, guide.usualDose, guide.usualFrequency, guide.timingNote, '');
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
    if (draft.dose.length > 0 && !AgentService.sameDose(guide.usualDose, draft.dose)) {
      return true;
    }
    if (draft.frequency.length > 0 && guide.usualFrequency !== '按说明书' &&
      !AgentService.sameFrequency(guide.usualFrequency, draft.frequency)) {
      return true;
    }
    return false;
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

  private static sameDose(left: string, right: string): boolean {
    return left.replace(/\s+/g, '') === right.replace(/\s+/g, '');
  }

  private static sameFrequency(left: string, right: string): boolean {
    const normalize = (value: string): string => value.replace(/每日|一日/g, '每天').replace(/\s+/g, '');
    return normalize(left) === normalize(right);
  }

  private static reminderTime(period: string): string {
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
    return '按医嘱';
  }

  private static textReply(message: string, mode: string): AgentReply {
    return new AgentReply('text', message, mode, '', null, '', '', '', '', '');
  }
}
