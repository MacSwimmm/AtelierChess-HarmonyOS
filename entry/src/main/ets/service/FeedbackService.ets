/**
 * 触感与音效反馈服务（单例）
 * - 按键：轻柔短促的系统触感（haptic.effect.soft → haptic.clock.timer → 10ms 时长兜底）
 * - 落子：真实木质棋子落盘“哒”声（SoundPool 低延迟预加载）+ 同步厚实触感（haptic.effect.hard）
 * - 设置：振动 / 音效开关持久化到 Preferences，并同步到 AppStorage 供各组件实时读取
 */
import { common } from '@kit.AbilityKit';
import { audio } from '@kit.AudioKit';
import { media } from '@kit.MediaKit';
import { vibrator } from '@kit.SensorServiceKit';
import { preferences } from '@kit.ArkData';
import { resourceManager } from '@kit.LocalizationKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const LOG_DOMAIN = 0x3201;
const LOG_TAG = 'AtelierFeedback';
const PREF_STORE_NAME = 'atelier_settings';

export const KEY_HAPTIC_ENABLED = 'hapticEnabled';
export const KEY_SOUND_ENABLED = 'soundEnabled';
export const KEY_PRO_MODE_ENABLED = 'proModeEnabled';

class FeedbackService {
  private prefStore: preferences.Preferences | undefined = undefined;

  private soundPool: media.SoundPool | undefined = undefined;
  private moveSoundId: number = -1;
  private captureSoundId: number = -1;
  private loadedSoundIds: Set<number> = new Set<number>();
  private soundFileMap: Map<number, string> = new Map<number, string>();
  private resManager: resourceManager.ResourceManager | undefined = undefined;

  private tapEffectId: string = '';
  private dropEffectId: string = '';
  private lastTapMs: number = 0;
  private initialized: boolean = false;
  private poolGeneration: number = 0;
  private dirtyKeys: Set<string> = new Set<string>();
  private loggedVibrateFallbackWarn: boolean = false;

  /**
   * 在 UIAbility.onCreate 中调用：读取持久化设置、预加载落子音效、探测设备支持的触感效果
   */
  init(context: common.UIAbilityContext): void {
    if (this.initialized) {
      return;
    }
    this.initialized = true;
    // 先写入默认值，保证 UI 首帧即可读到开关状态
    AppStorage.setOrCreate<boolean>(KEY_HAPTIC_ENABLED, true);
    AppStorage.setOrCreate<boolean>(KEY_SOUND_ENABLED, true);
    AppStorage.setOrCreate<boolean>(KEY_PRO_MODE_ENABLED, false);

    this.loadSettings(context);
    this.probeHapticEffects();
    this.prepareSoundPool(context);
  }

  isHapticEnabled(): boolean {
    return AppStorage.get<boolean>(KEY_HAPTIC_ENABLED) ?? true;
  }

  isSoundEnabled(): boolean {
    return AppStorage.get<boolean>(KEY_SOUND_ENABLED) ?? true;
  }

  isProModeEnabled(): boolean {
    return AppStorage.get<boolean>(KEY_PRO_MODE_ENABLED) ?? false;
  }

  setProModeEnabled(enabled: boolean): void {
    AppStorage.setOrCreate<boolean>(KEY_PRO_MODE_ENABLED, enabled);
    this.persist(KEY_PRO_MODE_ENABLED, enabled);
    this.tap();
  }

  setHapticEnabled(enabled: boolean): void {
    AppStorage.setOrCreate<boolean>(KEY_HAPTIC_ENABLED, enabled);
    this.persist(KEY_HAPTIC_ENABLED, enabled);
    if (enabled) {
      this.tap();
    }
  }

  setSoundEnabled(enabled: boolean): void {
    AppStorage.setOrCreate<boolean>(KEY_SOUND_ENABLED, enabled);
    this.persist(KEY_SOUND_ENABLED, enabled);
    if (enabled) {
      this.playDropSound(false);
    }
  }

  /**
   * 按键触感反馈：清晰干脆的机械短振（优先使用 API 18+ VibratorPatternBuilder 高振幅瞬态波形）
   */
  tap(): void {
    if (!this.isHapticEnabled()) {
      return;
    }
    const now = Date.now();
    if (now - this.lastTapMs < 30) {
      return;
    }
    this.lastTapMs = now;
    this.vibrateTap();
  }

  /**
   * 棋子落盘：“哒”声 + 饱满强感马达震动（普通落子单次厚实撞击，吃子同步 28ms 双击震感）
   */
  pieceDrop(isCapture: boolean): void {
    if (this.isSoundEnabled()) {
      this.playDropSound(isCapture);
    }
    if (this.isHapticEnabled()) {
      this.vibrateDrop(isCapture);
    }
  }

  /**
   * 预览落子效果（设置页“试一下”按钮）
   */
  preview(): void {
    this.pieceDrop(false);
  }

  // ===================== 内部实现 =====================

