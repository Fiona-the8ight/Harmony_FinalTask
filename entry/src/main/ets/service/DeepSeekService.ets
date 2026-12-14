import { http } from '@kit.NetworkKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { IntentResult, MedicationProfile } from '../model/Medication';

const DEEPSEEK_URL: string = 'https://api.deepseek.com/chat/completions';
const DEEPSEEK_MODEL: string = 'deepseek-flash';

class ApiMessage {
  role: string;
  content: string;

  constructor(role: string, content: string) {
    this.role = role;
    this.content = content;
  }
}

class ResponseFormatPayload {
  type: string = 'json_object';
}

class ChatRequestBody {
  model: string = DEEPSEEK_MODEL;
  messages: ApiMessage[];
  stream: boolean = false;
  temperature: number = 0;
  max_tokens: number = 420;
  response_format: ResponseFormatPayload = new ResponseFormatPayload();

  constructor(messages: ApiMessage[]) {
    this.messages = messages;
  }
}

interface ResponseMessage {
  role: string;
  content: string;
}

interface ResponseChoice {
  message: ResponseMessage;
  finish_reason: string;
}

interface ResponseBody {
  choices: ResponseChoice[];
  usage?: ResponseUsage;
}

interface ResponseUsage {
  prompt_tokens: number;
  completion_tokens: number;
  total_tokens: number;
}

interface IntentPayload {
  intent?: string;
  drug_name?: string;
  drug_names?: string[];
  dose?: string;
  frequency?: string;
  time_of_day?: string;
  meal_timing?: string;
}

interface DrugProfilePayload {
  name?: string;
  short_name?: string;
  allowed_doses?: string[];
  allowed_frequencies?: string[];
  usual_dose?: string;
  usual_frequency?: string;
  timing_note?: string;
}

export class DeepSeekService {
  private static cache: Map<string, IntentResult> = new Map<string, IntentResult>();
  private static profileCache: Map<string, MedicationProfile> = new Map<string, MedicationProfile>();

  static async parseIntent(text: string, apiKey: string, currentMedNames: string[]): Promise<IntentResult> {
    const key: string = apiKey.trim();
    if (key.length === 0) {
      throw new Error('NO_API_KEY');
    }

    const safeText: string = text.trim().slice(0, 500);
    const cacheKey: string = safeText + '|' + currentMedNames.join(',');
    const cached: IntentResult | undefined = DeepSeekService.cache.get(cacheKey);
    if (cached !== undefined) {
      return cached;
    }

    const systemPrompt: string =
      '你是“别吃错”用药核对应用的意图解析器。只输出 JSON，不要输出解释、诊断或用药建议。' +
      '可识别的演示药：阿托伐他汀钙片、阿司匹林肠溶片、苯磺酸氨氯地平片、感冒灵颗粒（999）、泰诺（酚麻美敏片）、' +
      '连花清瘟胶囊、蒲地蓝消炎口服液、蒙脱石散、布洛芬混悬液。' +
      '用户可能想加一种药，或询问两种药能否一起服用。' +
      '请输出：{"intent":"add_medication或ask_combination或unknown","drug_name":"规范药名","drug_names":["规范药名"],' +
      '"dose":"按药盒写法归一化，如 半片、1 片、1 粒、1 袋、1 支（10 毫升）、5 毫升、10 毫升",' +
      '"frequency":"统一写成 每天 1 次/每天 2 次/每天 3 次/每天 4 次",' +
      '"time_of_day":"单次填 早上/中午/下午/晚上/睡前；多次用顿号连接，如 早上、中午、晚上；不确定留空",' +
      '"meal_timing":"饭前/饭后/随餐/未特别交代/空"}。' +
      '用户没说或不确定的字段必须留空，不要猜测。询问两种药同服时，intent 必须是 ask_combination。';

    const userPrompt: string = '当前药单：' + (currentMedNames.length > 0 ? currentMedNames.join('、') : '无') +
      '\n用户原话：' + safeText;
    const body: ChatRequestBody = new ChatRequestBody([
      new ApiMessage('system', systemPrompt),
      new ApiMessage('user', userPrompt)
    ]);

    const headers: Record<string, string> = {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer ' + key
    };
    const requestOptions: http.HttpRequestOptions = {
      method: http.RequestMethod.POST,
      header: headers,
      extraData: JSON.stringify(body),
      expectDataType: http.HttpDataType.STRING,
      connectTimeout: 8000,
      readTimeout: 16000,
      usingCache: false
    };

    const httpRequest: http.HttpRequest = http.createHttp();
    try {
      const response: http.HttpResponse = await httpRequest.request(DEEPSEEK_URL, requestOptions);
      if (response.responseCode !== 200) {
        throw new Error('HTTP_' + response.responseCode.toString());
      }
      const raw: string = response.result as string;
      const completion: ResponseBody = JSON.parse(raw) as ResponseBody;
      if (completion.choices.length === 0) {
        throw new Error('EMPTY_CHOICE');
      }
      if (completion.usage !== undefined) {
        hilog.info(0x0000, 'BieCuoCuo',
          'DeepSeek usage: prompt=%{public}d completion=%{public}d total=%{public}d',
          completion.usage.prompt_tokens, completion.usage.completion_tokens, completion.usage.total_tokens);
      }
      const content: string = completion.choices[0].message.content.trim();
      if (content.length === 0) {
        throw new Error('EMPTY_CONTENT');
      }
      const payload: IntentPayload = JSON.parse(content) as IntentPayload;
      const result: IntentResult = DeepSeekService.fromPayload(payload);
      DeepSeekService.cache.set(cacheKey, result);
      return result;
    } finally {
      httpRequest.destroy();
    }
  }

