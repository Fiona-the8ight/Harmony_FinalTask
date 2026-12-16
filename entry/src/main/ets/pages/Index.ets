import { common } from '@kit.AbilityKit';
import { inputMethod } from '@kit.IMEKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppColors, AppGlass, AppText } from '../common/Theme';
import {
  AgentReply, ChatItem, DoseSlot, DraftMedication, IntentResult, Medication, StoredState, timeForPeriod
} from '../model/Medication';
import { AgentService } from '../service/AgentService';
import { LocalParser } from '../service/LocalParser';
import { NotificationService } from '../service/NotificationService';
import { PinyinSearch } from '../service/PinyinSearch';
import { StorageService } from '../service/StorageService';
import { FormService } from '../service/FormService';

class DoseEntry {
  med: Medication;
  slot: DoseSlot;
  slotIndex: number;

  constructor(med: Medication, slot: DoseSlot, slotIndex: number) {
    this.med = med;
    this.slot = slot;
    this.slotIndex = slotIndex;
  }

  key(): string {
    return this.med.id + '|' + this.slotIndex.toString() + '|' + this.slot.taken.toString() + '|' +
      this.slot.reminderId.toString() + '|' + this.med.dose + '|' + this.med.frequency + '|' +
      this.med.timing + '|' + this.slot.time + '|' + this.med.source + '|' + this.med.stock.toString();
  }
}

@Entry
@Component
struct Index {
  @State activeTab: number = 0;
  @State meds: Medication[] = [];
  @State questions: string[] = [];
  @State apiKey: string = '';
  @State apiKeyInput: string = '';
  @State todayText: string = '';
  @State showAdd: boolean = false;
  @State showSettings: boolean = false;
  @State showClearConfirm: boolean = false;
  @State addMessages: ChatItem[] = [];
  @State addStep: string = 'input';
  @State askField: string = '';
  @State draft: DraftMedication | null = null;
  @State guideName: string = '';
  @State guideDose: string = '';
  @State guideFrequency: string = '';
  @State guideNote: string = '';
  @State riskDetail: string = '';
  @State agentMode: string = 'offline';
  @State agentBusy: boolean = false;
  @State agentActivity: string = '';
  @State userInput: string = '';
  @State whyOpen: boolean = false;
  @State inAppReminderVisible: boolean = false;
  @State reminderMedId: string = '';
  @State reminderSlotIndex: number = 0;
  @State reminderTitle: string = '';
  @State reminderBody: string = '';
  @State demoReminderId: number = -1;
  @State medSearch: string = '';
  @State medFilter: string = '全部';
  @State showEdit: boolean = false;
  @State editMedId: string = '';
  @State editDoseIndex: number = 1;
  @State editDoseUnit: string = '片';
  @State editFrequencyIndex: number = 0;
  @State editFrequency: string = '';
  @State editPeriods: string[] = [];
  @State editTiming: string = '';
  @State editStockInput: string = '';
  @State editTagsInput: string = '';
  @State confirmDeleteVisible: boolean = false;
  @State deleteMedId: string = '';
  @State deleteSlotIndex: number = -1;
  @State deleteTitle: string = '';
  @State deleteBody: string = '';

  private chatScroller: Scroller = new Scroller();
  private snoozeTimer: number = -1;

  aboutToAppear(): void {
    this.todayText = this.formatToday();
    this.loadState();
    const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    context.eventHub.on('yaojiankang_foreground', () => {
      this.handleForegroundRefresh();
    });
  }

  aboutToDisappear(): void {
    this.clearSnoozeTimer();
    const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    context.eventHub.off('yaojiankang_foreground');
  }

  private handleForegroundRefresh(): void {
    this.todayText = this.formatToday();
    this.loadState();
  }

  private formatToday(): string {
    const now: Date = new Date();
    const weekdays: string[] = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'];
    return (now.getMonth() + 1).toString() + '月' + now.getDate().toString() + '日 · ' +
      weekdays[now.getDay()];
  }

  private async loadState(): Promise<void> {
    const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    const stored: StoredState = await StorageService.load(context);
    if (stored.meds.length > 0) {
      this.meds = stored.meds;
    }
    if (stored.questions.length > 0) {
      this.questions = stored.questions;
    }
    this.apiKey = stored.apiKey;
    this.agentMode = this.apiKey.trim().length > 0 ? 'online-ready' : 'offline';
    if (stored.meds.length === 0) {
      this.meds = this.defaultMeds();
      this.persistState();
    } else if (stored.lastDayKey !== this.localDayKey()) {
      this.meds = this.meds.map((med: Medication): Medication => this.resetDailyTaken(med));
      this.persistState();
    }
    await this.syncActiveReminders();
  }

  private persistState(): void {
    const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    const state: StoredState = new StoredState(this.meds, this.questions, this.apiKey, this.localDayKey());
    StorageService.save(context, state);
    FormService.updateAllForms(context, state);
  }

  private localDayKey(): string {
    const now: Date = new Date();
    const month: string = (now.getMonth() + 1).toString().padStart(2, '0');
    const day: string = now.getDate().toString().padStart(2, '0');
    return now.getFullYear().toString() + '-' + month + '-' + day;
  }

  private resetDailyTaken(med: Medication): Medication {
    const freshSlots: DoseSlot[] = [];
    for (let i = 0; i < med.slots.length; i++) {
      const slot: DoseSlot = med.slots[i];
      freshSlots.push(new DoseSlot(slot.time, slot.period, false, slot.reminderId));
    }
    return med.cloneWithSlots(freshSlots);
  }

