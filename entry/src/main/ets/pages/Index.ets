/**
 * Atelier Chess（格弈）主页面
 * 视觉体系：Cinematic 电影暗场极简留白 × HarmonyOS 高通透沉静光感液态玻璃
 * 核心功能：
 * 1. 人机对弈（内置原生 Stockfish 11 C++ 引擎，5 档棋力 + 实时评估 + 走法提示箭头）
 * 2. 同机双人对弈（一台手机面对面 180° 下棋，上方黑方信息栏、黑棋与升变弹层自动倒置）
 */
import { curves, display, uiMaterial } from '@kit.ArkUI';
import { ChessBoardCanvas } from '../components/ChessBoardCanvas';
import { CinematicBackdrop } from '../components/CinematicBackdrop';
import {
  CinematicGoldButton,
  FloatingLiquidGlassDock,
  GlassDockAction,
  LiquidGlassPillButton
} from '../components/LiquidGlassDock';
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

  // 页面与模式状态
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

  // 液态玻璃浮层状态
  @State private pendingPromotionMoves: ChessMove[] = [];
  @State private showSettingsSheet: boolean = false;
  @State private showResultSheet: boolean = false;

  // 响应式棋盘尺寸
  @State private boardSizeVp: number = 344;
  private moveListScroller: Scroller = new Scroller();

  // 鸿蒙原生液态玻璃材质实例
  private cardGlassMaterial: uiMaterial.ImmersiveMaterial | undefined = buildHarmonyLiquidGlass(
    uiMaterial.ImmersiveStyle.THIN,
    AtelierPalette.GLASS_CLEAR_FILL,
    false
  );
  private sheetGlassMaterial: uiMaterial.ImmersiveMaterial | undefined = buildHarmonyLiquidGlass(
    uiMaterial.ImmersiveStyle.REGULAR,
    AtelierPalette.GLASS_SHEET_FILL,
    false
  );

  aboutToAppear(): void {
    this.computeBoardSize();
    this.syncFromEngine();
    stockfishService.ensureInitialized();
  }

  private computeBoardSize(): void {
    try {
      const disp = display.getDefaultDisplaySync();
      const uiCtx = this.getUIContext();
      const widthVp = uiCtx.px2vp(disp.width);
      const heightVp = uiCtx.px2vp(disp.height);
      const maxByWidth = widthVp - 28;
      const maxByHeight = heightVp - 340;
      const clamped = Math.max(264, Math.min(maxByWidth, maxByHeight, 408));
      this.boardSizeVp = Math.floor(clamped / 8) * 8;
    } catch (_err) {
      this.boardSizeVp = 336;
    }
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

    this.boardFlipped = (mode === 'ai' && this.humanColor === 'b');
    this.moveAnimSeq = 0;
    this.currentScreen = 'game';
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
      // 保留自然呼吸节拍，确保己方棋子完成 380ms 丝滑落盘后，AI 棋子再从容起手滑行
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
      // 全屏电影级大气光影底层（为液态玻璃提供真实可折射的光带与空间线条）
      CinematicBackdrop({ variant: this.currentScreen })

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
    }
    .width('100%')
    .height('100%')
    .backgroundColor(AtelierPalette.FILM_BLACK)
    .onAreaChange((_oldVal: Area, newVal: Area) => {
      const w = Number(newVal.width);
      const h = Number(newVal.height);
      if (w > 200 && h > 400) {
        const maxW = w - 28;
        const maxH = h - 340;
        const nextSize = Math.floor(Math.max(264, Math.min(maxW, maxH, 408)) / 8) * 8;
        if (Math.abs(nextSize - this.boardSizeVp) >= 8) {
          this.boardSizeVp = nextSize;
          this.boardVersion++;
        }
      }
    })
  }

  // =========================================================================
  // 视图一：CINEMATIC 极简通透首屏（大留白 + 暖金主按钮 + 高通透液态玻璃卡）
  // =========================================================================
  @Builder
  CinematicHomeView() {
    Column() {
      // 顶部留白与银幕场景编号
      Column({ space: 12 }) {
        Text('SCENE 01')
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor(AtelierPalette.WARM_GOLD)
          .letterSpacing(2.6)

        Text('Atelier\nChess')
          .fontSize(50)
          .fontWeight(FontWeight.Medium)
          .fontColor(AtelierPalette.WARM_WHITE)
          .lineHeight(52)
          .letterSpacing(-1.2)

        Text('纯粹对弈')
          .fontSize(14)
          .fontWeight(FontWeight.Regular)
          .fontColor(AtelierPalette.SILVER)
          .letterSpacing(2.0)
          .margin({ top: 4 })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 28, right: 28, top: this.getTopSafeVp() + 40 })

      // 大面积电影呼吸留白（突出光影骑士剪影与空间通透感）
      Blank()

      // 底部悬浮控制群（极简清爽、零冗余边框）
      Column({ space: 14 }) {
        // 1. 高通透液态玻璃设置胶囊（人机难度 + 执色微控）
        Stack({ alignContent: Alignment.Top }) {
          Column({ space: 12 }) {
            Row() {
              Text('STOCKFISH 11')
                .fontSize(10.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(AtelierPalette.WARM_GOLD)
                .letterSpacing(2.0)

              Blank()

              // 执白 / 执黑轻量胶囊切换
              Row({ space: 4 }) {
                Text('执白')
                  .fontSize(11.5)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.humanColor === 'w' ? AtelierPalette.FILM_BLACK : AtelierPalette.SILVER)
                  .backgroundColor(this.humanColor === 'w' ? AtelierPalette.WARM_WHITE : Color.Transparent)
                  .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                  .borderRadius(AtelierMetrics.PILL_RADIUS)
                  .onClick(() => {
                    this.humanColor = 'w';
                  })

                Text('执黑')
                  .fontSize(11.5)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.humanColor === 'b' ? AtelierPalette.FILM_BLACK : AtelierPalette.SILVER)
                  .backgroundColor(this.humanColor === 'b' ? AtelierPalette.WARM_WHITE : Color.Transparent)
                  .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                  .borderRadius(AtelierMetrics.PILL_RADIUS)
                  .onClick(() => {
                    this.humanColor = 'b';
                  })
              }
              .padding(3)
              .borderRadius(AtelierMetrics.PILL_RADIUS)
              .backgroundColor('rgba(255, 255, 255, 0.08)')
            }
            .width('100%')

            // 5 档棋力悬浮轻量药丸条
            Row({ space: 4 }) {
              ForEach(AI_DIFFICULTY_PRESETS, (preset: AiDifficultyPreset, index: number) => {
                Text(preset.label)
                  .fontSize(12)
                  .fontWeight(this.selectedDifficultyIdx === index ? FontWeight.Bold : FontWeight.Regular)
                  .fontColor(this.selectedDifficultyIdx === index ? AtelierPalette.WARM_GOLD : AtelierPalette.SILVER)
                  .textAlign(TextAlign.Center)
                  .layoutWeight(1)
                  .height(34)
                  .borderRadius(AtelierMetrics.PILL_RADIUS)
                  .backgroundColor(
                    this.selectedDifficultyIdx === index
                      ? 'rgba(228, 192, 99, 0.16)'
                      : 'rgba(255, 255, 255, 0.03)'
                  )
                  .border({
                    width: this.selectedDifficultyIdx === index ? 0.9 : 0,
                    color: this.selectedDifficultyIdx === index
                      ? 'rgba(228, 192, 99, 0.50)'
                      : Color.Transparent
                  })
                  .onClick(() => {
                    this.selectedDifficultyIdx = index;
                  })
              }, (preset: AiDifficultyPreset) => preset.id)
            }
            .width('100%')
          }
          .width('100%')
          .padding({ left: 18, right: 18, top: 14, bottom: 14 })
          .borderRadius(22)
          .backgroundEffect({
            radius: 30,
            saturation: 2.0,
            brightness: 1.12,
            color: 'rgba(255, 255, 255, 0.04)'
          })
          .systemMaterial(this.cardGlassMaterial)
          .linearGradient({
            angle: 180,
            colors: [
              ['rgba(255, 255, 255, 0.13)', 0.0],
              ['rgba(255, 255, 255, 0.02)', 0.44],
              ['rgba(228, 192, 99, 0.04)', 1.0]
            ]
          })
          .border({
            width: { top: 1.2, bottom: 0.8, left: 0.8, right: 0.8 },
            color: {
              top: AtelierPalette.GLASS_GLINT_TOP,
              bottom: AtelierPalette.GLASS_GLINT_GOLD,
              left: AtelierPalette.GLASS_GLINT_SIDE,
              right: AtelierPalette.GLASS_GLINT_SIDE
            }
          })
          .shadow({ radius: 30, color: 'rgba(0, 0, 0, 0.45)', offsetX: 0, offsetY: 12 })

          // 顶部曲面亮边高光
          Row()
            .width('56%')
            .height(1)
            .linearGradient({
              angle: 90,
              colors: [
                ['rgba(255, 255, 255, 0.0)', 0.0],
                ['rgba(255, 255, 255, 0.78)', 0.5],
                ['rgba(255, 255, 255, 0.0)', 1.0]
              ]
            })
            .margin({ top: 0.8 })
            .hitTestBehavior(HitTestMode.None)
        }
        .width('100%')

        // 2. 主行动：暖金全圆角按钮（人机对弈）
        CinematicGoldButton({
          icon: '▸',
          label: '人机对弈',
          subLabel: `Stockfish 11 · ${this.getCurrentPreset().label} (${this.getCurrentPreset().eloTag})`,
          onAction: () => {
            this.startMatch('ai');
          }
        })

        // 3. 次级行动：高通透液态玻璃胶囊按钮（同机双人面对面）
        LiquidGlassPillButton({
          icon: '⇅',
          label: '同机双人对弈',
          subLabel: '一台手机面对面 · 黑棋自动 180° 倒置',
          onAction: () => {
            this.tabletopOrientation = 'face_to_face';
            this.startMatch('local');
          }
        })

        // 极轻电影字幕注脚
        Text('FIDE FULL RULES  ·  NATIVE C++ NAPI')
          .fontSize(10)
          .fontWeight(FontWeight.Medium)
          .fontColor(AtelierPalette.SILVER_DIM)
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
  // 视图二：CINEMATIC 极简通透对弈舞台（轻盈悬空布局 + 强通透液态玻璃胶囊栏）
  // =========================================================================
  @Builder
  CinematicArenaView() {
    Column() {
      // 1. 顶部极简悬浮玻璃导航行（零粗边框，清爽透气）
      Row() {
        // 圆形液态玻璃返回键
        Stack({ alignContent: Alignment.Center }) {
          Text('←')
            .fontSize(18)
            .fontWeight(FontWeight.Medium)
            .fontColor(AtelierPalette.WARM_WHITE)
        }
        .width(40)
        .height(40)
        .borderRadius(AtelierMetrics.PILL_RADIUS)
        .backgroundEffect({
          radius: 26,
          saturation: 1.6,
          brightness: 1.12,
          color: 'rgba(255, 255, 255, 0.08)'
        })
        .border({
          width: { top: 1.1, bottom: 0.7, left: 0.7, right: 0.7 },
          color: {
            top: 'rgba(255, 255, 255, 0.52)',
            bottom: 'rgba(255, 255, 255, 0.14)',
            left: 'rgba(255, 255, 255, 0.16)',
            right: 'rgba(255, 255, 255, 0.16)'
          }
        })
        .onClick(() => {
          this.returnHome();
        })

        // 居中极简状态标题
        Column({ space: 2 }) {
          Text(
            this.gameMode === 'ai'
              ? `STOCKFISH · ${this.getCurrentPreset().label}`
              : (this.tabletopOrientation === 'face_to_face' ? 'TABLETOP · 面对面 180°' : 'TABLETOP · 经典同向')
          )
            .fontSize(10)
            .fontWeight(FontWeight.Medium)
            .fontColor(AtelierPalette.WARM_GOLD)
            .letterSpacing(1.6)

          Text(this.getStatusSubtitle())
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(
              (this.gameStatus === 'check' || this.gameStatus === 'checkmate')
                ? AtelierPalette.CHECK_STAMP
                : AtelierPalette.WARM_WHITE
            )
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Center)

        // 右侧轻量液态玻璃回合/评估徽章
        Row({ space: 4 }) {
          Text(this.gameMode === 'ai' ? this.evalLabel : `#${this.moveNumber}`)
            .fontSize(12.5)
            .fontWeight(FontWeight.Bold)
            .fontColor(AtelierPalette.WARM_GOLD)
        }
        .height(34)
        .padding({ left: 12, right: 12 })
        .borderRadius(AtelierMetrics.PILL_RADIUS)
        .backgroundEffect({
          radius: 26,
          saturation: 1.6,
          brightness: 1.12,
          color: 'rgba(255, 255, 255, 0.08)'
        })
        .border({
          width: { top: 1.0, bottom: 0.7, left: 0.7, right: 0.7 },
          color: {
            top: 'rgba(255, 255, 255, 0.45)',
            bottom: 'rgba(228, 192, 99, 0.28)',
            left: 'rgba(255, 255, 255, 0.14)',
            right: 'rgba(255, 255, 255, 0.14)'
          }
        })
      }
      .width('100%')
      .padding({ left: 18, right: 18, top: this.getTopSafeVp() + 8, bottom: 10 })

      // 2. 上方棋手信息条（同机面对面模式整体旋转 180°）
      this.PlayerQuietRow(true)

      // 3. 人机模式专属：极细 2vp 暖金胜势光丝（零臃肿感）
      if (this.gameMode === 'ai') {
        Row() {
          Row()
            .width(`${Math.round(this.evalWhiteRatio * 100)}%`)
            .height('100%')
            .backgroundColor(AtelierPalette.WARM_GOLD)
            .borderRadius(2)
            .animation({ duration: 280, curve: Curve.EaseOut })
        }
        .width(this.boardSizeVp)
        .height(2.5)
        .borderRadius(2)
        .backgroundColor('rgba(154, 166, 184, 0.22)')
        .margin({ top: 4, bottom: 8 })
      } else {
        Row().height(8)
      }

      // 4. 悬空圆角电影棋盘
      ChessBoardCanvas({
        boardVersion: this.boardVersion,
        moveAnimSeq: this.moveAnimSeq,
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

      // 5. 轻透横向 SAN 记谱流（无厚重边框）
      Row() {
        if (this.moveHistory.length === 0) {
          Text('轻触棋子开始对弈')
            .fontSize(11.5)
            .fontColor(AtelierPalette.SILVER_DIM)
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
                      .fontColor(AtelierPalette.SILVER_DIM)
                  }
                  Text(rec.san)
                    .fontSize(12)
                    .fontWeight(idx === this.moveHistory.length - 1 ? FontWeight.Bold : FontWeight.Regular)
                    .fontColor(
                      idx === this.moveHistory.length - 1
                        ? AtelierPalette.WARM_GOLD
                        : AtelierPalette.WARM_WHITE
                    )
                    .backgroundColor(
                      idx === this.moveHistory.length - 1
                        ? 'rgba(228, 192, 99, 0.16)'
                        : Color.Transparent
                    )
                    .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                    .borderRadius(AtelierMetrics.PILL_RADIUS)
                }
                .height(28)
                .alignItems(VerticalAlign.Center)
              }
            }, (rec: MoveRecord, idx: number) => `${idx}_${rec.uci}`)
          }
          .listDirection(Axis.Horizontal)
          .scrollBar(BarState.Off)
          .width('100%')
          .height(28)
        }
      }
      .width(this.boardSizeVp)
      .height(32)
      .margin({ top: 10, bottom: 4 })

      // 6. 下方棋手信息条
      this.PlayerQuietRow(false)

      Blank()

      // 7. 底部高通透悬浮液态玻璃控制胶囊（漂浮于暗场暖金/银蓝流动光带之上）
      FloatingLiquidGlassDock({
        actions: this.getDockActions(),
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

  /**
   * 极简清爽的棋手信息行（无重边框，同机面对面模式上方信息行自动旋转 180°）
   */
  @Builder
  PlayerQuietRow(isTopStrip: boolean) {
    Row({ space: 10 }) {
      // 柔和呼吸感行棋光点
      Row()
        .width(8)
        .height(8)
        .borderRadius(AtelierMetrics.PILL_RADIUS)
        .backgroundColor(
          this.currentTurn === this.getStripColor(isTopStrip) && !this.engine.isGameOver()
            ? AtelierPalette.WARM_GOLD
            : 'rgba(154, 166, 184, 0.25)'
        )
        .shadow(
          this.currentTurn === this.getStripColor(isTopStrip) && !this.engine.isGameOver()
            ? { radius: 10, color: 'rgba(228, 192, 99, 0.75)', offsetX: 0, offsetY: 0 }
            : { radius: 0, color: Color.Transparent, offsetX: 0, offsetY: 0 }
        )

      Text(this.getPlayerDisplayName(this.getStripColor(isTopStrip)))
        .fontSize(13.5)
        .fontWeight(
          this.currentTurn === this.getStripColor(isTopStrip) ? FontWeight.Medium : FontWeight.Regular
        )
        .fontColor(
          this.currentTurn === this.getStripColor(isTopStrip)
            ? AtelierPalette.WARM_WHITE
            : AtelierPalette.SILVER
        )

      // 吃子图标 + 子力领先徽标
      Row({ space: 4 }) {
        Text(
          this.getStripColor(isTopStrip) === 'w'
            ? this.formatCapturedGlyphs(this.materialSummary.whiteCaptured, 'b')
            : this.formatCapturedGlyphs(this.materialSummary.blackCaptured, 'w')
        )
          .fontSize(12.5)
          .fontColor(AtelierPalette.SILVER)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        if (this.getStripColor(isTopStrip) === 'w' && this.materialSummary.whiteAdvantage > 0) {
          Text(`+${this.materialSummary.whiteAdvantage}`)
            .fontSize(11)
            .fontWeight(FontWeight.Bold)
            .fontColor(AtelierPalette.WARM_GOLD)
        } else if (this.getStripColor(isTopStrip) === 'b' && this.materialSummary.whiteAdvantage < 0) {
          Text(`+${Math.abs(this.materialSummary.whiteAdvantage)}`)
            .fontSize(11)
            .fontWeight(FontWeight.Bold)
            .fontColor(AtelierPalette.WARM_GOLD)
        }
      }
      .layoutWeight(1)

      if (this.gameMode === 'ai' && this.isAiSide(this.getStripColor(isTopStrip)) && this.evalDepth > 0) {
        Text(`D${this.evalDepth}`)
          .fontSize(10.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(AtelierPalette.SILVER_DIM)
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
  // 暗场高通透液态玻璃弹层 1：兵升变选择器（面对面模式黑方自动 180° 倒置）
  // =========================================================================
  @Builder
  PromotionGlassOverlay() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('rgba(5, 6, 10, 0.54)')
        .onClick(() => {
          this.pendingPromotionMoves = [];
        })

      Stack({ alignContent: Alignment.Top }) {
        Column({ space: 16 }) {
          Text('PROMOTION  ·  兵升变')
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(AtelierPalette.WARM_GOLD)
            .letterSpacing(2.2)
            .width('100%')
            .textAlign(TextAlign.Center)

          Row({ space: 10 }) {
            ForEach(PROMOTION_CHOICES, (choice: PromotionChoice) => {
              Column({ space: 4 }) {
                Text(this.currentTurn === 'w' ? choice.glyphWhite : choice.glyphBlack)
                  .fontSize(30)
                  .fontColor(AtelierPalette.WARM_WHITE)
                Text(choice.zhLabel)
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(AtelierPalette.WARM_GOLD)
              }
              .layoutWeight(1)
              .height(78)
              .justifyContent(FlexAlign.Center)
              .borderRadius(16)
              .backgroundColor('rgba(255, 255, 255, 0.08)')
              .border({
                width: { top: 1, bottom: 0.7, left: 0.7, right: 0.7 },
                color: {
                  top: 'rgba(255, 255, 255, 0.35)',
                  bottom: 'rgba(228, 192, 99, 0.25)',
                  left: 'rgba(255, 255, 255, 0.12)',
                  right: 'rgba(255, 255, 255, 0.12)'
                }
              })
              .onClick(() => {
                this.selectPromotion(choice.kind);
              })
            }, (choice: PromotionChoice) => choice.kind)
          }
          .width('100%')
        }
        .width('100%')
        .padding(22)
        .borderRadius(AtelierMetrics.SHEET_RADIUS)
        .backgroundEffect({
          radius: 40,
          saturation: 1.85,
          brightness: 1.15,
          color: AtelierPalette.GLASS_SHEET_FILL
        })
        .systemMaterial(this.sheetGlassMaterial)
        .border({
          width: { top: 1.3, bottom: 0.9, left: 0.8, right: 0.8 },
          color: {
            top: AtelierPalette.GLASS_GLINT_TOP,
            bottom: AtelierPalette.GLASS_GLINT_GOLD,
            left: AtelierPalette.GLASS_GLINT_SIDE,
            right: AtelierPalette.GLASS_GLINT_SIDE
          }
        })
        .shadow({ radius: 44, color: 'rgba(0, 0, 0, 0.65)', offsetX: 0, offsetY: 16 })

        Row()
          .width('52%')
          .height(1.1)
          .linearGradient({
            angle: 90,
            colors: [
              ['rgba(255, 255, 255, 0.0)', 0.0],
              ['rgba(255, 255, 255, 0.85)', 0.5],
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
  // 暗场高通透液态玻璃弹层 2：局内快捷设定面板
  // =========================================================================
  @Builder
  SettingsGlassOverlay() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('rgba(5, 6, 10, 0.52)')
        .onClick(() => {
          this.showSettingsSheet = false;
        })

      Stack({ alignContent: Alignment.Top }) {
        Column({ space: 18 }) {
          Row()
            .width(38)
            .height(4)
            .borderRadius(2)
            .backgroundColor('rgba(243, 239, 232, 0.28)')

          Row() {
            Column({ space: 2 }) {
              Text('SETTINGS')
                .fontSize(10)
                .fontWeight(FontWeight.Medium)
                .fontColor(AtelierPalette.WARM_GOLD)
                .letterSpacing(2.0)
              Text('对局设定')
                .fontSize(18)
                .fontWeight(FontWeight.Medium)
                .fontColor(AtelierPalette.WARM_WHITE)
            }
            .alignItems(HorizontalAlign.Start)

            Blank()

            Text('完成')
              .fontSize(13.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(AtelierPalette.WARM_GOLD)
              .padding({ left: 14, right: 14, top: 6, bottom: 6 })
              .borderRadius(AtelierMetrics.PILL_RADIUS)
              .backgroundColor('rgba(228, 192, 99, 0.14)')
              .onClick(() => {
                this.showSettingsSheet = false;
              })
          }
          .width('100%')

          // 模式切换胶囊
          Row({ space: 6 }) {
            Text('人机 Stockfish')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.gameMode === 'ai' ? AtelierPalette.FILM_BLACK : AtelierPalette.WARM_WHITE)
              .backgroundColor(this.gameMode === 'ai' ? AtelierPalette.WARM_GOLD : 'rgba(255, 255, 255, 0.06)')
              .textAlign(TextAlign.Center)
              .layoutWeight(1)
              .height(42)
              .borderRadius(AtelierMetrics.PILL_RADIUS)
              .onClick(() => {
                if (this.gameMode !== 'ai') {
                  this.startMatch('ai');
                }
              })

            Text('同机双人 2P')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.gameMode === 'local' ? AtelierPalette.FILM_BLACK : AtelierPalette.WARM_WHITE)
              .backgroundColor(this.gameMode === 'local' ? AtelierPalette.WARM_GOLD : 'rgba(255, 255, 255, 0.06)')
              .textAlign(TextAlign.Center)
              .layoutWeight(1)
              .height(42)
              .borderRadius(AtelierMetrics.PILL_RADIUS)
              .onClick(() => {
                if (this.gameMode !== 'local') {
                  this.startMatch('local');
                }
              })
          }
          .width('100%')
          .padding(4)
          .borderRadius(AtelierMetrics.PILL_RADIUS)
          .backgroundColor('rgba(255, 255, 255, 0.05)')

          if (this.gameMode === 'ai') {
            Column({ space: 8 }) {
              Text(`STOCKFISH 棋力  ·  ${this.getCurrentPreset().eloTag}`)
                .fontSize(10.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(AtelierPalette.SILVER)
                .letterSpacing(1.2)
                .width('100%')

              Row({ space: 4 }) {
                ForEach(AI_DIFFICULTY_PRESETS, (preset: AiDifficultyPreset, index: number) => {
                  Text(preset.label)
                    .fontSize(12)
                    .fontWeight(this.selectedDifficultyIdx === index ? FontWeight.Bold : FontWeight.Regular)
                    .fontColor(this.selectedDifficultyIdx === index ? AtelierPalette.WARM_GOLD : AtelierPalette.SILVER)
                    .textAlign(TextAlign.Center)
                    .layoutWeight(1)
                    .height(36)
                    .borderRadius(AtelierMetrics.PILL_RADIUS)
                    .backgroundColor(
                      this.selectedDifficultyIdx === index
                        ? 'rgba(228, 192, 99, 0.16)'
                        : 'rgba(255, 255, 255, 0.05)'
                    )
                    .border({
                      width: this.selectedDifficultyIdx === index ? 0.9 : 0,
                      color: this.selectedDifficultyIdx === index ? 'rgba(228, 192, 99, 0.5)' : Color.Transparent
                    })
                    .onClick(() => {
                      this.selectedDifficultyIdx = index;
                    })
                }, (preset: AiDifficultyPreset) => preset.id)
              }
              .width('100%')
            }
          }

          Row({ space: 10 }) {
            Button(this.boardFlipped ? '还原棋盘方向' : '翻转棋盘 180°')
              .type(ButtonType.Capsule)
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(AtelierPalette.WARM_WHITE)
              .backgroundColor('rgba(255, 255, 255, 0.10)')
              .border({ width: 0.8, color: 'rgba(255, 255, 255, 0.24)' })
              .height(44)
              .layoutWeight(1)
              .onClick(() => {
                this.boardFlipped = !this.boardFlipped;
                this.boardVersion++;
                this.showSettingsSheet = false;
              })

            if (this.gameMode === 'local') {
              Button(this.tabletopOrientation === 'face_to_face' ? '切至同向视角' : '切至面对面')
                .type(ButtonType.Capsule)
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(AtelierPalette.FILM_BLACK)
                .backgroundColor(AtelierPalette.WARM_GOLD)
                .height(44)
                .layoutWeight(1)
                .onClick(() => {
                  this.tabletopOrientation = this.tabletopOrientation === 'face_to_face' ? 'classic' : 'face_to_face';
                  this.boardVersion++;
                  this.showSettingsSheet = false;
                })
            } else {
              Button(this.humanColor === 'w' ? '换执黑重开' : '换执白重开')
                .type(ButtonType.Capsule)
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(AtelierPalette.FILM_BLACK)
                .backgroundColor(AtelierPalette.WARM_GOLD)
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
        .width('100%')
        .padding({ left: 22, right: 22, top: 14, bottom: 24 })
        .borderRadius(AtelierMetrics.SHEET_RADIUS)
        .backgroundEffect({
          radius: 42,
          saturation: 1.9,
          brightness: 1.16,
          color: AtelierPalette.GLASS_SHEET_FILL
        })
        .systemMaterial(this.sheetGlassMaterial)
        .linearGradient({
          angle: 180,
          colors: [
            ['rgba(255, 255, 255, 0.14)', 0.0],
            ['rgba(255, 255, 255, 0.03)', 0.35],
            ['rgba(20, 24, 33, 0.08)', 1.0]
          ]
        })
        .border({
          width: { top: 1.3, bottom: 0.9, left: 0.85, right: 0.85 },
          color: {
            top: AtelierPalette.GLASS_GLINT_TOP,
            bottom: AtelierPalette.GLASS_GLINT_GOLD,
            left: AtelierPalette.GLASS_GLINT_SIDE,
            right: AtelierPalette.GLASS_GLINT_SIDE
          }
        })
        .shadow({ radius: 46, color: 'rgba(0, 0, 0, 0.65)', offsetX: 0, offsetY: -8 })

        Row()
          .width('56%')
          .height(1.1)
          .linearGradient({
            angle: 90,
            colors: [
              ['rgba(255, 255, 255, 0.0)', 0.0],
              ['rgba(255, 255, 255, 0.85)', 0.5],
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
  // 暗场高通透液态玻璃弹层 3：终局电影字幕结算卡
  // =========================================================================
  @Builder
  ResultGlassOverlay() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('rgba(5, 6, 10, 0.58)')
        .onClick(() => {
          this.showResultSheet = false;
        })

      Stack({ alignContent: Alignment.Top }) {
        Column({ space: 14 }) {
          Text('FINALE  ·  终局')
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(AtelierPalette.WARM_GOLD)
            .letterSpacing(2.4)

          Text(this.getGameOverHeadline())
            .fontSize(38)
            .fontWeight(FontWeight.Medium)
            .fontColor(AtelierPalette.WARM_WHITE)
            .letterSpacing(-0.5)

          Text(`${this.getGameOverSubtitle()}  ·  共 ${this.moveHistory.length} 步`)
            .fontSize(12)
            .fontColor(AtelierPalette.SILVER)
            .margin({ bottom: 8 })

          CinematicGoldButton({
            icon: '↻',
            label: '再来一局',
            onAction: () => {
              this.startMatch(this.gameMode);
            }
          })

          Button('返回首页')
            .type(ButtonType.Capsule)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(AtelierPalette.WARM_WHITE)
            .backgroundColor('rgba(255, 255, 255, 0.10)')
            .border({ width: 0.9, color: 'rgba(255, 255, 255, 0.25)' })
            .width('100%')
            .height(48)
            .onClick(() => {
              this.returnHome();
            })
        }
        .width('100%')
        .padding(26)
        .alignItems(HorizontalAlign.Center)
        .borderRadius(AtelierMetrics.SHEET_RADIUS)
        .backgroundEffect({
          radius: 42,
          saturation: 1.9,
          brightness: 1.15,
          color: AtelierPalette.GLASS_SHEET_FILL
        })
        .systemMaterial(this.sheetGlassMaterial)
        .border({
          width: { top: 1.3, bottom: 0.9, left: 0.85, right: 0.85 },
          color: {
            top: AtelierPalette.GLASS_GLINT_TOP,
            bottom: AtelierPalette.GLASS_GLINT_GOLD,
            left: AtelierPalette.GLASS_GLINT_SIDE,
            right: AtelierPalette.GLASS_GLINT_SIDE
          }
        })
        .shadow({ radius: 48, color: 'rgba(0, 0, 0, 0.68)', offsetX: 0, offsetY: 18 })

        Row()
          .width('56%')
          .height(1.1)
          .linearGradient({
            angle: 90,
            colors: [
              ['rgba(255, 255, 255, 0.0)', 0.0],
              ['rgba(255, 255, 255, 0.85)', 0.5],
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
}
