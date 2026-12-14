/**
 * Atelier Chess（格弈）主页面
 * 双主题体系：
 * - 素影（Light · Sunlit Atelier）：日光石灰华建筑摄影舞台 + 深松柏青单一强调色 + 三层高透光学液态玻璃
 * - 影金（Dark · Midnight Gold）：Cinematic 电影暗场暖金极光丝浪 + 暗场高通透液态玻璃
 * 核心能力：原生 Stockfish 11 C++ 引擎人机对弈 + 同机双人面对面 180° 对弈 + GPU 零卡顿落盘动画 + 弹簧滑动交互。
 */
import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { curves, display, window } from '@kit.ArkUI';
import { ChessBoardCanvas } from '../components/ChessBoardCanvas';
import { CinematicBackdrop } from '../components/CinematicBackdrop';
import { LanLobbyOverlay } from '../components/LanLobbyOverlay';
import { LaunchSplashOverlay } from '../components/LaunchSplashOverlay';
import { LuminousCausticsLayer } from '../components/LuminousCausticsLayer';
import { OnlineLobbyOverlay } from '../components/OnlineLobbyOverlay';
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
import {
  CHESS_PUZZLES,
  ChessPuzzle,
  PUZZLE_CATEGORY_TABS,
  PuzzleCategory,
  PuzzleCategoryTab
} from '../engine/ChessPuzzles';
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
import {
  AnalyzedMoveItem,
  AnalysisProgress,
  FullGameAnalysisReport,
  MoveQuality,
  runFullGameAnalysis
} from '../engine/GameAnalysisService';
import { detectOpening, OpeningInfo } from '../engine/OpeningBook';
import { EngineAnalysisResult, stockfishService } from '../engine/StockfishService';
import {
  AtelierMetrics,
  AtelierThemeColors,
  BOARD_SKIN_PRESETS,
  BoardSkinId,
  BoardSkinPreset,
  getAtelierTheme,
  glassBlurRadius,
  glassBrightness,
  glassSaturation,
  PIECE_SKIN_PRESETS,
  PieceSkinId,
  PieceSkinPreset,
  ThemeMode,
  ThemePreference
} from '../model/AtelierTheme';
import { appSettingsService } from '../service/AppSettingsService';
import { chessStatsService } from '../service/ChessStatsService';
import { feedbackService } from '../service/FeedbackService';
import { gameSessionService, SavedGameSession, SavedPlyEval } from '../service/GameSessionService';
import {
  formatDateDisplay,
  getTodayDateKey,
  lichessPuzzleService
} from '../service/LichessPuzzleService';
import {
  lanChessService,
  LanHostStatus,
  LanMatchStartInfo
} from '../service/LanChessService';
import { LanDiscoveredRoom } from '../service/LanProtocol';
import { AccountProviderType, accountService } from '../service/AccountService';
import {
  onlineChessService,
  OnlineHealthCheckResult,
  OnlineMatchStartInfo
} from '../service/OnlineChessService';
import { normalizeOnlineServerUrl } from '../service/OnlineProtocol';
import {
  buildPgnString,
  copyPgnToClipboard,
  PgnSaveOutcome,
  savePgnToFile,
  sharePgnText
} from '../service/PgnService';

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
  @StorageProp('topSafePx') @Watch('onSafeAreaChanged') topSafePx: number = 0;
  @StorageProp('bottomSafePx') @Watch('onSafeAreaChanged') bottomSafePx: number = 0;
  @StorageProp('isAppInBackground') @Watch('onBackgroundStateChanged') isAppInBackground: boolean = false;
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
  @StorageProp('statsDailySolvedDate') statsDailySolvedDate: string = '';

  // 持久化主题偏好（跟随系统/素影/影金）、棋力、棋钟、执子、双人视角与棋盘/棋子皮肤
  @StorageProp('themePreference') themePreference: ThemePreference = 'system';
  @StorageProp('effectiveThemeMode') @Watch('onEffectiveThemeChanged') themeMode: ThemeMode = 'light';
  @StorageProp('selectedDifficultyIdx') selectedDifficultyIdx: number = 2; // 默认俱乐部
  @StorageProp('selectedTimeControlIdx') selectedTimeControlIdx: number = 0; // 默认不限时
  @StorageProp('humanColor') humanColor: PieceColor = 'w';
  @StorageProp('tabletopOrientation') tabletopOrientation: TabletopOrientation = 'face_to_face';
  @StorageProp('boardSkinId') @Watch('onSkinChanged') boardSkinId: BoardSkinId = 'atelier';
  @StorageProp('pieceSkinId') @Watch('onSkinChanged') pieceSkinId: PieceSkinId = 'atelier';
  // 每日题库与残局偏好：默认自由破局（不强制唯一最优解）+ 可开关最优解法提示
  @StorageProp('puzzleStrictBestMove') puzzleStrictBestMove: boolean = false;
  @StorageProp('puzzleHintEnabled') puzzleHintEnabled: boolean = true;
  @StorageProp('playerNickname') playerNickname: string = '格弈棋手';
  @StorageProp('onlineServerUrl') onlineServerUrl: string = '';
  // 华为账号 / 游客登录状态（由 AccountService 持久化并实时同步）
  @StorageProp('accountSignedIn') accountSignedIn: boolean = false;
  @StorageProp('accountProvider') accountProvider: AccountProviderType = 'none';
  @StorageProp('accountUserId') accountUserId: string = '';
  @StorageProp('accountShortTag') accountShortTag: string = '';

  // 未完棋局持久化摘要（由 GameSessionService 实时同步）
  @StorageProp('hasSavedGame') hasSavedGame: boolean = false;
  @StorageProp('savedGameSummary') savedGameSummary: string = '';

  // 页面导航与对局模式状态
  @State private currentScreen: ScreenView = 'home';
  @State private gameMode: GameMode = 'ai';

  // 对弈计时钟状态
  @State private whiteTimeMs: number = 0;
  @State private blackTimeMs: number = 0;
  @State private timeoutLoser: PieceColor | undefined = undefined;
  @State private resignLoser: PieceColor | undefined = undefined;
  @State private agreedDraw: boolean = false;
  private clockTimer: number = -1;
  private lastClockTickMs: number = 0;
  private lastClockSaveMs: number = 0;

  // 开局百科识别 + 无损对局复盘 + 赛后全盘分析状态
  @State private currentOpening: OpeningInfo | undefined = undefined;
  @State private replayPly: number = -1; // -1 表示实时对局；>= 0 表示复盘到第 replayPly 半步
  @State private analysisReport: FullGameAnalysisReport | undefined = undefined;
  @State private isAnalyzingGame: boolean = false;
  @State private analysisDonePlies: number = 0;
  @State private analysisTotalPlies: number = 0;
  @State private showAnalysisSummarySheet: boolean = false;
  private analysisRunToken: number = 0;
  private matchResultRecorded: boolean = false;

  // 精选战术残局、每日一题与 Lichess 在线题库状态
  @State private showPuzzleBrowser: boolean = false;
  @State private puzzleBackPressed: boolean = false;
  @State private allPuzzles: ChessPuzzle[] = CHESS_PUZZLES;
  @State private activePuzzle: ChessPuzzle = CHESS_PUZZLES[0];
  @State private dailyPuzzle: ChessPuzzle = CHESS_PUZZLES[0];
  @State private isDailyPuzzleRun: boolean = false;
  @State private selectedPuzzleCategory: PuzzleCategory = 'all';
  @State private isSyncingLichess: boolean = false;
  @State private lichessSyncNotice: string = '';
  @State private currentPuzzleIdx: number = 0;
  @State private puzzleStep: number = 0;
  @State private puzzleSolvedCurrent: boolean = false;
  @State private puzzleFeedbackText: string = '';
  @State private puzzleFeedbackIsError: boolean = false;
  @State private isPuzzleBusy: boolean = false;
  @State private puzzleDiverged: boolean = false;
  @State private puzzleHintTogglePressed: boolean = false;
  private puzzleTimer: number = -1;
  private puzzleSearchToken: number = 0;
  private puzzleStartMaterialBalance: number = 0;
  private puzzlePlayerMovesCount: number = 0;

  // 首页次级玻璃按钮按压状态 + 海洋双棋子轻触拨动序号
  @State private local2pBtnPressed: boolean = false;
  @State private puzzleEntryBtnPressed: boolean = false;
  @State private onlineEntryBtnPressed: boolean = false;
  @State private lanEntryBtnPressed: boolean = false;
  @State private dailyBtnPressed: boolean = false;
  @State private resumeBtnPressed: boolean = false;
  @State private seaReactionSeq: number = 0;

  // 公网在线联机（Online WebSocket + 华为账号）状态
  @State private showOnlineLobby: boolean = false;
  @State private onlineIsSigningIn: boolean = false;
  @State private onlineServerStatusText: string = '';
  @State private onlineServerStatusOk: boolean = false;
  @State private onlineIsCheckingServer: boolean = false;
  @State private onlineIsConnecting: boolean = false;
  @State private onlineIsWaitingFriend: boolean = false;
  @State private onlineCreatedRoomCode: string = '';
  @State private onlineCreatedRoomColor: PieceColor = 'w';
  @State private onlineCreatedRoomTimeIdx: number = 0;
  @State private onlineIsMatching: boolean = false;
  @State private onlineMatchingCount: number = 1;
  @State private onlineConnectingHint: string = '';
  @State private onlineErrorText: string = '';
  @State private onlineMatchKind: 'friend' | 'match' = 'friend';
  private onlineHealthCheckToken: number = 0;
  private remoteOpponentZeroMs: number = 0;

  // 局域网联机（LAN）状态
  @State private showLanLobby: boolean = false;
  @State private lanLocalIp: string = '';
  @State private lanIsHosting: boolean = false;
  @State private lanIsConnecting: boolean = false;
  @State private lanIsScanning: boolean = false;
  @State private lanHostStatus: LanHostStatus | undefined = undefined;
  @State private lanDiscoveredRooms: LanDiscoveredRoom[] = [];
  @State private lanErrorText: string = '';
  @State private lanLocalColor: PieceColor = 'w';
  @State private lanLocalName: string = '格弈棋手';
  @State private lanOpponentName: string = '局域网棋友';
  @State private lanTimeControlIdx: number = 0;
  @State private lanRoomId: string = '';
  @State private lanPeerAddress: string = '';
  @State private lanRttMs: number = 0;
  @State private lanDisconnected: boolean = false;
  @State private lanDisconnectReason: string = '';
  @State private lanDrawOfferSent: boolean = false;
  @State private lanRematchSent: boolean = false;
  @State private showLanRematchDialog: boolean = false;
  @State private lanRematchSwapColors: boolean = true;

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
  private aiSearchToken: number = 0;
  private hintSearchToken: number = 0;
  private drawOfferToken: number = 0;
  private lastAiDrawOfferPly: number = -10;
  private lastHumanEvalCp: number = 0;
  private coachAutoHideTimer: number = -1;
  private stripNoticeTimer: number = -1;
  private aiRetryTimer: number = -1;
  private blunderHintTimer: number = -1;
  private moveScrollTimer: number = -1;
  private sparklineRedrawTimer: number = -1;
  @State private plyEvalRecords: PlyEvalRecord[] = [];
  private sparklineSettings: RenderingContextSettings = new RenderingContextSettings(true);
  private resultSparklineCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.sparklineSettings);
  private analysisSparklineCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.sparklineSettings);

  // 液态玻璃浮层与按压反馈状态
  @State private pendingPromotionMoves: ChessMove[] = [];
  @State private showSettingsSheet: boolean = false;
  @State private showResultSheet: boolean = false;
  @State private showMatchActionsSheet: boolean = false;
  @State private showDrawOfferDialog: boolean = false;
  @State private drawOfferFromColor: PieceColor = 'w';
  @State private isEvaluatingDrawOffer: boolean = false;
  @State private showPgnSheet: boolean = false;
  @State private pgnPreviewText: string = '';
  @State private pgnFeedbackText: string = '';
  @State private backBtnPressed: boolean = false;
  @State private themeBtnPressed: boolean = false;
  @State private gearBtnPressed: boolean = false;
  @State private settingsBackPressed: boolean = false;
  @State private previewBtnPressed: boolean = false;
  // 独立设置页（覆盖在首页/对弈之上，关闭后棋局状态完整保留）
  @State private showSettingsPage: boolean = false;
  // 冷启动纯白手写开屏动画（首帧延迟挂载主舞台，彻底杜绝任何主界面闪现/透视）
  @State private showLaunchSplash: boolean = true;
  @State private isMainStageMounted: boolean = false;
  private isSplashRevealing: boolean = false;

  private readonly difficultyLabels: string[] = AI_DIFFICULTY_PRESETS.map((p: AiDifficultyPreset) => p.label);
  private readonly timeControlLabels: string[] = TIME_CONTROL_PRESETS.map((p: TimeControlPreset) => p.label);
  private readonly sideLabels: string[] = ['执白', '执黑'];
  private readonly modeLabels: string[] = ['人机 Stockfish', '同机双人 2P'];
  private readonly themePrefLabels: string[] = ['跟随系统', '☼ 素影', '☾ 影金'];

  // 响应式棋盘尺寸
  @State private boardSizeVp: number = 344;
  private moveListScroller: Scroller = new Scroller();

  private t(): AtelierThemeColors {
    return getAtelierTheme(this.themeMode);
  }

  onEffectiveThemeChanged(): void {
    this.boardVersion++;
    this.syncStatusBarColor();
    this.scheduleSparklineRedraw();
  }

  onSkinChanged(): void {
    this.boardVersion++;
  }

  onSafeAreaChanged(): void {
    this.computeBoardSize();
  }

  onBackgroundStateChanged(): void {
    if (!this.isAppInBackground) {
      if (!this.isRemoteMode()) {
        // 非联机模式下回到前台重置棋钟基准时间戳，避免把后台停留时间误扣入棋钟；
        // 联机模式时钟以真实流逝时间为准，防止后台停表与对手产生时间漂移
        this.lastClockTickMs = Date.now();
      } else if (this.gameMode === 'online' && this.currentScreen === 'game' && !this.isMatchEnded()) {
        // 切回前台立即探活，快速发现系统挂起期间的断链并触发自动重连
        onlineChessService.sendPingNow();
      }
    }
  }

  private scheduleSparklineRedraw(): void {
    if (this.sparklineRedrawTimer !== -1) {
      clearTimeout(this.sparklineRedrawTimer);
    }
    this.sparklineRedrawTimer = setTimeout(() => {
      this.sparklineRedrawTimer = -1;
      if (this.showResultSheet) {
        this.drawEvalSparkline(this.resultSparklineCtx);
      }
      if (this.showAnalysisSummarySheet) {
        this.drawEvalSparkline(this.analysisSparklineCtx);
      }
    }, 60);
  }

  private getCatalogSolvedCount(): number {
    const ids = this.allPuzzles.map((p: ChessPuzzle) => p.id);
    return chessStatsService.getSolvedCountForIds(ids, this.statsSolvedPuzzlesCsv);
  }

  aboutToAppear(): void {
    this.computeBoardSize();
    this.allPuzzles = lichessPuzzleService.getAllPuzzles();
    this.dailyPuzzle = lichessPuzzleService.getCurrentDailyPuzzle();
    this.syncFromEngine();
    this.syncStatusBarColor();
    // 后台异步预热 Stockfish 原生引擎，避免冷启动阻塞主线程
    stockfishService.prewarmAsync();

    // 注册后台落盘钩子至 gameSessionService 单例，供 EntryAbility.onBackground 在进程回收前同步保存棋局与棋钟
    gameSessionService.registerBackgroundFlushHook(() => {
      if (this.currentScreen === 'game' && (this.gameMode === 'ai' || this.gameMode === 'local')) {
        this.persistCurrentGameSession(true, true);
      }
    });

    // 若上次进程在未完对局中被系统回收，启动后自动无损恢复原棋局与悔棋栈
    const saved = gameSessionService.getSavedSession();
    if (saved && saved.wasInGameScreen) {
      this.resumeSavedGame(true);
    }

    // 注册局域网联机与公网在线联机服务回调
    this.registerLanCallbacks();
    this.registerOnlineCallbacks();

    // 静默联网同步今日 Lichess 官方每日一题（离线时平滑使用本地日历映射题）
    if (!this.dailyPuzzle.isLichessOnline) {
      lichessPuzzleService.syncLichessDailyPuzzle().then((onlineDaily: ChessPuzzle | undefined) => {
        if (onlineDaily) {
          this.dailyPuzzle = onlineDaily;
        }
      }).catch(() => {});
    }
  }

  aboutToDisappear(): void {
    lanChessService.setCallbacks({});
    lanChessService.disconnectAll(true).catch(() => {});
    onlineChessService.setCallbacks({});
    onlineChessService.disconnectAll(true).catch(() => {});
    gameSessionService.registerBackgroundFlushHook(undefined);
    if (this.currentScreen === 'game' && (this.gameMode === 'ai' || this.gameMode === 'local')) {
      this.persistCurrentGameSession(true, true);
    }
    this.cancelAllEngineTasks();
    this.stopClock();
    this.clearPuzzleTimer();
    this.clearCoachTimer();
    this.clearStripNoticeTimer();
    if (this.moveScrollTimer !== -1) {
      clearTimeout(this.moveScrollTimer);
      this.moveScrollTimer = -1;
    }
    if (this.sparklineRedrawTimer !== -1) {
      clearTimeout(this.sparklineRedrawTimer);
      this.sparklineRedrawTimer = -1;
    }
  }

  private clearAiRetryTimer(): void {
    if (this.aiRetryTimer !== -1) {
      clearTimeout(this.aiRetryTimer);
      this.aiRetryTimer = -1;
    }
  }

  private clearBlunderHintTimer(): void {
    if (this.blunderHintTimer !== -1) {
      clearTimeout(this.blunderHintTimer);
      this.blunderHintTimer = -1;
    }
  }

  private cancelPendingHint(): void {
    this.hintSearchToken++;
    this.isHintLoading = false;
    this.hintMove = undefined;
    if (!this.isAiThinking && !this.isAnalyzingGame && !this.isPuzzleBusy) {
      stockfishService.stopSearch();
    }
  }

  private cancelAllEngineTasks(): void {
    this.clearAiRetryTimer();
    this.clearBlunderHintTimer();
    this.aiSearchToken++;
    this.hintSearchToken++;
    this.drawOfferToken++;
    this.analysisRunToken++;
    this.puzzleSearchToken++;
    this.isAiThinking = false;
    this.isHintLoading = false;
    this.isAnalyzingGame = false;
    this.isEvaluatingDrawOffer = false;
    this.isPuzzleBusy = false;
    stockfishService.stopSearch();
  }

  private persistCurrentGameSession(inGameScreen: boolean, syncFlush: boolean = false): void {
    if (this.gameMode !== 'ai' && this.gameMode !== 'local') {
      return;
    }
    if (this.isMatchEnded() || this.moveHistory.length === 0) {
      gameSessionService.clearSession();
      return;
    }
    const evalList: SavedPlyEval[] = this.plyEvalRecords.map((r: PlyEvalRecord): SavedPlyEval => ({
      ply: r.ply,
      whiteCp: r.whiteCp,
      whiteRatio: r.whiteRatio
    }));
    const session: SavedGameSession = {
      gameMode: this.gameMode,
      initialFen: this.engine.getInitialFen(),
      uciHistory: this.engine.getUciHistory(),
      humanColor: this.humanColor,
      difficultyIdx: this.selectedDifficultyIdx,
      timeControlIdx: this.selectedTimeControlIdx,
      whiteTimeMs: this.whiteTimeMs,
      blackTimeMs: this.blackTimeMs,
      boardFlipped: this.boardFlipped,
      tabletopOrientation: this.tabletopOrientation,
      evalLabel: this.evalLabel,
      evalWhiteCp: this.evalWhiteCp,
      evalWhiteRatio: this.evalWhiteRatio,
      evalDepth: this.evalDepth,
      plyEvalRecords: evalList,
      wasInGameScreen: inGameScreen,
      savedAtMs: Date.now()
    };
    gameSessionService.saveSession(session, syncFlush);
  }

  private resumeSavedGame(isAutoRecover: boolean): void {
    const saved = gameSessionService.getSavedSession();
    if (!saved || saved.uciHistory.length === 0) {
      return;
    }
    this.cancelAllEngineTasks();
    this.disconnectActiveRemoteSessions();
    stockfishService.startNewGame();
    this.stopClock();
    this.clearPuzzleTimer();

    const ok = this.engine.replayFromUci(saved.initialFen, saved.uciHistory);
    if (!ok) {
      gameSessionService.clearSession();
      return;
    }

    this.gameMode = saved.gameMode;
    appSettingsService.setDifficultyIdx(saved.difficultyIdx);
    appSettingsService.setTimeControlIdx(saved.timeControlIdx);
    appSettingsService.setHumanColor(saved.humanColor);
    appSettingsService.setTabletopOrientation(saved.tabletopOrientation);

    this.whiteTimeMs = saved.whiteTimeMs;
    this.blackTimeMs = saved.blackTimeMs;
    this.boardFlipped = saved.boardFlipped;
    this.evalLabel = saved.evalLabel;
    this.evalWhiteCp = saved.evalWhiteCp;
    this.evalWhiteRatio = saved.evalWhiteRatio;
    this.evalDepth = saved.evalDepth;
    this.plyEvalRecords = saved.plyEvalRecords.length > 0
      ? saved.plyEvalRecords.map((e: SavedPlyEval): PlyEvalRecord => ({
        ply: e.ply,
        whiteCp: e.whiteCp,
        whiteRatio: e.whiteRatio
      }))
      : [{ ply: 0, whiteCp: 0, whiteRatio: 0.5 }];
    this.dismissCoachBanner();
    this.lastHumanEvalCp = saved.evalWhiteCp * (saved.humanColor === 'w' ? 1 : -1);
    this.recomputeTurningPointFromRecords();

    this.selectedSquare = undefined;
    this.legalTargets = [];
    this.hintMove = undefined;
    this.pendingPromotionMoves = [];
    this.showSettingsSheet = false;
    this.showResultSheet = false;
    this.showMatchActionsSheet = false;
    this.showDrawOfferDialog = false;
    this.showPgnSheet = false;
    this.showAnalysisSummarySheet = false;
    this.showPuzzleBrowser = false;
    this.analysisReport = undefined;
    this.replayPly = -1;
    this.timeoutLoser = undefined;
    this.resignLoser = undefined;
    this.agreedDraw = false;
    this.matchResultRecorded = false;
    this.lastAiDrawOfferPly = -10;
    this.moveAnimSeq = 0;

    this.currentScreen = 'game';
    this.syncStatusBarColor();
    this.syncFromEngine(false);
    const savedTc = TIME_CONTROL_PRESETS[Math.max(0, Math.min(TIME_CONTROL_PRESETS.length - 1, saved.timeControlIdx))];
    if (savedTc.initialSeconds > 0) {
      this.startClock(true);
    }
    this.persistCurrentGameSession(true);
    this.showStripNotice(isAutoRecover ? '已自动恢复上次未完棋局' : '已继续上一局对弈', 2600, true);

    if (saved.gameMode === 'ai' && !this.isMatchEnded() && this.engine.getTurn() !== saved.humanColor) {
      this.triggerAiMove(360);
    }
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

  private recomputeTurningPointFromRecords(): void {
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
    } else {
      this.turningPointPly = -1;
      this.turningPointSwingLabel = '';
    }
  }

  private recordPlyEvalAndCheckCoach(ply: number, whiteCp: number, whiteRatio: number): void {
    // 截断因悔棋失效的后续评估记录，并追加当前半步评估
    const nextRecords = this.plyEvalRecords.filter((rec: PlyEvalRecord) => rec.ply < ply);
    nextRecords.push({ ply: ply, whiteCp: whiteCp, whiteRatio: whiteRatio });
    this.plyEvalRecords = nextRecords;

    // 实时重算整局最大转折点（相邻两次评估波动绝对值最大的半步）
    this.recomputeTurningPointFromRecords();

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
      this.clearBlunderHintTimer();
      this.blunderHintTimer = setTimeout(() => {
        this.blunderHintTimer = -1;
        this.requestHint();
      }, 80);
    }
  }

  /**
   * 终局卡 / 赛后报告内绘制整局胜势曲线（标注白黑胜率走向与最大转折手）
   */
  private drawEvalSparkline(ctx: CanvasRenderingContext2D): void {
    const w = ctx.width;
    const h = ctx.height;
    if (w <= 0 || h <= 0 || this.plyEvalRecords.length < 2) {
      return;
    }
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

  private isRemoteMode(): boolean {
    return this.gameMode === 'lan' || this.gameMode === 'online';
  }

  private getTimeControl(): TimeControlPreset {
    const idx = this.isRemoteMode() ? this.lanTimeControlIdx : this.selectedTimeControlIdx;
    const safeIdx = Math.max(0, Math.min(TIME_CONTROL_PRESETS.length - 1, idx));
    return TIME_CONTROL_PRESETS[safeIdx];
  }

  private isClockEnabled(): boolean {
    return this.gameMode !== 'puzzle' && this.getTimeControl().initialSeconds > 0;
  }

  private isMatchEnded(): boolean {
    const statusOver = this.gameStatus !== 'playing' && this.gameStatus !== 'check';
    return (
      statusOver ||
      this.timeoutLoser !== undefined ||
      this.resignLoser !== undefined ||
      this.agreedDraw ||
      (this.gameMode === 'puzzle' && this.puzzleSolvedCurrent)
    );
  }

  private startClock(forceStart: boolean = false): void {
    this.stopClock();
    if (!forceStart && !this.isClockEnabled()) {
      return;
    }
    this.lastClockTickMs = Date.now();
    this.lastClockSaveMs = this.lastClockTickMs;
    this.clockTimer = setInterval(() => {
      const now = Date.now();
      const rawDelta = Math.max(0, now - this.lastClockTickMs);
      const delta = this.isRemoteMode() ? rawDelta : Math.min(1000, rawDelta);
      this.lastClockTickMs = now;
      const isLanPaused = this.isRemoteMode()
        ? (this.currentScreen !== 'game' ||
          this.isMatchEnded() ||
          this.lanDisconnected ||
          this.moveHistory.length === 0)
        : (this.isAppInBackground ||
          this.showLaunchSplash ||
          this.currentScreen !== 'game' ||
          this.isMatchEnded() ||
          this.pendingPromotionMoves.length > 0 ||
          this.showSettingsSheet ||
          this.showSettingsPage ||
          this.showPuzzleBrowser ||
          this.showMatchActionsSheet ||
          this.showDrawOfferDialog ||
          this.showPgnSheet ||
          this.showAnalysisSummarySheet ||
          this.replayPly >= 0 ||
          this.moveHistory.length === 0);
      if (isLanPaused) {
        this.remoteOpponentZeroMs = 0;
        return;
      }
      if (this.currentTurn === 'w') {
        this.whiteTimeMs = Math.max(0, this.whiteTimeMs - delta);
        if (this.whiteTimeMs <= 0) {
          if (this.isRemoteMode() && this.lanLocalColor !== 'w') {
            this.remoteOpponentZeroMs += delta;
            if (this.remoteOpponentZeroMs >= 1500) {
              this.remoteOpponentZeroMs = 0;
              this.handleTimeout('w', true);
            }
          } else {
            this.handleTimeout('w', true);
          }
        } else {
          this.remoteOpponentZeroMs = 0;
        }
      } else {
        this.blackTimeMs = Math.max(0, this.blackTimeMs - delta);
        if (this.blackTimeMs <= 0) {
          if (this.isRemoteMode() && this.lanLocalColor !== 'b') {
            this.remoteOpponentZeroMs += delta;
            if (this.remoteOpponentZeroMs >= 1500) {
              this.remoteOpponentZeroMs = 0;
              this.handleTimeout('b', true);
            }
          } else {
            this.handleTimeout('b', true);
          }
        } else {
          this.remoteOpponentZeroMs = 0;
        }
      }
      if (!this.isRemoteMode() && now - this.lastClockSaveMs >= 3000) {
        this.lastClockSaveMs = now;
        this.persistCurrentGameSession(true);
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

  private clearInteractiveMatchOverlays(): void {
    this.pendingPromotionMoves = [];
    this.selectedSquare = undefined;
    this.legalTargets = [];
    this.hintMove = undefined;
    this.dismissCoachBanner();
    this.showMatchActionsSheet = false;
    this.showDrawOfferDialog = false;
    this.showSettingsSheet = false;
  }

  private handleTimeout(loser: PieceColor, notifyLanPeer: boolean = false): void {
    this.timeoutLoser = loser;
    this.stopClock();
    this.cancelAllEngineTasks();
    this.clearInteractiveMatchOverlays();
    if (this.isRemoteMode()) {
      if (notifyLanPeer && !this.lanDisconnected) {
        if (this.gameMode === 'online') {
          onlineChessService.sendTimeout(loser);
        } else {
          lanChessService.sendTimeout(loser);
        }
      }
    } else {
      gameSessionService.clearSession();
    }
    this.recordAiOutcomeIfNeeded();
    this.boardVersion++;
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
    if (this.agreedDraw) {
      this.matchResultRecorded = true;
      chessStatsService.recordGameResult('draw');
      return;
    }
    if (this.resignLoser !== undefined) {
      this.matchResultRecorded = true;
      chessStatsService.recordGameResult(this.resignLoser === this.humanColor ? 'loss' : 'win');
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
    return this.activePuzzle;
  }

  private getFilteredPuzzles(): ChessPuzzle[] {
    if (this.selectedPuzzleCategory === 'all') {
      return this.allPuzzles;
    }
    return this.allPuzzles.filter((p: ChessPuzzle) => p.category === this.selectedPuzzleCategory);
  }

  private isTodayDailySolved(): boolean {
    return chessStatsService.isDailyPuzzleSolved(getTodayDateKey(), this.statsDailySolvedDate);
  }

  private startDailyPuzzle(): void {
    this.dailyPuzzle = lichessPuzzleService.getCurrentDailyPuzzle();
    this.isDailyPuzzleRun = true;
    this.launchPuzzleInstance(this.dailyPuzzle, -1);
  }

  private startPuzzle(idx: number): void {
    const list = this.allPuzzles.length > 0 ? this.allPuzzles : CHESS_PUZZLES;
    const safeIdx = ((idx % list.length) + list.length) % list.length;
    this.isDailyPuzzleRun = false;
    this.launchPuzzleInstance(list[safeIdx], safeIdx);
  }

  private startPuzzleById(puzzleId: string): void {
    const idx = this.allPuzzles.findIndex((p: ChessPuzzle) => p.id === puzzleId);
    this.startPuzzle(idx >= 0 ? idx : 0);
  }

  private launchPuzzleInstance(puzzle: ChessPuzzle, listIdx: number): void {
    this.currentPuzzleIdx = listIdx;
    this.activePuzzle = puzzle;

    this.cancelAllEngineTasks();
    this.disconnectActiveRemoteSessions();
    this.stopClock();
    this.clearPuzzleTimer();

    this.gameMode = 'puzzle';
    this.engine.loadFen(puzzle.fen);
    this.puzzleStep = 0;
    this.puzzleSolvedCurrent = false;
    this.puzzleDiverged = false;
    this.puzzlePlayerMovesCount = 0;
    this.puzzleSearchToken++;
    const startMat = this.engine.getMaterialSummary();
    this.puzzleStartMaterialBalance = puzzle.playerColor === 'w' ? startMat.whiteAdvantage : -startMat.whiteAdvantage;
    this.puzzleFeedbackText = appSettingsService.getPuzzleStrictBestMove()
      ? `${puzzle.themeTag} · 仅最优解`
      : `${puzzle.themeTag} · 自由破局`;
    this.puzzleFeedbackIsError = false;
    this.isPuzzleBusy = false;
    this.replayPly = -1;
    this.timeoutLoser = undefined;
    this.resignLoser = undefined;
    this.agreedDraw = false;
    this.analysisReport = undefined;
    this.currentOpening = undefined;

    this.selectedSquare = undefined;
    this.legalTargets = [];
    this.hintMove = undefined;
    this.dismissCoachBanner();
    this.pendingPromotionMoves = [];
    this.showPuzzleBrowser = false;
    this.showSettingsSheet = false;
    this.showResultSheet = false;
    this.showMatchActionsSheet = false;
    this.showDrawOfferDialog = false;
    this.showPgnSheet = false;
    this.showAnalysisSummarySheet = false;

    this.boardFlipped = (puzzle.playerColor === 'b');
    this.moveAnimSeq = 0;
    this.currentScreen = 'game';
    this.syncStatusBarColor();
    this.syncFromEngine();
  }

  private syncLichessLibraryOnline(): void {
    if (this.isSyncingLichess) {
      return;
    }
    this.isSyncingLichess = true;
    this.lichessSyncNotice = '正在连接 Lichess 免费题库…';
    lichessPuzzleService.syncLichessDailyPuzzle().then((daily: ChessPuzzle | undefined) => {
      if (daily) {
        this.dailyPuzzle = daily;
        return lichessPuzzleService.syncExtraLichessPuzzles(5);
      }
      // 每日一题网络不可达时直接跳过批量拉取，避免连续超时卡顿
      return 0;
    }).then((added: number) => {
      this.allPuzzles = lichessPuzzleService.getAllPuzzles();
      this.isSyncingLichess = false;
      if (added > 0) {
        this.lichessSyncNotice = `✦ 已同步今日真题并新增 ${added} 道 Lichess 战术题`;
      } else if (this.dailyPuzzle.isLichessOnline) {
        this.lichessSyncNotice = '✦ Lichess 今日真题与扩展题库已是最新';
      } else {
        this.lichessSyncNotice = '当前离线，已启用本地 60 道精选每日题库';
      }
    }).catch(() => {
      this.isSyncingLichess = false;
      this.lichessSyncNotice = '网络暂不可用，可继续畅玩本地 60 道精选题库';
    });
  }

  private enterReplayAt(ply: number): void {
    if (this.moveHistory.length === 0 || this.pendingPromotionMoves.length > 0) {
      return;
    }
    // 若 AI 正在思考，先安全中止引擎搜索，待退出复盘时自动续算，避免盘面与复盘快照错位
    if (this.isAiThinking) {
      this.cancelAllEngineTasks();
    } else {
      this.cancelPendingHint();
    }
    const clamped = Math.max(0, Math.min(ply, this.moveHistory.length));
    this.replayPly = clamped;
    this.selectedSquare = undefined;
    this.legalTargets = [];
    this.hintMove = undefined;
    this.showResultSheet = false;
    this.showAnalysisSummarySheet = false;
    this.moveAnimSeq = 0;
    const snap = this.engine.getSnapshotAtPly(clamped);
    this.boardMatrix = snap.boardMatrix;
    this.lastMove = snap.lastMove;
    this.checkedKingSquare = snap.checkedKingSquare;

    // 赛后分析复盘：若当前局面即将走出的那一手存在欠妥/失误/恶手，直接在盘面绘出引擎推荐最佳着法箭头
    if (this.analysisReport && clamped < this.analysisReport.moves.length) {
      const upcoming = this.analysisReport.moves[clamped];
      if (
        upcoming.bestUci.length >= 4 &&
        (upcoming.quality === 'inaccuracy' || upcoming.quality === 'mistake' || upcoming.quality === 'blunder')
      ) {
        const probe = new ChessEngine();
        const ucis = this.engine.getUciHistory().slice(0, clamped);
        if (probe.replayFromUci(this.engine.getInitialFen(), ucis)) {
          const recMove = probe.findLegalMoveByUci(upcoming.bestUci);
          if (recMove) {
            this.hintMove = recMove;
          }
        }
      }
    }
    this.boardVersion++;
  }

  private exitReplay(): void {
    if (this.replayPly < 0) {
      return;
    }
    // 退出复盘时中止尚未完成的赛后分析，避免陈旧分析报告在中盘突然弹出
    if (this.isAnalyzingGame) {
      this.analysisRunToken++;
      this.isAnalyzingGame = false;
      stockfishService.stopSearch();
    }
    this.replayPly = -1;
    this.hintMove = undefined;
    this.moveAnimSeq = 0;
    this.syncFromEngine(false);
    // 若之前因进入复盘或分析中止了 AI 回合，退出复盘后自动恢复 AI 思考，杜绝死锁
    if (this.gameMode === 'ai' && !this.isMatchEnded() && this.engine.getTurn() !== this.humanColor) {
      this.triggerAiMove(320, 0);
    }
  }

  private syncStatusBarColor(): void {
    // 纯白 Apple 风格手写开屏采用深墨状态栏文字；揭幕后恢复主题配色（素影浅色深松柏 / 影金暗色暖白）
    const isWhiteSplashActive = this.showLaunchSplash && !this.isSplashRevealing;
    const useLightBarText = !isWhiteSplashActive && this.themeMode === 'dark';
    const contentColor = useLightBarText ? '#F3EFE8' : '#1D221F';
    try {
      const hostCtx = this.getUIContext().getHostContext();
      if (hostCtx) {
        try {
          if (this.themePreference === 'system') {
            hostCtx.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
          } else if (this.themePreference === 'dark') {
            hostCtx.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
          } else {
            hostCtx.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT);
          }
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

  private setThemePreference(pref: ThemePreference): void {
    appSettingsService.setThemePreference(pref);
    this.boardVersion++;
    this.syncStatusBarColor();
  }

  private getThemePreferenceIndex(): number {
    if (this.themePreference === 'light') {
      return 1;
    }
    if (this.themePreference === 'dark') {
      return 2;
    }
    return 0;
  }

  private toggleTheme(): void {
    this.setThemePreference(this.themeMode === 'light' ? 'dark' : 'light');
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
    const minFloor = maxByHeight < 264 ? 184 : 264;
    const clamped = Math.max(minFloor, Math.min(maxByWidth, maxByHeight, 640));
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
    const safeIdx = Math.max(0, Math.min(AI_DIFFICULTY_PRESETS.length - 1, this.selectedDifficultyIdx));
    return AI_DIFFICULTY_PRESETS[safeIdx];
  }

  private syncFromEngine(showGameOverModal: boolean = true): void {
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
      this.dismissCoachBanner();
      this.pendingPromotionMoves = [];
      gameSessionService.clearSession();
      this.recordAiOutcomeIfNeeded();
      if (showGameOverModal) {
        this.showResultSheet = true;
      }
    }
    this.boardVersion++;

    if (this.moveScrollTimer !== -1) {
      clearTimeout(this.moveScrollTimer);
    }
    this.moveScrollTimer = setTimeout(() => {
      this.moveScrollTimer = -1;
      try {
        this.moveListScroller.scrollEdge(Edge.End);
      } catch (_err) {
        // 忽略未挂载
      }
    }, 40);
  }

  // ===================== 公网在线联机（Online WebSocket + 华为账号）调度 =====================

  private disconnectActiveRemoteSessions(): void {
    if (this.isRemoteMode()) {
      if (this.gameMode === 'online') {
        onlineChessService.disconnectAll(true).catch(() => {});
      } else {
        lanChessService.disconnectAll(true).catch(() => {});
      }
      this.lanDisconnected = false;
      this.lanDisconnectReason = '';
      this.lanDrawOfferSent = false;
      this.lanRematchSent = false;
      this.showLanRematchDialog = false;
      this.remoteOpponentZeroMs = 0;
    }
  }

  private registerOnlineCallbacks(): void {
    onlineChessService.setCallbacks({
      onRoomCreated: (roomCode: string, hostColor: PieceColor, timeControlIdx: number) => {
        this.onlineIsConnecting = false;
        this.onlineConnectingHint = '';
        this.onlineIsWaitingFriend = true;
        this.onlineIsMatching = false;
        this.onlineCreatedRoomCode = roomCode;
        this.onlineCreatedRoomColor = hostColor;
        this.onlineCreatedRoomTimeIdx = timeControlIdx;
        this.onlineErrorText = '';
      },
      onMatchWaiting: (waitingCount: number, _timeControlIdx: number) => {
        this.onlineIsConnecting = false;
        this.onlineConnectingHint = '';
        this.onlineIsWaitingFriend = false;
        this.onlineIsMatching = true;
        this.onlineMatchingCount = waitingCount;
        this.onlineErrorText = '';
      },
      onMatchFound: (_roomId: string, opponentName: string) => {
        this.onlineIsMatching = false;
        this.onlineIsWaitingFriend = false;
        this.onlineIsConnecting = true;
        this.onlineConnectingHint = `已匹配 ${opponentName}，正在进入房间…`;
        this.onlineErrorText = '';
      },
      onMatchStarted: (info: OnlineMatchStartInfo) => {
        this.startOnlineMatchFromInfo(info);
      },
      onMoveReceived: (uci: string, ply: number, whiteTimeMs: number, blackTimeMs: number) => {
        if (this.gameMode !== 'online') {
          return;
        }
        this.applyRemoteLanMove(uci, ply, whiteTimeMs, blackTimeMs);
      },
      onDrawOfferReceived: (senderColor: PieceColor) => {
        if (this.gameMode !== 'online' || this.isMatchEnded()) {
          return;
        }
        this.drawOfferFromColor = senderColor;
        this.showMatchActionsSheet = false;
        this.showDrawOfferDialog = true;
        feedbackService.tap();
      },
      onDrawReplyReceived: (accepted: boolean) => {
        this.lanDrawOfferSent = false;
        if (this.gameMode !== 'online' || this.isMatchEnded()) {
          return;
        }
        if (accepted) {
          this.cancelAllEngineTasks();
          this.stopClock();
          this.clearInteractiveMatchOverlays();
          this.agreedDraw = true;
          feedbackService.tap();
          this.showStripNotice(`${this.lanOpponentName} 接受了提和，双方握手言和`, 3000, true);
          this.boardVersion++;
          this.showResultSheet = true;
        } else {
          this.showStripNotice(`${this.lanOpponentName} 婉拒了提和，对局继续`, 2800, false);
        }
      },
      onResignReceived: (senderColor: PieceColor) => {
        if (this.gameMode !== 'online' || this.isMatchEnded()) {
          return;
        }
        this.cancelAllEngineTasks();
        this.stopClock();
        this.clearInteractiveMatchOverlays();
        this.resignLoser = senderColor;
        feedbackService.tap();
        this.showStripNotice(`${this.lanOpponentName} 投子认输`, 3200, true);
        this.boardVersion++;
        this.showResultSheet = true;
      },
      onTimeoutReceived: (loserColor: PieceColor) => {
        if (this.gameMode !== 'online' || this.isMatchEnded()) {
          return;
        }
        this.handleTimeout(loserColor, false);
      },
      onRematchOfferReceived: (swapColors: boolean) => {
        if (this.gameMode !== 'online' || this.lanDisconnected || !this.isMatchEnded()) {
          return;
        }
        // 双方几乎同时点击再来一局时，仅由房主单边确认并广播 rematch_reply，彻底消除双重置竞态
        if (this.lanRematchSent) {
          if (onlineChessService.getRole() === 'host') {
            this.lanRematchSwapColors = swapColors;
            this.respondLanRematch(true);
          }
          return;
        }
        this.lanRematchSwapColors = swapColors;
        this.showResultSheet = false;
        this.showLanRematchDialog = true;
        feedbackService.tap();
      },
      onRematchReplyReceived: (
        accepted: boolean,
        hostColor: PieceColor,
        timeControlIdx: number,
        whiteTimeMs: number,
        blackTimeMs: number
      ) => {
        const wasWaitingRematch = this.lanRematchSent;
        this.lanRematchSent = false;
        if (this.gameMode !== 'online' || (!this.isMatchEnded() && !wasWaitingRematch)) {
          return;
        }
        if (accepted) {
          const nextLocal: PieceColor = onlineChessService.getRole() === 'host'
            ? hostColor
            : (hostColor === 'w' ? 'b' : 'w');
          this.startOnlineMatchFromInfo({
            role: onlineChessService.getRole(),
            roomId: this.lanRoomId,
            matchKind: this.onlineMatchKind,
            localColor: nextLocal,
            localName: this.lanLocalName,
            opponentName: this.lanOpponentName,
            timeControlIdx: timeControlIdx,
            whiteTimeMs: whiteTimeMs,
            blackTimeMs: blackTimeMs
          });
        } else {
          this.showStripNotice(`${this.lanOpponentName} 暂不继续下一局`, 2800, false);
        }
      },
      onLatencyUpdated: (rttMs: number) => {
        if (this.gameMode === 'online') {
          this.lanRttMs = rttMs;
        }
      },
      onReconnecting: (attempt: number, maxAttempts: number) => {
        if (this.currentScreen === 'game' && this.gameMode === 'online') {
          this.showStripNotice(`网络波动，正在自动重连（${attempt}/${maxAttempts}）…`, 5500, false);
        }
      },
      onResynced: (uciHistory: string[], whiteTimeMs: number, blackTimeMs: number, _hostColor: PieceColor) => {
        this.applyOnlineResync(uciHistory, whiteTimeMs, blackTimeMs);
      },
      onPeerOffline: (reason: string, graceSec: number) => {
        if (this.currentScreen === 'game' && this.gameMode === 'online' && !this.isMatchEnded()) {
          this.showStripNotice(reason, Math.max(4000, graceSec * 1000), false);
        }
      },
      onPeerReconnected: () => {
        if (this.currentScreen === 'game' && this.gameMode === 'online' && !this.isMatchEnded()) {
          this.showStripNotice(`${this.lanOpponentName} 已恢复连接，对局继续`, 3000, true);
        }
      },
      onDisconnected: (reason: string) => {
        this.onlineIsConnecting = false;
        this.onlineConnectingHint = '';
        this.onlineIsWaitingFriend = false;
        this.onlineIsMatching = false;
        this.onlineCreatedRoomCode = '';
        this.lanDrawOfferSent = false;
        this.lanRematchSent = false;
        this.showLanRematchDialog = false;
        if (this.currentScreen === 'game' && this.gameMode === 'online') {
          this.lanDisconnected = true;
          this.lanDisconnectReason = reason;
          this.stopClock();
          this.showDrawOfferDialog = false;
          this.showStripNotice(reason, 4500, false);
          this.boardVersion++;
        } else if (this.showOnlineLobby) {
          this.onlineErrorText = reason;
        }
      },
      onError: (msg: string) => {
        this.onlineIsConnecting = false;
        this.onlineConnectingHint = '';
        this.onlineIsWaitingFriend = false;
        this.onlineIsMatching = false;
        this.onlineCreatedRoomCode = '';
        this.onlineErrorText = msg;
      }
    });
  }

  private openOnlineLobby(): void {
    this.onlineErrorText = '';
    this.onlineIsConnecting = false;
    this.onlineConnectingHint = '';
    this.onlineIsWaitingFriend = false;
    this.onlineIsMatching = false;
    this.onlineCreatedRoomCode = '';
    this.showOnlineLobby = true;
    this.syncStatusBarColor();
    // 离线同步校验系统华为账号状态，防止系统侧已退出或切换账号
    accountService.verifyHuaweiSessionIfNeeded().catch(() => {});
    const savedUrl = appSettingsService.getOnlineServerUrl();
    if (savedUrl.length > 0) {
      this.checkOnlineServerHealth(savedUrl);
    }
  }

  private closeOnlineLobby(): void {
    if (this.onlineIsConnecting || this.onlineIsWaitingFriend || this.onlineIsMatching) {
      this.cancelOnlinePending();
    }
    this.onlineErrorText = '';
    this.onlineConnectingHint = '';
    this.showOnlineLobby = false;
    this.syncStatusBarColor();
  }

  private handleHuaweiSignIn(): void {
    if (this.onlineIsSigningIn) {
      return;
    }
    const ctx = this.getHostAbilityContext();
    if (!ctx) {
      this.onlineErrorText = '无法获取应用上下文，请重试';
      return;
    }
    this.onlineErrorText = '';
    this.onlineIsSigningIn = true;
    accountService.signInWithHuaweiId(ctx, true).then((res) => {
      this.onlineIsSigningIn = false;
      if (!res.ok) {
        this.onlineErrorText = res.errorMessage;
      } else {
        this.onlineErrorText = '';
        feedbackService.tap();
      }
    }).catch(() => {
      this.onlineIsSigningIn = false;
      this.onlineErrorText = '调起华为账号登录异常，可先使用游客模式体验';
    });
  }

  private handleGuestSignIn(): void {
    this.onlineErrorText = '';
    accountService.signInAsGuest();
    feedbackService.tap();
  }

  private handleAccountSignOut(): void {
    this.cancelOnlinePending();
    accountService.signOut();
    this.onlineErrorText = '';
  }

  private checkOnlineServerHealth(rawUrl: string): void {
    const token = ++this.onlineHealthCheckToken;
    this.onlineIsCheckingServer = true;
    onlineChessService.checkServerHealth(rawUrl).then((res: OnlineHealthCheckResult) => {
      if (token !== this.onlineHealthCheckToken) {
        return;
      }
      this.onlineIsCheckingServer = false;
      this.onlineServerStatusOk = res.ok;
      this.onlineServerStatusText = res.ok ? `● ${res.message}` : `○ ${res.message}`;
    }).catch(() => {
      if (token !== this.onlineHealthCheckToken) {
        return;
      }
      this.onlineIsCheckingServer = false;
      this.onlineServerStatusOk = false;
      this.onlineServerStatusText = '○ 服务器测速失败';
    });
  }

  private handleSaveOnlineServerSilent(rawUrl: string): void {
    const normalized = normalizeOnlineServerUrl(rawUrl);
    if (normalized) {
      appSettingsService.setOnlineServerUrl(normalized.httpBase);
    }
  }

  private handleSaveAndTestOnlineServer(rawUrl: string): void {
    const normalized = normalizeOnlineServerUrl(rawUrl);
    if (!normalized) {
      this.onlineServerStatusOk = false;
      this.onlineServerStatusText = '';
      this.onlineErrorText = '服务器地址格式无效，请输入 https://域名 或 IP:端口';
      return;
    }
    this.onlineErrorText = '';
    appSettingsService.setOnlineServerUrl(normalized.httpBase);
    this.checkOnlineServerHealth(normalized.httpBase);
  }

  private handleCreateFriendRoom(hostColor: PieceColor, timeControlIdx: number): void {
    this.onlineErrorText = '';
    this.onlineIsConnecting = true;
    this.onlineConnectingHint = '正在创建好友房间…';
    const uid = accountService.getUserId() || accountService.signInAsGuest().userId;
    const serverUrl = appSettingsService.getOnlineServerUrl();
    const nickname = appSettingsService.getPlayerNickname();
    onlineChessService.createFriendRoom(
      serverUrl,
      uid,
      nickname,
      hostColor,
      timeControlIdx
    ).then((ok: boolean) => {
      if (!ok) {
        this.onlineIsConnecting = false;
        this.onlineConnectingHint = '';
      }
    }).catch(() => {
      this.onlineIsConnecting = false;
      this.onlineConnectingHint = '';
      this.onlineErrorText = '创建好友房间失败，请检查服务器地址';
    });
  }

  private handleJoinFriendRoom(roomCode: string): void {
    this.onlineErrorText = '';
    this.onlineIsConnecting = true;
    this.onlineConnectingHint = '正在加入好友房间…';
    const uid = accountService.getUserId() || accountService.signInAsGuest().userId;
    const serverUrl = appSettingsService.getOnlineServerUrl();
    const nickname = appSettingsService.getPlayerNickname();
    onlineChessService.joinFriendRoom(
      serverUrl,
      uid,
      nickname,
      roomCode
    ).then((ok: boolean) => {
      if (!ok) {
        this.onlineIsConnecting = false;
        this.onlineConnectingHint = '';
      }
    }).catch(() => {
      this.onlineIsConnecting = false;
      this.onlineConnectingHint = '';
      this.onlineErrorText = '加入好友房间失败，请检查房间码与网络';
    });
  }

  private handleStartQuickMatch(timeControlIdx: number): void {
    this.onlineErrorText = '';
    this.onlineIsConnecting = true;
    this.onlineConnectingHint = '正在连接匹配队列…';
    const uid = accountService.getUserId() || accountService.signInAsGuest().userId;
    const serverUrl = appSettingsService.getOnlineServerUrl();
    const nickname = appSettingsService.getPlayerNickname();
    onlineChessService.startQuickMatch(
      serverUrl,
      uid,
      nickname,
      timeControlIdx
    ).then((ok: boolean) => {
      if (!ok) {
        this.onlineIsConnecting = false;
        this.onlineConnectingHint = '';
      }
    }).catch(() => {
      this.onlineIsConnecting = false;
      this.onlineConnectingHint = '';
      this.onlineErrorText = '发起在线匹配失败，请检查服务器地址';
    });
  }

  private cancelOnlinePending(): void {
    this.onlineIsConnecting = false;
    this.onlineConnectingHint = '';
    this.onlineIsWaitingFriend = false;
    this.onlineIsMatching = false;
    this.onlineCreatedRoomCode = '';
    onlineChessService.disconnectAll(false).catch(() => {});
  }

  private startOnlineMatchFromInfo(info: OnlineMatchStartInfo): void {
    lanChessService.disconnectAll(false).catch(() => {});
    this.cancelAllEngineTasks();
    this.stopClock();
    this.clearPuzzleTimer();

    this.gameMode = 'online';
    this.onlineMatchKind = info.matchKind;
    this.lanLocalColor = info.localColor;
    this.lanLocalName = info.localName;
    this.lanOpponentName = info.opponentName;
    this.lanTimeControlIdx = Math.max(0, Math.min(TIME_CONTROL_PRESETS.length - 1, info.timeControlIdx));
    this.lanRoomId = info.roomId;
    this.lanPeerAddress = appSettingsService.getOnlineServerUrl();
    this.lanRttMs = 0;
    this.remoteOpponentZeroMs = 0;
    this.lanDisconnected = false;
    this.lanDisconnectReason = '';
    this.lanDrawOfferSent = false;
    this.lanRematchSent = false;
    this.showLanRematchDialog = false;
    this.onlineIsConnecting = false;
    this.onlineConnectingHint = '';
    this.onlineIsWaitingFriend = false;
    this.onlineIsMatching = false;
    this.onlineCreatedRoomCode = '';
    this.onlineErrorText = '';
    this.showOnlineLobby = false;

    this.engine.reset();
    this.selectedSquare = undefined;
    this.legalTargets = [];
    this.hintMove = undefined;
    this.dismissCoachBanner();
    this.pendingPromotionMoves = [];
    this.showSettingsSheet = false;
    this.showResultSheet = false;
    this.showMatchActionsSheet = false;
    this.showDrawOfferDialog = false;
    this.showPgnSheet = false;
    this.showAnalysisSummarySheet = false;
    this.showPuzzleBrowser = false;
    this.analysisReport = undefined;
    this.evalLabel = '0.0';
    this.evalWhiteCp = 0;
    this.evalWhiteRatio = 0.5;
    this.evalDepth = 0;
    this.tacticalSightEnabled = false;
    this.clearStripNotice();
    this.resetCoachAndEvalCurve();
    this.currentOpening = undefined;
    this.replayPly = -1;
    this.timeoutLoser = undefined;
    this.resignLoser = undefined;
    this.agreedDraw = false;
    this.matchResultRecorded = false;

    this.whiteTimeMs = Math.max(0, info.whiteTimeMs);
    this.blackTimeMs = Math.max(0, info.blackTimeMs);
    if (this.getTimeControl().initialSeconds > 0) {
      this.startClock(true);
    }

    this.boardFlipped = info.localColor === 'b';
    this.moveAnimSeq = 0;
    this.currentScreen = 'game';
    this.syncStatusBarColor();
    this.syncFromEngine();
    feedbackService.tap();
    this.showStripNotice(
      `在线开局 · 你执${info.localColor === 'w' ? '白' : '黑'} vs ${info.opponentName}`,
      3200,
      true
    );
  }

  // ===================== 局域网联机（LAN）核心调度 =====================

  private registerLanCallbacks(): void {
    lanChessService.setCallbacks({
      onRoomsUpdated: (rooms: LanDiscoveredRoom[]) => {
        this.lanDiscoveredRooms = rooms;
      },
      onHostReady: (status: LanHostStatus) => {
        this.lanIsHosting = true;
        this.lanIsConnecting = false;
        this.lanHostStatus = status;
        this.lanLocalIp = status.localIp;
        this.lanErrorText = '';
      },
      onMatchStarted: (info: LanMatchStartInfo) => {
        this.startLanMatchFromInfo(info);
      },
      onMoveReceived: (uci: string, ply: number, whiteTimeMs: number, blackTimeMs: number) => {
        if (this.gameMode !== 'lan') {
          return;
        }
        this.applyRemoteLanMove(uci, ply, whiteTimeMs, blackTimeMs);
      },
      onDrawOfferReceived: (senderColor: PieceColor) => {
        if (this.gameMode !== 'lan' || this.isMatchEnded()) {
          return;
        }
        this.drawOfferFromColor = senderColor;
        this.showMatchActionsSheet = false;
        this.showDrawOfferDialog = true;
        feedbackService.tap();
      },
      onDrawReplyReceived: (accepted: boolean) => {
        this.lanDrawOfferSent = false;
        if (this.gameMode !== 'lan' || this.isMatchEnded()) {
          return;
        }
        if (accepted) {
          this.cancelAllEngineTasks();
          this.stopClock();
          this.clearInteractiveMatchOverlays();
          this.agreedDraw = true;
          feedbackService.tap();
          this.showStripNotice(`${this.lanOpponentName} 接受了提和，双方握手言和`, 3000, true);
          this.boardVersion++;
          this.showResultSheet = true;
        } else {
          this.showStripNotice(`${this.lanOpponentName} 婉拒了提和，对局继续`, 2800, false);
        }
      },
      onResignReceived: (senderColor: PieceColor) => {
        if (this.gameMode !== 'lan' || this.isMatchEnded()) {
          return;
        }
        this.cancelAllEngineTasks();
        this.stopClock();
        this.clearInteractiveMatchOverlays();
        this.resignLoser = senderColor;
        feedbackService.tap();
        this.showStripNotice(`${this.lanOpponentName} 投子认输`, 3200, true);
        this.boardVersion++;
        this.showResultSheet = true;
      },
      onTimeoutReceived: (loserColor: PieceColor) => {
        if (this.gameMode !== 'lan' || this.isMatchEnded()) {
          return;
        }
        this.handleTimeout(loserColor, false);
      },
      onRematchOfferReceived: (swapColors: boolean) => {
        if (this.gameMode !== 'lan' || this.lanDisconnected || !this.isMatchEnded()) {
          return;
        }
        if (this.lanRematchSent) {
          if (lanChessService.getRole() === 'host') {
            this.lanRematchSwapColors = swapColors;
            this.respondLanRematch(true);
          }
          return;
        }
        this.lanRematchSwapColors = swapColors;
        this.showResultSheet = false;
        this.showLanRematchDialog = true;
        feedbackService.tap();
      },
      onRematchReplyReceived: (
        accepted: boolean,
        hostColor: PieceColor,
        timeControlIdx: number,
        whiteTimeMs: number,
        blackTimeMs: number
      ) => {
        const wasWaitingRematch = this.lanRematchSent;
        this.lanRematchSent = false;
        if (this.gameMode !== 'lan' || (!this.isMatchEnded() && !wasWaitingRematch)) {
          return;
        }
        if (accepted) {
          const nextLocal: PieceColor = lanChessService.getRole() === 'host'
            ? hostColor
            : (hostColor === 'w' ? 'b' : 'w');
          this.startLanMatchFromInfo({
            role: lanChessService.getRole(),
            roomId: this.lanRoomId,
            localColor: nextLocal,
            localName: this.lanLocalName,
            opponentName: this.lanOpponentName,
            timeControlIdx: timeControlIdx,
            whiteTimeMs: whiteTimeMs,
            blackTimeMs: blackTimeMs,
            peerAddress: this.lanPeerAddress
          });
        } else {
          this.showStripNotice(`${this.lanOpponentName} 暂不继续下一局`, 2800, false);
        }
      },
      onLatencyUpdated: (rttMs: number) => {
        if (this.gameMode === 'lan') {
          this.lanRttMs = rttMs;
        }
      },
      onDisconnected: (reason: string) => {
        this.lanIsHosting = false;
        this.lanIsConnecting = false;
        this.lanHostStatus = undefined;
        this.lanDrawOfferSent = false;
        this.lanRematchSent = false;
        this.showLanRematchDialog = false;
        if (this.currentScreen === 'game' && this.gameMode === 'lan') {
          this.lanDisconnected = true;
          this.lanDisconnectReason = reason;
          this.stopClock();
          this.showDrawOfferDialog = false;
          this.showStripNotice(reason, 4500, false);
          this.boardVersion++;
        } else if (this.showLanLobby) {
          this.lanErrorText = reason;
        }
      },
      onError: (msg: string) => {
        this.lanIsHosting = false;
        this.lanIsConnecting = false;
        this.lanHostStatus = undefined;
        this.lanErrorText = msg;
      }
    });
  }

  private getHostAbilityContext(): common.UIAbilityContext | undefined {
    try {
      return this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    } catch (_err) {
      return undefined;
    }
  }

  private openLanLobby(): void {
    this.lanErrorText = '';
    this.lanIsConnecting = false;
    this.lanLocalIp = lanChessService.detectLocalIpv4();
    this.showLanLobby = true;
    this.syncStatusBarColor();
  }

  private closeLanLobby(): void {
    lanChessService.stopDiscovery();
    this.lanIsScanning = false;
    if (this.lanIsHosting || this.lanIsConnecting) {
      this.lanIsHosting = false;
      this.lanIsConnecting = false;
      this.lanHostStatus = undefined;
      lanChessService.disconnectAll(false).catch(() => {});
    }
    this.lanErrorText = '';
    this.showLanLobby = false;
    this.syncStatusBarColor();
  }

  private startLanHosting(hostColor: PieceColor, timeControlIdx: number): void {
    const ctx = this.getHostAbilityContext();
    if (!ctx) {
      this.lanErrorText = '无法获取应用上下文，请重试';
      return;
    }
    this.lanErrorText = '';
    lanChessService.stopDiscovery();
    this.lanIsScanning = false;
    lanChessService.startHosting(ctx, this.playerNickname, hostColor, timeControlIdx).catch(() => {
      this.lanIsHosting = false;
      this.lanErrorText = '创建局域网房间失败，请检查 Wi-Fi 状态';
    });
  }

  private stopLanHosting(): void {
    this.lanIsHosting = false;
    this.lanHostStatus = undefined;
    this.lanErrorText = '';
    lanChessService.disconnectAll(false).catch(() => {});
  }

  private refreshLanScan(): void {
    const ctx = this.getHostAbilityContext();
    this.lanLocalIp = lanChessService.detectLocalIpv4();
    if (!ctx) {
      return;
    }
    this.lanErrorText = '';
    this.lanIsScanning = lanChessService.startDiscovery(ctx);
  }

  private joinLanHost(host: string, port: number): void {
    this.lanErrorText = '';
    this.lanIsConnecting = true;
    lanChessService.joinHost(host, port, this.playerNickname).then((ok: boolean) => {
      if (!ok) {
        this.lanIsConnecting = false;
      }
    }).catch(() => {
      this.lanIsConnecting = false;
      this.lanErrorText = `连接 ${host}:${port} 失败，请检查地址与网络`;
    });
  }

  private startLanMatchFromInfo(info: LanMatchStartInfo): void {
    onlineChessService.disconnectAll(false).catch(() => {});
    this.cancelAllEngineTasks();
    this.stopClock();
    this.clearPuzzleTimer();

    this.gameMode = 'lan';
    this.lanLocalColor = info.localColor;
    this.lanLocalName = info.localName;
    this.lanOpponentName = info.opponentName;
    this.lanTimeControlIdx = Math.max(0, Math.min(TIME_CONTROL_PRESETS.length - 1, info.timeControlIdx));
    this.lanRoomId = info.roomId;
    this.lanPeerAddress = info.peerAddress;
    this.lanRttMs = 0;
    this.remoteOpponentZeroMs = 0;
    this.lanDisconnected = false;
    this.lanDisconnectReason = '';
    this.lanDrawOfferSent = false;
    this.lanRematchSent = false;
    this.showLanRematchDialog = false;
    this.lanIsHosting = false;
    this.lanIsConnecting = false;
    this.lanIsScanning = false;
    this.lanHostStatus = undefined;
    this.lanErrorText = '';
    this.showLanLobby = false;

    this.engine.reset();
    this.selectedSquare = undefined;
    this.legalTargets = [];
    this.hintMove = undefined;
    this.dismissCoachBanner();
    this.pendingPromotionMoves = [];
    this.showSettingsSheet = false;
    this.showResultSheet = false;
    this.showMatchActionsSheet = false;
    this.showDrawOfferDialog = false;
    this.showPgnSheet = false;
    this.showAnalysisSummarySheet = false;
    this.showPuzzleBrowser = false;
    this.analysisReport = undefined;
    this.evalLabel = '0.0';
    this.evalWhiteCp = 0;
    this.evalWhiteRatio = 0.5;
    this.evalDepth = 0;
    this.tacticalSightEnabled = false;
    this.clearStripNotice();
    this.resetCoachAndEvalCurve();
    this.currentOpening = undefined;
    this.replayPly = -1;
    this.timeoutLoser = undefined;
    this.resignLoser = undefined;
    this.agreedDraw = false;
    this.matchResultRecorded = false;

    this.whiteTimeMs = Math.max(0, info.whiteTimeMs);
    this.blackTimeMs = Math.max(0, info.blackTimeMs);
    if (this.getTimeControl().initialSeconds > 0) {
      this.startClock(true);
    }

    this.boardFlipped = info.localColor === 'b';
    this.moveAnimSeq = 0;
    this.currentScreen = 'game';
    this.syncStatusBarColor();
    this.syncFromEngine();
    feedbackService.tap();
    this.showStripNotice(
      `局域网开局 · 你执${info.localColor === 'w' ? '白' : '黑'} vs ${info.opponentName}`,
      3200,
      true
    );
  }

  private applyRemoteLanMove(uci: string, ply: number, whiteTimeMs: number, blackTimeMs: number): void {
    if (!this.isRemoteMode() || this.currentScreen !== 'game' || this.isMatchEnded()) {
      return;
    }
    if (this.engine.getTurn() === this.lanLocalColor) {
      return;
    }
    if (ply >= 0 && ply !== this.moveHistory.length + 1) {
      return;
    }
    const legal = this.engine.findLegalMoveByUci(uci);
    if (!legal) {
      this.showStripNotice('收到无效走法数据，请检查网络状态', 2600, false);
      return;
    }
    if (this.replayPly >= 0) {
      this.replayPly = -1;
    }
    this.remoteOpponentZeroMs = 0;
    this.lanDrawOfferSent = false;
    this.selectedSquare = undefined;
    this.legalTargets = [];
    this.pendingPromotionMoves = [];
    this.engine.makeMove(legal);
    if (this.isClockEnabled() && (whiteTimeMs > 0 || blackTimeMs > 0)) {
      this.whiteTimeMs = Math.max(0, whiteTimeMs);
      this.blackTimeMs = Math.max(0, blackTimeMs);
      this.lastClockTickMs = Date.now();
    }
    if (this.engine.isGameOver()) {
      this.clearInteractiveMatchOverlays();
    }
    this.moveAnimSeq++;
    this.syncFromEngine();
  }

  private applyOnlineResync(uciHistory: string[], whiteTimeMs: number, blackTimeMs: number): void {
    if (this.gameMode !== 'online' || this.currentScreen !== 'game') {
      return;
    }
    let caughtUp = 0;
    if (uciHistory.length > this.moveHistory.length) {
      if (this.replayPly >= 0) {
        this.replayPly = -1;
      }
      this.selectedSquare = undefined;
      this.legalTargets = [];
      this.pendingPromotionMoves = [];
      for (let i = this.moveHistory.length; i < uciHistory.length; i++) {
        const legal = this.engine.findLegalMoveByUci(uciHistory[i]);
        if (!legal) {
          break;
        }
        this.engine.makeMove(legal);
        caughtUp++;
      }
      if (this.engine.isGameOver()) {
        this.clearInteractiveMatchOverlays();
      }
    }
    if (this.isClockEnabled() && (whiteTimeMs > 0 || blackTimeMs > 0)) {
      this.whiteTimeMs = Math.max(0, whiteTimeMs);
      this.blackTimeMs = Math.max(0, blackTimeMs);
      this.lastClockTickMs = Date.now();
    }
    this.lanDisconnected = false;
    this.lanDisconnectReason = '';
    this.remoteOpponentZeroMs = 0;
    if (caughtUp > 0) {
      this.moveAnimSeq++;
      this.syncFromEngine();
      this.showStripNotice(`✓ 网络已恢复，已自动同步 ${caughtUp} 步着法`, 3200, true);
    } else {
      this.boardVersion++;
      this.showStripNotice('✓ 网络已恢复，对局继续', 2800, true);
    }
  }

  private handleLanRequestRematch(): void {
    if (!this.isRemoteMode()) {
      return;
    }
    if (this.lanDisconnected) {
      const targetMode = this.gameMode;
      this.returnHome();
      if (targetMode === 'online') {
        this.openOnlineLobby();
      } else {
        this.openLanLobby();
      }
      return;
    }
    if (this.lanRematchSent) {
      return;
    }
    this.lanRematchSent = true;
    if (this.gameMode === 'online') {
      onlineChessService.sendRematchOffer(true);
    } else {
      lanChessService.sendRematchOffer(true);
    }
    this.showStripNotice(`已邀请 ${this.lanOpponentName} 再来一局（互换黑白）…`, 3200, true);
  }

  private respondLanRematch(accepted: boolean): void {
    this.showLanRematchDialog = false;
    if (this.gameMode === 'online') {
      const nextOnline = onlineChessService.sendRematchReply(accepted, this.lanRematchSwapColors);
      if (accepted && nextOnline) {
        this.startOnlineMatchFromInfo(nextOnline);
      } else {
        this.showStripNotice('已婉拒再战邀请', 2200, false);
      }
      return;
    }
    const nextInfo = lanChessService.sendRematchReply(accepted, this.lanRematchSwapColors);
    if (accepted && nextInfo) {
      this.startLanMatchFromInfo(nextInfo);
    } else {
      this.showStripNotice('已婉拒再战邀请', 2200, false);
    }
  }

  private startMatch(mode: GameMode, keepSettingsOpen: boolean = false, overrideHumanColor?: PieceColor): void {
    if (mode === 'puzzle') {
      // 重试当前正在作答的题目，防止联网同步刷新 dailyPuzzle 后中途换题
      this.launchPuzzleInstance(this.activePuzzle, this.currentPuzzleIdx);
      return;
    }
    const effectiveHumanColor: PieceColor = overrideHumanColor ?? this.humanColor;
    this.cancelAllEngineTasks();
    this.disconnectActiveRemoteSessions();
    stockfishService.startNewGame();
    gameSessionService.clearSession();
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
    this.showMatchActionsSheet = false;
    this.showDrawOfferDialog = false;
    this.showPgnSheet = false;
    this.showAnalysisSummarySheet = false;
    this.showPuzzleBrowser = false;
    this.analysisReport = undefined;
    this.evalLabel = '0.0';
    this.evalWhiteCp = 0;
    this.evalWhiteRatio = 0.5;
    this.evalDepth = 0;
    this.clearStripNotice();
    this.resetCoachAndEvalCurve();
    this.currentOpening = undefined;
    this.replayPly = -1;
    this.timeoutLoser = undefined;
    this.resignLoser = undefined;
    this.agreedDraw = false;
    this.matchResultRecorded = false;
    this.lastAiDrawOfferPly = -10;

    const initMs = this.getTimeControl().initialSeconds * 1000;
    this.whiteTimeMs = initMs;
    this.blackTimeMs = initMs;
    if (initMs > 0) {
      this.startClock();
    }

    this.boardFlipped = (mode === 'ai' && effectiveHumanColor === 'b');
    this.moveAnimSeq = 0;
    this.currentScreen = 'game';
    this.syncStatusBarColor();
    this.syncFromEngine();

    if (mode === 'ai' && effectiveHumanColor === 'b') {
      this.triggerAiMove(360);
    }
  }

  private returnHome(): void {
    if (this.gameMode === 'ai' || this.gameMode === 'local') {
      this.persistCurrentGameSession(false);
    }
    if (this.isRemoteMode()) {
      if (this.gameMode === 'online') {
        onlineChessService.disconnectAll(true).catch(() => {});
      } else {
        lanChessService.disconnectAll(true).catch(() => {});
      }
      this.lanDisconnected = false;
      this.lanDrawOfferSent = false;
      this.lanRematchSent = false;
      this.showLanRematchDialog = false;
    }
    this.cancelAllEngineTasks();
    this.stopClock();
    this.clearPuzzleTimer();
    this.isPuzzleBusy = false;
    this.replayPly = -1;
    this.showSettingsSheet = false;
    this.showResultSheet = false;
    this.showMatchActionsSheet = false;
    this.showDrawOfferDialog = false;
    this.showPgnSheet = false;
    this.showAnalysisSummarySheet = false;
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
    if (this.isRemoteMode() && (this.lanDisconnected || this.currentTurn !== this.lanLocalColor)) {
      return;
    }
    if (this.gameMode === 'puzzle' && (this.puzzleSolvedCurrent || this.currentTurn !== this.getCurrentPuzzle().playerColor)) {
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
    if (this.isMatchEnded() || this.replayPly >= 0) {
      this.pendingPromotionMoves = [];
      return;
    }
    const chosen = this.pendingPromotionMoves.find((m: ChessMove) => m.promotion === kind);
    this.pendingPromotionMoves = [];
    if (chosen) {
      this.executePlayerMove(chosen);
    }
  }

  private previewSanForUci(uci: string): string {
    if (uci.length < 4) {
      return '';
    }
    const probe = new ChessEngine();
    probe.loadFen(this.engine.toFen());
    const legal = probe.findLegalMoveByUci(uci);
    if (!legal) {
      return '';
    }
    return probe.makeMove(legal).san;
  }

  private executePlayerMove(move: ChessMove): void {
    if (this.gameMode === 'online' && onlineChessService.getPhase() === 'reconnecting') {
      this.showStripNotice('网络波动，正在重连服务器，请稍候落子…', 2200, false);
      return;
    }
    const movedColor = move.piece.color;
    // 残局模式下在落子前记录原局面与参考最优解 SAN，供「仅最优解」等效核验与「自由破局」温和提示
    let expectedBestSan = '';
    const fenBeforePlayer = this.gameMode === 'puzzle' ? this.engine.toFen() : '';
    if (this.gameMode === 'puzzle' && !this.puzzleDiverged) {
      const expectedUci = (this.getCurrentPuzzle().solutionUci[this.puzzleStep] ?? '').trim().toLowerCase();
      if (expectedUci.length >= 4) {
        expectedBestSan = this.previewSanForUci(expectedUci);
      }
    }
    // 落子瞬间立即作废并复位正在计算中的提示与赛后分析请求
    this.cancelPendingHint();
    if (this.isAnalyzingGame) {
      this.analysisRunToken++;
      this.isAnalyzingGame = false;
    }
    this.dismissCoachBanner();
    this.clearStripNotice();
    this.selectedSquare = undefined;
    this.legalTargets = [];
    this.hintMove = undefined;
    this.analysisReport = undefined;
    const record = this.engine.makeMove(move);
    this.moveAnimSeq++;
    this.syncFromEngine();

    if (this.gameMode === 'puzzle') {
      this.handlePuzzleMoveResult(record.uci, expectedBestSan, fenBeforePlayer);
      return;
    }

    if (!this.isMatchEnded()) {
      this.applyClockIncrement(movedColor);
    }
    if (this.isRemoteMode()) {
      this.lanDrawOfferSent = false;
      if (this.gameMode === 'online') {
        onlineChessService.sendMove(
          record.uci,
          this.moveHistory.length,
          this.engine.toFen(),
          this.whiteTimeMs,
          this.blackTimeMs
        );
      } else {
        lanChessService.sendMove(
          record.uci,
          this.moveHistory.length,
          this.engine.toFen(),
          this.whiteTimeMs,
          this.blackTimeMs
        );
      }
      return;
    }
    this.persistCurrentGameSession(true);

    if (this.gameMode === 'ai' && !this.isMatchEnded() && this.engine.getTurn() !== this.humanColor) {
      this.triggerAiMove(480, 0);
    }
  }

  private completePuzzleSolved(puzzle: ChessPuzzle, headlineText: string): void {
    this.puzzleSolvedCurrent = true;
    this.puzzleFeedbackIsError = false;
    this.puzzleFeedbackText = headlineText;
    this.isPuzzleBusy = false;
    if (this.isDailyPuzzleRun) {
      chessStatsService.markDailyPuzzleSolved(getTodayDateKey());
      // 若为离线映射到内置题库的每日一题，同步标记其原题 ID 为已破
      const match = /^daily_\d{4}-\d{2}-\d{2}_(.+)$/.exec(puzzle.id);
      if (match && match[1]) {
        chessStatsService.markPuzzleSolved(match[1]);
      }
    } else {
      chessStatsService.markPuzzleSolved(puzzle.id);
    }
    this.clearPuzzleTimer();
    this.puzzleTimer = setTimeout(() => {
      if (this.currentScreen === 'game' && this.gameMode === 'puzzle' && !this.showPuzzleBrowser) {
        this.showResultSheet = true;
      }
    }, 560);
  }

  private getPromotionPieceLabel(kind: PieceKind): string {
    if (kind === 'r') {
      return '车';
    }
    if (kind === 'b') {
      return '象';
    }
    if (kind === 'n') {
      return '马';
    }
    return '后';
  }

  private syncPuzzleProgressWithHistory(puzzle: ChessPuzzle): void {
    const uciHist = this.engine.getUciHistory();
    let matchesPrefix = uciHist.length <= puzzle.solutionUci.length;
    if (matchesPrefix) {
      for (let i = 0; i < uciHist.length; i++) {
        if (uciHist[i].trim().toLowerCase() !== puzzle.solutionUci[i].trim().toLowerCase()) {
          matchesPrefix = false;
          break;
        }
      }
    }
    this.puzzleDiverged = !matchesPrefix;
    this.puzzleStep = matchesPrefix ? uciHist.length : 0;
    this.puzzlePlayerMovesCount = Math.ceil(uciHist.length / 2);
  }

  /**
   * 离开棋盘打开选题列表前安全结算挂起的残局定时器/引擎评估，彻底避免返回后 isPuzzleBusy 或对手轮次锁死棋盘
   */
  private settlePendingPuzzleTransition(): void {
    this.clearPuzzleTimer();
    this.puzzleSearchToken++;
    if (this.gameMode !== 'puzzle' || !this.isPuzzleBusy) {
      return;
    }
    this.isPuzzleBusy = false;
    const puzzle = this.getCurrentPuzzle();
    if (!this.puzzleSolvedCurrent && this.engine.getTurn() !== puzzle.playerColor && this.engine.canUndo()) {
      this.engine.undoMove();
      this.syncPuzzleProgressWithHistory(puzzle);
      this.moveAnimSeq = 0;
      this.puzzleFeedbackIsError = false;
      this.puzzleFeedbackText = this.puzzleDiverged
        ? '已恢复至你的回合 · 继续自由破局'
        : (appSettingsService.getPuzzleStrictBestMove()
          ? `${puzzle.themeTag} · 仅最优解`
          : `${puzzle.themeTag} · 自由破局`);
      this.syncFromEngine();
    }
  }

  private scheduleStrictPuzzleRollback(
    token: number,
    fenAfterPlayer: string,
    hintEnabled: boolean,
    delayMs: number = 520
  ): void {
    this.puzzleFeedbackIsError = true;
    this.puzzleFeedbackText = hintEnabled
      ? '✕ 并非最优解，已撤回（可点提示或切自由解）'
      : '✕ 并非最优解，已撤回请再试';
    this.isPuzzleBusy = true;
    this.clearPuzzleTimer();
    this.puzzleTimer = setTimeout(() => {
      this.puzzleTimer = -1;
      if (
        token !== this.puzzleSearchToken ||
        this.currentScreen !== 'game' ||
        this.gameMode !== 'puzzle' ||
        this.engine.toFen() !== fenAfterPlayer
      ) {
        return;
      }
      this.isPuzzleBusy = false;
      if (this.engine.canUndo()) {
        this.engine.undoMove();
      }
      this.syncPuzzleProgressWithHistory(this.getCurrentPuzzle());
      this.moveAnimSeq = 0;
      this.syncFromEngine();
    }, delayMs);
  }

  private continuePuzzleWithStockfishReply(
    puzzle: ChessPuzzle,
    token: number,
    fenAfterPlayer: string,
    preEvalRes: EngineAnalysisResult | undefined,
    justDiverged: boolean,
    expectedBestSan: string,
    isStrictEquivalent: boolean
  ): void {
    const isMatePuzzle = puzzle.category === 'mate' || puzzle.themeTag.includes('杀');
    const requiredPlayerMoves = Math.max(1, Math.ceil(puzzle.solutionUci.length / 2));
    const hintEnabled = appSettingsService.getPuzzleHintEnabled();

    const applyEvalAndReply = (res: EngineAnalysisResult): void => {
      if (
        token !== this.puzzleSearchToken ||
        this.currentScreen !== 'game' ||
        this.gameMode !== 'puzzle' ||
        this.engine.toFen() !== fenAfterPlayer
      ) {
        return;
      }

      const playerSign = puzzle.playerColor === 'w' ? 1 : -1;
      const playerEvalCp = res.ok ? res.evalWhiteCp * playerSign : 0;
      const mat = this.engine.getMaterialSummary();
      const currentMat = puzzle.playerColor === 'w' ? mat.whiteAdvantage : -mat.whiteAdvantage;
      const matGain = currentMat - this.puzzleStartMaterialBalance;

      // 非杀棋战术题：走出同等步数且确立决定性胜势（>= +4.2 兵，或净赚 >= 3 分且 >= +2.8 兵）即通关
      if (
        !isMatePuzzle &&
        res.ok &&
        this.puzzlePlayerMovesCount >= requiredPlayerMoves &&
        (playerEvalCp >= 420 || (matGain >= 3 && playerEvalCp >= 280))
      ) {
        this.completePuzzleSolved(
          puzzle,
          isStrictEquivalent ? '✦ 等效最优通关！精准制胜' : '✦ 自由破局通关！已确立制胜优势'
        );
        return;
      }

      const replyMove = (res.ok && res.bestMoveUci.length >= 4)
        ? (this.engine.findLegalMoveByUci(res.bestMoveUci) ?? this.engine.pickHeuristicFallbackMove())
        : this.engine.pickHeuristicFallbackMove();

      if (!replyMove) {
        this.isPuzzleBusy = false;
        this.syncFromEngine();
        return;
      }

      this.clearPuzzleTimer();
      this.puzzleTimer = setTimeout(() => {
        this.puzzleTimer = -1;
        if (
          token !== this.puzzleSearchToken ||
          this.currentScreen !== 'game' ||
          this.gameMode !== 'puzzle' ||
          this.engine.toFen() !== fenAfterPlayer
        ) {
          return;
        }
        this.isPuzzleBusy = false;
        this.engine.makeMove(replyMove);
        this.moveAnimSeq++;
        this.syncFromEngine();

        if (this.engine.isGameOver()) {
          this.puzzleFeedbackIsError = true;
          this.puzzleFeedbackText = this.engine.getGameStatus() === 'checkmate'
            ? '被对手反杀 · 点「悔棋」调整或「重试」'
            : '局面成和 · 点「悔棋」调整或「重试」';
        } else if (isStrictEquivalent) {
          this.puzzleFeedbackIsError = false;
          this.puzzleFeedbackText = isMatePuzzle
            ? '✦ 等效最优绝杀！继续完成将杀'
            : '✦ 等效最优着！继续锁定胜局';
        } else if (res.ok && playerEvalCp >= 260) {
          this.puzzleFeedbackIsError = false;
          this.puzzleFeedbackText = isMatePuzzle
            ? '自由破局 · 你占据大优，继续完成绝杀！'
            : '自由破局 · 胜势在握，继续扩大战果！';
        } else if (res.ok && playerEvalCp <= -150) {
          this.puzzleFeedbackIsError = true;
          this.puzzleFeedbackText = hintEnabled
            ? '局势偏劣 · 可点「悔棋」重选或点「提示」'
            : '局势偏劣 · 可点「悔棋」调整着法';
        } else {
          this.puzzleFeedbackIsError = false;
          this.puzzleFeedbackText = (justDiverged && hintEnabled && expectedBestSan.length > 0)
            ? `自由破局继续（上步参考最优 ${expectedBestSan}）`
            : '自由破局 · 轮到你继续行棋';
        }
      }, 260);
    };

    if (preEvalRes !== undefined) {
      applyEvalAndReply(preEvalRes);
      return;
    }

    stockfishService.evaluatePositionQuick(fenAfterPlayer, 11, 240).then((res) => {
      applyEvalAndReply(res);
    }).catch(() => {
      if (
        token !== this.puzzleSearchToken ||
        this.currentScreen !== 'game' ||
        this.gameMode !== 'puzzle' ||
        this.engine.toFen() !== fenAfterPlayer
      ) {
        return;
      }
      // 引擎异常时由本地战术启发式兜底应着，确保轮次可靠回到玩家方，绝不锁死棋盘
      this.isPuzzleBusy = false;
      const fallbackReply = this.engine.pickHeuristicFallbackMove();
      if (fallbackReply) {
        this.engine.makeMove(fallbackReply);
        this.moveAnimSeq++;
        this.syncFromEngine();
        this.puzzleFeedbackText = isStrictEquivalent ? '✦ 等效最优着！请继续行棋' : '自由破局 · 轮到你继续行棋';
      } else {
        this.syncFromEngine();
      }
    });
  }

  private handlePuzzleMoveResult(playedUci: string, expectedBestSan: string, fenBeforePlayer: string): void {
    const puzzle = this.getCurrentPuzzle();
    const normPlayedUci = playedUci.trim().toLowerCase();
    const expectedUci = !this.puzzleDiverged
      ? (puzzle.solutionUci[this.puzzleStep] ?? '').trim().toLowerCase()
      : '';
    const isDirectMate = this.engine.getGameStatus() === 'checkmate';
    this.puzzlePlayerMovesCount++;

    // 1. 无论是否按标准剧本，只要一步将杀对手即立刻通关
    if (isDirectMate) {
      this.completePuzzleSolved(
        puzzle,
        this.puzzleDiverged ? '✦ 自由绝杀通关！精彩变招' : '✦ 绝杀通关！精妙战术'
      );
      return;
    }

    // 2. 仍在标准解主线且命中标准最优解
    if (!this.puzzleDiverged && expectedUci.length >= 4 && normPlayedUci === expectedUci) {
      this.puzzleStep++;
      this.puzzleFeedbackIsError = false;
      if (this.puzzleStep >= puzzle.solutionUci.length) {
        this.completePuzzleSolved(puzzle, '✦ 战术破解！精准制胜');
        return;
      }

      // 多步残局：自动播放对手标准应着（带 token / 局面守卫，避免异步错位与失步死锁）
      this.puzzleFeedbackText = '✦ 妙手！对手被迫应着…';
      this.isPuzzleBusy = true;
      const replyUci = (puzzle.solutionUci[this.puzzleStep] ?? '').trim().toLowerCase();
      const token = ++this.puzzleSearchToken;
      const fenAfterPlayer = this.engine.toFen();
      this.clearPuzzleTimer();
      this.puzzleTimer = setTimeout(() => {
        this.puzzleTimer = -1;
        if (
          token !== this.puzzleSearchToken ||
          this.currentScreen !== 'game' ||
          this.gameMode !== 'puzzle' ||
          this.engine.toFen() !== fenAfterPlayer
        ) {
          return;
        }
        this.isPuzzleBusy = false;
        const scriptedReply = replyUci.length >= 4 ? this.engine.findLegalMoveByUci(replyUci) : undefined;
        if (scriptedReply) {
          this.engine.makeMove(scriptedReply);
          this.puzzleStep++;
          this.moveAnimSeq++;
          this.syncFromEngine();
          if (this.puzzleStep >= puzzle.solutionUci.length) {
            this.completePuzzleSolved(puzzle, '✦ 战术破解！精准制胜');
          } else if (this.engine.isGameOver()) {
            this.puzzleFeedbackIsError = true;
            this.puzzleFeedbackText = '局面终结 · 可点「悔棋」或「重试」';
          } else {
            this.puzzleFeedbackText = '继续找出最佳续着！';
          }
          return;
        }

        // 防御性兜底：若脚本应着异常缺失，则切入自由分支避免与后续 solutionUci 失步死锁
        const fallbackReply = this.engine.pickHeuristicFallbackMove();
        if (fallbackReply) {
          this.puzzleDiverged = true;
          this.engine.makeMove(fallbackReply);
          this.moveAnimSeq++;
          this.syncFromEngine();
          this.puzzleFeedbackText = '继续找出最佳续着！';
        } else {
          this.syncFromEngine();
        }
      }, 520);
      return;
    }

    // 3. 仍在主线且开启「仅最优解」严格模式时：先核验是否为等效最优解（强制多步杀 / Stockfish 等效最优），
    //    确认真正走偏后再撤回重试，彻底解决「按等效最优步骤也下不了」的痛点
    const isStrictMode = appSettingsService.getPuzzleStrictBestMove();
    const hintEnabled = appSettingsService.getPuzzleHintEnabled();
    if (!this.puzzleDiverged && isStrictMode) {
      const token = ++this.puzzleSearchToken;
      const fenAfterPlayer = this.engine.toFen();
      if (this.engine.isGameOver()) {
        this.scheduleStrictPuzzleRollback(token, fenAfterPlayer, hintEnabled, 520);
        return;
      }

      const remainingPlies = Math.max(1, puzzle.solutionUci.length - this.puzzleStep);
      const remainingPlayerMoves = Math.ceil(remainingPlies / 2);
      const isFastForcedMate =
        (remainingPlayerMoves >= 2 && this.engine.isOpponentForcedMatedIn(1)) ||
        (remainingPlayerMoves >= 3 && this.engine.isOpponentForcedMatedIn(2));

      if (isFastForcedMate) {
        this.puzzleDiverged = true;
        this.puzzleFeedbackIsError = false;
        this.isPuzzleBusy = true;
        this.puzzleFeedbackText = '✦ 等效最优绝杀！对手被迫应着…';
        this.continuePuzzleWithStockfishReply(puzzle, token, fenAfterPlayer, undefined, true, expectedBestSan, true);
        return;
      }

      // 调用 Stockfish 快速核验是否为等效最优着法（如强杀变招或与标准答案差距 <= 35cp 且保持 >= +3.0 胜势）
      const isMatePuzzle = puzzle.category === 'mate' || puzzle.themeTag.includes('杀');
      const playerSign = puzzle.playerColor === 'w' ? 1 : -1;
      let fenAfterExpected = '';
      if (fenBeforePlayer.length > 0 && expectedUci.length >= 4) {
        const probe = new ChessEngine();
        probe.loadFen(fenBeforePlayer);
        const expMove = probe.findLegalMoveByUci(expectedUci);
        if (expMove) {
          probe.makeMove(expMove);
          fenAfterExpected = probe.toFen();
        }
      }

      this.isPuzzleBusy = true;
      this.puzzleFeedbackIsError = false;
      this.puzzleFeedbackText = '正在核验是否为等效最优解…';

      stockfishService.evaluatePositionQuick(fenAfterPlayer, 11, 150).then((resPlayed) => {
        if (
          token !== this.puzzleSearchToken ||
          this.currentScreen !== 'game' ||
          this.gameMode !== 'puzzle' ||
          this.engine.toFen() !== fenAfterPlayer
        ) {
          return;
        }
        if (!resPlayed.ok) {
          this.scheduleStrictPuzzleRollback(token, fenAfterPlayer, hintEnabled, 460);
          return;
        }
        const evalPlayed = resPlayed.evalWhiteCp * playerSign;
        // 若引擎确认玩家着法已构成强制杀棋，直接认可为等效最优
        if (evalPlayed >= 9500) {
          this.puzzleDiverged = true;
          this.puzzleFeedbackIsError = false;
          this.puzzleFeedbackText = '✦ 等效最优绝杀！对手被迫应着…';
          this.continuePuzzleWithStockfishReply(puzzle, token, fenAfterPlayer, resPlayed, true, expectedBestSan, true);
          return;
        }
        // 非杀棋战术题：若与标准答案评估几乎持平且保持决定性胜势，认可为等效最优
        if (!isMatePuzzle && evalPlayed >= 300 && fenAfterExpected.length > 0) {
          stockfishService.evaluatePositionQuick(fenAfterExpected, 11, 130).then((resExpected) => {
            if (
              token !== this.puzzleSearchToken ||
              this.currentScreen !== 'game' ||
              this.gameMode !== 'puzzle' ||
              this.engine.toFen() !== fenAfterPlayer
            ) {
              return;
            }
            const evalExpected = resExpected.ok ? resExpected.evalWhiteCp * playerSign : 9999;
            if (resExpected.ok && evalExpected < 9500 && evalPlayed >= evalExpected - 35) {
              this.puzzleDiverged = true;
              this.puzzleFeedbackIsError = false;
              this.puzzleFeedbackText = '✦ 等效最优着！对手应着中…';
              this.continuePuzzleWithStockfishReply(
                puzzle,
                token,
                fenAfterPlayer,
                resPlayed,
                true,
                expectedBestSan,
                true
              );
            } else {
              this.scheduleStrictPuzzleRollback(token, fenAfterPlayer, hintEnabled, 420);
            }
          }).catch(() => {
            if (
              token === this.puzzleSearchToken &&
              this.currentScreen === 'game' &&
              this.gameMode === 'puzzle' &&
              this.engine.toFen() === fenAfterPlayer
            ) {
              this.scheduleStrictPuzzleRollback(token, fenAfterPlayer, hintEnabled, 420);
            }
          });
          return;
        }
        this.scheduleStrictPuzzleRollback(token, fenAfterPlayer, hintEnabled, 440);
      }).catch(() => {
        if (
          token === this.puzzleSearchToken &&
          this.currentScreen === 'game' &&
          this.gameMode === 'puzzle' &&
          this.engine.toFen() === fenAfterPlayer
        ) {
          this.scheduleStrictPuzzleRollback(token, fenAfterPlayer, hintEnabled, 440);
        }
      });
      return;
    }

    // 4. 默认「自由破局」模式（或已进入等效最优分支）：接受任意合法着法，由 Stockfish 实时接招
    if (this.engine.isGameOver()) {
      this.puzzleDiverged = true;
      this.puzzleFeedbackIsError = true;
      this.puzzleFeedbackText = '局面成和未能制胜 · 可点「悔棋」或「重试」';
      return;
    }

    const justDiverged = !this.puzzleDiverged;
    this.puzzleDiverged = true;
    this.puzzleFeedbackIsError = false;
    this.isPuzzleBusy = true;
    this.puzzleFeedbackText = (justDiverged && hintEnabled && expectedBestSan.length > 0)
      ? `自由破局继续（参考最优 ${expectedBestSan}）· 对手思考中…`
      : '自由破局 · 对手思考应着中…';

    const token = ++this.puzzleSearchToken;
    const fenAfterPlayer = this.engine.toFen();
    this.continuePuzzleWithStockfishReply(
      puzzle,
      token,
      fenAfterPlayer,
      undefined,
      justDiverged,
      expectedBestSan,
      false
    );
  }

  private handlePuzzleUndo(): void {
    if (this.gameMode !== 'puzzle' || !this.engine.canUndo()) {
      return;
    }
    this.clearPuzzleTimer();
    this.cancelPendingHint();
    this.puzzleSearchToken++;
    this.isPuzzleBusy = false;
    this.puzzleSolvedCurrent = false;
    this.showResultSheet = false;
    this.selectedSquare = undefined;
    this.legalTargets = [];
    this.hintMove = undefined;
    this.pendingPromotionMoves = [];
    this.moveAnimSeq = 0;

    const puzzle = this.getCurrentPuzzle();
    // 若当前已轮到玩家（对手已应着），回退两半步；否则（对手尚未应着或停在玩家落子后）回退一半步
    if (this.engine.getTurn() === puzzle.playerColor) {
      this.engine.undoMove();
      if (this.engine.canUndo() && this.engine.getTurn() !== puzzle.playerColor) {
        this.engine.undoMove();
      }
    } else {
      this.engine.undoMove();
    }

    this.syncPuzzleProgressWithHistory(puzzle);
    this.puzzleFeedbackIsError = false;
    this.puzzleFeedbackText = this.puzzleDiverged
      ? '已悔棋 · 继续自由破局'
      : (appSettingsService.getPuzzleStrictBestMove()
        ? `${puzzle.themeTag} · 仅最优解`
        : `${puzzle.themeTag} · 自由破局`);
    this.syncFromEngine();
  }

  private requestPuzzleHint(): void {
    if (!appSettingsService.getPuzzleHintEnabled()) {
      this.showStripNotice('已关闭最优解法提示，点右上 ✦ 可随时开启', 2600, false);
      return;
    }
    if (this.puzzleSolvedCurrent || this.isPuzzleBusy || this.pendingPromotionMoves.length > 0) {
      return;
    }
    this.clearStripNotice();
    const puzzle = this.getCurrentPuzzle();
    if (!this.puzzleDiverged) {
      const expected = (puzzle.solutionUci[this.puzzleStep] ?? '').trim().toLowerCase();
      if (expected.length >= 4) {
        const move = this.engine.findLegalMoveByUci(expected);
        if (move) {
          this.hintMove = move;
          this.puzzleFeedbackIsError = false;
          const san = this.previewSanForUci(expected);
          const promoTip = move.promotion ? `（升变为${this.getPromotionPieceLabel(move.promotion)}）` : '';
          this.puzzleFeedbackText = san.length > 0
            ? `✦ 推荐 ${san}${promoTip} · ${puzzle.hintText}`
            : puzzle.hintText;
          this.boardVersion++;
          return;
        }
      }
    }
    // 自由破局偏离剧本后，调用 Stockfish 实时算出当前局面最优解箭头
    this.puzzleFeedbackIsError = false;
    this.puzzleFeedbackText = '正在为你推演当前局面最优解…';
    this.requestHint();
  }

  /**
   * 驱动 Stockfish 落子：内置失败自动重试（最多 2 次）+ 本地启发式合法着法兜底，彻底消除 AI 算棋失败导致的卡死
   */
  private triggerAiMove(minDelayMs: number = 420, retryCount: number = 0): void {
    if (
      this.currentScreen !== 'game' ||
      this.gameMode !== 'ai' ||
      this.isMatchEnded() ||
      this.engine.getTurn() === this.humanColor
    ) {
      this.isAiThinking = false;
      return;
    }

    this.clearAiRetryTimer();
    const token = ++this.aiSearchToken;
    const fen = this.engine.toFen();
    const preset = this.getCurrentPreset();
    const requestStartMs = Date.now();
    this.isAiThinking = true;

    const handleFailureOrRetry = (): void => {
      if (
        token !== this.aiSearchToken ||
        this.currentScreen !== 'game' ||
        this.gameMode !== 'ai' ||
        this.replayPly >= 0 ||
        this.isMatchEnded() ||
        this.engine.toFen() !== fen
      ) {
        if (token === this.aiSearchToken) {
          this.isAiThinking = false;
        }
        return;
      }
      if (retryCount < 2) {
        this.aiRetryTimer = setTimeout(() => {
          this.aiRetryTimer = -1;
          if (
            token === this.aiSearchToken &&
            this.replayPly < 0 &&
            this.engine.toFen() === fen &&
            !this.isMatchEnded()
          ) {
            this.triggerAiMove(180, retryCount + 1);
          }
        }, 160);
        return;
      }
      // 多次重试仍失败时，使用本地战术启发式合法走法无缝兜底，绝不让对局卡死
      this.isAiThinking = false;
      const fallbackMove = this.engine.pickHeuristicFallbackMove();
      if (fallbackMove) {
        const aiColor = fallbackMove.piece.color;
        this.engine.makeMove(fallbackMove);
        this.moveAnimSeq++;
        this.syncFromEngine();
        if (!this.isMatchEnded()) {
          this.applyClockIncrement(aiColor);
        }
        this.persistCurrentGameSession(true);
      }
    };

    stockfishService.findBestMove(fen, preset).then((res) => {
      if (token !== this.aiSearchToken) {
        return;
      }
      const elapsedMs = Date.now() - requestStartMs;
      const waitMs = Math.max(0, minDelayMs - elapsedMs);

      const applyAiResult = () => {
        if (
          token !== this.aiSearchToken ||
          this.currentScreen !== 'game' ||
          this.gameMode !== 'ai' ||
          this.replayPly >= 0 ||
          this.isMatchEnded() ||
          this.engine.toFen() !== fen
        ) {
          if (token === this.aiSearchToken) {
            this.isAiThinking = false;
          }
          return;
        }
        if (!res.ok || res.bestMoveUci.length < 4) {
          handleFailureOrRetry();
          return;
        }
        const legalMove = this.engine.findLegalMoveByUci(res.bestMoveUci);
        if (!legalMove) {
          handleFailureOrRetry();
          return;
        }

        this.isAiThinking = false;
        this.evalLabel = res.evalLabel;
        this.evalWhiteCp = res.evalWhiteCp;
        this.evalWhiteRatio = res.evalWhiteAdvantageRatio;
        this.evalDepth = res.depth;
        this.recordPlyEvalAndCheckCoach(this.moveHistory.length, res.evalWhiteCp, res.evalWhiteAdvantageRatio);

        const aiColor = legalMove.piece.color;
        this.engine.makeMove(legalMove);
        this.moveAnimSeq++;
        this.syncFromEngine();
        if (!this.isMatchEnded()) {
          this.applyClockIncrement(aiColor);
        }
        this.persistCurrentGameSession(true);
      };

      if (waitMs > 0) {
        this.aiRetryTimer = setTimeout(() => {
          this.aiRetryTimer = -1;
          applyAiResult();
        }, waitMs);
      } else {
        applyAiResult();
      }
    }).catch(() => {
      handleFailureOrRetry();
    });
  }

  /**
   * 异步请求 Stockfish 提示：独立 hintSearchToken + 严格校验 FEN/ply/mode，
   * 彻底修复「提示计算期间落子导致按钮永久失效」与「双人模式旧局面箭头画到新局面」
   */
  private requestHint(): void {
    if (this.isAiThinking || this.isHintLoading || this.isMatchEnded() || this.replayPly >= 0) {
      return;
    }
    const token = ++this.hintSearchToken;
    const requestFen = this.engine.toFen();
    const requestPly = this.moveHistory.length;
    const requestMode = this.gameMode;
    this.isHintLoading = true;

    stockfishService.findHintMove(requestFen).then((res) => {
      if (token === this.hintSearchToken) {
        this.isHintLoading = false;
      } else {
        return;
      }
      if (
        this.currentScreen !== 'game' ||
        this.replayPly >= 0 ||
        this.isMatchEnded() ||
        this.gameMode !== requestMode ||
        this.moveHistory.length !== requestPly ||
        this.engine.toFen() !== requestFen
      ) {
        return;
      }
      if (res.ok && res.bestMoveUci.length >= 4) {
        this.evalLabel = res.evalLabel;
        this.evalWhiteCp = res.evalWhiteCp;
        this.evalWhiteRatio = res.evalWhiteAdvantageRatio;
        this.evalDepth = res.depth;
        const move = this.engine.findLegalMoveByUci(res.bestMoveUci);
        if (move) {
          this.hintMove = move;
          if (this.gameMode === 'puzzle') {
            this.puzzleFeedbackIsError = false;
            this.puzzleFeedbackText = '✦ 已在棋盘标出当前局面最优解箭头';
          }
          this.boardVersion++;
        }
      } else {
        this.showStripNotice('暂时未能算出提示，请重试', 2200, false);
      }
    }).catch(() => {
      if (token === this.hintSearchToken) {
        this.isHintLoading = false;
      }
    });
  }

  private rollbackEvalRecordsToPly(targetPly: number): void {
    const trimmed = this.plyEvalRecords.filter((rec: PlyEvalRecord) => rec.ply <= targetPly);
    this.plyEvalRecords = trimmed.length > 0 ? trimmed : [{ ply: 0, whiteCp: 0, whiteRatio: 0.5 }];
    const latest = this.plyEvalRecords[this.plyEvalRecords.length - 1];
    this.evalWhiteCp = latest.whiteCp;
    this.evalWhiteRatio = latest.whiteRatio;
    if (targetPly === 0 || this.plyEvalRecords.length <= 1) {
      this.evalLabel = '0.0';
      this.evalDepth = 0;
    } else if (Math.abs(latest.whiteCp) >= 9500) {
      this.evalLabel = latest.whiteCp > 0 ? '+M' : '-M';
    } else {
      const pawns = latest.whiteCp / 100.0;
      this.evalLabel = `${pawns > 0.05 ? '+' : ''}${pawns.toFixed(1)}`;
    }
    const humanSign = this.humanColor === 'w' ? 1 : -1;
    this.lastHumanEvalCp = latest.whiteCp * humanSign;
    this.recomputeTurningPointFromRecords();
    if (this.lastAiDrawOfferPly > targetPly) {
      this.lastAiDrawOfferPly = -10;
    }
  }

  private handleUndo(): void {
    if (!this.engine.canUndo() || this.isMatchEnded() || this.replayPly >= 0) {
      return;
    }
    this.cancelAllEngineTasks();
    this.selectedSquare = undefined;
    this.legalTargets = [];
    this.hintMove = undefined;
    this.dismissCoachBanner();
    this.pendingPromotionMoves = [];
    this.showResultSheet = false;
    this.showMatchActionsSheet = false;
    this.showDrawOfferDialog = false;
    this.analysisReport = undefined;
    this.moveAnimSeq = 0;

    if (this.gameMode === 'ai') {
      this.engine.undoMove();
      if (this.engine.canUndo() && this.engine.getTurn() !== this.humanColor) {
        this.engine.undoMove();
      }
      this.syncFromEngine();
      this.rollbackEvalRecordsToPly(this.moveHistory.length);
      this.persistCurrentGameSession(true);
      if (this.engine.getTurn() !== this.humanColor && !this.engine.isGameOver()) {
        this.triggerAiMove(320, 0);
      }
    } else {
      this.engine.undoMove();
      this.syncFromEngine();
      this.rollbackEvalRecordsToPly(this.moveHistory.length);
      this.persistCurrentGameSession(true);
    }
  }

  // ===================== 认输与提和 =====================

  private handleResign(): void {
    if (this.gameMode === 'puzzle' || this.isMatchEnded()) {
      return;
    }
    this.cancelAllEngineTasks();
    this.stopClock();
    this.clearInteractiveMatchOverlays();
    if (this.isRemoteMode()) {
      this.resignLoser = this.lanLocalColor;
      if (!this.lanDisconnected) {
        if (this.gameMode === 'online') {
          onlineChessService.sendResign(this.lanLocalColor);
        } else {
          lanChessService.sendResign(this.lanLocalColor);
        }
      }
      feedbackService.tap();
      this.boardVersion++;
      this.showResultSheet = true;
      return;
    }
    this.resignLoser = this.gameMode === 'ai' ? this.humanColor : this.currentTurn;
    gameSessionService.clearSession();
    this.recordAiOutcomeIfNeeded();
    feedbackService.tap();
    this.boardVersion++;
    this.showResultSheet = true;
  }

  private handleOfferDraw(): void {
    if (this.gameMode === 'puzzle' || this.isMatchEnded() || this.isEvaluatingDrawOffer) {
      return;
    }
    this.showMatchActionsSheet = false;
    this.showSettingsSheet = false;

    if (this.gameMode === 'local') {
      this.drawOfferFromColor = this.currentTurn;
      this.showDrawOfferDialog = true;
      return;
    }

    if (this.isRemoteMode()) {
      if (this.lanDisconnected) {
        this.showStripNotice('对手已断开连接，无法发起提和', 2400, false);
        return;
      }
      if (this.lanDrawOfferSent) {
        this.showStripNotice('已向对手发出提和，请等待回应', 2400, false);
        return;
      }
      this.lanDrawOfferSent = true;
      if (this.gameMode === 'online') {
        onlineChessService.sendDrawOffer(this.lanLocalColor);
      } else {
        lanChessService.sendDrawOffer(this.lanLocalColor);
      }
      this.showStripNotice(`已向 ${this.lanOpponentName} 提议和棋，等待确认…`, 3200, true);
      return;
    }

    if (this.isAiThinking) {
      this.showStripNotice('请等待 Stockfish 落子后再提和', 2400, false);
      return;
    }

    // 人机模式：根据当前局面优势与 AI 难度评估是否接受提和
    if (this.moveHistory.length < 6) {
      this.showStripNotice('开局尚早（需满 3 回合），Stockfish 希望继续较量', 2800, false);
      return;
    }
    if (this.moveHistory.length - this.lastAiDrawOfferPly < 2) {
      this.showStripNotice('刚提议过和棋，请再走几步后再试', 2400, false);
      return;
    }
    this.lastAiDrawOfferPly = this.moveHistory.length;

    const decideWithWhiteCp = (whiteCp: number): void => {
      if (this.currentScreen !== 'game' || this.isMatchEnded() || this.gameMode !== 'ai') {
        return;
      }
      const aiSign = this.humanColor === 'w' ? -1 : 1;
      const aiAdvantageCp = whiteCp * aiSign;
      const diff = this.selectedDifficultyIdx;
      const accept =
        (diff <= 1 && aiAdvantageCp < 120) ||
        (diff === 2 && (aiAdvantageCp < -40 || (this.moveHistory.length >= 10 && aiAdvantageCp < 75))) ||
        (diff >= 3 && (aiAdvantageCp < -60 || (this.moveHistory.length >= 16 && aiAdvantageCp < 35)));

      if (accept) {
        this.cancelAllEngineTasks();
        this.stopClock();
        this.clearInteractiveMatchOverlays();
        this.agreedDraw = true;
        gameSessionService.clearSession();
        this.recordAiOutcomeIfNeeded();
        this.showStripNotice('Stockfish 接受了你的提和，双方握手言和', 2600, true);
        this.boardVersion++;
        this.showResultSheet = true;
      } else {
        this.showStripNotice('Stockfish 婉拒提和：当前局面仍具争胜机会', 3000, false);
      }
    };

    if (this.evalDepth > 0) {
      decideWithWhiteCp(this.evalWhiteCp);
      return;
    }

    // 若尚未有过引擎评分，快速推演一次再作决定（附独立取消令牌）
    const token = ++this.drawOfferToken;
    this.isEvaluatingDrawOffer = true;
    const fen = this.engine.toFen();
    stockfishService.evaluatePositionQuick(fen, 8, 220).then((res) => {
      if (token !== this.drawOfferToken) {
        return;
      }
      this.isEvaluatingDrawOffer = false;
      if (this.currentScreen === 'game' && this.gameMode === 'ai' && !this.isMatchEnded() && this.engine.toFen() === fen) {
        if (res.ok) {
          decideWithWhiteCp(res.evalWhiteCp);
        } else {
          this.showStripNotice('局面评估暂未完成，请稍后再提和', 2400, false);
        }
      }
    }).catch(() => {
      if (token === this.drawOfferToken) {
        this.isEvaluatingDrawOffer = false;
        this.showStripNotice('局面评估暂未完成，请稍后再提和', 2400, false);
      }
    });
  }

  private acceptLocalDrawOffer(): void {
    this.cancelAllEngineTasks();
    this.stopClock();
    this.clearInteractiveMatchOverlays();
    this.agreedDraw = true;
    if (this.isRemoteMode()) {
      this.lanDrawOfferSent = false;
      if (!this.lanDisconnected) {
        if (this.gameMode === 'online') {
          onlineChessService.sendDrawReply(true);
        } else {
          lanChessService.sendDrawReply(true);
        }
      }
    } else {
      gameSessionService.clearSession();
    }
    feedbackService.tap();
    this.boardVersion++;
    this.showResultSheet = true;
  }

  private declineDrawOffer(): void {
    this.showDrawOfferDialog = false;
    if (this.isRemoteMode()) {
      if (!this.lanDisconnected) {
        if (this.gameMode === 'online') {
          onlineChessService.sendDrawReply(false);
        } else {
          lanChessService.sendDrawReply(false);
        }
      }
      this.showStripNotice('已婉拒对手提和，对局继续', 2400, false);
    } else {
      this.showStripNotice('对方婉拒提和，对局继续', 2400, false);
    }
  }

  // ===================== PGN 棋谱导出与分享 =====================

  private computePgnResultToken(): string {
    if (this.agreedDraw) {
      return '1/2-1/2';
    }
    if (this.resignLoser !== undefined) {
      return this.resignLoser === 'w' ? '0-1' : '1-0';
    }
    if (this.timeoutLoser !== undefined) {
      return this.timeoutLoser === 'w' ? '0-1' : '1-0';
    }
    if (this.gameStatus === 'checkmate') {
      return this.currentTurn === 'w' ? '0-1' : '1-0';
    }
    if (
      this.gameStatus === 'stalemate' ||
      this.gameStatus === 'draw_fifty' ||
      this.gameStatus === 'draw_insufficient' ||
      this.gameStatus === 'draw_repetition'
    ) {
      return '1/2-1/2';
    }
    return '*';
  }

  private openPgnExportSheet(): void {
    const tc = this.getTimeControl();
    const tcStr = tc.initialSeconds > 0 ? `${tc.initialSeconds}+${tc.incrementSeconds}` : '-';
    const isAi = this.gameMode === 'ai';
    const isRemote = this.isRemoteMode();
    const whiteName = isAi
      ? (this.humanColor === 'w' ? 'Player' : `Stockfish 11 (${this.getCurrentPreset().label})`)
      : (isRemote
        ? (this.lanLocalColor === 'w' ? this.lanLocalName : this.lanOpponentName)
        : 'White (Player 1)');
    const blackName = isAi
      ? (this.humanColor === 'b' ? 'Player' : `Stockfish 11 (${this.getCurrentPreset().label})`)
      : (isRemote
        ? (this.lanLocalColor === 'b' ? this.lanLocalName : this.lanOpponentName)
        : 'Black (Player 2)');
    const termination = this.resignLoser !== undefined
      ? 'Resignation'
      : (this.agreedDraw
        ? 'Draw by agreement'
        : (this.timeoutLoser !== undefined ? 'Time forfeit' : undefined));

    this.pgnPreviewText = buildPgnString(this.moveHistory, {
      event: isAi
        ? 'Atelier Chess 人机对弈'
        : (this.gameMode === 'online'
          ? `Atelier Chess 在线联机 #${this.lanRoomId}`
          : (this.gameMode === 'lan' ? `Atelier Chess 局域网联机 #${this.lanRoomId}` : 'Atelier Chess 同机双人')),
      whiteName: whiteName,
      blackName: blackName,
      result: this.computePgnResultToken(),
      timeControl: tcStr,
      eco: this.currentOpening ? this.currentOpening.eco : undefined,
      openingName: this.currentOpening ? this.currentOpening.zhName : undefined,
      initialFen: this.engine.getInitialFen(),
      termination: termination
    });
    this.pgnFeedbackText = '';
    this.showMatchActionsSheet = false;
    this.showSettingsSheet = false;
    this.showResultSheet = false;
    this.showPgnSheet = true;
  }

  private handleCopyPgn(): void {
    copyPgnToClipboard(this.pgnPreviewText).then((ok: boolean) => {
      this.pgnFeedbackText = ok ? '✓ PGN 棋谱已复制到系统剪贴板' : '复制失败，请稍后重试';
    });
  }

  private handleSavePgnFile(): void {
    try {
      const hostCtx = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
      if (!hostCtx) {
        this.pgnFeedbackText = '当前环境不支持导出文件，已建议复制剪贴板';
        return;
      }
      savePgnToFile(hostCtx, this.pgnPreviewText).then((outcome: PgnSaveOutcome) => {
        if (outcome === 'saved') {
          this.pgnFeedbackText = '✓ 已保存为 .pgn 棋谱文件';
        } else if (outcome === 'cancelled') {
          this.pgnFeedbackText = '已取消保存';
        } else {
          this.pgnFeedbackText = '导出文件失败，可直接复制 PGN';
        }
      });
    } catch (_err) {
      this.pgnFeedbackText = '导出文件失败，可直接复制 PGN';
    }
  }

  private handleSharePgn(): void {
    try {
      const hostCtx = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
      if (!hostCtx) {
        this.handleCopyPgn();
        return;
      }
      sharePgnText(hostCtx, this.pgnPreviewText, 'Atelier Chess 棋谱 (PGN)').then((outcome: string) => {
        if (outcome === 'shared') {
          this.pgnFeedbackText = '✓ 已调起鸿蒙系统分享';
        } else if (outcome === 'copied') {
          this.pgnFeedbackText = '✓ 已自动复制 PGN 棋谱至剪贴板';
        } else {
          this.pgnFeedbackText = '分享失败，请尝试复制 PGN';
        }
      });
    } catch (_err) {
      this.handleCopyPgn();
    }
  }

  // ===================== 赛后全盘分析（逐手好棋/失误标注 + 准确率） =====================

  private startFullGameAnalysis(): void {
    if (this.moveHistory.length === 0 || this.isAnalyzingGame) {
      return;
    }
    if (this.analysisReport !== undefined) {
      this.showResultSheet = false;
      this.showAnalysisSummarySheet = true;
      return;
    }

    this.cancelAllEngineTasks();
    const runToken = ++this.analysisRunToken;
    this.isAnalyzingGame = true;
    this.analysisDonePlies = 0;
    this.analysisTotalPlies = this.moveHistory.length + 1;
    const initFen = this.engine.getInitialFen();
    const historySnapshot = this.moveHistory.slice();

    runFullGameAnalysis(
      initFen,
      historySnapshot,
      (): boolean => runToken !== this.analysisRunToken,
      (prog: AnalysisProgress) => {
        if (runToken === this.analysisRunToken) {
          this.analysisDonePlies = prog.completedPlies;
          this.analysisTotalPlies = prog.totalPlies;
        }
      }
    ).then((report: FullGameAnalysisReport | undefined) => {
      if (runToken !== this.analysisRunToken) {
        return;
      }
      this.isAnalyzingGame = false;
      if (!report) {
        return;
      }
      this.analysisReport = report;
      // 同步更新高精度逐手胜势曲线与最大转折手
      const nextCurve: PlyEvalRecord[] = [{ ply: 0, whiteCp: 0, whiteRatio: 0.5 }];
      for (const m of report.moves) {
        nextCurve.push({ ply: m.ply, whiteCp: m.evalAfterWhiteCp, whiteRatio: m.whiteRatioAfter });
      }
      this.plyEvalRecords = nextCurve;
      if (report.turningPointPly > 0) {
        this.turningPointPly = report.turningPointPly;
        this.turningPointSwingLabel = report.turningPointSwingLabel;
      }
      this.showResultSheet = false;
      this.showAnalysisSummarySheet = true;
      this.scheduleSparklineRedraw();
    }).catch(() => {
      if (runToken === this.analysisRunToken) {
        this.isAnalyzingGame = false;
      }
    });
  }

  private getAnalysisColorForQuality(q: MoveQuality): string {
    const isDark = this.t().isDark;
    if (q === 'brilliant') {
      return isDark ? '#F5CE6B' : '#B8841E';
    }
    if (q === 'best') {
      return isDark ? '#6EE2B2' : '#1E7A5D';
    }
    if (q === 'good') {
      return this.t().inkMuted;
    }
    if (q === 'inaccuracy') {
      return isDark ? '#F0B85A' : '#C9851E';
    }
    if (q === 'mistake') {
      return isDark ? '#FF9466' : '#D95D2B';
    }
    return this.t().checkStamp;
  }

  private getAnalyzedMoveAtIdx(idx: number): AnalyzedMoveItem | undefined {
    if (!this.analysisReport || idx < 0 || idx >= this.analysisReport.moves.length) {
      return undefined;
    }
    return this.analysisReport.moves[idx];
  }

  private getReplayCritiqueText(): string {
    if (this.replayPly <= 0 || !this.analysisReport) {
      return `复盘浏览 · 第 ${this.replayPly} / ${this.moveHistory.length} 手`;
    }
    const item = this.getAnalyzedMoveAtIdx(this.replayPly - 1);
    if (!item) {
      return `复盘浏览 · 第 ${this.replayPly} / ${this.moveHistory.length} 手`;
    }
    const lossTxt = item.cpLoss >= 20 ? ` (-${(item.cpLoss / 100.0).toFixed(1)})` : '';
    if (
      item.bestSan.length > 0 &&
      item.bestSan !== item.san &&
      (item.quality === 'inaccuracy' || item.quality === 'mistake' || item.quality === 'blunder')
    ) {
      return `${item.san}${item.badge} ${item.label}${lossTxt} · 推荐 ${item.bestSan}`;
    }
    return `${item.san}${item.badge} ${item.label}${lossTxt}`;
  }

  private handleDockAction(actionId: string): void {
    if (this.replayPly >= 0) {
      if (actionId === 'replay_start') {
        this.enterReplayAt(0);
      } else if (actionId === 'replay_prev') {
        this.enterReplayAt(this.replayPly - 1);
      } else if (actionId === 'replay_next') {
        this.enterReplayAt(this.replayPly + 1);
      } else if (actionId === 'replay_analysis') {
        if (this.analysisReport) {
          this.showAnalysisSummarySheet = true;
        } else {
          this.startFullGameAnalysis();
        }
      } else if (actionId === 'replay_exit') {
        this.exitReplay();
      }
      return;
    }

    if (actionId === 'undo') {
      this.handleUndo();
    } else if (actionId === 'puzzle_undo') {
      this.handlePuzzleUndo();
    } else if (actionId === 'hint') {
      this.requestHint();
    } else if (actionId === 'match_actions') {
      this.showMatchActionsSheet = true;
    } else if (actionId === 'puzzle_hint') {
      this.requestPuzzleHint();
    } else if (actionId === 'puzzles') {
      this.settlePendingPuzzleTransition();
      this.showPuzzleBrowser = true;
    } else if (actionId === 'next_puzzle') {
      this.startPuzzle(this.currentPuzzleIdx + 1);
    } else if (actionId === 'tabletop') {
      const nextOrient: TabletopOrientation = this.tabletopOrientation === 'face_to_face' ? 'classic' : 'face_to_face';
      appSettingsService.setTabletopOrientation(nextOrient);
      this.boardVersion++;
    } else if (actionId === 'flip_board') {
      this.boardFlipped = !this.boardFlipped;
      this.boardVersion++;
      feedbackService.tap();
    } else if (actionId === 'lan_leave') {
      this.returnHome();
    } else if (actionId === 'reset') {
      if (this.isRemoteMode()) {
        this.handleLanRequestRematch();
      } else {
        this.startMatch(this.gameMode);
      }
    } else if (actionId === 'settings') {
      this.showSettingsSheet = true;
    }
  }

  private getDockActions(): GlassDockAction[] {
    if (this.replayPly >= 0) {
      return [
        { id: 'replay_start', symbol: '⏮', label: '开局', disabled: this.replayPly <= 0 },
        { id: 'replay_prev', symbol: '◀', label: '上步', disabled: this.replayPly <= 0 },
        { id: 'replay_next', symbol: '▶', label: '下步', disabled: this.replayPly >= this.moveHistory.length },
        {
          id: 'replay_analysis',
          symbol: this.isAnalyzingGame ? '◌' : '✦',
          label: this.analysisReport ? '报告' : '分析',
          active: this.analysisReport !== undefined,
          disabled: this.isAnalyzingGame
        },
        { id: 'replay_exit', symbol: '✕', label: '退出', active: true }
      ];
    }
    if (this.gameMode === 'puzzle') {
      const canPuzzleUndo = this.moveHistory.length > 0 && !this.puzzleSolvedCurrent;
      const items: GlassDockAction[] = [
        { id: 'puzzles', symbol: '▤', label: '选题' },
        { id: 'puzzle_undo', symbol: '↶', label: '悔棋', disabled: !canPuzzleUndo }
      ];
      if (this.puzzleHintEnabled) {
        items.push({
          id: 'puzzle_hint',
          symbol: this.isHintLoading ? '◌' : '✦',
          label: this.isHintLoading ? '推演' : '提示',
          active: this.hintMove !== undefined,
          disabled: this.puzzleSolvedCurrent || this.isPuzzleBusy || this.isHintLoading
        });
      }
      items.push({ id: 'reset', symbol: '↻', label: '重试' });
      items.push({ id: 'next_puzzle', symbol: '▸', label: '下一题', active: this.puzzleSolvedCurrent });
      return items;
    }
    const canUndo = this.moveHistory.length > 0 && !this.isHintLoading && !this.isMatchEnded();
    if (this.gameMode === 'ai') {
      return [
        { id: 'undo', symbol: '↶', label: '悔棋', disabled: !canUndo },
        {
          id: 'hint',
          symbol: this.isHintLoading ? '◌' : '✦',
          label: this.isHintLoading ? '推演' : '提示',
          active: this.hintMove !== undefined,
          disabled: this.isAiThinking || this.isHintLoading || this.isMatchEnded()
        },
        {
          id: 'match_actions',
          symbol: '⚑',
          label: '和/认输',
          active: this.showMatchActionsSheet
        },
        { id: 'reset', symbol: '↻', label: '重开' },
        { id: 'settings', symbol: '⋯', label: '设定', active: this.showSettingsSheet }
      ];
    }
    if (this.isRemoteMode()) {
      const remoteActions: GlassDockAction[] = [
        { id: 'flip_board', symbol: '⇅', label: '翻转' },
        {
          id: 'match_actions',
          symbol: '⚑',
          label: '和/认输',
          active: this.showMatchActionsSheet
        }
      ];
      if (this.isMatchEnded()) {
        remoteActions.push({
          id: 'reset',
          symbol: this.lanRematchSent ? '◌' : '↻',
          label: this.lanDisconnected ? '大厅' : '再战',
          active: true,
          disabled: this.lanRematchSent
        });
      }
      remoteActions.push({ id: 'lan_leave', symbol: '✕', label: '离开' });
      remoteActions.push({ id: 'settings', symbol: '⋯', label: '设定', active: this.showSettingsSheet });
      return remoteActions;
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
      {
        id: 'match_actions',
        symbol: '⚑',
        label: '和/认输',
        active: this.showMatchActionsSheet
      },
      { id: 'reset', symbol: '↻', label: '重开' },
      { id: 'settings', symbol: '⋯', label: '设定', active: this.showSettingsSheet }
    ];
  }

  private getStatusSubtitle(): string {
    if (this.replayPly >= 0) {
      return this.getReplayCritiqueText();
    }
    if (this.gameMode === 'puzzle') {
      return this.puzzleSolvedCurrent
        ? (this.gameStatus === 'checkmate' ? '绝杀通关' : '战术破解')
        : this.getCurrentPuzzle().title;
    }
    if (this.agreedDraw) {
      return '双方协议和棋';
    }
    if (this.resignLoser !== undefined) {
      return this.resignLoser === 'w' ? '白方认输 · 黑方胜' : '黑方认输 · 白方胜';
    }
    if (this.timeoutLoser !== undefined) {
      return this.timeoutLoser === 'w' ? '白方超时 · 黑方胜' : '黑方超时 · 白方胜';
    }
    if (this.isAiThinking) {
      return 'Stockfish 推演中…';
    }
    if (this.isRemoteMode() && this.lanDisconnected) {
      return this.lanDisconnectReason.length > 0 ? this.lanDisconnectReason : '对手已断开连接';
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
        if (this.isRemoteMode()) {
          return this.currentTurn === this.lanLocalColor ? '你被将军 · 请应将' : `${this.lanOpponentName} 被将军`;
        }
        return this.currentTurn === 'w' ? '白方被将军' : '黑方被将军';
      default:
        if (this.isRemoteMode()) {
          if (this.currentTurn === this.lanLocalColor) {
            return this.currentOpening
              ? `轮到你 · ${this.currentOpening.zhName}`
              : '轮到你行棋';
          }
          return `等待 ${this.lanOpponentName} 落子…`;
        }
        if (this.currentOpening) {
          return `${this.currentOpening.eco} · ${this.currentOpening.zhName}`;
        }
        return this.currentTurn === 'w' ? '白方行棋' : '黑方行棋';
    }
  }

  private getGameOverHeadline(): string {
    if (this.gameMode === 'puzzle' && this.puzzleSolvedCurrent) {
      return this.gameStatus === 'checkmate' ? '绝杀通关' : '战术破解';
    }
    if (this.agreedDraw) {
      return '协议和棋';
    }
    if (this.resignLoser !== undefined) {
      return this.resignLoser === 'w' ? '黑方胜出' : '白方胜出';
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
      return this.isDailyPuzzleRun
        ? `DAILY ${formatDateDisplay(getTodayDateKey())} · ${p.title}`
        : `PUZZLE ${p.indexLabel} · ${p.title}`;
    }
    if (this.agreedDraw) {
      return 'DRAW BY AGREEMENT · 握手言和';
    }
    if (this.resignLoser !== undefined) {
      return 'RESIGNATION · 投子认输';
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
    if (this.isRemoteMode()) {
      if (sideColor === this.lanLocalColor) {
        return `${this.lanLocalName} (你)`;
      }
      return this.lanOpponentName;
    }
    return sideColor === 'w' ? '白方 · Player 1' : '黑方 · Player 2';
  }

  private isOverlayPageOpen(): boolean {
    return this.showPuzzleBrowser || this.showSettingsPage || this.showLanLobby || this.showOnlineLobby;
  }

  private getBackdropVariant(): string {
    return this.isOverlayPageOpen() ? 'game' : this.currentScreen;
  }

  build() {
    Stack() {
      // 开屏手写阶段完全不挂载主舞台与模糊玻璃节点，确保冷启动首帧 100% 纯白且绝无任何主页面透视闪现
      if (this.isMainStageMounted) {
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
      }

      if (this.pendingPromotionMoves.length > 0) {
        this.PromotionGlassOverlay()
      }

      if (this.showMatchActionsSheet) {
        this.MatchActionsGlassOverlay()
      }

      if (this.showDrawOfferDialog) {
        this.DrawOfferGlassOverlay()
      }

      if (this.showLanRematchDialog) {
        this.LanRematchGlassOverlay()
      }

      if (this.showPgnSheet) {
        this.PgnExportGlassOverlay()
      }

      if (this.showAnalysisSummarySheet) {
        this.AnalysisSummaryGlassOverlay()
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

      if (this.showOnlineLobby) {
        OnlineLobbyOverlay({
          themeMode: this.themeMode,
          topSafeVp: this.getTopSafeVp(),
          bottomSafeVp: this.getBottomSafeVp(),
          accountSignedIn: this.accountSignedIn,
          accountProvider: this.accountProvider,
          accountShortTag: this.accountShortTag,
          isSigningIn: this.onlineIsSigningIn,
          nickname: this.playerNickname,
          initialTimeControlIdx: this.selectedTimeControlIdx,
          serverUrl: this.onlineServerUrl,
          serverStatusText: this.onlineServerStatusText,
          serverStatusOk: this.onlineServerStatusOk,
          isCheckingServer: this.onlineIsCheckingServer,
          isConnecting: this.onlineIsConnecting,
          isWaitingFriend: this.onlineIsWaitingFriend,
          createdRoomCode: this.onlineCreatedRoomCode,
          createdRoomColor: this.onlineCreatedRoomColor,
          createdRoomTimeIdx: this.onlineCreatedRoomTimeIdx,
          isMatching: this.onlineIsMatching,
          matchingCount: this.onlineMatchingCount,
          connectingHint: this.onlineConnectingHint,
          errorMessage: this.onlineErrorText,
          onClose: () => {
            this.closeOnlineLobby();
          },
          onHuaweiSignIn: () => {
            this.handleHuaweiSignIn();
          },
          onGuestSignIn: () => {
            this.handleGuestSignIn();
          },
          onSignOut: () => {
            this.handleAccountSignOut();
          },
          onNicknameChange: (name: string) => {
            appSettingsService.setPlayerNickname(name);
          },
          onSaveServerUrl: (url: string) => {
            this.handleSaveOnlineServerSilent(url);
          },
          onSaveAndTestServer: (url: string) => {
            this.handleSaveAndTestOnlineServer(url);
          },
          onClearError: () => {
            this.onlineErrorText = '';
          },
          onCreateFriendRoom: (hostColor: PieceColor, timeControlIdx: number) => {
            this.handleCreateFriendRoom(hostColor, timeControlIdx);
          },
          onJoinFriendRoom: (roomCode: string) => {
            this.handleJoinFriendRoom(roomCode);
          },
          onStartQuickMatch: (timeControlIdx: number) => {
            this.handleStartQuickMatch(timeControlIdx);
          },
          onCancelPending: () => {
            this.cancelOnlinePending();
          }
        })
      }

      if (this.showLanLobby) {
        LanLobbyOverlay({
          themeMode: this.themeMode,
          topSafeVp: this.getTopSafeVp(),
          bottomSafeVp: this.getBottomSafeVp(),
          nickname: this.playerNickname,
          localIp: this.lanLocalIp,
          isHosting: this.lanIsHosting,
          isConnecting: this.lanIsConnecting,
          isScanning: this.lanIsScanning,
          hostStatus: this.lanHostStatus,
          discoveredRooms: this.lanDiscoveredRooms,
          errorMessage: this.lanErrorText,
          initialTimeControlIdx: this.selectedTimeControlIdx,
          onClose: () => {
            this.closeLanLobby();
          },
          onNicknameChange: (name: string) => {
            appSettingsService.setPlayerNickname(name);
          },
          onStartHosting: (hostColor: PieceColor, timeControlIdx: number) => {
            this.startLanHosting(hostColor, timeControlIdx);
          },
          onStopHosting: () => {
            this.stopLanHosting();
          },
          onRefreshScan: () => {
            this.refreshLanScan();
          },
          onJoinAddress: (host: string, port: number) => {
            this.joinLanHost(host, port);
          }
        })
      }

      if (this.showLaunchSplash) {
        LaunchSplashOverlay({
          themeMode: this.themeMode,
          bottomSafeVp: this.getBottomSafeVp(),
          onPrepareStage: () => {
            this.isMainStageMounted = true;
          },
          onRevealStart: () => {
            this.isMainStageMounted = true;
            this.isSplashRevealing = true;
            this.syncStatusBarColor();
            this.seaReactionSeq++;
          },
          onFinished: () => {
            this.isMainStageMounted = true;
            this.showLaunchSplash = false;
            this.isSplashRevealing = false;
            this.lastClockTickMs = Date.now();
            this.syncStatusBarColor();
          }
        })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.isMainStageMounted ? this.t().canvasBg : '#FFFFFF')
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
      // 顶部栏：左侧每日一题高透玻璃胶囊 + 右侧深浅双主题胶囊 + 设置按钮
      Row() {
        // 左侧：每日一题快捷入口（0vp 额外纵向占用，绝不遮挡中央海洋双棋子）
        Stack({ alignContent: Alignment.Center }) {
          Row({ space: 6 }) {
            Text(this.isTodayDailySolved() ? '✓' : '✦')
              .fontSize(12.5)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.isTodayDailySolved() ? this.t().accent : (this.t().isDark ? '#F3CF74' : '#B8892E'))
            Text(this.isTodayDailySolved() ? '今日已破' : '每日一题')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.t().inkPrimary)
              .letterSpacing(0.6)
          }
          .height(36)
          .padding({ left: 12, right: 13 })
          .justifyContent(FlexAlign.Center)
          .borderRadius(AtelierMetrics.PILL_RADIUS)
          .backgroundEffect({
            radius: glassBlurRadius(false, this.t().isDark),
            saturation: glassSaturation(this.t()),
            brightness: glassBrightness(this.t()),
            color: this.dailyBtnPressed ? this.t().glassClearPressed : this.t().glassClearFill
          })
          .shadow({ radius: 18, color: this.t().glassShadow, offsetX: 0, offsetY: 6 })

          GlassOpticalRim({
            themeMode: this.themeMode,
            cornerRadius: AtelierMetrics.PILL_RADIUS,
            specularWidth: '62%',
            causticWidth: '42%'
          })
        }
        .width(96)
        .height(36)
        .scale({ x: this.dailyBtnPressed ? 0.92 : 1.0, y: this.dailyBtnPressed ? 0.92 : 1.0 })
        .animation({
          duration: this.dailyBtnPressed ? 90 : 360,
          curve: this.dailyBtnPressed ? Curve.EaseOut : curves.springMotion(0.36, 0.74)
        })
        .onTouch((event: TouchEvent) => {
          if (event.type === TouchType.Down) {
            this.dailyBtnPressed = true;
            feedbackService.tap();
          } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
            this.dailyBtnPressed = false;
          }
        })
        .onClick(() => {
          this.startDailyPuzzle();
        })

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
                  appSettingsService.setHumanColor(idx === 0 ? 'w' : 'b');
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
                appSettingsService.setDifficultyIdx(idx);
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
                    appSettingsService.setTimeControlIdx(idx);
                  }
                })
              }
              .layoutWeight(1)
            }
            .width('100%')
          }
          .width('100%')
        }

        // 若存在未完对局，显示轻盈悬浮「继续上一局」高透光学玻璃条（无未完局时不占任何高度）
        if (this.hasSavedGame && this.savedGameSummary.length > 0) {
          Stack({ alignContent: Alignment.Center }) {
            Row({ space: 6 }) {
              Row({ space: 10 }) {
                Text('▸')
                  .fontSize(13)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.t().isDark ? '#F3CF74' : this.t().accentDeep)

                Column({ space: 1 }) {
                  Text('继续上一局')
                    .fontSize(13.5)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.t().inkPrimary)
                  Text(this.savedGameSummary)
                    .fontSize(10.5)
                    .fontColor(this.t().inkMuted)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                Text('续战 →')
                  .fontSize(12)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.t().isDark ? this.t().accent : this.t().accentDeep)
              }
              .layoutWeight(1)
              .height('100%')
              .alignItems(VerticalAlign.Center)
              .onTouch((event: TouchEvent) => {
                if (event.type === TouchType.Down) {
                  this.resumeBtnPressed = true;
                  feedbackService.tap();
                } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
                  this.resumeBtnPressed = false;
                }
              })
              .onClick(() => {
                this.resumeSavedGame(false);
              })

              Row() {
                Text('✕')
                  .fontSize(12)
                  .fontColor(this.t().inkMuted)
              }
              .width(36)
              .height(36)
              .justifyContent(FlexAlign.Center)
              .borderRadius(AtelierMetrics.PILL_RADIUS)
              .onClick(() => {
                feedbackService.tap();
                gameSessionService.clearSession();
              })
            }
            .width('100%')
            .height(46)
            .padding({ left: 18, right: 6 })
            .borderRadius(AtelierMetrics.PILL_RADIUS)
            .backgroundEffect({
              radius: glassBlurRadius(false, this.t().isDark),
              saturation: glassSaturation(this.t()),
              brightness: glassBrightness(this.t()),
              color: this.resumeBtnPressed ? this.t().glassClearPressed : this.t().accentSoftFill
            })
            .shadow({ radius: 22, color: this.t().glassShadow, offsetX: 0, offsetY: 8 })

            GlassOpticalRim({
              themeMode: this.themeMode,
              cornerRadius: AtelierMetrics.PILL_RADIUS,
              specularWidth: '66%',
              causticWidth: '48%'
            })
              .hitTestBehavior(HitTestMode.None)
          }
          .width('100%')
          .height(46)
          .scale({ x: this.resumeBtnPressed ? 0.97 : 1.0, y: this.resumeBtnPressed ? 0.97 : 1.0 })
          .animation({
            duration: this.resumeBtnPressed ? AtelierMetrics.GLASS_PRESS_MS : AtelierMetrics.GLASS_SPRING_MS,
            curve: this.resumeBtnPressed ? Curve.EaseOut : curves.springMotion(0.38, 0.74)
          })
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
              .hitTestBehavior(HitTestMode.None)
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
            appSettingsService.setTabletopOrientation('face_to_face');
            this.startMatch('local');
          })

          // 右：精选战术残局（60+ 道经典与 Lichess 战术题）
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
                Text(`已破 ${this.getCatalogSolvedCount()} / ${this.allPuzzles.length}`)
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
              .hitTestBehavior(HitTestMode.None)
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

        // 4. 双列联机入口（左：公网在线联机 × 右：零服务器局域网联机）
        Row({ space: 10 }) {
          // 左：公网在线联机（华为账号 + 6 位好友房 + 快速匹配）
          Stack({ alignContent: Alignment.Center }) {
            Row({ space: 9 }) {
              Text('⚡')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.t().isDark ? '#F3CF74' : '#B8892E')
              Column({ space: 1 }) {
                Text('在线联机')
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.t().inkPrimary)
                Text('好友房 · 匹配')
                  .fontSize(10.5)
                  .fontColor(this.t().inkMuted)
                  .maxLines(1)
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
              color: this.onlineEntryBtnPressed ? this.t().glassClearPressed : this.t().glassClearFill
            })
            .shadow({ radius: 24, color: this.t().glassShadow, offsetX: 0, offsetY: 9 })

            GlassOpticalRim({
              themeMode: this.themeMode,
              cornerRadius: AtelierMetrics.PILL_RADIUS,
              specularWidth: '62%',
              causticWidth: '44%'
            })
              .hitTestBehavior(HitTestMode.None)
          }
          .layoutWeight(1)
          .height(54)
          .scale({ x: this.onlineEntryBtnPressed ? 0.96 : 1.0, y: this.onlineEntryBtnPressed ? 0.96 : 1.0 })
          .animation({
            duration: this.onlineEntryBtnPressed ? AtelierMetrics.GLASS_PRESS_MS : AtelierMetrics.GLASS_SPRING_MS,
            curve: this.onlineEntryBtnPressed ? Curve.EaseOut : curves.springMotion(0.38, 0.74)
          })
          .onTouch((event: TouchEvent) => {
            if (event.type === TouchType.Down) {
              this.onlineEntryBtnPressed = true;
              feedbackService.tap();
            } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
              this.onlineEntryBtnPressed = false;
            }
          })
          .onClick(() => {
            this.openOnlineLobby();
          })

          // 右：局域网联机（同 Wi-Fi / 热点零延迟直连）
          Stack({ alignContent: Alignment.Center }) {
            Row({ space: 9 }) {
              Text('◉')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.t().accent)
              Column({ space: 1 }) {
                Text('局域网联机')
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.t().inkPrimary)
                Text('同 Wi-Fi 直连')
                  .fontSize(10.5)
                  .fontColor(this.t().inkMuted)
                  .maxLines(1)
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
              color: this.lanEntryBtnPressed ? this.t().glassClearPressed : this.t().glassClearFill
            })
            .shadow({ radius: 24, color: this.t().glassShadow, offsetX: 0, offsetY: 9 })

            GlassOpticalRim({
              themeMode: this.themeMode,
              cornerRadius: AtelierMetrics.PILL_RADIUS,
              specularWidth: '62%',
              causticWidth: '44%'
            })
              .hitTestBehavior(HitTestMode.None)
          }
          .layoutWeight(1)
          .height(54)
          .scale({ x: this.lanEntryBtnPressed ? 0.96 : 1.0, y: this.lanEntryBtnPressed ? 0.96 : 1.0 })
          .animation({
            duration: this.lanEntryBtnPressed ? AtelierMetrics.GLASS_PRESS_MS : AtelierMetrics.GLASS_SPRING_MS,
            curve: this.lanEntryBtnPressed ? Curve.EaseOut : curves.springMotion(0.38, 0.74)
          })
          .onTouch((event: TouchEvent) => {
            if (event.type === TouchType.Down) {
              this.lanEntryBtnPressed = true;
              feedbackService.tap();
            } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
              this.lanEntryBtnPressed = false;
            }
          })
          .onClick(() => {
            this.openLanLobby();
          })
        }
        .width('100%')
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
              ? (this.analysisReport ? 'ANALYSIS  ·  赛后全盘分析复盘' : 'REPLAY  ·  无损步数复盘')
              : (this.gameMode === 'puzzle'
                ? (this.isDailyPuzzleRun
                  ? `DAILY ${formatDateDisplay(getTodayDateKey())} · ${this.getCurrentPuzzle().themeTag}`
                  : `PUZZLE ${this.getCurrentPuzzle().indexLabel} · ${this.getCurrentPuzzle().themeTag}`)
                : (this.gameMode === 'ai'
                  ? `STOCKFISH · ${this.getCurrentPreset().label}`
                  : (this.gameMode === 'online'
                    ? (this.onlineMatchKind === 'match'
                      ? `ONLINE · 匹配 #${this.lanRoomId}`
                      : `ONLINE · 好友房 #${this.lanRoomId}`)
                    : (this.gameMode === 'lan'
                      ? `LAN · 房间 #${this.lanRoomId}`
                      : (this.tabletopOrientation === 'face_to_face' ? 'TABLETOP · 面对面 180°' : 'TABLETOP · 经典同向')))))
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
              (this.gameStatus === 'check' || this.gameStatus === 'checkmate' || this.timeoutLoser !== undefined || this.resignLoser !== undefined)
                ? this.t().checkStamp
                : this.t().inkPrimary
            )
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Center)
        .padding({ left: 8, right: 8 })

        // 残局模式专属：一键开关「最优解法提示」（✦），随时开启或关闭提示
        if (this.gameMode === 'puzzle' && this.replayPly < 0) {
          Stack({ alignContent: Alignment.Center }) {
            Stack({ alignContent: Alignment.Center }) {
              Text('✦')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor(
                  this.puzzleHintEnabled
                    ? (this.t().isDark ? this.t().accent : this.t().accentDeep)
                    : this.t().inkMuted
                )
            }
            .width(34)
            .height(34)
            .borderRadius(AtelierMetrics.PILL_RADIUS)
            .backgroundEffect({
              radius: glassBlurRadius(false, this.t().isDark),
              saturation: glassSaturation(this.t()),
              brightness: glassBrightness(this.t()),
              color: this.puzzleHintEnabled
                ? this.t().accentSoftFill
                : (this.puzzleHintTogglePressed ? this.t().glassClearPressed : this.t().glassClearFill)
            })
            .border({
              width: this.puzzleHintEnabled ? 1.0 : 0,
              color: this.puzzleHintEnabled ? this.t().accentSoftBorder : Color.Transparent
            })
            .shadow({
              radius: this.puzzleHintEnabled ? 16 : 14,
              color: this.puzzleHintEnabled ? this.t().accentGlow : this.t().glassShadow,
              offsetX: 0,
              offsetY: 5
            })

            GlassOpticalRim({
              themeMode: this.themeMode,
              cornerRadius: AtelierMetrics.PILL_RADIUS,
              specularWidth: '54%',
              causticWidth: '38%'
            })
              .hitTestBehavior(HitTestMode.None)
          }
          .width(34)
          .height(34)
          .margin({ right: 6 })
          .scale({ x: this.puzzleHintTogglePressed ? 0.90 : 1.0, y: this.puzzleHintTogglePressed ? 0.90 : 1.0 })
          .animation({
            duration: this.puzzleHintTogglePressed ? 90 : 360,
            curve: this.puzzleHintTogglePressed ? Curve.EaseOut : curves.springMotion(0.36, 0.74)
          })
          .onTouch((event: TouchEvent) => {
            if (event.type === TouchType.Down) {
              this.puzzleHintTogglePressed = true;
              feedbackService.tap();
            } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
              this.puzzleHintTogglePressed = false;
            }
          })
          .onClick(() => {
            const next = !this.puzzleHintEnabled;
            appSettingsService.setPuzzleHintEnabled(next);
            if (!next) {
              this.cancelPendingHint();
              this.boardVersion++;
              this.showStripNotice('已关闭最优解法提示 · 纯粹独立思考', 2600, false);
            } else {
              this.showStripNotice('已开启最优解法提示 · 底栏可随时点「提示」', 2600, true);
            }
          })
        }

        // 专业模式专属：态势透视镜开关（◎），残局与联机公平模式下隐藏
        if (this.proModeEnabled && this.gameMode !== 'puzzle' && !this.isRemoteMode()) {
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
              .hitTestBehavior(HitTestMode.None)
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
                  ? (this.puzzleStrictBestMove ? '仅最优' : '自由解')
                  : (this.gameMode === 'ai'
                    ? (this.proModeEnabled ? this.evalLabel : this.getFriendlyEvalLabel())
                    : (this.isRemoteMode()
                      ? (this.lanDisconnected ? '○ 断开' : (this.lanRttMs > 0 ? `● ${this.lanRttMs}ms` : '● 在线'))
                      : `#${this.moveNumber}`)))
            )
              .fontSize(12)
              .minFontSize(9)
              .maxLines(1)
              .fontWeight(FontWeight.Bold)
              .fontColor(
                ((this.gameMode === 'ai' && this.replayPly < 0 && this.evalWhiteCp * (this.humanColor === 'w' ? 1 : -1) <= -160) ||
                  (this.isRemoteMode() && this.lanDisconnected))
                  ? this.t().checkStamp
                  : (this.t().isDark ? this.t().accent : this.t().accentDeep)
              )
          }
          .width('100%')
          .height(34)
          .padding({ left: 6, right: 6 })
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
            .hitTestBehavior(HitTestMode.None)
        }
        .width(78)
        .height(34)
        .onClick(() => {
          if (this.gameMode === 'puzzle' && this.replayPly < 0) {
            feedbackService.tap();
            const nextStrict = !appSettingsService.getPuzzleStrictBestMove();
            appSettingsService.setPuzzleStrictBestMove(nextStrict);
            if (!this.puzzleDiverged && !this.puzzleSolvedCurrent && !this.isPuzzleBusy && this.moveHistory.length === 0) {
              this.puzzleFeedbackIsError = false;
              this.puzzleFeedbackText = nextStrict
                ? `${this.getCurrentPuzzle().themeTag} · 仅最优解`
                : `${this.getCurrentPuzzle().themeTag} · 自由破局`;
            }
            this.showStripNotice(
              nextStrict
                ? (this.puzzleDiverged
                  ? '已切「仅最优解」· 点「重试」回到主线生效'
                  : '已切「仅最优解」· 仅接受标准与等效最优解，走偏将撤回')
                : '已切「自由破局」· 任意合理走法均可继续由引擎应战',
              3200,
              true
            );
          } else if (this.gameMode === 'ai' && this.replayPly < 0) {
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

      // 3. 人机模式极细胜势光丝（执黑时自动镜像，保持左侧始终代表玩家胜率）
      if (this.gameMode === 'ai') {
        Row() {
          Row()
            .width(`${Math.round(Math.max(0.02, Math.min(0.98, Number.isFinite(this.evalWhiteRatio) ? (this.humanColor === 'w' ? this.evalWhiteRatio : 1 - this.evalWhiteRatio) : 0.5)) * 100)}%`)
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

      // 4. 悬空圆角双主题棋盘（支持 5 套棋盘皮肤与 4 套棋子皮肤，保留全部 GPU 落盘光效与态势透视）
      ChessBoardCanvas({
        boardVersion: this.boardVersion,
        moveAnimSeq: this.moveAnimSeq,
        tacticalSightEnabled: this.proModeEnabled && this.tacticalSightEnabled,
        themeMode: this.themeMode,
        boardSkinId: this.boardSkinId,
        pieceSkinId: this.pieceSkinId,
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
                    Text(
                      this.getAnalyzedMoveAtIdx(idx)
                        ? `${rec.san}${this.getAnalyzedMoveAtIdx(idx)!.badge}`
                        : rec.san
                    )
                      .fontSize(12)
                      .fontWeight(
                        (this.replayPly >= 0 ? idx === this.replayPly - 1 : idx === this.moveHistory.length - 1)
                          ? FontWeight.Bold
                          : FontWeight.Regular
                      )
                      .fontColor(
                        this.getAnalyzedMoveAtIdx(idx) &&
                        (this.getAnalyzedMoveAtIdx(idx)!.quality === 'blunder' ||
                          this.getAnalyzedMoveAtIdx(idx)!.quality === 'mistake' ||
                          this.getAnalyzedMoveAtIdx(idx)!.quality === 'inaccuracy' ||
                          this.getAnalyzedMoveAtIdx(idx)!.quality === 'brilliant')
                          ? this.getAnalysisColorForQuality(this.getAnalyzedMoveAtIdx(idx)!.quality)
                          : ((this.replayPly >= 0 ? idx === this.replayPly - 1 : idx === this.moveHistory.length - 1)
                            ? (this.t().isDark ? this.t().accent : this.t().accentDeep)
                            : this.t().inkPrimary)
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
              }, (rec: MoveRecord, idx: number) => `mv_${idx}_${rec.uci}`)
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
          .hitTestBehavior(HitTestMode.None)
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
          this.currentTurn === this.getStripColor(isTopStrip) && !this.isMatchEnded()
            ? this.t().accent
            : this.t().evalTrackBg
        )
        .shadow(
          this.currentTurn === this.getStripColor(isTopStrip) && !this.isMatchEnded()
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
          .flexShrink(1)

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
        angle: (this.gameMode === 'local' &&
          this.tabletopOrientation === 'face_to_face' &&
          this.currentTurn === (this.boardFlipped ? 'w' : 'b'))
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
          Scroll() {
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
                options: this.themePrefLabels,
                selectedIndex: this.getThemePreferenceIndex(),
                trackHeight: 40,
                compact: false,
                themeMode: this.themeMode,
                useAccentThumb: true,
                onSelect: (idx: number) => {
                  const nextPref: ThemePreference = idx === 1 ? 'light' : (idx === 2 ? 'dark' : 'system');
                  this.setThemePreference(nextPref);
                }
              })
            }

            if (!this.isRemoteMode()) {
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
                  trackHeight: 42,
                  compact: false,
                  themeMode: this.themeMode,
                  useAccentThumb: true,
                  onSelect: (idx: number) => {
                    const targetMode: GameMode = idx === 0 ? 'ai' : 'local';
                    if (targetMode !== this.gameMode) {
                      this.startMatch(targetMode, false);
                    }
                  }
                })
              }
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
                  barHeight: 36,
                  themeMode: this.themeMode,
                  onSelect: (idx: number) => {
                    appSettingsService.setDifficultyIdx(idx);
                  }
                })
              }
              .transition(
                TransitionEffect.OPACITY
                  .combine(TransitionEffect.translate({ y: -6 }))
                  .animation({ duration: 220, curve: Curve.EaseOut })
              )
            }

            // 局内实时预览切换棋盘与棋子皮肤
            Column({ space: 8 }) {
              Text('棋盘与棋子皮肤  ·  SKINS')
                .fontSize(10.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.t().inkMuted)
                .letterSpacing(1.2)
                .width('100%')
              this.BoardSkinSelectorRow()
              this.PieceSkinSelectorRow()
            }
            .width('100%')

            Row({ space: 10 }) {
              Row() {
                SpringPillButton({
                  label: this.boardFlipped ? '还原棋盘方向' : '翻转棋盘 180°',
                  styleVariant: 'glass',
                  btnHeight: 44,
                  fontSizeVp: 13,
                  themeMode: this.themeMode,
                  onAction: () => {
                    this.boardFlipped = !this.boardFlipped;
                    this.boardVersion++;
                    this.persistCurrentGameSession(true);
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
                    btnHeight: 44,
                    fontSizeVp: 13,
                    themeMode: this.themeMode,
                    onAction: () => {
                      const nextOrient: TabletopOrientation = this.tabletopOrientation === 'face_to_face' ? 'classic' : 'face_to_face';
                      appSettingsService.setTabletopOrientation(nextOrient);
                      this.boardVersion++;
                      this.persistCurrentGameSession(true);
                      this.showSettingsSheet = false;
                    }
                  })
                } else if (this.isRemoteMode()) {
                  SpringPillButton({
                    label: '离开联机房间',
                    styleVariant: 'glass',
                    btnHeight: 44,
                    fontSizeVp: 13,
                    themeMode: this.themeMode,
                    onAction: () => {
                      this.showSettingsSheet = false;
                      this.returnHome();
                    }
                  })
                } else {
                  SpringPillButton({
                    label: this.humanColor === 'w' ? '换执黑重开' : '换执白重开',
                    styleVariant: 'primary',
                    btnHeight: 44,
                    fontSizeVp: 13,
                    themeMode: this.themeMode,
                    onAction: () => {
                      const nextColor: PieceColor = this.humanColor === 'w' ? 'b' : 'w';
                      appSettingsService.setHumanColor(nextColor);
                      this.startMatch('ai', false, nextColor);
                    }
                  })
                }
              }
              .layoutWeight(1)
            }
            .width('100%')

            // 认输 / 提和 / 导出 PGN 快捷操作行
            if (this.gameMode !== 'puzzle') {
              Row({ space: 8 }) {
                if (!this.isMatchEnded()) {
                  Row() {
                    SpringPillButton({
                      label: '½ 提和',
                      styleVariant: 'glass',
                      btnHeight: 40,
                      fontSizeVp: 12.5,
                      themeMode: this.themeMode,
                      onAction: () => {
                        this.handleOfferDraw();
                      }
                    })
                  }
                  .layoutWeight(1)

                  Row() {
                    SpringPillButton({
                      label: '⚑ 认输',
                      styleVariant: 'glass',
                      btnHeight: 40,
                      fontSizeVp: 12.5,
                      themeMode: this.themeMode,
                      onAction: () => {
                        this.handleResign();
                      }
                    })
                  }
                  .layoutWeight(1)
                }

                if (this.moveHistory.length > 0) {
                  Row() {
                    SpringPillButton({
                      label: '⎘ 导出 PGN',
                      styleVariant: 'subtle',
                      btnHeight: 40,
                      fontSizeVp: 12.5,
                      themeMode: this.themeMode,
                      onAction: () => {
                        this.openPgnExportSheet();
                      }
                    })
                  }
                  .layoutWeight(1)
                }
              }
              .width('100%')
            }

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
          .width('100%')
          .constraintSize({ maxHeight: '78%' })
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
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
          Scroll() {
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

            // 人机 / 全盘分析终局专属：整局胜势曲线 + 准确率摘要
            if (this.gameMode !== 'puzzle' && this.plyEvalRecords.length >= 3) {
              Column({ space: 6 }) {
                Canvas(this.resultSparklineCtx)
                  .width('100%')
                  .height(62)
                  .borderRadius(12)
                  .backgroundColor(this.t().segmentTrackBg)
                  .onReady(() => {
                    this.drawEvalSparkline(this.resultSparklineCtx);
                  })
                  .onAreaChange(() => {
                    this.drawEvalSparkline(this.resultSparklineCtx);
                  })

                if (this.analysisReport) {
                  Row({ space: 12 }) {
                    Text(`白方准确率 ${this.analysisReport.whiteStats.accuracy.toFixed(1)}%`)
                      .fontSize(11.5)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(this.t().isDark ? this.t().accent : this.t().accentDeep)
                    Text('·')
                      .fontSize(11.5)
                      .fontColor(this.t().inkSubtle)
                    Text(`黑方准确率 ${this.analysisReport.blackStats.accuracy.toFixed(1)}%`)
                      .fontSize(11.5)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(this.t().inkPrimary)
                  }
                } else if (this.turningPointPly > 0) {
                  Text(`胜势走势 · 最大转折 第 ${Math.ceil(this.turningPointPly / 2)} 回合 (${this.turningPointSwingLabel})`)
                    .fontSize(11)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.t().inkMuted)
                }
              }
              .width('100%')
              .margin({ bottom: 4 })
            }

            if (this.isAnalyzingGame) {
              Column({ space: 6 }) {
                Text(`Stockfish 赛后全盘深度分析中 · ${this.analysisDonePlies} / ${Math.max(1, this.analysisTotalPlies)}`)
                  .fontSize(11.5)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.t().isDark ? this.t().accent : this.t().accentDeep)
                Row() {
                  Row()
                    .width(`${Math.round((this.analysisDonePlies / Math.max(1, this.analysisTotalPlies)) * 100)}%`)
                    .height('100%')
                    .borderRadius(3)
                    .backgroundColor(this.t().accent)
                    .animation({ duration: 160, curve: Curve.EaseOut })
                }
                .width('100%')
                .height(4)
                .borderRadius(3)
                .backgroundColor(this.t().evalTrackBg)
              }
              .width('100%')
              .padding({ top: 4, bottom: 4 })
            }

            if (this.gameMode === 'puzzle') {
              CinematicGoldButton({
                icon: '▸',
                label: this.isDailyPuzzleRun ? '挑战残局题库' : '下一道残局',
                themeMode: this.themeMode,
                onAction: () => {
                  if (this.isDailyPuzzleRun) {
                    this.showResultSheet = false;
                    this.showPuzzleBrowser = true;
                  } else {
                    this.startPuzzle(this.currentPuzzleIdx + 1);
                  }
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
                icon: this.isRemoteMode() && this.lanRematchSent ? '◌' : '↻',
                label: this.isRemoteMode()
                  ? (this.lanDisconnected
                    ? '返回联机大厅'
                    : (this.lanRematchSent ? '等待对手接受再战…' : '邀请再来一局（互换黑白）'))
                  : '再来一局',
                themeMode: this.themeMode,
                onAction: () => {
                  if (this.isRemoteMode()) {
                    this.handleLanRequestRematch();
                  } else {
                    this.startMatch(this.gameMode);
                  }
                }
              })

              if (this.moveHistory.length > 0) {
                SpringPillButton({
                  label: this.isAnalyzingGame
                    ? `◌ 正在全盘分析 (${this.analysisDonePlies}/${Math.max(1, this.analysisTotalPlies)})`
                    : (this.analysisReport ? '✦ 查看全盘分析报告' : '✦ 赛后全盘分析（标注好棋与准确率）'),
                  styleVariant: 'subtle',
                  btnHeight: 44,
                  fontSizeVp: 13.5,
                  themeMode: this.themeMode,
                  onAction: () => {
                    this.startFullGameAnalysis();
                  }
                })
              }

              Row({ space: 10 }) {
                if (this.moveHistory.length > 0) {
                  Row() {
                    SpringPillButton({
                      label: '⎘ 导出 PGN',
                      styleVariant: 'glass',
                      btnHeight: 44,
                      fontSizeVp: 13,
                      themeMode: this.themeMode,
                      onAction: () => {
                        this.openPgnExportSheet();
                      }
                    })
                  }
                  .layoutWeight(1)
                }

                Row() {
                  SpringPillButton({
                    label: this.moveHistory.length > 0 ? '复盘棋谱' : '返回首页',
                    styleVariant: 'glass',
                    btnHeight: 44,
                    fontSizeVp: 13,
                    themeMode: this.themeMode,
                    onAction: () => {
                      if (this.moveHistory.length > 0) {
                        this.enterReplayAt(this.turningPointPly > 0 ? this.turningPointPly : this.moveHistory.length);
                      } else {
                        this.returnHome();
                      }
                    }
                  })
                }
                .layoutWeight(1)
              }
              .width('100%')

              if (this.moveHistory.length > 0) {
                SpringPillButton({
                  label: '返回首页',
                  styleVariant: 'glass',
                  btnHeight: 42,
                  fontSizeVp: 13.5,
                  themeMode: this.themeMode,
                  onAction: () => {
                    this.returnHome();
                  }
                })
              }
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Center)
          }
          .width('100%')
          .constraintSize({ maxHeight: '78%' })
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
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
              this.StatCell(`${this.getCatalogSolvedCount()}/${this.allPuzzles.length}`, '残局通关')
            }
            .width('100%')
          }

          // 分组一：对弈体验（专业模式 + 每日题库解法模式与提示开关）
          this.SettingsSectionLabel('对弈体验  ·  PLAY MODE')
          LiquidGlassCard({ themeMode: this.themeMode }) {
            this.SettingsToggleRow('pro')
            Divider()
              .strokeWidth(0.6)
              .color(this.t().isDark ? 'rgba(255, 255, 255, 0.08)' : 'rgba(28, 36, 32, 0.08)')
            this.SettingsToggleRow('puzzle_strict')
            Divider()
              .strokeWidth(0.6)
              .color(this.t().isDark ? 'rgba(255, 255, 255, 0.08)' : 'rgba(28, 36, 32, 0.08)')
            this.SettingsToggleRow('puzzle_hint')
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

          // 分组三：视觉主题（支持跟随系统深浅色自动切换）
          this.SettingsSectionLabel('视觉主题  ·  APPEARANCE')
          LiquidGlassCard({ themeMode: this.themeMode }) {
            Column({ space: 10 }) {
              LiquidSlidingSegment({
                options: this.themePrefLabels,
                selectedIndex: this.getThemePreferenceIndex(),
                trackHeight: 42,
                compact: false,
                themeMode: this.themeMode,
                useAccentThumb: true,
                onSelect: (idx: number) => {
                  const nextPref: ThemePreference = idx === 1 ? 'light' : (idx === 2 ? 'dark' : 'system');
                  this.setThemePreference(nextPref);
                }
              })
              Text(
                this.themePreference === 'system'
                  ? `跟随系统 · 当前已自动适配${this.themeMode === 'dark' ? '影金暗色' : '素影浅色'}`
                  : (this.themeMode === 'light' ? '素影 · 晨海浮光跃金与高透光学玻璃' : '影金 · 深海月夜与暖金流光')
              )
                .fontSize(11.5)
                .fontColor(this.t().inkMuted)
                .width('100%')
            }
            .padding({ top: 12, bottom: 12 })
          }

          // 分组四：棋盘与棋子皮肤
          this.SettingsSectionLabel('棋盘与棋子皮肤  ·  BOARD & PIECES')
          LiquidGlassCard({ themeMode: this.themeMode }) {
            Column({ space: 12 }) {
              Text('棋盘材质')
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.t().inkMuted)
                .width('100%')
              this.BoardSkinSelectorRow()

              Divider()
                .strokeWidth(0.6)
                .color(this.t().isDark ? 'rgba(255, 255, 255, 0.08)' : 'rgba(28, 36, 32, 0.08)')

              Text('棋子造型')
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.t().inkMuted)
                .width('100%')
              this.PieceSkinSelectorRow()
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
   * 设置开关行（kind: 'haptic' | 'sound' | 'pro' | 'puzzle_strict' | 'puzzle_hint'），直接读取组件状态以保证响应式刷新
   */
  @Builder
  SettingsToggleRow(kind: string) {
    Row({ space: 14 }) {
      Stack({ alignContent: Alignment.Center }) {
        Text(
          kind === 'haptic' ? '≈'
            : (kind === 'sound' ? '♪'
              : (kind === 'pro' ? '◎'
                : (kind === 'puzzle_strict' ? '♛' : '✦')))
        )
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.t().isDark ? this.t().accent : this.t().accentDeep)
      }
      .width(36)
      .height(36)
      .borderRadius(12)
      .backgroundColor(this.t().accentSoftFill)

      Column({ space: 2 }) {
        Text(
          kind === 'haptic' ? '振动反馈'
            : (kind === 'sound' ? '落子音效'
              : (kind === 'pro' ? '专业模式'
                : (kind === 'puzzle_strict' ? '题库仅认最优解' : '题库最优解法提示')))
        )
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.t().inkPrimary)
        Text(
          kind === 'haptic'
            ? '按键轻触与棋子落盘时的细腻马达触感'
            : (kind === 'sound'
              ? '棋子落到棋盘上清脆的“哒”声'
              : (kind === 'pro'
                ? '开启精准引擎分值、搜索深度与态势透视镜（红框/火力/落点安危）'
                : (kind === 'puzzle_strict'
                  ? '关闭时允许自由破局，任意合理变招由引擎接招，不再死板撤回'
                  : '在每日一题与残局中显示最优解提示按钮与参考着法')))
        )
          .fontSize(11.5)
          .fontColor(this.t().inkMuted)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      LiquidGlassToggle({
        isOn: kind === 'haptic' ? this.hapticEnabled
          : (kind === 'sound' ? this.soundEnabled
            : (kind === 'pro' ? this.proModeEnabled
              : (kind === 'puzzle_strict' ? this.puzzleStrictBestMove : this.puzzleHintEnabled))),
        themeMode: this.themeMode,
        onToggle: (next: boolean) => {
          if (kind === 'haptic') {
            feedbackService.setHapticEnabled(next);
          } else if (kind === 'sound') {
            feedbackService.tap();
            feedbackService.setSoundEnabled(next);
          } else if (kind === 'pro') {
            feedbackService.setProModeEnabled(next);
            if (!next && this.tacticalSightEnabled) {
              this.tacticalSightEnabled = false;
            }
            this.boardVersion++;
          } else if (kind === 'puzzle_strict') {
            feedbackService.tap();
            appSettingsService.setPuzzleStrictBestMove(next);
          } else {
            feedbackService.tap();
            appSettingsService.setPuzzleHintEnabled(next);
            if (!next) {
              this.cancelPendingHint();
              this.boardVersion++;
            }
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
  // 精选战术残局画廊（每日一题 + Lichess 免费题库扩展 + 60+ 题分类筛选 + 120Hz 虚拟化列表）
  // =========================================================================
  @Builder
  PuzzleListCard(puzzle: ChessPuzzle, solved: boolean) {
    LiquidGlassCard({ themeMode: this.themeMode, cardRadius: 20, padH: 16, padV: 14, fastGlass: true }) {
      Row({ space: 14 }) {
        Stack({ alignContent: Alignment.Center }) {
          Text(solved ? '✓' : puzzle.indexLabel)
            .fontSize(13)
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
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
            Text(puzzle.difficulty === 1 ? '★' : (puzzle.difficulty === 2 ? '★★' : '★★★'))
              .fontSize(10.5)
              .fontColor(this.t().isDark ? '#F3CF74' : '#B8892E')
          }
          .width('100%')

          Row({ space: 8 }) {
            Text(puzzle.themeTag)
              .fontSize(11.5)
              .fontColor(this.t().inkMuted)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
            Text(`${puzzle.rating}`)
              .fontSize(10.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.t().inkSubtle)
          }
          .width('100%')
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
        this.startPuzzleById(puzzle.id);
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
          Text('TACTICAL PUZZLES · LICHESS')
            .fontSize(10)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.t().accent)
            .letterSpacing(1.8)
          Text('残局研习')
            .fontSize(22)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.t().inkPrimary)
        }
        .alignItems(HorizontalAlign.Start)

        Blank()

        Text(`${this.getCatalogSolvedCount()} / ${this.allPuzzles.length}`)
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.t().isDark ? '#F3CF74' : this.t().accentDeep)
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          .borderRadius(AtelierMetrics.PILL_RADIUS)
          .backgroundColor(this.t().accentSoftFill)
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: this.getTopSafeVp() + 8, bottom: 10 })

      // 分类筛选胶囊条（全部 / 杀棋 / 捉双 / 牵制 / 弃子 / 残局）
      Row({ space: 6 }) {
        ForEach(PUZZLE_CATEGORY_TABS, (tab: PuzzleCategoryTab) => {
          Text(tab.label)
            .fontSize(12)
            .fontWeight(this.selectedPuzzleCategory === tab.id ? FontWeight.Bold : FontWeight.Medium)
            .fontColor(
              this.selectedPuzzleCategory === tab.id
                ? this.t().accentTextOnFill
                : this.t().inkMuted
            )
            .padding({ left: 10, right: 10, top: 6, bottom: 6 })
            .borderRadius(AtelierMetrics.PILL_RADIUS)
            .backgroundColor(
              this.selectedPuzzleCategory === tab.id
                ? this.t().accent
                : this.t().segmentTrackBg
            )
            .onClick(() => {
              feedbackService.tap();
              this.selectedPuzzleCategory = tab.id;
            })
        }, (tab: PuzzleCategoryTab) => `cat_${tab.id}`)
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .padding({ left: 20, right: 20, bottom: 10 })

      // 虚拟化 List 列表：顶部内嵌「每日一题」英雄卡 + Lichess 在线扩充条 + 60+ 题库卡片
      List({ space: 12 }) {
        ListItem() {
          LiquidGlassCard({ themeMode: this.themeMode, cardRadius: 22, padH: 18, padV: 16, fastGlass: true }) {
            Column({ space: 10 }) {
              Row() {
                Text(`✦ 每日一题  ·  ${formatDateDisplay(getTodayDateKey())}`)
                  .fontSize(11)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.t().isDark ? '#F3CF74' : this.t().accentDeep)
                  .letterSpacing(1.4)

                Blank()

                Text(this.isTodayDailySolved() ? '✓ 今日已破' : (this.dailyPuzzle.isLichessOnline ? 'Lichess 真题' : '今日精选'))
                  .fontSize(10.5)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.isTodayDailySolved() ? this.t().accentTextOnFill : (this.t().isDark ? this.t().accent : this.t().accentDeep))
                  .padding({ left: 9, right: 9, top: 3, bottom: 3 })
                  .borderRadius(AtelierMetrics.PILL_RADIUS)
                  .backgroundColor(this.isTodayDailySolved() ? this.t().accent : this.t().accentSoftFill)
              }
              .width('100%')

              Row({ space: 12 }) {
                Column({ space: 3 }) {
                  Text(this.dailyPuzzle.title)
                    .fontSize(17)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.t().inkPrimary)
                  Text(this.dailyPuzzle.themeTag)
                    .fontSize(12)
                    .fontColor(this.t().inkMuted)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                Text(this.isTodayDailySolved() ? '再战 →' : '挑战 →')
                  .fontSize(13)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.t().accentTextOnFill)
                  .padding({ left: 14, right: 14, top: 8, bottom: 8 })
                  .borderRadius(AtelierMetrics.PILL_RADIUS)
                  .backgroundColor(this.t().accent)
              }
              .width('100%')
              .onClick(() => {
                feedbackService.tap();
                this.startDailyPuzzle();
              })

              Divider()
                .strokeWidth(0.6)
                .color(this.t().isDark ? 'rgba(255, 255, 255, 0.08)' : 'rgba(28, 36, 32, 0.08)')

              // 每日题库解题偏好：自由破局 vs 仅最优解 + 最优解法提示开关
              Row({ space: 8 }) {
                Row({ space: 6 }) {
                  Text(this.puzzleStrictBestMove ? '仅最优解' : '自由破局')
                    .fontSize(11.5)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(
                      this.puzzleStrictBestMove
                        ? this.t().inkPrimary
                        : (this.t().isDark ? this.t().accent : this.t().accentDeep)
                    )
                  Text(this.puzzleStrictBestMove ? '· 严格' : '· 不死板')
                    .fontSize(10.5)
                    .fontColor(this.t().inkMuted)
                }
                .layoutWeight(1)
                .justifyContent(FlexAlign.Center)
                .height(32)
                .borderRadius(AtelierMetrics.PILL_RADIUS)
                .backgroundColor(this.puzzleStrictBestMove ? this.t().segmentTrackBg : this.t().accentSoftFill)
                .border({
                  width: 0.8,
                  color: this.puzzleStrictBestMove ? this.t().segmentTrackBorder : this.t().accentSoftBorder
                })
                .onClick(() => {
                  feedbackService.tap();
                  appSettingsService.setPuzzleStrictBestMove(!this.puzzleStrictBestMove);
                })

                Row({ space: 6 }) {
                  Text('✦ 最优解提示')
                    .fontSize(11.5)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(
                      this.puzzleHintEnabled
                        ? (this.t().isDark ? this.t().accent : this.t().accentDeep)
                        : this.t().inkMuted
                    )
                  Text(this.puzzleHintEnabled ? '开' : '关')
                    .fontSize(10.5)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.puzzleHintEnabled ? this.t().accentTextOnFill : this.t().inkMuted)
                    .padding({ left: 6, right: 6, top: 1, bottom: 1 })
                    .borderRadius(AtelierMetrics.PILL_RADIUS)
                    .backgroundColor(this.puzzleHintEnabled ? this.t().accent : this.t().segmentTrackBg)
                }
                .layoutWeight(1)
                .justifyContent(FlexAlign.Center)
                .height(32)
                .borderRadius(AtelierMetrics.PILL_RADIUS)
                .backgroundColor(this.puzzleHintEnabled ? this.t().accentSoftFill : this.t().segmentTrackBg)
                .border({
                  width: 0.8,
                  color: this.puzzleHintEnabled ? this.t().accentSoftBorder : this.t().segmentTrackBorder
                })
                .onClick(() => {
                  feedbackService.tap();
                  const nextHint = !this.puzzleHintEnabled;
                  appSettingsService.setPuzzleHintEnabled(nextHint);
                  if (!nextHint) {
                    this.cancelPendingHint();
                    this.boardVersion++;
                  }
                })
              }
              .width('100%')

              Divider()
                .strokeWidth(0.6)
                .color(this.t().isDark ? 'rgba(255, 255, 255, 0.08)' : 'rgba(28, 36, 32, 0.08)')

              Row({ space: 10 }) {
                Text(this.lichessSyncNotice.length > 0 ? this.lichessSyncNotice : `已内置 60 道精选 + Lichess 扩展 ${lichessPuzzleService.getExtraPuzzlesCount()} 道`)
                  .fontSize(11)
                  .fontColor(this.t().inkMuted)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1)

                Text(this.isSyncingLichess ? '同步中…' : '☁ 同步 Lichess')
                  .fontSize(11.5)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.t().isDark ? this.t().accent : this.t().accentDeep)
                  .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                  .borderRadius(AtelierMetrics.PILL_RADIUS)
                  .backgroundColor(this.t().accentSoftFill)
                  .onClick(() => {
                    feedbackService.tap();
                    this.syncLichessLibraryOnline();
                  })
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)
            }
            .width('100%')
          }
        }

        ForEach(this.getFilteredPuzzles(), (puzzle: ChessPuzzle) => {
          ListItem() {
            this.PuzzleListCard(
              puzzle,
              chessStatsService.isPuzzleSolved(puzzle.id, this.statsSolvedPuzzlesCsv)
            )
          }
        }, (puzzle: ChessPuzzle) => `puz_${puzzle.id}`)
      }
      .width('100%')
      .layoutWeight(1)
      .cachedCount(3)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .contentStartOffset(2)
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

  // =========================================================================
  // 皮肤选择组件（供独立设置页与局内设定弹窗复用）
  // =========================================================================
  @Builder
  BoardSkinSelectorRow() {
    Row({ space: 6 }) {
      ForEach(BOARD_SKIN_PRESETS, (skin: BoardSkinPreset) => {
        Column({ space: 4 }) {
          Row() {
            Row()
              .width(12)
              .height(12)
              .backgroundColor(skin.swatchLight)
            Row()
              .width(12)
              .height(12)
              .backgroundColor(skin.swatchDark)
          }
          .borderRadius(4)
          .clip(true)
          .border({ width: 0.7, color: this.t().segmentTrackBorder })

          Text(skin.label)
            .fontSize(10.5)
            .fontWeight(this.boardSkinId === skin.id ? FontWeight.Bold : FontWeight.Medium)
            .fontColor(
              this.boardSkinId === skin.id
                ? (this.t().isDark ? this.t().accent : this.t().accentDeep)
                : this.t().inkMuted
            )
            .maxLines(1)
        }
        .layoutWeight(1)
        .padding({ top: 7, bottom: 7 })
        .borderRadius(12)
        .backgroundColor(this.boardSkinId === skin.id ? this.t().accentSoftFill : this.t().chipIdleBg)
        .border({
          width: this.boardSkinId === skin.id ? 1.1 : 0.6,
          color: this.boardSkinId === skin.id ? this.t().accentSoftBorder : Color.Transparent
        })
        .onClick(() => {
          feedbackService.tap();
          appSettingsService.setBoardSkinId(skin.id);
        })
      }, (skin: BoardSkinPreset) => `bs_${skin.id}`)
    }
    .width('100%')
  }

  @Builder
  PieceSkinSelectorRow() {
    Row({ space: 6 }) {
      ForEach(PIECE_SKIN_PRESETS, (skin: PieceSkinPreset) => {
        Column({ space: 2 }) {
          Text(skin.previewGlyph)
            .fontSize(16)
            .fontColor(
              this.pieceSkinId === skin.id
                ? (this.t().isDark ? this.t().accent : this.t().accentDeep)
                : this.t().inkPrimary
            )
          Text(skin.label)
            .fontSize(10.5)
            .fontWeight(this.pieceSkinId === skin.id ? FontWeight.Bold : FontWeight.Medium)
            .fontColor(
              this.pieceSkinId === skin.id
                ? (this.t().isDark ? this.t().accent : this.t().accentDeep)
                : this.t().inkMuted
            )
            .maxLines(1)
        }
        .layoutWeight(1)
        .padding({ top: 7, bottom: 7 })
        .borderRadius(12)
        .backgroundColor(this.pieceSkinId === skin.id ? this.t().accentSoftFill : this.t().chipIdleBg)
        .border({
          width: this.pieceSkinId === skin.id ? 1.1 : 0.6,
          color: this.pieceSkinId === skin.id ? this.t().accentSoftBorder : Color.Transparent
        })
        .onClick(() => {
          feedbackService.tap();
          appSettingsService.setPieceSkinId(skin.id);
        })
      }, (skin: PieceSkinPreset) => `ps_${skin.id}`)
    }
    .width('100%')
  }

  // =========================================================================
  // 液态玻璃弹层 4：局内休战裁定（提和 / 认输 / 导出分享 PGN）
  // =========================================================================
  @Builder
  MatchActionsGlassOverlay() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.t().scrimColor)
        .onClick(() => {
          this.showMatchActionsSheet = false;
        })

      Column() {
        LiquidGlassCard({
          themeMode: this.themeMode,
          cardRadius: AtelierMetrics.SHEET_RADIUS,
          padH: 22,
          padV: 20,
          isSheet: true
        }) {
          Column({ space: 12 }) {
            Row()
              .width(38)
              .height(4)
              .borderRadius(2)
              .backgroundColor(this.t().sheetHandleColor)

            Text('MATCH ACTIONS  ·  对局裁定')
              .fontSize(11)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.t().accent)
              .letterSpacing(2.0)

            Text(
              this.isMatchEnded()
                ? '本局已结束，可导出棋谱或进行全盘分析'
                : (this.gameMode === 'ai'
                  ? '可向 Stockfish 提议和棋、投子认输或导出 PGN 棋谱'
                  : (this.isRemoteMode()
                    ? `${this.gameMode === 'online' ? '在线' : '局域网'}对战 ${this.lanOpponentName} · 可发起提和或认输`
                    : `当前由${this.currentTurn === 'w' ? '白方' : '黑方'}行棋，可发起提和或认输`))
            )
              .fontSize(12)
              .fontColor(this.t().inkMuted)
              .textAlign(TextAlign.Center)

            if (!this.isMatchEnded()) {
              SpringPillButton({
                label: this.isEvaluatingDrawOffer ? '◌ 正在评估提和…' : '½  提议和棋（Offer Draw）',
                styleVariant: 'subtle',
                btnHeight: 46,
                fontSizeVp: 14,
                themeMode: this.themeMode,
                onAction: () => {
                  this.handleOfferDraw();
                }
              })

              SpringPillButton({
                label: '⚑  确认投子认输（Resign）',
                styleVariant: 'glass',
                btnHeight: 46,
                fontSizeVp: 14,
                themeMode: this.themeMode,
                onAction: () => {
                  this.handleResign();
                }
              })
            }

            if (this.moveHistory.length > 0) {
              SpringPillButton({
                label: '⎘  导出 / 分享 PGN 棋谱',
                styleVariant: 'glass',
                btnHeight: 44,
                fontSizeVp: 13.5,
                themeMode: this.themeMode,
                onAction: () => {
                  this.openPgnExportSheet();
                }
              })
            }

            SpringPillButton({
              label: '取消',
              styleVariant: 'glass',
              btnHeight: 42,
              fontSizeVp: 13.5,
              themeMode: this.themeMode,
              onAction: () => {
                this.showMatchActionsSheet = false;
              }
            })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Center)
        }
      }
      .width('90%')
      .constraintSize({ maxWidth: 400 })
      .margin({ bottom: this.getBottomSafeVp() + 14 })
    }
    .width('100%')
    .height('100%')
  }

  // =========================================================================
  // 液态玻璃弹层 5：双人模式提和确认（面对面模式自动 180° 朝向应答方）
  // =========================================================================
  @Builder
  DrawOfferGlassOverlay() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.t().scrimColor)
        .onClick(() => {
          this.declineDrawOffer();
        })

      Column() {
        LiquidGlassCard({
          themeMode: this.themeMode,
          cardRadius: AtelierMetrics.SHEET_RADIUS,
          padH: 24,
          padV: 24,
          isSheet: true
        }) {
          Column({ space: 14 }) {
            Text('DRAW OFFER  ·  提议和棋')
              .fontSize(11)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.t().accent)
              .letterSpacing(2.0)

            Text(
              this.isRemoteMode()
                ? `${this.lanOpponentName} 提议握手言和`
                : `${this.drawOfferFromColor === 'w' ? '白方' : '黑方'}提议握手言和`
            )
              .fontSize(20)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.t().inkPrimary)

            Text(
              this.isRemoteMode()
                ? '请确认是否接受对方的和棋提议'
                : `请${this.drawOfferFromColor === 'w' ? '黑方' : '白方'}确认是否接受本次和棋提议`
            )
              .fontSize(12.5)
              .fontColor(this.t().inkMuted)
              .textAlign(TextAlign.Center)

            Row({ space: 10 }) {
              Row() {
                SpringPillButton({
                  label: '婉拒继续',
                  styleVariant: 'glass',
                  btnHeight: 46,
                  fontSizeVp: 13.5,
                  themeMode: this.themeMode,
                  onAction: () => {
                    this.declineDrawOffer();
                  }
                })
              }
              .layoutWeight(1)

              Row() {
                SpringPillButton({
                  label: '接受和棋',
                  styleVariant: 'primary',
                  btnHeight: 46,
                  fontSizeVp: 13.5,
                  themeMode: this.themeMode,
                  onAction: () => {
                    this.acceptLocalDrawOffer();
                  }
                })
              }
              .layoutWeight(1)
            }
            .width('100%')
            .margin({ top: 4 })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Center)
        }
      }
      .width('86%')
      .constraintSize({ maxWidth: 360 })
      .rotate({
        angle: (this.gameMode === 'local' &&
          this.tabletopOrientation === 'face_to_face' &&
          (this.drawOfferFromColor === 'w' ? 'b' : 'w') === (this.boardFlipped ? 'w' : 'b'))
          ? 180
          : 0
      })
    }
    .width('100%')
    .height('100%')
  }

  // =========================================================================
  // 液态玻璃弹层 5B：局域网再战邀约确认
  // =========================================================================
  @Builder
  LanRematchGlassOverlay() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.t().scrimColor)
        .onClick(() => {
          this.respondLanRematch(false);
        })

      Column() {
        LiquidGlassCard({
          themeMode: this.themeMode,
          cardRadius: AtelierMetrics.SHEET_RADIUS,
          padH: 24,
          padV: 24,
          isSheet: true
        }) {
          Column({ space: 14 }) {
            Text(this.gameMode === 'online' ? 'REMATCH  ·  在线再战邀约' : 'REMATCH  ·  局域网再战邀约')
              .fontSize(11)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.t().accent)
              .letterSpacing(2.0)

            Text(`${this.lanOpponentName} 邀请再来一局`)
              .fontSize(20)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.t().inkPrimary)

            Text(this.lanRematchSwapColors ? '下一局将自动互换黑白双方' : '下一局保持当前执子不变')
              .fontSize(12.5)
              .fontColor(this.t().inkMuted)
              .textAlign(TextAlign.Center)

            Row({ space: 10 }) {
              Row() {
                SpringPillButton({
                  label: '暂不继续',
                  styleVariant: 'glass',
                  btnHeight: 46,
                  fontSizeVp: 13.5,
                  themeMode: this.themeMode,
                  onAction: () => {
                    this.respondLanRematch(false);
                  }
                })
              }
              .layoutWeight(1)

              Row() {
                SpringPillButton({
                  label: '接受再战',
                  styleVariant: 'primary',
                  btnHeight: 46,
                  fontSizeVp: 13.5,
                  themeMode: this.themeMode,
                  onAction: () => {
                    this.respondLanRematch(true);
                  }
                })
              }
              .layoutWeight(1)
            }
            .width('100%')
            .margin({ top: 4 })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Center)
        }
      }
      .width('86%')
      .constraintSize({ maxWidth: 360 })
    }
    .width('100%')
    .height('100%')
  }

  // =========================================================================
  // 液态玻璃弹层 6：PGN 标准棋谱预览、复制、保存 .pgn 文件与系统分享
  // =========================================================================
  @Builder
  PgnExportGlassOverlay() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.t().scrimColor)
        .onClick(() => {
          this.showPgnSheet = false;
        })

      Column() {
        LiquidGlassCard({
          themeMode: this.themeMode,
          cardRadius: AtelierMetrics.SHEET_RADIUS,
          padH: 22,
          padV: 22,
          isSheet: true
        }) {
          Column({ space: 12 }) {
            Row() {
              Column({ space: 2 }) {
                Text('PGN EXPORT')
                  .fontSize(10.5)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.t().accent)
                  .letterSpacing(2.0)
                Text('导出分享标准棋谱')
                  .fontSize(18)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.t().inkPrimary)
              }
              .alignItems(HorizontalAlign.Start)

              Blank()

              Text('✕')
                .fontSize(16)
                .fontColor(this.t().inkMuted)
                .padding(8)
                .onClick(() => {
                  this.showPgnSheet = false;
                })
            }
            .width('100%')

            Scroll() {
              Text(this.pgnPreviewText)
                .fontSize(11.5)
                .fontColor(this.t().inkPrimary)
                .lineHeight(18)
                .width('100%')
                .copyOption(CopyOptions.LocalDevice)
            }
            .width('100%')
            .height(176)
            .padding(12)
            .borderRadius(14)
            .backgroundColor(this.t().segmentTrackBg)
            .scrollBar(BarState.Off)

            if (this.pgnFeedbackText.length > 0) {
              Text(this.pgnFeedbackText)
                .fontSize(11.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.t().isDark ? this.t().accent : this.t().accentDeep)
                .width('100%')
                .textAlign(TextAlign.Center)
            }

            Row({ space: 8 }) {
              Row() {
                SpringPillButton({
                  label: '复制 PGN',
                  styleVariant: 'primary',
                  btnHeight: 44,
                  fontSizeVp: 13,
                  themeMode: this.themeMode,
                  onAction: () => {
                    this.handleCopyPgn();
                  }
                })
              }
              .layoutWeight(1)

              Row() {
                SpringPillButton({
                  label: '保存 .pgn',
                  styleVariant: 'subtle',
                  btnHeight: 44,
                  fontSizeVp: 13,
                  themeMode: this.themeMode,
                  onAction: () => {
                    this.handleSavePgnFile();
                  }
                })
              }
              .layoutWeight(1)

              Row() {
                SpringPillButton({
                  label: '系统分享',
                  styleVariant: 'glass',
                  btnHeight: 44,
                  fontSizeVp: 13,
                  themeMode: this.themeMode,
                  onAction: () => {
                    this.handleSharePgn();
                  }
                })
              }
              .layoutWeight(1)
            }
            .width('100%')
          }
          .width('100%')
        }
      }
      .width('90%')
      .constraintSize({ maxWidth: 400 })
    }
    .width('100%')
    .height('100%')
  }

  // =========================================================================
  // 液态玻璃弹层 7：赛后全盘分析报告（白/黑准确率 + 着法分级统计 + 一键跳转关键失误）
  // =========================================================================
  @Builder
  AnalysisSummaryGlassOverlay() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.t().scrimColor)
        .onClick(() => {
          this.showAnalysisSummarySheet = false;
        })

      if (this.analysisReport) {
        Column() {
          LiquidGlassCard({
            themeMode: this.themeMode,
            cardRadius: AtelierMetrics.SHEET_RADIUS,
            padH: 22,
            padV: 22,
            isSheet: true
          }) {
            Scroll() {
              Column({ space: 12 }) {
              Row() {
                Column({ space: 2 }) {
                  Text('POST-GAME ANALYSIS')
                    .fontSize(10.5)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.t().accent)
                    .letterSpacing(2.0)
                  Text('赛后全盘分析')
                    .fontSize(19)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.t().inkPrimary)
                }
                .alignItems(HorizontalAlign.Start)

                Blank()

                Text('✕')
                  .fontSize(16)
                  .fontColor(this.t().inkMuted)
                  .padding(8)
                  .onClick(() => {
                    this.showAnalysisSummarySheet = false;
                  })
              }
              .width('100%')

              // 白方 vs 黑方准确率大字卡片
              Row({ space: 10 }) {
                Column({ space: 2 }) {
                  Text('白方准确率')
                    .fontSize(11)
                    .fontColor(this.t().inkMuted)
                  Text(`${this.analysisReport.whiteStats.accuracy.toFixed(1)}%`)
                    .fontSize(26)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.t().isDark ? this.t().accent : this.t().accentDeep)
                  Text(`好棋 ${this.analysisReport.whiteStats.brilliant + this.analysisReport.whiteStats.best} · 失误 ${this.analysisReport.whiteStats.mistake + this.analysisReport.whiteStats.blunder}`)
                    .fontSize(10.5)
                    .fontColor(this.t().inkMuted)
                }
                .layoutWeight(1)
                .padding({ top: 10, bottom: 10 })
                .borderRadius(14)
                .backgroundColor(this.t().segmentTrackBg)

                Column({ space: 2 }) {
                  Text('黑方准确率')
                    .fontSize(11)
                    .fontColor(this.t().inkMuted)
                  Text(`${this.analysisReport.blackStats.accuracy.toFixed(1)}%`)
                    .fontSize(26)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.t().inkPrimary)
                  Text(`好棋 ${this.analysisReport.blackStats.brilliant + this.analysisReport.blackStats.best} · 失误 ${this.analysisReport.blackStats.mistake + this.analysisReport.blackStats.blunder}`)
                    .fontSize(10.5)
                    .fontColor(this.t().inkMuted)
                }
                .layoutWeight(1)
                .padding({ top: 10, bottom: 10 })
                .borderRadius(14)
                .backgroundColor(this.t().segmentTrackBg)
              }
              .width('100%')

              // 高精度逐手胜势走势图（独立 CanvasRenderingContext2D，避免与终局卡共用上下文导致空白）
              Canvas(this.analysisSparklineCtx)
                .width('100%')
                .height(60)
                .borderRadius(12)
                .backgroundColor(this.t().segmentTrackBg)
                .onReady(() => {
                  this.drawEvalSparkline(this.analysisSparklineCtx);
                })
                .onAreaChange(() => {
                  this.drawEvalSparkline(this.analysisSparklineCtx);
                })

              // 逐手标注滚动清单（轻触任一步直达复盘并展示引擎推荐箭头）
              List({ space: 6 }) {
                ForEach(this.analysisReport.moves, (item: AnalyzedMoveItem) => {
                  ListItem() {
                    Row({ space: 8 }) {
                      Text(`${item.moveNumber}${item.color === 'w' ? '.' : '...'}`)
                        .fontSize(11)
                        .fontColor(this.t().inkSubtle)
                        .width(34)

                      Text(`${item.san}${item.badge}`)
                        .fontSize(12.5)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(this.getAnalysisColorForQuality(item.quality))
                        .width(62)

                      Text(item.label)
                        .fontSize(11.5)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.getAnalysisColorForQuality(item.quality))

                      Blank()

                      if (
                        item.bestSan.length > 0 &&
                        item.bestSan !== item.san &&
                        (item.quality === 'inaccuracy' || item.quality === 'mistake' || item.quality === 'blunder')
                      ) {
                        Text(`荐 ${item.bestSan}`)
                          .fontSize(11)
                          .fontColor(this.t().isDark ? this.t().accent : this.t().accentDeep)
                      } else {
                        Text(`${item.accuracy.toFixed(0)}%`)
                          .fontSize(11)
                          .fontColor(this.t().inkSubtle)
                      }
                    }
                    .width('100%')
                    .height(34)
                    .padding({ left: 10, right: 10 })
                    .borderRadius(10)
                    .backgroundColor(this.t().chipIdleBg)
                    .onClick(() => {
                      feedbackService.tap();
                      // 跳至失误前一步以直接看到棋盘上的推荐箭头，好棋则跳至落子后盘面
                      const jumpPly = (item.quality === 'inaccuracy' || item.quality === 'mistake' || item.quality === 'blunder')
                        ? Math.max(0, item.ply - 1)
                        : item.ply;
                      this.enterReplayAt(jumpPly);
                    })
                  }
                }, (item: AnalyzedMoveItem) => `an_${item.ply}_${item.uci}`)
              }
              .width('100%')
              .height(170)
              .scrollBar(BarState.Off)

              Row({ space: 10 }) {
                Row() {
                  SpringPillButton({
                    label: '进入逐手复盘',
                    styleVariant: 'primary',
                    btnHeight: 44,
                    fontSizeVp: 13.5,
                    themeMode: this.themeMode,
                    onAction: () => {
                      this.enterReplayAt(this.turningPointPly > 0 ? Math.max(0, this.turningPointPly - 1) : 0);
                    }
                  })
                }
                .layoutWeight(1)

                Row() {
                  SpringPillButton({
                    label: '⎘ 导出 PGN',
                    styleVariant: 'subtle',
                    btnHeight: 44,
                    fontSizeVp: 13.5,
                    themeMode: this.themeMode,
                    onAction: () => {
                      this.showAnalysisSummarySheet = false;
                      this.openPgnExportSheet();
                    }
                  })
                }
                .layoutWeight(1)
              }
              .width('100%')
              }
              .width('100%')
            }
            .width('100%')
            .constraintSize({ maxHeight: '80%' })
            .scrollBar(BarState.Off)
            .edgeEffect(EdgeEffect.Spring)
          }
        }
        .width('90%')
        .constraintSize({ maxWidth: 410 })
      }
    }
    .width('100%')
    .height('100%')
  }

  /**
   * 系统返回手势：严格按照视觉层叠从顶到底依次关闭浮层，其次退出复盘或从对弈返回首页
   */
  onBackPress(): boolean {
    if (this.showLaunchSplash) {
      this.isMainStageMounted = true;
      this.showLaunchSplash = false;
      this.isSplashRevealing = false;
      this.lastClockTickMs = Date.now();
      this.syncStatusBarColor();
      return true;
    }
    if (this.showOnlineLobby) {
      this.closeOnlineLobby();
      return true;
    }
    if (this.showLanLobby) {
      this.closeLanLobby();
      return true;
    }
    if (this.showPuzzleBrowser) {
      this.showPuzzleBrowser = false;
      return true;
    }
    if (this.showSettingsPage) {
      this.showSettingsPage = false;
      return true;
    }
    if (this.showLanRematchDialog) {
      this.respondLanRematch(false);
      return true;
    }
    if (this.showResultSheet) {
      this.showResultSheet = false;
      return true;
    }
    if (this.showSettingsSheet) {
      this.showSettingsSheet = false;
      return true;
    }
    if (this.showAnalysisSummarySheet) {
      this.showAnalysisSummarySheet = false;
      return true;
    }
    if (this.showPgnSheet) {
      this.showPgnSheet = false;
      return true;
    }
    if (this.showDrawOfferDialog) {
      this.declineDrawOffer();
      return true;
    }
    if (this.showMatchActionsSheet) {
      this.showMatchActionsSheet = false;
      return true;
    }
    if (this.pendingPromotionMoves.length > 0) {
      this.pendingPromotionMoves = [];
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
