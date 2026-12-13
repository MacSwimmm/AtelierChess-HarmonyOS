/**
 * 棋手战绩与残局通关进度持久化服务（Preferences + AppStorage 实时联动）
 */
import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { hilog } from '@kit.PerformanceAnalysisKit';

const LOG_DOMAIN = 0x3202;
const LOG_TAG = 'AtelierStats';
const STORE_NAME = 'atelier_stats';

export const KEY_TOTAL_GAMES = 'statsTotalGames';
export const KEY_WINS = 'statsWins';
export const KEY_DRAWS = 'statsDraws';
export const KEY_LOSSES = 'statsLosses';
export const KEY_WIN_STREAK = 'statsWinStreak';
export const KEY_BEST_STREAK = 'statsBestStreak';
export const KEY_SOLVED_PUZZLES = 'statsSolvedPuzzlesCsv';
export const KEY_DAILY_SOLVED_DATE = 'statsDailySolvedDate';

class ChessStatsService {
  private prefStore: preferences.Preferences | undefined = undefined;
  private initialized: boolean = false;

  init(context: common.UIAbilityContext): void {
    if (this.initialized) {
      return;
    }
    this.initialized = true;
    AppStorage.setOrCreate<number>(KEY_TOTAL_GAMES, 0);
    AppStorage.setOrCreate<number>(KEY_WINS, 0);
    AppStorage.setOrCreate<number>(KEY_DRAWS, 0);
    AppStorage.setOrCreate<number>(KEY_LOSSES, 0);
    AppStorage.setOrCreate<number>(KEY_WIN_STREAK, 0);
    AppStorage.setOrCreate<number>(KEY_BEST_STREAK, 0);
    AppStorage.setOrCreate<string>(KEY_SOLVED_PUZZLES, '');
    AppStorage.setOrCreate<string>(KEY_DAILY_SOLVED_DATE, '');

    try {
      const store = preferences.getPreferencesSync(context, { name: STORE_NAME });
      this.prefStore = store;
      this.hydrateFromStore(store);
    } catch (_syncErr) {
      preferences.getPreferences(context, { name: STORE_NAME }).then((store: preferences.Preferences) => {
        this.prefStore = store;
        this.hydrateFromStore(store);
      }).catch((err: Error) => {
        hilog.warn(LOG_DOMAIN, LOG_TAG, 'load stats failed: %{public}s', err.message);
      });
    }
  }

  private hydrateFromStore(store: preferences.Preferences): void {
    try {
      AppStorage.setOrCreate<number>(KEY_TOTAL_GAMES, store.getSync(KEY_TOTAL_GAMES, 0) as number);
      AppStorage.setOrCreate<number>(KEY_WINS, store.getSync(KEY_WINS, 0) as number);
      AppStorage.setOrCreate<number>(KEY_DRAWS, store.getSync(KEY_DRAWS, 0) as number);
      AppStorage.setOrCreate<number>(KEY_LOSSES, store.getSync(KEY_LOSSES, 0) as number);
      AppStorage.setOrCreate<number>(KEY_WIN_STREAK, store.getSync(KEY_WIN_STREAK, 0) as number);
      AppStorage.setOrCreate<number>(KEY_BEST_STREAK, store.getSync(KEY_BEST_STREAK, 0) as number);
      AppStorage.setOrCreate<string>(KEY_SOLVED_PUZZLES, store.getSync(KEY_SOLVED_PUZZLES, '') as string);
      AppStorage.setOrCreate<string>(KEY_DAILY_SOLVED_DATE, store.getSync(KEY_DAILY_SOLVED_DATE, '') as string);
    } catch (_err) {
      // 保留默认值
    }
  }

