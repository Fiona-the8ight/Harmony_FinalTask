import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppColors, AppText } from '../common/Theme';
import {
  AgentReply, ChatItem, DoseSlot, DraftMedication, Medication, StoredState, timeForPeriod
} from '../model/Medication';
import { AgentService } from '../service/AgentService';
import { LocalParser } from '../service/LocalParser';
import { NotificationService } from '../service/NotificationService';
import { PinyinSearch } from '../service/PinyinSearch';
import { StorageService } from '../service/StorageService';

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
      this.med.timing + '|' + this.slot.time + '|' + this.med.source;
  }
}

@Entry
@Component
struct Index {
  @State activeTab: number = 0;
  @State meds: Medication[] = [
    new Medication('amlodipine', '苯磺酸氨氯地平片', '降压药', '1 片', '每天 1 次',
      '饭后', '说明书核对', false, [new DoseSlot('08:00', '早上', true, -1)]),
    new Medication('aspirin', '阿司匹林肠溶片', '抗血小板', '1 片', '每天 1 次',
      '餐前', '说明书核对', false, [new DoseSlot('21:00', '睡前', false, -1)])
  ];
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
  @State userInput: string = '';
  @State whyOpen: boolean = false;
  @State inAppReminderVisible: boolean = false;
  @State reminderMedId: string = '';
  @State reminderSlotIndex: number = 0;
  @State reminderTitle: string = '';
  @State reminderBody: string = '';
  @State demoReminderId: number = -1;
  @State medSearch: string = '';
  @State showEdit: boolean = false;
  @State editMedId: string = '';
  @State editDoseIndex: number = 1;
  @State editDoseUnit: string = '片';
  @State editFrequencyIndex: number = 0;
  @State editFrequency: string = '';
  @State editPeriods: string[] = [];
  @State editTiming: string = '';
  @State confirmDeleteVisible: boolean = false;
  @State deleteMedId: string = '';
  @State deleteSlotIndex: number = -1;
  @State deleteTitle: string = '';
  @State deleteBody: string = '';

  private chatScroller: Scroller = new Scroller();

