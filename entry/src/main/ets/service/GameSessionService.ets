/**
 * 未完棋局无损持久化服务（Preferences 同步加载 + 实时自动存档）
 * - 每次落子、悔棋、返回首页或进入后台（onBackground）时自动将完整棋局（UCI 走法序列、棋钟余时、
 *   执子阵营、难度、评估曲线、页面所在态）落盘；
 * - App 被系统杀掉后重开可无损恢复完整棋盘与悔棋栈；用户返回首页后也可一键「继续上一局」。
 */
import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AI_DIFFICULTY_PRESETS, PieceColor, TabletopOrientation, TIME_CONTROL_PRESETS } from '../engine/ChessTypes';

const LOG_DOMAIN = 0x3204;
const LOG_TAG = 'AtelierSession';
const STORE_NAME = 'atelier_game_session';
const KEY_SESSION_JSON = 'activeSessionJson';

export const KEY_HAS_SAVED_GAME = 'hasSavedGame';
export const KEY_SAVED_GAME_SUMMARY = 'savedGameSummary';

export interface SavedPlyEval {
  ply: number;
  whiteCp: number;
  whiteRatio: number;
}

export interface SavedGameSession {
  gameMode: 'ai' | 'local';
  initialFen: string;
  uciHistory: string[];
  humanColor: PieceColor;
  difficultyIdx: number;
  timeControlIdx: number;
  whiteTimeMs: number;
  blackTimeMs: number;
  boardFlipped: boolean;
  tabletopOrientation: TabletopOrientation;
  evalLabel: string;
  evalWhiteCp: number;
  evalWhiteRatio: number;
  evalDepth: number;
  plyEvalRecords: SavedPlyEval[];
  wasInGameScreen: boolean;
  savedAtMs: number;
}

class GameSessionService {
  private prefStore: preferences.Preferences | undefined = undefined;
  private cachedSession: SavedGameSession | undefined = undefined;
  private backgroundFlushHook: (() => void) | undefined = undefined;
  private initialized: boolean = false;

  registerBackgroundFlushHook(hook: (() => void) | undefined): void {
    this.backgroundFlushHook = hook;
  }

  triggerBackgroundFlush(): void {
    if (this.backgroundFlushHook) {
      try {
        this.backgroundFlushHook();
      } catch (_err) {
        // 忽略后台落盘异常
      }
    }
  }

