/**
 * Atelier Chess（格弈）主页面
 * 双主题体系：
 * - 晴澜（Light · Cerulean Silk）：蔚蓝/冰青/柔紫流动丝绸海浪 + 浅色晶透液态玻璃
 * - 影金（Dark · Midnight Gold）：Cinematic 电影暗场暖金极光丝浪 + 暗场高通透液态玻璃
 * 核心能力：原生 Stockfish 11 C++ 引擎人机对弈 + 同机双人面对面 180° 对弈 + GPU 零卡顿落盘动画 + 弹簧滑动交互。
 */
import { curves, display, uiMaterial, window } from '@kit.ArkUI';
import { ChessBoardCanvas } from '../components/ChessBoardCanvas';
import { CinematicBackdrop } from '../components/CinematicBackdrop';
import {
  CinematicGoldButton,
  FloatingLiquidGlassDock,
  GlassDockAction,
  LiquidGlassCard,
  LiquidGlassPillButton
} from '../components/LiquidGlassDock';
import {
  LiquidGlassToggle,
  LiquidSlidingChipBar,
  LiquidSlidingSegment,
  SpringPillButton
} from '../components/SpringControls';
import { ChessEngine } from '../engine/ChessEngine';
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
  TabletopOrientation
} from '../engine/ChessTypes';
import { stockfishService } from '../engine/StockfishService';
import {
  AtelierMetrics,
  AtelierThemeColors,
  buildHarmonyLiquidGlass,
  getAtelierTheme,
  GLASS_SATURATION,
  glassBlurRadius,
  glassBrightness,
  glassLensStops,
  ThemeMode
} from '../model/AtelierTheme';
import { feedbackService } from '../service/FeedbackService';

type ScreenView = 'home' | 'game';

interface PromotionChoice {
  kind: PieceKind;
  zhLabel: string;
  enCode: string;
  glyphWhite: string;
  glyphBlack: string;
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
  // 振动 / 音效开关（由 FeedbackService 持久化并同步到 AppStorage）
  @StorageProp('hapticEnabled') hapticEnabled: boolean = true;
  @StorageProp('soundEnabled') soundEnabled: boolean = true;

  // 双主题与页面导航状态
  @State private themeMode: ThemeMode = 'light';
  @State private currentScreen: ScreenView = 'home';
  @State private gameMode: GameMode = 'ai';
  @State private selectedDifficultyIdx: number = 2; // 默认俱乐部
  @State private humanColor: PieceColor = 'w';
  @State private tabletopOrientation: TabletopOrientation = 'face_to_face';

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

  // Stockfish 引擎异步状态
  @State private isAiThinking: boolean = false;
  @State private isHintLoading: boolean = false;
  @State private evalLabel: string = '0.0';
  @State private evalWhiteRatio: number = 0.5;
  @State private evalDepth: number = 0;
  private searchToken: number = 0;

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
  private readonly sideLabels: string[] = ['执白', '执黑'];
  private readonly modeLabels: string[] = ['人机 Stockfish', '同机双人 2P'];
  private readonly themeLabels: string[] = ['☼ 晴澜浅色', '☾ 影金暗色'];

  // 响应式棋盘尺寸
  @State private boardSizeVp: number = 344;
  private moveListScroller: Scroller = new Scroller();

  private t(): AtelierThemeColors {
    return getAtelierTheme(this.themeMode);
  }

  private getCardGlassMaterial(): uiMaterial.ImmersiveMaterial | undefined {
    const theme = this.t();
    return buildHarmonyLiquidGlass(
      uiMaterial.ImmersiveStyle.ULTRA_THIN,
      theme.glassClearFill,
      theme.glassLightFeedback,
      false
    );
  }

  private getSheetGlassMaterial(): uiMaterial.ImmersiveMaterial | undefined {
    const theme = this.t();
    return buildHarmonyLiquidGlass(
      uiMaterial.ImmersiveStyle.ULTRA_THIN,
      theme.glassSheetFill,
      theme.glassLightFeedback,
      false
    );
  }

