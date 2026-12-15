export class MedicationGuide {
  key: string;
  name: string;
  shortName: string;
  aliases: string[];
  allowedDoses: string[];
  allowedFrequencies: string[];
  usualDose: string;
  usualFrequency: string;
  timingNote: string;
  ingredients: string[];

  constructor(key: string, name: string, shortName: string, aliases: string[],
              allowedDoses: string[], allowedFrequencies: string[], usualDose: string,
              usualFrequency: string, timingNote: string, ingredients: string[]) {
    this.key = key;
    this.name = name;
    this.shortName = shortName;
    this.aliases = aliases;
    this.allowedDoses = allowedDoses;
    this.allowedFrequencies = allowedFrequencies;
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
      ['阿托伐他汀', '阿托伐', '立普妥', '降脂药'],
      ['半片', '1 片', '2 片'], ['每天 1 次'],
      '1 片', '每天 1 次', '进餐不受影响；请按医生交代的固定时间服用。', []),
    new MedicationGuide('aspirin', '阿司匹林肠溶片', '抗血小板',
      ['阿司匹林', '拜阿司匹灵', '抗血小板药'],
      ['半片', '1 片', '2 片'], ['每天 1 次'],
      '1 片', '每天 1 次', '肠溶片应整片吞服，不要掰开；按医生交代餐前或餐后服用。', []),
    new MedicationGuide('amlodipine', '苯磺酸氨氯地平片', '降压药',
      ['氨氯地平', '络活喜', '降压药'],
      ['半片', '1 片', '2 片'], ['每天 1 次'],
      '1 片', '每天 1 次', '进餐不受影响；请尽量每天固定时间服用。', []),
    new MedicationGuide('coldPowder', '感冒灵颗粒（999）', '复方感冒药',
      ['999感冒药', '999感冒', '999感冒灵', '感冒灵颗粒', '感冒灵'],
      ['1 袋'], ['每天 3 次'],
      '1 袋', '每天 3 次', '开水冲服；不要与其他含对乙酰氨基酚的感冒药叠加。',
      ['对乙酰氨基酚', '马来酸氯苯那敏', '咖啡因']),
    new MedicationGuide('tylenolCold', '泰诺（酚麻美敏片）', '复方感冒药',
      ['泰诺', '酚麻美敏', '泰诺感冒片'],
      ['1 片', '2 片'], ['每天 3 次', '每天 4 次'],
      '1 片', '每天 3 次', '不要与其他含对乙酰氨基酚的感冒药叠加。',
      ['对乙酰氨基酚', '伪麻黄碱', '右美沙芬', '氯苯那敏']),
    new MedicationGuide('lianhua', '连花清瘟胶囊', '清瘟解毒',
      ['连花清瘟', '连花清瘟胶囊', '连花'],
      ['1 粒', '2 粒', '3 粒', '4 粒'], ['每天 3 次'],
      '4 粒', '每天 3 次', '饭后服用；具体以药盒说明书为准。', []),
    new MedicationGuide('pudilan', '蒲地蓝消炎口服液', '清热解毒',
      ['蒲地蓝', '蒲地蓝消炎口服液', '蒲地蓝口服液'],
      ['1 支（10 毫升）', '1 瓶（10 毫升）', '半支（5 毫升）', '2 支（20 毫升）'], ['每天 3 次'],
      '1 支（10 毫升）', '每天 3 次', '口服，摇匀；具体以药盒说明书为准。', []),
    new MedicationGuide('smecta', '蒙脱石散', '止泻',
      ['蒙脱石散', '蒙脱石', '思密达'],
      ['半袋', '1 袋', '2 袋'], ['每天 3 次'],
      '1 袋', '每天 3 次', '倒入温水中摇匀服用；具体以药盒说明书为准。', []),
    new MedicationGuide('ibuprofenSuspension', '布洛芬混悬液', '儿童退热',
      ['布洛芬混悬液', '布洛芬', '美林'],
      ['2.5 毫升（量杯）', '5 毫升（量杯）', '10 毫升（量杯）'], ['每天 3 次', '每天 4 次'],
      '5 毫升（量杯）', '每天 3 次', '用量杯量取；儿童用量需按年龄体重并遵医嘱，这里仅作演示。', [])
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
