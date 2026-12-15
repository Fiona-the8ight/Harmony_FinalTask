import { AbilityConstant, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';

const DOMAIN = 0x0000;

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT);
    } catch (error) {
      hilog.warn(DOMAIN, 'BieCuoCuo', 'setColorMode failed: %{public}s', JSON.stringify(error));
    }
    hilog.info(DOMAIN, 'BieCuoCuo', '%{public}s', 'Ability onCreate');
  }

  onDestroy(): void {
    hilog.info(DOMAIN, 'BieCuoCuo', '%{public}s', 'Ability onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, 'BieCuoCuo', 'Failed to load content: %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(DOMAIN, 'BieCuoCuo', '%{public}s', 'Succeeded in loading the content.');
    });
  }

  onWindowStageDestroy(): void {
    hilog.info(DOMAIN, 'BieCuoCuo', '%{public}s', 'Ability onWindowStageDestroy');
  }

  onForeground(): void {
    hilog.info(DOMAIN, 'BieCuoCuo', '%{public}s', 'Ability onForeground');
    try {
      this.context.eventHub.emit('yaojiankang_foreground');
    } catch (error) {
      hilog.warn(DOMAIN, 'YaoJianKang', 'foreground event failed: %{public}s', JSON.stringify(error));
    }
  }

  onBackground(): void {
    hilog.info(DOMAIN, 'BieCuoCuo', '%{public}s', 'Ability onBackground');
  }
}
