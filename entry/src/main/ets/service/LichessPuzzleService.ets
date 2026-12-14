/**
 * Lichess 免费官方题库接入与「每日一题」服务
 * - 支持在线拉取 Lichess 官方免费 API（https://lichess.org/api/puzzle/daily），无需任何 Token
 * - 自动利用 ChessEngine 解析 Lichess 返回的 SAN PGN 与 initialPly，还原精准起始 FEN
 * - 自动将 Lichess 英文战术主题翻译为中文标签与提示语
 * - 本地持久化缓存今日真题；离线环境自动按日历日期无缝映射本地 60 题库中的「每日一题」
 */
import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { http } from '@kit.NetworkKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { ChessEngine } from '../engine/ChessEngine';
import { CHESS_PUZZLES, ChessPuzzle, PuzzleCategory } from '../engine/ChessPuzzles';

const LOG_DOMAIN = 0x3206;
const LOG_TAG = 'AtelierLichess';
const STORE_NAME = 'atelier_lichess_cache';
const KEY_DAILY_DATE = 'cachedDailyDate';
const KEY_DAILY_JSON = 'cachedDailyPuzzleJson';
const KEY_EXTRA_PUZZLES_JSON = 'cachedExtraLichessJson';

interface LichessGamePayload {
  id?: string;
  pgn?: string;
}

interface LichessPuzzlePayload {
  id?: string;
  rating?: number;
  initialPly?: number;
  fen?: string;
  solution?: string[];
  themes?: string[];
}

interface LichessApiResponse {
  game?: LichessGamePayload;
  puzzle?: LichessPuzzlePayload;
}

/**
 * 精选公开高评分 Lichess 真实题号池（供在线「扩充 Lichess 题库」实时拉取，无需登录）
 */
const CURATED_LICHESS_IDS: string[] = [
  '00sHx', '00sJ9', '00sO1', '00sJb',
  '0008Q', '0009B', '000Zo', '000aY', '000h0',
  '000hf', '000lC', '000rO', '00143', '0018S'
];

function pad2(n: number): string {
  return n < 10 ? `0${n}` : `${n}`;
}

export function getTodayDateKey(nowMs?: number): string {
  const d = nowMs !== undefined ? new Date(nowMs) : new Date();
  return `${d.getFullYear()}-${pad2(d.getMonth() + 1)}-${pad2(d.getDate())}`;
}

/**
 * Lichess 官方每日一题按 UTC 00:00 轮换，缓存键使用 UTC 日期，避免本地午夜至早 8 点缓存昨日真题
 */
export function getTodayUtcDateKey(nowMs?: number): string {
  const d = nowMs !== undefined ? new Date(nowMs) : new Date();
  return `${d.getUTCFullYear()}-${pad2(d.getUTCMonth() + 1)}-${pad2(d.getUTCDate())}`;
}

export function formatDateDisplay(dateKey: string): string {
  return dateKey.replace(/-/g, '.');
}

function translateLichessTheme(themes: string[]): [PuzzleCategory, string, string] {
  const set = new Set<string>(themes);
  if (set.has('mateIn1')) {
    return ['mate', 'Lichess · 一步杀', '仔细观察对方王的逃生格，寻找一步将杀！'];
  }
  if (set.has('mateIn2')) {
    return ['mate', 'Lichess · 两步杀', '先寻找强迫将军的先手，两步锁定胜局！'];
  }
  if (set.has('mateIn3') || set.has('mate')) {
    return ['mate', 'Lichess · 连续杀棋', '步步紧逼制造强迫应着，构筑绝杀网！'];
  }
  if (set.has('smotheredMate')) {
    return ['sacrifice', 'Lichess · 闷杀战术', '尝试利用骑士与对手自堵退路的弱点！'];
  }
  if (set.has('backRankMate')) {
    return ['mate', 'Lichess · 底线杀机', '对方底线防卫空虚，瞄准底线发起致命一击！'];
  }
  if (set.has('fork')) {
    return ['fork', 'Lichess · 捉双战术', '寻找同时瞄准对方两个重要目标的落点！'];
  }
  if (set.has('pin') || set.has('skewer')) {
    return ['pin', 'Lichess · 牵制与串击', '留意对方高价值子力是否与王或重子排在同一直线/斜线！'];
  }
  if (set.has('sacrifice') || set.has('deflection') || set.has('attraction')) {
    return ['sacrifice', 'Lichess · 弃子引离', '敢于弃子破坏对方关键护卫，打开制胜通道！'];
  }
  if (set.has('endgame') || set.has('promotion')) {
    return ['endgame', 'Lichess · 残局精粹', '精准计算通路兵升变与王车位置，锁定残局胜势！'];
  }
  return ['sacrifice', 'Lichess · 精选战术', '寻找能够赢得决定性优势的强制战术着法！'];
}