  aboutToAppear(): void {
    this.computeBoardSize();
    this.syncFromEngine();
    this.syncStatusBarColor();
    stockfishService.ensureInitialized();
  }

  private syncStatusBarColor(): void {
    // 晴澜浅色全局明亮底 → 深色状态栏文字；影金暗色 → 暖白文字
    const contentColor = this.themeMode === 'dark' ? '#F3EFE8' : '#0E2440';
    try {
      const hostCtx = this.getUIContext().getHostContext();
      if (hostCtx) {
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

    if (this.gameStatus === 'check' || this.gameStatus === 'checkmate') {
      this.checkedKingSquare = this.engine.findKing(this.currentTurn);
    } else {
      this.checkedKingSquare = undefined;
    }

    if (this.engine.isGameOver()) {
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
    this.searchToken++;
    stockfishService.stopSearch();
    stockfishService.startNewGame();

    this.gameMode = mode;
    this.engine.reset();
    this.selectedSquare = undefined;
    this.legalTargets = [];
    this.hintMove = undefined;
    this.pendingPromotionMoves = [];
    if (!keepSettingsOpen) {
      this.showSettingsSheet = false;
    }
    this.showResultSheet = false;
    this.isAiThinking = false;
    this.isHintLoading = false;
    this.evalLabel = '0.0';
    this.evalWhiteRatio = 0.5;
    this.evalDepth = 0;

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
    this.isAiThinking = false;
    this.isHintLoading = false;
    this.showSettingsSheet = false;
    this.showResultSheet = false;
    this.pendingPromotionMoves = [];
    this.currentScreen = 'home';
    this.syncStatusBarColor();
  }

  private handleSquareTap(row: number, col: number): void {
    if (this.engine.isGameOver() || this.pendingPromotionMoves.length > 0) {
      return;
    }
    if (this.gameMode === 'ai' && (this.isAiThinking || this.currentTurn !== this.humanColor)) {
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
    this.selectedSquare = undefined;
    this.legalTargets = [];
    this.hintMove = undefined;
    this.engine.makeMove(move);
    this.moveAnimSeq++;
    this.syncFromEngine();

    if (this.gameMode === 'ai' && !this.engine.isGameOver() && this.engine.getTurn() !== this.humanColor) {
      this.triggerAiMove(480);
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
        this.evalWhiteRatio = res.evalWhiteAdvantageRatio;
        this.evalDepth = res.depth;

        const legalMove = this.engine.findLegalMoveByUci(res.bestMoveUci);
        if (legalMove) {
          this.engine.makeMove(legalMove);
          this.moveAnimSeq++;
          this.syncFromEngine();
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
    if (actionId === 'undo') {
      this.handleUndo();
    } else if (actionId === 'hint') {
      this.requestHint();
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
    const canUndo = this.engine.canUndo() && !this.isHintLoading;
    if (this.gameMode === 'ai') {
      return [
        { id: 'undo', symbol: '↶', label: '悔棋', disabled: !canUndo },
        {
          id: 'hint',
          symbol: this.isHintLoading ? '◌' : '✦',
          label: this.isHintLoading ? '推演中' : '提示',
          active: this.hintMove !== undefined,
          disabled: this.isAiThinking || this.engine.isGameOver()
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
        return this.currentTurn === 'w' ? '白方行棋' : '黑方行棋';
    }
  }

  private getGameOverHeadline(): string {
    if (this.gameStatus === 'checkmate') {
      return this.currentTurn === 'w' ? '黑方胜出' : '白方胜出';
    }
    return '平局和棋';
  }

  private getGameOverSubtitle(): string {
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
    if (this.gameMode === 'ai') {
      if (sideColor !== this.humanColor) {
        return `Stockfish · ${this.getCurrentPreset().label}`;
      }
      return sideColor === 'w' ? '你 · 执白' : '你 · 执黑';
    }
    return sideColor === 'w' ? '白方 · Player 1' : '黑方 · Player 2';
  }

  build() {
    Stack() {
      // 全屏 GPU 合成流动海浪丝绸光影背景（零卡顿、随双主题实时变化）
      CinematicBackdrop({
        variant: this.currentScreen,
        themeMode: this.themeMode
      })

      if (this.currentScreen === 'home') {
        Column() {
          this.CinematicHomeView()
        }
        .width('100%')
        .height('100%')
        .transition(
          TransitionEffect.OPACITY.animation({ duration: 300, curve: Curve.EaseInOut })
        )
      } else {
        Column() {
          this.CinematicArenaView()
        }
        .width('100%')
        .height('100%')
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
      // 顶部栏：左侧 SCENE 01 场景编号 + 右侧一键深浅双主题液态玻璃胶囊
      Row() {
        Text('SCENE 01')
          .fontSize(11)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.t().heroTagColor)
          .letterSpacing(2.6)

        Blank()

        // 深浅双主题一键切换液态玻璃胶囊（弹簧按压手感）
        Row({ space: 6 }) {
          Text(this.themeMode === 'light' ? '☼' : '☾')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.t().accent)
          Text(this.themeMode === 'light' ? '晴澜' : '影金')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.t().inkPrimary)
            .letterSpacing(0.8)
        }
        .height(34)
        .padding({ left: 13, right: 14 })
        .borderRadius(AtelierMetrics.PILL_RADIUS)
        .backgroundEffect({
          radius: glassBlurRadius(false),
          saturation: GLASS_SATURATION,
          brightness: glassBrightness(this.t()),
          color: this.themeBtnPressed ? this.t().glassClearPressed : this.t().glassClearFill
        })
        .linearGradient({ angle: 180, colors: glassLensStops(this.t()) })
        .border({
          width: { top: 1.2, bottom: 0.9, left: 0.8, right: 0.8 },
          color: {
            top: this.t().glassRimTop,
            bottom: this.t().glassRimBottom,
            left: this.t().glassRimSide,
            right: this.t().glassRimSide
          }
        })
        .shadow({ radius: 16, color: this.t().pillGlassShadow, offsetX: 0, offsetY: 5 })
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

        // 设置入口（液态玻璃圆形按钮）
        Stack({ alignContent: Alignment.Center }) {
          Text('⚙')
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.t().inkPrimary)
        }
        .width(34)
        .height(34)
        .margin({ left: 8 })
        .borderRadius(AtelierMetrics.PILL_RADIUS)
        .backgroundEffect({
          radius: glassBlurRadius(false),
          saturation: GLASS_SATURATION,
          brightness: glassBrightness(this.t()),
          color: this.gearBtnPressed ? this.t().glassClearPressed : this.t().glassClearFill
        })
        .linearGradient({ angle: 180, colors: glassLensStops(this.t()) })
        .border({
          width: { top: 1.2, bottom: 0.9, left: 0.8, right: 0.8 },
          color: {
            top: this.t().glassRimTop,
            bottom: this.t().glassRimBottom,
            left: this.t().glassRimSide,
            right: this.t().glassRimSide
          }
        })
        .shadow({ radius: 16, color: this.t().pillGlassShadow, offsetX: 0, offsetY: 5 })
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
      .padding({ left: 28, right: 22, top: this.getTopSafeVp() + 24 })

      // 首页主标题区（晴澜态为锁屏灵感冰青微光白字，影金态为电影暖白字）
      Column({ space: 10 }) {
        Text('Atelier\nChess')
          .fontSize(50)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.t().heroTitleColor)
          .lineHeight(52)
          .letterSpacing(-1.2)
          .textShadow(
            this.themeMode === 'light'
              ? { radius: 18, color: 'rgba(58, 134, 244, 0.16)', offsetX: 0, offsetY: 4 }
              : { radius: 0, color: Color.Transparent, offsetX: 0, offsetY: 0 }
          )

        Text('纯粹对弈')
          .fontSize(14)
          .fontWeight(FontWeight.Regular)
          .fontColor(this.t().heroSubtitleColor)
          .letterSpacing(2.2)
          .margin({ top: 4 })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 28, right: 28, top: 12 })

      Blank()

      // 底部悬浮控制群（漂浮在丝绸海浪波峰之上）
      Column({ space: 14 }) {
        // 1. 高通透液态玻璃设置卡片
        Stack({ alignContent: Alignment.Top }) {
          Column({ space: 12 }) {
            Row() {
              Text('STOCKFISH 11')
                .fontSize(10.5)
                .fontWeight(FontWeight.Bold)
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
              barHeight: 36,
              themeMode: this.themeMode,
              onSelect: (idx: number) => {
                this.selectedDifficultyIdx = idx;
              }
            })
          }
          .width('100%')
          .padding({ left: 18, right: 18, top: 14, bottom: 14 })
          .borderRadius(22)
          .backgroundEffect({
            radius: glassBlurRadius(false),
            saturation: GLASS_SATURATION,
            brightness: glassBrightness(this.t()),
            color: this.t().glassClearFill
          })
          .systemMaterial(this.getCardGlassMaterial())
          .linearGradient({
            angle: 180,
            colors: glassLensStops(this.t())
          })
          .border({
            width: { top: 1.3, bottom: 0.9, left: 0.9, right: 0.9 },
            color: {
              top: this.t().glassRimTop,
              bottom: this.t().glassRimBottom,
              left: this.t().glassRimSide,
              right: this.t().glassRimSide
            }
          })
          .shadow({ radius: 28, color: this.t().glassShadow, offsetX: 0, offsetY: 12 })

          Row()
            .width('56%')
            .height(1.1)
            .linearGradient({
              angle: 90,
              colors: [
                ['rgba(255, 255, 255, 0.0)', 0.0],
                [this.t().glassSpecularPeak, 0.5],
                ['rgba(255, 255, 255, 0.0)', 1.0]
              ]
            })
            .margin({ top: 0.8 })
            .hitTestBehavior(HitTestMode.None)
        }
        .width('100%')

        // 2. 主行动按钮（人机对弈）
        CinematicGoldButton({
          icon: '▸',
          label: '人机对弈',
          subLabel: `Stockfish 11 · ${this.getCurrentPreset().label} (${this.getCurrentPreset().eloTag})`,
          themeMode: this.themeMode,
          onAction: () => {
            this.startMatch('ai');
          }
        })

        // 3. 次级行动按钮（同机双人面对面）
        LiquidGlassPillButton({
          icon: '⇅',
          label: '同机双人对弈',
          subLabel: '一台手机面对面 · 黑棋自动 180° 倒置',
          themeMode: this.themeMode,
          onAction: () => {
            this.tabletopOrientation = 'face_to_face';
            this.startMatch('local');
          }
        })

        Text('FIDE FULL RULES  ·  NATIVE C++ NAPI')
          .fontSize(10)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.t().inkSubtle)
          .letterSpacing(1.8)
          .width('100%')
          .textAlign(TextAlign.Center)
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
          Text('←')
            .fontSize(18)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.t().inkPrimary)
        }
        .width(40)
        .height(40)
        .borderRadius(AtelierMetrics.PILL_RADIUS)
        .backgroundEffect({
          radius: glassBlurRadius(false),
          saturation: GLASS_SATURATION,
          brightness: glassBrightness(this.t()),
          color: this.backBtnPressed ? this.t().glassClearPressed : this.t().glassClearFill
        })
        .linearGradient({ angle: 180, colors: glassLensStops(this.t()) })
        .border({
          width: { top: 1.2, bottom: 0.8, left: 0.8, right: 0.8 },
          color: {
            top: this.t().glassRimTop,
            bottom: this.t().glassRimBottom,
            left: this.t().glassRimSide,
            right: this.t().glassRimSide
          }
        })
        .shadow({ radius: 14, color: this.t().pillGlassShadow, offsetX: 0, offsetY: 4 })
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
            this.gameMode === 'ai'
              ? `STOCKFISH · ${this.getCurrentPreset().label}`
              : (this.tabletopOrientation === 'face_to_face' ? 'TABLETOP · 面对面 180°' : 'TABLETOP · 经典同向')
          )
            .fontSize(10)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.t().accent)
            .letterSpacing(1.6)

          Text(this.getStatusSubtitle())
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(
              (this.gameStatus === 'check' || this.gameStatus === 'checkmate')
                ? this.t().checkStamp
                : this.t().inkPrimary
            )
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Center)

        Row({ space: 4 }) {
          Text(this.gameMode === 'ai' ? this.evalLabel : `#${this.moveNumber}`)
            .fontSize(12.5)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.t().isDark ? this.t().accent : this.t().accentDeep)
        }
        .height(34)
        .padding({ left: 12, right: 12 })
        .borderRadius(AtelierMetrics.PILL_RADIUS)
        .backgroundEffect({
          radius: glassBlurRadius(false),
          saturation: GLASS_SATURATION,
          brightness: glassBrightness(this.t()),
          color: this.t().glassClearFill
        })
        .linearGradient({ angle: 180, colors: glassLensStops(this.t()) })
        .border({
          width: { top: 1.2, bottom: 0.8, left: 0.8, right: 0.8 },
          color: {
            top: this.t().glassRimTop,
            bottom: this.t().glassRimBottom,
            left: this.t().glassRimSide,
            right: this.t().glassRimSide
          }
        })
        .shadow({ radius: 14, color: this.t().pillGlassShadow, offsetX: 0, offsetY: 4 })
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

