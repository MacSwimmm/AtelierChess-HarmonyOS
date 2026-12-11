/**
 * 电影暗场矢量国际象棋棋盘（Canvas + 60/120Hz VSync 缓动视效引擎）
 * 动效工艺：
 * 1. 落盘缓动滑行（380ms 柔缓减速曲线 + 轻盈抬升弧度 + 动态阴影分离 + 落盘暖金微光涟漪）
 * 2. 王车易位双子同步优雅滑行；被吃棋子平滑渐隐消散，不再瞬间突兀消失
 * 3. 选中棋子轻盈浮起（220ms）+ 合法落点/吃子光环柔和绽放
 * 4. Stockfish 暖金提示箭头平滑延伸绘制（320ms）
 * 5. 优先接入鸿蒙原生 displaySync VSync 帧同步（空闲自动停止，零耗电），异常自动降级 60fps 定时器
 */
import { displaySync } from '@kit.ArkGraphics2D';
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
import { AtelierMetrics, AtelierPalette } from '../model/AtelierTheme';

interface ActivePieceFlight {
  piece: Piece;
  fromRow: number;
  fromCol: number;
  toRow: number;
  toCol: number;
}

interface ActiveMoveAnimation {
  startTimeMs: number;
  durationMs: number;
  primary: ActivePieceFlight;
  rookFlight?: ActivePieceFlight;
  capturedPiece?: Piece;
  capturedRow: number;
  capturedCol: number;
  rippleStartMs: number;
  rippleDurationMs: number;
}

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
  @Prop @Watch('onPropsChanged') moveAnimSeq: number = 0;
  @Prop @Watch('onPropsChanged') boardVersion: number = 0;

  onSquareTap: (row: number, col: number) => void = () => {};

  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private isCanvasReady: boolean = false;
  private pendingSyncTimer: number = -1;

  // VSync 帧同步循环句柄（仅在有动画运行时开启，结束后立即停表）
  private vsync: displaySync.DisplaySync | undefined = undefined;
  private fallbackTimerId: number = -1;
  private isLoopRunning: boolean = false;

  // 动画状态追踪
  private lastAnimatedSeq: number = 0;
  private activeMoveAnim: ActiveMoveAnimation | undefined = undefined;

  private lastSelectedKey: string = '';
  private selectionStartMs: number = 0;

  private lastHintKey: string = '';
  private hintStartMs: number = 0;

  // 电影缓动节奏参数（从容、丝滑、有重量感）
  private readonly MOVE_DURATION_MS: number = 380;
  private readonly RIPPLE_DURATION_MS: number = 420;
  private readonly SELECT_DURATION_MS: number = 220;
  private readonly HINT_DURATION_MS: number = 320;

  aboutToDisappear(): void {
    this.stopAnimationLoop();
    if (this.pendingSyncTimer !== -1) {
      clearTimeout(this.pendingSyncTimer);
      this.pendingSyncTimer = -1;
    }
    if (this.vsync) {
      try {
        this.vsync.off('frame');
      } catch (_err) {
        // 忽略释放异常
      }
      this.vsync = undefined;
    }
  }

  onPropsChanged(): void {
    if (!this.isCanvasReady) {
      return;
    }
    if (this.pendingSyncTimer !== -1) {
      clearTimeout(this.pendingSyncTimer);
    }
    // 合并同一帧内多个 @Prop 同步后再触发动画状态机与绘制
    this.pendingSyncTimer = setTimeout(() => {
      this.pendingSyncTimer = -1;
      if (this.isCanvasReady) {
        this.syncAnimationsAndDraw();
      }
    }, 0);
  }

  private syncAnimationsAndDraw(): void {
    const now = Date.now();

    // 1. 检测新的落子动作（moveAnimSeq 递增）或重置/悔棋（moveAnimSeq 归零）
    if (this.moveAnimSeq === 0) {
      this.lastAnimatedSeq = 0;
      this.activeMoveAnim = undefined;
    } else if (this.moveAnimSeq !== this.lastAnimatedSeq) {
      this.lastAnimatedSeq = this.moveAnimSeq;
      if (this.lastMove) {
        this.startMoveAnimation(this.lastMove, now);
      } else {
        this.activeMoveAnim = undefined;
      }
    }

    // 2. 检测选子变化 -> 触发微抬与合法点绽放动画
    const selKey = this.selectedSquare ? `${this.selectedSquare.row}_${this.selectedSquare.col}` : '';
    if (selKey !== this.lastSelectedKey) {
      this.lastSelectedKey = selKey;
      if (selKey.length > 0) {
        this.selectionStartMs = now;
      } else {
        this.selectionStartMs = 0;
      }
    }

    // 3. 检测 Stockfish 提示箭头变化 -> 触发缓绘延伸动画
    const hintKey = this.hintMove
      ? `${this.hintMove.fromRow}_${this.hintMove.fromCol}_${this.hintMove.toRow}_${this.hintMove.toCol}`
      : '';
    if (hintKey !== this.lastHintKey) {
      this.lastHintKey = hintKey;
      if (hintKey.length > 0) {
        this.hintStartMs = now;
      } else {
        this.hintStartMs = 0;
      }
    }

    this.renderFrame(now);
    if (this.hasRunningAnimations(now)) {
      this.startAnimationLoop();
    } else {
      this.stopAnimationLoop();
    }
  }

  private startMoveAnimation(move: ChessMove, now: number): void {
    const landedPiece: Piece = move.promotion
      ? { color: move.piece.color, kind: move.promotion }
      : { color: move.piece.color, kind: move.piece.kind };

    let rookFlight: ActivePieceFlight | undefined = undefined;
    if (move.isCastleKingside) {
      rookFlight = {
        piece: { color: move.piece.color, kind: 'r' },
        fromRow: move.fromRow,
        fromCol: 7,
        toRow: move.fromRow,
        toCol: 5
      };
    } else if (move.isCastleQueenside) {
      rookFlight = {
        piece: { color: move.piece.color, kind: 'r' },
        fromRow: move.fromRow,
        fromCol: 0,
        toRow: move.fromRow,
        toCol: 3
      };
    }

    const capRow = move.isEnPassant ? move.fromRow : move.toRow;
    const capCol = move.toCol;

    this.activeMoveAnim = {
      startTimeMs: now,
      durationMs: this.MOVE_DURATION_MS,
      primary: {
        piece: landedPiece,
        fromRow: move.fromRow,
        fromCol: move.fromCol,
        toRow: move.toRow,
        toCol: move.toCol
      },
      rookFlight: rookFlight,
      capturedPiece: move.captured ? { color: move.captured.color, kind: move.captured.kind } : undefined,
      capturedRow: capRow,
      capturedCol: capCol,
      rippleStartMs: now + Math.round(this.MOVE_DURATION_MS * 0.72),
      rippleDurationMs: this.RIPPLE_DURATION_MS
    };
  }

  private hasRunningAnimations(now: number): boolean {
    if (this.activeMoveAnim) {
      const moveEnd = this.activeMoveAnim.startTimeMs + this.activeMoveAnim.durationMs;
      const rippleEnd = this.activeMoveAnim.rippleStartMs + this.activeMoveAnim.rippleDurationMs;
      if (now < Math.max(moveEnd, rippleEnd)) {
        return true;
      }
      this.activeMoveAnim = undefined;
    }
    if (this.selectionStartMs > 0 && now < this.selectionStartMs + this.SELECT_DURATION_MS) {
      return true;
    }
    if (this.hintStartMs > 0 && now < this.hintStartMs + this.HINT_DURATION_MS) {
      return true;
    }
    return false;
  }

  private startAnimationLoop(): void {
    if (this.isLoopRunning) {
      return;
    }
    this.isLoopRunning = true;

    try {
      if (!this.vsync) {
        this.vsync = displaySync.create();
        this.vsync.setExpectedFrameRateRange({
          expected: 120,
          min: 60,
          max: 120
        });
        this.vsync.on('frame', () => {
          this.onAnimationTick();
        });
      }
      this.vsync.start();
    } catch (_err) {
      // 若设备不支持 displaySync，回退至 60fps 定时器
      this.fallbackTimerId = setInterval(() => {
        this.onAnimationTick();
      }, 16);
    }
  }

  private stopAnimationLoop(): void {
    if (!this.isLoopRunning) {
      return;
    }
    this.isLoopRunning = false;

    if (this.vsync) {
      try {
        this.vsync.stop();
      } catch (_err) {
        // 忽略停止异常
      }
    }
    if (this.fallbackTimerId !== -1) {
      clearInterval(this.fallbackTimerId);
      this.fallbackTimerId = -1;
    }
  }

  private onAnimationTick(): void {
    if (!this.isCanvasReady) {
      this.stopAnimationLoop();
      return;
    }
    const now = Date.now();
    this.renderFrame(now);
    if (!this.hasRunningAnimations(now)) {
      this.stopAnimationLoop();
      // 补绘一帧精准终态
      this.renderFrame(Date.now());
    }
  }

  /**
   * 电影级丝滑缓出曲线（Quintic-Cubic 混合减速，起势利落、落盘如丝绒轻触）
   */
  private easeOutVelvet(t: number): number {
    const c = Math.max(0, Math.min(1, t));
    return 1.0 - Math.pow(1.0 - c, 3.6);
  }

  private easeOutCubic(t: number): number {
    const c = Math.max(0, Math.min(1, t));
    return 1.0 - Math.pow(1.0 - c, 3.0);
  }

  build() {
    Stack() {
      Canvas(this.ctx)
        .width(this.boardSize)
        .height(this.boardSize)
        .borderRadius(AtelierMetrics.BOARD_RADIUS)
        .clip(true)
        .onReady(() => {
          this.isCanvasReady = true;
          this.syncAnimationsAndDraw();
        })
        .onClick((event: ClickEvent) => {
          const cellSize = this.boardSize / 8.0;
          const visualCol = Math.floor(event.x / cellSize);
          const visualRow = Math.floor(event.y / cellSize);
          if (visualCol < 0 || visualCol > 7 || visualRow < 0 || visualRow > 7) {
            return;
          }
          const boardRow = this.boardFlipped ? 7 - visualRow : visualRow;
          const boardCol = this.boardFlipped ? 7 - visualCol : visualCol;
          this.onSquareTap(boardRow, boardCol);
        })
    }
    .width(this.boardSize + 2)
    .height(this.boardSize + 2)
    .padding(1)
    .borderRadius(AtelierMetrics.BOARD_RADIUS + 1)
    .backgroundColor(AtelierPalette.CARD_DARK)
    .border({
      width: { top: 1.1, bottom: 0.8, left: 0.8, right: 0.8 },
      color: {
        top: 'rgba(243, 239, 232, 0.30)',
        bottom: 'rgba(228, 192, 99, 0.18)',
        left: 'rgba(243, 239, 232, 0.12)',
        right: 'rgba(243, 239, 232, 0.12)'
      }
    })
    .shadow({
      radius: 42,
      color: 'rgba(0, 0, 0, 0.62)',
      offsetX: 0,
      offsetY: 18
    })
  }

  private renderFrame(now: number): void {
    const size = this.boardSize;
    if (size <= 0) {
      return;
    }
    const cell = size / 8.0;
    const ctx = this.ctx;
    ctx.clearRect(0, 0, size, size);

    // 1. 绘制 64 电影暗场板岩棋格
    for (let vr = 0; vr < 8; vr++) {
      for (let vc = 0; vc < 8; vc++) {
        const br = this.boardFlipped ? 7 - vr : vr;
        const bc = this.boardFlipped ? 7 - vc : vc;
        const isLight = (br + bc) % 2 === 0;
        const x = vc * cell;
        const y = vr * cell;

        ctx.fillStyle = isLight ? AtelierPalette.BOARD_LIGHT : AtelierPalette.BOARD_DARK;
        ctx.fillRect(x, y, cell + 0.5, cell + 0.5);
      }
    }

    // 2. 绘制上一步落子暖金柔光轨迹（随落盘渐入，柔和不突兀）
    if (this.lastMove) {
      let highlightAlpha = 1.0;
      if (this.activeMoveAnim) {
        const rawT = (now - this.activeMoveAnim.startTimeMs) / this.activeMoveAnim.durationMs;
        highlightAlpha = 0.35 + 0.65 * this.easeOutCubic(rawT);
      }
      this.drawSquareHighlight(
        this.lastMove.fromRow,
        this.lastMove.fromCol,
        cell,
        `rgba(228, 192, 99, ${(0.13 * highlightAlpha).toFixed(3)})`,
        false,
        highlightAlpha
      );
      this.drawSquareHighlight(
        this.lastMove.toRow,
        this.lastMove.toCol,
        cell,
        `rgba(228, 192, 99, ${(0.24 * highlightAlpha).toFixed(3)})`,
        true,
        highlightAlpha
      );
    }

    // 3. 绘制选中棋格（柔和暖金亮框）
    let selProgress = 1.0;
    if (this.selectedSquare) {
      if (this.selectionStartMs > 0) {
        selProgress = this.easeOutCubic((now - this.selectionStartMs) / this.SELECT_DURATION_MS);
      }
      const sv = this.toVisual(this.selectedSquare.row, this.selectedSquare.col);
      const x = sv.col * cell;
      const y = sv.row * cell;
      ctx.fillStyle = `rgba(228, 192, 99, ${(0.34 * selProgress).toFixed(3)})`;
      ctx.fillRect(x, y, cell, cell);
      ctx.strokeStyle = `rgba(228, 192, 99, ${(0.95 * selProgress).toFixed(3)})`;
      ctx.lineWidth = 1.6;
      ctx.strokeRect(x + 1, y + 1, cell - 2, cell - 2);
    }

    // 4. 绘制将军警示暗红光晕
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
      ctx.strokeStyle = AtelierPalette.CHECK_STAMP;
      ctx.lineWidth = 2;
      ctx.strokeRect(x + 1, y + 1, cell - 2, cell - 2);
    }

    // 5. 绘制棋盘坐标角标
    this.drawCoordinates(cell);

    // 计算当前移动动画进度（若正在飞行中，跳过目标格静态棋子，改由顶层飞行层绘制）
    const moveAnim = this.activeMoveAnim;
    let moveRawT = 1.0;
    let isMoveFlying = false;
    if (moveAnim) {
      moveRawT = (now - moveAnim.startTimeMs) / moveAnim.durationMs;
      isMoveFlying = moveRawT < 1.0;
    }

    const isFaceToFace = this.gameMode === 'local' && this.tabletopOrientation === 'face_to_face';

    // 6. 绘制所有静止棋子（被选中棋子带有轻盈微抬缩放与柔和投影分离）
    for (let br = 0; br < 8; br++) {
      if (!this.boardMatrix[br]) {
        continue;
      }
      for (let bc = 0; bc < 8; bc++) {
        const piece = this.boardMatrix[br][bc];
        if (!piece) {
          continue;
        }
        if (isMoveFlying && moveAnim) {
          if (br === moveAnim.primary.toRow && bc === moveAnim.primary.toCol) {
            continue;
          }
          if (moveAnim.rookFlight && br === moveAnim.rookFlight.toRow && bc === moveAnim.rookFlight.toCol) {
            continue;
          }
        }

        const v = this.toVisual(br, bc);
        const cx = v.col * cell + cell / 2;
        const cy = v.row * cell + cell / 2;
        const rotate180 = isFaceToFace && piece.color === 'b';

        let pieceScale = 1.0;
        let liftY = 0.0;
        let shadowY = 2.4;
        let shadowAlpha = 0.36;

        if (this.selectedSquare && this.selectedSquare.row === br && this.selectedSquare.col === bc) {
          pieceScale = 1.0 + 0.085 * selProgress;
          liftY = -3.0 * selProgress;
          shadowY = 2.4 + 4.4 * selProgress;
          shadowAlpha = 0.36 - 0.08 * selProgress;
        }

        this.drawPiece(piece.kind, piece.color, cx, cy + liftY, cell, rotate180, pieceScale, shadowY, shadowAlpha, 1.0);
      }
    }

    // 7. 绘制被吃棋子的平滑渐隐消散（飞行前 62% 温柔淡出）
    if (isMoveFlying && moveAnim && moveAnim.capturedPiece) {
      const capFadeT = Math.min(1.0, Math.max(0.0, moveRawT / 0.62));
      if (capFadeT < 1.0) {
        const capAlpha = 1.0 - this.easeOutCubic(capFadeT);
        const capScale = 1.0 - 0.16 * capFadeT;
        const cv = this.toVisual(moveAnim.capturedRow, moveAnim.capturedCol);
        const cx = cv.col * cell + cell / 2;
        const cy = cv.row * cell + cell / 2;
        const rot = isFaceToFace && moveAnim.capturedPiece.color === 'b';
        this.drawPiece(
          moveAnim.capturedPiece.kind,
          moveAnim.capturedPiece.color,
          cx,
          cy,
          cell,
          rot,
          capScale,
          2.2,
          0.26 * capAlpha,
          capAlpha
        );
      }
    }

    // 8. 绘制落盘暖金微光涟漪（触盘瞬间向外轻柔扩散消散）
    if (moveAnim && now >= moveAnim.rippleStartMs) {
      const ripT = (now - moveAnim.rippleStartMs) / moveAnim.rippleDurationMs;
      if (ripT >= 0 && ripT < 1.0) {
        const easedRip = this.easeOutCubic(ripT);
        const rv = this.toVisual(moveAnim.primary.toRow, moveAnim.primary.toCol);
        const rcx = rv.col * cell + cell / 2;
        const rcy = rv.row * cell + cell / 2;
        const radius = cell * (0.20 + 0.36 * easedRip);
        const alpha = 0.56 * (1.0 - easedRip);

        ctx.save();
        ctx.beginPath();
        ctx.arc(rcx, rcy, radius, 0, Math.PI * 2);
        ctx.strokeStyle = `rgba(228, 192, 99, ${alpha.toFixed(3)})`;
        ctx.lineWidth = 2.0 * (1.0 - 0.5 * easedRip);
        ctx.stroke();
        ctx.restore();
      }
    }

    // 9. 绘制顶层正在滑行落盘的棋子（含王车易位双子同步滑行与轻盈抬落物理）
    if (isMoveFlying && moveAnim) {
      const eased = this.easeOutVelvet(moveRawT);
      const liftArc = Math.sin(eased * Math.PI);
      const flyScale = 1.0 + 0.13 * liftArc;
      const liftOffset = -4.5 * liftArc;
      const flyShadowY = 2.4 + 9.0 * liftArc;
      const flyShadowAlpha = 0.36 - 0.12 * liftArc;

      if (moveAnim.rookFlight) {
        this.drawFlyingPiece(
          moveAnim.rookFlight,
          eased,
          cell,
          isFaceToFace,
          1.0 + 0.08 * liftArc,
          -2.8 * liftArc,
          2.4 + 6.0 * liftArc,
          flyShadowAlpha
        );
      }

      this.drawFlyingPiece(
        moveAnim.primary,
        eased,
        cell,
        isFaceToFace,
        flyScale,
        liftOffset,
        flyShadowY,
        flyShadowAlpha
      );
    }

    // 10. 绘制 Stockfish 暖金提示箭头（320ms 平滑延伸）
    if (this.hintMove) {
      let hintProg = 1.0;
      if (this.hintStartMs > 0) {
        hintProg = this.easeOutVelvet((now - this.hintStartMs) / this.HINT_DURATION_MS);
      }
      this.drawHintArrow(this.hintMove, cell, hintProg);
    }

    // 11. 绘制合法目标点与可吃子光环（随选子柔和绽放）
    this.drawLegalMoveHints(cell, selProgress);
  }

  private drawFlyingPiece(
    flight: ActivePieceFlight,
    easedProgress: number,
    cell: number,
    isFaceToFace: boolean,
    pieceScale: number,
    liftOffsetY: number,
    shadowOffsetY: number,
    shadowAlpha: number
  ): void {
    const fromV = this.toVisual(flight.fromRow, flight.fromCol);
    const toV = this.toVisual(flight.toRow, flight.toCol);
    const x1 = fromV.col * cell + cell / 2;
    const y1 = fromV.row * cell + cell / 2;
    const x2 = toV.col * cell + cell / 2;
    const y2 = toV.row * cell + cell / 2;

    const curX = x1 + (x2 - x1) * easedProgress;
    const curY = y1 + (y2 - y1) * easedProgress;
    const rot = isFaceToFace && flight.piece.color === 'b';

    this.drawPiece(
      flight.piece.kind,
      flight.piece.color,
      curX,
      curY + liftOffsetY,
      cell,
      rot,
      pieceScale,
      shadowOffsetY,
      shadowAlpha,
      1.0
    );
  }

  private toVisual(row: number, col: number): SquareCoord {
    return {
      row: this.boardFlipped ? 7 - row : row,
      col: this.boardFlipped ? 7 - col : col
    };
  }

  private drawSquareHighlight(
    row: number,
    col: number,
    cell: number,
    fill: string,
    drawRim: boolean,
    alphaScale: number
  ): void {
    const v = this.toVisual(row, col);
    const x = v.col * cell;
    const y = v.row * cell;
    const ctx = this.ctx;
    ctx.fillStyle = fill;
    ctx.fillRect(x, y, cell, cell);

    if (drawRim) {
      ctx.strokeStyle = `rgba(228, 192, 99, ${(0.52 * alphaScale).toFixed(3)})`;
      ctx.lineWidth = 1.2;
      ctx.strokeRect(x + 1, y + 1, cell - 2, cell - 2);
    }
  }

  private drawCoordinates(cell: number): void {
    const ctx = this.ctx;
    const fontSize = Math.max(8, Math.round(cell * 0.20));
    ctx.font = `500 ${fontSize}vp sans-serif`;

    for (let vr = 0; vr < 8; vr++) {
      const br = this.boardFlipped ? 7 - vr : vr;
      const bc = this.boardFlipped ? 7 : 0;
      const isLight = (br + bc) % 2 === 0;
      ctx.fillStyle = isLight ? 'rgba(243, 239, 232, 0.44)' : 'rgba(154, 166, 184, 0.44)';
      ctx.textAlign = 'left';
      ctx.textBaseline = 'top';
      ctx.fillText(RANKS[br], 3.5, vr * cell + 3);
    }

    for (let vc = 0; vc < 8; vc++) {
      const br = this.boardFlipped ? 0 : 7;
      const bc = this.boardFlipped ? 7 - vc : vc;
      const isLight = (br + bc) % 2 === 0;
      ctx.fillStyle = isLight ? 'rgba(243, 239, 232, 0.44)' : 'rgba(154, 166, 184, 0.44)';
      ctx.textAlign = 'right';
      ctx.textBaseline = 'bottom';
      ctx.fillText(FILES[bc], (vc + 1) * cell - 3.5, 8 * cell - 2.5);
    }
  }

  private drawLegalMoveHints(cell: number, bloomProgress: number): void {
    const ctx = this.ctx;
    const seen = new Set<string>();
    const scaleFactor = 0.45 + 0.55 * bloomProgress;

    for (const move of this.legalTargets) {
      const key = `${move.toRow}_${move.toCol}`;
      if (seen.has(key)) {
        continue;
      }
      seen.add(key);

      const v = this.toVisual(move.toRow, move.toCol);
      const x = v.col * cell;
      const y = v.row * cell;
      const cx = x + cell / 2;
      const cy = y + cell / 2;

      if (move.captured) {
        ctx.beginPath();
        ctx.arc(cx, cy, cell * 0.42 * scaleFactor, 0, Math.PI * 2);
        ctx.strokeStyle = `rgba(228, 192, 99, ${(0.92 * bloomProgress).toFixed(3)})`;
        ctx.lineWidth = 2.4;
        ctx.stroke();
      } else {
        ctx.beginPath();
        ctx.arc(cx, cy, cell * 0.135 * scaleFactor, 0, Math.PI * 2);
        ctx.fillStyle = `rgba(228, 192, 99, ${(0.86 * bloomProgress).toFixed(3)})`;
        ctx.fill();
      }
    }
  }

  private drawHintArrow(move: ChessMove, cell: number, drawProgress: number): void {
    if (drawProgress <= 0.04) {
      return;
    }
    const ctx = this.ctx;
    const fromV = this.toVisual(move.fromRow, move.fromCol);
    const toV = this.toVisual(move.toRow, move.toCol);
    const x1 = fromV.col * cell + cell / 2;
    const y1 = fromV.row * cell + cell / 2;
    const fullX2 = toV.col * cell + cell / 2;
    const fullY2 = toV.row * cell + cell / 2;

    const angle = Math.atan2(fullY2 - y1, fullX2 - x1);
    const headLen = cell * 0.34 * Math.min(1.0, drawProgress * 1.4);
    const shorten = cell * 0.12;
    const targetEx = fullX2 - Math.cos(angle) * shorten;
    const targetEy = fullY2 - Math.sin(angle) * shorten;

    const ex = x1 + (targetEx - x1) * drawProgress;
    const ey = y1 + (targetEy - y1) * drawProgress;

    ctx.save();
    ctx.globalAlpha = Math.min(1.0, 0.25 + 0.75 * drawProgress);
    ctx.strokeStyle = AtelierPalette.BOARD_HINT_ARROW;
    ctx.fillStyle = AtelierPalette.WARM_GOLD;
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
    kind: PieceKind,
    color: PieceColor,
    cx: number,
    cy: number,
    cell: number,
    rotate180: boolean,
    pieceScale: number,
    shadowOffsetY: number,
    shadowAlpha: number,
    pieceAlpha: number
  ): void {
    const ctx = this.ctx;
    const scale = (cell / 100.0) * pieceScale;

    // 1. 柔和动态电影投影（抬起时下沉分离，落盘时自然收紧）
    ctx.save();
    ctx.globalAlpha = pieceAlpha;
    ctx.translate(cx, cy + shadowOffsetY);
    if (rotate180) {
      ctx.rotate(Math.PI);
    }
    ctx.scale(scale, scale);
    this.tracePiecePath(ctx, kind);
    ctx.fillStyle = `rgba(0, 0, 0, ${shadowAlpha.toFixed(3)})`;
    ctx.fill();
    ctx.restore();

    // 2. 棋子本体与轮廓
    ctx.save();
    ctx.globalAlpha = pieceAlpha;
    ctx.translate(cx, cy);
    if (rotate180) {
      ctx.rotate(Math.PI);
    }
    ctx.scale(scale, scale);

    const fill = color === 'w' ? AtelierPalette.PIECE_WHITE_FILL : AtelierPalette.PIECE_BLACK_FILL;
    const stroke = color === 'w' ? AtelierPalette.PIECE_WHITE_STROKE : AtelierPalette.PIECE_BLACK_RIM;
    const accent = color === 'w' ? AtelierPalette.PIECE_WHITE_ACCENT : AtelierPalette.PIECE_BLACK_ACCENT;

    this.tracePiecePath(ctx, kind);
    ctx.fillStyle = fill;
    ctx.fill();
    ctx.lineWidth = color === 'w' ? 3.4 : 3.2;
    ctx.lineJoin = 'round';
    ctx.lineCap = 'round';
    ctx.strokeStyle = stroke;
    ctx.stroke();

    // 3. 精致雕塑内线细节
    this.drawPieceInteriorDetail(ctx, kind, color, accent);
    ctx.restore();
  }

  private tracePiecePath(ctx: CanvasRenderingContext2D, kind: PieceKind): void {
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

  private drawPieceInteriorDetail(
    ctx: CanvasRenderingContext2D,
    kind: PieceKind,
    color: PieceColor,
    accent: string
  ): void {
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
      ctx.strokeStyle = color === 'w' ? AtelierPalette.PIECE_WHITE_STROKE : AtelierPalette.WARM_GOLD;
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
      ctx.fillStyle = color === 'w' ? AtelierPalette.PIECE_WHITE_STROKE : AtelierPalette.WARM_GOLD;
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
      ctx.fillStyle = AtelierPalette.WARM_GOLD;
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
      ctx.strokeStyle = color === 'w' ? accent : AtelierPalette.WARM_GOLD;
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