/**
 * 将残局起始 FEN 的半回合计数（halfMoveClock）归零，防止长局残留高计数在解题中途误触发 50 步判和锁死棋盘
 */
export function normalizePuzzleStartFen(fen: string): string {
  const parts = fen.trim().split(/\s+/);
  if (parts.length < 4) {
    return fen.trim();
  }
  const fullMove = parts[5] ?? '1';
  return `${parts[0]} ${parts[1]} ${parts[2]} ${parts[3]} 0 ${fullMove}`;
}

/**
 * 校验并归一化残局起始局面与整条标准解：返回归一化后的标准 UCI 列表（兼容 Lichess 王车易位 UCI 与大小写）
 */
function verifyAndNormalizePuzzleLine(startFen: string, rawSolution: string[]): string[] | undefined {
  if (startFen.trim().length < 10 || !Array.isArray(rawSolution) || rawSolution.length === 0) {
    return undefined;
  }
  const verifyEngine = new ChessEngine();
  verifyEngine.loadFen(startFen);
  if (!verifyEngine.findKing('w') || !verifyEngine.findKing('b') || verifyEngine.isGameOver()) {
    return undefined;
  }
  const normalizedSolution: string[] = [];
  for (const uci of rawSolution) {
    if (typeof uci !== 'string' || uci.trim().length < 4) {
      return undefined;
    }
    const stepMove = verifyEngine.findLegalMoveByUci(uci);
    if (!stepMove) {
      return undefined;
    }
    normalizedSolution.push(verifyEngine.moveToUci(stepMove));
    verifyEngine.makeMove(stepMove);
  }
  return normalizedSolution;
}

/**
 * 将 Lichess API 返回的 JSON 解析并校验为本地可直接游玩的 ChessPuzzle（纯函数，可单元测试）
 */
export function parseLichessApiPayload(
  payload: LichessApiResponse,
  indexLabel: string,
  titlePrefix: string
): ChessPuzzle | undefined {
  const game = payload.game;
  const puz = payload.puzzle;
  if (!puz || !puz.id || !Array.isArray(puz.solution) || puz.solution.length === 0) {
    return undefined;
  }
  const firstSolutionUci = puz.solution[0];
  if (typeof firstSolutionUci !== 'string' || firstSolutionUci.trim().length < 4) {
    return undefined;
  }

  let startFen: string = '';
  let normalizedSolution: string[] | undefined = undefined;

  // 1. 优先采用 Lichess API 直接下发的 puzzle.fen（更精准且无需重放近百步 PGN）
  if (typeof puz.fen === 'string' && puz.fen.trim().length >= 10) {
    const candidateFen = normalizePuzzleStartFen(puz.fen);
    const verified = verifyAndNormalizePuzzleLine(candidateFen, puz.solution);
    if (verified) {
      startFen = candidateFen;
      normalizedSolution = verified;
    }
  }

  // 2. 回退路径：从 game.pgn 按 initialPly 还原起始局面（兼容仅提供 PGN 的响应）
  if (!normalizedSolution && game && typeof game.pgn === 'string' && game.pgn.trim().length > 0) {
    const rawTokens = game.pgn
      .replace(/\[[^\]]*\]/g, ' ')
      .replace(/\{[^}]*\}/g, ' ')
      .replace(/\([^)]*\)/g, ' ')
      .replace(/\$\d+/g, ' ')
      .replace(/\d+\.\.\./g, ' ')
      .replace(/\d+\./g, ' ')
      .trim()
      .split(/\s+/)
      .filter((tok: string) => tok.length > 0 && tok !== '*' && tok !== '1-0' && tok !== '0-1' && tok !== '1/2-1/2');

    const initialPly = (typeof puz.initialPly === 'number' && Number.isInteger(puz.initialPly))
      ? puz.initialPly
      : rawTokens.length;

    // Lichess API 的 initialPly 通常是 0-based（需要走到 initialPly + 1 步），兼容检查 initialPly + 1 与 initialPly
    const candidateTargets: number[] = [initialPly + 1, initialPly];
    for (const targetCount of candidateTargets) {
      if (!Number.isInteger(targetCount) || targetCount < 0 || targetCount > rawTokens.length) {
        continue;
      }
      const eng = new ChessEngine();
      let ok = true;
      for (let i = 0; i < targetCount; i++) {
        const m = eng.findLegalMoveBySan(rawTokens[i]);
        if (!m) {
          ok = false;
          break;
        }
        eng.makeMove(m);
      }
      if (!ok) {
        continue;
      }
      const candidateFen = normalizePuzzleStartFen(eng.toFen());
      const verified = verifyAndNormalizePuzzleLine(candidateFen, puz.solution);
      if (verified) {
        startFen = candidateFen;
        normalizedSolution = verified;
        break;
      }
    }
  }

  if (!normalizedSolution || startFen.length === 0) {
    return undefined;
  }

  const startEngine = new ChessEngine();
  startEngine.loadFen(startFen);
  const playerColor = startEngine.getTurn();

  const rating = puz.rating ?? 1500;
  const difficulty = rating < 1300 ? 1 : (rating < 1750 ? 2 : 3);
  const themes = puz.themes ?? [];
  const translated = translateLichessTheme(themes);

  return {
    id: `lichess_${puz.id}`,
    indexLabel: indexLabel,
    title: `${titlePrefix} #${puz.id}`,
    themeTag: `${translated[1]} · ELO ${rating}`,
    category: translated[0],
    difficulty: difficulty,
    rating: rating,
    playerColor: playerColor,
    fen: startFen,
    solutionUci: normalizedSolution,
    hintText: translated[2],
    isLichessOnline: true,
    lichessId: puz.id
  };
}

