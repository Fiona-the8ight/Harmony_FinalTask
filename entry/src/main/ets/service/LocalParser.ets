import { IntentResult } from '../model/Medication';
import { DrugGuideRepository, MedicationGuide } from '../data/DrugGuide';

export class LocalParser {
  static parse(text: string): IntentResult {
    const normalized: string = text.replace(/\s+/g, '');
    const guides: MedicationGuide[] = DrugGuideRepository.findManyByText(normalized);
    const isCombinationQuestion: boolean = normalized.includes('一起') ||
      normalized.includes('同吃') || normalized.includes('同时') ||
      normalized.includes('能喝') || normalized.includes('能吃') ||
      normalized.includes('混着');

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
      return new IntentResult('unknown', '', [], '', '', '', '');
    }

    const dose: string = LocalParser.extractDose(normalized);
    const frequency: string = LocalParser.extractFrequency(normalized);
    const timeOfDay: string = LocalParser.extractTimeOfDay(normalized);
    const mealTiming: string = LocalParser.extractMealTiming(normalized);
    return new IntentResult('add_medication', guide.name, [guide.name], dose, frequency,
      timeOfDay, mealTiming);
  }

  static extractDose(text: string): string {
    const match: RegExpMatchArray | null = text.match(/([0-9一二两三四半])\s*(片|粒|袋|毫升|ml)/);
    if (match === null) {
      return '';
    }
    const amount: string = LocalParser.numberValue(match[1]);
    const unit: string = match[2].toLowerCase() === 'ml' ? '毫升' : match[2];
    if (amount === '半') {
      return '半片';
    }
    return amount + ' ' + unit;
  }

  static extractFrequency(text: string): string {
    if (text.includes('早晚各') || text.includes('早晚一次')) {
      return '每天 2 次';
    }
    const match: RegExpMatchArray | null =
      text.match(/(?:每天|每日|一日|一天)([0-9一二两三四])\s*(?:次|回)/);
    if (match === null) {
      return '';
    }
    return '每天 ' + LocalParser.numberValue(match[1]) + ' 次';
  }

  static extractTimeOfDay(text: string): string {
    if (text.includes('睡前') || text.includes('临睡')) {
      return '睡前';
    }
    if (text.includes('晚上') || text.includes('晚间')) {
      return '晚上';
    }
    if (text.includes('中午') || text.includes('午间')) {
      return '中午';
    }
    if (text.includes('早上') || text.includes('早晨') || text.includes('上午')) {
      return '早上';
    }
    if (text.includes('下午')) {
      return '下午';
    }
    return '';
  }

  static extractMealTiming(text: string): string {
    if (text.includes('饭前') || text.includes('餐前')) {
      return '饭前';
    }
    if (text.includes('饭后') || text.includes('餐后')) {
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
    return value;
  }
}
