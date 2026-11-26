import { AbilityConstant, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';

const DOMAIN = 0x0000;

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    } catch (err) {
      hilog.error(DOMAIN, 'testTag', 'Failed to set colorMode. Cause: %{public}s', JSON.stringify(err));
    }
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onCreate');
  }

  onDestroy(): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    // Main window is created, set main page for this ability
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageCreate');

    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, 'testTag', 'Failed to load the content. Cause: %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(DOMAIN, 'testTag', 'Succeeded in loading the content.');
    });

    this.applyImmersiveWindow(windowStage);
  }

  private applyImmersiveWindow(windowStage: window.WindowStage): void {
    try {
      const mainWindow = windowStage.getMainWindowSync();
      mainWindow.setWindowLayoutFullScreen(true).catch((err: BusinessError) => {
        hilog.error(DOMAIN, 'testTag', 'Full screen failed: %{public}s', JSON.stringify(err));
      });
      mainWindow.setWindowSystemBarEnable(['navigation']).catch((err: BusinessError) => {
        hilog.error(DOMAIN, 'testTag', 'Hide status bar failed: %{public}s', JSON.stringify(err));
      });
      mainWindow.setWindowSystemBarProperties({
        statusBarColor: '#00000000',
        navigationBarColor: '#00000000',
        statusBarContentColor: '#FFFFFF',
        navigationBarContentColor: '#FFFFFF'
      }).catch((err: BusinessError) => {
        hilog.error(DOMAIN, 'testTag', 'System bar style failed: %{public}s', JSON.stringify(err));
      });
      mainWindow.setWindowKeepScreenOn(true).catch((err: BusinessError) => {
        hilog.error(DOMAIN, 'testTag', 'Keep screen on failed: %{public}s', JSON.stringify(err));
      });
    } catch (err) {
      hilog.error(DOMAIN, 'testTag', 'Immersive setup failed: %{public}s', JSON.stringify(err));
    }
  }

  onWindowStageDestroy(): void {
    // Main window is destroyed, release UI related resources
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageDestroy');
  }

  private setKeepScreenOn(keepOn: boolean): void {
    window.getLastWindow(this.context).then((win: window.Window) => {
      return win.setWindowKeepScreenOn(keepOn);
    }).catch((err: BusinessError) => {
      hilog.error(DOMAIN, 'testTag', 'Keep screen on failed: %{public}s', JSON.stringify(err));
    });
  }

  onForeground(): void {
    // Ability has brought to foreground
    this.setKeepScreenOn(true);
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onForeground');
  }

  onBackground(): void {
    // Ability has back to background
    this.setKeepScreenOn(false);
    AppStorage.setOrCreate('appReturnFromBackground', true);
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onBackground');
  }
}
