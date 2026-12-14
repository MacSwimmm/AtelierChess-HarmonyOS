/**
 * Atelier Chess 应用主 Ability
 * 支持「素影浅色 / 影金暗色」双主题实时联动系统状态栏文字颜色与全屏安全区。
 */
import { AbilityConstant, Configuration, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { feedbackService } from '../service/FeedbackService';
import { chessStatsService } from '../service/ChessStatsService';
import { appSettingsService } from '../service/AppSettingsService';
import { gameSessionService } from '../service/GameSessionService';
import { lichessPuzzleService } from '../service/LichessPuzzleService';
import { accountService } from '../service/AccountService';

const DOMAIN = 0x3200;

export default class EntryAbility extends UIAbility {
  private mainWindowRef: window.Window | undefined = undefined;

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    AppStorage.setOrCreate<boolean>('isAppInBackground', false);
    // 优先同步加载用户主题（默认跟随系统）、难度、皮肤、棋局存档与战绩进度
    appSettingsService.init(this.context);
    gameSessionService.init(this.context);
    lichessPuzzleService.init(this.context);
    feedbackService.init(this.context);
    chessStatsService.init(this.context);
    accountService.init(this.context);
    hilog.info(DOMAIN, 'AtelierChess', 'Ability onCreate');
  }

  onConfigurationUpdate(newConfig: Configuration): void {
    appSettingsService.onSystemColorModeChanged(newConfig.colorMode);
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
          // 将主窗口底色同步设为纯白，与系统纯白启动窗及手写开屏无缝衔接，杜绝任何底色或首帧透视
          mainWindow.setWindowBackgroundColor('#FFFFFF');
          // 启动开屏幕布采用 Apple 风格纯白极简画布，首帧采用深墨状态栏文字，开屏揭幕后由 Index 联动恢复主题配色
          this.applyStatusBarContentColor('#1D1D1F');

          // 将状态栏颜色切换回调挂载至 appSettingsService 单例（避免 AppStorage 存放函数触发 140115 校验异常）
          appSettingsService.registerStatusBarUpdater((color: string) => {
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
    appSettingsService.registerStatusBarUpdater(undefined);
    hilog.info(DOMAIN, 'AtelierChess', 'Ability onWindowStageDestroy');
  }

  onForeground(): void {
    AppStorage.setOrCreate<boolean>('isAppInBackground', false);
    hilog.info(DOMAIN, 'AtelierChess', 'Ability onForeground');
  }

  onBackground(): void {
    AppStorage.setOrCreate<boolean>('isAppInBackground', true);
    // 进入后台前立即同步落盘当前进行中的对局与棋钟，防止系统回收进程导致棋局丢失
    gameSessionService.triggerBackgroundFlush();
    hilog.info(DOMAIN, 'AtelierChess', 'Ability onBackground');
  }
}