interface FetchPuzzleResult {
  puzzle?: ChessPuzzle;
  networkAbort: boolean;
}

function isValidCachedPuzzle(item: ChessPuzzle | undefined): boolean {
  if (!item) {
    return false;
  }
  if (
    typeof item.id !== 'string' ||
    item.id.length === 0 ||
    typeof item.fen !== 'string' ||
    item.fen.length < 10 ||
    (item.playerColor !== 'w' && item.playerColor !== 'b') ||
    !Array.isArray(item.solutionUci) ||
    item.solutionUci.length === 0
  ) {
    return false;
  }
  const normalizedFen = normalizePuzzleStartFen(item.fen);
  const verified = verifyAndNormalizePuzzleLine(normalizedFen, item.solutionUci);
  if (!verified) {
    return false;
  }
  const eng = new ChessEngine();
  eng.loadFen(normalizedFen);
  if (eng.getTurn() !== item.playerColor) {
    return false;
  }
  // 原地规范化旧缓存中的 halfMoveClock 与 solutionUci，避免残留旧脏数据
  item.fen = normalizedFen;
  item.solutionUci = verified;
  return true;
}

class LichessPuzzleService {
  private prefStore: preferences.Preferences | undefined = undefined;
  private cachedDailyPuzzle: ChessPuzzle | undefined = undefined;
  private cachedDailyUtcDate: string = '';
  private extraPuzzles: ChessPuzzle[] = [];
  private isSyncingExtra: boolean = false;
  private initialized: boolean = false;

  init(context: common.UIAbilityContext): void {
    if (this.initialized) {
      return;
    }
    this.initialized = true;
    try {
      const store = preferences.getPreferencesSync(context, { name: STORE_NAME });
      this.prefStore = store;
      this.hydrateFromStore(store);
    } catch (_err) {
      preferences.getPreferences(context, { name: STORE_NAME }).then((store: preferences.Preferences) => {
        this.prefStore = store;
        this.hydrateFromStore(store);
      }).catch(() => {});
    }
  }

  private hydrateFromStore(store: preferences.Preferences): void {
    try {
      this.cachedDailyUtcDate = store.getSync(KEY_DAILY_DATE, '') as string;
      const rawDaily = store.getSync(KEY_DAILY_JSON, '') as string;
      if (rawDaily.length > 0) {
        const parsedDaily = JSON.parse(rawDaily) as ChessPuzzle;
        this.cachedDailyPuzzle = isValidCachedPuzzle(parsedDaily) ? parsedDaily : undefined;
      }
    } catch (_err) {
      this.cachedDailyPuzzle = undefined;
      this.cachedDailyUtcDate = '';
    }
    try {
      const rawExtra = store.getSync(KEY_EXTRA_PUZZLES_JSON, '') as string;
      if (rawExtra.length > 0) {
        const list = JSON.parse(rawExtra) as ChessPuzzle[];
        if (Array.isArray(list)) {
          this.extraPuzzles = list.filter((p: ChessPuzzle) => isValidCachedPuzzle(p));
        }
      }
    } catch (_err) {
      this.extraPuzzles = [];
    }
  }

  /**
   * 离线兜底每日一题：按日历日期稳定映射到内置 60 道精品题库
   */
  getOfflineDailyPuzzle(dateKey?: string): ChessPuzzle {
    const key = dateKey ?? getTodayDateKey();
    let hash = 0;
    for (let i = 0; i < key.length; i++) {
      hash = ((hash * 31) + key.charCodeAt(i)) % 2147483647;
    }
    const idx = Math.abs(hash) % CHESS_PUZZLES.length;
    const base = CHESS_PUZZLES[idx];
    return {
      id: `daily_${key}_${base.id}`,
      indexLabel: '今日',
      title: base.title,
      themeTag: `${base.themeTag} · ELO ${base.rating}`,
      category: base.category,
      difficulty: base.difficulty,
      rating: base.rating,
      playerColor: base.playerColor,
      fen: base.fen,
      solutionUci: base.solutionUci.slice(),
      hintText: base.hintText,
      isLichessOnline: false
    };
  }