  static async buildDrugProfile(drugName: string, userText: string, apiKey: string): Promise<MedicationProfile> {
    const key: string = apiKey.trim();
    if (key.length === 0) {
      throw new Error('NO_API_KEY');
    }
    const cacheKey: string = drugName.trim() + '|' + userText.trim().slice(0, 200);
    const cached: MedicationProfile | undefined = DeepSeekService.profileCache.get(cacheKey);
    if (cached !== undefined) {
      return cached;
    }
    const systemPrompt: string =
      '你是“别吃错”应用的药名信息整理助手。只输出 JSON，不要输出解释或诊断。' +
      '请依据公开药品说明书常识，为药名整理结构化参考信息；不确定时不要编造，宁可少给选项。' +
      '不推荐处方药、不判断病情。输出：{"name":"规范药名","short_name":"通俗分类",' +
      '"allowed_doses":["常见剂量写法，如 1 袋、4 粒、1 支（10 毫升）、5 毫升"],' +
      '"allowed_frequencies":["统一写成 每天 1 次/每天 2 次/每天 3 次/每天 4 次"],' +
      '"usual_dose":"最常规的一项","usual_frequency":"最常规的一项",' +
      '"timing_note":"饭前/饭后等简短提示，以药盒说明书为准"}。' +
      '这些内容只作参考，用户必须对照药盒说明书确认。';
    const userPrompt: string = '药名：' + drugName.trim() + '\n用户原话：' + userText.trim().slice(0, 300);
    const body: ChatRequestBody = new ChatRequestBody([
      new ApiMessage('system', systemPrompt),
      new ApiMessage('user', userPrompt)
    ]);
    body.max_tokens = 520;
    const headers: Record<string, string> = {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer ' + key
    };
    const requestOptions: http.HttpRequestOptions = {
      method: http.RequestMethod.POST,
      header: headers,
      extraData: JSON.stringify(body),
      expectDataType: http.HttpDataType.STRING,
      connectTimeout: 8000,
      readTimeout: 16000,
      usingCache: false
    };
    const httpRequest: http.HttpRequest = http.createHttp();
    try {
      const response: http.HttpResponse = await httpRequest.request(DEEPSEEK_URL, requestOptions);
      if (response.responseCode !== 200) {
        throw new Error('HTTP_' + response.responseCode.toString());
      }
      const raw: string = response.result as string;
      const completion: ResponseBody = JSON.parse(raw) as ResponseBody;
      if (completion.choices.length === 0) {
        throw new Error('EMPTY_CHOICE');
      }
      if (completion.usage !== undefined) {
        hilog.info(0x0000, 'BieCuoCuo',
          'DeepSeek usage: prompt=%{public}d completion=%{public}d total=%{public}d',
          completion.usage.prompt_tokens, completion.usage.completion_tokens, completion.usage.total_tokens);
      }
      const content: string = completion.choices[0].message.content.trim();
      if (content.length === 0) {
        throw new Error('EMPTY_CONTENT');
      }
      const payload: DrugProfilePayload = JSON.parse(content) as DrugProfilePayload;
      const profile: MedicationProfile = DeepSeekService.fromProfilePayload(payload, drugName);
      DeepSeekService.profileCache.set(cacheKey, profile);
      return profile;
    } finally {
      httpRequest.destroy();
    }
  }