  aboutToAppear(): void {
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
      this.persistState();
    }
  }

  private persistState(): void {
    const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    StorageService.save(context, new StoredState(this.meds, this.questions, this.apiKey));
  }

  private showToast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message });
  }

  private sortedMeds(): Medication[] {
    const result: Medication[] = this.meds.slice();
    result.sort((left: Medication, right: Medication): number => {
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
      med.source + '|' + slotKeys.join(',');
  }

  private totalDoseCount(): number {
    let count: number = 0;
    for (let i = 0; i < this.meds.length; i++) {
      count += this.meds[i].slots.length;
    }
    return count;
  }

  private completedCount(): number {
    let count: number = 0;
    for (let i = 0; i < this.meds.length; i++) {
      for (let j = 0; j < this.meds[i].slots.length; j++) {
        if (this.meds[i].slots[j].taken) {
          count++;
        }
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
      return '在线 AI · 已核对';
    }
    if (mode === 'fallback') {
      return '网络异常 · 本地核对';
    }
    if (mode === 'online-ready') {
      return '在线 AI 已配置';
    }
    return '本地规则 · 已核对';
  }

  private modeColor(mode: string): string {
    return (mode === 'online' || mode === 'online-ready') ? AppColors.SUCCESS : AppColors.MUTED;
  }

  private toggleSlotTaken(medId: string, slotIndex: number): void {
    let changed: boolean = false;
    let changedName: string = '';
    this.meds = this.meds.map((med: Medication): Medication => {
      if (med.id === medId && slotIndex >= 0 && slotIndex < med.slots.length) {
        changed = true;
        changedName = med.name;
        return med.cloneWithSlotTaken(slotIndex, !med.slots[slotIndex].taken);
      }
      return med;
    });
    if (!changed) {
      return;
    }
    const allDone: boolean = this.completedCount() === this.totalDoseCount();
    if (allDone) {
      NotificationService.cancelPublished(62002);
    }
    this.persistState();
    this.showToast(allDone ? '今天的药都吃完啦，真不错' : '已更新：' + changedName);
  }

  private openAddPage(): void {
    this.showSettings = false;
    this.showEdit = false;
    this.showAdd = true;
    this.addMessages = [
      new ChatItem('ai', '药盒上叫什么名字？像平时说话那样告诉我就行。')
    ];
    this.addStep = 'input';
    this.askField = '';
    this.draft = null;
    this.userInput = '';
    this.whyOpen = false;
    this.agentBusy = false;
    this.agentMode = this.apiKey.trim().length > 0 ? 'online-ready' : 'offline';
    this.scrollChatToBottom();
  }

  private closeAddPage(): void {
    this.showAdd = false;
    this.agentBusy = false;
  }

  private scrollChatToBottom(): void {
    setTimeout(() => {
      this.chatScroller.scrollEdge(Edge.Bottom);
    }, 80);
  }

  private sendUserInput(): void {
    if (this.addStep === 'askField') {
      this.answerQuick(this.userInput);
    } else {
      this.sendText(this.userInput);
    }
  }

  private async sendText(text: string): Promise<void> {
    const input: string = text.trim();
    if (input.length === 0) {
      this.showToast('先说说想加什么药');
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
    this.addStep = 'thinking';
    this.askField = '';
    const reply: AgentReply = AgentService.answerField(this.draft, field, answer, this.meds, this.agentMode);
    this.applyReply(reply);
    this.agentBusy = false;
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
    const nextSlots: DoseSlot[] = [];
    for (let i = 0; i < med.slots.length; i++) {
      const slot: DoseSlot = med.slots[i];
      let reminderId: number = slot.reminderId;
      try {
        const scheduled: number = await NotificationService.scheduleDailyReminder(med, slot);
        if (scheduled > 0) {
          reminderId = scheduled;
        }
      } catch (error) {
        // 用户尚未开启通知时静默失败；点击“提醒”时会再次申请并给出应用内兜底。
      }
      nextSlots.push(new DoseSlot(slot.time, slot.period, slot.taken, reminderId));
    }
    this.meds = this.meds.map((item: Medication): Medication =>
      item.id === med.id ? item.cloneWithSlots(nextSlots) : item);
    this.persistState();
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
    this.showToast('已恢复演示数据，并取消已排程的提醒');
  }

  private defaultMeds(): Medication[] {
    return [
      new Medication('amlodipine', '苯磺酸氨氯地平片', '降压药', '1 片', '每天 1 次',
        '饭后', '说明书核对', false, [new DoseSlot('08:00', '早上', true, -1)]),
      new Medication('aspirin', '阿司匹林肠溶片', '抗血小板', '1 片', '每天 1 次',
        '餐前', '说明书核对', false, [new DoseSlot('21:00', '睡前', false, -1)])
    ];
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

  private markReminderTaken(): void {
    this.toggleSlotTaken(this.reminderMedId, this.reminderSlotIndex);
    this.inAppReminderVisible = false;
  }

  private dismissInAppReminder(): void {
    this.inAppReminderVisible = false;
    this.showToast('好的，稍后再提醒您');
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
      return '直接说，比如：999 感冒灵，一天三次';
    }
    if (this.addStep === 'askField') {
      return '也可以打字：1 袋 / 一日两次 / 早上、中午、晚上';
    }
    return '点上面的选项就行';
  }

  private composerEnabled(): boolean {
    return (this.addStep === 'input' || this.addStep === 'askField') && !this.agentBusy;
  }

  private filteredMeds(): Medication[] {
    const query: string = this.medSearch.trim();
    if (query.length === 0) {
      return this.sortedMeds();
    }
    return this.sortedMeds().filter((med: Medication): boolean => {
      return PinyinSearch.matches(med.name, query) || PinyinSearch.matches(med.shortName, query);
    });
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
    this.meds = this.meds.map((item: Medication): Medication => item.id === med.id ? updated : item);
    this.persistState();
    this.scheduleDailyForMed(updated);
    this.showEdit = false;
    this.showToast('已保存修改，提醒时间已更新');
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
    .backgroundColor(AppColors.BG)
  }

  @Builder
  BrandHeader() {
    Row({ space: 10 }) {
      Text('药')
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor(AppColors.ON_PRIMARY)
        .width(40)
        .height(40)
        .textAlign(TextAlign.Center)
        .backgroundColor(AppColors.PRIMARY)
        .borderRadius(13)
      Column({ space: 1 }) {
        Text('别吃错')
          .fontSize(21)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT)
        Text('每一步都帮您核对')
          .fontSize(12)
          .fontColor(AppColors.MUTED)
      }
      .alignItems(HorizontalAlign.Start)
      Blank()
      Button('设置')
        .fontSize(13)
        .fontColor(AppColors.MUTED)
        .backgroundColor(AppColors.SURFACE_2)
        .height(38)
        .padding({ left: 12, right: 12 })
        .borderRadius(12)
        .onClick(() => {
          this.openSettings();
        })
      Button('提醒')
        .fontSize(13)
        .fontColor(AppColors.PRIMARY)
        .backgroundColor(AppColors.SURFACE)
        .border({ width: 1, color: AppColors.BORDER })
        .height(38)
        .padding({ left: 12, right: 12 })
        .borderRadius(12)
        .onClick(() => {
          this.triggerDemoReminder();
        })
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 10, bottom: 10 })
  }

  @Builder
  HomePage() {
    Scroll() {
      Column({ space: 16 }) {
        Column({ space: 4 }) {
          Text(this.todayText)
            .fontSize(13)
            .fontColor(AppColors.MUTED)
          Text('今天要吃的药')
            .fontSize(28)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppColors.TEXT)
          Stack({ alignContent: Alignment.Start }) {
            Row()
              .width('100%')
              .height(8)
              .backgroundColor(AppColors.SURFACE_2)
              .borderRadius(4)
            Row()
              .width(this.progressWidth())
              .height(8)
              .backgroundColor(AppColors.PRIMARY)
              .borderRadius(4)
          }
          .width('100%')
          .height(8)
          .margin({ top: 10 })
          Text('已完成 ' + this.completedCount().toString() + ' / ' + this.totalDoseCount().toString())
            .fontSize(13)
            .fontColor(AppColors.MUTED)
          Text(this.completedCount() === this.totalDoseCount() ?
            '今天的药都按时吃完啦，真不错。' :
            '还有 ' + (this.totalDoseCount() - this.completedCount()).toString() + ' 次药没吃，别着急，到点会提醒您。')
            .fontSize(14)
            .fontColor(AppColors.MUTED)
            .lineHeight(21)
            .margin({ top: 3 })
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')

        Column({ space: 14 }) {
          ForEach(this.timelineEntries(), (entry: DoseEntry) => {
            this.DoseRow(entry)
          }, (entry: DoseEntry) => entry.key())
        }
        .width('100%')

        Column({ space: 10 }) {
          Button('＋ 加一种药')
            .width('100%')
            .height(56)
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppColors.ON_PRIMARY)
            .backgroundColor(AppColors.PRIMARY)
            .borderRadius(18)
            .onClick(() => {
              this.openAddPage();
            })
          Button('这几种药能一起吃吗？')
            .width('100%')
            .height(48)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppColors.PRIMARY)
            .backgroundColor(AppColors.PRIMARY_SOFT)
            .borderRadius(15)
            .onClick(() => {
              this.startComboQuestion();
            })
        }
        .width('100%')
        .margin({ top: 2 })

        if (this.questions.length > 0) {
          Column({ space: 8 }) {
            Row({ space: 7 }) {
              Text('!')
                .fontSize(14)
                .fontWeight(FontWeight.Bold)
                .fontColor(AppColors.WARN)
              Text('要问医生或药师的事')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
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
          .padding(14)
          .alignItems(HorizontalAlign.Start)
          .backgroundColor(AppColors.WARN_BG)
          .border({ width: 1, color: AppColors.BORDER })
          .borderRadius(18)
        }

        Text(AppText.DISCLAIMER)
          .fontSize(12)
          .fontColor(AppColors.MUTED)
          .textAlign(TextAlign.Center)
          .lineHeight(19)
          .width('100%')
          .margin({ top: 2 })
      }
      .width('100%')
      .padding({ left: 20, right: 20, bottom: 24 })
      .alignItems(HorizontalAlign.Start)
    }
    .layoutWeight(1)
    .width('100%')
    .scrollBar(BarState.Off)
  }

  @Builder
  DoseRow(entry: DoseEntry) {
    Row({ space: 10 }) {
      Column({ space: 3 }) {
        Text(entry.slot.time)
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(entry.slot.taken ? AppColors.MUTED : AppColors.TEXT)
        Text(entry.slot.period)
          .fontSize(12)
          .fontColor(AppColors.MUTED)
      }
      .width(62)
      .alignItems(HorizontalAlign.End)

      Column({ space: 4 }) {
        if (this.nextEntryKey() === entry.key()) {
          Text('下一次')
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppColors.ACCENT_TEXT)
            .backgroundColor(AppColors.ACCENT_SOFT)
            .padding({ left: 8, right: 8, top: 2, bottom: 2 })
            .borderRadius(12)
        }
        Text(entry.med.name)
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor(entry.slot.taken ? AppColors.MUTED : AppColors.TEXT)
          .width('100%')
        Text(entry.med.dose + ' · ' + entry.med.frequency + ' · ' + entry.med.timing)
          .fontSize(13)
          .fontColor(AppColors.MUTED)
          .width('100%')
        if (entry.med.custom) {
          Text('医生特别交代 · 已确认')
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppColors.ACCENT_TEXT)
            .backgroundColor(AppColors.ACCENT_SOFT)
            .padding({ left: 8, right: 8, top: 2, bottom: 2 })
            .borderRadius(10)
        } else if (entry.med.aiReference) {
          Text('AI参考 · 已对照药盒')
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppColors.ACCENT_TEXT)
            .backgroundColor(AppColors.ACCENT_SOFT)
            .padding({ left: 8, right: 8, top: 2, bottom: 2 })
            .borderRadius(10)
        }
        Row({ space: 8 }) {
          Button('修改')
            .height(28)
            .fontSize(11)
            .fontColor(AppColors.PRIMARY)
            .backgroundColor(AppColors.PRIMARY_SOFT)
            .padding({ left: 10, right: 10 })
            .borderRadius(9)
            .onClick(() => {
              this.openEditMed(entry.med);
            })
          Button('删除')
            .height(28)
            .fontSize(11)
            .fontColor(AppColors.DANGER)
            .backgroundColor(AppColors.DANGER_BG)
            .padding({ left: 10, right: 10 })
            .borderRadius(9)
            .onClick(() => {
              this.askDeleteSlot(entry);
            })
        }
        .margin({ top: 2 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Column({ space: 3 }) {
        Button(entry.slot.taken ? '✓' : '')
          .type(ButtonType.Circle)
          .width(44)
          .height(44)
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor(entry.slot.taken ? AppColors.ON_PRIMARY : AppColors.PRIMARY)
          .backgroundColor(entry.slot.taken ? AppColors.PRIMARY : Color.Transparent)
          .border({ width: 2, color: AppColors.PRIMARY })
          .onClick(() => {
            this.toggleSlotTaken(entry.med.id, entry.slotIndex);
          })
        Text(entry.slot.taken ? '已服用' : '打卡')
          .fontSize(11)
          .fontColor(entry.slot.taken ? AppColors.MUTED : AppColors.PRIMARY)
      }
      .width(50)
      .alignItems(HorizontalAlign.Center)
    }
    .width('100%')
    .padding(14)
    .backgroundColor(entry.slot.taken ? AppColors.SURFACE_2 : AppColors.SURFACE)
    .border({
      width: this.nextEntryKey() === entry.key() ? 2 : 1,
      color: this.nextEntryKey() === entry.key() ? AppColors.PRIMARY : AppColors.BORDER
    })
    .borderRadius(20)
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  MedsPage() {
    Scroll() {
      Column({ space: 14 }) {
        Column({ space: 4 }) {
          Text('共 ' + this.meds.length.toString() + ' 种药')
            .fontSize(13)
            .fontColor(AppColors.MUTED)
          Text('我的药单')
            .fontSize(28)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppColors.TEXT)
          Text('每一条都按演示说明书核对过；要改用法，会再问您一次。')
            .fontSize(14)
            .fontColor(AppColors.MUTED)
            .lineHeight(21)
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')

        TextInput({ placeholder: '搜索药名或首字母，比如：蒲地蓝、pdl', text: this.medSearch })
          .width('100%')
          .height(48)
          .fontSize(14)
          .fontColor(AppColors.TEXT)
          .backgroundColor(AppColors.SURFACE)
          .border({ width: 1, color: AppColors.BORDER })
          .borderRadius(16)
          .padding({ left: 14, right: 14 })
          .onChange((value: string) => {
            this.medSearch = value;
          })

        ForEach(this.filteredMeds(), (med: Medication) => {
          Column({ space: 10 }) {
            Row({ space: 12 }) {
              Text('药')
                .fontSize(16)
                .fontWeight(FontWeight.Bold)
                .fontColor(AppColors.PRIMARY)
                .width(42)
                .height(42)
                .textAlign(TextAlign.Center)
                .backgroundColor(AppColors.PRIMARY_SOFT)
                .borderRadius(14)
              Column({ space: 3 }) {
                Text(med.name)
                  .fontSize(17)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(AppColors.TEXT)
                Text('每次 ' + med.dose + ' · ' + med.timing)
                  .fontSize(13)
                  .fontColor(AppColors.MUTED)
                Text(this.medScheduleText(med) + ' · ' + med.frequency)
                  .fontSize(13)
                  .fontColor(AppColors.MUTED)
                Text('首字母：' + this.medInitials(med))
                  .fontSize(11)
                  .fontColor(AppColors.MUTED)
                Text(this.medSourceTag(med))
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor((med.custom || med.aiReference) ? AppColors.ACCENT_TEXT : AppColors.SUCCESS)
                  .backgroundColor((med.custom || med.aiReference) ? AppColors.ACCENT_SOFT : AppColors.SUCCESS_BG)
                  .padding({ left: 8, right: 8, top: 2, bottom: 2 })
                  .borderRadius(10)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
            }
            .width('100%')
            Row({ space: 10 }) {
              Button('编辑')
                .layoutWeight(1)
                .height(38)
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(AppColors.PRIMARY)
                .backgroundColor(AppColors.PRIMARY_SOFT)
                .borderRadius(12)
                .onClick(() => {
                  this.openEditMed(med);
                })
              Button('删除')
                .layoutWeight(1)
                .height(38)
                .fontSize(13)
                .fontColor(AppColors.DANGER)
                .backgroundColor(AppColors.DANGER_BG)
                .borderRadius(12)
                .onClick(() => {
                  this.askDeleteMed(med);
                })
            }
            .width('100%')
          }
          .width('100%')
          .padding(14)
          .backgroundColor(AppColors.SURFACE)
          .border({ width: 1, color: AppColors.BORDER })
          .borderRadius(20)
        }, (med: Medication) => this.medRenderKey(med))

        if (this.filteredMeds().length === 0) {
          Text('没有找到相关药物，换个药名或首字母试试。')
            .fontSize(14)
            .fontColor(AppColors.MUTED)
            .width('100%')
            .textAlign(TextAlign.Center)
            .padding({ top: 20, bottom: 20 })
        }

        Text(AppText.DEMO_DATA_NOTE)
          .fontSize(12)
          .fontColor(AppColors.MUTED)
          .lineHeight(19)
          .width('100%')
        Text(AppText.DISCLAIMER)
          .fontSize(12)
          .fontColor(AppColors.MUTED)
          .lineHeight(19)
          .textAlign(TextAlign.Center)
          .width('100%')
      }
      .width('100%')
      .padding({ left: 20, right: 20, bottom: 24 })
      .alignItems(HorizontalAlign.Start)
    }
    .layoutWeight(1)
    .width('100%')
    .scrollBar(BarState.Off)
  }

  @Builder
  BottomNav() {
    Column() {
      Divider()
        .strokeWidth(1)
        .color(AppColors.BORDER)
      Row() {
        this.NavButton(0, '今日')
        this.NavButton(1, '药单')
      }
      .width('100%')
      .height(66)
      .justifyContent(FlexAlign.SpaceAround)
      .backgroundColor(AppColors.SURFACE)
    }
    .width('100%')
    .backgroundColor(AppColors.SURFACE)
  }

  @Builder
  NavButton(tab: number, label: string) {
    Button(label)
      .width(118)
      .height(44)
      .fontSize(15)
      .fontWeight(this.activeTab === tab ? FontWeight.Bold : FontWeight.Medium)
      .fontColor(this.activeTab === tab ? AppColors.PRIMARY : AppColors.MUTED)
      .backgroundColor(this.activeTab === tab ? AppColors.PRIMARY_SOFT : Color.Transparent)
      .borderRadius(14)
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
          .width(44)
          .height(44)
          .fontSize(30)
          .fontColor(AppColors.TEXT)
          .backgroundColor(Color.Transparent)
          .onClick(() => {
            this.closeAddPage();
          })
        Column({ space: 1 }) {
          Text('加一种药')
            .fontSize(19)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppColors.TEXT)
          Text('您来说，我帮您核对')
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
              Text('正在理解，并按内置说明书核对…')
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
    .backgroundColor(AppColors.BG)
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
        .backgroundColor(AppColors.SURFACE)
        .border({ width: 1, color: AppColors.BORDER })
        .borderRadius({ topLeft: 4, topRight: 18, bottomLeft: 18, bottomRight: 18 })
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
    } else {
      Row() {
        Blank()
        Text(item.text)
          .fontSize(15)
          .fontColor(AppColors.ON_PRIMARY)
          .lineHeight(23)
          .padding(12)
          .backgroundColor(AppColors.PRIMARY)
          .borderRadius({ topLeft: 18, topRight: 4, bottomLeft: 18, bottomRight: 18 })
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
        Text('不知道怎么说？点一句试试：')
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
            this.QuickText('每天 1 次')
            this.QuickText('每天 2 次')
            this.QuickText('每天 3 次')
            this.QuickText('每天 4 次')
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
    }
    .width('100%')
    .padding({ top: 4 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  QuickText(value: string) {
    Button(value)
      .height(40)
      .fontSize(13)
      .fontColor(AppColors.TEXT)
      .backgroundColor(AppColors.SURFACE)
      .border({ width: 1, color: AppColors.BORDER })
      .borderRadius(20)
      .padding({ left: 12, right: 12 })
      .margin({ right: 8, bottom: 8 })
      .enabled(!this.agentBusy)
      .onClick(() => {
        if (this.addStep === 'askField') {
          this.answerQuick(value);
        } else {
          this.sendText(value);
        }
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
        .backgroundColor(AppColors.SURFACE)
        .border({ width: 1, color: AppColors.BORDER })
        .borderRadius(25)
        .padding({ left: 16, right: 16 })
        .enabled(this.composerEnabled())
        .onChange((value: string) => {
          this.userInput = value;
        })
        .onSubmit(() => {
          this.sendUserInput();
        })
      Button('发送')
        .width(76)
        .height(50)
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor(AppColors.ON_PRIMARY)
        .backgroundColor(AppColors.PRIMARY)
        .borderRadius(25)
        .enabled(this.composerEnabled())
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
        .border({ width: 1, color: AppColors.ACCENT })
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
        .border({ width: 1, color: AppColors.BORDER })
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
        .fontWeight(FontWeight.Medium)
        .fontColor(AppColors.ON_PRIMARY)
        .backgroundColor(AppColors.PRIMARY)
        .borderRadius(14)
        .onClick(() => {
          this.useGuide();
        })
      Button('医生特别交代过')
        .width('100%')
        .height(44)
        .fontSize(14)
        .fontColor(AppColors.WARN)
        .backgroundColor(Color.Transparent)
        .border({ width: 1, color: AppColors.ACCENT })
        .borderRadius(14)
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
    .backgroundColor(AppColors.ACCENT_SOFT)
    .border({ width: 1, color: AppColors.ACCENT })
    .borderRadius(20)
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
        .fontWeight(FontWeight.Medium)
        .fontColor(AppColors.ON_PRIMARY)
        .backgroundColor(AppColors.PRIMARY)
        .borderRadius(14)
        .onClick(() => {
          this.askDoctorInstead();
        })
      Button('我对照过了，就按医生说的记')
        .width('100%')
        .height(44)
        .fontSize(14)
        .fontColor(AppColors.DANGER)
        .backgroundColor(Color.Transparent)
        .border({ width: 1, color: AppColors.DANGER })
        .borderRadius(14)
        .onClick(() => {
          this.confirmDoctorUse();
        })
    }
    .width('100%')
    .padding(14)
    .backgroundColor(AppColors.DANGER_BG)
    .border({ width: 1, color: AppColors.DANGER })
    .borderRadius(20)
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
      .backgroundColor(AppColors.SURFACE_2)
      .borderRadius(14)

      if (this.draftAiReference()) {
        Text('该药不在内置演示库，以上内容由 AI 参考公开说明书常识整理，可能有误。请拿药盒核对剂量、频次和禁忌后再保存。')
          .fontSize(12)
          .fontColor(AppColors.ACCENT_TEXT)
          .lineHeight(18)
          .width('100%')
          .padding(10)
          .backgroundColor(AppColors.ACCENT_SOFT)
          .border({ width: 1, color: AppColors.ACCENT })
          .borderRadius(12)
      }

      Button(this.draftAiReference() ? '我已对照药盒，确认加入' : '对的，加入今天的药')
        .width('100%')
        .height(48)
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor(AppColors.ON_PRIMARY)
        .backgroundColor(AppColors.PRIMARY)
        .borderRadius(14)
        .onClick(() => {
          this.confirmAdd();
        })
      Button('先不加')
        .width('100%')
        .height(42)
        .fontSize(14)
        .fontColor(AppColors.MUTED)
        .backgroundColor(Color.Transparent)
        .border({ width: 1, color: AppColors.BORDER })
        .borderRadius(14)
        .onClick(() => {
          this.cancelAdd();
        })
    }
    .width('100%')
    .padding(14)
    .backgroundColor(AppColors.SURFACE)
    .border({ width: 2, color: AppColors.PRIMARY })
    .borderRadius(20)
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
          .backgroundColor(AppColors.SURFACE)
          .border({ width: 1, color: AppColors.BORDER })
          .borderRadius(12)
      }
      Button('先不吃，问问医生')
        .width('100%')
        .height(48)
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor(AppColors.ON_PRIMARY)
        .backgroundColor(AppColors.PRIMARY)
        .borderRadius(14)
        .onClick(() => {
          this.riskDecline();
        })
      Button(this.whyOpen ? '收起依据' : '看看为什么')
        .width('100%')
        .height(42)
        .fontSize(14)
        .fontColor(AppColors.DANGER)
        .backgroundColor(Color.Transparent)
        .border({ width: 1, color: AppColors.DANGER })
        .borderRadius(14)
        .onClick(() => {
          this.toggleWhy();
        })
    }
    .width('100%')
    .padding(14)
    .backgroundColor(AppColors.DANGER_BG)
    .border({ width: 1, color: AppColors.DANGER })
    .borderRadius(20)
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
        .fontColor(AppColors.PRIMARY)
        .backgroundColor(AppColors.PRIMARY_SOFT)
        .borderRadius(14)
        .onClick(() => {
          this.ackAlready();
        })
    }
    .width('100%')
    .padding(14)
    .backgroundColor(AppColors.SURFACE)
    .border({ width: 1, color: AppColors.BORDER })
    .borderRadius(20)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  DoneAction() {
    Button('回首页看看')
      .width('100%')
      .height(46)
      .fontSize(15)
      .fontWeight(FontWeight.Medium)
      .fontColor(AppColors.ON_PRIMARY)
      .backgroundColor(AppColors.PRIMARY)
      .borderRadius(14)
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
          .width(44)
          .height(44)
          .fontSize(30)
          .fontColor(AppColors.TEXT)
          .backgroundColor(Color.Transparent)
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
          .backgroundColor(AppColors.SURFACE)
          .border({ width: 1, color: AppColors.BORDER })
          .borderRadius(18)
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
              .backgroundColor(AppColors.SURFACE_2)
              .borderRadius(16)

              Column({ space: 7 }) {
                Text('单位（自己填）')
                  .fontSize(12)
                  .fontColor(AppColors.MUTED)
                  .width('100%')
                TextInput({ placeholder: '如：片、袋、支、毫升', text: this.editDoseUnit })
                  .width('100%')
                  .height(48)
                  .fontSize(16)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(AppColors.TEXT)
                  .backgroundColor(AppColors.SURFACE)
                  .border({ width: 1, color: AppColors.BORDER })
                  .borderRadius(14)
                  .padding({ left: 12, right: 12 })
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
          .backgroundColor(AppColors.SURFACE)
          .border({ width: 1, color: AppColors.BORDER })
          .borderRadius(18)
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
          .backgroundColor(AppColors.SURFACE)
          .border({ width: 1, color: AppColors.BORDER })
          .borderRadius(18)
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
                  .height(40)
                  .fontSize(13)
                  .fontColor(this.isEditPeriodsMatch(option) ? AppColors.ON_PRIMARY : AppColors.TEXT)
                  .backgroundColor(this.isEditPeriodsMatch(option) ? AppColors.PRIMARY : AppColors.SURFACE)
                  .border({ width: 1, color: this.isEditPeriodsMatch(option) ? AppColors.PRIMARY : AppColors.BORDER })
                  .padding({ left: 12, right: 12 })
                  .margin({ right: 8, bottom: 8 })
                  .borderRadius(20)
                  .onClick(() => {
                    this.selectEditPeriod(option);
                  })
              }, (option: string) => option)
            }
            .width('100%')
          }
          .width('100%')
          .padding(14)
          .backgroundColor(AppColors.SURFACE)
          .border({ width: 1, color: AppColors.BORDER })
          .borderRadius(18)
          .alignItems(HorizontalAlign.Start)

          Column({ space: 8 }) {
            Text('饭前还是饭后')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(AppColors.TEXT)
            Flex({ direction: FlexDirection.Row, wrap: FlexWrap.Wrap }) {
              ForEach(['饭前', '饭后', '随餐', '未特别交代'], (timing: string) => {
                Button(timing)
                  .height(40)
                  .fontSize(13)
                  .fontColor(this.editTiming === timing ? AppColors.ON_PRIMARY : AppColors.TEXT)
                  .backgroundColor(this.editTiming === timing ? AppColors.PRIMARY : AppColors.SURFACE)
                  .border({ width: 1, color: this.editTiming === timing ? AppColors.PRIMARY : AppColors.BORDER })
                  .padding({ left: 12, right: 12 })
                  .margin({ right: 8, bottom: 8 })
                  .borderRadius(20)
                  .onClick(() => {
                    this.editTiming = timing;
                  })
              }, (timing: string) => timing)
            }
            .width('100%')
          }
          .width('100%')
          .padding(14)
          .backgroundColor(AppColors.SURFACE)
          .border({ width: 1, color: AppColors.BORDER })
          .borderRadius(18)
          .alignItems(HorizontalAlign.Start)

          Button('保存修改')
            .width('100%')
            .height(50)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppColors.ON_PRIMARY)
            .backgroundColor(AppColors.PRIMARY)
            .borderRadius(16)
            .onClick(() => {
              this.saveEdit();
            })
          Button('删除这种药')
            .width('100%')
            .height(44)
            .fontSize(14)
            .fontColor(AppColors.DANGER)
            .backgroundColor(AppColors.DANGER_BG)
            .borderRadius(14)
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
            .backgroundColor(Color.Transparent)
            .border({ width: 1, color: AppColors.BORDER })
            .borderRadius(14)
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
    .backgroundColor(AppColors.BG)
  }

  @Builder
  SettingsPage() {
    Column() {
      Row({ space: 8 }) {
        Button('‹')
          .type(ButtonType.Circle)
          .width(44)
          .height(44)
          .fontSize(30)
          .fontColor(AppColors.TEXT)
          .backgroundColor(Color.Transparent)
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
            Text('填写 DeepSeek Key 后，联调时会优先使用在线意图识别；不填也能用本地规则完成全部演示。')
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
              .backgroundColor(AppColors.SURFACE)
              .border({ width: 1, color: AppColors.BORDER })
              .borderRadius(14)
              .padding({ left: 14, right: 14 })
              .onChange((value: string) => {
                this.apiKeyInput = value;
              })
            Row({ space: 8 }) {
              Button('保存 Key')
                .layoutWeight(1)
                .height(44)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(AppColors.ON_PRIMARY)
                .backgroundColor(AppColors.PRIMARY)
                .borderRadius(14)
                .onClick(() => {
                  this.saveApiKey();
                })
              Button('清除 Key')
                .layoutWeight(1)
                .height(44)
                .fontSize(14)
                .fontColor(AppColors.MUTED)
                .backgroundColor(AppColors.SURFACE_2)
                .borderRadius(14)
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
          .padding(14)
          .backgroundColor(AppColors.SURFACE)
          .border({ width: 1, color: AppColors.BORDER })
          .borderRadius(20)
          .alignItems(HorizontalAlign.Start)

          Column({ space: 6 }) {
            Text('费用与请求边界')
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor(AppColors.TEXT)
            Text('本应用每次只发送当前一句输入和固定的短提示，不会把整段聊天历史都发上去；输出上限 420 tokens，相同输入会命中内存缓存，不做自动重试或循环调用。')
              .fontSize(13)
              .fontColor(AppColors.MUTED)
              .lineHeight(20)
          }
          .width('100%')
          .padding(14)
          .backgroundColor(AppColors.ACCENT_SOFT)
          .border({ width: 1, color: AppColors.ACCENT })
          .borderRadius(20)
          .alignItems(HorizontalAlign.Start)

          Column({ space: 7 }) {
            Text('数据与提醒')
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor(AppColors.TEXT)
            Text('药单和问题只保存在本机。清除演示数据时，会同时取消已经排程的系统提醒。')
              .fontSize(13)
              .fontColor(AppColors.MUTED)
              .lineHeight(20)
            if (!this.showClearConfirm) {
              Button('清除演示数据并取消提醒')
                .width('100%')
                .height(44)
                .fontSize(14)
                .fontColor(AppColors.DANGER)
                .backgroundColor(AppColors.DANGER_BG)
                .borderRadius(14)
                .onClick(() => {
                  this.showClearConfirm = true;
                })
            } else {
              Text('确定要恢复演示数据吗？已排程的提醒也会一起取消。')
                .fontSize(13)
                .fontColor(AppColors.DANGER)
                .lineHeight(20)
              Row({ space: 8 }) {
                Button('确认清除')
                  .layoutWeight(1)
                  .height(44)
                  .fontSize(14)
                  .fontColor(AppColors.ON_PRIMARY)
                  .backgroundColor(AppColors.DANGER)
                  .borderRadius(14)
                  .onClick(() => {
                    this.clearDemoData();
                  })
                Button('取消')
                  .layoutWeight(1)
                  .height(44)
                  .fontSize(14)
                  .fontColor(AppColors.MUTED)
                  .backgroundColor(AppColors.SURFACE_2)
                  .borderRadius(14)
                  .onClick(() => {
                    this.showClearConfirm = false;
                  })
              }
              .width('100%')
            }
          }
          .width('100%')
          .padding(14)
          .backgroundColor(AppColors.SURFACE)
          .border({ width: 1, color: AppColors.BORDER })
          .borderRadius(20)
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
          .backgroundColor(AppColors.INFO_BG)
          .border({ width: 1, color: AppColors.BORDER })
          .borderRadius(20)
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
    .backgroundColor(AppColors.BG)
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
            Text('别吃错')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(AppColors.TEXT)
            Text('现在 · 到点提醒')
              .fontSize(11)
              .fontColor(AppColors.MUTED)
          }
          .alignItems(HorizontalAlign.Start)
          Blank()
        }
        .width('100%')
        Text(this.reminderTitle)
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT)
          .width('100%')
        Text(this.reminderBody)
          .fontSize(15)
          .fontColor(AppColors.MUTED)
          .width('100%')
        Row({ space: 8 }) {
          Button('已服用')
            .layoutWeight(1)
            .height(48)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppColors.ON_PRIMARY)
            .backgroundColor(AppColors.PRIMARY)
            .borderRadius(14)
            .onClick(() => {
              this.markReminderTaken();
            })
          Button('稍后提醒')
            .layoutWeight(1)
            .height(48)
            .fontSize(14)
            .fontColor(AppColors.TEXT)
            .backgroundColor(AppColors.SURFACE_2)
            .borderRadius(14)
            .onClick(() => {
              this.dismissInAppReminder();
            })
        }
        .width('100%')
        .margin({ top: 3 })
      }
      .width('88%')
      .padding(18)
      .backgroundColor(AppColors.SURFACE)
      .borderRadius(24)
      .shadow({ radius: 24, color: '#33000000', offsetX: 0, offsetY: 12 })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#66000000')
  }

  @Builder
  DeleteConfirmOverlay() {
    Stack({ alignContent: Alignment.Center }) {
      Column({ space: 12 }) {
        Text('确认删除')
          .fontSize(19)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT)
          .width('100%')
          .textAlign(TextAlign.Center)
        Text(this.deleteTitle)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppColors.TEXT)
          .textAlign(TextAlign.Center)
          .lineHeight(24)
          .width('100%')
        Text(this.deleteBody)
          .fontSize(13)
          .fontColor(AppColors.MUTED)
          .textAlign(TextAlign.Center)
          .lineHeight(20)
          .width('100%')
        Row({ space: 8 }) {
          Button('取消')
            .layoutWeight(1)
            .height(46)
            .fontSize(14)
            .fontColor(AppColors.TEXT)
            .backgroundColor(AppColors.SURFACE_2)
            .borderRadius(14)
            .onClick(() => {
              this.closeDeleteConfirm();
            })
          Button('确认删除')
            .layoutWeight(1)
            .height(46)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppColors.ON_PRIMARY)
            .backgroundColor(AppColors.DANGER)
            .borderRadius(14)
            .onClick(() => {
              this.confirmDelete();
            })
        }
        .width('100%')
        .margin({ top: 4 })
      }
      .width('86%')
      .padding(18)
      .backgroundColor(AppColors.SURFACE)
      .borderRadius(24)
      .shadow({ radius: 24, color: '#33000000', offsetX: 0, offsetY: 12 })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#66000000')
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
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
    .backgroundColor(AppColors.BG)
  }
}
