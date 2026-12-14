import { notificationManager } from '@kit.NotificationKit';
import { reminderAgentManager } from '@kit.BackgroundTasksKit';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { DoseSlot, Medication } from '../model/Medication';

export class NotificationService {
  private static dailyNotificationSeed: number = 63000;

  static async ensurePermission(context: common.UIAbilityContext): Promise<boolean> {
    try {
      await notificationManager.requestEnableNotification(context);
      return true;
    } catch (error) {
      hilog.error(0x0000, 'BieCuoCuo', 'requestEnableNotification failed: %{public}s', JSON.stringify(error));
      return false;
    }
  }

  static async publishNow(med: Medication, slot: DoseSlot, notificationId: number): Promise<number> {
    try {
      await notificationManager.addSlot(notificationManager.SlotType.SOCIAL_COMMUNICATION);
    } catch (slotError) {
      // 已存在同类型槽位时会返回错误，直接继续发布即可。
    }
    const request: notificationManager.NotificationRequest = {
      id: notificationId,
      notificationSlotType: notificationManager.SlotType.SOCIAL_COMMUNICATION,
      content: {
        notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
        normal: {
          title: '该吃' + slot.period + '的药了',
          text: med.name + ' · ' + med.dose + ' · ' + med.timing,
          additionalText: '打开「别吃错」完成打卡'
        }
      }
    };
    await notificationManager.publish(request);
    return notificationId;
  }

  static async cancelPublished(notificationId: number): Promise<void> {
    if (notificationId <= 0) {
      return;
    }
    try {
      await notificationManager.cancel(notificationId);
    } catch (error) {
      // 通知已经被用户清理时忽略取消失败。
    }
  }

  static async scheduleDemoReminder(med: Medication, slot: DoseSlot, seconds: number): Promise<number> {
    const buttons: [reminderAgentManager.ActionButton, reminderAgentManager.ActionButton] = [
      {
        title: '知道了',
        type: reminderAgentManager.ActionButtonType.ACTION_BUTTON_TYPE_CLOSE
      },
      {
        title: '10 分钟后再提醒',
        type: reminderAgentManager.ActionButtonType.ACTION_BUTTON_TYPE_SNOOZE
      }
    ];
    const request: reminderAgentManager.ReminderRequestTimer = {
      reminderType: reminderAgentManager.ReminderType.REMINDER_TYPE_TIMER,
      triggerTimeInSeconds: seconds,
      title: '该吃' + slot.period + '的药了',
      content: med.name + ' · ' + med.dose + ' · ' + med.timing,
      expiredContent: '打开「别吃错」完成打卡',
      notificationId: 62001,
      actionButton: buttons,
      snoozeTimes: 1,
      timeInterval: 600
    };
    return await reminderAgentManager.publishReminder(request);
  }

  static async scheduleDailyReminder(med: Medication, slot: DoseSlot): Promise<number> {
    if (!/^\d{2}:\d{2}$/.test(slot.time)) {
      return -1;
    }
    const hour: number = parseInt(slot.time.slice(0, 2), 10);
    const minute: number = parseInt(slot.time.slice(3, 5), 10);
    const buttons: [reminderAgentManager.ActionButton, reminderAgentManager.ActionButton] = [
      {
        title: '知道了',
        type: reminderAgentManager.ActionButtonType.ACTION_BUTTON_TYPE_CLOSE
      },
      {
        title: '10 分钟后再提醒',
        type: reminderAgentManager.ActionButtonType.ACTION_BUTTON_TYPE_SNOOZE
      }
    ];
    NotificationService.dailyNotificationSeed++;
    if (NotificationService.dailyNotificationSeed > 63999) {
      NotificationService.dailyNotificationSeed = 63001;
    }
    const request: reminderAgentManager.ReminderRequestAlarm = {
      reminderType: reminderAgentManager.ReminderType.REMINDER_TYPE_ALARM,
      hour: hour,
      minute: minute,
      daysOfWeek: [1, 2, 3, 4, 5, 6, 7],
      title: '该吃' + slot.period + '的药了',
      content: med.name + ' · ' + med.dose + ' · ' + med.timing,
      expiredContent: '打开「别吃错」完成打卡',
      notificationId: NotificationService.dailyNotificationSeed,
      actionButton: buttons,
      snoozeTimes: 1,
      timeInterval: 600
    };
    return await reminderAgentManager.publishReminder(request);
  }

  static async cancel(reminderId: number): Promise<void> {
    if (reminderId <= 0) {
      return;
    }
    try {
      await reminderAgentManager.cancelReminder(reminderId);
    } catch (error) {
      // 已被系统清除或不存在时，取消失败不应阻塞用户操作。
    }
  }
}