  private static fromProfilePayload(payload: DrugProfilePayload, fallbackName: string): MedicationProfile {
    const name: string = payload.name === undefined || payload.name.trim().length === 0 ?
      fallbackName : payload.name.trim();
    const shortName: string = payload.short_name === undefined || payload.short_name.trim().length === 0 ?
      'AI参考' : payload.short_name.trim();
    const allowedDoses: string[] = payload.allowed_doses === undefined ? [] : payload.allowed_doses;
    const allowedFrequencies: string[] = payload.allowed_frequencies === undefined ? [] : payload.allowed_frequencies;
    const usualDose: string = payload.usual_dose === undefined ? '' : payload.usual_dose.trim();
    const usualFrequency: string = payload.usual_frequency === undefined ? '' : payload.usual_frequency.trim();
    if (usualDose.length === 0 && allowedDoses.length === 0) {
      throw new Error('EMPTY_DOSES');
    }
    if (allowedDoses.length === 0) {
      allowedDoses.push(usualDose);
    }
    const resolvedUsualDose: string = usualDose.length > 0 ? usualDose : allowedDoses[0];
    if (allowedFrequencies.length === 0 && usualFrequency.length > 0) {
      allowedFrequencies.push(usualFrequency);
    }
    const resolvedUsualFrequency: string = usualFrequency.length > 0 ? usualFrequency :
      (allowedFrequencies.length > 0 ? allowedFrequencies[0] : '');
    const timingNote: string = payload.timing_note === undefined || payload.timing_note.trim().length === 0 ?
      '请以药盒说明书和医生医嘱为准。' : payload.timing_note.trim();
    return new MedicationProfile(name, shortName, allowedDoses, allowedFrequencies,
      resolvedUsualDose, resolvedUsualFrequency, timingNote, true);
  }

  private static fromPayload(payload: IntentPayload): IntentResult {
    const intent: string = payload.intent === undefined ? 'unknown' : payload.intent.trim();
    const drugName: string = payload.drug_name === undefined ? '' : payload.drug_name.trim();
    const names: string[] = payload.drug_names === undefined ? [] : payload.drug_names;
    const dose: string = payload.dose === undefined ? '' : payload.dose.trim();
    const frequency: string = payload.frequency === undefined ? '' : payload.frequency.trim();
    const timeOfDay: string = payload.time_of_day === undefined ? '' : payload.time_of_day.trim();
    const mealTiming: string = payload.meal_timing === undefined ? '' : payload.meal_timing.trim();
    return new IntentResult(intent, drugName, names, dose, frequency, timeOfDay, mealTiming);
  }
}