  getCurrentDailyPuzzle(): ChessPuzzle {
    const utcToday = getTodayUtcDateKey();
    if (this.cachedDailyUtcDate === utcToday && this.cachedDailyPuzzle !== undefined) {
      return this.cachedDailyPuzzle;
    }
    return this.getOfflineDailyPuzzle(getTodayDateKey());
  }

  getAllPuzzles(): ChessPuzzle[] {
    return CHESS_PUZZLES.concat(this.extraPuzzles);
  }

  getExtraPuzzlesCount(): number {
    return this.extraPuzzles.length;
  }

  /**
   * 在线同步 Lichess 官方每日一题（https://lichess.org/api/puzzle/daily）
   */
  async syncLichessDailyPuzzle(): Promise<ChessPuzzle | undefined> {
    const utcToday = getTodayUtcDateKey();
    const res = await this.fetchEndpoint('https://lichess.org/api/puzzle/daily', '今日', 'Lichess 每日真题');
    if (!res.puzzle) {
      return undefined;
    }
    this.cachedDailyUtcDate = utcToday;
    this.cachedDailyPuzzle = res.puzzle;
    if (this.prefStore) {
      try {
        this.prefStore.putSync(KEY_DAILY_DATE, utcToday);
        this.prefStore.putSync(KEY_DAILY_JSON, JSON.stringify(res.puzzle));
        this.prefStore.flush().catch(() => {});
      } catch (_err) {
        // 忽略落盘异常
      }
    }
    return res.puzzle;
  }

  /**
   * 从 Lichess 公开题库批量拉取额外真题并持久化缓存到本地
   */
  async syncExtraLichessPuzzles(batchSize: number = 5): Promise<number> {
    if (this.isSyncingExtra) {
      return 0;
    }
    this.isSyncingExtra = true;
    let addedCount = 0;
    try {
      const existingIds = new Set<string>(this.extraPuzzles.map((p: ChessPuzzle) => p.lichessId ?? ''));
      const pending = CURATED_LICHESS_IDS.filter((id: string) => !existingIds.has(id)).slice(0, batchSize);

      for (const lichessId of pending) {
        const nextNum = CHESS_PUZZLES.length + this.extraPuzzles.length + 1;
        const idxLabel = `${nextNum}`;
        const res = await this.fetchEndpoint(`https://lichess.org/api/puzzle/${lichessId}`, idxLabel, 'Lichess 题库');
        if (res.networkAbort) {
          // 离线/超时/限流时立即终止后续请求，避免连续多次超时卡顿
          break;
        }
        if (res.puzzle && !existingIds.has(lichessId)) {
          existingIds.add(lichessId);
          this.extraPuzzles.push(res.puzzle);
          addedCount++;
        }
      }

      if (addedCount > 0 && this.prefStore) {
        try {
          this.prefStore.putSync(KEY_EXTRA_PUZZLES_JSON, JSON.stringify(this.extraPuzzles));
          this.prefStore.flush().catch(() => {});
        } catch (_err) {
          // 忽略落盘异常
        }
      }
    } finally {
      this.isSyncingExtra = false;
    }
    return addedCount;
  }

  private async fetchEndpoint(url: string, indexLabel: string, titlePrefix: string): Promise<FetchPuzzleResult> {
    const client = http.createHttp();
    try {
      const resp = await client.request(url, {
        method: http.RequestMethod.GET,
        usingCache: false,
        connectTimeout: 5500,
        readTimeout: 7000,
        expectDataType: http.HttpDataType.STRING,
        header: {
          'Accept': 'application/json',
          'User-Agent': 'AtelierChess-HarmonyOS/1.0'
        }
      });
      if (resp.responseCode === 429 || resp.responseCode >= 500) {
        hilog.warn(LOG_DOMAIN, LOG_TAG, 'lichess rate/server error %{public}d for %{public}s', resp.responseCode, url);
        return { networkAbort: true };
      }
      if (resp.responseCode !== 200 || typeof resp.result !== 'string') {
        hilog.warn(LOG_DOMAIN, LOG_TAG, 'lichess http status %{public}d for %{public}s', resp.responseCode, url);
        return { networkAbort: false };
      }
      const parsed = JSON.parse(resp.result) as LichessApiResponse;
      return {
        puzzle: parseLichessApiPayload(parsed, indexLabel, titlePrefix),
        networkAbort: false
      };
    } catch (err) {
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'lichess fetch failed: %{public}s', JSON.stringify(err));
      return { networkAbort: true };
    } finally {
      client.destroy();
    }
  }
}

export const lichessPuzzleService: LichessPuzzleService = new LichessPuzzleService();