  private showToast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message });
  }

  private sortedMeds(): Medication[] {
    const result: Medication[] = this.meds.slice();
    result.sort((left: Medication, right: Medication): number => {
      if (left.paused !== right.paused) {
        return left.paused ? 1 : -1;
      }
      return this.firstSlotRank(left) - this.firstSlotRank(right);
    });
    return result;
  }

  private firstSlotRank(med: Medication): number {
    if (med.slots.length === 0) {
      return 9999;
    }
    return this.timeRank(med.slots[0].time);
  }

  private timeRank(time: string): number {
    if (!/^\d{2}:\d{2}$/.test(time)) {
      return 9999;
    }
    return parseInt(time.slice(0, 2), 10) * 60 + parseInt(time.slice(3, 5), 10);
  }

  private timelineEntries(): DoseEntry[] {
    const entries: DoseEntry[] = [];
    for (let i = 0; i < this.meds.length; i++) {
      const med: Medication = this.meds[i];
      if (med.paused) {
        continue;
      }
      for (let j = 0; j < med.slots.length; j++) {
        entries.push(new DoseEntry(med, med.slots[j], j));
      }
    }
    entries.sort((left: DoseEntry, right: DoseEntry): number => {
      return this.timeRank(left.slot.time) - this.timeRank(right.slot.time);
    });
    return entries;
  }

  private medRenderKey(med: Medication): string {
    const slotKeys: string[] = med.slots.map((slot: DoseSlot): string => {
      return slot.time + ':' + slot.period + ':' + slot.taken.toString() + ':' + slot.reminderId.toString();
    });
    return med.id + '|' + med.dose + '|' + med.frequency + '|' + med.timing + '|' +
      med.source + '|' + med.stock.toString() + '|' + med.paused.toString() + '|' +
      med.tags.join('、') + '|' + slotKeys.join(',');
  }

  private totalDoseCount(): number {
    let count: number = 0;
    for (let i = 0; i < this.meds.length; i++) {
      if (!this.meds[i].paused) {
        count += this.meds[i].slots.length;
      }
    }
    return count;
  }

  private completedCount(): number {
    let count: number = 0;
    for (let i = 0; i < this.meds.length; i++) {
      if (this.meds[i].paused) {
        continue;
      }
      for (let j = 0; j < this.meds[i].slots.length; j++) {
        if (this.meds[i].slots[j].taken) {
          count++;
        }
      }
    }
    return count;
  }

  private pausedMedCount(): number {
    let count: number = 0;
    for (let i = 0; i < this.meds.length; i++) {
      if (this.meds[i].paused) {
        count++;
      }
    }
    return count;
  }

  private remainingDoseCount(): number {
    const remaining: number = this.totalDoseCount() - this.completedCount();
    return remaining < 0 ? 0 : remaining;
  }

  private homeStatusText(): string {
    const total: number = this.totalDoseCount();
    if (total === 0) {
      return this.pausedMedCount() > 0 ? '当前药物都已暂停提醒，可在药单里恢复。' : '今天没有需要服用的药。';
    }
    if (this.remainingDoseCount() === 0) {
      return '今天的药都完成了，好好休息一下。';
    }
    return '还有 ' + this.remainingDoseCount().toString() + ' 次待服用，到点会温柔提醒您。';
  }

  private nowMinutes(): number {
    const now: Date = new Date();
    return now.getHours() * 60 + now.getMinutes();
  }

  private isEntryOverdue(entry: DoseEntry): boolean {
    return !entry.slot.taken && this.timeRank(entry.slot.time) <= this.nowMinutes();
  }

  private entryBadgeText(entry: DoseEntry): string {
    if (entry.slot.taken) {
      return '已服用';
    }
    if (this.isEntryOverdue(entry)) {
      return '已到点';
    }
    if (this.nextEntryKey() === entry.key()) {
      return '下一次';
    }
    return '';
  }

  private entryBadgeColor(entry: DoseEntry): string {
    if (entry.slot.taken) {
      return AppColors.MUTED;
    }
    if (this.isEntryOverdue(entry)) {
      return AppColors.DANGER;
    }
    return AppColors.ACCENT_TEXT;
  }

  private entryBadgeBackground(entry: DoseEntry): string {
    if (entry.slot.taken) {
      return AppColors.SURFACE_2;
    }
    if (this.isEntryOverdue(entry)) {
      return AppColors.DANGER_BG;
    }
    return AppColors.ACCENT_SOFT;
  }

  private roundQuantity(value: number): number {
    return Math.round(value * 100) / 100;
  }

  private formatQuantity(value: number): string {
    if (Math.abs(value - Math.round(value)) < 0.001) {
      return Math.round(value).toString();
    }
    let text: string = value.toFixed(2);
    while (text.endsWith('0')) {
      text = text.slice(0, text.length - 1);
    }
    if (text.endsWith('.')) {
      text = text.slice(0, text.length - 1);
    }
    return text;
  }

  private stockText(med: Medication): string {
    if (med.stock < 0) {
      return '未统计余量';
    }
    const unit: string = this.doseUnitFromText(med.dose);
    return '余量 ' + this.formatQuantity(med.stock) + ' ' + unit;
  }

  private stockWarning(med: Medication): string {
    if (med.stock < 0) {
      return '';
    }
    const amount: number = this.doseValueFromText(med.dose);
    if (med.stock <= 0) {
      return '已用完';
    }
    if (med.stock + 0.001 < amount) {
      return '不足一次';
    }
    if (med.stock <= amount * 1.5 + 0.001) {
      return '仅够下一次';
    }
    return '';
  }

  private stockAccent(med: Medication): string {
    if (med.stock > 0 && med.stock + 0.001 >= this.doseValueFromText(med.dose) &&
      med.stock <= this.doseValueFromText(med.dose) * 1.5 + 0.001) {
      return AppColors.WARN;
    }
    return AppColors.DANGER;
  }

  private stockAccentBg(med: Medication): string {
    if (med.stock > 0 && med.stock + 0.001 >= this.doseValueFromText(med.dose) &&
      med.stock <= this.doseValueFromText(med.dose) * 1.5 + 0.001) {
      return AppColors.WARN_BG;
    }
    return AppColors.DANGER_BG;
  }

  private needsRefill(med: Medication): boolean {
    return med.stock >= 0 && med.stock + 0.001 < this.doseValueFromText(med.dose);
  }

  private activeMedCount(): number {
    let count: number = 0;
    for (let i = 0; i < this.meds.length; i++) {
      if (!this.meds[i].paused) {
        count++;
      }
    }
    return count;
  }

  private lowStockCount(): number {
    let count: number = 0;
    for (let i = 0; i < this.meds.length; i++) {
      if (!this.meds[i].paused && this.needsRefill(this.meds[i])) {
        count++;
      }
    }
    return count;
  }

  private nextEntryKey(): string {
    const entries: DoseEntry[] = this.timelineEntries();
    for (let i = 0; i < entries.length; i++) {
      if (!entries[i].slot.taken) {
        return entries[i].key();
      }
    }
    return '';
  }

  private firstPendingEntry(): DoseEntry | null {
    const entries: DoseEntry[] = this.timelineEntries();
    for (let i = 0; i < entries.length; i++) {
      if (!entries[i].slot.taken) {
        return entries[i];
      }
    }
    return null;
  }

  private progressWidth(): string {
    const total: number = this.totalDoseCount();
    if (total === 0) {
      return '0%';
    }
    return Math.round(this.completedCount() * 100 / total).toString() + '%';
  }

  private modeLabel(mode: string): string {
    if (mode === 'online') {
      return '在线 AI · 已响应';
    }
    if (mode === 'fallback') {
      return '请求失败 · 本地兜底';
    }
    if (mode === 'online-ready') {
      return '在线 AI · 已配置';
    }
    return '本地规则 · 离线';
  }

  private modeColor(mode: string): string {
    return (mode === 'online' || mode === 'online-ready') ? AppColors.SUCCESS : AppColors.MUTED;
  }

  private toggleSlotTaken(medId: string, slotIndex: number): void {
    let changed: boolean = false;
    let changedName: string = '';
    let stockNotice: string = '';
    this.meds = this.meds.map((med: Medication): Medication => {
      if (med.id === medId && slotIndex >= 0 && slotIndex < med.slots.length) {
        changed = true;
        changedName = med.name;
        const becomingTaken: boolean = !med.slots[slotIndex].taken;
        const updated: Medication = med.cloneWithSlotTaken(slotIndex, becomingTaken);
        if (med.stock >= 0) {
          const amount: number = this.doseValueFromText(med.dose);
          if (becomingTaken) {
            if (med.stock + 0.001 < amount) {
              stockNotice = 'short';
            }
            updated.stock = this.roundQuantity(Math.max(0, med.stock - amount));
            if (updated.stock <= 0) {
              stockNotice = 'empty';
            }
          } else {
            updated.stock = this.roundQuantity(med.stock + amount);
          }
        }
        return updated;
      }
      return med;
    });
    if (!changed) {
      return;
    }
    const total: number = this.totalDoseCount();
    const allDone: boolean = total > 0 && this.completedCount() === total;
    if (allDone) {
      NotificationService.cancelPublished(62002);
    }
    this.persistState();
    if (stockNotice === 'empty') {
      this.showToast('已记录服用；余量已用完，记得补药');
    } else if (stockNotice === 'short') {
      this.showToast('已记录服用；原余量不足一次，请核对药盒');
    } else {
      this.showToast(allDone ? '今天的药都吃完啦，真不错' : '已更新：' + changedName);
    }
  }

  private async toggleMedPaused(medId: string): Promise<void> {
    let target: Medication | null = null;
    for (let i = 0; i < this.meds.length; i++) {
      if (this.meds[i].id === medId) {
        target = this.meds[i];
        break;
      }
    }
    if (target === null) {
      return;
    }
    if (!target.paused) {
      const clearedSlots: DoseSlot[] = [];
      for (let i = 0; i < target.slots.length; i++) {
        const slot: DoseSlot = target.slots[i];
        await NotificationService.cancel(slot.reminderId);
        clearedSlots.push(new DoseSlot(slot.time, slot.period, slot.taken, -1));
      }
      const pausedMed: Medication = target.cloneWithSlots(clearedSlots).cloneWithPaused(true);
      const targetId: string = target.id;
      this.meds = this.meds.map((item: Medication): Medication => item.id === targetId ? pausedMed : item);
      this.persistState();
      this.showToast('已暂停「' + target.name + '」的提醒，药单仍然保留');
      return;
    }
    const resumed: Medication = target.cloneWithPaused(false);
    const targetId: string = target.id;
    this.meds = this.meds.map((item: Medication): Medication => item.id === targetId ? resumed : item);
    this.persistState();
    await this.scheduleDailyForMed(resumed);
    this.showToast('已恢复「' + target.name + '」的每日提醒');
  }

  private openAddPage(): void {
    this.showSettings = false;
    this.showEdit = false;
    this.showAdd = true;
    this.addMessages = [
      new ChatItem('ai', '把药盒上的名字告诉我，或者直接问，比如：“这个999感冒药可不可以吃完面条以后吃啊”。我会先解答，再帮您把用法信息补齐。')
    ];
    this.addStep = 'input';
    this.askField = '';
    this.draft = null;
    this.userInput = '';
    this.whyOpen = false;
    this.agentBusy = false;
    this.agentActivity = '';
    this.agentMode = this.apiKey.trim().length > 0 ? 'online-ready' : 'offline';
    this.scrollChatToBottom();
  }

  private closeAddPage(): void {
    this.showAdd = false;
    this.agentBusy = false;
    this.agentActivity = '';
  }

  private scrollChatToBottom(): void {
    setTimeout(() => {
      this.chatScroller.scrollEdge(Edge.Bottom);
    }, 80);
  }

  private sendUserInput(): void {
    this.submitConversationText(this.userInput);
  }

  private isQuestionLike(text: string): boolean {
    const value: string = text.trim();
    if (value.includes('?') || value.includes('？')) {
      return true;
    }
    const markers: string[] = ['吗', '怎么', '如何', '什么', '为什么', '能否', '能不能', '可不可以', '是否',
      '多久', '几次', '多少', '注意', '副作用', '禁忌', '漏服', '忘记', '怎么办', '饭前', '饭后', '空腹',
      '同吃', '一起吃', '同服', '相互作用'];
    for (let i = 0; i < markers.length; i++) {
      if (value.includes(markers[i])) {
        return true;
      }
    }
    return false;
  }

  private isDirectFieldAnswer(text: string): boolean {
    return !this.isQuestionLike(text);
  }

  private shouldUseStructuredAgent(text: string): boolean {
    const compact: string = text.trim().replace(/\s+/g, '');
    if (/^(加|添加|新增|帮我记|记一下|我要吃)/.test(compact)) {
      return true;
    }
    const local: IntentResult = LocalParser.parse(text);
    if (local.intent === 'ask_combination' || local.intent === 'unknown_combination') {
      return true;
    }
    return !this.isQuestionLike(text);
  }

  private submitConversationText(value: string): void {
    const input: string = value.trim();
    if (input.length === 0) {
      this.showToast(this.addStep === 'askField' ? '先输入答案，或者直接问一个用药问题' : '输入药名，或直接问一个用药问题');
      return;
    }
    if (this.agentBusy) {
      return;
    }
    if (this.addStep === 'askField' && this.isDirectFieldAnswer(input)) {
      this.answerQuick(input);
      return;
    }
    if (this.shouldUseStructuredAgent(input)) {
      this.sendText(input);
      return;
    }
    this.askFreeQuestion(input);
  }

  private async askFreeQuestion(question: string): Promise<void> {
    this.addMessages = this.addMessages.concat([new ChatItem('user', question)]);
    this.userInput = '';
    this.agentBusy = true;
    this.agentActivity = '正在查阅用药信息…';
    this.scrollChatToBottom();
    try {
      const reply: AgentReply = await AgentService.askQuestion(question, this.meds, this.draft, this.apiKey);
      this.agentMode = reply.mode;
      this.addMessages = this.addMessages.concat([new ChatItem('ai', reply.message)]);
      if (reply.draft !== null && this.draft === null) {
        this.draft = reply.draft;
        this.guideName = reply.guideName;
        this.guideDose = reply.guideDose;
        this.guideFrequency = reply.guideFrequency;
        this.guideNote = reply.guideNote;
        this.riskDetail = reply.riskDetail;
        this.whyOpen = false;
        if (reply.type === 'askField' || reply.type === 'mismatch' || reply.type === 'confirm') {
          this.addStep = reply.type;
          this.askField = reply.field;
        }
      }
    } catch (error) {
      this.agentMode = 'fallback';
      this.addMessages = this.addMessages.concat([
        new ChatItem('ai', '这个问题刚才没有查成功。您可以换个问法，或先咨询医生、药师并核对药盒说明书。')
      ]);
    }
    this.agentBusy = false;
    this.agentActivity = '';
    this.scrollChatToBottom();
  }

  private async sendText(text: string): Promise<void> {
    const input: string = text.trim();
    if (input.length === 0) {
      this.showToast('先输入药名，或直接问一个用药问题');
      return;
    }
    if (this.agentBusy) {
      return;
    }
    this.addMessages = this.addMessages.concat([new ChatItem('user', input)]);
    this.userInput = '';
    this.addStep = 'thinking';
    this.askField = '';
    this.draft = null;
    this.whyOpen = false;
    this.agentBusy = true;
    this.agentActivity = '正在识别药名并核对…';
    this.scrollChatToBottom();
    try {
      const reply: AgentReply = await AgentService.process(input, this.meds, this.apiKey);
      this.applyReply(reply);
    } catch (error) {
      this.addMessages = this.addMessages.concat([
        new ChatItem('ai', '刚才没有处理成功。您可以再说一次，或者直接用本地规则重试。')
      ]);
      this.addStep = 'input';
      this.agentMode = 'fallback';
    }
    this.agentBusy = false;
    this.agentActivity = '';
    this.scrollChatToBottom();
  }

  private applyReply(reply: AgentReply): void {
    this.agentMode = reply.mode;
    this.draft = reply.draft;
    this.askField = reply.field;
    this.guideName = reply.guideName;
    this.guideDose = reply.guideDose;
    this.guideFrequency = reply.guideFrequency;
    this.guideNote = reply.guideNote;
    this.riskDetail = reply.riskDetail;
    this.whyOpen = false;
    this.addMessages = this.addMessages.concat([new ChatItem('ai', reply.message)]);
    if (reply.type === 'text') {
      this.addStep = 'input';
    } else {
      this.addStep = reply.type;
    }
    this.scrollChatToBottom();
  }

  private answerQuick(value: string): void {
    if (this.draft === null || this.agentBusy) {
      return;
    }
    if (value.trim().length === 0) {
      this.showToast('先说一句，或者点下面的选项');
      return;
    }
    const field: string = this.askField;
    let answer: string = value.trim();
    if (field === 'dose') {
      const normalizedDose: string = LocalParser.normalizeDose(answer);
      if (normalizedDose.length > 0) {
        answer = normalizedDose;
      }
    } else if (field === 'frequency') {
      const normalizedFrequency: string = LocalParser.normalizeFrequency(answer);
      if (normalizedFrequency.length > 0) {
        answer = normalizedFrequency;
      }
    }
    this.userInput = '';
    this.addMessages = this.addMessages.concat([new ChatItem('user', answer)]);
    this.agentBusy = true;
    this.agentActivity = '正在整理这一项…';
    this.addStep = 'thinking';
    this.askField = '';
    const reply: AgentReply = AgentService.answerField(this.draft, field, answer, this.meds, this.agentMode);
    this.applyReply(reply);
    this.agentBusy = false;
    this.agentActivity = '';
    this.scrollChatToBottom();
  }

  private useGuide(): void {
    if (this.draft === null) {
      return;
    }
    this.addMessages = this.addMessages.concat([new ChatItem('user', '按说明书来')]);
    const reply: AgentReply = AgentService.chooseGuide(this.draft, this.meds, this.agentMode);
    this.applyReply(reply);
  }

  private useDoctor(): void {
    this.addMessages = this.addMessages.concat([new ChatItem('user', '医生特别交代过')]);
    this.addMessages = this.addMessages.concat([
      new ChatItem('ai', '这个用法和说明书常规不同，需要您再对照处方或药盒确认一次。确认后才会记进提醒。')
    ]);
    this.addStep = 'double';
    this.scrollChatToBottom();
  }

  private confirmDoctorUse(): void {
    if (this.draft === null) {
      return;
    }
    this.addMessages = this.addMessages.concat([new ChatItem('user', '我对照过了，就按医生说的记')]);
    const reply: AgentReply = AgentService.confirmDoctor(this.draft, this.meds, this.agentMode);
    this.applyReply(reply);
  }

  private askDoctorInstead(): void {
    if (this.draft === null) {
      return;
    }
    const question: string = this.draft.name + '：医生说过的用法和内置说明书不一致，需要问清楚。';
    this.questions = this.questions.concat([question]);
    this.addMessages = this.addMessages.concat([new ChatItem('user', '还是先问医生或药师')]);
    this.addMessages = this.addMessages.concat([
      new ChatItem('ai', '好的，先不加进提醒。这个疑问我帮您记在首页的「要问医生的事」里了。')
    ]);
    this.addStep = 'done';
    this.persistState();
    this.scrollChatToBottom();
  }

  private confirmAdd(): void {
    if (this.draft === null) {
      return;
    }
    const medication: Medication = this.draft.toMedication();
    if (medication.aiReference) {
      medication.source = 'AI参考·已对照药盒';
    }
    this.meds = this.meds.filter((item: Medication): boolean => item.id !== medication.id).concat([medication]);
    this.addMessages = this.addMessages.concat([new ChatItem('user', '对的，加入')]);
    const timesDescription: string = this.medScheduleText(medication);
    this.addMessages = this.addMessages.concat([
      new ChatItem('ai', medication.custom ?
        '加好了，已标注为医生特别交代，之后会按这个用法提醒您。' :
        (medication.aiReference ?
          '加好了。该药不在内置演示库，已按 AI 参考整理并由您对照药盒确认，会按「' + timesDescription + '」提醒您。' :
          '加好了，已和说明书核对，会按「' + timesDescription + '」提醒您。到点直接在提醒里点“知道了”就行。'))
    ]);
    this.addStep = 'done';
    this.persistState();
    this.scheduleDailyForMed(medication);
    this.scrollChatToBottom();
  }

  private async scheduleDailyForMed(med: Medication): Promise<void> {
    if (med.paused) {
      return;
    }
    const nextSlots: DoseSlot[] = [];
    let reminderChanged: boolean = false;
    for (let i = 0; i < med.slots.length; i++) {
      const slot: DoseSlot = med.slots[i];
      let reminderId: number = slot.reminderId;
      if (reminderId <= 0) {
        try {
          const scheduled: number = await NotificationService.scheduleDailyReminder(med, slot);
          if (scheduled > 0) {
            reminderId = scheduled;
            reminderChanged = true;
          }
        } catch (error) {
          // 用户尚未开启通知时静默失败；点击“试铃”时会再次申请并给出应用内兜底。
        }
      }
      nextSlots.push(new DoseSlot(slot.time, slot.period, slot.taken, reminderId));
    }
    if (!reminderChanged) {
      return;
    }
    this.meds = this.meds.map((item: Medication): Medication =>
      item.id === med.id ? item.cloneWithSlots(nextSlots) : item);
    this.persistState();
  }

  private async syncActiveReminders(): Promise<void> {
    const activeIds: string[] = [];
    for (let i = 0; i < this.meds.length; i++) {
      if (!this.meds[i].paused) {
        activeIds.push(this.meds[i].id);
      }
    }
    for (let i = 0; i < activeIds.length; i++) {
      let target: Medication | null = null;
      for (let j = 0; j < this.meds.length; j++) {
        if (this.meds[j].id === activeIds[i]) {
          target = this.meds[j];
          break;
        }
      }
      if (target !== null) {
        await this.scheduleDailyForMed(target);
      }
    }
  }

  private cancelAdd(): void {
    this.addMessages = this.addMessages.concat([new ChatItem('user', '先不加')]);
    this.addMessages = this.addMessages.concat([
      new ChatItem('ai', '好的，先不加。等您确认好了再叫我。')
    ]);
    this.addStep = 'done';
    this.scrollChatToBottom();
  }

  private ackAlready(): void {
    this.addMessages = this.addMessages.concat([new ChatItem('user', '知道了')]);
    this.addMessages = this.addMessages.concat([
      new ChatItem('ai', '好的，不用重复加。想改用法，可以到「药单」里查看。')
    ]);
    this.addStep = 'done';
    this.scrollChatToBottom();
  }

  private riskDecline(): void {
    this.questions = this.questions.concat(['感冒灵和泰诺能不能一起吃？']);
    this.addMessages = this.addMessages.concat([new ChatItem('user', '先不吃，问问医生')]);
    this.addMessages = this.addMessages.concat([
      new ChatItem('ai', '好的，先别一起吃。这个疑问我帮您记在首页的「要问医生的事」里了。')
    ]);
    this.addStep = 'done';
    this.persistState();
    this.scrollChatToBottom();
  }

  private toggleWhy(): void {
    this.whyOpen = !this.whyOpen;
  }

  private goHomeFromAdd(): void {
    this.showAdd = false;
    this.activeTab = 0;
  }

  private startComboQuestion(): void {
    this.openAddPage();
    this.sendText('感冒灵和泰诺一起吃，好得快吗？');
  }

  private openSettings(): void {
    this.apiKeyInput = this.apiKey;
    this.showClearConfirm = false;
    this.showAdd = false;
    this.showEdit = false;
    this.showSettings = true;
  }

  private saveApiKey(): void {
    this.apiKey = this.apiKeyInput.trim();
    this.agentMode = this.apiKey.length > 0 ? 'online-ready' : 'offline';
    this.persistState();
    this.showToast(this.apiKey.length > 0 ? 'Key 已保存在本机，联调时才会发起请求' : '已切换到本地规则模式');
  }

  private clearApiKey(): void {
    this.apiKey = '';
    this.apiKeyInput = '';
    this.agentMode = 'offline';
    this.persistState();
    this.showToast('已清除 API Key');
  }

  private async clearDemoData(): Promise<void> {
    const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    for (let i = 0; i < this.meds.length; i++) {
      for (let j = 0; j < this.meds[i].slots.length; j++) {
        await NotificationService.cancel(this.meds[i].slots[j].reminderId);
      }
    }
    await NotificationService.cancel(this.demoReminderId);
    await NotificationService.cancelPublished(this.demoReminderId);
    await NotificationService.cancelPublished(62002);
    this.demoReminderId = -1;
    this.meds = this.defaultMeds();
    this.questions = [];
    this.showClearConfirm = false;
    await StorageService.clear(context);
    this.persistState();
    await this.syncActiveReminders();
    this.showToast('已恢复演示数据，并按当前通知权限重新整理提醒');
  }

  private defaultMeds(): Medication[] {
    const amlodipine: Medication = new Medication('amlodipine', '苯磺酸氨氯地平片', '降压药', '1 片', '每天 1 次',
      '饭后', '说明书核对', false, [new DoseSlot('08:00', '早上', true, -1)]);
    amlodipine.stock = 14;
    amlodipine.tags = ['降压药', '长期用药'];
    const aspirin: Medication = new Medication('aspirin', '阿司匹林肠溶片', '抗血小板', '1 片', '每天 1 次',
      '餐前', '说明书核对', false, [new DoseSlot('21:00', '睡前', false, -1)]);
    aspirin.stock = 7;
    aspirin.tags = ['抗血小板', '长期用药'];
    return [amlodipine, aspirin];
  }

  private async triggerDemoReminder(): Promise<void> {
    const entry: DoseEntry | null = this.firstPendingEntry();
    if (entry === null) {
      this.showToast('今天的药都吃完啦，没有待提醒的');
      return;
    }
    const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    const enabled: boolean = await NotificationService.ensurePermission(context);
    if (!enabled) {
      this.showInAppReminder(entry);
      this.showToast('系统通知未开启，已用应用内提醒演示');
      return;
    }
    await this.syncActiveReminders();
    try {
      this.demoReminderId = await NotificationService.scheduleDemoReminder(entry.med, entry.slot, 5);
      this.showToast('5 秒后会弹出系统提醒');
    } catch (error) {
      hilog.error(0x0000, 'BieCuoCuo', 'publishReminder failed: %{public}s', JSON.stringify(error));
      this.showToast('5 秒后会弹出系统通知');
      setTimeout(() => {
        NotificationService.publishNow(entry.med, entry.slot, 62002).then((id: number) => {
          this.demoReminderId = id;
        }).catch((publishError: Object) => {
          hilog.error(0x0000, 'BieCuoCuo', 'publish notification failed: %{public}s', JSON.stringify(publishError));
          this.showInAppReminder(entry);
        });
      }, 5000);
    }
  }

  private showInAppReminder(entry: DoseEntry): void {
    this.reminderMedId = entry.med.id;
    this.reminderSlotIndex = entry.slotIndex;
    this.reminderTitle = '该吃' + entry.slot.period + '的药了';
    this.reminderBody = entry.med.name + ' · ' + entry.med.dose + ' · ' + entry.med.timing;
    this.inAppReminderVisible = true;
  }

  private clearSnoozeTimer(): void {
    if (this.snoozeTimer >= 0) {
      clearTimeout(this.snoozeTimer);
      this.snoozeTimer = -1;
    }
  }

  private requestSoftKeyboard(): void {
    setTimeout(() => {
      try {
        inputMethod.getController().showTextInput(inputMethod.RequestKeyboardReason.TOUCH).catch((error: Object) => {
          hilog.warn(0x0000, 'YaoJianKang', 'showTextInput unavailable: %{public}s', JSON.stringify(error));
        });
      } catch (error) {
        hilog.warn(0x0000, 'YaoJianKang', 'showTextInput failed: %{public}s', JSON.stringify(error));
      }
    }, 80);
  }

  private markReminderTaken(): void {
    this.clearSnoozeTimer();
    this.toggleSlotTaken(this.reminderMedId, this.reminderSlotIndex);
    this.inAppReminderVisible = false;
  }

  private dismissInAppReminder(): void {
    const medId: string = this.reminderMedId;
    const slotIndex: number = this.reminderSlotIndex;
    this.inAppReminderVisible = false;
    this.clearSnoozeTimer();
    this.showToast('已为您延后，10 分钟后再提醒');
    this.snoozeTimer = setTimeout(() => {
      this.snoozeTimer = -1;
      for (let i = 0; i < this.meds.length; i++) {
        const med: Medication = this.meds[i];
        if (med.id === medId && !med.paused && slotIndex >= 0 && slotIndex < med.slots.length &&
          !med.slots[slotIndex].taken) {
          this.showInAppReminder(new DoseEntry(med, med.slots[slotIndex], slotIndex));
          break;
        }
      }
    }, 600000);
  }

  private draftDose(): string {
    return this.draft === null ? '' : this.draft.dose;
  }

  private userReportedUsage(): string {
    const dose: string = this.draftDose();
    const frequency: string = this.draftFrequency();
    if (dose.length > 0 && frequency.length > 0) {
      return dose + ' · ' + frequency;
    }
    if (dose.length > 0) {
      return dose;
    }
    if (frequency.length > 0) {
      return frequency;
    }
    return '还没说完整';
  }

  private draftFrequency(): string {
    return this.draft === null ? '' : this.draft.frequency;
  }

  private draftTiming(): string {
    return this.draft === null ? '' : this.draft.timing;
  }

  private draftPeriodsText(): string {
    if (this.draft === null || this.draft.periods.length === 0) {
      return '';
    }
    return this.draft.periods.map((period: string): string => {
      return period + ' ' + timeForPeriod(period);
    }).join('、');
  }

  private doseOptionsForDraft(): string[] {
    if (this.draft !== null && this.draft.allowedDoses.length > 0) {
      return this.draft.allowedDoses;
    }
    return ['半片', '1 片', '2 片', '1 袋', '1 粒', '1 支'];
  }

  private frequencyOptionsForDraft(): string[] {
    if (this.draft !== null && this.draft.allowedFrequencies.length > 0) {
      return this.draft.allowedFrequencies;
    }
    return ['每天 1 次', '每天 2 次', '每天 3 次', '每天 4 次'];
  }

  private scheduleOptionsForDraft(): string[] {
    return this.scheduleOptionsFor(this.draftFrequency());
  }

  private scheduleOptionsFor(frequency: string): string[] {
    const count: number = LocalParser.frequencyCount(frequency);
    if (count <= 1) {
      return ['早上', '中午', '下午', '晚上', '睡前'];
    }
    if (count === 2) {
      return ['早上、晚上', '早上、中午', '中午、晚上', '早上、睡前'];
    }
    if (count === 3) {
      return ['早上、中午、晚上', '早上、中午、睡前', '中午、晚上、睡前'];
    }
    if (count === 4) {
      return ['早上、中午、晚上、睡前', '早上、中午、下午、晚上', '早上、下午、晚上、睡前'];
    }
    return ['早上、中午、下午、晚上、睡前'];
  }

  private medScheduleText(med: Medication): string {
    if (med.slots.length === 0) {
      return '按医嘱';
    }
    return med.slots.map((slot: DoseSlot): string => {
      return slot.period + ' ' + slot.time;
    }).join('、');
  }

  private medSourceTag(med: Medication): string {
    if (med.custom) {
      return '医生特别交代 · 已确认';
    }
    if (med.aiReference) {
      return 'AI参考 · 已对照药盒';
    }
    return '已核对说明书';
  }

  private draftAiReference(): boolean {
    return this.draft !== null && this.draft.aiReference;
  }

  private composerHint(): string {
    if (this.addStep === 'input') {
      return '输入药名，或直接问用药问题';
    }
    if (this.addStep === 'askField') {
      return '输入答案，或直接问用药问题';
    }
    if (this.addStep === 'thinking') {
      return '正在处理，请稍候…';
    }
    return '还有疑问？继续输入或添加新药';
  }

  private composerEnabled(): boolean {
    return !this.agentBusy;
  }

  private filteredMeds(): Medication[] {
    const query: string = this.medSearch.trim();
    let result: Medication[] = this.sortedMeds();
    if (this.medFilter === '用药中') {
      result = result.filter((med: Medication): boolean => !med.paused);
    } else if (this.medFilter === '待补药') {
      result = result.filter((med: Medication): boolean => !med.paused && this.needsRefill(med));
    } else if (this.medFilter === '已暂停') {
      result = result.filter((med: Medication): boolean => med.paused);
    } else if (this.medFilter !== '全部') {
      result = result.filter((med: Medication): boolean => med.tags.includes(this.medFilter));
    }
    if (query.length === 0) {
      return result;
    }
    return result.filter((med: Medication): boolean => {
      return PinyinSearch.matches(med.name, query) || PinyinSearch.matches(med.shortName, query);
    });
  }

  private filterOptions(): string[] {
    const options: string[] = ['全部', '用药中', '待补药', '已暂停'];
    const ordered: Medication[] = this.sortedMeds();
    for (let i = 0; i < ordered.length; i++) {
      const tags: string[] = ordered[i].tags;
      for (let j = 0; j < tags.length; j++) {
        if (tags[j].length > 0 && !options.includes(tags[j])) {
          options.push(tags[j]);
        }
      }
    }
    return options;
  }

  private normalizedTags(input: string): string[] {
    const parts: string[] = input.split(/[,，、;；\s]+/);
    const tags: string[] = [];
    for (let i = 0; i < parts.length; i++) {
      const tag: string = parts[i].trim();
      if (tag.length > 0 && !tags.includes(tag) && tags.length < 6) {
        tags.push(tag.slice(0, 12));
      }
    }
    return tags;
  }

  private existingTagOptions(): string[] {
    const tags: string[] = [];
    for (let i = 0; i < this.meds.length; i++) {
      for (let j = 0; j < this.meds[i].tags.length; j++) {
        const tag: string = this.meds[i].tags[j];
        if (tag.length > 0 && !tags.includes(tag)) {
          tags.push(tag);
        }
      }
    }
    return tags;
  }

  private editTagSelected(tag: string): boolean {
    return this.normalizedTags(this.editTagsInput).includes(tag);
  }

  private toggleEditTag(tag: string): void {
    const tags: string[] = this.normalizedTags(this.editTagsInput);
    if (tags.includes(tag)) {
      this.editTagsInput = tags.filter((item: string): boolean => item !== tag).join('、');
    } else if (tags.length < 6) {
      tags.push(tag);
      this.editTagsInput = tags.join('、');
    } else {
      this.showToast('最多添加 6 个标签');
    }
  }

  private parseStockInput(): number | null {
    const input: string = this.editStockInput.trim();
    if (input.length === 0) {
      return -1;
    }
    if (!/^\d+(?:\.\d{1,2})?$/.test(input)) {
      return null;
    }
    const value: number = parseFloat(input);
    if (isNaN(value) || value < 0 || value > 99999) {
      return null;
    }
    return this.roundQuantity(value);
  }

  private medInitials(med: Medication): string {
    return PinyinSearch.toInitials(med.name);
  }

  private editMed(): Medication | null {
    for (let i = 0; i < this.meds.length; i++) {
      if (this.meds[i].id === this.editMedId) {
        return this.meds[i];
      }
    }
    return null;
  }

  private openEditMed(med: Medication): void {
    this.showAdd = false;
    this.showSettings = false;
    this.editMedId = med.id;
    this.editDoseIndex = this.doseIndexOf(med.dose);
    this.editDoseUnit = this.doseUnitFromText(med.dose);
    const frequencyCount: number = this.frequencyCountFromText(med.frequency);
    this.editFrequencyIndex = frequencyCount - 1;
    this.editFrequency = '每天 ' + frequencyCount.toString() + ' 次';
    this.editPeriods = med.slots.map((slot: DoseSlot): string => slot.period);
    if (this.editPeriods.length === 0) {
      const options: string[] = this.scheduleOptionsFor(this.editFrequency);
      this.editPeriods = LocalParser.parsePeriods(options[0]);
    }
    this.editTiming = med.timing.length > 0 ? med.timing : '未特别交代';
    this.editStockInput = med.stock < 0 ? '' : this.formatQuantity(med.stock);
    this.editTagsInput = med.tags.join('、');
    this.showEdit = true;
  }

  private closeEdit(): void {
    this.showEdit = false;
  }

  private doseNumberOptions(): string[] {
    const options: string[] = [];
    for (let i = 1; i <= 40; i++) {
      const value: number = i / 2;
      options.push(i % 2 === 0 ? value.toString() : value.toFixed(1));
    }
    return options;
  }

  private doseValueFromText(dose: string): number {
    const text: string = dose.trim();
    if (text.startsWith('半')) {
      return 0.5;
    }
    const match: RegExpMatchArray | null = text.match(/^([0-9]+(?:\.[0-9]+)?)/);
    if (match === null) {
      return 1;
    }
    const value: number = parseFloat(match[1]);
    return isNaN(value) ? 1 : value;
  }

  private doseIndexOf(dose: string): number {
    const options: string[] = this.doseNumberOptions();
    let index: number = Math.round(this.doseValueFromText(dose) * 2) - 1;
    if (index < 0) {
      index = 0;
    }
    if (index >= options.length) {
      index = options.length - 1;
    }
    return index;
  }

  private doseUnitFromText(dose: string): string {
    const text: string = dose.trim();
    if (text.length === 0) {
      return '片';
    }
    const unit: string = text.startsWith('半') ?
      text.replace(/^半\s*/, '') : text.replace(/^(?:[0-9]+(?:\.[0-9]+)?)\s*/, '');
    return unit.trim().length > 0 ? unit.trim() : '片';
  }

  private editDoseAmount(): string {
    const options: string[] = this.doseNumberOptions();
    if (this.editDoseIndex < 0 || this.editDoseIndex >= options.length) {
      return options[1];
    }
    return options[this.editDoseIndex];
  }

  private editDoseText(): string {
    const unit: string = this.editDoseUnit.trim();
    return unit.length > 0 ? this.editDoseAmount() + ' ' + unit : this.editDoseAmount() + '（请填单位）';
  }

  private frequencyCountFromText(frequency: string): number {
    const count: number = LocalParser.frequencyCount(frequency);
    if (count < 1) {
      return 1;
    }
    return count > 5 ? 5 : count;
  }

  private editScheduleOptions(): string[] {
    return this.scheduleOptionsFor(this.editFrequency);
  }

  private editScheduleText(): string {
    if (this.editPeriods.length === 0) {
      return '未选择';
    }
    return this.editPeriods.map((period: string): string => {
      return period + ' ' + timeForPeriod(period);
    }).join('、');
  }

  private editMedName(): string {
    const med: Medication | null = this.editMed();
    return med === null ? '' : med.name;
  }

  private editMedSubtitle(): string {
    const med: Medication | null = this.editMed();
    if (med === null) {
      return '';
    }
    return '当前：每次 ' + med.dose + ' · ' + med.timing + ' · ' + this.medScheduleText(med);
  }

  private isEditPeriodsMatch(value: string): boolean {
    return this.editPeriods.join('、') === LocalParser.parsePeriods(value).join('、');
  }

  private selectEditFrequency(frequency: string): void {
    this.editFrequencyIndex = this.frequencyCountFromText(frequency) - 1;
    if (this.editFrequency === frequency) {
      return;
    }
    this.editFrequency = frequency;
    const options: string[] = this.scheduleOptionsFor(frequency);
    if (options.length > 0) {
      this.editPeriods = LocalParser.parsePeriods(options[0]);
    }
  }

  private selectEditPeriod(value: string): void {
    this.editPeriods = LocalParser.parsePeriods(value);
  }

  private async saveEdit(): Promise<void> {
    const med: Medication | null = this.editMed();
    if (med === null) {
      return;
    }
    const doseUnit: string = this.editDoseUnit.trim();
    if (doseUnit.length === 0) {
      this.showToast('请填写单位，比如片、袋、粒、支或毫升');
      return;
    }
    if (this.editPeriods.length === 0 || this.editFrequency.length === 0) {
      this.showToast('请把次数和时间选完整');
      return;
    }
    const stockValue: number | null = this.parseStockInput();
    if (stockValue === null) {
      this.showToast('余量请填写 0 或正数，最多保留两位小数；留空表示暂不统计');
      return;
    }
    const doseText: string = this.editDoseAmount() + ' ' + doseUnit;
    for (let i = 0; i < med.slots.length; i++) {
      await NotificationService.cancel(med.slots[i].reminderId);
    }
    const newSlots: DoseSlot[] = [];
    for (let i = 0; i < this.editPeriods.length; i++) {
      const period: string = this.editPeriods[i];
      let wasTaken: boolean = false;
      for (let j = 0; j < med.slots.length; j++) {
        if (med.slots[j].period === period) {
          wasTaken = med.slots[j].taken;
          break;
        }
      }
      newSlots.push(new DoseSlot(timeForPeriod(period), period, wasTaken, -1));
    }
    const updated: Medication = new Medication(med.id, med.name, med.shortName, doseText,
      this.editFrequency, this.editTiming, med.source, med.custom, newSlots);
    updated.allowedDoses = med.allowedDoses.slice();
    updated.allowedFrequencies = med.allowedFrequencies.slice();
    updated.usualDose = med.usualDose;
    updated.usualFrequency = med.usualFrequency;
    updated.timingNote = med.timingNote;
    updated.aiReference = med.aiReference;
    updated.stock = stockValue;
    updated.paused = med.paused;
    updated.tags = this.normalizedTags(this.editTagsInput);
    this.meds = this.meds.map((item: Medication): Medication => item.id === med.id ? updated : item);
    this.persistState();
    if (!updated.paused) {
      this.scheduleDailyForMed(updated);
    }
    this.showEdit = false;
    this.showToast('已保存修改，提醒时间、余量和标签已更新');
  }

  private askDeleteMed(med: Medication): void {
    this.deleteMedId = med.id;
    this.deleteSlotIndex = -1;
    this.deleteTitle = '删除「' + med.name + '」？';
    this.deleteBody = '删除后，这种药的所有服药时间点和提醒都会被取消。';
    this.confirmDeleteVisible = true;
  }

  private askDeleteSlot(entry: DoseEntry): void {
    this.deleteMedId = entry.med.id;
    if (entry.med.slots.length <= 1) {
      this.deleteSlotIndex = -1;
      this.deleteTitle = '删除「' + entry.med.name + '」？';
      this.deleteBody = '这是它最后一个服药时间点，删除后整种药及其提醒都会被取消。';
    } else {
      this.deleteSlotIndex = entry.slotIndex;
      this.deleteTitle = '删除「' + entry.med.name + ' · ' + entry.slot.period + ' ' + entry.slot.time + '」？';
      this.deleteBody = '只会删除这个时间点，其他时间点继续保留，对应提醒会被取消。';
    }
    this.confirmDeleteVisible = true;
  }

  private closeDeleteConfirm(): void {
    this.confirmDeleteVisible = false;
  }

  private async confirmDelete(): Promise<void> {
    this.confirmDeleteVisible = false;
    let target: Medication | null = null;
    for (let i = 0; i < this.meds.length; i++) {
      if (this.meds[i].id === this.deleteMedId) {
        target = this.meds[i];
        break;
      }
    }
    if (target === null) {
      return;
    }
    if (this.deleteSlotIndex >= 0 && target.slots.length > 1) {
      const slot: DoseSlot = target.slots[this.deleteSlotIndex];
      await NotificationService.cancel(slot.reminderId);
      const remaining: DoseSlot[] = target.slots.filter((item: DoseSlot, i: number): boolean => {
        return i !== this.deleteSlotIndex;
      });
      const updated: Medication = target.cloneWithSlots(remaining);
      const targetId: string = target.id;
      this.meds = this.meds.map((item: Medication): Medication => item.id === targetId ? updated : item);
      this.persistState();
      if (this.showEdit && this.editMedId === target.id) {
        this.showEdit = false;
      }
      this.showToast('已删除该时间点，相关提醒已取消');
      return;
    }
    for (let i = 0; i < target.slots.length; i++) {
      await NotificationService.cancel(target.slots[i].reminderId);
    }
    this.meds = this.meds.filter((item: Medication): boolean => item.id !== this.deleteMedId);
    this.persistState();
    if (this.showEdit && this.editMedId === this.deleteMedId) {
      this.showEdit = false;
    }
    this.showToast('已删除「' + target.name + '」，相关提醒已取消');
  }

  private draftName(): string {
    return this.draft === null ? '' : this.draft.name;
  }

  private draftSource(): string {
    return this.draft === null ? '' : this.draft.source;
  }

  @Builder
  AmbientBackdrop() {
    Stack() {
      Column()
        .width(300)
        .height(300)
        .borderRadius(150)
        .backgroundColor(AppColors.ORB_PEACH)
        .blur(78)
        .position({ x: -110, y: -70 })
      Column()
        .width(250)
        .height(250)
        .borderRadius(125)
        .backgroundColor(AppColors.ORB_ROSE)
        .blur(86)
        .position({ x: 225, y: 95 })
      Column()
        .width(280)
        .height(280)
        .borderRadius(140)
        .backgroundColor(AppColors.ORB_GOLD)
        .blur(92)
        .position({ x: -95, y: 390 })
      Column()
        .width(310)
        .height(310)
        .borderRadius(155)
        .backgroundColor(AppColors.ORB_MINT)
        .blur(96)
        .position({ x: 175, y: 560 })
    }
    .width('100%')
    .height('100%')
    .clip(true)
    .hitTestBehavior(HitTestMode.None)
  }

  @Builder
  MainLayout() {
    Column() {
      this.BrandHeader()
      if (this.activeTab === 0) {
        this.HomePage()
      } else {
        this.MedsPage()
      }
      this.BottomNav()
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  BrandHeader() {
    Row({ space: 11 }) {
      Text('药')
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor(AppColors.ON_PRIMARY)
        .width(42)
        .height(42)
        .textAlign(TextAlign.Center)
        .backgroundColor(Color.Transparent)
        .linearGradient({ angle: 135, colors: [['#C65D45', 0], ['#8F392A', 1]] })
        .borderRadius(15)
        .shadow({ radius: 14, color: '#38A54530', offsetX: 0, offsetY: 7 })
      Column({ space: 1 }) {
        Text('药渐康')
          .fontSize(21)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT)
        Text('每一步，都帮您核对')
          .fontSize(11)
          .fontColor(AppColors.MUTED)
          .letterSpacing(0.4)
      }
      .alignItems(HorizontalAlign.Start)
      Blank()
      Button('设置')
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor(AppColors.MUTED)
        .height(40)
        .padding({ left: 14, right: 14 })
        .borderRadius(AppGlass.CONTROL_RADIUS)
        .backgroundColor(AppGlass.TINT)
        .linearGradient(AppGlass.dropNeutral())
        .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
        .onClick(() => {
          this.openSettings();
        })
      Button('试铃')
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor(AppColors.PRIMARY)
        .height(40)
        .padding({ left: 14, right: 14 })
        .borderRadius(AppGlass.CONTROL_RADIUS)
        .backgroundColor(AppGlass.TINT_PRIMARY)
        .linearGradient(AppGlass.dropPrimary())
        .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
        .onClick(() => {
          this.triggerDemoReminder();
        })
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 12, bottom: 8 })
  }

  @Builder
  HomePage() {
    Scroll() {
      Column({ space: 18 }) {
        Column({ space: 3 }) {
          Text(this.todayText)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppColors.PRIMARY)
            .letterSpacing(0.8)
          Text('今天要吃的药')
            .fontSize(31)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppColors.TEXT)
          Text('慢一点也没关系，按自己的节奏来。')
            .fontSize(13)
            .fontColor(AppColors.MUTED)
            .margin({ top: 2 })
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')

        Row({ space: 16 }) {
          Stack({ alignContent: Alignment.Center }) {
            Progress({
              value: this.completedCount(),
              total: this.totalDoseCount() === 0 ? 1 : this.totalDoseCount(),
              type: ProgressType.Ring
            })
              .width(76)
              .height(76)
              .color(AppColors.PRIMARY)
              .backgroundColor(AppColors.PRIMARY_SOFT)
              .style({ strokeWidth: 7 })
            Column({ space: 0 }) {
              Text(this.completedCount().toString())
                .fontSize(25)
                .fontWeight(FontWeight.Bold)
                .fontColor(AppColors.TEXT)
              Text('共 ' + this.totalDoseCount().toString() + ' 次')
                .fontSize(10)
                .fontColor(AppColors.MUTED)
            }
          }
          .width(78)
          .height(78)
          Column({ space: 5 }) {
            Text(this.homeStatusText())
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor(AppColors.TEXT)
              .lineHeight(23)
              .width('100%')
            Text(this.remainingDoseCount() === 0 && this.totalDoseCount() > 0 ?
              '今日打卡已完成' : '到点提醒 · 可随时记录服用情况')
              .fontSize(12)
              .fontColor(AppColors.MUTED)
              .width('100%')
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .padding(18)
        .backgroundColor(AppGlass.CARD_CLEAR)
        .linearGradient(AppGlass.dropCard())
        .border({ width: AppGlass.BORDER_WIDTH, color: AppGlass.EDGE_STRONG })
        .borderRadius(AppGlass.CARD_RADIUS)
        .shadow({ radius: 24, color: AppColors.SHADOW, offsetX: 0, offsetY: 10 })

        Row() {
          Text('今日安排')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppColors.TEXT)
          Blank()
          Text(this.timelineEntries().length.toString() + ' 个时间点')
            .fontSize(12)
            .fontColor(AppColors.MUTED)
        }
        .width('100%')
        .padding({ left: 2, right: 2 })

        if (this.timelineEntries().length === 0) {
          Column({ space: 10 }) {
            Text('✓')
              .fontSize(22)
              .fontWeight(FontWeight.Bold)
              .fontColor(AppColors.SUCCESS)
              .width(48)
              .height(48)
              .textAlign(TextAlign.Center)
              .backgroundColor(AppColors.SUCCESS_BG)
              .borderRadius(24)
            Text(this.homeStatusText())
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(AppColors.TEXT)
              .textAlign(TextAlign.Center)
              .lineHeight(22)
            Text('可以到药单查看全部药物，或添加新的用药。')
              .fontSize(12)
              .fontColor(AppColors.MUTED)
              .textAlign(TextAlign.Center)
          }
          .width('100%')
          .padding({ top: 22, bottom: 22, left: 16, right: 16 })
          .backgroundColor(AppGlass.CARD_CLEAR_SOFT)
          .linearGradient(AppGlass.dropCardSoft())
          .border({ width: AppGlass.BORDER_WIDTH, color: AppGlass.EDGE_STRONG })
          .borderRadius(AppGlass.CARD_RADIUS)
          .shadow({ radius: AppGlass.SHADOW_RADIUS, color: AppGlass.SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.SHADOW_Y })
        } else {
          Column({ space: 12 }) {
            ForEach(this.timelineEntries(), (entry: DoseEntry) => {
              this.DoseRow(entry)
            }, (entry: DoseEntry) => entry.key())
          }
          .width('100%')
        }

        Column({ space: 10 }) {
          Button('＋  添加药物')
            .width('100%')
            .height(56)
            .fontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppColors.PRIMARY_DARK)
            .borderRadius(AppGlass.CONTROL_RADIUS)
            .backgroundColor(AppGlass.TINT_PRIMARY)
            .linearGradient(AppGlass.dropPrimary())
            .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
            .onClick(() => {
              this.openAddPage();
            })
          Button('核对：这几种药能一起吃吗？')
            .width('100%')
            .height(49)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppColors.PRIMARY)
            .borderRadius(AppGlass.CONTROL_RADIUS)
            .backgroundColor(AppGlass.TINT)
            .linearGradient(AppGlass.dropNeutral())
            .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
            .onClick(() => {
              this.startComboQuestion();
            })
        }
        .width('100%')
        .margin({ top: 2 })

        if (this.questions.length > 0) {
          Column({ space: 9 }) {
            Row({ space: 8 }) {
              Text('?')
                .fontSize(14)
                .fontWeight(FontWeight.Bold)
                .fontColor(AppColors.WARN)
                .width(28)
                .height(28)
                .textAlign(TextAlign.Center)
                .backgroundColor(AppGlass.CARD_CLEAR)
                .linearGradient(AppGlass.dropCard())
                .borderRadius(14)
              Text('要问医生或药师的事')
                .fontSize(14)
                .fontWeight(FontWeight.Bold)
                .fontColor(AppColors.WARN)
            }
            .width('100%')
            ForEach(this.questions, (question: string) => {
              Text('• ' + question)
                .fontSize(13)
                .fontColor(AppColors.TEXT)
                .lineHeight(20)
                .width('100%')
            }, (question: string) => question)
          }
          .width('100%')
          .padding(15)
          .alignItems(HorizontalAlign.Start)
          .backgroundColor(AppGlass.WARN_WASH)
          .linearGradient(AppGlass.dropWarn())
          .borderRadius(24)
          .shadow({ radius: 18, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: 8 })
        }

        Text(AppText.DISCLAIMER)
          .fontSize(11)
          .fontColor(AppColors.MUTED)
          .textAlign(TextAlign.Center)
          .lineHeight(18)
          .width('100%')
          .padding({ left: 10, right: 10 })
          .margin({ top: 2 })
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 8, bottom: 20 })
      .alignItems(HorizontalAlign.Start)
    }
    .layoutWeight(1)
    .width('100%')
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }

  @Builder
  DoseRow(entry: DoseEntry) {
    Row({ space: 12 }) {
      Column({ space: 3 }) {
        Text(entry.slot.time)
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(entry.slot.taken ? AppColors.MUTED : AppColors.TEXT)
        Text(entry.slot.period)
          .fontSize(11)
          .fontColor(AppColors.MUTED)
      }
      .width(56)
      .alignItems(HorizontalAlign.Start)

      Column({ space: 5 }) {
        Text(entry.med.name)
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor(entry.slot.taken ? AppColors.MUTED : AppColors.TEXT)
          .lineHeight(23)
          .width('100%')
        Text(entry.med.dose + ' · ' + entry.med.timing)
          .fontSize(13)
          .fontColor(AppColors.MUTED)
          .width('100%')
        Row({ space: 6 }) {
          if (this.entryBadgeText(entry).length > 0) {
            Text(this.entryBadgeText(entry))
              .fontSize(10)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.entryBadgeColor(entry))
              .backgroundColor(this.entryBadgeBackground(entry))
              .padding({ left: 8, right: 8, top: 3, bottom: 3 })
              .borderRadius(10)
          }
          if (entry.med.custom) {
            Text('医生确认')
              .fontSize(10)
              .fontWeight(FontWeight.Medium)
              .fontColor(AppColors.ACCENT_TEXT)
              .backgroundColor(AppColors.ACCENT_SOFT)
              .padding({ left: 8, right: 8, top: 3, bottom: 3 })
              .borderRadius(10)
          } else if (entry.med.aiReference) {
            Text('AI参考 · 已核对')
              .fontSize(10)
              .fontWeight(FontWeight.Medium)
              .fontColor(AppColors.ACCENT_TEXT)
              .backgroundColor(AppColors.ACCENT_SOFT)
              .padding({ left: 8, right: 8, top: 3, bottom: 3 })
              .borderRadius(10)
          }
        }
        .width('100%')
        Text(this.stockText(entry.med))
          .fontSize(10)
          .fontWeight(this.stockWarning(entry.med).length > 0 ? FontWeight.Bold : FontWeight.Regular)
          .fontColor(this.stockWarning(entry.med).length > 0 ? this.stockAccent(entry.med) : AppColors.MUTED)
          .backgroundColor(this.stockWarning(entry.med).length > 0 ? this.stockAccentBg(entry.med) : Color.Transparent)
          .padding({ left: this.stockWarning(entry.med).length > 0 ? 7 : 0,
            right: this.stockWarning(entry.med).length > 0 ? 7 : 0, top: 2, bottom: 2 })
          .borderRadius(9)
        if (this.stockWarning(entry.med).length > 0) {
          Text('药盒提醒：' + this.stockWarning(entry.med) + '，请及时核对余量')
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.stockAccent(entry.med))
            .width('100%')
        }
        Row({ space: 8 }) {
          Button('调整用法')
            .height(36)
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppColors.PRIMARY_DARK)
            .borderRadius(AppGlass.CONTROL_RADIUS)
            .padding({ left: 14, right: 14 })
            .backgroundColor(AppGlass.TINT)
            .linearGradient(AppGlass.dropNeutral())
            .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
            .onClick(() => {
              this.openEditMed(entry.med);
            })
          Button('移除时间点')
            .height(36)
            .fontSize(11)
            .fontColor(AppColors.MUTED)
            .borderRadius(AppGlass.CONTROL_RADIUS)
            .padding({ left: 14, right: 14 })
            .backgroundColor(AppGlass.TINT)
            .linearGradient(AppGlass.dropNeutral())
            .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
            .onClick(() => {
              this.askDeleteSlot(entry);
            })
        }
        .margin({ top: 1 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Column({ space: 4 }) {
        Button(entry.slot.taken ? '✓' : '')
          .type(ButtonType.Circle)
          .borderRadius(AppGlass.CONTROL_RADIUS)
          .width(46)
          .height(46)
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.PRIMARY)
          .backgroundColor(entry.slot.taken ? AppGlass.TINT_PRIMARY : AppGlass.TINT)
          .linearGradient(entry.slot.taken ? AppGlass.dropPrimary() : AppGlass.dropNeutral())
          .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
          .onClick(() => {
            this.toggleSlotTaken(entry.med.id, entry.slotIndex);
          })
        Text(entry.slot.taken ? '已服用' : '打卡')
          .fontSize(10)
          .fontWeight(FontWeight.Medium)
          .fontColor(entry.slot.taken ? AppColors.MUTED : AppColors.PRIMARY)
      }
      .width(48)
      .alignItems(HorizontalAlign.Center)
    }
    .width('100%')
    .padding({ left: 15, right: 13, top: 15, bottom: 13 })
    .backgroundColor(entry.slot.taken ? AppGlass.SUCCESS_WASH : AppGlass.CARD_CLEAR)
    .linearGradient(entry.slot.taken ? AppGlass.dropSuccess() : AppGlass.dropCard())
    .borderRadius(25)
    .shadow({ radius: 20, color: entry.slot.taken ? '#105A382A' : AppColors.SHADOW, offsetX: 0, offsetY: 8 })
    .alignItems(VerticalAlign.Top)
  }

  @Builder
  MedsPage() {
    Scroll() {
      Column({ space: 15 }) {
        Column({ space: 4 }) {
          Text('共 ' + this.meds.length.toString() + ' 种药 · 按标签快速查找')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppColors.PRIMARY)
            .letterSpacing(0.5)
          Text('我的药单')
            .fontSize(31)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppColors.TEXT)
          Text('用法、药盒余量和提醒状态，都清楚记在这里。')
            .fontSize(13)
            .fontColor(AppColors.MUTED)
            .lineHeight(20)
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')

        Row({ space: 8 }) {
          Text(this.activeMedCount().toString() + ' 种用药中')
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppColors.SUCCESS)
            .backgroundColor(AppColors.SUCCESS_BG)
            .padding({ left: 10, right: 10, top: 6, bottom: 6 })
            .borderRadius(14)
          if (this.lowStockCount() > 0) {
            Text(this.lowStockCount().toString() + ' 种待补药')
              .fontSize(11)
              .fontWeight(FontWeight.Bold)
              .fontColor(AppColors.DANGER)
              .backgroundColor(AppColors.DANGER_BG)
              .padding({ left: 10, right: 10, top: 6, bottom: 6 })
              .borderRadius(14)
          }
          if (this.pausedMedCount() > 0) {
            Text(this.pausedMedCount().toString() + ' 种已暂停')
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor(AppColors.MUTED)
              .backgroundColor(AppGlass.CARD_CLEAR)
              .linearGradient(AppGlass.dropCard())
              .padding({ left: 10, right: 10, top: 6, bottom: 6 })
              .borderRadius(14)
          }
        }
        .width('100%')

        TextInput({ placeholder: '搜索药名或首字母，例如：蒲地蓝、pdl', text: this.medSearch })
          .width('100%')
          .height(50)
          .fontSize(14)
          .fontColor(AppColors.TEXT)
          .placeholderColor(AppColors.MUTED)
          .backgroundColor(AppGlass.FIELD_CLEAR)
          .linearGradient(AppGlass.dropField())
          .border({ width: AppGlass.BORDER_WIDTH, color: AppGlass.EDGE_STRONG })
          .borderRadius(AppGlass.CONTROL_RADIUS)
          .padding({ left: 16, right: 16 })
          .onChange((value: string) => {
            this.medSearch = value;
          })

        Scroll() {
          Row({ space: 10 }) {
            ForEach(this.filterOptions(), (option: string) => {
              Button(option)
                .height(46)
                .fontSize(13)
                .fontWeight(this.medFilter === option ? FontWeight.Bold : FontWeight.Medium)
                .fontColor(this.medFilter === option ? AppColors.PRIMARY_DARK : AppColors.MUTED)
                .padding({ left: 18, right: 18 })
                .borderRadius(23)
                .backgroundColor(this.medFilter === option ? AppGlass.TINT_PRIMARY : AppGlass.TINT)
                .linearGradient(this.medFilter === option ? AppGlass.dropPrimary() : AppGlass.dropNeutral())
                .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
                .onClick(() => {
                  this.medFilter = option;
                })
            }, (option: string) => option)
          }
          // 横向 Scroll 会裁剪边界；给玻璃阴影和胶囊下半圆留出完整绘制空间。
          .padding({ left: 4, right: 16, top: 4, bottom: 26 })
        }
        .width('100%')
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)

        if (this.filteredMeds().length === 0) {
          Column({ space: 8 }) {
            Text('⌕')
              .fontSize(25)
              .fontColor(AppColors.PRIMARY)
              .width(48)
              .height(48)
              .textAlign(TextAlign.Center)
              .backgroundColor(AppColors.PRIMARY_SOFT)
              .borderRadius(24)
            Text(this.medSearch.trim().length > 0 ? '没有找到相关药物' : '这个分类里还没有药物')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(AppColors.TEXT)
            Text(this.medSearch.trim().length > 0 ? '换个药名、首字母，或切换标签再试试。' : '可以在编辑药物时添加自己的标签。')
              .fontSize(12)
              .fontColor(AppColors.MUTED)
              .textAlign(TextAlign.Center)
          }
          .width('100%')
          .padding({ top: 26, bottom: 26, left: 16, right: 16 })
          .backgroundColor(AppGlass.CARD_CLEAR_SOFT)
          .linearGradient(AppGlass.dropCardSoft())
          .border({ width: AppGlass.BORDER_WIDTH, color: AppGlass.EDGE_STRONG })
          .borderRadius(AppGlass.CARD_RADIUS)
          .shadow({ radius: AppGlass.SHADOW_RADIUS, color: AppGlass.SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.SHADOW_Y })
        } else {
          Column({ space: 12 }) {
            ForEach(this.filteredMeds(), (med: Medication) => {
              this.MedCard(med)
            }, (med: Medication) => this.medRenderKey(med))
          }
          .width('100%')
        }

        Text(AppText.DEMO_DATA_NOTE)
          .fontSize(11)
          .fontColor(AppColors.MUTED)
          .lineHeight(18)
          .width('100%')
        Text(AppText.DISCLAIMER)
          .fontSize(11)
          .fontColor(AppColors.MUTED)
          .lineHeight(18)
          .textAlign(TextAlign.Center)
          .width('100%')
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 8, bottom: 22 })
      .alignItems(HorizontalAlign.Start)
    }
    .layoutWeight(1)
    .width('100%')
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }

  @Builder
  MedCard(med: Medication) {
    Column({ space: 11 }) {
      Row({ space: 12 }) {
        Text('药')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(med.paused ? AppColors.MUTED : AppColors.PRIMARY)
          .width(44)
          .height(44)
          .textAlign(TextAlign.Center)
          .backgroundColor(med.paused ? AppGlass.CARD_CLEAR : AppColors.PRIMARY_SOFT)
          .borderRadius(15)
        Column({ space: 4 }) {
          Text(med.name)
            .fontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor(med.paused ? AppColors.MUTED : AppColors.TEXT)
            .lineHeight(23)
            .width('100%')
          Text('每次 ' + med.dose + ' · ' + med.timing)
            .fontSize(13)
            .fontColor(AppColors.MUTED)
            .width('100%')
          if (med.tags.length > 0) {
            Flex({ direction: FlexDirection.Row, wrap: FlexWrap.Wrap }) {
              ForEach(med.tags, (tag: string) => {
                Text('#' + tag)
                  .fontSize(10)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(AppColors.PRIMARY_DARK)
                  .backgroundColor(AppColors.PRIMARY_SOFT)
                  .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                  .borderRadius(10)
                  .margin({ right: 5, bottom: 4 })
              }, (tag: string) => tag)
            }
            .width('100%')
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Column({ space: 5 }) {
          if (med.paused) {
            Text('已暂停')
              .fontSize(10)
              .fontWeight(FontWeight.Bold)
              .fontColor(AppColors.MUTED)
              .backgroundColor(AppGlass.CARD_CLEAR)
              .linearGradient(AppGlass.dropCard())
              .padding({ left: 8, right: 8, top: 4, bottom: 4 })
              .borderRadius(10)
          } else {
            Text('提醒中')
              .fontSize(10)
              .fontWeight(FontWeight.Bold)
              .fontColor(AppColors.SUCCESS)
              .backgroundColor(AppColors.SUCCESS_BG)
              .padding({ left: 8, right: 8, top: 4, bottom: 4 })
              .borderRadius(10)
          }
          Text(this.stockText(med))
            .fontSize(11)
            .fontWeight(this.stockWarning(med).length > 0 ? FontWeight.Bold : FontWeight.Regular)
            .fontColor(this.stockWarning(med).length > 0 ? this.stockAccent(med) : AppColors.MUTED)
        }
        .alignItems(HorizontalAlign.End)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      Divider()
        .strokeWidth(1)
        .color('#24FFFFFF')

      Row({ space: 8 }) {
        Text('每日安排')
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppColors.MUTED)
        Text(this.medScheduleText(med) + ' · ' + med.frequency)
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppColors.TEXT)
          .layoutWeight(1)
      }
      .width('100%')

      if (this.stockWarning(med).length > 0 && !med.paused) {
        Text('药盒提醒：' + this.stockWarning(med) + '，每次服用会自动扣减余量。')
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.stockAccent(med))
          .backgroundColor(this.stockAccentBg(med))
          .padding({ left: 10, right: 10, top: 7, bottom: 7 })
          .borderRadius(12)
          .width('100%')
      }

      if (med.paused) {
        Text('已取消每日提醒，不会出现在今日时间轴；药单仍保留，可随时恢复。')
          .fontSize(11)
          .fontColor(AppColors.MUTED)
          .lineHeight(17)
          .width('100%')
      }

      Row({ space: 8 }) {
        Text(this.medSourceTag(med))
          .fontSize(10)
          .fontWeight(FontWeight.Medium)
          .fontColor((med.custom || med.aiReference) ? AppColors.ACCENT_TEXT : AppColors.SUCCESS)
          .backgroundColor((med.custom || med.aiReference) ? AppColors.ACCENT_SOFT : AppColors.SUCCESS_BG)
          .padding({ left: 8, right: 8, top: 4, bottom: 4 })
          .borderRadius(10)
        Text('首字母 ' + this.medInitials(med))
          .fontSize(10)
          .fontColor(AppColors.MUTED)
      }
      .width('100%')

      Row({ space: 8 }) {
        Button('编辑')
          .layoutWeight(1)
          .height(44)
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.PRIMARY)
          .borderRadius(AppGlass.CONTROL_RADIUS)
          .backgroundColor(AppGlass.TINT_PRIMARY)
          .linearGradient(AppGlass.dropPrimary())
          .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
          .onClick(() => {
            this.openEditMed(med);
          })
        Button(med.paused ? '恢复提醒' : '暂停提醒')
          .layoutWeight(1)
          .height(44)
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor(med.paused ? AppColors.SUCCESS : AppColors.WARN)
          .borderRadius(AppGlass.CONTROL_RADIUS)
          .backgroundColor(med.paused ? AppGlass.TINT_SUCCESS : AppGlass.TINT_WARN)
          .linearGradient(med.paused ? AppGlass.dropSuccess() : AppGlass.dropWarn())
          .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
          .onClick(() => {
            this.toggleMedPaused(med.id);
          })
        Button('删除')
          .width(66)
          .height(44)
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.DANGER)
          .borderRadius(AppGlass.CONTROL_RADIUS)
          .backgroundColor(AppGlass.TINT_DANGER)
          .linearGradient(AppGlass.dropDanger())
          .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
          .onClick(() => {
            this.askDeleteMed(med);
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding(15)
    .backgroundColor(AppGlass.CARD_CLEAR)
    .linearGradient(AppGlass.dropCard())
    .border({ width: AppGlass.BORDER_WIDTH, color: AppGlass.EDGE_STRONG })
    .borderRadius(AppGlass.CARD_RADIUS)
    .shadow({ radius: AppGlass.SHADOW_RADIUS, color: AppGlass.SHADOW_COLOR,
      offsetX: 0, offsetY: AppGlass.SHADOW_Y })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  BottomNav() {
    Row({ space: 6 }) {
      this.NavButton(0, '今日', '服药安排')
      this.NavButton(1, '药单', '全部药物')
    }
    .width('100%')
    .height(62)
    .padding(5)
    .backgroundColor(AppGlass.CARD_CLEAR)
    .linearGradient(AppGlass.dropCard())
    .border({ width: AppGlass.BORDER_WIDTH, color: AppGlass.EDGE_STRONG })
    .borderRadius(AppGlass.CARD_RADIUS)
    .shadow({ radius: 26, color: '#305A382A', offsetX: 0, offsetY: 10 })
  }

  @Builder
  NavButton(tab: number, label: string, caption: string) {
    Column({ space: 1 }) {
      Text(label)
        .fontSize(15)
        .fontWeight(this.activeTab === tab ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(this.activeTab === tab ? AppColors.PRIMARY_DARK : AppColors.MUTED)
      Text(caption)
        .fontSize(9)
        .fontColor(this.activeTab === tab ? AppColors.PRIMARY : AppColors.MUTED)
    }
    .layoutWeight(1)
    .height(50)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(this.activeTab === tab ? AppGlass.TINT_PRIMARY : Color.Transparent)
    .linearGradient(this.activeTab === tab ? AppGlass.dropPrimary() : AppGlass.dropInactive())
    .borderRadius(AppGlass.CONTROL_RADIUS)
    .shadow(this.activeTab === tab ?
      { radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR,
        offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y } :
      { radius: 0, color: Color.Transparent, offsetX: 0, offsetY: 0 })
    .onClick(() => {
      this.activeTab = tab;
    })
  }

  @Builder
  AddPage() {
    Column() {
      Row({ space: 8 }) {
        Button('‹')
          .type(ButtonType.Circle)
          .borderRadius(AppGlass.CONTROL_RADIUS)
          .width(42)
          .height(42)
          .fontSize(29)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT)
          .backgroundColor(AppGlass.TINT)
          .linearGradient(AppGlass.dropNeutral())
          .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
          .onClick(() => {
            this.closeAddPage();
          })
        Column({ space: 1 }) {
          Text('问药 · 加药')
            .fontSize(19)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppColors.TEXT)
          Text('先解答疑虑，再帮您核对用药')
            .fontSize(12)
            .fontColor(AppColors.MUTED)
        }
        .alignItems(HorizontalAlign.Start)
        Blank()
        Text(this.modeLabel(this.agentMode))
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.modeColor(this.agentMode))
          .backgroundColor(AppColors.INFO_BG)
          .padding({ left: 8, right: 8, top: 4, bottom: 4 })
          .borderRadius(12)
      }
      .width('100%')
      .padding({ left: 12, right: 14, top: 8, bottom: 10 })
      .border({ width: { bottom: 1 }, color: AppColors.BORDER })

      Scroll(this.chatScroller) {
        Column({ space: 12 }) {
          ForEach(this.addMessages, (item: ChatItem, index: number) => {
            this.ChatBubble(item)
          }, (item: ChatItem, index: number) => index.toString())

          if (this.agentBusy) {
            Row({ space: 8 }) {
              LoadingProgress()
                .width(22)
                .height(22)
                .color(AppColors.PRIMARY)
              Text(this.agentActivity.length > 0 ? this.agentActivity : '正在处理…')
                .fontSize(13)
                .fontColor(AppColors.MUTED)
            }
            .width('100%')
            .padding({ left: 38 })
          }

          if (this.addStep === 'mismatch') {
            this.MismatchCard()
          }
          if (this.addStep === 'double') {
            this.DoubleCheckCard()
          }
          if (this.addStep === 'confirm') {
            this.ConfirmCard()
          }
          if (this.addStep === 'risk') {
            this.RiskCard()
          }
          if (this.addStep === 'already') {
            this.AlreadyCard()
          }
          if (this.addStep === 'done') {
            this.DoneAction()
          }
          this.QuickArea()
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 14, bottom: 14 })
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)

      this.ChatComposer()
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Color.Transparent)
  }

  @Builder
  ChatBubble(item: ChatItem) {
    if (item.role === 'ai') {
      Row({ space: 8 }) {
        Text('药')
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.PRIMARY)
          .width(30)
          .height(30)
          .textAlign(TextAlign.Center)
          .backgroundColor(AppColors.PRIMARY_SOFT)
          .borderRadius(15)
          .margin({ top: 2 })
        Column() {
          Text(item.text)
            .fontSize(15)
            .fontColor(AppColors.TEXT)
            .lineHeight(23)
            .width('100%')
        }
        .layoutWeight(1)
        .padding(12)
        .backgroundColor(AppGlass.TINT)
        .linearGradient(AppGlass.dropNeutral())
        .borderRadius({ topLeft: 8, topRight: AppGlass.CONTROL_RADIUS,
          bottomLeft: AppGlass.CONTROL_RADIUS, bottomRight: AppGlass.CONTROL_RADIUS })
        .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR,
          offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
    } else {
      Row() {
        Blank()
        Text(item.text)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppColors.PRIMARY_DARK)
          .lineHeight(23)
          .padding(12)
          .backgroundColor(AppGlass.TINT_PRIMARY)
          .linearGradient(AppGlass.dropPrimary())
          .borderRadius({ topLeft: AppGlass.CONTROL_RADIUS, topRight: 8,
            bottomLeft: AppGlass.CONTROL_RADIUS, bottomRight: AppGlass.CONTROL_RADIUS })
          .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR,
            offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
          .constraintSize({ maxWidth: '82%' })
      }
      .width('100%')
      .justifyContent(FlexAlign.End)
    }
  }

  @Builder
  QuickArea() {
    Column({ space: 8 }) {
      if (this.addStep === 'input') {
        Text('可以直接点一句，也可以自己输入：')
          .fontSize(12)
          .fontColor(AppColors.MUTED)
          .width('100%')
        Flex({ direction: FlexDirection.Row, wrap: FlexWrap.Wrap }) {
          this.QuickText('阿托伐他汀，晚上一片')
          this.QuickText('阿托伐他汀，一天三次')
          this.QuickText('999 感冒灵，一天三次')
          this.QuickText('蒲地蓝，一天三次')
          this.QuickText('布洛芬混悬液')
          this.QuickText('小柴胡颗粒')
          this.QuickText('感冒灵和泰诺能同吃吗')
          this.QuickText('这个999感冒药可不可以吃完面条以后吃啊')
        }
        .width('100%')
      }
      if (this.addStep === 'askField') {
        Text('点一个最接近的：')
          .fontSize(12)
          .fontColor(AppColors.MUTED)
          .width('100%')
        Flex({ direction: FlexDirection.Row, wrap: FlexWrap.Wrap }) {
          if (this.askField === 'dose') {
            ForEach(this.doseOptionsForDraft(), (option: string) => {
              this.QuickText(option)
            }, (option: string) => option)
          }
          if (this.askField === 'frequency') {
            ForEach(this.frequencyOptionsForDraft(), (option: string) => {
              this.QuickText(option)
            }, (option: string) => option)
          }
          if (this.askField === 'schedule') {
            ForEach(this.scheduleOptionsForDraft(), (option: string) => {
              this.QuickText(option)
            }, (option: string) => option)
          }
          if (this.askField === 'meal') {
            this.QuickText('饭前')
            this.QuickText('饭后')
            this.QuickText('没特别交代')
          }
        }
        .width('100%')
      }
      if (this.addStep !== 'input' && this.addStep !== 'askField' && this.addStep !== 'thinking') {
        Text('还有疑问？可以直接输入，也可以点一句：')
          .fontSize(12)
          .fontColor(AppColors.MUTED)
          .width('100%')
        Flex({ direction: FlexDirection.Row, wrap: FlexWrap.Wrap }) {
          this.QuickText('这个药有什么副作用？')
          this.QuickText('这个药饭前还是饭后吃？')
          this.QuickText('用药期间要注意什么？')
        }
        .width('100%')
      }
    }
    .width('100%')
    .padding({ top: 4 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  QuickText(value: string) {
    Button(value)
      .height(44)
      .fontSize(13)
      .fontWeight(FontWeight.Medium)
      .fontColor(AppColors.TEXT)
      .borderRadius(AppGlass.CONTROL_RADIUS)
      .padding({ left: 14, right: 14 })
      .margin({ right: 8, bottom: 8 })
      .enabled(!this.agentBusy)
      .backgroundColor(AppGlass.TINT)
      .linearGradient(AppGlass.dropNeutral())
      .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
      .onClick(() => {
        this.submitConversationText(value);
      })
  }

  @Builder
  ChatComposer() {
    Row({ space: 8 }) {
      TextInput({
        placeholder: this.composerHint(),
        text: this.userInput
      })
        .layoutWeight(1)
        .height(50)
        .fontSize(15)
        .fontColor(AppColors.TEXT)
        .placeholderColor(AppColors.MUTED)
        .backgroundColor(AppGlass.FIELD_CLEAR)
        .linearGradient(AppGlass.dropField())
        .border({ width: AppGlass.BORDER_WIDTH, color: AppGlass.EDGE_STRONG })
        .borderRadius(AppGlass.CONTROL_RADIUS)
        .padding({ left: 16, right: 16 })
        .enabled(true)
        .enableKeyboardOnFocus(true)
        .enterKeyType(EnterKeyType.Send)
        .onChange((value: string) => {
          this.userInput = value;
        })
        .onEditChange((isEditing: boolean) => {
          if (isEditing) {
            this.requestSoftKeyboard();
          }
        })
        .onClick(() => {
          this.requestSoftKeyboard();
        })
        .onSubmit((enterKey: EnterKeyType, event: SubmitEvent) => {
          this.sendUserInput();
          event.keepEditableState();
        })
      Button('发送')
        .width(76)
        .height(50)
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .fontColor(AppColors.PRIMARY_DARK)
        .borderRadius(AppGlass.CONTROL_RADIUS)
        .opacity(this.composerEnabled() ? 1 : 0.55)
        .enabled(this.composerEnabled())
        .backgroundColor(AppGlass.TINT_PRIMARY)
        .linearGradient(AppGlass.dropPrimary())
        .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
        .onClick(() => {
          this.sendUserInput();
        })
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 8, bottom: 14 })
    .border({ width: { top: 1 }, color: AppColors.BORDER })
  }

  @Builder
  MismatchCard() {
    Column({ space: 10 }) {
      Row({ space: 9 }) {
        Text('!')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.WARN)
          .width(32)
          .height(32)
          .textAlign(TextAlign.Center)
          .backgroundColor(AppColors.WARN_BG)
          .borderRadius(11)
        Column({ space: 2 }) {
          Text('等一下，和说明书对不上')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppColors.TEXT)
          Text('先别急着记，拿出药盒对一下')
            .fontSize(12)
            .fontColor(AppColors.MUTED)
        }
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')

      Row({ space: 8 }) {
        Column({ space: 3 }) {
          Text('您说的')
            .fontSize(11)
            .fontColor(AppColors.MUTED)
          Text(this.userReportedUsage())
            .fontSize(14)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppColors.ACCENT_TEXT)
        }
        .layoutWeight(1)
        .padding(9)
        .alignItems(HorizontalAlign.Start)
        .backgroundColor(AppColors.ACCENT_SOFT)
        .borderRadius(12)
        Column({ space: 3 }) {
          Text('演示说明书')
            .fontSize(11)
            .fontColor(AppColors.MUTED)
          Text(this.guideDose + ' · ' + this.guideFrequency)
            .fontSize(14)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppColors.SUCCESS)
        }
        .layoutWeight(1)
        .padding(9)
        .alignItems(HorizontalAlign.Start)
        .backgroundColor(AppColors.SUCCESS_BG)
        .borderRadius(12)
      }
      .width('100%')

      Text('可能是记混了。您是有医生的特别交代，还是按说明书来？')
        .fontSize(14)
        .fontColor(AppColors.TEXT)
        .lineHeight(22)
        .width('100%')

      Button('按说明书来：' + this.guideDose + ' · ' + this.guideFrequency)
        .width('100%')
        .height(46)
        .fontSize(14)
        .fontWeight(FontWeight.Bold)
        .fontColor(AppColors.PRIMARY_DARK)
        .borderRadius(AppGlass.CONTROL_RADIUS)
        .backgroundColor(AppGlass.TINT_PRIMARY)
        .linearGradient(AppGlass.dropPrimary())
        .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
        .onClick(() => {
          this.useGuide();
        })
      Button('医生特别交代过')
        .width('100%')
        .height(44)
        .fontSize(14)
        .fontColor(AppColors.WARN)
        .borderRadius(AppGlass.CONTROL_RADIUS)
        .backgroundColor(AppGlass.TINT_WARN)
        .linearGradient(AppGlass.dropWarn())
        .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
        .onClick(() => {
          this.useDoctor();
        })
      Text('* ' + AppText.DEMO_DATA_NOTE)
        .fontSize(11)
        .fontColor(AppColors.MUTED)
        .lineHeight(17)
        .width('100%')
    }
    .width('100%')
    .padding(14)
    .backgroundColor(AppGlass.WARN_WASH)
    .linearGradient(AppGlass.dropWarn())
    .border({ width: AppGlass.BORDER_WIDTH, color: AppColors.WARN_EDGE })
    .borderRadius(AppGlass.CARD_RADIUS)
    .shadow({ radius: AppGlass.SHADOW_RADIUS, color: AppGlass.SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.SHADOW_Y })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  DoubleCheckCard() {
    Column({ space: 10 }) {
      Row({ space: 9 }) {
        Text('!')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.DANGER)
          .width(32)
          .height(32)
          .textAlign(TextAlign.Center)
          .backgroundColor(AppColors.DANGER_BG)
          .borderRadius(11)
        Text('请再对着处方或药盒确认一次')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT)
          .layoutWeight(1)
      }
      .width('100%')
      Text('演示说明书里的常见用法是「' + this.guideDose + ' · ' + this.guideFrequency +
        '」，和您刚才说的差得比较多。如果确实是医生特别交代，需要对照处方或药盒上的字确认后，才会记进提醒。')
        .fontSize(14)
        .fontColor(AppColors.TEXT)
        .lineHeight(22)
        .width('100%')
      Button('还是先问医生或药师')
        .width('100%')
        .height(46)
        .fontSize(14)
        .fontWeight(FontWeight.Bold)
        .fontColor(AppColors.PRIMARY_DARK)
        .borderRadius(AppGlass.CONTROL_RADIUS)
        .backgroundColor(AppGlass.TINT_PRIMARY)
        .linearGradient(AppGlass.dropPrimary())
        .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
        .onClick(() => {
          this.askDoctorInstead();
        })
      Button('我对照过了，就按医生说的记')
        .width('100%')
        .height(44)
        .fontSize(14)
        .fontColor(AppColors.DANGER)
        .borderRadius(AppGlass.CONTROL_RADIUS)
        .backgroundColor(AppGlass.TINT_DANGER)
        .linearGradient(AppGlass.dropDanger())
        .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
        .onClick(() => {
          this.confirmDoctorUse();
        })
    }
    .width('100%')
    .padding(14)
    .backgroundColor(AppGlass.DANGER_WASH)
    .linearGradient(AppGlass.dropDanger())
    .border({ width: AppGlass.BORDER_WIDTH, color: AppColors.DANGER_EDGE })
    .borderRadius(AppGlass.CARD_RADIUS)
    .shadow({ radius: AppGlass.SHADOW_RADIUS, color: AppGlass.SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.SHADOW_Y })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  ConfirmCard() {
    Column({ space: 9 }) {
      Row({ space: 9 }) {
        Text('✓')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.PRIMARY)
          .width(32)
          .height(32)
          .textAlign(TextAlign.Center)
          .backgroundColor(AppColors.PRIMARY_SOFT)
          .borderRadius(11)
        Column({ space: 2 }) {
          Text(this.draftAiReference() ? '这是 AI 整理的参考用法' : '记好了，请看一眼对不对')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppColors.TEXT)
          Text(this.draftSource() === '医生确认' ? '已按您的确认标注为医生特别交代' :
            (this.draftAiReference() ? '来自 AI 参考，请对照药盒后再保存' : '已和说明书核对一致'))
            .fontSize(12)
            .fontColor(AppColors.MUTED)
        }
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')

      Column({ space: 0 }) {
        this.InfoRow('药名', this.draftName())
        Divider().strokeWidth(1).color(AppColors.BORDER)
        this.InfoRow('每次', this.draftDose())
        Divider().strokeWidth(1).color(AppColors.BORDER)
        this.InfoRow('多久一次', this.draftFrequency())
        Divider().strokeWidth(1).color(AppColors.BORDER)
        this.InfoRow('什么时候', this.draftPeriodsText())
        Divider().strokeWidth(1).color(AppColors.BORDER)
        this.InfoRow('饭前饭后', this.draftTiming())
        Divider().strokeWidth(1).color(AppColors.BORDER)
        this.InfoRow('依据', this.draftSource())
      }
      .width('100%')
      .padding({ left: 12, right: 12 })
      .backgroundColor(AppGlass.WELL_CLEAR)
      .linearGradient(AppGlass.dropWell())
      .border({ width: AppGlass.BORDER_WIDTH, color: AppGlass.EDGE_STRONG })
      .borderRadius(AppGlass.CONTROL_RADIUS)
      .shadow({ radius: 14, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: 6 })

      if (this.draftAiReference()) {
        Text('该药不在内置演示库，以上内容由 AI 参考公开说明书常识整理，可能有误。请拿药盒核对剂量、频次和禁忌后再保存。')
          .fontSize(12)
          .fontColor(AppColors.ACCENT_TEXT)
          .lineHeight(18)
          .width('100%')
          .padding(10)
          .backgroundColor(AppColors.ACCENT_SOFT)
          .borderRadius(12)
      }

      Button(this.draftAiReference() ? '我已对照药盒，确认加入' : '对的，加入今天的药')
        .width('100%')
        .height(48)
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .fontColor(AppColors.PRIMARY_DARK)
        .borderRadius(AppGlass.CONTROL_RADIUS)
        .backgroundColor(AppGlass.TINT_PRIMARY)
        .linearGradient(AppGlass.dropPrimary())
        .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
        .onClick(() => {
          this.confirmAdd();
        })
      Button('先不加')
        .width('100%')
        .height(42)
        .fontSize(14)
        .fontColor(AppColors.MUTED)
        .borderRadius(AppGlass.CONTROL_RADIUS)
        .backgroundColor(AppGlass.TINT)
        .linearGradient(AppGlass.dropNeutral())
        .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
        .onClick(() => {
          this.cancelAdd();
        })
    }
    .width('100%')
    .padding(14)
    .backgroundColor(AppGlass.PRIMARY_WASH)
    .linearGradient(AppGlass.dropPrimary())
    .border({ width: AppGlass.BORDER_WIDTH, color: AppColors.PRIMARY_EDGE })
    .borderRadius(AppGlass.CARD_RADIUS)
    .shadow({ radius: AppGlass.SHADOW_RADIUS, color: AppGlass.SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.SHADOW_Y })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  InfoRow(label: string, value: string) {
    Row() {
      Text(label)
        .fontSize(13)
        .fontColor(AppColors.MUTED)
      Blank()
      Text(value.length > 0 ? value : '未填写')
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor(AppColors.TEXT)
        .textAlign(TextAlign.End)
    }
    .width('100%')
    .height(38)
  }

  @Builder
  RiskCard() {
    Column({ space: 10 }) {
      Row({ space: 9 }) {
        Text('!')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.DANGER)
          .width(32)
          .height(32)
          .textAlign(TextAlign.Center)
          .backgroundColor(AppColors.DANGER_BG)
          .borderRadius(11)
        Column({ space: 2 }) {
          Text('先别一起吃')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppColors.DANGER)
          Text('这两种药有相同成分')
            .fontSize(12)
            .fontColor(AppColors.MUTED)
        }
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      Text('演示说明书显示，这些药含有重复成分。叠在一起吃，相关成分可能超量；请先核对药盒，或咨询医生、药师。')
        .fontSize(14)
        .fontColor(AppColors.TEXT)
        .lineHeight(22)
        .width('100%')
      if (this.whyOpen) {
        Text(this.riskDetail)
          .fontSize(12)
          .fontColor(AppColors.MUTED)
          .lineHeight(19)
          .width('100%')
          .padding(10)
          .backgroundColor(AppGlass.DANGER_WASH)
          .linearGradient(AppGlass.dropDanger())
          .border({ width: AppGlass.BORDER_WIDTH, color: AppGlass.EDGE_STRONG })
          .borderRadius(AppGlass.CONTROL_RADIUS)
          .shadow({ radius: 14, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: 6 })
      }
      Button('先不吃，问问医生')
        .width('100%')
        .height(48)
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .fontColor(AppColors.PRIMARY_DARK)
        .borderRadius(AppGlass.CONTROL_RADIUS)
        .backgroundColor(AppGlass.TINT_PRIMARY)
        .linearGradient(AppGlass.dropPrimary())
        .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
        .onClick(() => {
          this.riskDecline();
        })
      Button(this.whyOpen ? '收起依据' : '看看为什么')
        .width('100%')
        .height(42)
        .fontSize(14)
        .fontColor(AppColors.DANGER)
        .borderRadius(AppGlass.CONTROL_RADIUS)
        .backgroundColor(AppGlass.TINT_DANGER)
        .linearGradient(AppGlass.dropDanger())
        .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
        .onClick(() => {
          this.toggleWhy();
        })
    }
    .width('100%')
    .padding(14)
    .backgroundColor(AppGlass.DANGER_WASH)
    .linearGradient(AppGlass.dropDanger())
    .border({ width: AppGlass.BORDER_WIDTH, color: AppColors.DANGER_EDGE })
    .borderRadius(AppGlass.CARD_RADIUS)
    .shadow({ radius: AppGlass.SHADOW_RADIUS, color: AppGlass.SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.SHADOW_Y })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  AlreadyCard() {
    Column({ space: 9 }) {
      Row({ space: 9 }) {
        Text('i')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.PRIMARY)
          .width(32)
          .height(32)
          .textAlign(TextAlign.Center)
          .backgroundColor(AppColors.PRIMARY_SOFT)
          .borderRadius(11)
        Text('这个药您已经在吃了')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT)
      }
      .width('100%')
      Button('知道了')
        .width('100%')
        .height(44)
        .fontSize(14)
        .fontWeight(FontWeight.Bold)
        .fontColor(AppColors.PRIMARY_DARK)
        .borderRadius(AppGlass.CONTROL_RADIUS)
        .backgroundColor(AppGlass.TINT_PRIMARY)
        .linearGradient(AppGlass.dropPrimary())
        .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
        .onClick(() => {
          this.ackAlready();
        })
    }
    .width('100%')
    .padding(14)
    .backgroundColor(AppGlass.SUCCESS_WASH)
    .linearGradient(AppGlass.dropSuccess())
    .border({ width: AppGlass.BORDER_WIDTH, color: AppGlass.EDGE_STRONG })
    .borderRadius(AppGlass.CARD_RADIUS)
    .shadow({ radius: AppGlass.SHADOW_RADIUS, color: AppGlass.SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.SHADOW_Y })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  DoneAction() {
    Button('回首页看看')
      .width('100%')
      .height(46)
      .fontSize(15)
      .fontWeight(FontWeight.Bold)
      .fontColor(AppColors.PRIMARY_DARK)
      .borderRadius(AppGlass.CONTROL_RADIUS)
      .backgroundColor(AppGlass.TINT_PRIMARY)
      .linearGradient(AppGlass.dropPrimary())
      .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
      .onClick(() => {
        this.goHomeFromAdd();
      })
  }

  @Builder
  EditPage() {
    Column() {
      Row({ space: 8 }) {
        Button('‹')
          .type(ButtonType.Circle)
          .borderRadius(AppGlass.CONTROL_RADIUS)
          .width(42)
          .height(42)
          .fontSize(29)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT)
          .backgroundColor(AppGlass.TINT)
          .linearGradient(AppGlass.dropNeutral())
          .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
          .onClick(() => {
            this.closeEdit();
          })
        Column({ space: 1 }) {
          Text('修改用药')
            .fontSize(19)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppColors.TEXT)
          Text('改完会更新今天的时间轴和提醒')
            .fontSize(12)
            .fontColor(AppColors.MUTED)
        }
        .alignItems(HorizontalAlign.Start)
        Blank()
      }
      .width('100%')
      .padding({ left: 12, right: 18, top: 8, bottom: 10 })
      .border({ width: { bottom: 1 }, color: AppColors.BORDER })

      Scroll() {
        Column({ space: 14 }) {
          Column({ space: 4 }) {
            Text(this.editMedName())
              .fontSize(24)
              .fontWeight(FontWeight.Bold)
              .fontColor(AppColors.TEXT)
            Text(this.editMedSubtitle())
              .fontSize(13)
              .fontColor(AppColors.MUTED)
              .lineHeight(20)
          }
          .width('100%')
          .padding(14)
          .backgroundColor(AppGlass.CARD_CLEAR)
          .linearGradient(AppGlass.dropCard())
          .border({ width: AppGlass.BORDER_WIDTH, color: AppGlass.EDGE_STRONG })
          .borderRadius(AppGlass.CARD_RADIUS)
          .shadow({ radius: AppGlass.SHADOW_RADIUS, color: AppGlass.SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.SHADOW_Y })
          .alignItems(HorizontalAlign.Start)

          Column({ space: 8 }) {
            Row() {
              Text('每次吃多少')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor(AppColors.TEXT)
              Blank()
              Text('上下滑动数字')
                .fontSize(11)
                .fontColor(AppColors.ACCENT_TEXT)
                .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                .backgroundColor(AppColors.ACCENT_SOFT)
                .borderRadius(10)
            }
            .width('100%')
            Row({ space: 12 }) {
              Column() {
                TextPicker({
                  range: this.doseNumberOptions(),
                  selected: this.editDoseIndex
                })
                  .width('100%')
                  .height(132)
                  .canLoop(false)
                  .defaultPickerItemHeight(32)
                  .textStyle({ color: AppColors.MUTED, font: { size: '17fp', weight: FontWeight.Regular } })
                  .selectedTextStyle({ color: AppColors.PRIMARY, font: { size: '29fp', weight: FontWeight.Bold } })
                  .disappearTextStyle({ color: '#B9A79C', font: { size: '14fp', weight: FontWeight.Regular } })
                  .divider({ strokeWidth: 1, color: AppColors.BORDER, startMargin: 6, endMargin: 6 })
                  .onChange((value: string | string[], index: number | number[]) => {
                    this.editDoseIndex = typeof index === 'number' ? index : index[0];
                  })
              }
              .width(112)
              .height(136)
              .backgroundColor(AppGlass.CARD_CLEAR)
              .linearGradient(AppGlass.dropCard())
              .border({ width: AppGlass.BORDER_WIDTH, color: AppGlass.EDGE_STRONG })
              .borderRadius(AppGlass.CONTROL_RADIUS)
              .shadow({ radius: 14, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: 6 })

              Column({ space: 7 }) {
                Text('单位（自己填）')
                  .fontSize(12)
                  .fontColor(AppColors.MUTED)
                  .width('100%')
                TextInput({ placeholder: '如：片、袋、支、毫升', text: this.editDoseUnit })
                  .width('100%')
                  .height(50)
                  .fontSize(16)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(AppColors.TEXT)
                  .placeholderColor(AppColors.MUTED)
                  .backgroundColor(AppGlass.FIELD_CLEAR)
                  .linearGradient(AppGlass.dropField())
                  .border({ width: AppGlass.BORDER_WIDTH, color: AppGlass.EDGE_STRONG })
                  .borderRadius(AppGlass.CONTROL_RADIUS)
                  .padding({ left: 16, right: 16 })
                  .maxLength(12)
                  .onChange((value: string) => {
                    this.editDoseUnit = value;
                  })
                Text('也可以写：瓶、勺、毫升（量杯）')
                  .fontSize(11)
                  .fontColor(AppColors.MUTED)
                  .lineHeight(16)
                  .width('100%')
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
            Row() {
              Text('当前选择')
                .fontSize(12)
                .fontColor(AppColors.MUTED)
              Blank()
              Text('每次 ' + this.editDoseText())
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor(AppColors.PRIMARY)
            }
            .width('100%')
            .padding({ left: 12, right: 12, top: 9, bottom: 9 })
            .backgroundColor(AppColors.PRIMARY_SOFT)
            .borderRadius(12)
          }
          .width('100%')
          .padding(14)
          .backgroundColor(AppGlass.CARD_CLEAR)
          .linearGradient(AppGlass.dropCard())
          .border({ width: AppGlass.BORDER_WIDTH, color: AppGlass.EDGE_STRONG })
          .borderRadius(AppGlass.CARD_RADIUS)
          .shadow({ radius: AppGlass.SHADOW_RADIUS, color: AppGlass.SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.SHADOW_Y })
          .alignItems(HorizontalAlign.Start)

          Column({ space: 8 }) {
            Row() {
              Text('每天几次')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor(AppColors.TEXT)
              Blank()
              Text('上下滑动数字')
                .fontSize(11)
                .fontColor(AppColors.ACCENT_TEXT)
                .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                .backgroundColor(AppColors.ACCENT_SOFT)
                .borderRadius(10)
            }
            .width('100%')
            Row({ space: 8 }) {
              Text('每天')
                .fontSize(17)
                .fontColor(AppColors.TEXT)
              TextPicker({
                range: ['1', '2', '3', '4', '5'],
                selected: this.editFrequencyIndex
              })
                .width(96)
                .height(132)
                .canLoop(false)
                .defaultPickerItemHeight(32)
                .textStyle({ color: AppColors.MUTED, font: { size: '17fp', weight: FontWeight.Regular } })
                .selectedTextStyle({ color: AppColors.PRIMARY, font: { size: '29fp', weight: FontWeight.Bold } })
                .disappearTextStyle({ color: '#B9A79C', font: { size: '14fp', weight: FontWeight.Regular } })
                .divider({ strokeWidth: 1, color: AppColors.BORDER, startMargin: 6, endMargin: 6 })
                .onChange((value: string | string[], index: number | number[]) => {
                  const nextIndex: number = typeof index === 'number' ? index : index[0];
                  this.selectEditFrequency('每天 ' + (nextIndex + 1).toString() + ' 次');
                })
              Text('次')
                .fontSize(17)
                .fontColor(AppColors.TEXT)
              Blank()
              Column({ space: 2 }) {
                Text('当前')
                  .fontSize(11)
                  .fontColor(AppColors.MUTED)
                Text(this.editFrequency)
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(AppColors.PRIMARY)
              }
              .alignItems(HorizontalAlign.End)
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
            Text('可选 1～5 次；次数变化后会先更新时间组合，下面仍可手动改具体时段。')
              .fontSize(11)
              .fontColor(AppColors.MUTED)
              .lineHeight(17)
              .width('100%')
          }
          .width('100%')
          .padding(14)
          .backgroundColor(AppGlass.CARD_CLEAR)
          .linearGradient(AppGlass.dropCard())
          .border({ width: AppGlass.BORDER_WIDTH, color: AppGlass.EDGE_STRONG })
          .borderRadius(AppGlass.CARD_RADIUS)
          .shadow({ radius: AppGlass.SHADOW_RADIUS, color: AppGlass.SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.SHADOW_Y })
          .alignItems(HorizontalAlign.Start)

          Column({ space: 8 }) {
            Text('什么时候吃（' + this.editScheduleText() + '）')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(AppColors.TEXT)
              .lineHeight(22)
            Flex({ direction: FlexDirection.Row, wrap: FlexWrap.Wrap }) {
              ForEach(this.editScheduleOptions(), (option: string) => {
                Button(option)
                  .height(44)
                  .fontSize(13)
                  .fontWeight(this.isEditPeriodsMatch(option) ? FontWeight.Bold : FontWeight.Medium)
                  .fontColor(this.isEditPeriodsMatch(option) ? AppColors.PRIMARY_DARK : AppColors.TEXT)
                  .padding({ left: 14, right: 14 })
                  .margin({ right: 8, bottom: 8 })
                  .borderRadius(AppGlass.CONTROL_RADIUS)
                  .backgroundColor(this.isEditPeriodsMatch(option) ? AppGlass.TINT_PRIMARY : AppGlass.TINT)
                  .linearGradient(this.isEditPeriodsMatch(option) ? AppGlass.dropPrimary() : AppGlass.dropNeutral())
                  .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
                  .onClick(() => {
                    this.selectEditPeriod(option);
                  })
              }, (option: string) => option)
            }
            .width('100%')
          }
          .width('100%')
          .padding(14)
          .backgroundColor(AppGlass.CARD_CLEAR)
          .linearGradient(AppGlass.dropCard())
          .border({ width: AppGlass.BORDER_WIDTH, color: AppGlass.EDGE_STRONG })
          .borderRadius(AppGlass.CARD_RADIUS)
          .shadow({ radius: AppGlass.SHADOW_RADIUS, color: AppGlass.SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.SHADOW_Y })
          .alignItems(HorizontalAlign.Start)

          Column({ space: 8 }) {
            Text('饭前还是饭后')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(AppColors.TEXT)
            Flex({ direction: FlexDirection.Row, wrap: FlexWrap.Wrap }) {
              ForEach(['饭前', '饭后', '随餐', '未特别交代'], (timing: string) => {
                Button(timing)
                  .height(44)
                  .fontSize(13)
                  .fontWeight(this.editTiming === timing ? FontWeight.Bold : FontWeight.Medium)
                  .fontColor(this.editTiming === timing ? AppColors.PRIMARY_DARK : AppColors.TEXT)
                  .padding({ left: 14, right: 14 })
                  .margin({ right: 8, bottom: 8 })
                  .borderRadius(AppGlass.CONTROL_RADIUS)
                  .backgroundColor(this.editTiming === timing ? AppGlass.TINT_PRIMARY : AppGlass.TINT)
                  .linearGradient(this.editTiming === timing ? AppGlass.dropPrimary() : AppGlass.dropNeutral())
                  .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
                  .onClick(() => {
                    this.editTiming = timing;
                  })
              }, (timing: string) => timing)
            }
            .width('100%')
          }
          .width('100%')
          .padding(14)
          .backgroundColor(AppGlass.CARD_CLEAR)
          .linearGradient(AppGlass.dropCard())
          .border({ width: AppGlass.BORDER_WIDTH, color: AppGlass.EDGE_STRONG })
          .borderRadius(AppGlass.CARD_RADIUS)
          .shadow({ radius: AppGlass.SHADOW_RADIUS, color: AppGlass.SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.SHADOW_Y })
          .alignItems(HorizontalAlign.Start)

          Column({ space: 10 }) {
            Row() {
              Column({ space: 2 }) {
                Text('药盒余量')
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(AppColors.TEXT)
                Text('打卡一次，自动扣减一次用量；撤销打卡会自动加回。')
                  .fontSize(11)
                  .fontColor(AppColors.MUTED)
                  .lineHeight(17)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
              Text('可选')
                .fontSize(10)
                .fontWeight(FontWeight.Medium)
                .fontColor(AppColors.ACCENT_TEXT)
                .backgroundColor(AppColors.ACCENT_SOFT)
                .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                .borderRadius(10)
            }
            .width('100%')
            .alignItems(VerticalAlign.Top)

            Row({ space: 10 }) {
              TextInput({ placeholder: '例如 14；留空表示暂不统计', text: this.editStockInput })
                .type(InputType.NUMBER_DECIMAL)
                .layoutWeight(1)
                .height(50)
                .fontSize(17)
                .fontWeight(FontWeight.Medium)
                .fontColor(AppColors.TEXT)
                .placeholderColor(AppColors.MUTED)
                .backgroundColor(AppGlass.FIELD_CLEAR)
                .linearGradient(AppGlass.dropField())
                .border({ width: AppGlass.BORDER_WIDTH,
                  color: this.editStockInput.trim().length > 0 && this.parseStockInput() === null ?
                    AppColors.DANGER_EDGE : AppGlass.EDGE_STRONG })
                .borderRadius(AppGlass.CONTROL_RADIUS)
                .padding({ left: 16, right: 16 })
                .maxLength(8)
                .onChange((value: string) => {
                  this.editStockInput = value;
                })
              Text(this.doseUnitFromText(this.editDoseText()))
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor(AppColors.MUTED)
            }
            .width('100%')

            if (this.editStockInput.trim().length > 0 && this.parseStockInput() === null) {
              Text('请输入 0 或正数，最多保留两位小数。')
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(AppColors.DANGER)
                .width('100%')
            } else {
              Row({ space: 8 }) {
                Button('暂不统计')
                  .height(40)
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.editStockInput.trim().length === 0 ? AppColors.PRIMARY_DARK : AppColors.MUTED)
                  .borderRadius(AppGlass.CONTROL_RADIUS)
                  .padding({ left: 14, right: 14 })
                  .backgroundColor(this.editStockInput.trim().length === 0 ? AppGlass.TINT_PRIMARY : AppGlass.TINT)
                  .linearGradient(this.editStockInput.trim().length === 0 ? AppGlass.dropPrimary() : AppGlass.dropNeutral())
                  .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
                  .onClick(() => {
                    this.editStockInput = '';
                  })
                Button('用完了（0）')
                  .height(40)
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.editStockInput.trim() === '0' ? AppColors.DANGER : AppColors.MUTED)
                  .borderRadius(AppGlass.CONTROL_RADIUS)
                  .padding({ left: 14, right: 14 })
                  .backgroundColor(this.editStockInput.trim() === '0' ? AppGlass.TINT_DANGER : AppGlass.TINT)
                  .linearGradient(this.editStockInput.trim() === '0' ? AppGlass.dropDanger() : AppGlass.dropNeutral())
                  .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
                  .onClick(() => {
                    this.editStockInput = '0';
                  })
              }
              .width('100%')
            }
          }
          .width('100%')
          .padding(15)
          .backgroundColor(AppGlass.CARD_CLEAR)
          .linearGradient(AppGlass.dropCard())
          .border({ width: AppGlass.BORDER_WIDTH, color: AppGlass.EDGE_STRONG })
          .borderRadius(AppGlass.CARD_RADIUS)
          .shadow({ radius: 18, color: AppColors.SHADOW, offsetX: 0, offsetY: 7 })
          .alignItems(HorizontalAlign.Start)

          Column({ space: 10 }) {
            Row() {
              Column({ space: 2 }) {
                Text('我的标签')
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(AppColors.TEXT)
                Text('可按病名、疗程或习惯命名，之后在药单里一点就能筛选。')
                  .fontSize(11)
                  .fontColor(AppColors.MUTED)
                  .lineHeight(17)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
              Text('最多 6 个')
                .fontSize(10)
                .fontColor(AppColors.MUTED)
            }
            .width('100%')
            .alignItems(VerticalAlign.Top)

            TextInput({ placeholder: '如：降压药、长期用药（用顿号或逗号分隔）', text: this.editTagsInput })
              .height(50)
              .fontSize(14)
              .fontColor(AppColors.TEXT)
              .placeholderColor(AppColors.MUTED)
              .backgroundColor(AppGlass.FIELD_CLEAR)
              .linearGradient(AppGlass.dropField())
              .border({ width: AppGlass.BORDER_WIDTH, color: AppGlass.EDGE_STRONG })
              .borderRadius(AppGlass.CONTROL_RADIUS)
              .padding({ left: 16, right: 16 })
              .maxLength(80)
              .onChange((value: string) => {
                this.editTagsInput = value;
              })

            if (this.existingTagOptions().length > 0) {
              Text('已有标签 · 点一下选用，再点一下取消')
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(AppColors.MUTED)
                .width('100%')
              Flex({ direction: FlexDirection.Row, wrap: FlexWrap.Wrap }) {
                ForEach(this.existingTagOptions(), (tag: string) => {
                  Button('#' + tag)
                    .height(40)
                    .fontSize(12)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.editTagSelected(tag) ? AppColors.PRIMARY_DARK : AppColors.MUTED)
                    .padding({ left: 14, right: 14 })
                    .margin({ right: 8, bottom: 8 })
                    .borderRadius(AppGlass.CONTROL_RADIUS)
                    .backgroundColor(this.editTagSelected(tag) ? AppGlass.TINT_PRIMARY : AppGlass.TINT)
                    .linearGradient(this.editTagSelected(tag) ? AppGlass.dropPrimary() : AppGlass.dropNeutral())
                    .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
                    .onClick(() => {
                      this.toggleEditTag(tag);
                    })
                }, (tag: string) => tag)
              }
              .width('100%')
            }
          }
          .width('100%')
          .padding(15)
          .backgroundColor(AppGlass.CARD_CLEAR)
          .linearGradient(AppGlass.dropCard())
          .border({ width: AppGlass.BORDER_WIDTH, color: AppGlass.EDGE_STRONG })
          .borderRadius(AppGlass.CARD_RADIUS)
          .shadow({ radius: 18, color: AppColors.SHADOW, offsetX: 0, offsetY: 7 })
          .alignItems(HorizontalAlign.Start)

          Button('保存修改')
            .width('100%')
            .height(50)
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppColors.PRIMARY_DARK)
            .borderRadius(AppGlass.CONTROL_RADIUS)
            .backgroundColor(AppGlass.TINT_PRIMARY)
            .linearGradient(AppGlass.dropPrimary())
            .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
            .onClick(() => {
              this.saveEdit();
            })
          Button('删除这种药')
            .width('100%')
            .height(44)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppColors.DANGER)
            .borderRadius(AppGlass.CONTROL_RADIUS)
            .backgroundColor(AppGlass.TINT_DANGER)
            .linearGradient(AppGlass.dropDanger())
            .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
            .onClick(() => {
              const med: Medication | null = this.editMed();
              if (med !== null) {
                this.askDeleteMed(med);
              }
            })
          Button('取消')
            .width('100%')
            .height(44)
            .fontSize(14)
            .fontColor(AppColors.MUTED)
            .borderRadius(AppGlass.CONTROL_RADIUS)
            .backgroundColor(AppGlass.TINT)
            .linearGradient(AppGlass.dropNeutral())
            .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
            .onClick(() => {
              this.closeEdit();
            })
        }
        .width('100%')
        .padding({ left: 18, right: 18, top: 16, bottom: 28 })
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Color.Transparent)
  }

  @Builder
  SettingsPage() {
    Column() {
      Row({ space: 8 }) {
        Button('‹')
          .type(ButtonType.Circle)
          .borderRadius(AppGlass.CONTROL_RADIUS)
          .width(42)
          .height(42)
          .fontSize(29)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT)
          .backgroundColor(AppGlass.TINT)
          .linearGradient(AppGlass.dropNeutral())
          .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
          .onClick(() => {
            this.showSettings = false;
          })
        Text('设置')
          .fontSize(19)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT)
        Blank()
        Text('v1.0.0')
          .fontSize(12)
          .fontColor(AppColors.MUTED)
      }
      .width('100%')
      .padding({ left: 12, right: 18, top: 8, bottom: 10 })
      .border({ width: { bottom: 1 }, color: AppColors.BORDER })

      Scroll() {
        Column({ space: 16 }) {
          Column({ space: 6 }) {
            Text('AI 服务')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor(AppColors.TEXT)
            Text('填写 DeepSeek Key 后，加药时优先使用在线意图识别，也可在询问页自由提问用药信息；不填仍可用本地规则完成演示。')
              .fontSize(13)
              .fontColor(AppColors.MUTED)
              .lineHeight(20)
            TextInput({
              placeholder: 'sk-...（只保存在本机）',
              text: this.apiKeyInput
            })
              .type(InputType.Password)
              .height(50)
              .fontSize(15)
              .fontColor(AppColors.TEXT)
              .placeholderColor(AppColors.MUTED)
              .backgroundColor(AppGlass.FIELD_CLEAR)
              .linearGradient(AppGlass.dropField())
              .border({ width: AppGlass.BORDER_WIDTH, color: AppGlass.EDGE_STRONG })
              .borderRadius(AppGlass.CONTROL_RADIUS)
              .padding({ left: 16, right: 16 })
              .onChange((value: string) => {
                this.apiKeyInput = value;
              })
            Row({ space: 8 }) {
              Button('保存 Key')
                .layoutWeight(1)
                .height(44)
                .fontSize(14)
                .fontWeight(FontWeight.Bold)
                .fontColor(AppColors.PRIMARY_DARK)
                .borderRadius(AppGlass.CONTROL_RADIUS)
                .backgroundColor(AppGlass.TINT_PRIMARY)
                .linearGradient(AppGlass.dropPrimary())
                .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
                .onClick(() => {
                  this.saveApiKey();
                })
              Button('清除 Key')
                .layoutWeight(1)
                .height(44)
                .fontSize(14)
                .fontColor(AppColors.MUTED)
                .borderRadius(AppGlass.CONTROL_RADIUS)
                .backgroundColor(AppGlass.TINT)
                .linearGradient(AppGlass.dropNeutral())
                .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
                .onClick(() => {
                  this.clearApiKey();
                })
            }
            .width('100%')
            Text('当前：' + (this.apiKey.trim().length > 0 ? '已配置 | 本地保存' : '本地规则模式'))
              .fontSize(12)
              .fontColor(this.apiKey.trim().length > 0 ? AppColors.SUCCESS : AppColors.MUTED)
          }
          .width('100%')
          .padding(16)
          .backgroundColor(AppGlass.CARD_CLEAR)
          .linearGradient(AppGlass.dropCard())
          .border({ width: AppGlass.BORDER_WIDTH, color: AppGlass.EDGE_STRONG })
          .borderRadius(AppGlass.CARD_RADIUS)
          .shadow({ radius: 20, color: AppColors.SHADOW, offsetX: 0, offsetY: 8 })
          .alignItems(HorizontalAlign.Start)

          Column({ space: 6 }) {
            Text('费用与请求边界')
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor(AppColors.TEXT)
            Text('意图识别只发送当前一句与固定短提示；主动提用药问题时才附带药单和当前草稿摘要，不发送整段聊天历史。相同输入会缓存，不做自动重试或循环调用。')
              .fontSize(13)
              .fontColor(AppColors.MUTED)
              .lineHeight(20)
          }
          .width('100%')
          .padding(14)
          .backgroundColor(AppColors.ACCENT_SOFT)
          .borderRadius(20)
          .shadow({ radius: 18, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: 8 })
          .alignItems(HorizontalAlign.Start)

          Column({ space: 7 }) {
            Text('到点提醒如何工作')
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor(AppColors.TEXT)
            Text('系统代理提醒可用时，到点会响铃约 20 秒，并提供“10 分钟后再提醒”，最多延后 3 次；请在服药后打开应用打卡或点“知道了”。')
              .fontSize(13)
              .fontColor(AppColors.MUTED)
              .lineHeight(20)
            Text('若系统暂不允许后台代理提醒，会自动降级为系统通知或应用内提醒。暂停某一种药会立即取消它已排程的提醒。')
              .fontSize(12)
              .fontColor(AppColors.MUTED)
              .lineHeight(19)
          }
          .width('100%')
          .padding(16)
          .backgroundColor(AppGlass.CARD_CLEAR)
          .linearGradient(AppGlass.dropCard())
          .borderRadius(AppGlass.CARD_RADIUS)
          .alignItems(HorizontalAlign.Start)

          Column({ space: 7 }) {
            Text('数据与提醒')
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor(AppColors.TEXT)
            Text('药单、余量、标签和问题只保存在本机。暂停提醒会取消该药的排程并从今日时间轴隐藏；恢复演示数据时会先取消旧排程，再按当前通知权限重新安排提醒。')
              .fontSize(13)
              .fontColor(AppColors.MUTED)
              .lineHeight(20)
            if (!this.showClearConfirm) {
              Button('清除演示数据并取消提醒')
                .width('100%')
                .height(44)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(AppColors.DANGER)
                .borderRadius(AppGlass.CONTROL_RADIUS)
                .backgroundColor(AppGlass.TINT_DANGER)
                .linearGradient(AppGlass.dropDanger())
                .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
                .onClick(() => {
                  this.showClearConfirm = true;
                })
            } else {
              Text('确定要恢复演示数据吗？旧的已排程提醒会先取消，再按当前权限重新安排。')
                .fontSize(13)
                .fontColor(AppColors.DANGER)
                .lineHeight(20)
              Row({ space: 8 }) {
                Button('确认清除')
                  .layoutWeight(1)
                  .height(44)
                  .fontSize(14)
                .fontWeight(FontWeight.Bold)
                .fontColor(AppColors.DANGER)
                .borderRadius(AppGlass.CONTROL_RADIUS)
                  .backgroundColor(AppGlass.TINT_DANGER)
                  .linearGradient(AppGlass.dropDanger())
                  .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
                  .onClick(() => {
                    this.clearDemoData();
                  })
                Button('取消')
                  .layoutWeight(1)
                  .height(44)
                  .fontSize(14)
                  .fontColor(AppColors.MUTED)
                .borderRadius(AppGlass.CONTROL_RADIUS)
                  .backgroundColor(AppGlass.TINT)
                  .linearGradient(AppGlass.dropNeutral())
                  .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
                  .onClick(() => {
                    this.showClearConfirm = false;
                  })
              }
              .width('100%')
            }
          }
          .width('100%')
          .padding(16)
          .backgroundColor(AppGlass.CARD_CLEAR)
          .linearGradient(AppGlass.dropCard())
          .border({ width: AppGlass.BORDER_WIDTH, color: AppGlass.EDGE_STRONG })
          .borderRadius(AppGlass.CARD_RADIUS)
          .shadow({ radius: 20, color: AppColors.SHADOW, offsetX: 0, offsetY: 8 })
          .alignItems(HorizontalAlign.Start)

          Column({ space: 7 }) {
            Text('安全边界')
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor(AppColors.TEXT)
            Text(AppText.DISCLAIMER)
              .fontSize(13)
              .fontColor(AppColors.MUTED)
              .lineHeight(20)
            Text(AppText.DEMO_DATA_NOTE)
              .fontSize(12)
              .fontColor(AppColors.MUTED)
              .lineHeight(19)
          }
          .width('100%')
          .padding(14)
          .backgroundColor(AppGlass.CARD_CLEAR_SOFT)
          .linearGradient(AppGlass.dropCardSoft())
          .borderRadius(20)
          .shadow({ radius: 18, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: 8 })
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .padding({ left: 18, right: 18, top: 16, bottom: 28 })
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Color.Transparent)
  }

  @Builder
  InAppReminderOverlay() {
    Stack({ alignContent: Alignment.Center }) {
      Column({ space: 10 }) {
        Row({ space: 9 }) {
          Text('药')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppColors.ON_PRIMARY)
            .width(34)
            .height(34)
            .textAlign(TextAlign.Center)
            .backgroundColor(AppColors.PRIMARY)
            .borderRadius(11)
          Column({ space: 2 }) {
            Text('药渐康')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(AppGlass.ON_DARK)
            Text('现在 · 到点提醒')
              .fontSize(11)
              .fontColor(AppGlass.ON_DARK_MUTED)
          }
          .alignItems(HorizontalAlign.Start)
          Blank()
        }
        .width('100%')
        Text(this.reminderTitle)
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppGlass.ON_DARK)
          .width('100%')
        Text(this.reminderBody)
          .fontSize(15)
          .fontColor(AppGlass.ON_DARK_MUTED)
          .width('100%')
        Row({ space: 8 }) {
          Button('已服用')
            .layoutWeight(1)
            .height(48)
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppGlass.ON_DARK_PRIMARY)
            .borderRadius(AppGlass.CONTROL_RADIUS)
            .backgroundColor(AppGlass.DIALOG_TINT_PRIMARY)
            .linearGradient(AppGlass.dropPrimary())
            .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
            .onClick(() => {
              this.markReminderTaken();
            })
          Button('10 分钟后')
            .layoutWeight(1)
            .height(48)
            .fontSize(14)
            .fontColor(AppGlass.ON_DARK)
            .borderRadius(AppGlass.CONTROL_RADIUS)
            .backgroundColor(AppGlass.DIALOG_TINT)
            .linearGradient(AppGlass.dropNeutral())
            .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
            .onClick(() => {
              this.dismissInAppReminder();
            })
        }
        .width('100%')
        .margin({ top: 3 })
      }
      .width('88%')
      .padding(18)
      .backgroundColor(AppGlass.DIALOG_DARK)
      .linearGradient(AppGlass.dropDialog())
      .border({ width: AppGlass.BORDER_WIDTH, color: AppGlass.EDGE_STRONG })
      .borderRadius(AppGlass.CARD_RADIUS)
      .shadow({ radius: 32, color: '#66000000', offsetX: 0, offsetY: 16 })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#CC000000')
  }

  @Builder
  DeleteConfirmOverlay() {
    Stack({ alignContent: Alignment.Center }) {
      Column({ space: 12 }) {
        Text('确认删除')
          .fontSize(19)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppGlass.ON_DARK)
          .width('100%')
          .textAlign(TextAlign.Center)
        Text(this.deleteTitle)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppGlass.ON_DARK)
          .textAlign(TextAlign.Center)
          .lineHeight(24)
          .width('100%')
        Text(this.deleteBody)
          .fontSize(13)
          .fontColor(AppGlass.ON_DARK_MUTED)
          .textAlign(TextAlign.Center)
          .lineHeight(20)
          .width('100%')
        Row({ space: 8 }) {
          Button('取消')
            .layoutWeight(1)
            .height(46)
            .fontSize(14)
            .fontColor(AppGlass.ON_DARK)
            .borderRadius(AppGlass.CONTROL_RADIUS)
            .backgroundColor(AppGlass.DIALOG_TINT)
            .linearGradient(AppGlass.dropNeutral())
            .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
            .onClick(() => {
              this.closeDeleteConfirm();
            })
          Button('确认删除')
            .layoutWeight(1)
            .height(46)
            .fontSize(14)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppGlass.ON_DARK_DANGER)
            .borderRadius(AppGlass.CONTROL_RADIUS)
            .backgroundColor(AppGlass.DIALOG_TINT_DANGER)
            .linearGradient(AppGlass.dropDanger())
            .shadow({ radius: AppGlass.CONTROL_SHADOW_RADIUS, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: AppGlass.CONTROL_SHADOW_Y })
            .onClick(() => {
              this.confirmDelete();
            })
        }
        .width('100%')
        .margin({ top: 4 })
      }
      .width('86%')
      .padding(18)
      .backgroundColor(AppGlass.DIALOG_DARK)
      .linearGradient(AppGlass.dropDialog())
      .border({ width: AppGlass.BORDER_WIDTH, color: AppGlass.EDGE_STRONG })
      .borderRadius(AppGlass.CARD_RADIUS)
      .shadow({ radius: 32, color: '#66000000', offsetX: 0, offsetY: 16 })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#CC000000')
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      this.AmbientBackdrop()
      if (!this.showAdd && !this.showSettings && !this.showEdit) {
        this.MainLayout()
      }
      if (this.showAdd) {
        this.AddPage()
      }
      if (this.showEdit) {
        this.EditPage()
      }
      if (this.showSettings) {
        this.SettingsPage()
      }
      if (this.inAppReminderVisible) {
        this.InAppReminderOverlay()
      }
      if (this.confirmDeleteVisible) {
        this.DeleteConfirmOverlay()
      }
    }
    .width('100%')
    .height('100%')
    .linearGradient({ angle: 165, colors: [[AppColors.BG_TOP, 0], [AppColors.BG, 0.48], [AppColors.BG_BOTTOM, 1]] })
  }
}
