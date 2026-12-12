/**
 * Atelier Chess 应用主 Ability
 * 支持「素影浅色 / 影金暗色」双主题实时联动系统状态栏文字颜色与全屏安全区。
 */
import { AbilityConstant, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { feedbackService } from '../service/FeedbackService';
import { chessStatsService } from '../service/ChessStatsService';

const DOMAIN = 0x3200;

export default class EntryAbility extends UIAbility {
  private mainWindowRef: window.Window | undefined = undefined;

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT);
    } catch (err) {
      hilog.error(DOMAIN, 'AtelierChess', 'setColorMode failed: %{public}s', JSON.stringify(err));
    }
    // 初始化触感马达、落子音效与战绩残局进度持久化
    feedbackService.init(this.context);
    chessStatsService.init(this.context);
    hilog.info(DOMAIN, 'AtelierChess', 'Ability onCreate');
  }

  onDestroy(): void {
    feedbackService.release();
    hilog.info(DOMAIN, 'AtelierChess', 'Ability onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.getMainWindow((winErr, mainWindow) => {
      if (!winErr.code && mainWindow) {
        this.mainWindowRef = mainWindow;
        try {
          mainWindow.setWindowLayoutFullScreen(true);
          // 初始进入素影日光首页（石灰华建筑摄影背景），状态栏使用深玄武岩松柏文字
          this.applyStatusBarContentColor('#1D221F');

          // 将状态栏颜色切换能力挂载至 AppStorage，供页面切换深浅主题/页面时实时联动
          AppStorage.setOrCreate<(contentColor: string) => void>('updateStatusBarColor', (color: string) => {
            this.applyStatusBarContentColor(color);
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

  private applyStatusBarContentColor(contentColor: string): void {
    if (!this.mainWindowRef) {
      return;
    }
    try {
      this.mainWindowRef.setWindowSystemBarProperties({
        statusBarColor: '#00000000',
        statusBarContentColor: contentColor,
        navigationBarColor: '#00000000',
        navigationBarContentColor: contentColor
      });
    } catch (_err) {
      // 忽略系统窗口属性切换异常
    }
  }

  onWindowStageDestroy(): void {
    this.mainWindowRef = undefined;
    hilog.info(DOMAIN, 'AtelierChess', 'Ability onWindowStageDestroy');
  }

  onForeground(): void {
    hilog.info(DOMAIN, 'AtelierChess', 'Ability onForeground');
  }

  onBackground(): void {
    hilog.info(DOMAIN, 'AtelierChess', 'Ability onBackground');
  }
}
