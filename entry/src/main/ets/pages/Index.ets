/**
 * Atelier Chess（格弈）主页面
 * 设计语言：SwissPoster（强网格/2px黑线/超大海报字） + Risograph（网点/套印标/双向硬阴影） + HarmonyOS Liquid Glass（底部悬浮胶囊与着墨磨砂弹层）
 * 核心功能：
 * 1. 人机对弈（内置原生编译 Stockfish 11 C++ 引擎，5 档棋力 + 实时局面评估 + 走法提示）
 * 2. 同机双人对弈（一台手机面对面下棋：黑方 HUD 与黑方棋子自动旋转 180°，支持随时切换经典同向）
 */
import { curves, display, uiMaterial } from '@kit.ArkUI';
import { ChessBoardCanvas } from '../components/ChessBoardCanvas';
import { FloatingLiquidGlassDock, GlassDockAction } from '../components/LiquidGlassDock';
import { HalftoneBed, RegistrationMark, RisoBlockButton } from '../components/RisoDecorations';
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
import { AtelierMetrics, AtelierPalette, buildHarmonyLiquidGlass } from '../model/AtelierTheme';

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

  // 页面导航与模式配置
  @State private currentScreen: ScreenView = 'home';
  @State private gameMode: GameMode = 'ai';
  @State private selectedDifficultyIdx: number = 2; // 默认 LV.03 俱乐部
  @State private humanColor: PieceColor = 'w';
  @State private tabletopOrientation: TabletopOrientation = 'face_to_face';

  // 棋局状态（驱动 Canvas 与 HUD 响应式刷新）
  private engine: ChessEngine = new ChessEngine();
  @State private boardVersion: number = 0;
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

  // 液态玻璃浮层状态
  @State private pendingPromotionMoves: ChessMove[] = [];
  @State private showSettingsSheet: boolean = false;
  @State private showResultSheet: boolean = false;

  // 响应式棋盘边长（vp）
  @State private boardSizeVp: number = 340;
  private moveListScroller: Scroller = new Scroller();

  // 鸿蒙原生着墨液态玻璃材质（用于弹层）
  private sheetGlassMaterial: uiMaterial.ImmersiveMaterial | undefined = buildHarmonyLiquidGlass(
    uiMaterial.ImmersiveStyle.REGULAR,
    AtelierPalette.GLASS_TINT_SHEET,
    false
  );

  aboutToAppear(): void {
    this.computeBoardSize();
    this.syncFromEngine();
    // 后台预热 Stockfish 原生查找表，确保首步零延迟
    stockfishService.ensureInitialized();
  }

  private computeBoardSize(): void {
    try {
      const disp = display.getDefaultDisplaySync();
      const uiCtx = this.getUIContext();
      const widthVp = uiCtx.px2vp(disp.width);
      const heightVp = uiCtx.px2vp(disp.height);
      const maxByWidth = widthVp - 20;
      const maxByHeight = heightVp - 340;
      const clamped = Math.max(260, Math.min(maxByWidth, maxByHeight, 410));
      this.boardSizeVp = Math.floor(clamped / 8) * 8;
    } catch (_err) {
      this.boardSizeVp = 336;
    }
  }

  private getTopSafeVp(): number {
    const vp = this.getUIContext().px2vp(this.topSafePx);
    return vp > 0 ? vp : 36;
  }

  private getBottomSafeVp(): number {
    const vp = this.getUIContext().px2vp(this.bottomSafePx);
    return vp > 0 ? vp : 16;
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

    // 记谱条自动滚至最新一步
    setTimeout(() => {
      try {
        this.moveListScroller.scrollEdge(Edge.End);
      } catch (_err) {
        // 忽略未挂载时的滚动
      }
    }, 40);
  }

  private startMatch(mode: GameMode): void {
    this.searchToken++;
    stockfishService.stopSearch();
    stockfishService.startNewGame();

    this.gameMode = mode;
    this.engine.reset();
    this.selectedSquare = undefined;
    this.legalTargets = [];
    this.hintMove = undefined;
    this.pendingPromotionMoves = [];
    this.showSettingsSheet = false;
    this.showResultSheet = false;
    this.isAiThinking = false;
    this.isHintLoading = false;
    this.evalLabel = '0.0';
    this.evalWhiteRatio = 0.5;
    this.evalDepth = 0;

    // 人机模式执黑自动翻转棋盘；同机双人默认白下黑上
    this.boardFlipped = (mode === 'ai' && this.humanColor === 'b');
    this.currentScreen = 'game';
    this.syncFromEngine();

    if (mode === 'ai' && this.humanColor === 'b') {
      this.triggerAiMove();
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
  }

  private handleSquareTap(row: number, col: number): void {
    if (this.engine.isGameOver() || this.pendingPromotionMoves.length > 0) {
      return;
    }
    if (this.gameMode === 'ai' && (this.isAiThinking || this.currentTurn !== this.humanColor)) {
      return;
    }

    // 若已选中棋子，先检查是否点击了合法目标格
    if (this.selectedSquare) {
      const matching = this.legalTargets.filter(
        (m: ChessMove) => m.toRow === row && m.toCol === col
      );
      if (matching.length > 0) {
        if (matching.length > 1 && matching[0].promotion) {
          // 触发兵升变着墨液态玻璃选择器
          this.pendingPromotionMoves = matching;
          return;
        }
        this.executePlayerMove(matching[0]);
        return;
      }
    }

    // 否则尝试选中当前行棋方的棋子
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
    this.syncFromEngine();

    if (this.gameMode === 'ai' && !this.engine.isGameOver() && this.engine.getTurn() !== this.humanColor) {
      this.triggerAiMove();
    }
  }

  private triggerAiMove(): void {
    const token = ++this.searchToken;
    const fen = this.engine.toFen();
    const preset = this.getCurrentPreset();
    this.isAiThinking = true;

    stockfishService.findBestMove(fen, preset).then((res) => {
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
        this.syncFromEngine();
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

    if (this.gameMode === 'ai') {
      // 人机模式回退至玩家回合（通常退 2 步；若正值 AI 思考则退 1 步）
      this.engine.undoMove();
      if (this.engine.canUndo() && this.engine.getTurn() !== this.humanColor) {
        this.engine.undoMove();
      }
      // 若执黑且已退回开局第 1 步，重新让白方 AI 开局
      this.syncFromEngine();
      if (this.engine.getTurn() !== this.humanColor && !this.engine.isGameOver()) {
        this.triggerAiMove();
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
          label: this.isHintLoading ? '计算中' : '提示',
          active: this.hintMove !== undefined,
          disabled: this.isAiThinking || this.engine.isGameOver()
        },
        { id: 'reset', symbol: '↻', label: '重开' },
        { id: 'settings', symbol: '⊞', label: '设定', active: this.showSettingsSheet }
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
      { id: 'settings', symbol: '⊞', label: '设定', active: this.showSettingsSheet }
    ];
  }

  private getStatusStampText(): string {
    if (this.isAiThinking) {
      return 'STOCKFISH 思考中…';
    }
    switch (this.gameStatus) {
      case 'checkmate':
        return this.currentTurn === 'w' ? '黑方将杀胜出' : '白方将杀胜出';
      case 'stalemate':
        return '逼和 · STALEMATE';
      case 'draw_fifty':
        return '50步和棋';
      case 'draw_insufficient':
        return '子力不足和棋';
      case 'draw_repetition':
        return '三次重复和棋';
      case 'check':
        return this.currentTurn === 'w' ? '白方被将军！' : '黑方被将军！';
      default:
        return this.currentTurn === 'w' ? '轮到白方行棋' : '轮到黑方行棋';
    }
  }

  private getGameOverHeadline(): string {
    if (this.gameStatus === 'checkmate') {
      return this.currentTurn === 'w' ? '黑方胜' : '白方胜';
    }
    return '和棋';
  }

  private getGameOverSubtitle(): string {
    switch (this.gameStatus) {
      case 'checkmate':
        return 'CHECKMATE · 将杀终局';
      case 'stalemate':
        return 'STALEMATE · 无子可动逼和';
      case 'draw_fifty':
        return '50-MOVE RULE · 五十回合规则和棋';
      case 'draw_insufficient':
        return 'INSUFFICIENT MATERIAL · 子力不足以将杀';
      case 'draw_repetition':
        return 'THREEFOLD REPETITION · 三次重复局面和棋';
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

  private formatMoveNumberPadded(): string {
    return this.moveNumber < 10 ? `0${this.moveNumber}` : `${this.moveNumber}`;
  }

  build() {
    Stack() {
      if (this.currentScreen === 'home') {
        this.PosterHomeView()
      } else {
        this.GameArenaView()
      }

      // 兵升变着墨液态玻璃弹层
      if (this.pendingPromotionMoves.length > 0) {
        this.PromotionGlassOverlay()
      }

      // 局内设定着墨液态玻璃弹层
      if (this.showSettingsSheet) {
        this.SettingsGlassOverlay()
      }

      // 终局瑞士海报 × 液态玻璃结算弹层
      if (this.showResultSheet) {
        this.ResultGlassOverlay()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(AtelierPalette.PAPER)
    .onAreaChange((_oldVal: Area, newVal: Area) => {
      const w = Number(newVal.width);
      const h = Number(newVal.height);
      if (w > 200 && h > 400) {
        const maxW = w - 20;
        const maxH = h - 340;
        const nextSize = Math.floor(Math.max(256, Math.min(maxW, maxH, 416)) / 8) * 8;
        if (Math.abs(nextSize - this.boardSizeVp) >= 8) {
          this.boardSizeVp = nextSize;
          this.boardVersion++;
        }
      }
    })
  }

  // =========================================================================
  // 视图一：SWISS POSTER × RISOGRAPH 扉页
  // =========================================================================
  @Builder
  PosterHomeView() {
    Scroll() {
      Column() {
        // 顶部状态栏安全区占位
        Row()
          .width('100%')
          .height(this.getTopSafeVp())
          .backgroundColor(AtelierPalette.PAPER)

        // 顶部瑞士印刷元信息条（2px 底部硬线）
        Row() {
          Row({ space: 6 }) {
            RegistrationMark({ markSize: 16 })
            Text('ED.01 · ATELIER')
              .fontSize(10.5)
              .fontWeight(FontWeight.Bolder)
              .fontColor(AtelierPalette.INK)
              .letterSpacing(1.0)
          }
          Blank()
          Text('2 INKS · COBALT + VIRIDIAN')
            .fontSize(9.5)
            .fontWeight(FontWeight.Bold)
            .fontColor(AtelierPalette.INK_MUTED)
            .letterSpacing(0.6)
        }
        .width('100%')
        .height(38)
        .padding({ left: 16, right: 16 })
        .border({
          width: { top: AtelierMetrics.RULE_WIDTH, bottom: AtelierMetrics.RULE_WIDTH },
          color: AtelierPalette.INK
        })

        // 英雄海报区：非对称 80/20 紧贴网格（左大字 + 网点底，右钴蓝纯色块）
        Row() {
          Stack({ alignContent: Alignment.TopStart }) {
            HalftoneBed({
              dotColor: 'rgba(18, 86, 168, 0.14)',
              pitch: 6.5,
              dotRadius: 1.0,
              angleDeg: 15
            })

            Column({ space: 6 }) {
              Text('ATELIER')
                .fontSize(54)
                .fontWeight(FontWeight.Bolder)
                .fontColor(AtelierPalette.INK)
                .lineHeight(48)
                .letterSpacing(-2.5)
              Text('CHESS.')
                .fontSize(54)
                .fontWeight(FontWeight.Bolder)
                .fontColor(AtelierPalette.COBALT)
                .lineHeight(48)
                .letterSpacing(-2.5)

              Row({ space: 8 }) {
                Text('格弈国际象棋')
                  .fontSize(14)
                  .fontWeight(FontWeight.Bolder)
                  .fontColor(AtelierPalette.PAPER_CARD)
                  .backgroundColor(AtelierPalette.VIRIDIAN)
                  .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                Text('STOCKFISH + 2P')
                  .fontSize(12)
                  .fontWeight(FontWeight.Bolder)
                  .fontColor(AtelierPalette.INK)
                  .letterSpacing(1.0)
              }
              .margin({ top: 10 })
            }
            .width('100%')
            .padding({ left: 16, right: 12, top: 20, bottom: 18 })
            .alignItems(HorizontalAlign.Start)
          }
          .layoutWeight(1)
          .height(178)

          // 右侧非对称钴蓝纯色块（瑞士海报 Color Field）
          Column() {
            Text('64')
              .fontSize(42)
              .fontWeight(FontWeight.Bolder)
              .fontColor(AtelierPalette.PAPER_CARD)
              .lineHeight(40)
              .letterSpacing(-2)
            Text('SQUARES')
              .fontSize(9)
              .fontWeight(FontWeight.Bolder)
              .fontColor(AtelierPalette.COBALT_MIST)
              .letterSpacing(1.2)
              .margin({ top: 4 })
            Blank()
            Text('FIDE\nSTD.')
              .fontSize(11)
              .fontWeight(FontWeight.Bolder)
              .fontColor(AtelierPalette.PAPER_CARD)
              .lineHeight(13)
              .textAlign(TextAlign.Start)
              .width('100%')
          }
          .width(84)
          .height(178)
          .padding({ left: 12, right: 10, top: 18, bottom: 16 })
          .backgroundColor(AtelierPalette.COBALT)
          .border({ width: { left: AtelierMetrics.RULE_WIDTH }, color: AtelierPalette.INK })
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .border({ width: { bottom: AtelierMetrics.RULE_WIDTH }, color: AtelierPalette.INK })

        // =============================================================
        // 模块 01：人机对弈（VS STOCKFISH 11）
        // =============================================================
        Column() {
          // 标题条（非对称序号块 + 模式说明）
          Row() {
            Text('01')
              .fontSize(34)
              .fontWeight(FontWeight.Bolder)
              .fontColor(AtelierPalette.PAPER_CARD)
              .backgroundColor(AtelierPalette.INK)
              .width(64)
              .height(60)
              .textAlign(TextAlign.Center)
              .border({ width: { right: AtelierMetrics.RULE_WIDTH }, color: AtelierPalette.INK })

            Column({ space: 2 }) {
              Text('人机对弈 · VS AI')
                .fontSize(19)
                .fontWeight(FontWeight.Bolder)
                .fontColor(AtelierPalette.INK)
              Text('原生 Stockfish 11 引擎 · 五档棋力')
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(AtelierPalette.INK_MUTED)
            }
            .padding({ left: 14, right: 12 })
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
          }
          .width('100%')
          .height(60)
          .backgroundColor(AtelierPalette.COBALT_MIST)
          .border({ width: { bottom: AtelierMetrics.RULE_WIDTH }, color: AtelierPalette.INK })

          // 棋力五档紧贴选择网格（gap: 0，1.5px 黑线分隔）
          Row() {
            ForEach(AI_DIFFICULTY_PRESETS, (preset: AiDifficultyPreset, index: number) => {
              Column({ space: 2 }) {
                Text(preset.code)
                  .fontSize(11)
                  .fontWeight(FontWeight.Bolder)
                  .fontColor(this.selectedDifficultyIdx === index ? AtelierPalette.COBALT_MIST : AtelierPalette.INK_SUBTLE)
                Text(preset.label)
                  .fontSize(13)
                  .fontWeight(FontWeight.Bolder)
                  .fontColor(this.selectedDifficultyIdx === index ? AtelierPalette.PAPER_CARD : AtelierPalette.INK)
              }
              .layoutWeight(1)
              .height(52)
              .justifyContent(FlexAlign.Center)
              .backgroundColor(this.selectedDifficultyIdx === index ? AtelierPalette.COBALT : AtelierPalette.PAPER_CARD)
              .border({
                width: { right: index < AI_DIFFICULTY_PRESETS.length - 1 ? 1.5 : 0 },
                color: AtelierPalette.INK
              })
              .onClick(() => {
                this.selectedDifficultyIdx = index;
              })
            }, (preset: AiDifficultyPreset) => preset.id)
          }
          .width('100%')
          .border({ width: { bottom: AtelierMetrics.RULE_WIDTH }, color: AtelierPalette.INK })

          // 执白 / 执黑紧贴二栏切换
          Row() {
            Row({ space: 8 }) {
              Text('♔')
                .fontSize(18)
                .fontColor(this.humanColor === 'w' ? AtelierPalette.PAPER_CARD : AtelierPalette.INK)
              Text('执白先手')
                .fontSize(13)
                .fontWeight(FontWeight.Bolder)
                .fontColor(this.humanColor === 'w' ? AtelierPalette.PAPER_CARD : AtelierPalette.INK)
            }
            .layoutWeight(1)
            .height(44)
            .justifyContent(FlexAlign.Center)
            .backgroundColor(this.humanColor === 'w' ? AtelierPalette.VIRIDIAN : AtelierPalette.PAPER)
            .border({ width: { right: AtelierMetrics.RULE_WIDTH }, color: AtelierPalette.INK })
            .onClick(() => {
              this.humanColor = 'w';
            })

            Row({ space: 8 }) {
              Text('♚')
                .fontSize(18)
                .fontColor(this.humanColor === 'b' ? AtelierPalette.PAPER_CARD : AtelierPalette.INK)
              Text('执黑后手')
                .fontSize(13)
                .fontWeight(FontWeight.Bolder)
                .fontColor(this.humanColor === 'b' ? AtelierPalette.PAPER_CARD : AtelierPalette.INK)
            }
            .layoutWeight(1)
            .height(44)
            .justifyContent(FlexAlign.Center)
            .backgroundColor(this.humanColor === 'b' ? AtelierPalette.VIRIDIAN : AtelierPalette.PAPER)
            .onClick(() => {
              this.humanColor = 'b';
            })
          }
          .width('100%')
          .border({ width: { bottom: AtelierMetrics.RULE_WIDTH }, color: AtelierPalette.INK })

          // Riso 双向错位启动按钮区
          Column() {
            RisoBlockButton({
              label: '开始人机对弈',
              subLabel: `STOCKFISH 11 · ${this.getCurrentPreset().label} (${this.getCurrentPreset().eloTag})`,
              bgColor: AtelierPalette.INK,
              activeBgColor: AtelierPalette.COBALT,
              shadowPrimary: AtelierPalette.COBALT,
              shadowSecondary: AtelierPalette.VIRIDIAN,
              onAction: () => {
                this.startMatch('ai');
              }
            })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 14, bottom: 16 })
          .backgroundColor(AtelierPalette.PAPER)
        }
        .width('100%')
        .border({ width: { bottom: AtelierMetrics.RULE_WIDTH }, color: AtelierPalette.INK })

        // =============================================================
        // 模块 02：同机双人对弈（TABLETOP PASS & PLAY）
        // =============================================================
        Column() {
          Row() {
            Text('02')
              .fontSize(34)
              .fontWeight(FontWeight.Bolder)
              .fontColor(AtelierPalette.PAPER_CARD)
              .backgroundColor(AtelierPalette.VIRIDIAN)
              .width(64)
              .height(60)
              .textAlign(TextAlign.Center)
              .border({ width: { right: AtelierMetrics.RULE_WIDTH }, color: AtelierPalette.INK })

            Column({ space: 2 }) {
              Text('同机双人 · TABLETOP')
                .fontSize(19)
                .fontWeight(FontWeight.Bolder)
                .fontColor(AtelierPalette.INK)
              Text('一台手机两人对坐 · 面对面沉浸下棋')
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(AtelierPalette.INK_MUTED)
            }
            .padding({ left: 14, right: 12 })
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
          }
          .width('100%')
          .height(60)
          .backgroundColor(AtelierPalette.VIRIDIAN_MIST)
          .border({ width: { bottom: AtelierMetrics.RULE_WIDTH }, color: AtelierPalette.INK })

          // 视角模式切换（面对面 180° vs 经典同向）
          Row() {
            Row({ space: 6 }) {
              Text('⇅')
                .fontSize(15)
                .fontWeight(FontWeight.Bolder)
                .fontColor(this.tabletopOrientation === 'face_to_face' ? AtelierPalette.PAPER_CARD : AtelierPalette.INK)
              Text('面对面（黑棋倒置）')
                .fontSize(12)
                .fontWeight(FontWeight.Bolder)
                .fontColor(this.tabletopOrientation === 'face_to_face' ? AtelierPalette.PAPER_CARD : AtelierPalette.INK)
            }
            .layoutWeight(1)
            .height(44)
            .justifyContent(FlexAlign.Center)
            .backgroundColor(this.tabletopOrientation === 'face_to_face' ? AtelierPalette.COBALT : AtelierPalette.PAPER)
            .border({ width: { right: AtelierMetrics.RULE_WIDTH }, color: AtelierPalette.INK })
            .onClick(() => {
              this.tabletopOrientation = 'face_to_face';
            })

            Row({ space: 6 }) {
              Text('▤')
                .fontSize(15)
                .fontWeight(FontWeight.Bolder)
                .fontColor(this.tabletopOrientation === 'classic' ? AtelierPalette.PAPER_CARD : AtelierPalette.INK)
              Text('经典同向视角')
                .fontSize(12)
                .fontWeight(FontWeight.Bolder)
                .fontColor(this.tabletopOrientation === 'classic' ? AtelierPalette.PAPER_CARD : AtelierPalette.INK)
            }
            .layoutWeight(1)
            .height(44)
            .justifyContent(FlexAlign.Center)
            .backgroundColor(this.tabletopOrientation === 'classic' ? AtelierPalette.COBALT : AtelierPalette.PAPER)
            .onClick(() => {
              this.tabletopOrientation = 'classic';
            })
          }
          .width('100%')
          .border({ width: { bottom: AtelierMetrics.RULE_WIDTH }, color: AtelierPalette.INK })

          Column() {
            RisoBlockButton({
              label: '开启双人对局',
              subLabel: this.tabletopOrientation === 'face_to_face'
                ? 'FACE TO FACE · 黑方信息栏与棋子 180° 倒置'
                : 'CLASSIC VIEW · 双人同向共用棋盘',
              bgColor: AtelierPalette.VIRIDIAN,
              activeBgColor: AtelierPalette.INK,
              shadowPrimary: AtelierPalette.INK,
              shadowSecondary: AtelierPalette.COBALT,
              onAction: () => {
                this.startMatch('local');
              }
            })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 14, bottom: 16 })
          .backgroundColor(AtelierPalette.PAPER)
        }
        .width('100%')
        .border({ width: { bottom: AtelierMetrics.RULE_WIDTH }, color: AtelierPalette.INK })

        // 底部版尾 Colophon（含网点微纹理）
        Row() {
          Text('HARMONYOS · STOCKFISH 11')
            .fontSize(9.5)
            .fontWeight(FontWeight.Bold)
            .fontColor(AtelierPalette.INK_MUTED)
            .letterSpacing(0.7)
          Blank()
          Text('SWISS × RISO × GLASS')
            .fontSize(9.5)
            .fontWeight(FontWeight.Bold)
            .fontColor(AtelierPalette.COBALT)
            .letterSpacing(0.7)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: this.getBottomSafeVp() + 14 })
      }
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }

  // =========================================================================
  // 视图二：对弈主舞台（SWISS GRID + CANVAS 棋盘 + 底部沉静光感液态玻璃胶囊）
  // =========================================================================
  @Builder
  GameArenaView() {
    Column() {
      // 顶部状态栏安全区
      Row()
        .width('100%')
        .height(this.getTopSafeVp())
        .backgroundColor(AtelierPalette.PAPER)

      // 1. 顶部瑞士海报导航栏（gap-0，2px 硬线分割）
      Row() {
        // 返回首页块
        Row({ space: 4 }) {
          Text('←')
            .fontSize(16)
            .fontWeight(FontWeight.Bolder)
            .fontColor(AtelierPalette.INK)
          Text('首页')
            .fontSize(13)
            .fontWeight(FontWeight.Bolder)
            .fontColor(AtelierPalette.INK)
        }
        .width(72)
        .height(48)
        .justifyContent(FlexAlign.Center)
        .backgroundColor(AtelierPalette.PAPER_CARD)
        .border({ width: { right: AtelierMetrics.RULE_WIDTH }, color: AtelierPalette.INK })
        .onClick(() => {
          this.returnHome();
        })

        // 中央对局状态块
        Column({ space: 1 }) {
          Text(
            this.gameMode === 'ai'
              ? `01 · STOCKFISH ${this.getCurrentPreset().code} ${this.getCurrentPreset().label}`
              : (this.tabletopOrientation === 'face_to_face' ? '02 · 同机面对面 180°' : '02 · 同机经典视角')
          )
            .fontSize(10)
            .fontWeight(FontWeight.Bolder)
            .fontColor(AtelierPalette.INK_MUTED)
            .letterSpacing(0.8)

          Text(this.getStatusStampText())
            .fontSize(14)
            .fontWeight(FontWeight.Bolder)
            .fontColor(
              (this.gameStatus === 'check' || this.gameStatus === 'checkmate')
                ? AtelierPalette.CHECK_STAMP
                : (this.isAiThinking ? AtelierPalette.COBALT : AtelierPalette.INK)
            )
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .height(48)
        .padding({ left: 12, right: 8 })
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Start)

        // 右侧回合数色块
        Column() {
          Text(`#${this.formatMoveNumberPadded()}`)
            .fontSize(18)
            .fontWeight(FontWeight.Bolder)
            .fontColor(AtelierPalette.PAPER_CARD)
            .letterSpacing(-0.5)
          Text('MOVE')
            .fontSize(8)
            .fontWeight(FontWeight.Bolder)
            .fontColor(AtelierPalette.COBALT_MIST)
            .letterSpacing(1.0)
        }
        .width(60)
        .height(48)
        .justifyContent(FlexAlign.Center)
        .backgroundColor(this.gameMode === 'ai' ? AtelierPalette.COBALT : AtelierPalette.VIRIDIAN)
        .border({ width: { left: AtelierMetrics.RULE_WIDTH }, color: AtelierPalette.INK })
      }
      .width('100%')
      .border({
        width: { top: AtelierMetrics.RULE_WIDTH, bottom: AtelierMetrics.RULE_WIDTH },
        color: AtelierPalette.INK
      })

      // 2. 人机模式专属：Stockfish 实时胜势评估条（瑞士双色色条，无渐变）
      if (this.gameMode === 'ai') {
        Row() {
          Row()
            .width(`${Math.round(this.evalWhiteRatio * 100)}%`)
            .height('100%')
            .backgroundColor(AtelierPalette.COBALT)
            .animation({ duration: 240, curve: Curve.EaseOut })
          Row()
            .layoutWeight(1)
            .height('100%')
            .backgroundColor(AtelierPalette.INK)
        }
        .width('100%')
        .height(6)
        .border({ width: { bottom: AtelierMetrics.RULE_WIDTH }, color: AtelierPalette.INK })
      }

      // 3. 上方棋手信息条（同机面对面模式下整体旋转 180°！）
      this.PlayerHudStrip(true)

      // 4. 棋盘主体区域
      Column() {
        ChessBoardCanvas({
          boardVersion: this.boardVersion,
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
          }
        })
      }
      .width('100%')
      .padding({ top: 8, bottom: 8 })
      .alignItems(HorizontalAlign.Center)
      .backgroundColor(AtelierPalette.PAPER)

      // 5. 横向 SAN 瑞士记谱带（gap-0，2px 上下实线）
      Row() {
        Text('LOG')
          .fontSize(10)
          .fontWeight(FontWeight.Bolder)
          .fontColor(AtelierPalette.PAPER_CARD)
          .backgroundColor(AtelierPalette.INK)
          .width(42)
          .height(32)
          .textAlign(TextAlign.Center)

        if (this.moveHistory.length === 0) {
          Text('点击棋子开始行棋 · TAP ANY PIECE TO PLAY')
            .fontSize(11)
            .fontWeight(FontWeight.Bold)
            .fontColor(AtelierPalette.INK_SUBTLE)
            .letterSpacing(0.6)
            .padding({ left: 12 })
        } else {
          List({ space: 6, scroller: this.moveListScroller }) {
            ForEach(this.moveHistory, (rec: MoveRecord, idx: number) => {
              ListItem() {
                Row({ space: 3 }) {
                  if (rec.color === 'w') {
                    Text(`${rec.moveNumber}.`)
                      .fontSize(11)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(AtelierPalette.INK_SUBTLE)
                  }
                  Text(rec.san)
                    .fontSize(12)
                    .fontWeight(idx === this.moveHistory.length - 1 ? FontWeight.Bolder : FontWeight.Medium)
                    .fontColor(
                      idx === this.moveHistory.length - 1
                        ? AtelierPalette.PAPER_CARD
                        : AtelierPalette.INK
                    )
                    .backgroundColor(
                      idx === this.moveHistory.length - 1
                        ? AtelierPalette.COBALT
                        : Color.Transparent
                    )
                    .padding({ left: 4, right: 4, top: 2, bottom: 2 })
                }
                .height(32)
                .alignItems(VerticalAlign.Center)
              }
            }, (rec: MoveRecord, idx: number) => `${idx}_${rec.uci}`)
          }
          .listDirection(Axis.Horizontal)
          .scrollBar(BarState.Off)
          .layoutWeight(1)
          .height(32)
          .padding({ left: 8, right: 12 })
        }
      }
      .width('100%')
      .height(34)
      .backgroundColor(AtelierPalette.PAPER_CARD)
      .border({
        width: { top: AtelierMetrics.RULE_WIDTH, bottom: AtelierMetrics.RULE_WIDTH },
        color: AtelierPalette.INK
      })

      // 6. 下方棋手信息条
      this.PlayerHudStrip(false)

      // 7. 底部沉静光感液态玻璃控制区（底层铺设 Riso 网点与几何色条，让液态玻璃呈现真实透光折射）
      Stack({ alignContent: Alignment.Center }) {
        // 底层背景纹理（专为液态玻璃提供可见折射细节）
        Row() {
          Column()
            .width('34%')
            .height('100%')
            .backgroundColor(AtelierPalette.COBALT_MIST)
          Column()
            .width('32%')
            .height('100%')
            .backgroundColor(AtelierPalette.PAPER)
          Column()
            .width('34%')
            .height('100%')
            .backgroundColor(AtelierPalette.VIRIDIAN_MIST)
        }
        .width('100%')
        .height('100%')

        HalftoneBed({
          dotColor: 'rgba(14, 124, 107, 0.22)',
          pitch: 6,
          dotRadius: 1.15,
          angleDeg: 15
        })

        // 悬浮鸿蒙原生液态玻璃胶囊栏
        FloatingLiquidGlassDock({
          actions: this.getDockActions(),
          onSelectAction: (id: string) => {
            this.handleDockAction(id);
          }
        })
          .margin({ bottom: this.getBottomSafeVp() * 0.4 })
      }
      .width('100%')
      .layoutWeight(1)
      .constraintSize({ minHeight: 74 })
      .padding({ bottom: this.getBottomSafeVp() * 0.5 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(AtelierPalette.PAPER)
  }

  /**
   * 棋手信息条（直接读取 @State 确保响应式更新；同机面对面模式上方信息条自动 180° 倒置）
   */
  @Builder
  PlayerHudStrip(isTopStrip: boolean) {
    Row() {
      // 行棋方激活竖条
      Row()
        .width(8)
        .height('100%')
        .backgroundColor(
          this.currentTurn === this.getStripColor(isTopStrip)
            ? (this.getStripColor(isTopStrip) === 'w' ? AtelierPalette.COBALT : AtelierPalette.VIRIDIAN)
            : Color.Transparent
        )

      // 阵营方格徽章
      Column() {
        Text(this.getStripColor(isTopStrip) === 'w' ? '♔' : '♚')
          .fontSize(20)
          .fontColor(this.getStripColor(isTopStrip) === 'w' ? AtelierPalette.INK : AtelierPalette.PAPER_CARD)
      }
      .width(36)
      .height(36)
      .margin({ left: 10 })
      .justifyContent(FlexAlign.Center)
      .backgroundColor(this.getStripColor(isTopStrip) === 'w' ? AtelierPalette.PAPER_CARD : AtelierPalette.INK)
      .border({ width: 1.5, color: AtelierPalette.INK })

      // 名称与吃子列表
      Column({ space: 1 }) {
        Row({ space: 6 }) {
          Text(this.getPlayerDisplayName(this.getStripColor(isTopStrip)))
            .fontSize(13)
            .fontWeight(FontWeight.Bolder)
            .fontColor(AtelierPalette.INK)

          if (this.currentTurn === this.getStripColor(isTopStrip) && !this.engine.isGameOver()) {
            Text(this.isAiThinking && this.isAiSide(this.getStripColor(isTopStrip)) ? 'THINKING' : 'TURN')
              .fontSize(9)
              .fontWeight(FontWeight.Bolder)
              .fontColor(AtelierPalette.PAPER_CARD)
              .backgroundColor(
                this.getStripColor(isTopStrip) === 'w' ? AtelierPalette.COBALT : AtelierPalette.VIRIDIAN
              )
              .padding({ left: 5, right: 5, top: 1.5, bottom: 1.5 })
              .letterSpacing(0.8)
          }
        }

        Row({ space: 4 }) {
          Text(
            this.getStripColor(isTopStrip) === 'w'
              ? this.formatCapturedGlyphs(this.materialSummary.whiteCaptured, 'b')
              : this.formatCapturedGlyphs(this.materialSummary.blackCaptured, 'w')
          )
            .fontSize(13)
            .fontColor(AtelierPalette.INK_MUTED)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          if (this.getStripColor(isTopStrip) === 'w' && this.materialSummary.whiteAdvantage > 0) {
            Text(`+${this.materialSummary.whiteAdvantage}`)
              .fontSize(11)
              .fontWeight(FontWeight.Bolder)
              .fontColor(AtelierPalette.COBALT)
          } else if (this.getStripColor(isTopStrip) === 'b' && this.materialSummary.whiteAdvantage < 0) {
            Text(`+${Math.abs(this.materialSummary.whiteAdvantage)}`)
              .fontSize(11)
              .fontWeight(FontWeight.Bolder)
              .fontColor(AtelierPalette.VIRIDIAN)
          }
        }
        .height(16)
      }
      .padding({ left: 10 })
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      // AI 侧右侧显示 Stockfish 评分与深度；双人模式显示对位标
      if (this.gameMode === 'ai' && this.isAiSide(this.getStripColor(isTopStrip))) {
        Column({ space: 1 }) {
          Text(this.evalLabel)
            .fontSize(15)
            .fontWeight(FontWeight.Bolder)
            .fontColor(AtelierPalette.COBALT)
          Text(this.evalDepth > 0 ? `DEPTH ${this.evalDepth}` : 'SF 11')
            .fontSize(9)
            .fontWeight(FontWeight.Bold)
            .fontColor(AtelierPalette.INK_SUBTLE)
            .letterSpacing(0.6)
        }
        .padding({ right: 14 })
        .alignItems(HorizontalAlign.End)
      } else {
        RegistrationMark({ markSize: 16 })
          .margin({ right: 14 })
      }
    }
    .width('100%')
    .height(50)
    .backgroundColor(
      this.currentTurn === this.getStripColor(isTopStrip) ? AtelierPalette.PAPER_CARD : AtelierPalette.PAPER
    )
    .border({ width: { bottom: AtelierMetrics.RULE_WIDTH }, color: AtelierPalette.INK })
    .rotate({
      angle: (isTopStrip && this.gameMode === 'local' && this.tabletopOrientation === 'face_to_face') ? 180 : 0
    })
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
        return `STOCKFISH · ${this.getCurrentPreset().label}`;
      }
      return sideColor === 'w' ? '你 · 执白 WHITE' : '你 · 执黑 BLACK';
    }
    return sideColor === 'w' ? '白方 · PLAYER 01' : '黑方 · PLAYER 02';
  }

  // =========================================================================
  // 液态玻璃弹层 1：兵升变选择器（面对面模式下黑方自动 180° 倒置）
  // =========================================================================
  @Builder
  PromotionGlassOverlay() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('rgba(14, 29, 36, 0.28)')
        .onClick(() => {
          this.pendingPromotionMoves = [];
        })

      Column({ space: 14 }) {
        Row() {
          Text('兵升变 · PROMOTION')
            .fontSize(13)
            .fontWeight(FontWeight.Bolder)
            .fontColor(AtelierPalette.INK)
            .letterSpacing(1.2)
          Blank()
          RegistrationMark({ markSize: 16 })
        }
        .width('100%')

        Row({ space: 8 }) {
          ForEach(PROMOTION_CHOICES, (choice: PromotionChoice) => {
            Column({ space: 4 }) {
              Text(this.currentTurn === 'w' ? choice.glyphWhite : choice.glyphBlack)
                .fontSize(30)
                .fontColor(AtelierPalette.INK)
              Text(`${choice.zhLabel} ${choice.enCode}`)
                .fontSize(12)
                .fontWeight(FontWeight.Bolder)
                .fontColor(AtelierPalette.COBALT)
            }
            .layoutWeight(1)
            .height(78)
            .justifyContent(FlexAlign.Center)
            .backgroundColor(AtelierPalette.PAPER_CARD)
            .border({ width: AtelierMetrics.RULE_WIDTH, color: AtelierPalette.INK })
            .onClick(() => {
              this.selectPromotion(choice.kind);
            })
          }, (choice: PromotionChoice) => choice.kind)
        }
        .width('100%')
      }
      .width('88%')
      .constraintSize({ maxWidth: 360 })
      .padding(20)
      .borderRadius(AtelierMetrics.GLASS_SHEET_RADIUS)
      .backgroundEffect({
        radius: 32,
        saturation: 1.4,
        brightness: 1.06,
        color: AtelierPalette.GLASS_TINT_SHEET
      })
      .systemMaterial(this.sheetGlassMaterial)
      .border({
        width: { top: 1.4, bottom: 1, left: 1, right: 1 },
        color: {
          top: AtelierPalette.GLASS_GLINT,
          bottom: AtelierPalette.GLASS_BORDER,
          left: 'rgba(255,255,255,0.6)',
          right: 'rgba(255,255,255,0.6)'
        }
      })
      .shadow({ radius: 34, color: 'rgba(14, 29, 36, 0.22)', offsetX: 0, offsetY: 14 })
      .rotate({
        angle: (this.gameMode === 'local' && this.tabletopOrientation === 'face_to_face' && this.currentTurn === 'b')
          ? 180
          : 0
      })
      .transition(TransitionEffect.scale({ x: 0.92, y: 0.92 }).combine(TransitionEffect.OPACITY).animation({
        duration: 240,
        curve: curves.springMotion(0.42, 0.8)
      }))
    }
    .width('100%')
    .height('100%')
  }

  // =========================================================================
  // 液态玻璃弹层 2：局内快捷设定（着墨磨砂液态玻璃面板）
  // =========================================================================
  @Builder
  SettingsGlassOverlay() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('rgba(14, 29, 36, 0.28)')
        .onClick(() => {
          this.showSettingsSheet = false;
        })

      Column({ space: 14 }) {
        // 顶部高光拉手 + 标题
        Row()
          .width(40)
          .height(4)
          .borderRadius(2)
          .backgroundColor(AtelierPalette.INK_SUBTLE)

        Row() {
          Text('对局设定 · SETTINGS')
            .fontSize(16)
            .fontWeight(FontWeight.Bolder)
            .fontColor(AtelierPalette.INK)
            .letterSpacing(0.8)
          Blank()
          Text('关闭')
            .fontSize(13)
            .fontWeight(FontWeight.Bolder)
            .fontColor(AtelierPalette.COBALT)
            .padding({ left: 10, right: 4, top: 4, bottom: 4 })
            .onClick(() => {
              this.showSettingsSheet = false;
            })
        }
        .width('100%')

        // 切换模式
        Column({ space: 6 }) {
          Text('对弈模式')
            .fontSize(11)
            .fontWeight(FontWeight.Bolder)
            .fontColor(AtelierPalette.INK_MUTED)
            .letterSpacing(1.0)
            .width('100%')

          Row() {
            Text('人机 Stockfish')
              .fontSize(13)
              .fontWeight(FontWeight.Bolder)
              .fontColor(this.gameMode === 'ai' ? AtelierPalette.PAPER_CARD : AtelierPalette.INK)
              .backgroundColor(this.gameMode === 'ai' ? AtelierPalette.COBALT : AtelierPalette.PAPER_CARD)
              .textAlign(TextAlign.Center)
              .layoutWeight(1)
              .height(42)
              .border({ width: { right: AtelierMetrics.RULE_WIDTH }, color: AtelierPalette.INK })
              .onClick(() => {
                if (this.gameMode !== 'ai') {
                  this.startMatch('ai');
                }
              })

            Text('同机双人 2P')
              .fontSize(13)
              .fontWeight(FontWeight.Bolder)
              .fontColor(this.gameMode === 'local' ? AtelierPalette.PAPER_CARD : AtelierPalette.INK)
              .backgroundColor(this.gameMode === 'local' ? AtelierPalette.VIRIDIAN : AtelierPalette.PAPER_CARD)
              .textAlign(TextAlign.Center)
              .layoutWeight(1)
              .height(42)
              .onClick(() => {
                if (this.gameMode !== 'local') {
                  this.startMatch('local');
                }
              })
          }
          .width('100%')
          .border({ width: AtelierMetrics.RULE_WIDTH, color: AtelierPalette.INK })
        }

        if (this.gameMode === 'ai') {
          // 实时调整 Stockfish 难度（无需重开立即生效）
          Column({ space: 6 }) {
            Text(`STOCKFISH 棋力（当前：${this.getCurrentPreset().label} · ${this.getCurrentPreset().eloTag}）`)
              .fontSize(11)
              .fontWeight(FontWeight.Bolder)
              .fontColor(AtelierPalette.INK_MUTED)
              .width('100%')

            Row() {
              ForEach(AI_DIFFICULTY_PRESETS, (preset: AiDifficultyPreset, index: number) => {
                Text(preset.label)
                  .fontSize(12)
                  .fontWeight(FontWeight.Bolder)
                  .fontColor(this.selectedDifficultyIdx === index ? AtelierPalette.PAPER_CARD : AtelierPalette.INK)
                  .backgroundColor(this.selectedDifficultyIdx === index ? AtelierPalette.COBALT : AtelierPalette.PAPER_CARD)
                  .textAlign(TextAlign.Center)
                  .layoutWeight(1)
                  .height(40)
                  .border({
                    width: { right: index < AI_DIFFICULTY_PRESETS.length - 1 ? 1.5 : 0 },
                    color: AtelierPalette.INK
                  })
                  .onClick(() => {
                    this.selectedDifficultyIdx = index;
                  })
              }, (preset: AiDifficultyPreset) => preset.id)
            }
            .width('100%')
            .border({ width: AtelierMetrics.RULE_WIDTH, color: AtelierPalette.INK })
          }
        }

        // 翻转棋盘 / 面对面视角
        Row({ space: 10 }) {
          Button(this.boardFlipped ? '还原棋盘方向' : '翻转棋盘 180°')
            .type(ButtonType.Normal)
            .fontSize(13)
            .fontWeight(FontWeight.Bolder)
            .fontColor(AtelierPalette.INK)
            .backgroundColor(AtelierPalette.PAPER_CARD)
            .border({ width: AtelierMetrics.RULE_WIDTH, color: AtelierPalette.INK })
            .borderRadius(0)
            .height(44)
            .layoutWeight(1)
            .onClick(() => {
              this.boardFlipped = !this.boardFlipped;
              this.boardVersion++;
              this.showSettingsSheet = false;
            })

          if (this.gameMode === 'local') {
            Button(this.tabletopOrientation === 'face_to_face' ? '切至同向视角' : '切至面对面')
              .type(ButtonType.Normal)
              .fontSize(13)
              .fontWeight(FontWeight.Bolder)
              .fontColor(AtelierPalette.PAPER_CARD)
              .backgroundColor(AtelierPalette.VIRIDIAN)
              .border({ width: AtelierMetrics.RULE_WIDTH, color: AtelierPalette.INK })
              .borderRadius(0)
              .height(44)
              .layoutWeight(1)
              .onClick(() => {
                this.tabletopOrientation = this.tabletopOrientation === 'face_to_face' ? 'classic' : 'face_to_face';
                this.boardVersion++;
                this.showSettingsSheet = false;
              })
          } else {
            Button(this.humanColor === 'w' ? '换执黑重开' : '换执白重开')
              .type(ButtonType.Normal)
              .fontSize(13)
              .fontWeight(FontWeight.Bolder)
              .fontColor(AtelierPalette.PAPER_CARD)
              .backgroundColor(AtelierPalette.VIRIDIAN)
              .border({ width: AtelierMetrics.RULE_WIDTH, color: AtelierPalette.INK })
              .borderRadius(0)
              .height(44)
              .layoutWeight(1)
              .onClick(() => {
                this.humanColor = this.humanColor === 'w' ? 'b' : 'w';
                this.startMatch('ai');
              })
          }
        }
        .width('100%')
      }
      .width('94%')
      .constraintSize({ maxWidth: 420 })
      .padding({ left: 18, right: 18, top: 12, bottom: 20 })
      .margin({ bottom: this.getBottomSafeVp() + 12 })
      .borderRadius(AtelierMetrics.GLASS_SHEET_RADIUS)
      .backgroundEffect({
        radius: 34,
        saturation: 1.45,
        brightness: 1.05,
        color: AtelierPalette.GLASS_TINT_SHEET
      })
      .systemMaterial(this.sheetGlassMaterial)
      .border({
        width: { top: 1.4, bottom: 1, left: 1, right: 1 },
        color: {
          top: AtelierPalette.GLASS_GLINT,
          bottom: AtelierPalette.GLASS_BORDER,
          left: 'rgba(255,255,255,0.6)',
          right: 'rgba(255,255,255,0.6)'
        }
      })
      .shadow({ radius: 36, color: 'rgba(14, 29, 36, 0.22)', offsetX: 0, offsetY: -6 })
      .transition(TransitionEffect.translate({ y: 40 }).combine(TransitionEffect.OPACITY).animation({
        duration: 280,
        curve: curves.springMotion(0.45, 0.82)
      }))
    }
    .width('100%')
    .height('100%')
  }

  // =========================================================================
  // 液态玻璃弹层 3：终局瑞士海报结算卡
  // =========================================================================
  @Builder
  ResultGlassOverlay() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('rgba(14, 29, 36, 0.32)')
        .onClick(() => {
          this.showResultSheet = false;
        })

      Column({ space: 14 }) {
        Row() {
          Text('GAME FINISHED · 终局')
            .fontSize(11)
            .fontWeight(FontWeight.Bolder)
            .fontColor(AtelierPalette.COBALT)
            .letterSpacing(1.2)
          Blank()
          RegistrationMark({ markSize: 18 })
        }
        .width('100%')

        Text(this.getGameOverHeadline())
          .fontSize(46)
          .fontWeight(FontWeight.Bolder)
          .fontColor(AtelierPalette.INK)
          .lineHeight(46)
          .letterSpacing(-1.5)
          .width('100%')

        Text(this.getGameOverSubtitle())
          .fontSize(12)
          .fontWeight(FontWeight.Bold)
          .fontColor(AtelierPalette.INK_MUTED)
          .letterSpacing(0.8)
          .width('100%')

        Row() {
          Text(`共 ${this.moveHistory.length} 步`)
            .fontSize(12)
            .fontWeight(FontWeight.Bolder)
            .fontColor(AtelierPalette.PAPER_CARD)
            .backgroundColor(AtelierPalette.VIRIDIAN)
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          Blank()
          Text('点击空白处可查看终局棋盘')
            .fontSize(11)
            .fontColor(AtelierPalette.INK_SUBTLE)
        }
        .width('100%')
        .margin({ top: 2 })

        RisoBlockButton({
          label: '再来一局',
          subLabel: 'REMATCH',
          bgColor: AtelierPalette.INK,
          activeBgColor: AtelierPalette.COBALT,
          compact: true,
          onAction: () => {
            this.startMatch(this.gameMode);
          }
        })

        Button('返回海报首页')
          .type(ButtonType.Normal)
          .fontSize(13)
          .fontWeight(FontWeight.Bolder)
          .fontColor(AtelierPalette.INK)
          .backgroundColor(AtelierPalette.PAPER_CARD)
          .border({ width: AtelierMetrics.RULE_WIDTH, color: AtelierPalette.INK })
          .borderRadius(0)
          .width('100%')
          .height(44)
          .onClick(() => {
            this.returnHome();
          })
      }
      .width('86%')
      .constraintSize({ maxWidth: 360 })
      .padding(22)
      .borderRadius(AtelierMetrics.GLASS_SHEET_RADIUS)
      .backgroundEffect({
        radius: 34,
        saturation: 1.45,
        brightness: 1.06,
        color: AtelierPalette.GLASS_TINT_SHEET
      })
      .systemMaterial(this.sheetGlassMaterial)
      .border({
        width: { top: 1.4, bottom: 1, left: 1, right: 1 },
        color: {
          top: AtelierPalette.GLASS_GLINT,
          bottom: AtelierPalette.GLASS_BORDER,
          left: 'rgba(255,255,255,0.6)',
          right: 'rgba(255,255,255,0.6)'
        }
      })
      .shadow({ radius: 38, color: 'rgba(14, 29, 36, 0.24)', offsetX: 0, offsetY: 16 })
    }
    .width('100%')
    .height('100%')
  }
}