  private loadSettings(context: common.UIAbilityContext): void {
    try {
      const store = preferences.getPreferencesSync(context, { name: PREF_STORE_NAME });
      this.prefStore = store;
      this.hydrateFromStore(store);
    } catch (_syncErr) {
      preferences.getPreferences(context, { name: PREF_STORE_NAME }).then((store: preferences.Preferences) => {
        this.prefStore = store;
        this.hydrateFromStore(store);
      }).catch((err: Error) => {
        hilog.warn(LOG_DOMAIN, LOG_TAG, 'load preferences failed: %{public}s', err.message);
      });
    }
  }

  private hydrateFromStore(store: preferences.Preferences): void {
    try {
      const keys: [string, boolean][] = [
        [KEY_HAPTIC_ENABLED, true],
        [KEY_SOUND_ENABLED, true],
        [KEY_PRO_MODE_ENABLED, false]
      ];
      let hasDirtyFlush = false;
      for (const pair of keys) {
        const key = pair[0];
        const fallback = pair[1];
        if (this.dirtyKeys.has(key)) {
          const current = AppStorage.get<boolean>(key) ?? fallback;
          store.putSync(key, current);
          hasDirtyFlush = true;
        } else {
          const val = store.getSync(key, fallback) as boolean;
          AppStorage.setOrCreate<boolean>(key, val);
        }
      }
      this.dirtyKeys.clear();
      if (hasDirtyFlush) {
        store.flush().catch(() => {});
      }
    } catch (_err) {
      // 保留默认值
    }
  }

  private persist(key: string, value: boolean): void {
    if (!this.prefStore) {
      this.dirtyKeys.add(key);
      return;
    }
    try {
      this.prefStore.putSync(key, value);
      this.prefStore.flush().catch(() => {
        // 落盘失败不影响当前会话
      });
    } catch (_err) {
      // 忽略持久化异常
    }
  }

  private probeHapticEffects(): void {
    this.tapEffectId = this.pickSupported(['haptic.effect.hard', 'haptic.effect.sharp', 'haptic.clock.timer']);
    this.dropEffectId = this.pickSupported(['haptic.effect.hard', 'haptic.effect.sharp', 'haptic.clock.timer']);
  }

  private pickSupported(candidates: string[]): string {
    for (const id of candidates) {
      try {
        if (vibrator.isSupportEffectSync(id)) {
          return id;
        }
      } catch (_err) {
        // 设备不支持该查询，继续尝试下一个
      }
    }
    return '';
  }

  /**
   * 按键强触感：满幅瞬态短冲击，避免轻触几乎无感
   */
  private vibrateTap(): void {
    const attr: vibrator.VibrateAttribute = { id: 0, usage: 'physicalFeedback' };
    try {
      const builder = new vibrator.VibratorPatternBuilder();
      builder.addTransientEvent(0, { intensity: 94, frequency: 62 });
      const effect: vibrator.VibrateFromPattern = { type: 'pattern', pattern: builder.build() };
      vibrator.startVibration(effect, attr).catch(() => {
        this.vibrateFallback(this.tapEffectId, 100, 26);
      });
    } catch (_err) {
      this.vibrateFallback(this.tapEffectId, 100, 26);
    }
  }

  /**
   * 落子强触感：模拟实木棋子击打桌面（瞬态撞击 + 短促低频余震；吃子与 28ms 双击音频对齐）
   */
  private vibrateDrop(isCapture: boolean): void {
    const attr: vibrator.VibrateAttribute = { id: 0, usage: 'physicalFeedback' };
    try {
      const builder = new vibrator.VibratorPatternBuilder();
      if (isCapture) {
        builder.addTransientEvent(0, { intensity: 82, frequency: 68 });
        builder.addTransientEvent(28, { intensity: 100, frequency: 38 });
        builder.addContinuousEvent(34, 34, { intensity: 100, frequency: 32 });
      } else {
        builder.addTransientEvent(0, { intensity: 100, frequency: 44 });
        builder.addContinuousEvent(6, 28, { intensity: 96, frequency: 36 });
      }
      const effect: vibrator.VibrateFromPattern = { type: 'pattern', pattern: builder.build() };
      vibrator.startVibration(effect, attr).catch(() => {
        this.vibrateFallback(this.dropEffectId, 100, isCapture ? 55 : 40);
      });
    } catch (_err) {
      this.vibrateFallback(this.dropEffectId, 100, isCapture ? 55 : 40);
    }
  }

  /**
   * 兜底振动：优先使用系统满幅 hard 预置触感，否则使用足够明显时长的马达驱动
   */
  private vibrateFallback(effectId: string, intensity: number, fallbackMs: number): void {
    try {
      const attr: vibrator.VibrateAttribute = { id: 0, usage: 'physicalFeedback' };
      if (effectId.length > 0) {
        const preset: vibrator.VibratePreset = {
          type: 'preset',
          effectId: effectId,
          count: 1,
          intensity: intensity
        };
        vibrator.startVibration(preset, attr).catch(() => {
          // 静默忽略
        });
      } else {
        const timed: vibrator.VibrateTime = { type: 'time', duration: fallbackMs };
        vibrator.startVibration(timed, attr).catch(() => {
          // 静默忽略
        });
      }
    } catch (_err) {
      // 避免高频点击路径触发日志刷屏，仅标记异常状态
      this.loggedVibrateFallbackWarn = true;
    }
  }

