/**
 * 应用偏好设置持久化服务（Preferences 同步加载 + AppStorage 实时联动）
 * 持久化范围：
 * - 主题模式（跟随系统 / 素影浅色 / 影金暗色）与系统深浅色自动响应
 * - AI 难度、棋钟时限、执子阵营、双人桌面视角
 * - 棋盘皮肤（5 套）与棋子皮肤（4 套）
 */
import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  AI_DIFFICULTY_PRESETS,
  PieceColor,
  TabletopOrientation,
  TIME_CONTROL_PRESETS
} from '../engine/ChessTypes';
import {
  BOARD_SKIN_PRESETS,
  BoardSkinId,
  PIECE_SKIN_PRESETS,
  PieceSkinId,
  ThemeMode,
  ThemePreference
} from '../model/AtelierTheme';

const LOG_DOMAIN = 0x3203;
const LOG_TAG = 'AtelierAppSettings';
const STORE_NAME = 'atelier_app_settings';

export const KEY_THEME_PREFERENCE = 'themePreference';
export const KEY_EFFECTIVE_THEME = 'effectiveThemeMode';
export const KEY_DIFFICULTY_IDX = 'selectedDifficultyIdx';
export const KEY_TIME_CONTROL_IDX = 'selectedTimeControlIdx';
export const KEY_HUMAN_COLOR = 'humanColor';
export const KEY_TABLETOP_ORIENTATION = 'tabletopOrientation';
export const KEY_BOARD_SKIN_ID = 'boardSkinId';
export const KEY_PIECE_SKIN_ID = 'pieceSkinId';
export const KEY_PUZZLE_STRICT_BEST = 'puzzleStrictBestMove';
export const KEY_PUZZLE_HINT_ENABLED = 'puzzleHintEnabled';
export const KEY_PLAYER_NICKNAME = 'playerNickname';
export const DEFAULT_PLAYER_NICKNAME = '格弈棋手';
export const KEY_ONLINE_SERVER_URL = 'onlineServerUrl';
export const DEFAULT_ONLINE_SERVER_URL = 'https://chess.atelierchess.dpdns.org';

class AppSettingsService {
  private prefStore: preferences.Preferences | undefined = undefined;
  private appContext: common.ApplicationContext | undefined = undefined;
  private statusBarUpdater: ((color: string) => void) | undefined = undefined;
  private systemIsDark: boolean = false;
  private initialized: boolean = false;

  registerStatusBarUpdater(updater: ((color: string) => void) | undefined): void {
    this.statusBarUpdater = updater;
  }

  init(context: common.UIAbilityContext): void {
    this.appContext = context.getApplicationContext();
    if (this.initialized) {
      if (this.getThemePreference() === 'system') {
        this.onSystemColorModeChanged(context.config.colorMode);
      }
      return;
    }
    this.initialized = true;
    this.systemIsDark = context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;

    // 同步读取 Preferences，保证首帧即渲染用户保存的主题、棋力与皮肤，无闪烁
    try {
      const store = preferences.getPreferencesSync(context, { name: STORE_NAME });
      this.prefStore = store;
      this.hydrateFromStore(store);
    } catch (syncErr) {
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'sync load settings fallback: %{public}s', JSON.stringify(syncErr));
      this.writeDefaultsToAppStorage();
      preferences.getPreferences(context, { name: STORE_NAME }).then((store: preferences.Preferences) => {
        this.prefStore = store;
        this.hydrateFromStore(store);
        const pref = this.getThemePreference();
        this.applyAppColorMode(pref);
        if (this.statusBarUpdater) {
          const eff = this.getEffectiveThemeMode();
          this.statusBarUpdater(eff === 'dark' ? '#F3EFE8' : '#1D221F');
        }
      }).catch((err: Error) => {
        hilog.warn(LOG_DOMAIN, LOG_TAG, 'async load settings failed: %{public}s', err.message);
      });
    }