  recordGameResult(outcome: 'win' | 'draw' | 'loss'): void {
    const total = (AppStorage.get<number>(KEY_TOTAL_GAMES) ?? 0) + 1;
    let wins = AppStorage.get<number>(KEY_WINS) ?? 0;
    let draws = AppStorage.get<number>(KEY_DRAWS) ?? 0;
    let losses = AppStorage.get<number>(KEY_LOSSES) ?? 0;
    let streak = AppStorage.get<number>(KEY_WIN_STREAK) ?? 0;
    let best = AppStorage.get<number>(KEY_BEST_STREAK) ?? 0;

    if (outcome === 'win') {
      wins++;
      streak++;
      if (streak > best) {
        best = streak;
      }
    } else if (outcome === 'draw') {
      draws++;
      streak = 0;
    } else {
      losses++;
      streak = 0;
    }

    AppStorage.setOrCreate<number>(KEY_TOTAL_GAMES, total);
    AppStorage.setOrCreate<number>(KEY_WINS, wins);
    AppStorage.setOrCreate<number>(KEY_DRAWS, draws);
    AppStorage.setOrCreate<number>(KEY_LOSSES, losses);
    AppStorage.setOrCreate<number>(KEY_WIN_STREAK, streak);
    AppStorage.setOrCreate<number>(KEY_BEST_STREAK, best);

    this.flushBatch([
      [KEY_TOTAL_GAMES, total],
      [KEY_WINS, wins],
      [KEY_DRAWS, draws],
      [KEY_LOSSES, losses],
      [KEY_WIN_STREAK, streak],
      [KEY_BEST_STREAK, best]
    ]);
  }

  markPuzzleSolved(puzzleId: string): void {
    const cleanId = puzzleId.trim();
    if (cleanId.length === 0 || cleanId.includes(',')) {
      return;
    }
    const csv = AppStorage.get<string>(KEY_SOLVED_PUZZLES) ?? '';
    const list = csv.length > 0 ? csv.split(',').filter((s: string) => s.length > 0) : [];
    if (list.includes(cleanId)) {
      return;
    }
    list.push(cleanId);
    const nextCsv = list.join(',');
    AppStorage.setOrCreate<string>(KEY_SOLVED_PUZZLES, nextCsv);
    if (this.prefStore) {
      try {
        this.prefStore.putSync(KEY_SOLVED_PUZZLES, nextCsv);
        this.prefStore.flush().catch(() => {});
      } catch (_err) {
        // 忽略落盘异常
      }
    }
  }

  isPuzzleSolved(puzzleId: string, csv?: string): boolean {
    const raw = csv !== undefined ? csv : (AppStorage.get<string>(KEY_SOLVED_PUZZLES) ?? '');
    if (raw.length === 0) {
      return false;
    }
    return raw.split(',').includes(puzzleId);
  }

  getSolvedCount(csv?: string): number {
    const raw = csv !== undefined ? csv : (AppStorage.get<string>(KEY_SOLVED_PUZZLES) ?? '');
    if (raw.length === 0) {
      return 0;
    }
    return raw.split(',').filter((s: string) => s.length > 0).length;
  }

  /**
   * 仅统计给定题库 ID 集合中的已破题数，避免每日一题时间戳 ID 导致分子超过题库总数（如 65/60）
   */
  getSolvedCountForIds(validIds: string[], csv?: string): number {
    const raw = csv !== undefined ? csv : (AppStorage.get<string>(KEY_SOLVED_PUZZLES) ?? '');
    if (raw.length === 0 || validIds.length === 0) {
      return 0;
    }
    const solvedSet = new Set<string>(raw.split(',').filter((s: string) => s.length > 0));
    let count = 0;
    for (const id of validIds) {
      if (solvedSet.has(id)) {
        count++;
      }
    }
    return count;
  }

  markDailyPuzzleSolved(dateKey: string): void {
    AppStorage.setOrCreate<string>(KEY_DAILY_SOLVED_DATE, dateKey);
    if (this.prefStore) {
      try {
        this.prefStore.putSync(KEY_DAILY_SOLVED_DATE, dateKey);
        this.prefStore.flush().catch(() => {});
      } catch (_err) {
        // 忽略落盘异常
      }
    }
  }

  isDailyPuzzleSolved(dateKey: string, storedDate?: string): boolean {
    const current = storedDate !== undefined ? storedDate : (AppStorage.get<string>(KEY_DAILY_SOLVED_DATE) ?? '');
    return current === dateKey;
  }

  private flushBatch(entries: [string, number][]): void {
    if (!this.prefStore) {
      return;
    }
    try {
      for (const pair of entries) {
        this.prefStore.putSync(pair[0], pair[1]);
      }
      this.prefStore.flush().catch(() => {});
    } catch (_err) {
      // 忽略落盘异常
    }
  }
}

export const chessStatsService: ChessStatsService = new ChessStatsService();
