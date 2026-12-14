export class MedicationGuide {
  key: string;
  name: string;
  shortName: string;
  aliases: string[];
  usualDose: string;
  usualFrequency: string;
  timingNote: string;
  ingredients: string[];

  constructor(key: string, name: string, shortName: string, aliases: string[], usualDose: string,
              usualFrequency: string, timingNote: string, ingredients: string[]) {
    this.key = key;
    this.name = name;
    this.shortName = shortName;
    this.aliases = aliases;
    this.usualDose = usualDose;
    this.usualFrequency = usualFrequency;
    this.timingNote = timingNote;
    this.ingredients = ingredients;
  }
}

export class DrugGuideRepository {
  static readonly DEMO_DISCLAIMER: string =
    '演示用简化说明书：只覆盖少量常见药，不能替代完整说明书和医嘱。';

  static readonly guides: MedicationGuide[] = [
    new MedicationGuide('atorvastatin', '阿托伐他汀钙片', '降脂药',
      ['阿托伐他汀', '阿托伐', '立普妥', '降脂药'], '1 片', '每日 1 次',
      '进餐不受影响；请按医生交代的固定时间服用。', []),
    new MedicationGuide('aspirin', '阿司匹林肠溶片', '抗血小板',
      ['阿司匹林', '拜阿司匹灵', '抗血小板药'], '1 片', '每日 1 次',
      '肠溶片应整片吞服，不要掰开；按医生交代餐前或餐后服用。', []),
    new MedicationGuide('amlodipine', '苯磺酸氨氯地平片', '降压药',
      ['氨氯地平', '络活喜', '降压药'], '1 片', '每日 1 次',
      '进餐不受影响；请尽量每天固定时间服用。', []),
    new MedicationGuide('coldPowder', '感冒灵颗粒', '复方感冒药',
      ['感冒灵', '感冒灵颗粒', '999感冒灵'], '1 袋', '按说明书',
      '含有退热止痛成分，不要与其他含相同成分的感冒药叠加。',
      ['对乙酰氨基酚', '马来酸氯苯那敏', '咖啡因']),
    new MedicationGuide('tylenolCold', '泰诺（酚麻美敏片）', '复方感冒药',
      ['泰诺', '酚麻美敏', '泰诺感冒片'], '1 片', '按说明书',
      '含有退热止痛成分，不要与其他含相同成分的感冒药叠加。',
      ['对乙酰氨基酚', '伪麻黄碱', '右美沙芬', '氯苯那敏'])
  ];

  static findByText(text: string): MedicationGuide | null {
    const normalized: string = text.replace(/\s+/g, '');
    let matched: MedicationGuide | null = null;
    let matchedLength: number = 0;
    for (let i = 0; i < DrugGuideRepository.guides.length; i++) {
      const guide: MedicationGuide = DrugGuideRepository.guides[i];
      for (let j = 0; j < guide.aliases.length; j++) {
        const alias: string = guide.aliases[j];
        if (normalized.includes(alias) && alias.length > matchedLength) {
          matched = guide;
          matchedLength = alias.length;
        }
      }
    }
    return matched;
  }

  static findByKey(key: string): MedicationGuide | null {
    for (let i = 0; i < DrugGuideRepository.guides.length; i++) {
      if (DrugGuideRepository.guides[i].key === key) {
        return DrugGuideRepository.guides[i];
      }
    }
    return null;
  }

  static findManyByText(text: string): MedicationGuide[] {
    const normalized: string = text.replace(/\s+/g, '');
    const found: MedicationGuide[] = [];
    for (let i = 0; i < DrugGuideRepository.guides.length; i++) {
      const guide: MedicationGuide = DrugGuideRepository.guides[i];
      let hit: boolean = false;
      for (let j = 0; j < guide.aliases.length; j++) {
        if (normalized.includes(guide.aliases[j])) {
          hit = true;
          break;
        }
      }
      if (hit) {
        found.push(guide);
      }
    }
    return found;
  }

  static overlapIngredients(guides: MedicationGuide[]): string[] {
    const overlap: string[] = [];
    if (guides.length < 2) {
      return overlap;
    }
    const first: string[] = guides[0].ingredients;
    for (let i = 0; i < first.length; i++) {
      let inAll: boolean = true;
      for (let g = 1; g < guides.length; g++) {
        if (!guides[g].ingredients.includes(first[i])) {
          inAll = false;
          break;
        }
      }
      if (inAll) {
        overlap.push(first[i]);
      }
    }
    return overlap;
  }
}
