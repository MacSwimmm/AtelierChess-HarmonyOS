/**
 * Atelier Chess 应用主 Ability
 * 启用全屏沉浸式布局，设置深海墨色状态栏文字，并读取上下安全区高度写入 AppStorage。
 */
import { AbilityConstant, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';

const DOMAIN = 0x3200;

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT);
    } catch (err) {
      hilog.error(DOMAIN, 'AtelierChess', 'setColorMode failed: %{public}s', JSON.stringify(err));
    }
    hilog.info(DOMAIN, 'AtelierChess', 'Ability onCreate');
  }

  onDestroy(): void {
    hilog.info(DOMAIN, 'AtelierChess', 'Ability onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.getMainWindow((winErr, mainWindow) => {
      if (!winErr.code && mainWindow) {
        try {
          mainWindow.setWindowLayoutFullScreen(true);
          mainWindow.setWindowSystemBarProperties({
            statusBarColor: '#00000000',
            statusBarContentColor: '#0E1D24',
            navigationBarColor: '#00000000',
            navigationBarContentColor: '#0E1D24'
          });

          const sysArea = mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
          const navArea = mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
          AppStorage.setOrCreate<number>('topSafePx', sysArea.topRect.height);
          AppStorage.setOrCreate<number>('bottomSafePx', navArea.bottomRect.height);

          mainWindow.on('avoidAreaChange', (data) => {
            if (data.type === window.AvoidAreaType.TYPE_SYSTEM) {
              AppStorage.setOrCreate<number>('topSafePx', data.area.topRect.height);
            } else if (data.type === window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR) {
              AppStorage.setOrCreate<number>('bottomSafePx', data.area.bottomRect.height);
            }
          });
        } catch (err) {
          hilog.error(DOMAIN, 'AtelierChess', 'Window immersive config error: %{public}s', JSON.stringify(err));
        }
      }
    });

    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, 'AtelierChess', 'Failed to load content: %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(DOMAIN, 'AtelierChess', 'Succeeded in loading Atelier Chess.');
    });
  }

  onWindowStageDestroy(): void {
    hilog.info(DOMAIN, 'AtelierChess', 'Ability onWindowStageDestroy');
  }

  onForeground(): void {
    hilog.info(DOMAIN, 'AtelierChess', 'Ability onForeground');
  }

  onBackground(): void {
    hilog.info(DOMAIN, 'AtelierChess', 'Ability onBackground');
  }
}
