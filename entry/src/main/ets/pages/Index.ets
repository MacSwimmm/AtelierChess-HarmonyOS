/**
 * Atelier Chess（格弈）主页面
 * 双主题体系：
 * - 素影（Light · Sunlit Atelier）：日光石灰华建筑摄影舞台 + 深松柏青单一强调色 + 三层高透光学液态玻璃
 * - 影金（Dark · Midnight Gold）：Cinematic 电影暗场暖金极光丝浪 + 暗场高通透液态玻璃
 * 核心能力：原生 Stockfish 11 C++ 引擎人机对弈 + 同机双人面对面 180° 对弈 + GPU 零卡顿落盘动画 + 弹簧滑动交互。
 */
import { ConfigurationConstant } from '@kit.AbilityKit';
import { curves, display, window } from '@kit.ArkUI';
import { ChessBoardCanvas } from '../components/ChessBoardCanvas';
import { CinematicBackdrop } from '../components/CinematicBackdrop';
import { LuminousCausticsLayer } from '../components/LuminousCausticsLayer';
import {
  CinematicGoldButton,
  FloatingLiquidGlassDock,
  GlassDockAction,
  GlassOpticalRim,
  LiquidGlassCard
} from '../components/LiquidGlassDock';
import {
  LiquidGlassToggle,
  LiquidSlidingChipBar,
  LiquidSlidingSegment,
  SpringPillButton
} from '../components/SpringControls';
import { ChessEngine } from '../engine/ChessEngine';
import { CHESS_PUZZLES, ChessPuzzle } from '../engine/ChessPuzzles';
import {
  AI_DIFFICULTY_PRESETS,
  AiDifficultyPreset,
  ChessMove,
  GameMode,
  GameStatus,
  MaterialSummary,
  MoveRecord,
  Piece,
  PieceColor,
  PieceKind,
  SquareCoord,
  TabletopOrientation,
  TIME_CONTROL_PRESETS,
  TimeControlPreset
} from '../engine/ChessTypes';
import { detectOpening, OpeningInfo } from '../engine/OpeningBook';
import { stockfishService } from '../engine/StockfishService';
import {
  AtelierMetrics,
  AtelierThemeColors,
  getAtelierTheme,
  glassBlurRadius,
  glassBrightness,
  glassSaturation,
  ThemeMode
} from '../model/AtelierTheme';
import { chessStatsService } from '../service/ChessStatsService';
import { feedbackService } from '../service/FeedbackService';

type ScreenView = 'home' | 'game';

interface PromotionChoice {
  kind: PieceKind;
  zhLabel: string;
  enCode: string;
  glyphWhite: string;
  glyphBlack: string;
}

interface PlyEvalRecord {
  ply: number;
  whiteCp: number;
  whiteRatio: number;
}

const PROMOTION_CHOICES: PromotionChoice[] = [
  { kind: 'q', zhLabel: '后', enCode: 'Q', glyphWhite: '♕', glyphBlack: '♛' },
  { kind: 'r', zhLabel: '车', enCode: 'R', glyphWhite: '♖', glyphBlack: '♜' },
  { kind: 'b', zhLabel: '象', enCode: 'B', glyphWhite: '♗', glyphBlack: '♝' },
  { kind: 'n', zhLabel: '马', enCode: 'N', glyphWhite: '♘', glyphBlack: '♞' }
];

@Entry
@Component
struct Index {
  @StorageProp('topSafePx') topSafePx: number = 0;
  @StorageProp('bottomSafePx') bottomSafePx: number = 0;
  // 振动 / 音效 / 专业模式开关（由 FeedbackService 持久化并同步到 AppStorage）
  @StorageProp('hapticEnabled') hapticEnabled: boolean = true;
  @StorageProp('soundEnabled') soundEnabled: boolean = true;
  @StorageProp('proModeEnabled') proModeEnabled: boolean = false;
  // 个人战绩与残局通关进度（由 ChessStatsService 持久化并实时同步）
  @StorageProp('statsTotalGames') statsTotalGames: number = 0;
  @StorageProp('statsWins') statsWins: number = 0;
  @StorageProp('statsDraws') statsDraws: number = 0;
  @StorageProp('statsLosses') statsLosses: number = 0;
  @StorageProp('statsBestStreak') statsBestStreak: number = 0;
  @StorageProp('statsSolvedPuzzlesCsv') statsSolvedPuzzlesCsv: string = '';

  // 双主题与页面导航状态
  @State private themeMode: ThemeMode = 'light';
  @State private currentScreen: ScreenView = 'home';
  @State private gameMode: GameMode = 'ai';
  @State private selectedDifficultyIdx: number = 2; // 默认俱乐部
  @State private selectedTimeControlIdx: number = 0; // 默认不限时
  @State private humanColor: PieceColor = 'w';
  @State private tabletopOrientation: TabletopOrientation = 'face_to_face';

  // 对弈计时钟状态
  @State private whiteTimeMs: number = 0;
  @State private blackTimeMs: number = 0;
  @State private timeoutLoser: PieceColor | undefined = undefined;
  private clockTimer: number = -1;
  private lastClockTickMs: number = 0;

  // 开局百科识别 + 无损对局复盘状态
  @State private currentOpening: OpeningInfo | undefined = undefined;
  @State private replayPly: number = -1; // -1 表示实时对局；>= 0 表示复盘到第 replayPly 半步
  private matchResultRecorded: boolean = false;

  // 精选战术残局状态
  @State private showPuzzleBrowser: boolean = false;
  @State private puzzleBackPressed: boolean = false;
  @State private currentPuzzleIdx: number = 0;
  @State private puzzleStep: number = 0;
  @State private puzzleSolvedCurrent: boolean = false;
  @State private puzzleFeedbackText: string = '';
  @State private puzzleFeedbackIsError: boolean = false;
  @State private isPuzzleBusy: boolean = false;
  private puzzleTimer: number = -1;

  // 首页双次级玻璃按钮按压状态 + 海洋双棋子轻触拨动序号
  @State private local2pBtnPressed: boolean = false;
  @State private puzzleEntryBtnPressed: boolean = false;
  @State private seaReactionSeq: number = 0;

  // 棋局核心状态
  private engine: ChessEngine = new ChessEngine();
  @State private boardVersion: number = 0;
  @State private moveAnimSeq: number = 0;
  @State private boardMatrix: (Piece | undefined)[][] = [];
  @State private currentTurn: PieceColor = 'w';
  @State private moveNumber: number = 1;
  @State private gameStatus: GameStatus = 'playing';
  @State private boardFlipped: boolean = false;
  @State private selectedSquare: SquareCoord | undefined = undefined;
  @State private legalTargets: ChessMove[] = [];
  @State private lastMove: ChessMove | undefined = undefined;
  @State private hintMove: ChessMove | undefined = undefined;
  @State private checkedKingSquare: SquareCoord | undefined = undefined;
  @State private moveHistory: MoveRecord[] = [];
  @State private materialSummary: MaterialSummary = {
    whiteCaptured: [],
    blackCaptured: [],
    whiteAdvantage: 0
  };