    this.applyAppColorMode(this.getThemePreference());
  }

  private writeDefaultsToAppStorage(): void {
    AppStorage.setOrCreate<ThemePreference>(KEY_THEME_PREFERENCE, 'system');
    AppStorage.setOrCreate<ThemeMode>(KEY_EFFECTIVE_THEME, this.systemIsDark ? 'dark' : 'light');
    AppStorage.setOrCreate<number>(KEY_DIFFICULTY_IDX, 2);
    AppStorage.setOrCreate<number>(KEY_TIME_CONTROL_IDX, 0);
    AppStorage.setOrCreate<PieceColor>(KEY_HUMAN_COLOR, 'w');
    AppStorage.setOrCreate<TabletopOrientation>(KEY_TABLETOP_ORIENTATION, 'face_to_face');
    AppStorage.setOrCreate<BoardSkinId>(KEY_BOARD_SKIN_ID, 'atelier');
    AppStorage.setOrCreate<PieceSkinId>(KEY_PIECE_SKIN_ID, 'atelier');
    AppStorage.setOrCreate<boolean>(KEY_PUZZLE_STRICT_BEST, false);
    AppStorage.setOrCreate<boolean>(KEY_PUZZLE_HINT_ENABLED, true);
    AppStorage.setOrCreate<string>(KEY_PLAYER_NICKNAME, DEFAULT_PLAYER_NICKNAME);
    AppStorage.setOrCreate<string>(KEY_ONLINE_SERVER_URL, DEFAULT_ONLINE_SERVER_URL);
  }

  private hydrateFromStore(store: preferences.Preferences): void {
    try {
      const rawTheme = store.getSync(KEY_THEME_PREFERENCE, 'system') as string;
      const pref: ThemePreference = (rawTheme === 'light' || rawTheme === 'dark' || rawTheme === 'system')
        ? rawTheme
        : 'system';

      const rawDiff = store.getSync(KEY_DIFFICULTY_IDX, 2) as number;
      const diffIdx = this.clampIndex(rawDiff, AI_DIFFICULTY_PRESETS.length, 2);

      const rawTime = store.getSync(KEY_TIME_CONTROL_IDX, 0) as number;
      const timeIdx = this.clampIndex(rawTime, TIME_CONTROL_PRESETS.length, 0);

      const rawColor = store.getSync(KEY_HUMAN_COLOR, 'w') as string;
      const humanColor: PieceColor = rawColor === 'b' ? 'b' : 'w';

      const rawOrient = store.getSync(KEY_TABLETOP_ORIENTATION, 'face_to_face') as string;
      const orient: TabletopOrientation = rawOrient === 'classic' ? 'classic' : 'face_to_face';

      const rawBoardSkin = store.getSync(KEY_BOARD_SKIN_ID, 'atelier') as string;
      const boardSkin: BoardSkinId = this.isValidBoardSkin(rawBoardSkin) ? rawBoardSkin as BoardSkinId : 'atelier';

      const rawPieceSkin = store.getSync(KEY_PIECE_SKIN_ID, 'atelier') as string;
      const pieceSkin: PieceSkinId = this.isValidPieceSkin(rawPieceSkin) ? rawPieceSkin as PieceSkinId : 'atelier';

      const rawPuzzleStrict = store.getSync(KEY_PUZZLE_STRICT_BEST, false) as boolean;
      const puzzleStrict: boolean = rawPuzzleStrict === true;

      const rawPuzzleHint = store.getSync(KEY_PUZZLE_HINT_ENABLED, true) as boolean;
      const puzzleHint: boolean = rawPuzzleHint !== false;

      const rawNickname = store.getSync(KEY_PLAYER_NICKNAME, DEFAULT_PLAYER_NICKNAME) as string;
      const nickname: string = this.sanitizeNickname(rawNickname);

      const rawServerUrl = store.getSync(KEY_ONLINE_SERVER_URL, DEFAULT_ONLINE_SERVER_URL) as string;
      const trimmedServerUrl: string = typeof rawServerUrl === 'string' ? rawServerUrl.trim() : '';
      const serverUrl: string = trimmedServerUrl.length > 0 ? trimmedServerUrl : DEFAULT_ONLINE_SERVER_URL;

      AppStorage.setOrCreate<ThemePreference>(KEY_THEME_PREFERENCE, pref);
      AppStorage.setOrCreate<ThemeMode>(KEY_EFFECTIVE_THEME, this.resolveEffectiveTheme(pref));
      AppStorage.setOrCreate<number>(KEY_DIFFICULTY_IDX, diffIdx);
      AppStorage.setOrCreate<number>(KEY_TIME_CONTROL_IDX, timeIdx);
      AppStorage.setOrCreate<PieceColor>(KEY_HUMAN_COLOR, humanColor);
      AppStorage.setOrCreate<TabletopOrientation>(KEY_TABLETOP_ORIENTATION, orient);
      AppStorage.setOrCreate<BoardSkinId>(KEY_BOARD_SKIN_ID, boardSkin);
      AppStorage.setOrCreate<PieceSkinId>(KEY_PIECE_SKIN_ID, pieceSkin);
      AppStorage.setOrCreate<boolean>(KEY_PUZZLE_STRICT_BEST, puzzleStrict);
      AppStorage.setOrCreate<boolean>(KEY_PUZZLE_HINT_ENABLED, puzzleHint);
      AppStorage.setOrCreate<string>(KEY_PLAYER_NICKNAME, nickname);
      AppStorage.setOrCreate<string>(KEY_ONLINE_SERVER_URL, serverUrl);
    } catch (_err) {
      this.writeDefaultsToAppStorage();
    }
  }

  private clampIndex(val: number, maxLen: number, fallback: number): number {
    if (typeof val !== 'number' || Number.isNaN(val)) {
      return fallback;
    }
    const n = Math.floor(val);
    if (n < 0 || n >= maxLen) {
      return fallback;
    }
    return n;
  }

  private isValidBoardSkin(val: string): boolean {
    return BOARD_SKIN_PRESETS.some((p) => p.id === val);
  }

  private isValidPieceSkin(val: string): boolean {
    return PIECE_SKIN_PRESETS.some((p) => p.id === val);
  }

  private resolveEffectiveTheme(pref: ThemePreference): ThemeMode {
    if (pref === 'system') {
      return this.systemIsDark ? 'dark' : 'light';
    }
    return pref;
  }

  private applyAppColorMode(pref: ThemePreference): void {
    if (!this.appContext) {
      return;
    }
    try {
      if (pref === 'system') {
        this.appContext.setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
      } else if (pref === 'dark') {
        this.appContext.setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
      } else {
        this.appContext.setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT);
      }
    } catch (_err) {
      // 忽略预览器不支持动态修改 ColorMode
    }
  }

  /**
   * 响应 EntryAbility.onConfigurationUpdate：仅当用户偏好为「跟随系统」时同步 systemIsDark，
   * 避免应用主动 setColorMode(DARK/LIGHT) 后回调覆盖真实的系统深浅色记录。
   */
  onSystemColorModeChanged(colorMode: ConfigurationConstant.ColorMode | undefined): void {
    if (colorMode === undefined || colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET) {
      return;
    }
    const pref = this.getThemePreference();
    if (pref !== 'system') {
      return;
    }
    const nextSystemDark = colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    this.systemIsDark = nextSystemDark;
    const effective: ThemeMode = nextSystemDark ? 'dark' : 'light';
    AppStorage.setOrCreate<ThemeMode>(KEY_EFFECTIVE_THEME, effective);
    if (this.statusBarUpdater) {
      this.statusBarUpdater(effective === 'dark' ? '#F3EFE8' : '#1D221F');
    }
  }

  getThemePreference(): ThemePreference {
    return AppStorage.get<ThemePreference>(KEY_THEME_PREFERENCE) ?? 'system';
  }

  getEffectiveThemeMode(): ThemeMode {
    return AppStorage.get<ThemeMode>(KEY_EFFECTIVE_THEME) ?? (this.systemIsDark ? 'dark' : 'light');
  }

  setThemePreference(pref: ThemePreference): void {
    const effective = this.resolveEffectiveTheme(pref);
    AppStorage.setOrCreate<ThemePreference>(KEY_THEME_PREFERENCE, pref);
    AppStorage.setOrCreate<ThemeMode>(KEY_EFFECTIVE_THEME, effective);
    this.persistValue(KEY_THEME_PREFERENCE, pref);
    this.applyAppColorMode(pref);
    if (this.statusBarUpdater) {
      this.statusBarUpdater(effective === 'dark' ? '#F3EFE8' : '#1D221F');
    }
  }

  setDifficultyIdx(idx: number): void {
    const safe = this.clampIndex(idx, AI_DIFFICULTY_PRESETS.length, 2);
    AppStorage.setOrCreate<number>(KEY_DIFFICULTY_IDX, safe);
    this.persistValue(KEY_DIFFICULTY_IDX, safe);
  }

  setTimeControlIdx(idx: number): void {
    const safe = this.clampIndex(idx, TIME_CONTROL_PRESETS.length, 0);
    AppStorage.setOrCreate<number>(KEY_TIME_CONTROL_IDX, safe);
    this.persistValue(KEY_TIME_CONTROL_IDX, safe);
  }

  setHumanColor(color: PieceColor): void {
    AppStorage.setOrCreate<PieceColor>(KEY_HUMAN_COLOR, color);
    this.persistValue(KEY_HUMAN_COLOR, color);
  }

  setTabletopOrientation(orientation: TabletopOrientation): void {
    AppStorage.setOrCreate<TabletopOrientation>(KEY_TABLETOP_ORIENTATION, orientation);
    this.persistValue(KEY_TABLETOP_ORIENTATION, orientation);
  }

  setBoardSkinId(skinId: BoardSkinId): void {
    if (!this.isValidBoardSkin(skinId)) {
      return;
    }
    AppStorage.setOrCreate<BoardSkinId>(KEY_BOARD_SKIN_ID, skinId);
    this.persistValue(KEY_BOARD_SKIN_ID, skinId);
  }

  setPieceSkinId(skinId: PieceSkinId): void {
    if (!this.isValidPieceSkin(skinId)) {
      return;
    }
    AppStorage.setOrCreate<PieceSkinId>(KEY_PIECE_SKIN_ID, skinId);
    this.persistValue(KEY_PIECE_SKIN_ID, skinId);
  }

  getPuzzleStrictBestMove(): boolean {
    return AppStorage.get<boolean>(KEY_PUZZLE_STRICT_BEST) ?? false;
  }

  setPuzzleStrictBestMove(strict: boolean): void {
    AppStorage.setOrCreate<boolean>(KEY_PUZZLE_STRICT_BEST, strict);
    this.persistValue(KEY_PUZZLE_STRICT_BEST, strict);
  }

  getPuzzleHintEnabled(): boolean {
    return AppStorage.get<boolean>(KEY_PUZZLE_HINT_ENABLED) ?? true;
  }

  setPuzzleHintEnabled(enabled: boolean): void {
    AppStorage.setOrCreate<boolean>(KEY_PUZZLE_HINT_ENABLED, enabled);
    this.persistValue(KEY_PUZZLE_HINT_ENABLED, enabled);
  }

  getPlayerNickname(): string {
    return this.sanitizeNickname(AppStorage.get<string>(KEY_PLAYER_NICKNAME) ?? DEFAULT_PLAYER_NICKNAME);
  }

  setPlayerNickname(name: string): void {
    const clean = this.sanitizeNickname(name);
    AppStorage.setOrCreate<string>(KEY_PLAYER_NICKNAME, clean);
    this.persistValue(KEY_PLAYER_NICKNAME, clean);
  }

  getOnlineServerUrl(): string {
    const val = (AppStorage.get<string>(KEY_ONLINE_SERVER_URL) ?? '').trim();
    return val.length > 0 ? val : DEFAULT_ONLINE_SERVER_URL;
  }

  setOnlineServerUrl(url: string): void {
    const trimmed = (typeof url === 'string' ? url : '').trim();
    const clean = trimmed.length > 0 ? trimmed : DEFAULT_ONLINE_SERVER_URL;
    AppStorage.setOrCreate<string>(KEY_ONLINE_SERVER_URL, clean);
    this.persistValue(KEY_ONLINE_SERVER_URL, clean);
  }

  private sanitizeNickname(raw: string): string {
    const trimmed = (typeof raw === 'string' ? raw : '').replace(/[\r\n\t]/g, ' ').trim();
    if (trimmed.length === 0) {
      return DEFAULT_PLAYER_NICKNAME;
    }
    return trimmed.length > 16 ? trimmed.slice(0, 16) : trimmed;
  }

  private persistValue(key: string, value: string | number | boolean): void {
    if (!this.prefStore) {
      return;
    }
    try {
      this.prefStore.putSync(key, value);
      this.prefStore.flush().catch(() => {
        // 忽略后台落盘异常
      });
    } catch (_err) {
      // 忽略异常
    }
  }
}

export const appSettingsService: AppSettingsService = new AppSettingsService();
