import { IntentResult } from '../model/Medication';
import { DrugGuideRepository, MedicationGuide } from '../data/DrugGuide';

export class LocalParser {
  static parse(text: string): IntentResult {
    const normalized: string = text.replace(/\s+/g, '');
    const guides: MedicationGuide[] = DrugGuideRepository.findManyByText(normalized);
    const isCombinationQuestion: boolean = normalized.includes('一起') ||
      normalized.includes('同吃') || normalized.includes('同时') ||
      normalized.includes('能喝') || normalized.includes('能吃') ||
      normalized.includes('同服') || normalized.includes('混着');

    if (isCombinationQuestion || guides.length >= 2) {
      const names: string[] = [];
      for (let i = 0; i < guides.length; i++) {
        names.push(guides[i].name);
      }
      if (names.length >= 2) {
        return new IntentResult('ask_combination', '', names, '', '', '', '');
      }
      if (names.length === 1) {
        return new IntentResult('unknown_combination', names[0], names, '', '', '', '');
      }
      return new IntentResult('unknown', '', [], '', '', '', '');
    }

    const guide: MedicationGuide | null = DrugGuideRepository.findByText(normalized);
    if (guide === null) {
      const guessedName: string = LocalParser.guessDrugName(normalized);
      if (guessedName.length > 0) {
        const dose: string = LocalParser.extractDose(normalized);
        const frequency: string = LocalParser.extractFrequency(normalized);
        const timeOfDay: string = LocalParser.extractTimeOfDay(normalized);
        const mealTiming: string = LocalParser.extractMealTiming(normalized);
        return new IntentResult('add_medication', guessedName, [guessedName], dose, frequency,
          timeOfDay, mealTiming);
      }
      return new IntentResult('unknown', '', [], '', '', '', '');
    }

    const dose: string = LocalParser.extractDose(normalized);
    const frequency: string = LocalParser.extractFrequency(normalized);
    const timeOfDay: string = LocalParser.extractTimeOfDay(normalized);
    const mealTiming: string = LocalParser.extractMealTiming(normalized);
    return new IntentResult('add_medication', guide.name, [guide.name], dose, frequency,
      timeOfDay, mealTiming);
  }

  static normalizeDose(text: string): string {
    const normalized: string = text.trim().replace(/\s+/g, '').replace(/ml/gi, '毫升');
    const match: RegExpMatchArray | null = normalized.match(
      /([0-9]+(?:\.[0-9]+)?|[一二两三四五六七八九十半])(?:小)?(片|粒|袋|支|瓶|毫升|勺|滴|喷|贴|丸|包|量杯|杯|格)/);
    if (match === null) {
      return '';
    }
    const amount: string = LocalParser.numberValue(match[1]);
    if (amount === '半') {
      return '半' + match[2];
    }
    return amount + ' ' + match[2];
  }

  static normalizeFrequency(text: string): string {
    let normalized: string = text.trim().replace(/\s+/g, '')
      .replace(/每日|一日|一天/g, '每天');
    normalized = normalized.replace(/[一二两三四五六七八九十]/g, (ch: string): string =>
      LocalParser.numberValue(ch));
    if (normalized.includes('早晚各') || normalized.includes('早晚一次')) {
      return '每天 2 次';
    }
    if (normalized.includes('早中晚各') || normalized.includes('早中晚一次')) {
      return '每天 3 次';
    }
    const match: RegExpMatchArray | null = normalized.match(/每天(\d+)(?:次|回)/);
    if (match !== null) {
      return '每天 ' + match[1] + ' 次';
    }
    const shortMatch: RegExpMatchArray | null = normalized.match(/^(\d+)(?:次|回)$/);
    if (shortMatch !== null) {
      return '每天 ' + shortMatch[1] + ' 次';
    }
    return '';
  }

  static frequencyCount(frequency: string): number {
    const match: RegExpMatchArray | null = frequency.match(/(\d+)\s*次/);
    if (match === null) {
      return 0;
    }
    return parseInt(match[1], 10);
  }

  static parsePeriods(text: string): string[] {
    const periods: string[] = ['早上', '中午', '下午', '晚上', '睡前'];
    const found: string[] = [];
    for (let i = 0; i < periods.length; i++) {
      if (text.includes(periods[i])) {
        found.push(periods[i]);
      }
    }
    if (found.length === 0) {
      if (text.includes('早中晚')) {
        return ['早上', '中午', '晚上'];
      }
      if (text.includes('早晚')) {
        return ['早上', '晚上'];
      }
    }
    return found;
  }

  static extractDose(text: string): string {
    return LocalParser.normalizeDose(text);
  }

  static extractFrequency(text: string): string {
    return LocalParser.normalizeFrequency(text);
  }

  static extractTimeOfDay(text: string): string {
    return LocalParser.parsePeriods(text).join('、');
  }

  static extractMealTiming(text: string): string {
    const asksChoice: boolean = text.includes('还是') || text.includes('吗') || text.includes('？') || text.includes('?');
    const mentionsBefore: boolean = text.includes('饭前') || text.includes('餐前');
    const mentionsAfter: boolean = text.includes('饭后') || text.includes('餐后') ||
      text.includes('吃完面条') || text.includes('吃完饭') || text.includes('吃完东西') ||
      text.includes('进食后') || text.includes('吃完饭以后');
    if (asksChoice && mentionsBefore && mentionsAfter) {
      return '';
    }
    if (mentionsBefore) {
      return '饭前';
    }
    if (mentionsAfter) {
      return '饭后';
    }
    if (text.includes('随餐') || text.includes('和饭一起')) {
      return '随餐';
    }
    if (text.includes('没特别交代') || text.includes('没有特别交代') ||
      text.includes('不记得') || text.includes('忘了') || text.includes('都行')) {
      return '未特别交代';
    }
    return '';
  }

  static guessDrugName(text: string): string {
    const normalized: string = text.replace(/\s+/g, '');
    const match: RegExpMatchArray | null = normalized.match(
      /^([A-Za-z0-9一-龥]+?(?:颗粒|胶囊|口服液|混悬液|缓释片|肠溶片|片|散|丸|糖浆|滴剂|喷雾剂|软膏|贴剂|膏))/);
    return match === null ? '' : match[1];
  }

  private static numberValue(value: string): string {
    if (value === '一') {
      return '1';
    }
    if (value === '二' || value === '两') {
      return '2';
    }
    if (value === '三') {
      return '3';
    }
    if (value === '四') {
      return '4';
    }
    if (value === '五') {
      return '5';
    }
    if (value === '六') {
      return '6';
    }
    if (value === '七') {
      return '7';
    }
    if (value === '八') {
      return '8';
    }
    if (value === '九') {
      return '9';
    }
    if (value === '十') {
      return '10';
    }
    return value;
  }
}