  private prepareSoundPool(context: common.UIAbilityContext): void {
    if (
      canIUse('SystemCapability.Multimedia.Media.Core') &&
      canIUse('SystemCapability.Multimedia.Media.SoundPool') &&
      canIUse('SystemCapability.Multimedia.Audio.Core')
    ) {
      const gen = ++this.poolGeneration;
      const rm = context.resourceManager;
      this.resManager = rm;
      // @SuppressWarnings syscap
      const rendererInfo: audio.AudioRendererInfo = {
        usage: audio.StreamUsage.STREAM_USAGE_GAME,
        rendererFlags: 0
      };
      // @SuppressWarnings syscap
      media.createSoundPool(4, rendererInfo).then((pool: media.SoundPool) => {
        if (gen !== this.poolGeneration) {
          pool.release().catch(() => {});
          return;
        }
        this.soundPool = pool;
        pool.on('loadComplete', (soundId: number) => {
          if (gen !== this.poolGeneration) {
            return;
          }
          this.loadedSoundIds.add(soundId);
          const fileName = this.soundFileMap.get(soundId);
          if (fileName) {
            rm.closeRawFd(fileName).catch(() => {});
            this.soundFileMap.delete(soundId);
          }
        });
        pool.on('error', (err) => {
          hilog.warn(LOG_DOMAIN, LOG_TAG, 'SoundPool runtime error: %{public}s', JSON.stringify(err));
          // 解码失败时释放挂起中的 rawFd，防止文件描述符泄漏
          this.soundFileMap.forEach((fileName: string) => {
            rm.closeRawFd(fileName).catch(() => {});
          });
          this.soundFileMap.clear();
        });
        this.loadRawSound(rm, pool, 'piece_move.wav', true, gen);
        this.loadRawSound(rm, pool, 'piece_capture.wav', false, gen);
      }).catch((err: Error) => {
        hilog.warn(LOG_DOMAIN, LOG_TAG, 'createSoundPool failed: %{public}s', err.message);
      });
    }
  }

  private loadRawSound(
    rm: resourceManager.ResourceManager,
    pool: media.SoundPool,
    fileName: string,
    isMove: boolean,
    gen: number
  ): void {
    let fdOpened = false;
    rm.getRawFd(fileName).then((fdInfo) => {
      fdOpened = true;
      if (gen !== this.poolGeneration) {
        rm.closeRawFd(fileName).catch(() => {});
        return Promise.resolve(-1);
      }
      return pool.load(fdInfo.fd, fdInfo.offset, fdInfo.length);
    }).then((soundId: number) => {
      if (soundId < 0 || gen !== this.poolGeneration) {
        if (fdOpened) {
          rm.closeRawFd(fileName).catch(() => {});
        }
        return;
      }
      if (isMove) {
        this.moveSoundId = soundId;
      } else {
        this.captureSoundId = soundId;
      }
      if (this.loadedSoundIds.has(soundId)) {
        // loadComplete 已先于 Promise 回调触发时直接释放 fd
        rm.closeRawFd(fileName).catch(() => {});
      } else {
        this.soundFileMap.set(soundId, fileName);
      }
    }).catch((err: Error) => {
      if (fdOpened) {
        rm.closeRawFd(fileName).catch(() => {});
      }
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'load sound %{public}s failed: %{public}s', fileName, err.message);
    });
  }

  private playDropSound(isCapture: boolean): void {
    const pool = this.soundPool;
    if (!pool) {
      return;
    }
    const soundId = isCapture && this.captureSoundId >= 0 ? this.captureSoundId : this.moveSoundId;
    if (soundId < 0 || !this.loadedSoundIds.has(soundId)) {
      return;
    }
    if (
      canIUse('SystemCapability.Multimedia.Media.SoundPool') &&
      canIUse('SystemCapability.Multimedia.Audio.Core') &&
      canIUse('SystemCapability.Multimedia.Audio.Renderer')
    ) {
      // @SuppressWarnings syscap
      const params: media.PlayParameters = {
        loop: 0,
        rate: audio.AudioRendererRate.RENDER_RATE_NORMAL,
        leftVolume: 1.0,
        rightVolume: 1.0,
        priority: 1
      };
      pool.play(soundId, params).catch(() => {
        // 静默忽略播放失败
      });
    }
  }

  release(): void {
    this.poolGeneration++;
    if (this.soundPool) {
      try {
        this.soundPool.off('loadComplete');
        this.soundPool.off('error');
      } catch (_err) {
        // 忽略解绑异常
      }
      this.soundPool.release().catch(() => {});
      this.soundPool = undefined;
    }
    if (this.resManager) {
      const rm = this.resManager;
      this.soundFileMap.forEach((fileName: string) => {
        rm.closeRawFd(fileName).catch(() => {});
      });
    }
    this.loadedSoundIds.clear();
    this.soundFileMap.clear();
    this.resManager = undefined;
    this.moveSoundId = -1;
    this.captureSoundId = -1;
    this.initialized = false;
  }
}

export const feedbackService: FeedbackService = new FeedbackService();