  init(context: common.UIAbilityContext): void {
    if (this.initialized) {
      return;
    }
    this.initialized = true;
    AppStorage.setOrCreate<boolean>(KEY_HAS_SAVED_GAME, false);
    AppStorage.setOrCreate<string>(KEY_SAVED_GAME_SUMMARY, '');

    try {
      const store = preferences.getPreferencesSync(context, { name: STORE_NAME });
      this.prefStore = store;
      this.hydrateFromStore(store);
    } catch (syncErr) {
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'sync load session fallback: %{public}s', JSON.stringify(syncErr));
      preferences.getPreferences(context, { name: STORE_NAME }).then((store: preferences.Preferences) => {
        this.prefStore = store;
        if (this.cachedSession) {
          this.saveSession(this.cachedSession);
        } else {
          this.hydrateFromStore(store);
        }
      }).catch((err: Error) => {
        hilog.warn(LOG_DOMAIN, LOG_TAG, 'async load session failed: %{public}s', err.message);
      });
    }
  }

  private hydrateFromStore(store: preferences.Preferences): void {
    let rawJson = '';
    try {
      rawJson = store.getSync(KEY_SESSION_JSON, '') as string;
    } catch (_err) {
      rawJson = '';
    }
    if (rawJson.length === 0) {
      this.cachedSession = undefined;
      AppStorage.setOrCreate<boolean>(KEY_HAS_SAVED_GAME, false);
      AppStorage.setOrCreate<string>(KEY_SAVED_GAME_SUMMARY, '');
      return;
    }
    try {
      const parsed = JSON.parse(rawJson) as SavedGameSession;
      const sanitized = this.sanitizeSession(parsed);
      if (sanitized) {
        this.cachedSession = sanitized;
        this.syncSummaryToAppStorage(sanitized);
      } else {
        this.clearSession();
      }
    } catch (_err) {
      this.clearSession();
    }
  }

  private sanitizeSession(raw: SavedGameSession | undefined): SavedGameSession | undefined {
    if (!raw || (raw.gameMode !== 'ai' && raw.gameMode !== 'local')) {
      return undefined;
    }
    if (typeof raw.initialFen !== 'string' || raw.initialFen.trim().length < 10) {
      return undefined;
    }
    if (!Array.isArray(raw.uciHistory) || raw.uciHistory.length === 0) {
      return undefined;
    }
    const cleanUci: string[] = [];
    for (const uci of raw.uciHistory) {
      if (typeof uci !== 'string' || uci.trim().length < 4) {
        return undefined;
      }
      cleanUci.push(uci.trim());
    }
    const diffIdx = Number.isFinite(raw.difficultyIdx)
      ? Math.max(0, Math.min(AI_DIFFICULTY_PRESETS.length - 1, Math.floor(raw.difficultyIdx)))
      : 2;
    const timeIdx = Number.isFinite(raw.timeControlIdx)
      ? Math.max(0, Math.min(TIME_CONTROL_PRESETS.length - 1, Math.floor(raw.timeControlIdx)))
      : 0;
    const cleanEvals: SavedPlyEval[] = [];
    if (Array.isArray(raw.plyEvalRecords)) {
      for (const rec of raw.plyEvalRecords) {
        if (
          rec &&
          Number.isFinite(rec.ply) &&
          Number.isFinite(rec.whiteCp) &&
          Number.isFinite(rec.whiteRatio)
        ) {
          cleanEvals.push({
            ply: Math.max(0, Math.floor(rec.ply)),
            whiteCp: rec.whiteCp,
            whiteRatio: Math.max(0.02, Math.min(0.98, rec.whiteRatio))
          });
        }
      }
    }
    const evalRatio = Number.isFinite(raw.evalWhiteRatio)
      ? Math.max(0.02, Math.min(0.98, raw.evalWhiteRatio))
      : 0.5;
    return {
      gameMode: raw.gameMode,
      initialFen: raw.initialFen.trim(),
      uciHistory: cleanUci,
      humanColor: raw.humanColor === 'b' ? 'b' : 'w',
      difficultyIdx: diffIdx,
      timeControlIdx: timeIdx,
      whiteTimeMs: Number.isFinite(raw.whiteTimeMs) && raw.whiteTimeMs >= 0 ? raw.whiteTimeMs : 0,
      blackTimeMs: Number.isFinite(raw.blackTimeMs) && raw.blackTimeMs >= 0 ? raw.blackTimeMs : 0,
      boardFlipped: raw.boardFlipped === true,
      tabletopOrientation: raw.tabletopOrientation === 'classic' ? 'classic' : 'face_to_face',
      evalLabel: typeof raw.evalLabel === 'string' && raw.evalLabel.length > 0 ? raw.evalLabel : '0.0',
      evalWhiteCp: Number.isFinite(raw.evalWhiteCp) ? raw.evalWhiteCp : 0,
      evalWhiteRatio: evalRatio,
      evalDepth: Number.isFinite(raw.evalDepth) && raw.evalDepth >= 0 ? Math.floor(raw.evalDepth) : 0,
      plyEvalRecords: cleanEvals,
      wasInGameScreen: raw.wasInGameScreen === true,
      savedAtMs: Number.isFinite(raw.savedAtMs) ? raw.savedAtMs : Date.now()
    };
  }

  private buildSummary(session: SavedGameSession): string {
    const fullMoves = Math.max(1, Math.ceil(session.uciHistory.length / 2));
    if (session.gameMode === 'ai') {
      const safeDiff = Number.isFinite(session.difficultyIdx) ? Math.floor(session.difficultyIdx) : 2;
      const idx = Math.max(0, Math.min(AI_DIFFICULTY_PRESETS.length - 1, safeDiff));
      const diffLabel = AI_DIFFICULTY_PRESETS[idx].label;
      return `人机 ${diffLabel} · 第 ${fullMoves} 回合`;
    }
    return `同机双人 · 第 ${fullMoves} 回合`;
  }

  private syncSummaryToAppStorage(session: SavedGameSession): void {
    AppStorage.setOrCreate<boolean>(KEY_HAS_SAVED_GAME, true);
    AppStorage.setOrCreate<string>(KEY_SAVED_GAME_SUMMARY, this.buildSummary(session));
  }

  saveSession(session: SavedGameSession, syncFlush: boolean = false): void {
    if (session.uciHistory.length === 0) {
      this.clearSession();
      return;
    }
    this.cachedSession = session;
    this.syncSummaryToAppStorage(session);
    if (!this.prefStore) {
      return;
    }
    try {
      this.prefStore.putSync(KEY_SESSION_JSON, JSON.stringify(session));
      if (syncFlush) {
        this.prefStore.flushSync();
      } else {
        this.prefStore.flush().catch(() => {
          // 忽略落盘异常
        });
      }
    } catch (err) {
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'save session failed: %{public}s', JSON.stringify(err));
    }
  }

  markReturnedHome(): void {
    if (!this.cachedSession) {
      return;
    }
    this.cachedSession.wasInGameScreen = false;
    this.saveSession(this.cachedSession);
  }

  getSavedSession(): SavedGameSession | undefined {
    return this.cachedSession;
  }

  hasSavedSession(): boolean {
    return this.cachedSession !== undefined && this.cachedSession.uciHistory.length > 0;
  }

  clearSession(): void {
    this.cachedSession = undefined;
    AppStorage.setOrCreate<boolean>(KEY_HAS_SAVED_GAME, false);
    AppStorage.setOrCreate<string>(KEY_SAVED_GAME_SUMMARY, '');
    if (!this.prefStore) {
      return;
    }
    try {
      this.prefStore.putSync(KEY_SESSION_JSON, '');
      this.prefStore.flush().catch(() => {
        // 忽略落盘异常
      });
    } catch (_err) {
      // 忽略异常
    }
  }
}

export const gameSessionService: GameSessionService = new GameSessionService();
