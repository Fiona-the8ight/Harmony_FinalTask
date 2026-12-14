import { http } from '@kit.NetworkKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { IntentResult } from '../model/Medication';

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

export class DeepSeekService {
  private static cache: Map<string, IntentResult> = new Map<string, IntentResult>();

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