      // 4. 悬空圆角双主题棋盘
      ChessBoardCanvas({
        boardVersion: this.boardVersion,
        moveAnimSeq: this.moveAnimSeq,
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

      // 6. 横向 SAN 记谱流（高通透液态玻璃胶囊）
      Row() {
        if (this.moveHistory.length === 0) {
          Text('轻触棋子开始对弈')
            .fontSize(11.5)
            .fontColor(this.t().inkSubtle)
            .letterSpacing(1.2)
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
                    .fontWeight(idx === this.moveHistory.length - 1 ? FontWeight.Bold : FontWeight.Regular)
                    .fontColor(
                      idx === this.moveHistory.length - 1
                        ? (this.t().isDark ? this.t().accent : this.t().accentDeep)
                        : this.t().inkPrimary
                    )
                    .backgroundColor(
                      idx === this.moveHistory.length - 1
                        ? this.t().accentSoftFill
                        : Color.Transparent
                    )
                    .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                    .borderRadius(AtelierMetrics.PILL_RADIUS)
                }
                .height(28)
                .alignItems(VerticalAlign.Center)
              }
            }, (rec: MoveRecord, idx: number) => `${this.themeMode}_${idx}_${rec.uci}`)
          }
          .listDirection(Axis.Horizontal)
          .scrollBar(BarState.Off)
          .width('100%')
          .height(28)
        }
      }
      .width(this.boardSizeVp)
      .height(36)
      .padding({ left: 12, right: 12 })
      .borderRadius(AtelierMetrics.PILL_RADIUS)
      .backgroundEffect({
        radius: glassBlurRadius(false),
        saturation: GLASS_SATURATION,
        brightness: glassBrightness(this.t()),
        color: this.t().glassClearFill
      })
      .linearGradient({ angle: 180, colors: glassLensStops(this.t()) })
      .border({
        width: { top: 1.0, bottom: 0.7, left: 0.7, right: 0.7 },
        color: {
          top: this.t().glassRimTop,
          bottom: this.t().glassRimBottom,
          left: this.t().glassRimSide,
          right: this.t().glassRimSide
        }
      })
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

      if (this.gameMode === 'ai' && this.isAiSide(this.getStripColor(isTopStrip)) && this.evalDepth > 0) {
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

      Stack({ alignContent: Alignment.Top }) {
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
        .padding(22)
        .borderRadius(AtelierMetrics.SHEET_RADIUS)
        .backgroundEffect({
          radius: glassBlurRadius(true),
          saturation: GLASS_SATURATION,
          brightness: glassBrightness(this.t()),
          color: this.t().glassSheetFill
        })
        .systemMaterial(this.getSheetGlassMaterial())
        .linearGradient({ angle: 180, colors: glassLensStops(this.t()) })
        .border({
          width: { top: 1.4, bottom: 0.9, left: 0.9, right: 0.9 },
          color: {
            top: this.t().glassRimTop,
            bottom: this.t().glassRimBottom,
            left: this.t().glassRimSide,
            right: this.t().glassRimSide
          }
        })
        .shadow({ radius: 40, color: this.t().glassShadow, offsetX: 0, offsetY: 16 })

        Row()
          .width('52%')
          .height(1.2)
          .linearGradient({
            angle: 90,
            colors: [
              ['rgba(255, 255, 255, 0.0)', 0.0],
              [this.t().glassSpecularPeak, 0.5],
              ['rgba(255, 255, 255, 0.0)', 1.0]
            ]
          })
          .margin({ top: 0.8 })
          .hitTestBehavior(HitTestMode.None)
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
  // 双主题液态玻璃弹层 2：局内设定面板（含一键切换晴澜/影金主题）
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

      Stack({ alignContent: Alignment.Top }) {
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

          // 深浅双主题一键切换（实时热切整套配色、棋盘与海浪）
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

          // 模式丝滑滑动分段器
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
        .padding({ left: 22, right: 22, top: 14, bottom: 24 })
        .borderRadius(AtelierMetrics.SHEET_RADIUS)
        .backgroundEffect({
          radius: glassBlurRadius(true),
          saturation: GLASS_SATURATION,
          brightness: glassBrightness(this.t()),
          color: this.t().glassSheetFill
        })
        .systemMaterial(this.getSheetGlassMaterial())
        .linearGradient({
          angle: 180,
          colors: glassLensStops(this.t())
        })
        .border({
          width: { top: 1.4, bottom: 0.9, left: 0.9, right: 0.9 },
          color: {
            top: this.t().glassRimTop,
            bottom: this.t().glassRimBottom,
            left: this.t().glassRimSide,
            right: this.t().glassRimSide
          }
        })
        .shadow({ radius: 42, color: this.t().glassShadow, offsetX: 0, offsetY: -8 })
        .animation({ curve: curves.springMotion(0.36, 0.84) })

        Row()
          .width('56%')
          .height(1.2)
          .linearGradient({
            angle: 90,
            colors: [
              ['rgba(255, 255, 255, 0.0)', 0.0],
              [this.t().glassSpecularPeak, 0.5],
              ['rgba(255, 255, 255, 0.0)', 1.0]
            ]
          })
          .margin({ top: 0.8 })
          .hitTestBehavior(HitTestMode.None)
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

      Stack({ alignContent: Alignment.Top }) {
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
            .margin({ bottom: 8 })

          CinematicGoldButton({
            icon: '↻',
            label: '再来一局',
            themeMode: this.themeMode,
            onAction: () => {
              this.startMatch(this.gameMode);
            }
          })

          SpringPillButton({
            label: '返回首页',
            styleVariant: 'glass',
            btnHeight: 48,
            fontSizeVp: 14,
            themeMode: this.themeMode,
            onAction: () => {
              this.returnHome();
            }
          })
        }
        .width('100%')
        .padding(26)
        .alignItems(HorizontalAlign.Center)
        .borderRadius(AtelierMetrics.SHEET_RADIUS)
        .backgroundEffect({
          radius: glassBlurRadius(true),
          saturation: GLASS_SATURATION,
          brightness: glassBrightness(this.t()),
          color: this.t().glassSheetFill
        })
        .systemMaterial(this.getSheetGlassMaterial())
        .linearGradient({ angle: 180, colors: glassLensStops(this.t()) })
        .border({
          width: { top: 1.4, bottom: 0.9, left: 0.9, right: 0.9 },
          color: {
            top: this.t().glassRimTop,
            bottom: this.t().glassRimBottom,
            left: this.t().glassRimSide,
            right: this.t().glassRimSide
          }
        })
        .shadow({ radius: 42, color: this.t().glassShadow, offsetX: 0, offsetY: 16 })

        Row()
          .width('56%')
          .height(1.2)
          .linearGradient({
            angle: 90,
            colors: [
              ['rgba(255, 255, 255, 0.0)', 0.0],
              [this.t().glassSpecularPeak, 0.5],
              ['rgba(255, 255, 255, 0.0)', 1.0]
            ]
          })
          .margin({ top: 0.8 })
          .hitTestBehavior(HitTestMode.None)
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
      CinematicBackdrop({
        variant: 'game',
        themeMode: this.themeMode
      })

      Scroll() {
        Column({ space: 12 }) {
          // 顶部导航：返回 + 标题
          Row({ space: 14 }) {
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
              radius: glassBlurRadius(false),
              saturation: GLASS_SATURATION,
              brightness: glassBrightness(this.t()),
              color: this.settingsBackPressed ? this.t().glassClearPressed : this.t().glassClearFill
            })
            .linearGradient({ angle: 180, colors: glassLensStops(this.t()) })
            .border({
              width: { top: 1.2, bottom: 0.9, left: 0.8, right: 0.8 },
              color: {
                top: this.t().glassRimTop,
                bottom: this.t().glassRimBottom,
                left: this.t().glassRimSide,
                right: this.t().glassRimSide
              }
            })
            .shadow({ radius: 14, color: this.t().pillGlassShadow, offsetX: 0, offsetY: 4 })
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

          // 分组一：触感与声音
          this.SettingsSectionLabel('触感与声音  ·  HAPTICS & SOUND')
          LiquidGlassCard({ themeMode: this.themeMode }) {
            this.SettingsToggleRow('haptic')
            Divider()
              .strokeWidth(0.6)
              .color(this.t().isDark ? 'rgba(255, 255, 255, 0.08)' : 'rgba(30, 80, 150, 0.08)')
            this.SettingsToggleRow('sound')
            Divider()
              .strokeWidth(0.6)
              .color(this.t().isDark ? 'rgba(255, 255, 255, 0.08)' : 'rgba(30, 80, 150, 0.08)')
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
              Text(this.themeMode === 'light' ? '晴澜 · 珍珠白与晨光蓝的明亮通透' : '影金 · 电影暗场与暖金流光')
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
    .backgroundColor(this.t().canvasBg)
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
   * 设置开关行（kind: 'haptic' | 'sound'），直接读取组件状态以保证响应式刷新
   */
  @Builder
  SettingsToggleRow(kind: string) {
    Row({ space: 14 }) {
      Stack({ alignContent: Alignment.Center }) {
        Text(kind === 'haptic' ? '≈' : '♪')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.t().isDark ? this.t().accent : this.t().accentDeep)
      }
      .width(36)
      .height(36)
      .borderRadius(12)
      .backgroundColor(this.t().accentSoftFill)

      Column({ space: 2 }) {
        Text(kind === 'haptic' ? '振动反馈' : '落子音效')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.t().inkPrimary)
        Text(kind === 'haptic' ? '按键轻触与棋子落盘时的细腻马达触感' : '棋子落到棋盘上清脆的“哒”声')
          .fontSize(11.5)
          .fontColor(this.t().inkMuted)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      LiquidGlassToggle({
        isOn: kind === 'haptic' ? this.hapticEnabled : this.soundEnabled,
        themeMode: this.themeMode,
        onToggle: (next: boolean) => {
          if (kind === 'haptic') {
            feedbackService.setHapticEnabled(next);
          } else {
            feedbackService.tap();
            feedbackService.setSoundEnabled(next);
          }
        }
      })
    }
    .width('100%')
    .height(68)
  }

  /**
   * 系统返回手势：优先关闭设置页/弹层，其次从对弈返回首页
   */
  onBackPress(): boolean {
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
    if (this.currentScreen === 'game') {
      this.returnHome();
      return true;
    }
    return false;
  }
}
