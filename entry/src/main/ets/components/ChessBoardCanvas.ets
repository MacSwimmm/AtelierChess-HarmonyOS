/**
 * 电影暗场矢量国际象棋棋盘（双层 GPU 合成零卡顿引擎）
 * 架构亮点：
 * 1. 底层静态棋盘 Canvas 仅在棋局变更时绘制一次（飞行过程中 JS 线程 0 重绘，彻底消灭 32 子逐帧重绘卡顿）
 * 2. 顶层常驻轻量化 GPU 飞行合成层（主飞行棋子、易位车、被吃棋子淡出、落盘暖金涟漪圆环），
 *    全部由 HarmonyOS 原生 RenderService GPU 合成器以 curves.springMotion 驱动 60/120Hz 满帧插值，丝滑如镜。
 */
import { curves } from '@kit.ArkUI';
import {
  ChessMove,
  FILES,
  GameMode,
  Piece,
  PieceColor,
  PieceKind,
  RANKS,
  SquareCoord,
  TabletopOrientation
} from '../engine/ChessTypes';
import {
  analyzeTacticalBoard,
  evaluateMoveSafety,
  MoveSafetyLevel,
  TacticalBoardMap
} from '../engine/TacticalAnalyzer';
import {
  AtelierMetrics,
  AtelierThemeColors,
  BoardSkinId,
  BoardSkinPalette,
  getAtelierTheme,
  PieceSkinId,
  resolveBoardSkinColors,
  resolvePieceSkinPalette,
  ThemeMode
} from '../model/AtelierTheme';

@Component
export struct ChessBoardCanvas {
  @Prop @Watch('onPropsChanged') boardSize: number = 340;
  @Prop @Watch('onPropsChanged') boardFlipped: boolean = false;
  @Prop @Watch('onPropsChanged') gameMode: GameMode = 'ai';
  @Prop @Watch('onPropsChanged') tabletopOrientation: TabletopOrientation = 'face_to_face';
  @Prop @Watch('onPropsChanged') selectedSquare: SquareCoord | undefined = undefined;
  @Prop @Watch('onPropsChanged') legalTargets: ChessMove[] = [];
  @Prop @Watch('onPropsChanged') lastMove: ChessMove | undefined = undefined;
  @Prop @Watch('onPropsChanged') hintMove: ChessMove | undefined = undefined;
  @Prop @Watch('onPropsChanged') checkedKingSquare: SquareCoord | undefined = undefined;
  @Prop @Watch('onPropsChanged') boardMatrix: (Piece | undefined)[][] = [];
  @Prop @Watch('onPropsChanged') themeMode: ThemeMode = 'light';
  @Prop @Watch('onPropsChanged') boardSkinId: BoardSkinId = 'atelier';
  @Prop @Watch('onPropsChanged') pieceSkinId: PieceSkinId = 'atelier';
  @Prop @Watch('onPropsChanged') moveAnimSeq: number = 0;
  @Prop @Watch('onPropsChanged') boardVersion: number = 0;
  @Prop @Watch('onPropsChanged') tacticalSightEnabled: boolean = false;

  onSquareTap: (row: number, col: number) => void = () => {};
  onPieceLanded: (isCapture: boolean) => void = () => {};

  private t(): AtelierThemeColors {
    return getAtelierTheme(this.themeMode);
  }

  private boardColors(): BoardSkinPalette {
    return resolveBoardSkinColors(this.boardSkinId, this.t());
  }