  // Stockfish 引擎异步状态 + 态势透视 / 恶手刹停 / 整局胜势曲线 / 底部白话轻提示
  @State private isAiThinking: boolean = false;
  @State private isHintLoading: boolean = false;
  @State private evalLabel: string = '0.0';
  @State private evalWhiteCp: number = 0;
  @State private evalWhiteRatio: number = 0.5;
  @State private evalDepth: number = 0;
  @State private tacticalSightEnabled: boolean = false;
  @State private sightBtnPressed: boolean = false;
  @State private stripNoticeText: string = '';
  @State private stripNoticeIsAccent: boolean = true;
  @State private coachBannerKind: string = ''; // '' | 'blunder' | 'brilliant'
  @State private coachBannerText: string = '';
  @State private turningPointPly: number = -1;
  @State private turningPointSwingLabel: string = '';
  private searchToken: number = 0;
  private lastHumanEvalCp: number = 0;
  private coachAutoHideTimer: number = -1;
  private stripNoticeTimer: number = -1;
  private plyEvalRecords: PlyEvalRecord[] = [];
  private sparklineSettings: RenderingContextSettings = new RenderingContextSettings(true);
  private sparklineCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.sparklineSettings);

  // 液态玻璃浮层与按压反馈状态
  @State private pendingPromotionMoves: ChessMove[] = [];
  @State private showSettingsSheet: boolean = false;
  @State private showResultSheet: boolean = false;
  @State private backBtnPressed: boolean = false;
  @State private themeBtnPressed: boolean = false;
  @State private gearBtnPressed: boolean = false;
  @State private settingsBackPressed: boolean = false;
  @State private previewBtnPressed: boolean = false;
  // 独立设置页（覆盖在首页/对弈之上，关闭后棋局状态完整保留）
  @State private showSettingsPage: boolean = false;

  private readonly difficultyLabels: string[] = AI_DIFFICULTY_PRESETS.map((p: AiDifficultyPreset) => p.label);
  private readonly timeControlLabels: string[] = TIME_CONTROL_PRESETS.map((p: TimeControlPreset) => p.label);
  private readonly sideLabels: string[] = ['执白', '执黑'];
  private readonly modeLabels: string[] = ['人机 Stockfish', '同机双人 2P'];
  private readonly themeLabels: string[] = ['☼ 素影浅色', '☾ 影金暗色'];

  // 响应式棋盘尺寸
  @State private boardSizeVp: number = 344;
  private moveListScroller: Scroller = new Scroller();

  private t(): AtelierThemeColors {
    return getAtelierTheme(this.themeMode);
  }

  aboutToAppear(): void {
    this.computeBoardSize();
    this.syncFromEngine();
    this.syncStatusBarColor();
    stockfishService.ensureInitialized();
  }

  aboutToDisappear(): void {
    this.stopClock();
    this.clearPuzzleTimer();
    this.clearCoachTimer();
    this.clearStripNoticeTimer();
  }

  private clearStripNoticeTimer(): void {
    if (this.stripNoticeTimer !== -1) {
      clearTimeout(this.stripNoticeTimer);
      this.stripNoticeTimer = -1;
    }
  }

  private clearStripNotice(): void {
    this.clearStripNoticeTimer();
    this.stripNoticeText = '';
  }

  /**
   * 底部液态玻璃条短暂展示一句大白话提示，到点自动收起恢复记谱流
   */
  private showStripNotice(text: string, durationMs: number, isAccent: boolean = true): void {
    this.clearStripNoticeTimer();
    this.stripNoticeText = text;
    this.stripNoticeIsAccent = isAccent;
    this.stripNoticeTimer = setTimeout(() => {
      this.stripNoticeTimer = -1;
      this.stripNoticeText = '';
    }, durationMs);
  }

  /**
   * 将冷冰冰的引擎厘兵评分翻译成以「你」为视角的大白话局势词
   */
  private getFriendlyEvalLabel(): string {
    const sign = this.humanColor === 'w' ? 1 : -1;
    const hcp = this.evalWhiteCp * sign;
    if (hcp >= 9000) {
      return '可绝杀';
    }
    if (hcp <= -9000) {
      return '危局';
    }
    if (hcp >= 420) {
      return '你大优';
    }
    if (hcp >= 160) {
      return '你占优';
    }
    if (hcp >= 55) {
      return '你小优';
    }
    if (hcp <= -420) {
      return '很危险';
    }
    if (hcp <= -160) {
      return '偏危险';
    }
    if (hcp <= -55) {
      return '略被动';
    }
    return '均势';
  }

  private getFriendlyEvalDetail(): string {
    const sign = this.humanColor === 'w' ? 1 : -1;
    const hcp = this.evalWhiteCp * sign;
    const tag = this.getFriendlyEvalLabel();
    if (Math.abs(hcp) >= 9000) {
      return hcp > 0 ? '局势解读：你已握有强制杀棋机会' : '局势解读：对手已形成杀网，请立刻防守';
    }
    const pawns = (Math.abs(hcp) / 100.0).toFixed(1);
    if (Math.abs(hcp) < 55) {
      return `局势解读：双方势均力敌（评分 ${this.evalLabel}）`;
    }
    return hcp > 0
      ? `局势解读：${tag}，约领先对手 ${pawns} 个兵（${this.evalLabel}）`
      : `局势解读：${tag}，约落后对手 ${pawns} 个兵（${this.evalLabel}）`;
  }

  private clearCoachTimer(): void {
    if (this.coachAutoHideTimer !== -1) {
      clearTimeout(this.coachAutoHideTimer);
      this.coachAutoHideTimer = -1;
    }
  }

  private dismissCoachBanner(): void {
    this.clearCoachTimer();
    this.coachBannerKind = '';
    this.coachBannerText = '';
  }

  private resetCoachAndEvalCurve(): void {
    this.dismissCoachBanner();
    this.lastHumanEvalCp = 0;
    this.plyEvalRecords = [{ ply: 0, whiteCp: 0, whiteRatio: 0.5 }];
    this.turningPointPly = -1;
    this.turningPointSwingLabel = '';
  }

  private recordPlyEvalAndCheckCoach(ply: number, whiteCp: number, whiteRatio: number): void {
    // 截断因悔棋失效的后续评估记录，并追加当前半步评估
    this.plyEvalRecords = this.plyEvalRecords.filter((rec: PlyEvalRecord) => rec.ply < ply);
    this.plyEvalRecords.push({ ply: ply, whiteCp: whiteCp, whiteRatio: whiteRatio });

    // 实时重算整局最大转折点（相邻两次评估波动绝对值最大的半步）
    let maxSwing = 0;
    let bestPly = -1;
    let bestSignedSwing = 0;
    for (let i = 1; i < this.plyEvalRecords.length; i++) {
      const prev = this.plyEvalRecords[i - 1];
      const curr = this.plyEvalRecords[i];
      const clampedPrev = Math.max(-1000, Math.min(1000, prev.whiteCp));
      const clampedCurr = Math.max(-1000, Math.min(1000, curr.whiteCp));
      const swing = Math.abs(clampedCurr - clampedPrev);
      if (swing > maxSwing) {
        maxSwing = swing;
        bestPly = curr.ply;
        bestSignedSwing = clampedCurr - clampedPrev;
      }
    }
    if (bestPly > 0 && maxSwing >= 120) {
      this.turningPointPly = bestPly;
      const sign = bestSignedSwing >= 0 ? '+' : '-';
      this.turningPointSwingLabel = `${sign}${(Math.abs(bestSignedSwing) / 100.0).toFixed(1)}`;
    }

    // 恶手刹停（Blunder Brake）与妙手定格判定
    const humanSign = this.humanColor === 'w' ? 1 : -1;
    const currHumanCp = whiteCp * humanSign;
    const prevHumanCp = this.lastHumanEvalCp;
    const dropCp = prevHumanCp - currHumanCp;
    this.lastHumanEvalCp = currHumanCp;

    if (ply < 2 || Math.abs(prevHumanCp) >= 1200) {
      return;
    }

    if (dropCp >= 220) {
      this.clearCoachTimer();
      this.clearStripNotice();
      this.coachBannerKind = 'blunder';
      if (currHumanCp <= -9000) {
        this.coachBannerText = '危险 · 踏入杀网';
      } else {
        const dropStr = Math.min(9.9, dropCp / 100.0).toFixed(1);
        this.coachBannerText = `这步亏了 (-${dropStr})`;
      }
      feedbackService.tap();
    } else if (dropCp <= -180) {
      this.clearCoachTimer();
      this.clearStripNotice();
      this.coachBannerKind = 'brilliant';
      const gainStr = Math.min(9.9, Math.abs(dropCp) / 100.0).toFixed(1);
      this.coachBannerText = `✦ 漂亮！这步赚大了 (+${gainStr})`;
      this.coachAutoHideTimer = setTimeout(() => {
        if (this.coachBannerKind === 'brilliant') {
          this.coachBannerKind = '';
          this.coachBannerText = '';
        }
      }, 3400);
    }
  }

  /**
   * 恶手刹停一键「一念重走」或「看正解」
   */
  private handleBlunderRetry(showBestMove: boolean): void {
    this.dismissCoachBanner();
    this.handleUndo();
    if (showBestMove && !this.isMatchEnded()) {
      setTimeout(() => {
        this.requestHint();
      }, 80);
    }
  }

  /**
   * 终局卡内绘制整局胜势曲线（标注白黑胜率走向与最大转折手）
   */
  private drawEvalSparkline(): void {
    const w = this.sparklineCtx.width;
    const h = this.sparklineCtx.height;
    if (w <= 0 || h <= 0 || this.plyEvalRecords.length < 2) {
      return;
    }
    const ctx = this.sparklineCtx;
    ctx.clearRect(0, 0, w, h);

    const padX = 8;
    const padY = 8;
    const plotW = Math.max(1, w - padX * 2);
    const plotH = Math.max(1, h - padY * 2);
    const midY = padY + plotH / 2;
    const isDark = this.t().isDark;

    // 均势虚线（50%）
    ctx.save();
    ctx.strokeStyle = isDark ? 'rgba(243, 239, 232, 0.16)' : 'rgba(29, 34, 31, 0.14)';
    ctx.lineWidth = 1;
    ctx.setLineDash([3, 3]);
    ctx.beginPath();
    ctx.moveTo(padX, midY);
    ctx.lineTo(w - padX, midY);
    ctx.stroke();
    ctx.restore();

    const n = this.plyEvalRecords.length;
    const getX = (idx: number): number => padX + (idx / Math.max(1, n - 1)) * plotW;
    const getY = (ratio: number): number => padY + (1.0 - Math.max(0.04, Math.min(0.96, ratio))) * plotH;

    // 曲线下方柔和渐层填充
    ctx.beginPath();
    ctx.moveTo(getX(0), h - padY);
    for (let i = 0; i < n; i++) {
      ctx.lineTo(getX(i), getY(this.plyEvalRecords[i].whiteRatio));
    }
    ctx.lineTo(getX(n - 1), h - padY);
    ctx.closePath();

    const fillGrad = ctx.createLinearGradient(0, padY, 0, h - padY);
    fillGrad.addColorStop(0.0, isDark ? 'rgba(228, 192, 99, 0.34)' : 'rgba(35, 89, 76, 0.28)');
    fillGrad.addColorStop(1.0, isDark ? 'rgba(228, 192, 99, 0.02)' : 'rgba(35, 89, 76, 0.02)');
    ctx.fillStyle = fillGrad;
    ctx.fill();

    // 胜势主折线
    ctx.beginPath();
    for (let i = 0; i < n; i++) {
      const px = getX(i);
      const py = getY(this.plyEvalRecords[i].whiteRatio);
      if (i === 0) {
        ctx.moveTo(px, py);
      } else {
        ctx.lineTo(px, py);
      }
    }
    ctx.strokeStyle = this.t().accent;
    ctx.lineWidth = 2.0;
    ctx.lineJoin = 'round';
    ctx.lineCap = 'round';
    ctx.stroke();

    // 标注整局最大转折点圆环
    if (this.turningPointPly > 0) {
      let tpIdx = -1;
      for (let i = 0; i < n; i++) {
        if (this.plyEvalRecords[i].ply === this.turningPointPly) {
          tpIdx = i;
          break;
        }
      }
      if (tpIdx >= 0) {
        const tx = getX(tpIdx);
        const ty = getY(this.plyEvalRecords[tpIdx].whiteRatio);
        ctx.beginPath();
        ctx.arc(tx, ty, 5.5, 0, Math.PI * 2);
        ctx.fillStyle = isDark ? 'rgba(255, 107, 107, 0.28)' : 'rgba(197, 70, 62, 0.24)';
        ctx.fill();

        ctx.beginPath();
        ctx.arc(tx, ty, 2.8, 0, Math.PI * 2);
        ctx.fillStyle = this.t().checkStamp;
        ctx.fill();
      }
    }
  }

  private getTimeControl(): TimeControlPreset {
    return TIME_CONTROL_PRESETS[this.selectedTimeControlIdx];
  }

  private isClockEnabled(): boolean {
    return this.gameMode !== 'puzzle' && this.getTimeControl().initialSeconds > 0;
  }

  private isMatchEnded(): boolean {
    return this.engine.isGameOver() || this.timeoutLoser !== undefined || (this.gameMode === 'puzzle' && this.puzzleSolvedCurrent);
  }

  private startClock(): void {
    this.stopClock();
    if (!this.isClockEnabled()) {
      return;
    }
    this.lastClockTickMs = Date.now();
    this.clockTimer = setInterval(() => {
      const now = Date.now();
      const delta = Math.min(1000, Math.max(0, now - this.lastClockTickMs));
      this.lastClockTickMs = now;
      if (
        this.currentScreen !== 'game' ||
        this.isMatchEnded() ||
        this.showSettingsSheet ||
        this.showSettingsPage ||
        this.showPuzzleBrowser ||
        this.replayPly >= 0 ||
        this.moveHistory.length === 0
      ) {
        return;
      }
      if (this.currentTurn === 'w') {
        this.whiteTimeMs = Math.max(0, this.whiteTimeMs - delta);
        if (this.whiteTimeMs <= 0) {
          this.handleTimeout('w');
        }
      } else {
        this.blackTimeMs = Math.max(0, this.blackTimeMs - delta);
        if (this.blackTimeMs <= 0) {
          this.handleTimeout('b');
        }
      }
    }, 200);
  }

  private stopClock(): void {
    if (this.clockTimer !== -1) {
      clearInterval(this.clockTimer);
      this.clockTimer = -1;
    }
  }

  private clearPuzzleTimer(): void {
    if (this.puzzleTimer !== -1) {
      clearTimeout(this.puzzleTimer);
      this.puzzleTimer = -1;
    }
  }

  private applyClockIncrement(movedColor: PieceColor): void {
    if (!this.isClockEnabled() || this.moveHistory.length <= 1) {
      return;
    }
    const incMs = this.getTimeControl().incrementSeconds * 1000;
    if (incMs <= 0) {
      return;
    }
    if (movedColor === 'w') {
      this.whiteTimeMs += incMs;
    } else {
      this.blackTimeMs += incMs;
    }
  }

  private handleTimeout(loser: PieceColor): void {
    this.timeoutLoser = loser;
    this.stopClock();
    this.searchToken++;
    stockfishService.stopSearch();
    this.isAiThinking = false;
    this.recordAiOutcomeIfNeeded();
    this.showResultSheet = true;
  }

  private formatClockMs(ms: number): string {
    const totalSec = Math.ceil(Math.max(0, ms) / 1000);
    const mins = Math.floor(totalSec / 60);
    const secs = totalSec % 60;
    const mStr = mins < 10 ? `0${mins}` : `${mins}`;
    const sStr = secs < 10 ? `0${secs}` : `${secs}`;
    return `${mStr}:${sStr}`;
  }

  private recordAiOutcomeIfNeeded(): void {
    if (this.gameMode !== 'ai' || this.matchResultRecorded) {
      return;
    }
    if (this.timeoutLoser !== undefined) {
      this.matchResultRecorded = true;
      chessStatsService.recordGameResult(this.timeoutLoser === this.humanColor ? 'loss' : 'win');
      return;
    }
    if (!this.engine.isGameOver()) {
      return;
    }
    this.matchResultRecorded = true;
    if (this.gameStatus === 'checkmate') {
      const winner: PieceColor = this.currentTurn === 'w' ? 'b' : 'w';
      chessStatsService.recordGameResult(winner === this.humanColor ? 'win' : 'loss');
    } else {
      chessStatsService.recordGameResult('draw');
    }
  }

  private getCurrentPuzzle(): ChessPuzzle {
    return CHESS_PUZZLES[this.currentPuzzleIdx];
  }

  private startPuzzle(idx: number): void {
    const safeIdx = ((idx % CHESS_PUZZLES.length) + CHESS_PUZZLES.length) % CHESS_PUZZLES.length;
    this.currentPuzzleIdx = safeIdx;
    const puzzle = CHESS_PUZZLES[safeIdx];

    this.searchToken++;
    stockfishService.stopSearch();
    this.stopClock();
    this.clearPuzzleTimer();

    this.gameMode = 'puzzle';
    this.engine.loadFen(puzzle.fen);
    this.puzzleStep = 0;
    this.puzzleSolvedCurrent = false;
    this.puzzleFeedbackText = puzzle.themeTag;
    this.puzzleFeedbackIsError = false;
    this.isPuzzleBusy = false;
    this.replayPly = -1;
    this.timeoutLoser = undefined;
    this.currentOpening = undefined;

    this.selectedSquare = undefined;
    this.legalTargets = [];
    this.hintMove = undefined;
    this.dismissCoachBanner();
    this.pendingPromotionMoves = [];
    this.showPuzzleBrowser = false;
    this.showSettingsSheet = false;
    this.showResultSheet = false;
    this.isAiThinking = false;
    this.isHintLoading = false;

    this.boardFlipped = (puzzle.playerColor === 'b');
    this.moveAnimSeq = 0;
    this.currentScreen = 'game';
    this.syncStatusBarColor();
    this.syncFromEngine();
  }

  private enterReplayAt(ply: number): void {
    if (this.moveHistory.length === 0) {
      return;
    }
    const clamped = Math.max(0, Math.min(ply, this.moveHistory.length));
    this.replayPly = clamped;
    this.selectedSquare = undefined;
    this.legalTargets = [];
    this.hintMove = undefined;
    this.showResultSheet = false;
    this.moveAnimSeq = 0;
    const snap = this.engine.getSnapshotAtPly(clamped);
    this.boardMatrix = snap.boardMatrix;
    this.lastMove = snap.lastMove;
    this.checkedKingSquare = snap.checkedKingSquare;
    this.boardVersion++;
  }

  private exitReplay(): void {
    if (this.replayPly < 0) {
      return;
    }
    this.replayPly = -1;
    this.moveAnimSeq = 0;
    this.syncFromEngine();
  }

  private syncStatusBarColor(): void {
    // 素影日光底 → 深玄武岩松柏文字；影金暗场 → 暖白文字
    const contentColor = this.themeMode === 'dark' ? '#F3EFE8' : '#1D221F';
    try {
      const hostCtx = this.getUIContext().getHostContext();
      if (hostCtx) {
        try {
          hostCtx.getApplicationContext().setColorMode(
            this.themeMode === 'dark'
              ? ConfigurationConstant.ColorMode.COLOR_MODE_DARK
              : ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT
          );
        } catch (_cmErr) {
          // 忽略预览器不支持动态切换 ColorMode
        }
        window.getLastWindow(hostCtx).then((win: window.Window) => {
          win.setWindowSystemBarProperties({
            statusBarColor: '#00000000',
            statusBarContentColor: contentColor,
            navigationBarColor: '#00000000',
            navigationBarContentColor: contentColor
          });
        }).catch(() => {
          // 忽略预览器或窗口未就绪场景
        });
      }
    } catch (_err) {
      // 忽略异常
    }
  }

  private setTheme(next: ThemeMode): void {
    if (this.themeMode === next) {
      return;
    }
    this.themeMode = next;
    this.boardVersion++;
    this.syncStatusBarColor();
  }

  private toggleTheme(): void {
    this.setTheme(this.themeMode === 'light' ? 'dark' : 'light');
  }

  private computeBoardSize(): void {
    try {
      const disp = display.getDefaultDisplaySync();
      const uiCtx = this.getUIContext();
      this.boardSizeVp = this.calcBoardSize(uiCtx.px2vp(disp.width), uiCtx.px2vp(disp.height));
    } catch (_err) {
      this.boardSizeVp = 352;
    }
  }

  /**
   * 棋盘尽可能铺满屏宽（仅保留 4vp 左右呼吸边距），并按纵向可用空间封顶
   */
  private calcBoardSize(widthVp: number, heightVp: number): number {
    const maxByWidth = widthVp - 8;
    const reservedHeight = this.getTopSafeVp() + this.getBottomSafeVp() + 258;
    const maxByHeight = heightVp - reservedHeight;
    const clamped = Math.max(264, Math.min(maxByWidth, maxByHeight, 640));
    return Math.floor(clamped / 8) * 8;
  }

  private getTopSafeVp(): number {
    const vp = this.getUIContext().px2vp(this.topSafePx);
    return vp > 0 ? vp : 38;
  }

  private getBottomSafeVp(): number {
    const vp = this.getUIContext().px2vp(this.bottomSafePx);
    return vp > 0 ? vp : 18;
  }

  private getCurrentPreset(): AiDifficultyPreset {
    return AI_DIFFICULTY_PRESETS[this.selectedDifficultyIdx];
  }

  private syncFromEngine(): void {
    this.boardMatrix = this.engine.getBoardSnapshot();
    this.currentTurn = this.engine.getTurn();
    this.moveNumber = this.engine.getFullMoveNumber();
    this.gameStatus = this.engine.getGameStatus();
    this.lastMove = this.engine.getLastMove();
    this.moveHistory = this.engine.getHistory();
    this.materialSummary = this.engine.getMaterialSummary();

    if (this.gameMode !== 'puzzle') {
      this.currentOpening = detectOpening(this.moveHistory);
    }

    if (this.gameStatus === 'check' || this.gameStatus === 'checkmate') {
      this.checkedKingSquare = this.engine.findKing(this.currentTurn);
    } else {
      this.checkedKingSquare = undefined;
    }

    if (this.gameMode !== 'puzzle' && this.engine.isGameOver()) {
      this.stopClock();
      this.recordAiOutcomeIfNeeded();
      this.showResultSheet = true;
    }
    this.boardVersion++;

    setTimeout(() => {
      try {
        this.moveListScroller.scrollEdge(Edge.End);
      } catch (_err) {
        // 忽略未挂载
      }
    }, 40);
  }

  private startMatch(mode: GameMode, keepSettingsOpen: boolean = false): void {
    if (mode === 'puzzle') {
      this.startPuzzle(this.currentPuzzleIdx);
      return;
    }
    this.searchToken++;
    stockfishService.stopSearch();
    stockfishService.startNewGame();
    this.stopClock();
    this.clearPuzzleTimer();

    this.gameMode = mode;
    this.engine.reset();
    this.selectedSquare = undefined;
    this.legalTargets = [];
    this.hintMove = undefined;
    this.dismissCoachBanner();
    this.pendingPromotionMoves = [];
    if (!keepSettingsOpen) {
      this.showSettingsSheet = false;
    }
    this.showResultSheet = false;
    this.showPuzzleBrowser = false;
    this.isAiThinking = false;
    this.isHintLoading = false;
    this.evalLabel = '0.0';
    this.evalWhiteCp = 0;
    this.evalWhiteRatio = 0.5;
    this.evalDepth = 0;
    this.clearStripNotice();
    this.resetCoachAndEvalCurve();
    this.currentOpening = undefined;
    this.replayPly = -1;
    this.timeoutLoser = undefined;
    this.matchResultRecorded = false;

    const initMs = this.getTimeControl().initialSeconds * 1000;
    this.whiteTimeMs = initMs;
    this.blackTimeMs = initMs;
    if (initMs > 0) {
      this.startClock();
    }

    this.boardFlipped = (mode === 'ai' && this.humanColor === 'b');
    this.moveAnimSeq = 0;
    this.currentScreen = 'game';
    this.syncStatusBarColor();
    this.syncFromEngine();

    if (mode === 'ai' && this.humanColor === 'b') {
      this.triggerAiMove(360);
    }
  }

  private returnHome(): void {
    this.searchToken++;
    stockfishService.stopSearch();
    this.stopClock();
    this.clearPuzzleTimer();
    this.isAiThinking = false;
    this.isHintLoading = false;
    this.isPuzzleBusy = false;
    this.replayPly = -1;
    this.showSettingsSheet = false;
    this.showResultSheet = false;
    this.pendingPromotionMoves = [];
    this.currentScreen = 'home';
    this.syncStatusBarColor();
  }

  private handleSquareTap(row: number, col: number): void {
    if (this.replayPly >= 0) {
      return;
    }
    if (this.isMatchEnded() || this.pendingPromotionMoves.length > 0 || this.isPuzzleBusy) {
      return;
    }
    if (this.gameMode === 'ai' && (this.isAiThinking || this.currentTurn !== this.humanColor)) {
      return;
    }
    if (this.gameMode === 'puzzle' && this.currentTurn !== this.getCurrentPuzzle().playerColor) {
      return;
    }

    if (this.selectedSquare) {
      const matching = this.legalTargets.filter(
        (m: ChessMove) => m.toRow === row && m.toCol === col
      );
      if (matching.length > 0) {
        if (matching.length > 1 && matching[0].promotion) {
          this.pendingPromotionMoves = matching;
          return;
        }
        this.executePlayerMove(matching[0]);
        return;
      }
    }

    const clickedPiece = this.engine.getPiece(row, col);
    if (clickedPiece && clickedPiece.color === this.currentTurn) {
      if (
        this.selectedSquare &&
        this.selectedSquare.row === row &&
        this.selectedSquare.col === col
      ) {
        this.selectedSquare = undefined;
        this.legalTargets = [];
      } else {
        this.selectedSquare = { row: row, col: col };
        this.legalTargets = this.engine.getLegalMovesForSquare(row, col);
        // 拿起棋子时的轻触反馈
        feedbackService.tap();
      }
      this.boardVersion++;
    } else {
      this.selectedSquare = undefined;
      this.legalTargets = [];
      this.boardVersion++;
    }
  }

  private selectPromotion(kind: PieceKind): void {
    const chosen = this.pendingPromotionMoves.find((m: ChessMove) => m.promotion === kind);
    this.pendingPromotionMoves = [];
    if (chosen) {
      this.executePlayerMove(chosen);
    }
  }

  private executePlayerMove(move: ChessMove): void {
    const movedColor = move.piece.color;
    this.dismissCoachBanner();
    this.clearStripNotice();
    this.selectedSquare = undefined;
    this.legalTargets = [];
    this.hintMove = undefined;
    const record = this.engine.makeMove(move);
    this.moveAnimSeq++;
    this.syncFromEngine();

    if (this.gameMode === 'puzzle') {
      this.handlePuzzleMoveResult(record.uci);
      return;
    }

    this.applyClockIncrement(movedColor);

    if (this.gameMode === 'ai' && !this.isMatchEnded() && this.engine.getTurn() !== this.humanColor) {
      this.triggerAiMove(480);
    }
  }

  private handlePuzzleMoveResult(playedUci: string): void {
    const puzzle = this.getCurrentPuzzle();
    const expectedUci = puzzle.solutionUci[this.puzzleStep] ?? '';
    const isDirectMate = this.engine.getGameStatus() === 'checkmate';

    if (playedUci === expectedUci || isDirectMate) {
      this.puzzleStep++;
      this.puzzleFeedbackIsError = false;
      if (this.puzzleStep >= puzzle.solutionUci.length || isDirectMate) {
        this.puzzleSolvedCurrent = true;
        this.puzzleFeedbackText = '✦ 绝杀通关！精妙战术';
        chessStatsService.markPuzzleSolved(puzzle.id);
        this.clearPuzzleTimer();
        this.puzzleTimer = setTimeout(() => {
          this.showResultSheet = true;
        }, 560);
        return;
      }

      // 多步残局：自动播放对手唯一应着
      this.puzzleFeedbackText = '✦ 妙手！对手被迫应着…';
      this.isPuzzleBusy = true;
      const replyUci = puzzle.solutionUci[this.puzzleStep];
      this.clearPuzzleTimer();
      this.puzzleTimer = setTimeout(() => {
        this.isPuzzleBusy = false;
        const replyMove = this.engine.findLegalMoveByUci(replyUci);
        if (replyMove) {
          this.engine.makeMove(replyMove);
          this.puzzleStep++;
          this.moveAnimSeq++;
          this.syncFromEngine();
          this.puzzleFeedbackText = '继续找到绝杀一击！';
        }
      }, 520);
    } else {
      // 走错：短暂提示并退回该手重试
      this.puzzleFeedbackIsError = true;
      this.puzzleFeedbackText = '✕ 并非最佳解法，已撤回请再试';
      this.isPuzzleBusy = true;
      this.clearPuzzleTimer();
      this.puzzleTimer = setTimeout(() => {
        this.isPuzzleBusy = false;
        this.engine.undoMove();
        this.moveAnimSeq = 0;
        this.syncFromEngine();
      }, 540);
    }
  }

  private triggerAiMove(minDelayMs: number = 420): void {
    const token = ++this.searchToken;
    const fen = this.engine.toFen();
    const preset = this.getCurrentPreset();
    const requestStartMs = Date.now();
    this.isAiThinking = true;

    stockfishService.findBestMove(fen, preset).then((res) => {
      if (token !== this.searchToken) {
        return;
      }
      const elapsedMs = Date.now() - requestStartMs;
      const waitMs = Math.max(0, minDelayMs - elapsedMs);

      const applyAiResult = () => {
        if (token !== this.searchToken) {
          return;
        }
        this.isAiThinking = false;
        if (!res.ok || res.bestMoveUci.length < 4) {
          return;
        }
        this.evalLabel = res.evalLabel;
        this.evalWhiteCp = res.evalWhiteCp;
        this.evalWhiteRatio = res.evalWhiteAdvantageRatio;
        this.evalDepth = res.depth;
        this.recordPlyEvalAndCheckCoach(this.moveHistory.length, res.evalWhiteCp, res.evalWhiteAdvantageRatio);

        const legalMove = this.engine.findLegalMoveByUci(res.bestMoveUci);
        if (legalMove) {
          const aiColor = legalMove.piece.color;
          this.engine.makeMove(legalMove);
          this.moveAnimSeq++;
          this.syncFromEngine();
          this.applyClockIncrement(aiColor);
        }
      };

      if (waitMs > 0) {
        setTimeout(applyAiResult, waitMs);
      } else {
        applyAiResult();
      }
    });
  }

  private requestHint(): void {
    if (this.isAiThinking || this.isHintLoading || this.engine.isGameOver()) {
      return;
    }
    const token = ++this.searchToken;
    const fen = this.engine.toFen();
    this.isHintLoading = true;

    stockfishService.findHintMove(fen).then((res) => {
      if (token !== this.searchToken) {
        return;
      }
      this.isHintLoading = false;
      if (res.ok && res.bestMoveUci.length >= 4) {
        this.evalLabel = res.evalLabel;
        this.evalWhiteCp = res.evalWhiteCp;
        this.evalWhiteRatio = res.evalWhiteAdvantageRatio;
        this.evalDepth = res.depth;
        const move = this.engine.findLegalMoveByUci(res.bestMoveUci);
        if (move) {
          this.hintMove = move;
          this.boardVersion++;
        }
      }
    });
  }

  private handleUndo(): void {
    if (!this.engine.canUndo()) {
      return;
    }
    this.searchToken++;
    stockfishService.stopSearch();
    this.isAiThinking = false;
    this.isHintLoading = false;
    this.selectedSquare = undefined;
    this.legalTargets = [];
    this.hintMove = undefined;
    this.dismissCoachBanner();
    this.pendingPromotionMoves = [];
    this.showResultSheet = false;
    this.moveAnimSeq = 0;

    if (this.gameMode === 'ai') {
      this.engine.undoMove();
      if (this.engine.canUndo() && this.engine.getTurn() !== this.humanColor) {
        this.engine.undoMove();
      }
      this.syncFromEngine();
      if (this.engine.getTurn() !== this.humanColor && !this.engine.isGameOver()) {
        this.triggerAiMove(320);
      }
    } else {
      this.engine.undoMove();
      this.syncFromEngine();
    }
  }

  private handleDockAction(actionId: string): void {
    if (this.replayPly >= 0) {
      if (actionId === 'replay_start') {
        this.enterReplayAt(0);
      } else if (actionId === 'replay_prev') {
        this.enterReplayAt(this.replayPly - 1);
      } else if (actionId === 'replay_next') {
        this.enterReplayAt(this.replayPly + 1);
      } else if (actionId === 'replay_exit') {
        this.exitReplay();
      }
      return;
    }

    if (actionId === 'undo') {
      this.handleUndo();
    } else if (actionId === 'hint') {
      this.requestHint();
    } else if (actionId === 'puzzle_hint') {
      const puzzle = this.getCurrentPuzzle();
      const expected = puzzle.solutionUci[this.puzzleStep];
      if (expected) {
        const move = this.engine.findLegalMoveByUci(expected);
        if (move) {
          this.hintMove = move;
          this.puzzleFeedbackIsError = false;
          this.puzzleFeedbackText = puzzle.hintText;
          this.boardVersion++;
        }
      }
    } else if (actionId === 'puzzles') {
      this.showPuzzleBrowser = true;
    } else if (actionId === 'next_puzzle') {
      this.startPuzzle(this.currentPuzzleIdx + 1);
    } else if (actionId === 'tabletop') {
      this.tabletopOrientation = this.tabletopOrientation === 'face_to_face' ? 'classic' : 'face_to_face';
      this.boardVersion++;
    } else if (actionId === 'reset') {
      this.startMatch(this.gameMode);
    } else if (actionId === 'settings') {
      this.showSettingsSheet = true;
    }
  }

  private getDockActions(): GlassDockAction[] {
    if (this.replayPly >= 0) {
      return [
        { id: 'replay_start', symbol: '⏮', label: '开局', disabled: this.replayPly <= 0 },
        { id: 'replay_prev', symbol: '◀', label: '上一步', disabled: this.replayPly <= 0 },
        { id: 'replay_next', symbol: '▶', label: '下一步', disabled: this.replayPly >= this.moveHistory.length },
        { id: 'replay_exit', symbol: '✕', label: '退出复盘', active: true }
      ];
    }
    if (this.gameMode === 'puzzle') {
      return [
        { id: 'puzzles', symbol: '▤', label: '选题' },
        {
          id: 'puzzle_hint',
          symbol: '✦',
          label: '提示',
          active: this.hintMove !== undefined,
          disabled: this.puzzleSolvedCurrent || this.isPuzzleBusy
        },
        { id: 'reset', symbol: '↻', label: '重试' },
        { id: 'next_puzzle', symbol: '▸', label: '下一题', active: this.puzzleSolvedCurrent }
      ];
    }
    const canUndo = this.engine.canUndo() && !this.isHintLoading && this.timeoutLoser === undefined;
    if (this.gameMode === 'ai') {
      return [
        { id: 'undo', symbol: '↶', label: '悔棋', disabled: !canUndo },
        {
          id: 'hint',
          symbol: this.isHintLoading ? '◌' : '✦',
          label: this.isHintLoading ? '推演中' : '提示',
          active: this.hintMove !== undefined,
          disabled: this.isAiThinking || this.isMatchEnded()
        },
        { id: 'reset', symbol: '↻', label: '重开' },
        { id: 'settings', symbol: '⋯', label: '设定', active: this.showSettingsSheet }
      ];
    }
    const isFace = this.tabletopOrientation === 'face_to_face';
    return [
      { id: 'undo', symbol: '↶', label: '悔棋', disabled: !canUndo },
      {
        id: 'tabletop',
        symbol: '⇅',
        label: isFace ? '面对面' : '同向',
        active: isFace
      },
      { id: 'reset', symbol: '↻', label: '重开' },
      { id: 'settings', symbol: '⋯', label: '设定', active: this.showSettingsSheet }
    ];
  }

  private getStatusSubtitle(): string {
    if (this.replayPly >= 0) {
      return `复盘浏览 · 第 ${this.replayPly} / ${this.moveHistory.length} 手`;
    }
    if (this.gameMode === 'puzzle') {
      return this.puzzleSolvedCurrent ? '绝杀通关' : this.getCurrentPuzzle().title;
    }
    if (this.timeoutLoser !== undefined) {
      return this.timeoutLoser === 'w' ? '白方超时 · 黑方胜' : '黑方超时 · 白方胜';
    }
    if (this.isAiThinking) {
      return 'Stockfish 推演中…';
    }
    switch (this.gameStatus) {
      case 'checkmate':
        return this.currentTurn === 'w' ? '黑方将杀胜出' : '白方将杀胜出';
      case 'stalemate':
        return '无子可动 · 逼和';
      case 'draw_fifty':
        return '五十步规则 · 和棋';
      case 'draw_insufficient':
        return '子力不足 · 和棋';
      case 'draw_repetition':
        return '三次重复 · 和棋';
      case 'check':
        return this.currentTurn === 'w' ? '白方被将军' : '黑方被将军';
      default:
        if (this.currentOpening) {
          return `${this.currentOpening.eco} · ${this.currentOpening.zhName}`;
        }
        return this.currentTurn === 'w' ? '白方行棋' : '黑方行棋';
    }
  }

  private getGameOverHeadline(): string {
    if (this.gameMode === 'puzzle' && this.puzzleSolvedCurrent) {
      return '绝杀通关';
    }
    if (this.timeoutLoser !== undefined) {
      return this.timeoutLoser === 'w' ? '黑方胜出' : '白方胜出';
    }
    if (this.gameStatus === 'checkmate') {
      return this.currentTurn === 'w' ? '黑方胜出' : '白方胜出';
    }
    return '平局和棋';
  }

  private getGameOverSubtitle(): string {
    if (this.gameMode === 'puzzle' && this.puzzleSolvedCurrent) {
      const p = this.getCurrentPuzzle();
      return `PUZZLE ${p.indexLabel} · ${p.title}`;
    }
    if (this.timeoutLoser !== undefined) {
      return 'FLAG FALL · 超时判负';
    }
    switch (this.gameStatus) {
      case 'checkmate':
        return 'CHECKMATE · 将杀终局';
      case 'stalemate':
        return 'STALEMATE · 逼和';
      case 'draw_fifty':
        return '50-MOVE RULE · 五十回合规则';
      case 'draw_insufficient':
        return 'INSUFFICIENT MATERIAL · 子力不足';
      case 'draw_repetition':
        return 'THREEFOLD REPETITION · 三次重复';
      default:
        return '';
    }
  }

  private formatCapturedGlyphs(pieces: PieceKind[], capturedColor: PieceColor): string {
    const mapWhite: Record<string, string> = {
      'q': '♕', 'r': '♖', 'b': '♗', 'n': '♘', 'p': '♙'
    };
    const mapBlack: Record<string, string> = {
      'q': '♛', 'r': '♜', 'b': '♝', 'n': '♞', 'p': '♟'
    };
    const lookup = capturedColor === 'w' ? mapWhite : mapBlack;
    let out = '';
    for (const k of pieces) {
      out += lookup[k] ?? '';
    }
    return out;
  }

  private getStripColor(isTopStrip: boolean): PieceColor {
    if (isTopStrip) {
      return this.boardFlipped ? 'w' : 'b';
    }
    return this.boardFlipped ? 'b' : 'w';
  }

  private isAiSide(sideColor: PieceColor): boolean {
    return this.gameMode === 'ai' && sideColor !== this.humanColor;
  }

  private getPlayerDisplayName(sideColor: PieceColor): string {
    if (this.gameMode === 'puzzle') {
      const p = this.getCurrentPuzzle();
      if (sideColor === p.playerColor) {
        return sideColor === 'w' ? '你 · 执白攻杀' : '你 · 执黑攻杀';
      }
      return '守方名局';
    }
    if (this.gameMode === 'ai') {
      if (sideColor !== this.humanColor) {
        return `Stockfish · ${this.getCurrentPreset().label}`;
      }
      return sideColor === 'w' ? '你 · 执白' : '你 · 执黑';
    }
    return sideColor === 'w' ? '白方 · Player 1' : '黑方 · Player 2';
  }

  private isOverlayPageOpen(): boolean {
    return this.showPuzzleBrowser || this.showSettingsPage;
  }

  private getBackdropVariant(): string {
    return this.isOverlayPageOpen() ? 'game' : this.currentScreen;
  }

  build() {
    Stack() {
      // 全应用唯一一套双主题沉浸海洋舞台 + 「浮光跃金」GPU 焦散光影层（子页直接复用，彻底消除重复渲染）
      CinematicBackdrop({
        variant: this.getBackdropVariant(),
        themeMode: this.themeMode,
        reactionSeq: this.seaReactionSeq
      })

      LuminousCausticsLayer({
        variant: this.getBackdropVariant(),
        themeMode: this.themeMode
      })

      if (this.currentScreen === 'home') {
        Column() {
          this.CinematicHomeView()
        }
        .width('100%')
        .height('100%')
        .visibility(this.isOverlayPageOpen() ? Visibility.None : Visibility.Visible)
        .transition(
          TransitionEffect.OPACITY.animation({ duration: 300, curve: Curve.EaseInOut })
        )
      } else {
        Column() {
          this.CinematicArenaView()
        }
        .width('100%')
        .height('100%')
        .visibility(this.isOverlayPageOpen() ? Visibility.None : Visibility.Visible)
        .transition(
          TransitionEffect.OPACITY
            .combine(TransitionEffect.scale({ x: 0.985, y: 0.985 }))
            .animation({ duration: 340, curve: Curve.EaseOut })
        )
      }

      if (this.pendingPromotionMoves.length > 0) {
        this.PromotionGlassOverlay()
      }

      if (this.showSettingsSheet) {
        this.SettingsGlassOverlay()
      }

      if (this.showResultSheet) {
        this.ResultGlassOverlay()
      }

      if (this.showSettingsPage) {
        this.SettingsPageView()
      }

      if (this.showPuzzleBrowser) {
        this.PuzzleBrowserView()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.t().canvasBg)
    .onAreaChange((_oldVal: Area, newVal: Area) => {
      const w = Number(newVal.width);
      const h = Number(newVal.height);
      if (w > 200 && h > 400) {
        const nextSize = this.calcBoardSize(w, h);
        if (Math.abs(nextSize - this.boardSizeVp) >= 8) {
          this.boardSizeVp = nextSize;
          this.boardVersion++;
        }
      }
    })
  }

  // =========================================================================
  // 视图一：极简通透首屏（一键深浅双主题胶囊 + 流动丝绸海浪 + 悬浮液态玻璃控制群）
  // =========================================================================
  @Builder
  CinematicHomeView() {
    Column() {
      // 顶部栏：右侧深浅双主题胶囊 + 设置按钮（左上留白，让主标题上移舒展）
      Row() {
        Blank()

        // 深浅双主题一键切换高透液态玻璃胶囊
        Stack({ alignContent: Alignment.Center }) {
          Row({ space: 6 }) {
            Text(this.themeMode === 'light' ? '☼' : '☾')
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.t().accent)
            Text(this.themeMode === 'light' ? '素影' : '影金')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.t().inkPrimary)
              .letterSpacing(0.8)
          }
          .width('100%')
          .height(36)
          .justifyContent(FlexAlign.Center)
          .borderRadius(AtelierMetrics.PILL_RADIUS)
          .backgroundEffect({
            radius: glassBlurRadius(false, this.t().isDark),
            saturation: glassSaturation(this.t()),
            brightness: glassBrightness(this.t()),
            color: this.themeBtnPressed ? this.t().glassClearPressed : this.t().glassClearFill
          })
          .shadow({ radius: 18, color: this.t().glassShadow, offsetX: 0, offsetY: 6 })

          GlassOpticalRim({
            themeMode: this.themeMode,
            cornerRadius: AtelierMetrics.PILL_RADIUS,
            specularWidth: '62%',
            causticWidth: '42%'
          })
        }
        .width(80)
        .height(36)
        .scale({ x: this.themeBtnPressed ? 0.92 : 1.0, y: this.themeBtnPressed ? 0.92 : 1.0 })
        .animation({
          duration: this.themeBtnPressed ? 90 : 360,
          curve: this.themeBtnPressed ? Curve.EaseOut : curves.springMotion(0.36, 0.74)
        })
        .onTouch((event: TouchEvent) => {
          if (event.type === TouchType.Down) {
            this.themeBtnPressed = true;
            feedbackService.tap();
          } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
            this.themeBtnPressed = false;
          }
        })
        .onClick(() => {
          this.toggleTheme();
        })

        // 设置入口（高透液态玻璃圆形按钮，使用鸿蒙原生单色矢量齿轮图标）
        Stack({ alignContent: Alignment.Center }) {
          Stack({ alignContent: Alignment.Center }) {
            SymbolGlyph($r('sys.symbol.gearshape'))
              .fontSize(17)
              .fontWeight(FontWeight.Medium)
              .fontColor([this.t().inkPrimary])
          }
          .width(36)
          .height(36)
          .borderRadius(AtelierMetrics.PILL_RADIUS)
          .backgroundEffect({
            radius: glassBlurRadius(false, this.t().isDark),
            saturation: glassSaturation(this.t()),
            brightness: glassBrightness(this.t()),
            color: this.gearBtnPressed ? this.t().glassClearPressed : this.t().glassClearFill
          })
          .shadow({ radius: 18, color: this.t().glassShadow, offsetX: 0, offsetY: 6 })

          GlassOpticalRim({
            themeMode: this.themeMode,
            cornerRadius: AtelierMetrics.PILL_RADIUS,
            specularWidth: '56%',
            causticWidth: '40%'
          })
        }
        .width(36)
        .height(36)
        .margin({ left: 8 })
        .scale({ x: this.gearBtnPressed ? 0.90 : 1.0, y: this.gearBtnPressed ? 0.90 : 1.0 })
        .animation({
          duration: this.gearBtnPressed ? 90 : 360,
          curve: this.gearBtnPressed ? Curve.EaseOut : curves.springMotion(0.36, 0.74)
        })
        .onTouch((event: TouchEvent) => {
          if (event.type === TouchType.Down) {
            this.gearBtnPressed = true;
            feedbackService.tap();
          } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
            this.gearBtnPressed = false;
          }
        })
        .onClick(() => {
          this.showSettingsPage = true;
        })
      }
      .width('100%')
      .padding({ left: 24, right: 24, top: this.getTopSafeVp() + 12 })

      // 首页主标题区（上移舒展 + 62vp Display 杂志级大字）
      Column({ space: 8 }) {
        Text('Atelier\nChess')
          .fontSize(62)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.t().heroTitleColor)
          .lineHeight(63)
          .letterSpacing(-1.4)

        Text('纯粹对弈')
          .fontSize(15)
          .fontWeight(FontWeight.Regular)
          .fontColor(this.t().heroSubtitleColor)
          .letterSpacing(2.6)
          .margin({ top: 4 })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 24, right: 24, top: 2 })

      // 中央开放海域交互区（轻触可拨动海中 X 型交错双棋子并激起浮光水环）
      Column()
        .width('100%')
        .layoutWeight(1)
        .onClick(() => {
          feedbackService.tap();
          this.seaReactionSeq++;
        })

      // 底部悬浮控制群（漂浮在丝绸海浪与浮光焦散之上，透过高透光学玻璃实时折射流金波光）
      Column({ space: 14 }) {
        // 1. 高透光学液态玻璃设置卡片
        LiquidGlassCard({
          themeMode: this.themeMode,
          cardRadius: 20,
          padH: 18,
          padV: 14
        }) {
          Column({ space: 12 }) {
            Row() {
              Text('STOCKFISH 11')
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.t().accent)
                .letterSpacing(2.0)

              Blank()

              LiquidSlidingSegment({
                options: this.sideLabels,
                selectedIndex: this.humanColor === 'w' ? 0 : 1,
                trackHeight: 30,
                compact: true,
                themeMode: this.themeMode,
                useAccentThumb: false,
                onSelect: (idx: number) => {
                  this.humanColor = idx === 0 ? 'w' : 'b';
                }
              })
            }
            .width('100%')

            LiquidSlidingChipBar({
              labels: this.difficultyLabels,
              selectedIndex: this.selectedDifficultyIdx,
              barHeight: 34,
              themeMode: this.themeMode,
              onSelect: (idx: number) => {
                this.selectedDifficultyIdx = idx;
              }
            })

            // 棋钟时限选择（不限时 / 3+2 / 5+0 / 10+0）
            Row({ space: 10 }) {
              Text('棋钟')
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.t().inkMuted)
                .letterSpacing(1.2)

              Row() {
                LiquidSlidingChipBar({
                  labels: this.timeControlLabels,
                  selectedIndex: this.selectedTimeControlIdx,
                  barHeight: 28,
                  themeMode: this.themeMode,
                  onSelect: (idx: number) => {
                    this.selectedTimeControlIdx = idx;
                  }
                })
              }
              .layoutWeight(1)
            }
            .width('100%')
          }
          .width('100%')
        }

        // 2. 主行动按钮（人机对弈）
        CinematicGoldButton({
          icon: '▸',
          label: '人机对弈',
          subLabel: `Stockfish 11 · ${this.getCurrentPreset().label} · ${this.getTimeControl().label}`,
          themeMode: this.themeMode,
          onAction: () => {
            this.startMatch('ai');
          }
        })

        // 3. 双列高透液态玻璃入口（同机双人 × 精选战术残局）
        Row({ space: 10 }) {
          // 左：同机双人面对面
          Stack({ alignContent: Alignment.Center }) {
            Row({ space: 9 }) {
              Text('⇅')
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.t().accent)
              Column({ space: 1 }) {
                Text('同机双人')
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.t().inkPrimary)
                Text('面对面 180°')
                  .fontSize(10.5)
                  .fontColor(this.t().inkMuted)
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
            }
            .width('100%')
            .height(54)
            .padding({ left: 16, right: 14 })
            .borderRadius(AtelierMetrics.PILL_RADIUS)
            .backgroundEffect({
              radius: glassBlurRadius(false, this.t().isDark),
              saturation: glassSaturation(this.t()),
              brightness: glassBrightness(this.t()),
              color: this.local2pBtnPressed ? this.t().glassClearPressed : this.t().glassClearFill
            })
            .shadow({ radius: 24, color: this.t().glassShadow, offsetX: 0, offsetY: 9 })

            GlassOpticalRim({
              themeMode: this.themeMode,
              cornerRadius: AtelierMetrics.PILL_RADIUS,
              specularWidth: '62%',
              causticWidth: '44%'
            })
          }
          .layoutWeight(1)
          .height(54)
          .scale({ x: this.local2pBtnPressed ? 0.96 : 1.0, y: this.local2pBtnPressed ? 0.96 : 1.0 })
          .animation({
            duration: this.local2pBtnPressed ? AtelierMetrics.GLASS_PRESS_MS : AtelierMetrics.GLASS_SPRING_MS,
            curve: this.local2pBtnPressed ? Curve.EaseOut : curves.springMotion(0.38, 0.74)
          })
          .onTouch((event: TouchEvent) => {
            if (event.type === TouchType.Down) {
              this.local2pBtnPressed = true;
              feedbackService.tap();
            } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
              this.local2pBtnPressed = false;
            }
          })
          .onClick(() => {
            this.tabletopOrientation = 'face_to_face';
            this.startMatch('local');
          })

          // 右：精选战术残局（12 道经典杀棋）
          Stack({ alignContent: Alignment.Center }) {
            Row({ space: 9 }) {
              Text('✦')
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.t().isDark ? '#F3CF74' : '#B8892E')
              Column({ space: 1 }) {
                Text('残局研习')
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.t().inkPrimary)
                Text(`已破 ${chessStatsService.getSolvedCount(this.statsSolvedPuzzlesCsv)} / ${CHESS_PUZZLES.length}`)
                  .fontSize(10.5)
                  .fontColor(this.t().inkMuted)
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
            }
            .width('100%')
            .height(54)
            .padding({ left: 16, right: 14 })
            .borderRadius(AtelierMetrics.PILL_RADIUS)
            .backgroundEffect({
              radius: glassBlurRadius(false, this.t().isDark),
              saturation: glassSaturation(this.t()),
              brightness: glassBrightness(this.t()),
              color: this.puzzleEntryBtnPressed ? this.t().glassClearPressed : this.t().glassClearFill
            })
            .shadow({ radius: 24, color: this.t().glassShadow, offsetX: 0, offsetY: 9 })

            GlassOpticalRim({
              themeMode: this.themeMode,
              cornerRadius: AtelierMetrics.PILL_RADIUS,
              specularWidth: '62%',
              causticWidth: '44%'
            })
          }
          .layoutWeight(1)
          .height(54)
          .scale({ x: this.puzzleEntryBtnPressed ? 0.96 : 1.0, y: this.puzzleEntryBtnPressed ? 0.96 : 1.0 })
          .animation({
            duration: this.puzzleEntryBtnPressed ? AtelierMetrics.GLASS_PRESS_MS : AtelierMetrics.GLASS_SPRING_MS,
            curve: this.puzzleEntryBtnPressed ? Curve.EaseOut : curves.springMotion(0.38, 0.74)
          })
          .onTouch((event: TouchEvent) => {
            if (event.type === TouchType.Down) {
              this.puzzleEntryBtnPressed = true;
              feedbackService.tap();
            } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
              this.puzzleEntryBtnPressed = false;
            }
          })
          .onClick(() => {
            this.showPuzzleBrowser = true;
          })
        }
        .width('100%')

        Text('FIDE FULL RULES  ·  NATIVE C++ NAPI')
          .fontSize(10.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.t().isDark ? this.t().inkSubtle : 'rgba(246, 244, 238, 0.84)')
          .letterSpacing(1.8)
          .width('100%')
          .textAlign(TextAlign.Center)
          .textShadow(
            this.t().isDark
              ? { radius: 0, color: Color.Transparent, offsetX: 0, offsetY: 0 }
              : { radius: 8, color: 'rgba(16, 20, 18, 0.42)', offsetX: 0, offsetY: 1 }
          )
          .margin({ top: 6 })
      }
      .width('100%')
      .padding({ left: 22, right: 22, bottom: this.getBottomSafeVp() + 20 })
    }
    .width('100%')
    .height('100%')
  }

  // =========================================================================
  // 视图二：极简通透对弈舞台（GPU 零卡顿棋盘 + 流动海浪折射液态玻璃底栏）
  // =========================================================================
  @Builder
  CinematicArenaView() {
    Column() {
      // 1. 顶部极简悬浮玻璃导航行
      Row() {
        Stack({ alignContent: Alignment.Center }) {
          Stack({ alignContent: Alignment.Center }) {
            Text('←')
              .fontSize(18)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.t().inkPrimary)
          }
          .width(40)
          .height(40)
          .borderRadius(AtelierMetrics.PILL_RADIUS)
          .backgroundEffect({
            radius: glassBlurRadius(false, this.t().isDark),
            saturation: glassSaturation(this.t()),
            brightness: glassBrightness(this.t()),
            color: this.backBtnPressed ? this.t().glassClearPressed : this.t().glassClearFill
          })
          .shadow({ radius: 18, color: this.t().glassShadow, offsetX: 0, offsetY: 6 })

          GlassOpticalRim({
            themeMode: this.themeMode,
            cornerRadius: AtelierMetrics.PILL_RADIUS,
            specularWidth: '58%',
            causticWidth: '40%'
          })
        }
        .width(40)
        .height(40)
        .scale({ x: this.backBtnPressed ? 0.90 : 1.0, y: this.backBtnPressed ? 0.90 : 1.0 })
        .animation({
          duration: this.backBtnPressed ? 90 : 360,
          curve: this.backBtnPressed ? Curve.EaseOut : curves.springMotion(0.36, 0.74)
        })
        .onTouch((event: TouchEvent) => {
          if (event.type === TouchType.Down) {
            this.backBtnPressed = true;
            feedbackService.tap();
          } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
            this.backBtnPressed = false;
          }
        })
        .onClick(() => {
          this.returnHome();
        })

        Column({ space: 2 }) {
          Text(
            this.replayPly >= 0
              ? 'REPLAY  ·  无损步数复盘'
              : (this.gameMode === 'puzzle'
                ? `PUZZLE ${this.getCurrentPuzzle().indexLabel} · ${this.getCurrentPuzzle().themeTag}`
                : (this.gameMode === 'ai'
                  ? `STOCKFISH · ${this.getCurrentPreset().label}`
                  : (this.tabletopOrientation === 'face_to_face' ? 'TABLETOP · 面对面 180°' : 'TABLETOP · 经典同向')))
          )
            .fontSize(10)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.t().accent)
            .letterSpacing(1.5)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          Text(this.getStatusSubtitle())
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(
              (this.gameStatus === 'check' || this.gameStatus === 'checkmate' || this.timeoutLoser !== undefined)
                ? this.t().checkStamp
                : this.t().inkPrimary
            )
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Center)
        .padding({ left: 8, right: 8 })

        // 专业模式专属：态势透视镜开关（◎），普通模式下完全隐藏保持棋盘纯净
        if (this.proModeEnabled) {
          Stack({ alignContent: Alignment.Center }) {
            Stack({ alignContent: Alignment.Center }) {
              Text('◎')
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor(
                  this.tacticalSightEnabled
                    ? (this.t().isDark ? this.t().accent : this.t().accentDeep)
                    : this.t().inkPrimary
                )
            }
            .width(34)
            .height(34)
            .borderRadius(AtelierMetrics.PILL_RADIUS)
            .backgroundEffect({
              radius: glassBlurRadius(false, this.t().isDark),
              saturation: glassSaturation(this.t()),
              brightness: glassBrightness(this.t()),
              color: this.tacticalSightEnabled
                ? this.t().accentSoftFill
                : (this.sightBtnPressed ? this.t().glassClearPressed : this.t().glassClearFill)
            })
            .border({
              width: this.tacticalSightEnabled ? 1.0 : 0,
              color: this.tacticalSightEnabled ? this.t().accentSoftBorder : Color.Transparent
            })
            .shadow({
              radius: this.tacticalSightEnabled ? 16 : 14,
              color: this.tacticalSightEnabled ? this.t().accentGlow : this.t().glassShadow,
              offsetX: 0,
              offsetY: 5
            })

            GlassOpticalRim({
              themeMode: this.themeMode,
              cornerRadius: AtelierMetrics.PILL_RADIUS,
              specularWidth: '54%',
              causticWidth: '38%'
            })
          }
          .width(34)
          .height(34)
          .margin({ right: 6 })
          .scale({ x: this.sightBtnPressed ? 0.90 : 1.0, y: this.sightBtnPressed ? 0.90 : 1.0 })
          .animation({
            duration: this.sightBtnPressed ? 90 : 360,
            curve: this.sightBtnPressed ? Curve.EaseOut : curves.springMotion(0.36, 0.74)
          })
          .onTouch((event: TouchEvent) => {
            if (event.type === TouchType.Down) {
              this.sightBtnPressed = true;
              feedbackService.tap();
            } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
              this.sightBtnPressed = false;
            }
          })
          .onClick(() => {
            this.tacticalSightEnabled = !this.tacticalSightEnabled;
            this.boardVersion++;
            if (this.tacticalSightEnabled) {
              this.showStripNotice('已开透视 · 红框=快丢子 · 红圈=别走 · 金圈=白赚', 4200, true);
            } else {
              this.showStripNotice('已关透视 · 恢复纯净棋盘', 2200, false);
            }
          })
        }

        Stack({ alignContent: Alignment.Center }) {
          Row({ space: 4 }) {
            Text(
              this.replayPly >= 0
                ? `${this.replayPly}/${this.moveHistory.length}`
                : (this.gameMode === 'puzzle'
                  ? `${this.currentPuzzleIdx + 1}/${CHESS_PUZZLES.length}`
                  : (this.gameMode === 'ai'
                    ? (this.proModeEnabled ? this.evalLabel : this.getFriendlyEvalLabel())
                    : `#${this.moveNumber}`))
            )
              .fontSize(12)
              .fontWeight(FontWeight.Bold)
              .fontColor(
                (this.gameMode === 'ai' && this.replayPly < 0 && this.evalWhiteCp * (this.humanColor === 'w' ? 1 : -1) <= -160)
                  ? this.t().checkStamp
                  : (this.t().isDark ? this.t().accent : this.t().accentDeep)
              )
          }
          .width('100%')
          .height(34)
          .justifyContent(FlexAlign.Center)
          .borderRadius(AtelierMetrics.PILL_RADIUS)
          .backgroundEffect({
            radius: glassBlurRadius(false, this.t().isDark),
            saturation: glassSaturation(this.t()),
            brightness: glassBrightness(this.t()),
            color: this.t().glassClearFill
          })
          .shadow({ radius: 18, color: this.t().glassShadow, offsetX: 0, offsetY: 6 })

          GlassOpticalRim({
            themeMode: this.themeMode,
            cornerRadius: AtelierMetrics.PILL_RADIUS,
            specularWidth: '60%',
            causticWidth: '42%'
          })
        }
        .width(66)
        .height(34)
        .onClick(() => {
          if (this.gameMode === 'ai' && this.replayPly < 0) {
            feedbackService.tap();
            this.showStripNotice(this.getFriendlyEvalDetail(), 3600, true);
          }
        })
      }
      .width('100%')
      .padding({ left: 18, right: 18, top: this.getTopSafeVp() + 8, bottom: 6 })

      // 中部棋盘区域在顶栏与底部胶囊之间垂直居中，消除底部大片空白
      Blank()

      // 2. 上方棋手信息条
      this.PlayerQuietRow(true)

      // 3. 人机模式极细胜势光丝
      if (this.gameMode === 'ai') {
        Row() {
          Row()
            .width(`${Math.round(this.evalWhiteRatio * 100)}%`)
            .height('100%')
            .backgroundColor(this.t().accent)
            .borderRadius(2)
            .animation({ duration: 280, curve: Curve.EaseOut })
        }
        .width(this.boardSizeVp)
        .height(2.5)
        .borderRadius(2)
        .backgroundColor(this.t().evalTrackBg)
        .margin({ top: 4, bottom: 8 })
      } else {
        Row().height(8)
      }

      // 4. 悬空圆角双主题棋盘（仅在专业模式开启态势透视时叠加战术光学层）
      ChessBoardCanvas({
        boardVersion: this.boardVersion,
        moveAnimSeq: this.moveAnimSeq,
        tacticalSightEnabled: this.proModeEnabled && this.tacticalSightEnabled,
        themeMode: this.themeMode,
        boardSize: this.boardSizeVp,
        boardFlipped: this.boardFlipped,
        gameMode: this.gameMode,
        tabletopOrientation: this.tabletopOrientation,
        selectedSquare: this.selectedSquare,
        legalTargets: this.legalTargets,
        lastMove: this.lastMove,
        hintMove: this.hintMove,
        checkedKingSquare: this.checkedKingSquare,
        boardMatrix: this.boardMatrix,
        onSquareTap: (r: number, c: number) => {
          this.handleSquareTap(r, c);
        },
        onPieceLanded: (isCapture: boolean) => {
          feedbackService.pieceDrop(isCapture);
        }
      })

      // 5. 下方棋手信息条（与上方棋手信息条对称紧贴棋盘）
      this.PlayerQuietRow(false)

      // 6. 横向 SAN 记谱流 / 透视开关白话轻提示 / 恶手刹停「一念重走」交互条 / 残局战术提示胶囊
      Stack({ alignContent: Alignment.Center }) {
        Row() {
          if (this.stripNoticeText.length > 0) {
            Row({ space: 6 }) {
              if (this.stripNoticeIsAccent) {
                Row()
                  .width(6)
                  .height(6)
                  .borderRadius(999)
                  .backgroundColor(this.t().accent)
              }
              Text(this.stripNoticeText)
                .fontSize(11.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(
                  this.stripNoticeIsAccent
                    ? (this.t().isDark ? this.t().accent : this.t().accentDeep)
                    : this.t().inkMuted
                )
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .width('100%')
            .justifyContent(FlexAlign.Center)
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              this.clearStripNotice();
            })
          } else if (this.gameMode === 'puzzle') {
            Text(this.puzzleFeedbackText.length > 0 ? this.puzzleFeedbackText : this.getCurrentPuzzle().themeTag)
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(
                this.puzzleFeedbackIsError
                  ? this.t().checkStamp
                  : (this.puzzleSolvedCurrent
                    ? (this.t().isDark ? '#F3CF74' : this.t().accentDeep)
                    : this.t().inkPrimary)
              )
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
              .textAlign(TextAlign.Center)
          } else if (this.gameMode === 'ai' && this.replayPly < 0 && this.coachBannerKind === 'blunder') {
            Row({ space: 6 }) {
              Row()
                .width(6)
                .height(6)
                .borderRadius(999)
                .backgroundColor(this.t().checkStamp)

              Text(this.coachBannerText)
                .fontSize(11.5)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.t().checkStamp)
                .maxLines(1)
                .layoutWeight(1)

              Text('↶ 重走')
                .fontSize(11)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.t().inkPrimary)
                .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                .borderRadius(AtelierMetrics.PILL_RADIUS)
                .backgroundColor(this.t().segmentTrackBg)
                .onClick(() => {
                  feedbackService.tap();
                  this.handleBlunderRetry(false);
                })

              Text('✦ 看好棋')
                .fontSize(11)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.t().isDark ? this.t().accent : this.t().accentDeep)
                .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                .borderRadius(AtelierMetrics.PILL_RADIUS)
                .backgroundColor(this.t().accentSoftFill)
                .onClick(() => {
                  feedbackService.tap();
                  this.handleBlunderRetry(true);
                })

              Text('✕')
                .fontSize(11)
                .fontColor(this.t().inkMuted)
                .padding({ left: 4, right: 2 })
                .onClick(() => {
                  this.dismissCoachBanner();
                })
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
          } else if (this.gameMode === 'ai' && this.replayPly < 0 && this.coachBannerKind === 'brilliant') {
            Text(this.coachBannerText)
              .fontSize(12)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.t().isDark ? '#F3CF74' : this.t().accentDeep)
              .maxLines(1)
              .width('100%')
              .textAlign(TextAlign.Center)
          } else if (this.moveHistory.length === 0) {
            Text(
              this.proModeEnabled
                ? (this.tacticalSightEnabled ? '透视中 · 红框=快丢子 · 红圈=别走 · 金圈=白赚' : '轻触棋子开始对弈 · 点右上 ◎ 开启态势透视')
                : '轻触棋子开始对弈 · 落子后可点选棋谱复盘'
            )
              .fontSize(11)
              .fontColor(
                (this.proModeEnabled && this.tacticalSightEnabled)
                  ? (this.t().isDark ? this.t().accent : this.t().accentDeep)
                  : this.t().inkSubtle
              )
              .letterSpacing(0.4)
              .width('100%')
              .textAlign(TextAlign.Center)
          } else {
            List({ space: 8, scroller: this.moveListScroller }) {
              ForEach(this.moveHistory, (rec: MoveRecord, idx: number) => {
                ListItem() {
                  Row({ space: 3 }) {
                    if (rec.color === 'w') {
                      Text(`${rec.moveNumber}.`)
                        .fontSize(11)
                        .fontColor(this.t().inkSubtle)
                    }
                    Text(rec.san)
                      .fontSize(12)
                      .fontWeight(
                        (this.replayPly >= 0 ? idx === this.replayPly - 1 : idx === this.moveHistory.length - 1)
                          ? FontWeight.Bold
                          : FontWeight.Regular
                      )
                      .fontColor(
                        (this.replayPly >= 0 ? idx === this.replayPly - 1 : idx === this.moveHistory.length - 1)
                          ? (this.t().isDark ? this.t().accent : this.t().accentDeep)
                          : this.t().inkPrimary
                      )
                      .backgroundColor(
                        (this.replayPly >= 0 ? idx === this.replayPly - 1 : idx === this.moveHistory.length - 1)
                          ? this.t().accentSoftFill
                          : Color.Transparent
                      )
                      .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                      .borderRadius(AtelierMetrics.PILL_RADIUS)
                  }
                  .height(28)
                  .alignItems(VerticalAlign.Center)
                  .onClick(() => {
                    feedbackService.tap();
                    this.enterReplayAt(idx + 1);
                  })
                }
              }, (rec: MoveRecord, idx: number) => `${this.themeMode}_${this.replayPly}_${idx}_${rec.uci}`)
            }
            .listDirection(Axis.Horizontal)
            .scrollBar(BarState.Off)
            .width('100%')
            .height(28)
          }
        }
        .width('100%')
        .height(36)
        .padding({ left: 12, right: 12 })
        .borderRadius(AtelierMetrics.PILL_RADIUS)
        .backgroundEffect({
          radius: glassBlurRadius(false, this.t().isDark),
          saturation: glassSaturation(this.t()),
          brightness: glassBrightness(this.t()),
          color: this.t().glassClearFill
        })
        .shadow({ radius: 18, color: this.t().glassShadow, offsetX: 0, offsetY: 6 })

        GlassOpticalRim({
          themeMode: this.themeMode,
          cornerRadius: AtelierMetrics.PILL_RADIUS,
          specularWidth: '66%',
          causticWidth: '48%'
        })
      }
      .width(this.boardSizeVp)
      .height(36)
      .margin({ top: 6 })

      Blank()

      // 7. 底部悬浮液态玻璃控制胶囊（下方丝绸海浪实时流淌透射）
      FloatingLiquidGlassDock({
        actions: this.getDockActions(),
        themeMode: this.themeMode,
        onSelectAction: (id: string) => {
          this.handleDockAction(id);
        }
      })
        .margin({ bottom: this.getBottomSafeVp() + 18 })
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  PlayerQuietRow(isTopStrip: boolean) {
    Row({ space: 10 }) {
      Row()
        .width(8)
        .height(8)
        .borderRadius(AtelierMetrics.PILL_RADIUS)
        .backgroundColor(
          this.currentTurn === this.getStripColor(isTopStrip) && !this.engine.isGameOver()
            ? this.t().accent
            : this.t().evalTrackBg
        )
        .shadow(
          this.currentTurn === this.getStripColor(isTopStrip) && !this.engine.isGameOver()
            ? { radius: 10, color: this.t().accentGlow, offsetX: 0, offsetY: 0 }
            : { radius: 0, color: Color.Transparent, offsetX: 0, offsetY: 0 }
        )

      Text(this.getPlayerDisplayName(this.getStripColor(isTopStrip)))
        .fontSize(13.5)
        .fontWeight(
          this.currentTurn === this.getStripColor(isTopStrip) ? FontWeight.Bold : FontWeight.Regular
        )
        .fontColor(
          this.currentTurn === this.getStripColor(isTopStrip)
            ? this.t().inkPrimary
            : this.t().inkMuted
        )

      Row({ space: 4 }) {
        Text(
          this.getStripColor(isTopStrip) === 'w'
            ? this.formatCapturedGlyphs(this.materialSummary.whiteCaptured, 'b')
            : this.formatCapturedGlyphs(this.materialSummary.blackCaptured, 'w')
        )
          .fontSize(12.5)
          .fontColor(this.t().inkMuted)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        if (this.getStripColor(isTopStrip) === 'w' && this.materialSummary.whiteAdvantage > 0) {
          Text(`+${this.materialSummary.whiteAdvantage}`)
            .fontSize(11)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.t().isDark ? this.t().accent : this.t().accentDeep)
        } else if (this.getStripColor(isTopStrip) === 'b' && this.materialSummary.whiteAdvantage < 0) {
          Text(`+${Math.abs(this.materialSummary.whiteAdvantage)}`)
            .fontSize(11)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.t().isDark ? this.t().accent : this.t().accentDeep)
        }
      }
      .layoutWeight(1)

      if (this.isClockEnabled()) {
        Text(
          this.formatClockMs(this.getStripColor(isTopStrip) === 'w' ? this.whiteTimeMs : this.blackTimeMs)
        )
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor(
            (this.getStripColor(isTopStrip) === 'w' ? this.whiteTimeMs : this.blackTimeMs) <= 30000
              ? this.t().checkStamp
              : (this.currentTurn === this.getStripColor(isTopStrip) && !this.isMatchEnded()
                ? (this.t().isDark ? this.t().accent : this.t().accentDeep)
                : this.t().inkMuted)
          )
          .padding({ left: 9, right: 9, top: 3, bottom: 3 })
          .borderRadius(AtelierMetrics.PILL_RADIUS)
          .backgroundColor(
            this.currentTurn === this.getStripColor(isTopStrip) && !this.isMatchEnded()
              ? this.t().accentSoftFill
              : this.t().segmentTrackBg
          )
      } else if (this.proModeEnabled && this.gameMode === 'ai' && this.isAiSide(this.getStripColor(isTopStrip)) && this.evalDepth > 0) {
        Text(`D${this.evalDepth}`)
          .fontSize(10.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.t().inkSubtle)
          .letterSpacing(0.8)
      }
    }
    .width(this.boardSizeVp)
    .height(36)
    .padding({ left: 6, right: 6 })
    .rotate({
      angle: (isTopStrip && this.gameMode === 'local' && this.tabletopOrientation === 'face_to_face') ? 180 : 0
    })
    .animation({ duration: 360, curve: Curve.EaseInOut })
  }

  // =========================================================================
  // 双主题液态玻璃弹层 1：兵升变选择器
  // =========================================================================
  @Builder
  PromotionGlassOverlay() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.t().scrimColor)
        .onClick(() => {
          this.pendingPromotionMoves = [];
        })

      Column() {
        LiquidGlassCard({
          themeMode: this.themeMode,
          cardRadius: AtelierMetrics.SHEET_RADIUS,
          padH: 22,
          padV: 22,
          isSheet: true
        }) {
          Column({ space: 16 }) {
            Text('PROMOTION  ·  兵升变')
              .fontSize(11)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.t().accent)
              .letterSpacing(2.2)
              .width('100%')
              .textAlign(TextAlign.Center)

            Row({ space: 10 }) {
              ForEach(PROMOTION_CHOICES, (choice: PromotionChoice) => {
                Column({ space: 4 }) {
                  Text(this.currentTurn === 'w' ? choice.glyphWhite : choice.glyphBlack)
                    .fontSize(30)
                    .fontColor(this.t().inkPrimary)
                  Text(choice.zhLabel)
                    .fontSize(12)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.t().isDark ? this.t().accent : this.t().accentDeep)
                }
                .layoutWeight(1)
                .height(78)
                .justifyContent(FlexAlign.Center)
                .borderRadius(16)
                .backgroundColor(this.t().promoTileBg)
                .border({
                  width: { top: 1.1, bottom: 0.8, left: 0.8, right: 0.8 },
                  color: {
                    top: this.t().glassRimTop,
                    bottom: this.t().glassRimBottom,
                    left: this.t().glassRimSide,
                    right: this.t().glassRimSide
                  }
                })
                .onTouch((event: TouchEvent) => {
                  if (event.type === TouchType.Down) {
                    feedbackService.tap();
                  }
                })
                .onClick(() => {
                  this.selectPromotion(choice.kind);
                })
              }, (choice: PromotionChoice) => `${this.themeMode}_${choice.kind}`)
            }
            .width('100%')
          }
          .width('100%')
        }
      }
      .width('86%')
      .constraintSize({ maxWidth: 360 })
      .rotate({
        angle: (this.gameMode === 'local' && this.tabletopOrientation === 'face_to_face' && this.currentTurn === 'b')
          ? 180
          : 0
      })
      .transition(TransitionEffect.scale({ x: 0.92, y: 0.92 }).combine(TransitionEffect.OPACITY).animation({
        duration: 260,
        curve: curves.springMotion(0.4, 0.78)
      }))
    }
    .width('100%')
    .height('100%')
  }

  // =========================================================================
  // 双主题液态玻璃弹层 2：局内设定面板（含一键切换素影/影金主题）
  // =========================================================================
  @Builder
  SettingsGlassOverlay() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.t().scrimColor)
        .transition(TransitionEffect.OPACITY.animation({ duration: 240, curve: Curve.EaseOut }))
        .onClick(() => {
          this.showSettingsSheet = false;
        })

      Column() {
        LiquidGlassCard({
          themeMode: this.themeMode,
          cardRadius: AtelierMetrics.SHEET_RADIUS,
          padH: 22,
          padV: 18,
          isSheet: true
        }) {
          Column({ space: 16 }) {
            Row()
              .width(38)
              .height(4)
              .borderRadius(2)
              .backgroundColor(this.t().sheetHandleColor)

            Row() {
              Column({ space: 2 }) {
                Text('SETTINGS')
                  .fontSize(10)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.t().accent)
                  .letterSpacing(2.0)
                Text('对局设定')
                  .fontSize(18)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.t().inkPrimary)
              }
              .alignItems(HorizontalAlign.Start)

              Blank()

              Row() {
                SpringPillButton({
                  label: '完成',
                  styleVariant: 'subtle',
                  btnHeight: 34,
                  fontSizeVp: 13,
                  themeMode: this.themeMode,
                  onAction: () => {
                    this.showSettingsSheet = false;
                  }
                })
              }
              .width(68)
            }
            .width('100%')

            Column({ space: 6 }) {
              Text('视觉主题  ·  THEME')
                .fontSize(10.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.t().inkMuted)
                .letterSpacing(1.2)
                .width('100%')

              LiquidSlidingSegment({
                options: this.themeLabels,
                selectedIndex: this.themeMode === 'light' ? 0 : 1,
                trackHeight: 42,
                compact: false,
                themeMode: this.themeMode,
                useAccentThumb: true,
                onSelect: (idx: number) => {
                  this.setTheme(idx === 0 ? 'light' : 'dark');
                }
              })
            }

            Column({ space: 6 }) {
              Text('对弈模式  ·  MODE')
                .fontSize(10.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.t().inkMuted)
                .letterSpacing(1.2)
                .width('100%')

              LiquidSlidingSegment({
                options: this.modeLabels,
                selectedIndex: this.gameMode === 'ai' ? 0 : 1,
                trackHeight: 44,
                compact: false,
                themeMode: this.themeMode,
                useAccentThumb: true,
                onSelect: (idx: number) => {
                  const targetMode: GameMode = idx === 0 ? 'ai' : 'local';
                  if (targetMode !== this.gameMode) {
                    this.startMatch(targetMode, true);
                  }
                }
              })
            }

            if (this.gameMode === 'ai') {
              Column({ space: 8 }) {
                Text(`STOCKFISH 棋力  ·  ${this.getCurrentPreset().eloTag}`)
                  .fontSize(10.5)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.t().inkMuted)
                  .letterSpacing(1.2)
                  .width('100%')

                LiquidSlidingChipBar({
                  labels: this.difficultyLabels,
                  selectedIndex: this.selectedDifficultyIdx,
                  barHeight: 38,
                  themeMode: this.themeMode,
                  onSelect: (idx: number) => {
                    this.selectedDifficultyIdx = idx;
                  }
                })
              }
              .transition(
                TransitionEffect.OPACITY
                  .combine(TransitionEffect.translate({ y: -6 }))
                  .animation({ duration: 220, curve: Curve.EaseOut })
              )
            }

            Row({ space: 10 }) {
              Row() {
                SpringPillButton({
                  label: this.boardFlipped ? '还原棋盘方向' : '翻转棋盘 180°',
                  styleVariant: 'glass',
                  btnHeight: 46,
                  fontSizeVp: 13,
                  themeMode: this.themeMode,
                  onAction: () => {
                    this.boardFlipped = !this.boardFlipped;
                    this.boardVersion++;
                    this.showSettingsSheet = false;
                  }
                })
              }
              .layoutWeight(1)

              Row() {
                if (this.gameMode === 'local') {
                  SpringPillButton({
                    label: this.tabletopOrientation === 'face_to_face' ? '切至同向视角' : '切至面对面',
                    styleVariant: 'primary',
                    btnHeight: 46,
                    fontSizeVp: 13,
                    themeMode: this.themeMode,
                    onAction: () => {
                      this.tabletopOrientation = this.tabletopOrientation === 'face_to_face' ? 'classic' : 'face_to_face';
                      this.boardVersion++;
                      this.showSettingsSheet = false;
                    }
                  })
                } else {
                  SpringPillButton({
                    label: this.humanColor === 'w' ? '换执黑重开' : '换执白重开',
                    styleVariant: 'primary',
                    btnHeight: 46,
                    fontSizeVp: 13,
                    themeMode: this.themeMode,
                    onAction: () => {
                      this.humanColor = this.humanColor === 'w' ? 'b' : 'w';
                      this.startMatch('ai');
                    }
                  })
                }
              }
              .layoutWeight(1)
            }
            .width('100%')

            // 局内快捷切换专业模式
            Row({ space: 12 }) {
              Column({ space: 2 }) {
                Text('专业模式')
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.t().inkPrimary)
                Text('显示精准引擎分值与态势透视镜（◎）')
                  .fontSize(11)
                  .fontColor(this.t().inkMuted)
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              LiquidGlassToggle({
                isOn: this.proModeEnabled,
                themeMode: this.themeMode,
                onToggle: (next: boolean) => {
                  feedbackService.setProModeEnabled(next);
                  if (!next && this.tacticalSightEnabled) {
                    this.tacticalSightEnabled = false;
                  }
                  this.boardVersion++;
                }
              })
            }
            .width('100%')
            .padding({ top: 4, bottom: 2 })

            // 进入完整设置页（振动 / 音效 / 主题）
            Row() {
              SpringPillButton({
                label: `更多设置  ·  振动 ${this.hapticEnabled ? '开' : '关'} / 音效 ${this.soundEnabled ? '开' : '关'}`,
                styleVariant: 'subtle',
                btnHeight: 42,
                fontSizeVp: 13,
                themeMode: this.themeMode,
                onAction: () => {
                  this.showSettingsSheet = false;
                  this.showSettingsPage = true;
                }
              })
            }
            .width('100%')
          }
          .width('100%')
          .padding({ bottom: 4 })
        }
      }
      .width('92%')
      .constraintSize({ maxWidth: 420 })
      .margin({ bottom: this.getBottomSafeVp() + 14 })
      .transition(TransitionEffect.translate({ y: 40 }).combine(TransitionEffect.OPACITY).animation({
        duration: 280,
        curve: curves.springMotion(0.42, 0.8)
      }))
    }
    .width('100%')
    .height('100%')
  }

  // =========================================================================
  // 双主题液态玻璃弹层 3：终局结算卡
  // =========================================================================
  @Builder
  ResultGlassOverlay() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.t().scrimColor)
        .onClick(() => {
          this.showResultSheet = false;
        })

      Column() {
        LiquidGlassCard({
          themeMode: this.themeMode,
          cardRadius: AtelierMetrics.SHEET_RADIUS,
          padH: 26,
          padV: 26,
          isSheet: true
        }) {
          Column({ space: 14 }) {
            Text('FINALE  ·  终局')
              .fontSize(11)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.t().accent)
              .letterSpacing(2.4)

            Text(this.getGameOverHeadline())
              .fontSize(38)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.t().inkPrimary)
              .letterSpacing(-0.5)

            Text(`${this.getGameOverSubtitle()}  ·  共 ${this.moveHistory.length} 步`)
              .fontSize(12)
              .fontColor(this.t().inkMuted)
              .margin({ bottom: 4 })

            // 人机终局专属：整局胜势曲线 + 最大转折手标记
            if (this.gameMode === 'ai' && this.plyEvalRecords.length >= 3) {
              Column({ space: 6 }) {
                Canvas(this.sparklineCtx)
                  .width('100%')
                  .height(62)
                  .borderRadius(12)
                  .backgroundColor(this.t().segmentTrackBg)
                  .onReady(() => {
                    this.drawEvalSparkline();
                  })
                  .onAreaChange(() => {
                    this.drawEvalSparkline();
                  })

                if (this.turningPointPly > 0) {
                  Text(`胜势走势 · 最大转折 第 ${Math.ceil(this.turningPointPly / 2)} 回合 (${this.turningPointSwingLabel})`)
                    .fontSize(11)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.t().inkMuted)
                }
              }
              .width('100%')
              .margin({ bottom: 4 })
            }

            if (this.gameMode === 'puzzle') {
              CinematicGoldButton({
                icon: '▸',
                label: '下一道残局',
                themeMode: this.themeMode,
                onAction: () => {
                  this.startPuzzle(this.currentPuzzleIdx + 1);
                }
              })

              SpringPillButton({
                label: '返回残局列表',
                styleVariant: 'glass',
                btnHeight: 46,
                fontSizeVp: 14,
                themeMode: this.themeMode,
                onAction: () => {
                  this.showResultSheet = false;
                  this.showPuzzleBrowser = true;
                }
              })
            } else {
              CinematicGoldButton({
                icon: '↻',
                label: '再来一局',
                themeMode: this.themeMode,
                onAction: () => {
                  this.startMatch(this.gameMode);
                }
              })

              if (this.gameMode === 'ai' && this.turningPointPly > 0) {
                SpringPillButton({
                  label: `⚡ 定位最大转折手（第 ${Math.ceil(this.turningPointPly / 2)} 回合）`,
                  styleVariant: 'subtle',
                  btnHeight: 44,
                  fontSizeVp: 13.5,
                  themeMode: this.themeMode,
                  onAction: () => {
                    this.enterReplayAt(this.turningPointPly);
                  }
                })
              } else if (this.moveHistory.length > 0) {
                SpringPillButton({
                  label: '复盘本局棋谱',
                  styleVariant: 'subtle',
                  btnHeight: 46,
                  fontSizeVp: 14,
                  themeMode: this.themeMode,
                  onAction: () => {
                    this.enterReplayAt(this.moveHistory.length);
                  }
                })
              }

              SpringPillButton({
                label: '返回首页',
                styleVariant: 'glass',
                btnHeight: 46,
                fontSizeVp: 14,
                themeMode: this.themeMode,
                onAction: () => {
                  this.returnHome();
                }
              })
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Center)
        }
      }
      .width('84%')
      .constraintSize({ maxWidth: 356 })
    }
    .width('100%')
    .height('100%')
  }

  // =========================================================================
  // 独立设置页：振动反馈 / 落子音效 / 视觉主题
  // =========================================================================
  @Builder
  SettingsPageView() {
    Stack({ alignContent: Alignment.TopStart }) {
      Scroll() {
        Column({ space: 12 }) {
          // 顶部导航：返回 + 标题
          Row({ space: 14 }) {
            Stack({ alignContent: Alignment.Center }) {
              Stack({ alignContent: Alignment.Center }) {
                Text('←')
                  .fontSize(18)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.t().inkPrimary)
              }
              .width(40)
              .height(40)
              .borderRadius(AtelierMetrics.PILL_RADIUS)
              .backgroundEffect({
                radius: glassBlurRadius(false, this.t().isDark),
                saturation: glassSaturation(this.t()),
                brightness: glassBrightness(this.t()),
                color: this.settingsBackPressed ? this.t().glassClearPressed : this.t().glassClearFill
              })
              .shadow({ radius: 18, color: this.t().glassShadow, offsetX: 0, offsetY: 6 })

              GlassOpticalRim({
                themeMode: this.themeMode,
                cornerRadius: AtelierMetrics.PILL_RADIUS,
                specularWidth: '58%',
                causticWidth: '40%'
              })
            }
            .width(40)
            .height(40)
            .scale({ x: this.settingsBackPressed ? 0.90 : 1.0, y: this.settingsBackPressed ? 0.90 : 1.0 })
            .animation({
              duration: this.settingsBackPressed ? 90 : 360,
              curve: this.settingsBackPressed ? Curve.EaseOut : curves.springMotion(0.36, 0.74)
            })
            .onTouch((event: TouchEvent) => {
              if (event.type === TouchType.Down) {
                this.settingsBackPressed = true;
                feedbackService.tap();
              } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
                this.settingsBackPressed = false;
              }
            })
            .onClick(() => {
              this.showSettingsPage = false;
            })

            Column({ space: 2 }) {
              Text('SETTINGS')
                .fontSize(10)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.t().accent)
                .letterSpacing(2.0)
              Text('设置')
                .fontSize(22)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.t().inkPrimary)
            }
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .padding({ top: this.getTopSafeVp() + 8, bottom: 10 })

          // 分组零：棋手战绩档案
          this.SettingsSectionLabel('棋手档案  ·  CAREER STATS')
          LiquidGlassCard({ themeMode: this.themeMode, padH: 14, padV: 14 }) {
            Row() {
              this.StatCell(`${this.statsTotalGames}`, '人机对局')
              this.StatCell(`${this.statsWins}`, '胜场')
              this.StatCell(`${this.statsBestStreak}`, '最高连胜')
              this.StatCell(`${chessStatsService.getSolvedCount(this.statsSolvedPuzzlesCsv)}/${CHESS_PUZZLES.length}`, '残局通关')
            }
            .width('100%')
          }

          // 分组一：对弈体验（专业模式开关）
          this.SettingsSectionLabel('对弈体验  ·  PLAY MODE')
          LiquidGlassCard({ themeMode: this.themeMode }) {
            this.SettingsToggleRow('pro')
          }

          // 分组二：触感与声音
          this.SettingsSectionLabel('触感与声音  ·  HAPTICS & SOUND')
          LiquidGlassCard({ themeMode: this.themeMode }) {
            this.SettingsToggleRow('haptic')
            Divider()
              .strokeWidth(0.6)
              .color(this.t().isDark ? 'rgba(255, 255, 255, 0.08)' : 'rgba(28, 36, 32, 0.08)')
            this.SettingsToggleRow('sound')
            Divider()
              .strokeWidth(0.6)
              .color(this.t().isDark ? 'rgba(255, 255, 255, 0.08)' : 'rgba(28, 36, 32, 0.08)')
            // 试听落子效果
            Row() {
              Column({ space: 2 }) {
                Text('试一下落子')
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.t().inkPrimary)
                Text(this.hapticEnabled || this.soundEnabled ? '按当前设置播放一次“哒”' : '振动与音效均已关闭')
                  .fontSize(11.5)
                  .fontColor(this.t().inkMuted)
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              Text('哒 · 试听')
                .fontSize(13)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.t().isDark ? this.t().accent : this.t().accentDeep)
                .height(34)
                .padding({ left: 14, right: 14 })
                .borderRadius(AtelierMetrics.PILL_RADIUS)
                .backgroundColor(this.previewBtnPressed ? this.t().accentSoftBorder : this.t().accentSoftFill)
                .border({ width: 0.8, color: this.t().accentSoftBorder })
                .scale({ x: this.previewBtnPressed ? 0.93 : 1.0, y: this.previewBtnPressed ? 0.93 : 1.0 })
                .animation({
                  duration: this.previewBtnPressed ? 90 : 340,
                  curve: this.previewBtnPressed ? Curve.EaseOut : curves.springMotion(0.36, 0.74)
                })
                .onTouch((event: TouchEvent) => {
                  if (event.type === TouchType.Down) {
                    this.previewBtnPressed = true;
                  } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
                    this.previewBtnPressed = false;
                  }
                })
                .onClick(() => {
                  feedbackService.preview();
                })
            }
            .width('100%')
            .height(64)
          }

          // 分组二：视觉主题
          this.SettingsSectionLabel('视觉主题  ·  APPEARANCE')
          LiquidGlassCard({ themeMode: this.themeMode }) {
            Column({ space: 10 }) {
              LiquidSlidingSegment({
                options: this.themeLabels,
                selectedIndex: this.themeMode === 'light' ? 0 : 1,
                trackHeight: 42,
                compact: false,
                themeMode: this.themeMode,
                useAccentThumb: true,
                onSelect: (idx: number) => {
                  this.setTheme(idx === 0 ? 'light' : 'dark');
                }
              })
              Text(this.themeMode === 'light' ? '素影 · 晨海浮光跃金与高透光学玻璃' : '影金 · 深海月夜与暖金流光')
                .fontSize(11.5)
                .fontColor(this.t().inkMuted)
                .width('100%')
            }
            .padding({ top: 12, bottom: 12 })
          }

          // 分组三：关于
          this.SettingsSectionLabel('关于  ·  ABOUT')
          LiquidGlassCard({ themeMode: this.themeMode }) {
            Column({ space: 6 }) {
              Text('Atelier Chess · 格弈')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.t().inkPrimary)
                .width('100%')
              Text('Stockfish 11 原生 C++ 引擎  ·  FIDE 完整规则  ·  HarmonyOS')
                .fontSize(11.5)
                .fontColor(this.t().inkMuted)
                .width('100%')
            }
            .padding({ top: 14, bottom: 14 })
          }
        }
        .width('100%')
        .padding({ left: 20, right: 20, bottom: this.getBottomSafeVp() + 28 })
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .align(Alignment.Top)
    }
    .width('100%')
    .height('100%')
    .transition(
      TransitionEffect.translate({ x: 48 })
        .combine(TransitionEffect.OPACITY)
        .animation({ duration: 300, curve: curves.springMotion(0.4, 0.86) })
    )
  }

  @Builder
  SettingsSectionLabel(title: string) {
    Text(title)
      .fontSize(11)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.t().inkMuted)
      .letterSpacing(1.2)
      .width('100%')
      .padding({ left: 6, top: 10 })
  }

  /**
   * 设置开关行（kind: 'haptic' | 'sound' | 'pro'），直接读取组件状态以保证响应式刷新
   */
  @Builder
  SettingsToggleRow(kind: string) {
    Row({ space: 14 }) {
      Stack({ alignContent: Alignment.Center }) {
        Text(kind === 'haptic' ? '≈' : (kind === 'sound' ? '♪' : '◎'))
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.t().isDark ? this.t().accent : this.t().accentDeep)
      }
      .width(36)
      .height(36)
      .borderRadius(12)
      .backgroundColor(this.t().accentSoftFill)

      Column({ space: 2 }) {
        Text(kind === 'haptic' ? '振动反馈' : (kind === 'sound' ? '落子音效' : '专业模式'))
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.t().inkPrimary)
        Text(
          kind === 'haptic'
            ? '按键轻触与棋子落盘时的细腻马达触感'
            : (kind === 'sound'
              ? '棋子落到棋盘上清脆的“哒”声'
              : '开启精准引擎分值、搜索深度与态势透视镜（红框/火力/落点安危）')
        )
          .fontSize(11.5)
          .fontColor(this.t().inkMuted)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      LiquidGlassToggle({
        isOn: kind === 'haptic' ? this.hapticEnabled : (kind === 'sound' ? this.soundEnabled : this.proModeEnabled),
        themeMode: this.themeMode,
        onToggle: (next: boolean) => {
          if (kind === 'haptic') {
            feedbackService.setHapticEnabled(next);
          } else if (kind === 'sound') {
            feedbackService.tap();
            feedbackService.setSoundEnabled(next);
          } else {
            feedbackService.setProModeEnabled(next);
            if (!next && this.tacticalSightEnabled) {
              this.tacticalSightEnabled = false;
            }
            this.boardVersion++;
          }
        }
      })
    }
    .width('100%')
    .height(68)
  }

  @Builder
  StatCell(value: string, caption: string) {
    Column({ space: 4 }) {
      Text(value)
        .fontSize(20)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.t().isDark ? this.t().accent : this.t().accentDeep)
      Text(caption)
        .fontSize(11)
        .fontColor(this.t().inkMuted)
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
  }

  // =========================================================================
  // 精选战术残局画廊（12 道经典杀棋题，复用根部舞台 + List 虚拟化 + fastGlass 120Hz 零卡顿）
  // =========================================================================
  @Builder
  PuzzleListCard(puzzle: ChessPuzzle, idx: number, solved: boolean) {
    LiquidGlassCard({ themeMode: this.themeMode, cardRadius: 20, padH: 16, padV: 14, fastGlass: true }) {
      Row({ space: 14 }) {
        Stack({ alignContent: Alignment.Center }) {
          Text(solved ? '✓' : puzzle.indexLabel)
            .fontSize(14)
            .fontWeight(FontWeight.Bold)
            .fontColor(
              solved
                ? this.t().accentTextOnFill
                : (this.t().isDark ? this.t().accent : this.t().accentDeep)
            )
        }
        .width(38)
        .height(38)
        .borderRadius(12)
        .backgroundColor(solved ? this.t().accent : this.t().accentSoftFill)

        Column({ space: 3 }) {
          Row({ space: 8 }) {
            Text(puzzle.title)
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.t().inkPrimary)
            Text(puzzle.difficulty === 1 ? '★' : (puzzle.difficulty === 2 ? '★★' : '★★★'))
              .fontSize(10.5)
              .fontColor(this.t().isDark ? '#F3CF74' : '#B8892E')
          }
          Text(puzzle.themeTag)
            .fontSize(11.5)
            .fontColor(this.t().inkMuted)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Text('→')
          .fontSize(16)
          .fontColor(this.t().isDark ? this.t().inkMuted : this.t().accent)
      }
      .width('100%')
      .onClick(() => {
        feedbackService.tap();
        this.startPuzzle(idx);
      })
    }
  }

  @Builder
  PuzzleBrowserView() {
    Column() {
      // 固定顶部导航栏（保留独立实时液态玻璃返回按钮与通关计数胶囊）
      Row({ space: 14 }) {
        Stack({ alignContent: Alignment.Center }) {
          Stack({ alignContent: Alignment.Center }) {
            Text('←')
              .fontSize(18)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.t().inkPrimary)
          }
          .width(40)
          .height(40)
          .borderRadius(AtelierMetrics.PILL_RADIUS)
          .backgroundEffect({
            radius: glassBlurRadius(false, this.t().isDark),
            saturation: glassSaturation(this.t()),
            brightness: glassBrightness(this.t()),
            color: this.puzzleBackPressed ? this.t().glassClearPressed : this.t().glassClearFill
          })
          .shadow({ radius: 14, color: this.t().glassShadow, offsetX: 0, offsetY: 5 })

          GlassOpticalRim({
            themeMode: this.themeMode,
            cornerRadius: AtelierMetrics.PILL_RADIUS,
            specularWidth: '58%',
            causticWidth: '40%'
          })
        }
        .width(40)
        .height(40)
        .scale({ x: this.puzzleBackPressed ? 0.90 : 1.0, y: this.puzzleBackPressed ? 0.90 : 1.0 })
        .animation({
          duration: this.puzzleBackPressed ? 90 : 360,
          curve: this.puzzleBackPressed ? Curve.EaseOut : curves.springMotion(0.36, 0.74)
        })
        .onTouch((event: TouchEvent) => {
          if (event.type === TouchType.Down) {
            this.puzzleBackPressed = true;
            feedbackService.tap();
          } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
            this.puzzleBackPressed = false;
          }
        })
        .onClick(() => {
          this.showPuzzleBrowser = false;
        })

        Column({ space: 2 }) {
          Text('TACTICAL PUZZLES')
            .fontSize(10)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.t().accent)
            .letterSpacing(2.0)
          Text('残局研习')
            .fontSize(22)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.t().inkPrimary)
        }
        .alignItems(HorizontalAlign.Start)

        Blank()

        Text(`${chessStatsService.getSolvedCount(this.statsSolvedPuzzlesCsv)} / ${CHESS_PUZZLES.length}`)
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.t().isDark ? '#F3CF74' : this.t().accentDeep)
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          .borderRadius(AtelierMetrics.PILL_RADIUS)
          .backgroundColor(this.t().accentSoftFill)
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: this.getTopSafeVp() + 8, bottom: 10 })

      // 虚拟化 List 列表 + fastGlass 硬件合批玻璃卡片（仅挂载可视项与 2 个缓冲项）
      List({ space: 12 }) {
        ForEach(CHESS_PUZZLES, (puzzle: ChessPuzzle, idx: number) => {
          ListItem() {
            this.PuzzleListCard(
              puzzle,
              idx,
              chessStatsService.isPuzzleSolved(puzzle.id, this.statsSolvedPuzzlesCsv)
            )
          }
        }, (puzzle: ChessPuzzle) => `${this.themeMode}_${puzzle.id}_${chessStatsService.isPuzzleSolved(puzzle.id, this.statsSolvedPuzzlesCsv) ? '1' : '0'}`)
      }
      .width('100%')
      .layoutWeight(1)
      .cachedCount(2)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .contentStartOffset(4)
      .contentEndOffset(this.getBottomSafeVp() + 28)
      .padding({ left: 20, right: 20 })
    }
    .width('100%')
    .height('100%')
    .transition(
      TransitionEffect.translate({ x: 48 })
        .combine(TransitionEffect.OPACITY)
        .animation({ duration: 280, curve: curves.springMotion(0.4, 0.86) })
    )
  }

  /**
   * 系统返回手势：优先关闭残局页/设置页/复盘/弹层，其次从对弈返回首页
   */
  onBackPress(): boolean {
    if (this.showPuzzleBrowser) {
      this.showPuzzleBrowser = false;
      return true;
    }
    if (this.showSettingsPage) {
      this.showSettingsPage = false;
      return true;
    }
    if (this.pendingPromotionMoves.length > 0) {
      this.pendingPromotionMoves = [];
      return true;
    }
    if (this.showSettingsSheet) {
      this.showSettingsSheet = false;
      return true;
    }
    if (this.showResultSheet) {
      this.showResultSheet = false;
      return true;
    }
    if (this.replayPly >= 0) {
      this.exitReplay();
      return true;
    }
    if (this.currentScreen === 'game') {
      this.returnHome();
      return true;
    }
    return false;
  }
}
