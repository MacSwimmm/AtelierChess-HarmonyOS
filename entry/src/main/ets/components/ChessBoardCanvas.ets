/**
 * 电影暗场矢量国际象棋棋盘（Canvas 渲染）
 * 特点：
 * 1. 柔和暗板岩棋格 + 16vp 玻璃圆角细框 + 轻盈环境浮影
 * 2. 暖象牙白棋与黑曜石黑棋（黑棋自带柔和银白微光轮廓，在暗场中雕塑感十足）
 * 3. 暖金高亮轨迹、合法点位与 Stockfish 提示箭头
 * 4. 同机双人面对面模式下，黑方棋子自动旋转 180°
 */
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

@Component
export struct ChessBoardCanvas {
  @Prop @Watch('scheduleRender') boardSize: number = 340;
  @Prop @Watch('scheduleRender') boardFlipped: boolean = false;
  @Prop @Watch('scheduleRender') gameMode: GameMode = 'ai';
  @Prop @Watch('scheduleRender') tabletopOrientation: TabletopOrientation = 'face_to_face';
  @Prop @Watch('scheduleRender') selectedSquare: SquareCoord | undefined = undefined;
  @Prop @Watch('scheduleRender') legalTargets: ChessMove[] = [];
  @Prop @Watch('scheduleRender') lastMove: ChessMove | undefined = undefined;
  @Prop @Watch('scheduleRender') hintMove: ChessMove | undefined = undefined;
  @Prop @Watch('scheduleRender') checkedKingSquare: SquareCoord | undefined = undefined;
  @Prop @Watch('scheduleRender') boardMatrix: (Piece | undefined)[][] = [];
  @Prop @Watch('scheduleRender') boardVersion: number = 0;

  onSquareTap: (row: number, col: number) => void = () => {};

  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private isCanvasReady: boolean = false;
  private pendingRenderTimer: number = -1;

  scheduleRender(): void {
    if (!this.isCanvasReady) {
      return;
    }
    if (this.pendingRenderTimer !== -1) {
      clearTimeout(this.pendingRenderTimer);
    }
    this.pendingRenderTimer = setTimeout(() => {
      this.pendingRenderTimer = -1;
      if (this.isCanvasReady) {
        this.renderBoard();
      }
    }, 0);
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
          this.renderBoard();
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

  private renderBoard(): void {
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

    // 2. 绘制上一步落子暖金柔光轨迹
    if (this.lastMove) {
      this.drawSquareHighlight(this.lastMove.fromRow, this.lastMove.fromCol, cell, AtelierPalette.BOARD_LAST_FROM, false);
      this.drawSquareHighlight(this.lastMove.toRow, this.lastMove.toCol, cell, AtelierPalette.BOARD_LAST_TO, true);
    }

    // 3. 绘制选中棋格（暖金高光内框）
    if (this.selectedSquare) {
      const sv = this.toVisual(this.selectedSquare.row, this.selectedSquare.col);
      const x = sv.col * cell;
      const y = sv.row * cell;
      ctx.fillStyle = AtelierPalette.BOARD_SELECTED;
      ctx.fillRect(x, y, cell, cell);
      ctx.strokeStyle = AtelierPalette.WARM_GOLD;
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

    // 5. 绘制克制细腻的坐标角标
    this.drawCoordinates(cell);

    // 6. 绘制雕塑感棋子（同机面对面模式黑棋自动旋转 180°）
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
        const v = this.toVisual(br, bc);
        const cx = v.col * cell + cell / 2;
        const cy = v.row * cell + cell / 2;
        const rotate180 = isFaceToFace && piece.color === 'b';
        this.drawPiece(piece.kind, piece.color, cx, cy, cell, rotate180);
      }
    }

    // 7. 绘制 Stockfish 暖金提示箭头
    if (this.hintMove) {
      this.drawHintArrow(this.hintMove, cell);
    }

    // 8. 绘制合法目标点与可吃子光环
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
    const ctx = this.ctx;
    ctx.fillStyle = fill;
    ctx.fillRect(x, y, cell, cell);

    if (drawRim) {
      ctx.strokeStyle = 'rgba(228, 192, 99, 0.52)';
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

  private drawLegalMoveHints(cell: number): void {
    const ctx = this.ctx;
    const seen = new Set<string>();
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
        // 可吃子格：精致暖金圆环
        ctx.beginPath();
        ctx.arc(cx, cy, cell * 0.42, 0, Math.PI * 2);
        ctx.strokeStyle = AtelierPalette.WARM_GOLD;
        ctx.lineWidth = 2.4;
        ctx.stroke();
      } else {
        // 合法空格：柔和暖金光点
        ctx.beginPath();
        ctx.arc(cx, cy, cell * 0.135, 0, Math.PI * 2);
        ctx.fillStyle = AtelierPalette.BOARD_LEGAL_DOT;
        ctx.fill();
      }
    }
  }

  private drawHintArrow(move: ChessMove, cell: number): void {
    const ctx = this.ctx;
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
    ctx.strokeStyle = AtelierPalette.BOARD_HINT_ARROW;
    ctx.fillStyle = AtelierPalette.WARM_GOLD;
    ctx.lineWidth = cell * 0.12;
    ctx.lineCap = 'round';

    ctx.beginPath();
    ctx.moveTo(x1, y1);
    ctx.lineTo(ex - Math.cos(angle) * headLen * 0.62, ey - Math.sin(angle) * headLen * 0.62);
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
    rotate180: boolean
  ): void {
    const ctx = this.ctx;
    const scale = cell / 100.0;

    // 1. 柔和电影投影
    ctx.save();
    ctx.translate(cx, cy + 2.4);
    if (rotate180) {
      ctx.rotate(Math.PI);
    }
    ctx.scale(scale, scale);
    this.tracePiecePath(ctx, kind);
    ctx.fillStyle = 'rgba(0, 0, 0, 0.36)';
    ctx.fill();
    ctx.restore();

    // 2. 棋子本体与轮廓
    ctx.save();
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