  // 底层静态棋盘 Canvas
  private baseSettings: RenderingContextSettings = new RenderingContextSettings(true);
  private baseCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.baseSettings);
  private isBaseReady: boolean = false;

  // 顶层常驻 GPU 合成微画布（仅绘单枚棋子，零挂载闪烁、零逐帧重绘）
  private flySettings: RenderingContextSettings = new RenderingContextSettings(true);
  private flyCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.flySettings);
  private isFlyReady: boolean = false;

  private rookSettings: RenderingContextSettings = new RenderingContextSettings(true);
  private rookCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.rookSettings);
  private isRookReady: boolean = false;

  private capSettings: RenderingContextSettings = new RenderingContextSettings(true);
  private capCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.capSettings);
  private isCapReady: boolean = false;

  // GPU 合成层驱动状态（仅变换 translate / scale / opacity，由系统渲染服务满帧合成）
  @State private flyVisible: boolean = false;
  @State private flyX: number = 0;
  @State private flyY: number = 0;
  @State private flyScale: number = 1.0;

  @State private rookVisible: boolean = false;
  @State private rookX: number = 0;
  @State private rookY: number = 0;

  @State private capVisible: boolean = false;
  @State private capX: number = 0;
  @State private capY: number = 0;
  @State private capOpacity: number = 0;
  @State private capScale: number = 1.0;

  @State private rippleVisible: boolean = false;
  @State private rippleX: number = 0;
  @State private rippleY: number = 0;
  @State private rippleScale: number = 0.4;
  @State private rippleOpacity: number = 0;

  // 落盘「跃金星漪」次级流金光环 + 6 向碎金微粒迸散 + 棋盘顶边流金扫光
  @State private goldHaloScale: number = 0.3;
  @State private goldHaloOpacity: number = 0;
  @State private sparkBurstSpread: number = 0;
  @State private sparkBurstOpacity: number = 0;
  @State private sparkBurstCapture: boolean = false;
  @State private rimSheenSweep: boolean = false;

  private readonly sparkAngles: number[] = [0, 60, 120, 180, 240, 300];

  // 动画代数防抖与状态追踪
  private pendingSyncTimer: number = -1;
  private rimSheenTimer: number = -1;
  private animTimers: number[] = [];
  private animGeneration: number = 0;
  private lastAnimatedSeq: number = 0;
  private hiddenDestPrimary: SquareCoord | undefined = undefined;
  private hiddenDestRook: SquareCoord | undefined = undefined;
  private animVisualSignature: string = '';

  private buildVisualSignature(): string {
    return `${this.boardFlipped ? '1' : '0'}_${Math.round(this.boardSize)}_${this.themeMode}_${this.pieceSkinId}_${this.tabletopOrientation}`;
  }

  aboutToAppear(): void {
    const uiCtx = this.getUIContext();
    this.rimSheenTimer = setTimeout(() => {
      this.rimSheenTimer = -1;
      uiCtx.animateTo({
        duration: 6800,
        curve: Curve.EaseInOut,
        iterations: -1,
        playMode: PlayMode.Alternate
      }, () => {
        this.rimSheenSweep = true;
      });
    }, 120);
  }

  aboutToDisappear(): void {
    this.clearScheduledTimers();
    if (this.rimSheenTimer !== -1) {
      clearTimeout(this.rimSheenTimer);
      this.rimSheenTimer = -1;
    }
    if (this.pendingSyncTimer !== -1) {
      clearTimeout(this.pendingSyncTimer);
      this.pendingSyncTimer = -1;
    }
  }

  private clearScheduledTimers(): void {
    for (const id of this.animTimers) {
      clearTimeout(id);
    }
    this.animTimers = [];
  }

  private getCellSize(): number {
    return this.boardSize / 8.0;
  }

  onPropsChanged(): void {
    if (!this.isBaseReady) {
      return;
    }
    if (this.pendingSyncTimer !== -1) {
      clearTimeout(this.pendingSyncTimer);
    }
    this.pendingSyncTimer = setTimeout(() => {
      this.pendingSyncTimer = -1;
      if (this.isBaseReady) {
        this.processBoardUpdate();
      }
    }, 0);
  }

  private processBoardUpdate(): void {
    if (this.moveAnimSeq === 0) {
      // 重置或悔棋：立刻收起飞行层并绘制干净静态棋盘
      this.cancelActiveAnimations();
      this.lastAnimatedSeq = 0;
      this.drawBaseBoard();
      return;
    }

    if (this.moveAnimSeq !== this.lastAnimatedSeq && this.lastMove) {
      this.lastAnimatedSeq = this.moveAnimSeq;
      this.launchGpuMoveAnimation(this.lastMove);
      return;
    }

    // 若飞行动画期间棋盘翻转、尺寸变化、主题或皮肤切换，立即中止旧飞行层，避免坐标或材质错位
    if ((this.flyVisible || this.rookVisible || this.capVisible) &&
      this.buildVisualSignature() !== this.animVisualSignature) {
      this.cancelActiveAnimations();
    }

    // 常规交互（选子、提示箭头、翻转等）：直接刷新底层静态棋盘
    this.drawBaseBoard();
  }

  private cancelActiveAnimations(): void {
    this.animGeneration++;
    this.clearScheduledTimers();
    this.hiddenDestPrimary = undefined;
    this.hiddenDestRook = undefined;
    this.flyVisible = false;
    this.rookVisible = false;
    this.capVisible = false;
    this.rippleVisible = false;
    this.goldHaloOpacity = 0;
    this.sparkBurstOpacity = 0;
  }

  /**
   * 触发原生 GPU 合成器驱动的满帧落盘动画（零 JS 逐帧重绘）
   */
  private launchGpuMoveAnimation(move: ChessMove): void {
    this.cancelActiveAnimations();
    const cell = this.getCellSize();
    if (!this.isFlyReady || cell <= 0) {
      // 飞行画布尚未就绪时直接绘制完整静态棋盘，避免目标棋子短暂消失
      this.drawBaseBoard();
      return;
    }

    const gen = this.animGeneration;
    this.animVisualSignature = this.buildVisualSignature();
    const isFaceToFace = this.gameMode === 'local' && this.tabletopOrientation === 'face_to_face';
    const topSeatColor: PieceColor = this.boardFlipped ? 'w' : 'b';
    const uiCtx = this.getUIContext();

    // 1. 标记目标格棋子暂时隐藏（改由顶层 GPU 飞行画布承载），重绘一次底层静态盘面
    this.hiddenDestPrimary = { row: move.toRow, col: move.toCol };
    let rookFromCol = -1;
    let rookToCol = -1;
    if (move.isCastleKingside) {
      rookFromCol = 7;
      rookToCol = 5;
      if (this.isRookReady) {
        this.hiddenDestRook = { row: move.fromRow, col: 5 };
      }
    } else if (move.isCastleQueenside) {
      rookFromCol = 0;
      rookToCol = 3;
      if (this.isRookReady) {
        this.hiddenDestRook = { row: move.fromRow, col: 3 };
      }
    }
    this.drawBaseBoard();

    // 2. 在顶层微型画布上一次性绘制主飞行棋子
    const landedKind: PieceKind = move.promotion ? move.promotion : move.piece.kind;
    const primaryRot = isFaceToFace && move.piece.color === topSeatColor;
    this.drawSingleOverlayPiece(this.flyCtx, landedKind, move.piece.color, cell, primaryRot);

    const fromV = this.toVisual(move.fromRow, move.fromCol);
    const toV = this.toVisual(move.toRow, move.toCol);
    const startX = fromV.col * cell;
    const startY = fromV.row * cell;
    const endX = toV.col * cell;
    const endY = toV.row * cell;

    // 先将飞行层无动画归位至起点
    this.flyX = startX;
    this.flyY = startY;
    this.flyScale = 1.0;
    this.flyVisible = true;

    // 3. 若为王车易位，同步准备易位车飞行层
    let rookEndX = 0;
    let rookEndY = 0;
    if (rookFromCol >= 0 && this.isRookReady) {
      this.drawSingleOverlayPiece(this.rookCtx, 'r', move.piece.color, cell, primaryRot);
      const rFromV = this.toVisual(move.fromRow, rookFromCol);
      const rToV = this.toVisual(move.fromRow, rookToCol);
      this.rookX = rFromV.col * cell;
      this.rookY = rFromV.row * cell;
      rookEndX = rToV.col * cell;
      rookEndY = rToV.row * cell;
      this.rookVisible = true;
    }

    // 4. 若发生吃子，在被吃格放置渐隐淡出层
    if (move.captured && this.isCapReady) {
      const capRow = move.isEnPassant ? move.fromRow : move.toRow;
      const capCol = move.toCol;
      const capV = this.toVisual(capRow, capCol);
      const capRot = isFaceToFace && move.captured.color === topSeatColor;
      this.drawSingleOverlayPiece(this.capCtx, move.captured.kind, move.captured.color, cell, capRot);
      this.capX = capV.col * cell;
      this.capY = capV.row * cell;
      this.capOpacity = 1.0;
      this.capScale = 1.0;
      this.capVisible = true;
    }

    // 5. 下一帧启动原生 GPU 合成器弹簧插值动画（确保起点先提交给渲染管线）
    const startTimer = setTimeout(() => {
      if (gen !== this.animGeneration) {
        return;
      }

      // 主位移：近临界阻尼弹簧（360ms 丝绒减速、零生硬回弹）
      uiCtx.animateTo({
        curve: curves.springMotion(0.36, 0.94)
      }, () => {
        this.flyX = endX;
        this.flyY = endY;
        if (rookFromCol >= 0) {
          this.rookX = rookEndX;
          this.rookY = rookEndY;
        }
      });

      // 立体轻抬弧度：前 135ms 微微抬起至 1.13，后 225ms 轻柔落盘回正
      uiCtx.animateTo({
        duration: 135,
        curve: Curve.EaseOut
      }, () => {
        this.flyScale = 1.13;
      });

      const settleTimer = setTimeout(() => {
        if (gen !== this.animGeneration) {
          return;
        }
        uiCtx.animateTo({
          duration: 225,
          curve: Curve.EaseInOut
        }, () => {
          this.flyScale = 1.0;
        });
      }, 135);
      this.animTimers.push(settleTimer);

      // 被吃棋子平滑渐隐微缩
      if (move.captured) {
        uiCtx.animateTo({
          duration: 240,
          curve: Curve.EaseOut
        }, () => {
          this.capOpacity = 0.0;
          this.capScale = 0.80;
        });
      }

      // 落盘瞬间触发「跃金星漪」双环涟漪 + 6 向碎金迸散（260ms 触盘时与音效/震感精准对齐）
      const rippleTimer = setTimeout(() => {
        if (gen !== this.animGeneration) {
          return;
        }
        const isCap = move.captured !== undefined;
        // 棋子触盘瞬间：“哒”声 + 同步触感（与涟漪帧对齐）
        this.onPieceLanded(isCap);
        this.rippleX = endX;
        this.rippleY = endY;
        this.rippleScale = 0.42;
        this.rippleOpacity = isCap ? 0.85 : 0.72;
        this.goldHaloScale = 0.30;
        this.goldHaloOpacity = isCap ? 0.90 : 0.68;
        this.sparkBurstCapture = isCap;
        this.sparkBurstSpread = 0.0;
        this.sparkBurstOpacity = isCap ? 0.95 : 0.78;
        this.rippleVisible = true;

        const rippleAnimTimer = setTimeout(() => {
          if (gen !== this.animGeneration) {
            return;
          }
          uiCtx.animateTo({
            duration: 420,
            curve: Curve.EaseOut
          }, () => {
            this.rippleScale = isCap ? 1.48 : 1.32;
            this.rippleOpacity = 0.0;
            this.sparkBurstSpread = 1.0;
            this.sparkBurstOpacity = 0.0;
          });
        }, 16);
        this.animTimers.push(rippleAnimTimer);

        const goldHaloTimer = setTimeout(() => {
          if (gen !== this.animGeneration) {
            return;
          }
          uiCtx.animateTo({
            duration: 480,
            curve: Curve.EaseOut
          }, () => {
            this.goldHaloScale = isCap ? 1.72 : 1.50;
            this.goldHaloOpacity = 0.0;
          });
        }, 55);
        this.animTimers.push(goldHaloTimer);
      }, 260);
      this.animTimers.push(rippleTimer);

      // 落盘落地收尾：将棋子无缝交还底层静态画布
      const finishTimer = setTimeout(() => {
        if (gen !== this.animGeneration) {
          return;
        }
        this.hiddenDestPrimary = undefined;
        this.hiddenDestRook = undefined;
        this.drawBaseBoard();
        this.flyVisible = false;
        this.rookVisible = false;
        this.capVisible = false;
      }, 420);
      this.animTimers.push(finishTimer);

      const cleanRippleTimer = setTimeout(() => {
        if (gen !== this.animGeneration) {
          return;
        }
        this.rippleVisible = false;
      }, 680);
      this.animTimers.push(cleanRippleTimer);
    }, 16);
    this.animTimers.push(startTimer);
  }

  private drawSingleOverlayPiece(
    ctx: CanvasRenderingContext2D,
    kind: PieceKind,
    color: PieceColor,
    cell: number,
    rotate180: boolean
  ): void {
    ctx.clearRect(0, 0, cell, cell);
    this.drawPiece(ctx, kind, color, cell / 2, cell / 2, cell, rotate180, 1.0, 4.2, 0.34);
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      // 1. 底层静态棋盘（仅变更时绘制一次）
      Canvas(this.baseCtx)
        .width(this.boardSize)
        .height(this.boardSize)
        .onReady(() => {
          this.isBaseReady = true;
          this.processBoardUpdate();
        })
        .onAreaChange((_oldVal: Area, _newVal: Area) => {
          if (this.isBaseReady) {
            this.onPropsChanged();
          }
        })

      // 2. 落盘「跃金星漪」主色光环 + 次级流金光环 + 6 向碎金微光迸散（纯 GPU 合成）
      Stack({ alignContent: Alignment.Center }) {
        Circle()
          .width(this.getCellSize() * 0.78)
          .height(this.getCellSize() * 0.78)
          .fill(Color.Transparent)
          .stroke(this.t().accent)
          .strokeWidth(2.0)
      }
      .width(this.getCellSize())
      .height(this.getCellSize())
      .translate({ x: this.rippleX, y: this.rippleY })
      .scale({ x: this.rippleScale, y: this.rippleScale })
      .opacity(this.rippleVisible ? this.rippleOpacity : 0)
      .hitTestBehavior(HitTestMode.None)

      Stack({ alignContent: Alignment.Center }) {
        Circle()
          .width(this.getCellSize() * 0.84)
          .height(this.getCellSize() * 0.84)
          .fill(Color.Transparent)
          .stroke(this.t().isDark ? '#F3CF74' : '#D8AE56')
          .strokeWidth(1.4)
      }
      .width(this.getCellSize())
      .height(this.getCellSize())
      .translate({ x: this.rippleX, y: this.rippleY })
      .scale({ x: this.goldHaloScale, y: this.goldHaloScale })
      .opacity(this.rippleVisible ? this.goldHaloOpacity : 0)
      .hitTestBehavior(HitTestMode.None)

      if (this.rippleVisible) {
        Stack({ alignContent: Alignment.Center }) {
          ForEach(this.sparkAngles, (deg: number) => {
            Row()
              .width(this.sparkBurstCapture ? 4.8 : 3.8)
              .height(this.sparkBurstCapture ? 4.8 : 3.8)
              .borderRadius(999)
              .backgroundColor(this.t().isDark ? '#FFE69E' : '#F2C96B')
              .shadow({
                radius: 7,
                color: this.t().isDark ? 'rgba(243, 207, 116, 0.92)' : 'rgba(214, 166, 72, 0.85)',
                offsetX: 0,
                offsetY: 0
              })
              .translate({
                x: Math.cos(deg * Math.PI / 180) * this.getCellSize() * (this.sparkBurstCapture ? 0.68 : 0.52) * this.sparkBurstSpread,
                y: Math.sin(deg * Math.PI / 180) * this.getCellSize() * (this.sparkBurstCapture ? 0.68 : 0.52) * this.sparkBurstSpread
              })
              .scale({
                x: 1.0 - 0.55 * this.sparkBurstSpread,
                y: 1.0 - 0.55 * this.sparkBurstSpread
              })
          }, (deg: number) => `spark_${deg}`)
        }
        .width(this.getCellSize())
        .height(this.getCellSize())
        .translate({ x: this.rippleX, y: this.rippleY })
        .opacity(this.sparkBurstOpacity)
        .hitTestBehavior(HitTestMode.None)
      }

      // 3. 被吃棋子渐隐层（原生 GPU 合成淡出）
      Canvas(this.capCtx)
        .width(this.getCellSize())
        .height(this.getCellSize())
        .translate({ x: this.capX, y: this.capY })
        .scale({ x: this.capScale, y: this.capScale })
        .opacity(this.capVisible ? this.capOpacity : 0)
        .enabled(false)
        .hitTestBehavior(HitTestMode.None)
        .onReady(() => {
          this.isCapReady = true;
        })

      // 4. 王车易位车同步滑行层（原生 GPU 合成位移动画）
      Canvas(this.rookCtx)
        .width(this.getCellSize())
        .height(this.getCellSize())
        .translate({ x: this.rookX, y: this.rookY })
        .opacity(this.rookVisible ? 1 : 0)
        .enabled(false)
        .hitTestBehavior(HitTestMode.None)
        .onReady(() => {
          this.isRookReady = true;
        })

      // 5. 主飞行棋子层（原生 GPU 合成弹簧位移 + 立体微抬缩放）
      Canvas(this.flyCtx)
        .width(this.getCellSize())
        .height(this.getCellSize())
        .translate({ x: this.flyX, y: this.flyY })
        .scale({ x: this.flyScale, y: this.flyScale })
        .opacity(this.flyVisible ? 1 : 0)
        .enabled(false)
        .hitTestBehavior(HitTestMode.None)
        .onReady(() => {
          this.isFlyReady = true;
        })
      // 6. 棋盘顶边「浮光掠影」极慢流金扫光（独立平移容器 + 显式 animateTo，尺寸/主题变化不触发抽搐）
      Stack() {
        Row()
          .width('100%')
          .height(1.8)
          .linearGradient({
            angle: 90,
            colors: [
              ['rgba(255, 255, 255, 0.0)', 0.0],
              [this.t().isDark ? 'rgba(243, 207, 116, 0.85)' : 'rgba(255, 245, 210, 0.96)', 0.5],
              ['rgba(255, 255, 255, 0.0)', 1.0]
            ]
          })
      }
      .width('44%')
      .height(2)
      .translate({
        x: this.rimSheenSweep ? '155%' : '-45%',
        y: 0.6
      })
      .enabled(false)
      .hitTestBehavior(HitTestMode.None)

      // 7. 顶层全盘透明触控接收层（始终高于所有动画/特效 Canvas，彻底杜绝 HarmonyOS 上动画残余层拦截落子/吃子点击）
      Column()
        .width(this.boardSize)
        .height(this.boardSize)
        .backgroundColor(Color.Transparent)
        .onClick((event: ClickEvent) => {
          const cellSize = this.getCellSize();
          if (cellSize <= 0 || !Number.isFinite(cellSize)) {
            return;
          }
          const visualCol = Math.floor(event.x / cellSize);
          const visualRow = Math.floor(event.y / cellSize);
          if (
            !Number.isFinite(visualCol) ||
            !Number.isFinite(visualRow) ||
            visualCol < 0 ||
            visualCol > 7 ||
            visualRow < 0 ||
            visualRow > 7
          ) {
            return;
          }
          const boardRow = this.boardFlipped ? 7 - visualRow : visualRow;
          const boardCol = this.boardFlipped ? 7 - visualCol : visualCol;
          this.onSquareTap(boardRow, boardCol);
        })
    }
    .width(this.boardSize)
    .height(this.boardSize)
    .borderRadius(AtelierMetrics.BOARD_RADIUS)
    .clip(true)
    .backgroundColor(this.boardColors().boardFrameBg)
    .border({
      width: { top: 1.4, bottom: 1.0, left: 1.0, right: 1.0 },
      color: {
        top: this.t().boardRimTop,
        bottom: this.t().boardRimBottom,
        left: this.t().boardRimSide,
        right: this.t().boardRimSide
      }
    })
    .shadow({
      radius: 38,
      color: this.t().boardShadow,
      offsetX: 0,
      offsetY: 16
    })
  }

  private drawBaseBoard(): void {
    const size = this.boardSize;
    if (size <= 0) {
      return;
    }
    const cell = size / 8.0;
    const ctx = this.baseCtx;
    ctx.clearRect(0, 0, size, size);

    const theme = this.t();
    const skin = this.boardColors();
    // 1. 64 棋格底色（支持多套材质皮肤与细腻木纹/石纹肌理）
    for (let vr = 0; vr < 8; vr++) {
      for (let vc = 0; vc < 8; vc++) {
        const br = this.boardFlipped ? 7 - vr : vr;
        const bc = this.boardFlipped ? 7 - vc : vc;
        const isLight = (br + bc) % 2 === 0;
        ctx.fillStyle = isLight ? skin.boardLight : skin.boardDark;
        ctx.fillRect(vc * cell, vr * cell, cell + 0.5, cell + 0.5);
      }
    }
    if (skin.grainTint.length > 0) {
      ctx.save();
      ctx.strokeStyle = skin.grainTint;
      ctx.lineWidth = 1.0;
      const step = Math.max(6, cell * 0.24);
      for (let y = step * 0.5; y < size; y += step) {
        ctx.beginPath();
        ctx.moveTo(0, y);
        ctx.bezierCurveTo(size * 0.33, y + 1.8, size * 0.66, y - 1.8, size, y);
        ctx.stroke();
      }
      ctx.restore();
    }

    // 1.5 专业模式·态势透视镜：64 格轻柔火力热力场（仅在专业模式开启透视时绘制）
    let tacticalMap: TacticalBoardMap | undefined = undefined;
    if (this.tacticalSightEnabled) {
      tacticalMap = analyzeTacticalBoard(this.boardMatrix);
      this.drawTacticalHeatmap(tacticalMap, cell);
    }

    // 2. 上一步落子柔光轨迹
    if (this.lastMove) {
      this.drawSquareHighlight(this.lastMove.fromRow, this.lastMove.fromCol, cell, theme.boardLastFrom, false);
      this.drawSquareHighlight(this.lastMove.toRow, this.lastMove.toCol, cell, theme.boardLastTo, true);
    }

    // 3. 选中棋格高亮
    if (this.selectedSquare) {
      const sv = this.toVisual(this.selectedSquare.row, this.selectedSquare.col);
      const x = sv.col * cell;
      const y = sv.row * cell;
      ctx.fillStyle = theme.boardSelected;
      ctx.fillRect(x, y, cell, cell);
      ctx.strokeStyle = theme.accent;
      ctx.lineWidth = 1.8;
      ctx.strokeRect(x + 1, y + 1, cell - 2, cell - 2);
    }

    // 4. 将军暗红光晕
    if (this.checkedKingSquare) {
      const kv = this.toVisual(this.checkedKingSquare.row, this.checkedKingSquare.col);
      const x = kv.col * cell;
      const y = kv.row * cell;
      const cx = x + cell / 2;
      const cy = y + cell / 2;
      const grad = ctx.createRadialGradient(cx, cy, cell * 0.08, cx, cy, cell * 0.65);
      grad.addColorStop(0, 'rgba(224, 90, 90, 0.58)');
      grad.addColorStop(1, 'rgba(224, 90, 90, 0.06)');
      ctx.fillStyle = grad;
      ctx.fillRect(x, y, cell, cell);
      ctx.strokeStyle = theme.checkStamp;
      ctx.lineWidth = 2;
      ctx.strokeRect(x + 1, y + 1, cell - 2, cell - 2);
    }

    // 5. 坐标角标
    this.drawCoordinates(cell);

    // 6. 静止棋子（跳过正在 GPU 飞行层上的棋子，选中棋子保持微抬高光感）
    const isFaceToFace = this.gameMode === 'local' && this.tabletopOrientation === 'face_to_face';
    for (let br = 0; br < 8; br++) {
      if (!this.boardMatrix[br]) {
        continue;
      }
      for (let bc = 0; bc < 8; bc++) {
        const piece = this.boardMatrix[br][bc];
        if (!piece) {
          continue;
        }
        if (this.hiddenDestPrimary && br === this.hiddenDestPrimary.row && bc === this.hiddenDestPrimary.col) {
          continue;
        }
        if (this.hiddenDestRook && br === this.hiddenDestRook.row && bc === this.hiddenDestRook.col) {
          continue;
        }
        const v = this.toVisual(br, bc);
        const cx = v.col * cell + cell / 2;
        const cy = v.row * cell + cell / 2;
        const topSeatColor: PieceColor = this.boardFlipped ? 'w' : 'b';
        const rot = isFaceToFace && piece.color === topSeatColor;
        const isSel = this.selectedSquare !== undefined &&
          this.selectedSquare.row === br &&
          this.selectedSquare.col === bc;
        this.drawPiece(
          ctx,
          piece.kind,
          piece.color,
          cx,
          isSel ? cy - 2.6 : cy,
          cell,
          rot,
          isSel ? 1.08 : 1.0,
          isSel ? 5.6 : 2.3,
          isSel ? Math.max(0.16, theme.pieceShadowBaseAlpha - 0.06) : theme.pieceShadowBaseAlpha
        );
      }
    }

    // 6.5 专业模式·态势透视镜：悬子四角红框预警 & 焦点格攻防火力比徽标
    if (tacticalMap !== undefined) {
      this.drawHangingBracketsAndBadges(tacticalMap, cell);
    }

    // 7. Stockfish 暖金提示箭头
    if (this.hintMove) {
      this.drawHintArrow(this.hintMove, cell);
    }

    // 8. 合法目标格指示
    this.drawLegalMoveHints(cell);
  }

  private toVisual(row: number, col: number): SquareCoord {
    return {
      row: this.boardFlipped ? 7 - row : row,
      col: this.boardFlipped ? 7 - col : col
    };
  }

  private drawSquareHighlight(row: number, col: number, cell: number, fill: string, drawRim: boolean): void {
    const v = this.toVisual(row, col);
    const x = v.col * cell;
    const y = v.row * cell;
    const ctx = this.baseCtx;
    ctx.fillStyle = fill;
    ctx.fillRect(x, y, cell, cell);
    if (drawRim) {
      ctx.strokeStyle = this.t().boardLastRim;
      ctx.lineWidth = 1.3;
      ctx.strokeRect(x + 1, y + 1, cell - 2, cell - 2);
    }
  }

  private drawCoordinates(cell: number): void {
    const ctx = this.baseCtx;
    const skin = this.boardColors();
    const fontSize = Math.max(8, Math.round(cell * 0.20));
    ctx.font = `500 ${fontSize}vp sans-serif`;

    for (let vr = 0; vr < 8; vr++) {
      const br = this.boardFlipped ? 7 - vr : vr;
      const bc = this.boardFlipped ? 7 : 0;
      const isLight = (br + bc) % 2 === 0;
      ctx.fillStyle = isLight ? skin.coordOnLight : skin.coordOnDark;
      ctx.textAlign = 'left';
      ctx.textBaseline = 'top';
      ctx.fillText(RANKS[br], 3.5, vr * cell + 3);
    }

    for (let vc = 0; vc < 8; vc++) {
      const br = this.boardFlipped ? 0 : 7;
      const bc = this.boardFlipped ? 7 - vc : vc;
      const isLight = (br + bc) % 2 === 0;
      ctx.fillStyle = isLight ? skin.coordOnLight : skin.coordOnDark;
      ctx.textAlign = 'right';
      ctx.textBaseline = 'bottom';
      ctx.fillText(FILES[bc], (vc + 1) * cell - 3.5, 8 * cell - 2.5);
    }
  }

  private drawTacticalHeatmap(map: TacticalBoardMap, cell: number): void {
    const ctx = this.baseCtx;
    const isDark = this.t().isDark;
    for (let br = 0; br < 8; br++) {
      for (let bc = 0; bc < 8; bc++) {
        const wAtk = map.whiteAttackers[br][bc];
        const bAtk = map.blackAttackers[br][bc];
        if (wAtk === 0 && bAtk === 0) {
          continue;
        }
        const v = this.toVisual(br, bc);
        const x = v.col * cell;
        const y = v.row * cell;
        const diff = wAtk - bAtk;

        if (diff > 0) {
          const alpha = Math.min(isDark ? 0.18 : 0.13, 0.045 * diff);
          ctx.fillStyle = isDark
            ? `rgba(116, 184, 246, ${alpha.toFixed(3)})`
            : `rgba(35, 118, 96, ${alpha.toFixed(3)})`;
          ctx.fillRect(x, y, cell, cell);
        } else if (diff < 0) {
          const alpha = Math.min(isDark ? 0.18 : 0.12, 0.045 * Math.abs(diff));
          ctx.fillStyle = isDark
            ? `rgba(228, 174, 84, ${alpha.toFixed(3)})`
            : `rgba(176, 114, 52, ${alpha.toFixed(3)})`;
          ctx.fillRect(x, y, cell, cell);
        } else {
          ctx.fillStyle = isDark ? 'rgba(232, 198, 112, 0.08)' : 'rgba(206, 154, 48, 0.08)';
          ctx.fillRect(x, y, cell, cell);
        }
      }
    }
  }

  private drawHangingBracketsAndBadges(map: TacticalBoardMap, cell: number): void {
    const ctx = this.baseCtx;
    const isDark = this.t().isDark;

    // 1. 悬子精密四隅取景框（红框 = 要白丢/被小换大，橙框 = 攻多守少）
    const arm = Math.max(6.0, cell * 0.22);
    const pad = 2.6;
    for (const hp of map.hangingPieces) {
      const v = this.toVisual(hp.row, hp.col);
      const x = v.col * cell;
      const y = v.row * cell;
      const isCrit = hp.severity === 'critical';
      const strokeColor = isCrit
        ? (isDark ? '#FF6B6B' : '#D63B3B')
        : (isDark ? '#F0B85A' : '#C9851E');

      ctx.save();
      ctx.strokeStyle = strokeColor;
      ctx.lineWidth = isCrit ? 2.2 : 1.8;
      ctx.lineCap = 'round';
      ctx.lineJoin = 'round';

      ctx.beginPath();
      ctx.moveTo(x + pad, y + pad + arm);
      ctx.lineTo(x + pad, y + pad);
      ctx.lineTo(x + pad + arm, y + pad);
      ctx.stroke();

      ctx.beginPath();
      ctx.moveTo(x + cell - pad - arm, y + pad);
      ctx.lineTo(x + cell - pad, y + pad);
      ctx.lineTo(x + cell - pad, y + pad + arm);
      ctx.stroke();

      ctx.beginPath();
      ctx.moveTo(x + pad, y + cell - pad - arm);
      ctx.lineTo(x + pad, y + cell - pad);
      ctx.lineTo(x + pad + arm, y + cell - pad);
      ctx.stroke();

      ctx.beginPath();
      ctx.moveTo(x + cell - pad - arm, y + cell - pad);
      ctx.lineTo(x + cell - pad, y + cell - pad);
      ctx.lineTo(x + cell - pad, y + cell - pad - arm);
      ctx.stroke();
      ctx.restore();
    }

    // 2. 焦点争夺格右上角微型火力比（白攻:黑攻）
    const badgeFont = Math.max(7.5, Math.round(cell * 0.18));
    ctx.save();
    ctx.font = `600 ${badgeFont}vp sans-serif`;
    ctx.textAlign = 'right';
    ctx.textBaseline = 'top';
    for (let br = 0; br < 8; br++) {
      for (let bc = 0; bc < 8; bc++) {
        const wAtk = map.whiteAttackers[br][bc];
        const bAtk = map.blackAttackers[br][bc];
        if (wAtk <= 0 || bAtk <= 0) {
          continue;
        }
        const occupied = this.boardMatrix[br] && this.boardMatrix[br][bc] !== undefined;
        if (!occupied && (wAtk + bAtk) < 3) {
          continue;
        }
        const v = this.toVisual(br, bc);
        const bx = (v.col + 1) * cell - 3.0;
        const by = v.row * cell + 2.5;
        ctx.fillStyle = isDark ? 'rgba(255, 240, 198, 0.86)' : 'rgba(34, 46, 40, 0.76)';
        ctx.fillText(`${wAtk}:${bAtk}`, bx, by);
      }
    }
    ctx.restore();
  }

  private drawLegalMoveHints(cell: number): void {
    const ctx = this.baseCtx;
    const theme = this.t();
    const seen = new Set<string>();
    for (const move of this.legalTargets) {
      const key = `${move.toRow}_${move.toCol}`;
      if (seen.has(key)) {
        continue;
      }
      seen.add(key);

      const v = this.toVisual(move.toRow, move.toCol);
      const cx = v.col * cell + cell / 2;
      const cy = v.row * cell + cell / 2;

      const safety: MoveSafetyLevel = this.tacticalSightEnabled
        ? evaluateMoveSafety(this.boardMatrix, move)
        : 'safe';

      if (safety === 'danger') {
        // 送子/险地预警环（醒目绯红环）
        const dangerColor = theme.isDark ? '#FF6B6B' : '#D63B3B';
        ctx.beginPath();
        ctx.arc(cx, cy, move.captured ? cell * 0.43 : cell * 0.24, 0, Math.PI * 2);
        ctx.strokeStyle = dangerColor;
        ctx.lineWidth = 2.2;
        ctx.stroke();

        if (!move.captured) {
          ctx.beginPath();
          ctx.arc(cx, cy, cell * 0.085, 0, Math.PI * 2);
          ctx.fillStyle = dangerColor;
          ctx.fill();
        }
      } else if (safety === 'win') {
        // 白赚子/大优兑子双光环（耀眼流金环）
        const winColor = theme.isDark ? '#F5CE6B' : '#C88D20';
        ctx.beginPath();
        ctx.arc(cx, cy, cell * 0.43, 0, Math.PI * 2);
        ctx.strokeStyle = winColor;
        ctx.lineWidth = 2.6;
        ctx.stroke();

        ctx.beginPath();
        ctx.arc(cx, cy, cell * 0.36, 0, Math.PI * 2);
        ctx.strokeStyle = theme.isDark ? 'rgba(255, 240, 188, 0.55)' : 'rgba(200, 141, 32, 0.40)';
        ctx.lineWidth = 1.1;
        ctx.stroke();
      } else if (move.captured) {
        ctx.beginPath();
        ctx.arc(cx, cy, cell * 0.42, 0, Math.PI * 2);
        ctx.strokeStyle = theme.accent;
        ctx.lineWidth = 2.4;
        ctx.stroke();
      } else {
        ctx.beginPath();
        ctx.arc(cx, cy, cell * 0.135, 0, Math.PI * 2);
        ctx.fillStyle = theme.boardLegalDot;
        ctx.fill();
      }
    }
  }

  private drawHintArrow(move: ChessMove, cell: number): void {
    const ctx = this.baseCtx;
    const theme = this.t();
    const fromV = this.toVisual(move.fromRow, move.fromCol);
    const toV = this.toVisual(move.toRow, move.toCol);
    const x1 = fromV.col * cell + cell / 2;
    const y1 = fromV.row * cell + cell / 2;
    const x2 = toV.col * cell + cell / 2;
    const y2 = toV.row * cell + cell / 2;

    const angle = Math.atan2(y2 - y1, x2 - x1);
    const headLen = cell * 0.34;
    const shorten = cell * 0.12;
    const ex = x2 - Math.cos(angle) * shorten;
    const ey = y2 - Math.sin(angle) * shorten;

    ctx.save();
    ctx.strokeStyle = theme.boardHintArrow;
    ctx.fillStyle = theme.boardHintHead;
    ctx.lineWidth = cell * 0.12;
    ctx.lineCap = 'round';

    ctx.beginPath();
    ctx.moveTo(x1, y1);
    ctx.lineTo(ex - Math.cos(angle) * headLen * 0.58, ey - Math.sin(angle) * headLen * 0.58);
    ctx.stroke();

    ctx.beginPath();
    ctx.moveTo(ex, ey);
    ctx.lineTo(
      ex - headLen * Math.cos(angle - Math.PI / 6),
      ey - headLen * Math.sin(angle - Math.PI / 6)
    );
    ctx.lineTo(
      ex - headLen * Math.cos(angle + Math.PI / 6),
      ey - headLen * Math.sin(angle + Math.PI / 6)
    );
    ctx.closePath();
    ctx.fill();
    ctx.restore();
  }

  private drawPiece(
    ctx: CanvasRenderingContext2D,
    kind: PieceKind,
    color: PieceColor,
    cx: number,
    cy: number,
    cell: number,
    rotate180: boolean,
    pieceScale: number,
    shadowOffsetY: number,
    shadowAlpha: number
  ): void {
    const theme = this.t();
    const palette = resolvePieceSkinPalette(this.pieceSkinId, theme);
    const scale = (cell / 100.0) * pieceScale;

    // 1. 柔和主题投影
    ctx.save();
    ctx.translate(cx, cy + shadowOffsetY);
    if (rotate180) {
      ctx.rotate(Math.PI);
    }
    ctx.scale(scale, scale);
    this.tracePiecePath(ctx, kind);
    ctx.fillStyle = `rgba(${theme.pieceShadowRgb}, ${shadowAlpha.toFixed(3)})`;
    ctx.fill();
    ctx.restore();

    // 2. 本体与精致轮廓
    ctx.save();
    ctx.translate(cx, cy);
    if (rotate180) {
      ctx.rotate(Math.PI);
    }
    ctx.scale(scale, scale);

    const fill = color === 'w' ? palette.whiteFill : palette.blackFill;
    const stroke = color === 'w' ? palette.whiteStroke : palette.blackRim;
    const accent = color === 'w' ? palette.whiteAccent : palette.blackAccent;
    const crown = color === 'w' ? palette.whiteCrown : palette.blackCrown;

    this.tracePiecePath(ctx, kind);
    ctx.fillStyle = fill;
    ctx.fill();
    ctx.lineWidth = this.pieceSkinId === 'imperial' ? 3.8 : (color === 'w' ? 3.4 : 3.2);
    ctx.lineJoin = 'round';
    ctx.lineCap = 'round';
    ctx.strokeStyle = stroke;
    ctx.stroke();

    // 3. 雕塑内线 / 皮肤特征细节
    this.drawPieceInteriorDetail(ctx, kind, color, accent, stroke, crown);
    ctx.restore();
  }

  private tracePiecePath(ctx: CanvasRenderingContext2D, kind: PieceKind): void {
    if (this.pieceSkinId === 'minimal') {
      this.traceBauhausPath(ctx, kind);
      return;
    }
    if (this.pieceSkinId === 'staunton') {
      this.traceStauntonPath(ctx, kind);
      return;
    }
    ctx.beginPath();
    if (kind === 'p') {
      ctx.arc(0, -21, 13.5, 0, Math.PI * 2);
      ctx.moveTo(-14, -6);
      ctx.lineTo(14, -6);
      ctx.lineTo(11, 2);
      ctx.lineTo(19, 25);
      ctx.lineTo(25, 29);
      ctx.lineTo(25, 37);
      ctx.lineTo(-25, 37);
      ctx.lineTo(-25, 29);
      ctx.lineTo(-19, 25);
      ctx.lineTo(-11, 2);
      ctx.closePath();
    } else if (kind === 'r') {
      ctx.moveTo(-24, -33);
      ctx.lineTo(-13, -33);
      ctx.lineTo(-13, -22);
      ctx.lineTo(-5, -22);
      ctx.lineTo(-5, -33);
      ctx.lineTo(5, -33);
      ctx.lineTo(5, -22);
      ctx.lineTo(13, -22);
      ctx.lineTo(13, -33);
      ctx.lineTo(24, -33);
      ctx.lineTo(24, -14);
      ctx.lineTo(17, -8);
      ctx.lineTo(19, 23);
      ctx.lineTo(27, 29);
      ctx.lineTo(27, 37);
      ctx.lineTo(-27, 37);
      ctx.lineTo(-27, 29);
      ctx.lineTo(-19, 23);
      ctx.lineTo(-17, -8);
      ctx.lineTo(-24, -14);
      ctx.closePath();
    } else if (kind === 'n') {
      ctx.moveTo(-26, 37);
      ctx.lineTo(26, 37);
      ctx.lineTo(26, 28);
      ctx.lineTo(18, 22);
      ctx.quadraticCurveTo(25, -4, 15, -24);
      ctx.lineTo(4, -36);
      ctx.lineTo(-3, -28);
      ctx.lineTo(-10, -35);
      ctx.lineTo(-13, -21);
      ctx.lineTo(-28, -4);
      ctx.lineTo(-22, 6);
      ctx.lineTo(-8, 1);
      ctx.quadraticCurveTo(-4, 12, -19, 23);
      ctx.lineTo(-26, 28);
      ctx.closePath();
    } else if (kind === 'b') {
      ctx.arc(0, -35, 5.5, 0, Math.PI * 2);
      ctx.moveTo(0, -29);
      ctx.bezierCurveTo(19, -20, 21, 0, 12, 13);
      ctx.lineTo(19, 24);
      ctx.lineTo(27, 29);
      ctx.lineTo(27, 37);
      ctx.lineTo(-27, 37);
      ctx.lineTo(-27, 29);
      ctx.lineTo(-19, 24);
      ctx.lineTo(-12, 13);
      ctx.bezierCurveTo(-21, 0, -19, -20, 0, -29);
      ctx.closePath();
    } else if (kind === 'q') {
      ctx.moveTo(-28, 37);
      ctx.lineTo(28, 37);
      ctx.lineTo(28, 28);
      ctx.lineTo(20, 22);
      ctx.lineTo(31, -18);
      ctx.lineTo(14, -4);
      ctx.lineTo(13, -27);
      ctx.lineTo(3, -8);
      ctx.lineTo(0, -32);
      ctx.lineTo(-3, -8);
      ctx.lineTo(-13, -27);
      ctx.lineTo(-14, -4);
      ctx.lineTo(-31, -18);
      ctx.lineTo(-20, 22);
      ctx.lineTo(-28, 28);
      ctx.closePath();
    } else if (kind === 'k') {
      ctx.rect(-3.5, -42, 7, 18);
      ctx.rect(-10, -36, 20, 6.5);
      ctx.moveTo(-27, 37);
      ctx.lineTo(27, 37);
      ctx.lineTo(27, 28);
      ctx.lineTo(20, 22);
      ctx.bezierCurveTo(32, 4, 29, -18, 13, -18);
      ctx.quadraticCurveTo(4, -18, 0, -9);
      ctx.quadraticCurveTo(-4, -18, -13, -18);
      ctx.bezierCurveTo(-29, -18, -32, 4, -20, 22);
      ctx.lineTo(-27, 28);
      ctx.closePath();
    }
  }

  private traceStauntonPath(ctx: CanvasRenderingContext2D, kind: PieceKind): void {
    ctx.beginPath();
    if (kind === 'p') {
      ctx.arc(0, -23, 12.5, 0, Math.PI * 2);
      ctx.moveTo(-16, -8);
      ctx.quadraticCurveTo(0, -13, 16, -8);
      ctx.lineTo(12, -1);
      ctx.quadraticCurveTo(14, 15, 22, 26);
      ctx.lineTo(27, 30);
      ctx.lineTo(27, 37);
      ctx.lineTo(-27, 37);
      ctx.lineTo(-27, 30);
      ctx.lineTo(-22, 26);
      ctx.quadraticCurveTo(-14, 15, -12, -1);
      ctx.closePath();
    } else if (kind === 'r') {
      ctx.moveTo(-25, -34);
      ctx.lineTo(-14, -34);
      ctx.lineTo(-14, -24);
      ctx.lineTo(-6, -24);
      ctx.lineTo(-6, -34);
      ctx.lineTo(6, -34);
      ctx.lineTo(6, -24);
      ctx.lineTo(14, -24);
      ctx.lineTo(14, -34);
      ctx.lineTo(25, -34);
      ctx.lineTo(25, -16);
      ctx.lineTo(16, -9);
      ctx.lineTo(18, 22);
      ctx.lineTo(28, 29);
      ctx.lineTo(28, 37);
      ctx.lineTo(-28, 37);
      ctx.lineTo(-28, 29);
      ctx.lineTo(-18, 22);
      ctx.lineTo(-16, -9);
      ctx.lineTo(-25, -16);
      ctx.closePath();
    } else if (kind === 'n') {
      ctx.moveTo(-27, 37);
      ctx.lineTo(27, 37);
      ctx.lineTo(27, 29);
      ctx.lineTo(20, 22);
      ctx.bezierCurveTo(28, 2, 24, -20, 10, -32);
      ctx.lineTo(3, -38);
      ctx.lineTo(-2, -29);
      ctx.lineTo(-11, -36);
      ctx.lineTo(-14, -22);
      ctx.bezierCurveTo(-24, -14, -31, -2, -26, 7);
      ctx.lineTo(-18, 9);
      ctx.lineTo(-8, 2);
      ctx.quadraticCurveTo(-4, 14, -20, 23);
      ctx.lineTo(-27, 29);
      ctx.closePath();
    } else if (kind === 'b') {
      ctx.arc(0, -36, 5.2, 0, Math.PI * 2);
      ctx.moveTo(0, -30);
      ctx.bezierCurveTo(21, -20, 23, 2, 13, 15);
      ctx.lineTo(20, 24);
      ctx.lineTo(28, 29);
      ctx.lineTo(28, 37);
      ctx.lineTo(-28, 37);
      ctx.lineTo(-28, 29);
      ctx.lineTo(-20, 24);
      ctx.lineTo(-13, 15);
      ctx.bezierCurveTo(-23, 2, -21, -20, 0, -30);
      ctx.closePath();
    } else if (kind === 'q') {
      ctx.moveTo(-29, 37);
      ctx.lineTo(29, 37);
      ctx.lineTo(29, 29);
      ctx.lineTo(21, 22);
      ctx.lineTo(32, -16);
      ctx.lineTo(15, -3);
      ctx.lineTo(14, -27);
      ctx.lineTo(4, -7);
      ctx.lineTo(0, -33);
      ctx.lineTo(-4, -7);
      ctx.lineTo(-14, -27);
      ctx.lineTo(-15, -3);
      ctx.lineTo(-32, -16);
      ctx.lineTo(-21, 22);
      ctx.lineTo(-29, 29);
      ctx.closePath();
    } else if (kind === 'k') {
      ctx.rect(-3.5, -43, 7, 17);
      ctx.rect(-10.5, -37, 21, 6.2);
      ctx.moveTo(-28, 37);
      ctx.lineTo(28, 37);
      ctx.lineTo(28, 29);
      ctx.lineTo(21, 22);
      ctx.bezierCurveTo(33, 4, 30, -18, 13, -20);
      ctx.quadraticCurveTo(4, -20, 0, -10);
      ctx.quadraticCurveTo(-4, -20, -13, -20);
      ctx.bezierCurveTo(-30, -18, -33, 4, -21, 22);
      ctx.lineTo(-28, 29);
      ctx.closePath();
    }
  }

  private traceBauhausPath(ctx: CanvasRenderingContext2D, kind: PieceKind): void {
    ctx.beginPath();
    if (kind === 'p') {
      ctx.arc(0, -16, 13, 0, Math.PI * 2);
      ctx.rect(-18, 4, 36, 28);
    } else if (kind === 'r') {
      ctx.rect(-26, -30, 52, 64);
    } else if (kind === 'n') {
      ctx.moveTo(-24, 34);
      ctx.lineTo(24, 34);
      ctx.lineTo(24, -30);
      ctx.lineTo(-4, -30);
      ctx.lineTo(-4, -8);
      ctx.lineTo(-24, -8);
      ctx.closePath();
    } else if (kind === 'b') {
      ctx.moveTo(0, -34);
      ctx.lineTo(28, 34);
      ctx.lineTo(-28, 34);
      ctx.closePath();
    } else if (kind === 'q') {
      ctx.arc(0, -18, 16, 0, Math.PI * 2);
      ctx.moveTo(-26, 2);
      ctx.lineTo(26, 2);
      ctx.lineTo(22, 34);
      ctx.lineTo(-22, 34);
      ctx.closePath();
    } else if (kind === 'k') {
      ctx.rect(-24, -22, 48, 56);
      ctx.rect(-5, -40, 10, 22);
      ctx.rect(-13, -34, 26, 8);
    }
  }

  private drawPieceInteriorDetail(
    ctx: CanvasRenderingContext2D,
    kind: PieceKind,
    color: PieceColor,
    accent: string,
    stroke: string,
    crown: string
  ): void {
    if (this.pieceSkinId === 'minimal') {
      ctx.strokeStyle = accent;
      ctx.lineWidth = 3.0;
      if (kind === 'r') {
        ctx.beginPath();
        ctx.moveTo(-14, -14);
        ctx.lineTo(14, -14);
        ctx.moveTo(-14, 14);
        ctx.lineTo(14, 14);
        ctx.stroke();
      } else if (kind === 'b') {
        ctx.beginPath();
        ctx.moveTo(-11, 14);
        ctx.lineTo(11, -8);
        ctx.moveTo(-11, -8);
        ctx.lineTo(11, 14);
        ctx.stroke();
      } else if (kind === 'q') {
        ctx.beginPath();
        ctx.arc(0, -18, 6.5, 0, Math.PI * 2);
        ctx.fillStyle = crown;
        ctx.fill();
      } else if (kind === 'k') {
        ctx.beginPath();
        ctx.moveTo(-14, 6);
        ctx.lineTo(14, 6);
        ctx.moveTo(0, -8);
        ctx.lineTo(0, 20);
        ctx.stroke();
      } else if (kind === 'n') {
        ctx.beginPath();
        ctx.arc(8, -14, 4.2, 0, Math.PI * 2);
        ctx.fillStyle = crown;
        ctx.fill();
      }
      return;
    }

    ctx.strokeStyle = accent;
    ctx.lineWidth = 2.6;
    ctx.beginPath();
    ctx.moveTo(-18, 28);
    ctx.lineTo(18, 28);
    ctx.stroke();

    if (kind === 'r') {
      ctx.beginPath();
      ctx.moveTo(-15, -9);
      ctx.lineTo(15, -9);
      ctx.stroke();
    } else if (kind === 'b') {
      ctx.strokeStyle = color === 'w' ? stroke : crown;
      ctx.lineWidth = 3.0;
      ctx.beginPath();
      ctx.moveTo(-5, -14);
      ctx.lineTo(9, -3);
      ctx.stroke();
      ctx.strokeStyle = accent;
      ctx.lineWidth = 2.4;
      ctx.beginPath();
      ctx.moveTo(-11, 14);
      ctx.lineTo(11, 14);
      ctx.stroke();
    } else if (kind === 'n') {
      ctx.fillStyle = color === 'w' ? stroke : crown;
      ctx.beginPath();
      ctx.arc(-9, -11, 2.8, 0, Math.PI * 2);
      ctx.fill();
      ctx.strokeStyle = accent;
      ctx.lineWidth = 2.4;
      ctx.beginPath();
      ctx.moveTo(7, -21);
      ctx.quadraticCurveTo(15, -4, 9, 15);
      ctx.stroke();
    } else if (kind === 'q') {
      ctx.fillStyle = crown;
      const crownTips: number[][] = [[-31, -21], [-13, -30], [0, -35], [13, -30], [31, -21]];
      for (const pt of crownTips) {
        ctx.beginPath();
        ctx.arc(pt[0], pt[1], 3.1, 0, Math.PI * 2);
        ctx.fill();
      }
      ctx.strokeStyle = accent;
      ctx.lineWidth = 2.4;
      ctx.beginPath();
      ctx.moveTo(-16, 17);
      ctx.lineTo(16, 17);
      ctx.stroke();
    } else if (kind === 'k') {
      ctx.strokeStyle = color === 'w' ? accent : crown;
      ctx.lineWidth = 2.4;
      ctx.beginPath();
      ctx.moveTo(0, -8);
      ctx.lineTo(0, 17);
      ctx.moveTo(-15, 17);
      ctx.lineTo(15, 17);
      ctx.stroke();
    }
  }
}
