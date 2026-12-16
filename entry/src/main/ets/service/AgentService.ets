import {
  AgentReply, DraftMedication, IntentResult, Medication, MedicationProfile
} from '../model/Medication';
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
          } else {
            intent = AgentService.recoverStandaloneMedicine(intent, text);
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
    return await AgentService.runIntent(intent, text, meds, mode, apiKey);
  }

  private static recoverStandaloneMedicine(intent: IntentResult, text: string): IntentResult {
    let candidate: string = AgentService.standaloneMedicineName(intent.drugName);
    if (candidate.length === 0) {
      candidate = AgentService.standaloneMedicineName(text);
    }
    if (candidate.length === 0) {
      return intent;
    }
    const compact: string = text.trim().replace(/\s+/g, '');
    const dose: string = LocalParser.extractDose(compact);
    const frequency: string = LocalParser.extractFrequency(compact);
    const timeOfDay: string = LocalParser.extractTimeOfDay(compact);
    const meal: string = LocalParser.extractMealTiming(compact);
    return new IntentResult('add_medication', candidate, [candidate], dose, frequency,
      timeOfDay, meal);
  }

  private static standaloneMedicineName(text: string): string {
    const compact: string = text.trim().replace(/\s+/g, '');
    if (compact.length < 2 || compact.length > 16) {
      return '';
    }
    if (!/^[A-Za-z0-9一-龥·（）()]+$/.test(compact)) {
      return '';
    }
    if (/(怎么|什么|如何|能否|可以|能不能|一起|同吃|同服|吃错|漏服|忘了|你好|您好|谢谢|不知道|没有|哪种|哪个|头疼|发烧|咳嗽|吃药|未知|不确定|无法识别)/.test(compact)) {
      return '';
    }
    return compact;
  }

  static async askQuestion(question: string, meds: Medication[], draft: DraftMedication | null,
                           apiKey: string): Promise<AgentReply> {
    const input: string = question.trim();
    const guidedDraft: DraftMedication | null = draft === null ?
      AgentService.draftFromQuestion(input) : null;
    const answerDraft: DraftMedication | null = guidedDraft === null ? draft : guidedDraft;
    let mode: string = 'offline';
    let answer: string = '';
    if (apiKey.trim().length > 0) {
      try {
        answer = await DeepSeekService.answerMedicationQuestion(input, meds, answerDraft, apiKey);
        mode = 'online';
      } catch (error) {
        answer = AgentService.localQuestionAnswer(input, meds, answerDraft) +
          '\n\n在线问答暂时不可用，以上是本地能确认的有限信息。';
        mode = 'fallback';
      }
    } else {
      answer = AgentService.localQuestionAnswer(input, meds, answerDraft);
    }
    if (guidedDraft === null) {
      return AgentService.textReply(answer, mode);
    }
    for (let i = 0; i < meds.length; i++) {
      if (meds[i].id === guidedDraft.guideKey || meds[i].name === guidedDraft.name) {
        return AgentService.textReply(answer + '\n\n这个药已经在您的药单里：' +
          AgentService.scheduleSummary(meds[i]) + '，每次 ' + meds[i].dose + '，' + meds[i].timing + '。', mode);
      }
    }
    if (AgentService.hasMismatch(guidedDraft)) {
      const mismatch: AgentReply = AgentService.mismatchReply(guidedDraft, meds, mode);
      return new AgentReply('mismatch', answer + '\n\n' + mismatch.message, mode, '', mismatch.draft,
        mismatch.guideName, mismatch.guideDose, mismatch.guideFrequency, mismatch.guideNote, mismatch.riskDetail);
    }
    const next: AgentReply = AgentService.advance(guidedDraft, meds, mode);
    if (next.type === 'askField') {
      return new AgentReply(next.type, answer + '\n\n如果要记进提醒，' + next.message, mode, next.field, next.draft,
        next.guideName, next.guideDose, next.guideFrequency, next.guideNote, next.riskDetail);
    }
    return new AgentReply(next.type, answer + '\n\n' + next.message, mode, next.field, next.draft,
      next.guideName, next.guideDose, next.guideFrequency, next.guideNote, next.riskDetail);
  }

  private static draftFromQuestion(text: string): DraftMedication | null {
    const guide: MedicationGuide | null = DrugGuideRepository.findByText(text);
    if (guide === null) {
      return null;
    }
    const compact: string = text.trim().replace(/\s+/g, '');
    const statedDose: string = AgentService.normalizeOrRaw(LocalParser.extractDose(compact), true);
    const statedFrequency: string = AgentService.normalizeOrRaw(LocalParser.extractFrequency(compact), false);
    const statedPeriods: string[] = LocalParser.parsePeriods(compact);
    const statedMeal: string = AgentService.normalizeMeal(LocalParser.extractMealTiming(compact));
    const draft: DraftMedication = new DraftMedication(
      guide.key, guide.name, guide.shortName, statedDose, statedFrequency, statedPeriods, statedMeal,
      false, '说明书核对');
    draft.allowedDoses = guide.allowedDoses.slice();
    draft.allowedFrequencies = guide.allowedFrequencies.slice();
    draft.usualDose = guide.usualDose;
    draft.usualFrequency = guide.usualFrequency;
    draft.timingNote = guide.timingNote;
    draft.aiReference = false;
    return draft;
  }

  private static localQuestionAnswer(question: string, meds: Medication[], draft: DraftMedication | null): string {
    if (draft !== null) {
      if (draft.timingNote.length > 0) {
        const sourceNote: string = draft.aiReference ? '这是 AI 参考信息，可能有误，请以药盒说明书为准。' :
          '这是内置演示说明书的简短提示，具体以药盒说明书和医嘱为准。';
        return '关于「' + draft.name + '」，目前记录的提示是：' + draft.timingNote + sourceNote;
      }
      return '关于「' + draft.name + '」，当前本地资料不足，建议查看药盒说明书或咨询医生、药师。';
    }
    for (let i = 0; i < meds.length; i++) {
      const med: Medication = meds[i];
      if (question.includes(med.name) || (med.shortName.length > 0 && question.includes(med.shortName))) {
        return '您药单里记录的是「' + med.name + '」：每次 ' + med.dose + '，' + med.frequency + '，' + med.timing +
          '。请按医生医嘱或药盒说明书服用，不要自行调整；具体疑问请咨询医生或药师。';
      }
    }
    return '当前没有可用的在线问答。本地模式只能核对内置演示药和您的药单记录，暂时不能可靠回答这个自由问题。' +
      '请先咨询医生或药师，并核对药盒说明书。';
  }

  // “饭后可以吃吗？”是自由提问；单独回答“饭后/饭后吃/餐后半小时”才是当前 meal 字段的答案。
  static parseMealAnswer(value: string): string {
    const trimmed: string = value.trim();
    if (trimmed.length === 0) {
      return '';
    }
    if (/[?？]|吗|怎么|如何|为什么|为何|能否|能不能|可不可以|可以|是否|还是/.test(trimmed)) {
      return '';
    }
    if (trimmed.includes('饭前') && trimmed.includes('饭后')) {
      return '';
    }
    const normalized: string = AgentService.normalizeMeal(trimmed.replace(/\s+/g, ''));
    if (normalized === '饭前' || normalized === '饭后' || normalized === '随餐' || normalized === '未特别交代') {
      return normalized;
    }
    return '';
  }

  static chooseGuide(draft: DraftMedication, meds: Medication[], mode: string): AgentReply {
    if (draft.usualDose.length === 0) {
      return AgentService.textReply('这个药暂时没有可核对的参考用法，请拿药盒说明书或问医生、药师。', mode);
    }
    const safe: DraftMedication = draft.clone();
    safe.dose = safe.usualDose;
    safe.frequency = safe.usualFrequency;
    safe.custom = false;
    safe.source = safe.aiReference ? 'AI参考·待核对' : '说明书核对';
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
      const normalizedMeal: string = AgentService.parseMealAnswer(value);
      if (normalizedMeal.length === 0) {
        return AgentService.askAgain(draft, 'meal',
          '没太看懂这个服药时机。请直接点下面的“饭前”“饭后”“随餐”或“没特别交代”。', mode);
      }
      next.timing = normalizedMeal;
    }

    if (!next.custom && (field === 'dose' || field === 'frequency') &&
      AgentService.hasMismatch(next)) {
      return AgentService.mismatchReply(next, meds, mode);
    }
    return AgentService.advance(next, meds, mode);
  }

  private static async runIntent(intent: IntentResult, text: string, meds: Medication[],
                                 mode: string, apiKey: string): Promise<AgentReply> {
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
          '“999 感冒灵，一天三次”“小柴胡颗粒”，或者问：“感冒灵和泰诺能一起吃吗？”',
        mode);
    }

    const statedDose: string = AgentService.normalizeOrRaw(intent.dose, true);
    const statedFrequency: string = AgentService.normalizeOrRaw(intent.frequency, false);
    const statedPeriods: string[] = LocalParser.parsePeriods(intent.timeOfDay);
    const statedMeal: string = AgentService.normalizeMeal(intent.mealTiming);

    const guide: MedicationGuide | null = DrugGuideRepository.findByText(intent.drugName);
    const fallbackGuide: MedicationGuide | null = guide === null ? DrugGuideRepository.findByText(text) : guide;
    let draft: DraftMedication | null = null;

    if (fallbackGuide !== null) {
      draft = new DraftMedication(
        fallbackGuide.key,
        fallbackGuide.name,
        fallbackGuide.shortName,
        statedDose,
        statedFrequency,
        statedPeriods,
        statedMeal,
        false,
        '说明书核对'
      );
      draft.allowedDoses = fallbackGuide.allowedDoses.slice();
      draft.allowedFrequencies = fallbackGuide.allowedFrequencies.slice();
      draft.usualDose = fallbackGuide.usualDose;
      draft.usualFrequency = fallbackGuide.usualFrequency;
      draft.timingNote = fallbackGuide.timingNote;
      draft.aiReference = false;
    } else {
      if (mode !== 'online' || apiKey.trim().length === 0) {
        return AgentService.textReply(
          '这个药不在内置的演示说明书库里。现在没有可用的在线 AI，所以我不能替你判断用法；' +
            '配置 DeepSeek Key 并联网后，我可以调用 Agent 帮你查询整理更多药名，但仍需你对照药盒确认。',
          mode);
      }
      const guessedName: string = AgentService.resolveUnknownName(intent, text);
      if (guessedName.length === 0) {
        return AgentService.textReply('这个药名我还没听清，可以再说一次完整药名吗？例如“小柴胡颗粒”。', mode);
      }
      try {
        const profile: MedicationProfile =
          await DeepSeekService.buildDrugProfile(guessedName, text, apiKey);
        draft = AgentService.draftFromProfile(profile, statedDose, statedFrequency, statedPeriods, statedMeal);
      } catch (error) {
        return AgentService.textReply(
          '这个药不在内置演示库，在线 AI 暂时也没能整理出可靠的参考信息。' +
            '请核对药名后再试，或直接以药盒说明书和医生医嘱为准。',
          mode);
      }
    }

    for (let i = 0; i < meds.length; i++) {
      if (meds[i].id === draft.guideKey || meds[i].name === draft.name) {
        const summary: string = meds[i].name + '：' + AgentService.scheduleSummary(meds[i]) +
          '，每次 ' + meds[i].dose + '，' + meds[i].timing + '，' + meds[i].frequency + '。';
        return new AgentReply('already',
          '这个药您已经在药单里了，不用重复加。' + summary,
          mode, '', null, draft.name, draft.usualDose, draft.usualFrequency, draft.timingNote, '');
      }
    }

    if (AgentService.hasMismatch(draft)) {
      return AgentService.mismatchReply(draft, meds, mode);
    }
    return AgentService.advance(draft, meds, mode);
  }

  private static draftFromProfile(profile: MedicationProfile, statedDose: string, statedFrequency: string,
                                  statedPeriods: string[], statedMeal: string): DraftMedication {
    const allowedDoses: string[] = AgentService.normalizeDoseList(profile.allowedDoses, profile.usualDose);
    const allowedFrequencies: string[] =
      AgentService.normalizeFrequencyList(profile.allowedFrequencies, profile.usualFrequency);
    const usualDose: string = allowedDoses.length > 0 ? allowedDoses[0] : LocalParser.normalizeDose(profile.usualDose);
    const usualFrequency: string = allowedFrequencies.length > 0 ? allowedFrequencies[0] :
      LocalParser.normalizeFrequency(profile.usualFrequency);
    const key: string = 'ai-' + profile.name.replace(/\s+/g, '');
    const draft: DraftMedication = new DraftMedication(
      key,
      profile.name,
      profile.shortName,
      statedDose,
      statedFrequency,
      statedPeriods,
      statedMeal,
      false,
      'AI参考·待核对'
    );
    draft.allowedDoses = allowedDoses;
    draft.allowedFrequencies = allowedFrequencies;
    draft.usualDose = usualDose;
    draft.usualFrequency = usualFrequency;
    draft.timingNote = profile.timingNote;
    draft.aiReference = true;
    return draft;
  }

  private static normalizeDoseList(values: string[], usual: string): string[] {
    const result: string[] = [];
    for (let i = 0; i < values.length; i++) {
      const normalized: string = LocalParser.normalizeDose(values[i]);
      const candidate: string = normalized.length > 0 ? normalized : values[i].trim();
      if (candidate.length > 0 && !result.includes(candidate)) {
        result.push(candidate);
      }
    }
    const usualNorm: string = LocalParser.normalizeDose(usual);
    if (result.length === 0 && usualNorm.length > 0) {
      result.push(usualNorm);
    }
    return result;
  }

  private static normalizeFrequencyList(values: string[], usual: string): string[] {
    const result: string[] = [];
    for (let i = 0; i < values.length; i++) {
      const normalized: string = LocalParser.normalizeFrequency(values[i]);
      if (normalized.length > 0 && !result.includes(normalized)) {
        result.push(normalized);
      }
    }
    const usualNorm: string = LocalParser.normalizeFrequency(usual);
    if (result.length === 0 && usualNorm.length > 0) {
      result.push(usualNorm);
    }
    return result;
  }

  private static resolveUnknownName(intent: IntentResult, text: string): string {
    if (intent.drugName.trim().length > 0) {
      return intent.drugName.trim();
    }
    const match: RegExpMatchArray | null = text.replace(/\s+/g, '')
      .match(/^([A-Za-z0-9一-龥]+?(?:颗粒|胶囊|口服液|混悬液|缓释片|肠溶片|片|散|丸|糖浆|滴剂|喷雾剂|软膏|贴剂|膏))/);
    return match === null ? '' : match[1];
  }

  private static advance(draft: DraftMedication, meds: Medication[], mode: string): AgentReply {
    if (draft.usualDose.length === 0) {
      return AgentService.textReply('这个药暂时没有可靠的参考用法，请核对药盒说明书或咨询医生、药师。', mode);
    }
    let refPrefix: string = '';
    if (draft.aiReference && !draft.aiIntroShown) {
      refPrefix = '我认出您说的是「' + draft.name + '」。它不在内置演示库，我先按 AI 参考信息帮您整理，请以药盒说明书为准。';
      draft.aiIntroShown = true;
    }
    if (draft.dose.length === 0) {
      return new AgentReply('askField',
        refPrefix + (draft.aiReference ?
          '您一次吃多少？可以点下面这个药常见的写法，也可以照药盒上的剂量直接输入。' :
          '您一次吃多少？可以是半片、1 片、1 袋、1 粒、1 支，或者按量杯刻度写多少毫升。看药盒上怎么写的就怎么选，也可以直接打字。'),
        mode, 'dose', draft, draft.name, draft.usualDose, draft.usualFrequency, draft.timingNote, '');
    }
    if (draft.frequency.length === 0) {
      return new AgentReply('askField',
        refPrefix + (draft.aiReference ?
          '医生让您每天吃几次？先从下面的常见频次里选最接近的，或按处方输入。' :
          '医生让您每天吃几次？一天 2 次、3 次都有可能，点下面最接近的，或直接输入“一日两次”。'),
        mode, 'frequency', draft, draft.name, draft.usualDose, draft.usualFrequency, draft.timingNote, '');
    }
    if (draft.periods.length === 0) {
      const count: number = LocalParser.frequencyCount(draft.frequency);
      const prompt: string = count <= 1 ?
        '一般是早上、中午、下午、晚上还是睡前吃？' :
        '一天 ' + count.toString() + ' 次，您一般安排在什么时候？点下面最接近的一组，或直接输入。';
      return new AgentReply('askField', refPrefix + prompt, mode, 'schedule', draft,
        draft.name, draft.usualDose, draft.usualFrequency, draft.timingNote, '');
    }
    if (draft.timing.length === 0) {
      return new AgentReply('askField',
        refPrefix + '医生有没有交代饭前吃、饭后吃、随餐，还是没特别交代？',
        mode, 'meal', draft, draft.name, draft.usualDose, draft.usualFrequency, draft.timingNote, '');
    }
    return new AgentReply('confirm',
      draft.aiReference ? '我按 AI 参考信息和你说的内容整理好了，请看一遍，并拿药盒核对后再保存。' :
        '我按说明书和您说的内容记好了，请看一眼对不对。',
      mode, '', draft, draft.name, draft.usualDose, draft.usualFrequency, draft.timingNote, '');
  }

  private static askAgain(draft: DraftMedication, field: string, message: string, mode: string): AgentReply {
    return new AgentReply('askField', message, mode, field, draft, draft.name, draft.usualDose,
      draft.usualFrequency, draft.timingNote, '');
  }

  private static mismatchReply(draft: DraftMedication, meds: Medication[], mode: string): AgentReply {
    if (draft.usualDose.length === 0) {
      return AgentService.textReply('这个药暂时没有可核对的参考说明，我不能替你判断用法。', mode);
    }
    return new AgentReply('mismatch',
      draft.aiReference ? '等一下，您说的用法和 AI 整理的参考信息对不上。先别急着记，拿出药盒对一下。' :
        '等一下，和演示说明书里的常见用法对不上。先别急着记，拿出药盒对一下。',
      mode, '', draft, draft.name, draft.usualDose, draft.usualFrequency, draft.timingNote, '');
  }

  private static hasMismatch(draft: DraftMedication): boolean {
    if (draft.custom) {
      return false;
    }
    if (draft.dose.length > 0 && draft.allowedDoses.length > 0 &&
      !AgentService.doseAllowed(draft.allowedDoses, draft.dose)) {
      return true;
    }
    if (draft.frequency.length > 0 && draft.allowedFrequencies.length > 0 &&
      !AgentService.frequencyAllowed(draft.allowedFrequencies, draft.frequency)) {
      return true;
    }
    return false;
  }

  private static doseAllowed(allowedDoses: string[], claimed: string): boolean {
    for (let i = 0; i < allowedDoses.length; i++) {
      if (AgentService.sameDoseValue(allowedDoses[i], claimed)) {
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

  private static frequencyAllowed(allowedFrequencies: string[], claimed: string): boolean {
    const claimedNorm: string = LocalParser.normalizeFrequency(claimed);
    if (claimedNorm.length === 0) {
      return false;
    }
    for (let i = 0; i < allowedFrequencies.length; i++) {
      const allowedNorm: string = LocalParser.normalizeFrequency(allowedFrequencies[i]);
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
    if (value.includes('没特别') || value.includes('没有特别') || value.includes('未特别') ||
      value.includes('不记得') || value.includes('忘了') || value.includes('都行')) {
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
