/**
 * 高工艺矢量国际象棋棋盘（Canvas 渲染）
 * 特点：
 * 1. 瑞士海报硬朗边框 + 清新矿物蓝绿棋格 + 细腻 Riso 套印落子微影
 * 2. 原生矢量几何雕塑风国际象棋棋子（绝不使用廉价系统 Emoji）
 * 3. 同机双人面对面模式自动将黑方棋子旋转 180°，让对面棋手顺向直视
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
    // 合并同一帧内多个 @Prop 变更，确保全部属性同步完毕后再重绘 Canvas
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
    .width(this.boardSize + AtelierMetrics.RULE_WIDTH * 2)
    .height(this.boardSize + AtelierMetrics.RULE_WIDTH * 2)
    .backgroundColor(AtelierPalette.INK)
    .padding(AtelierMetrics.RULE_WIDTH)
    .borderRadius(AtelierMetrics.POSTER_RADIUS)
  }

  private renderBoard(): void {
    const size = this.boardSize;
    if (size <= 0) {
      return;
    }
    const cell = size / 8.0;
    const ctx = this.ctx;
    ctx.clearRect(0, 0, size, size);

    // 1. 绘制 64 棋格底色
    for (let vr = 0; vr < 8; vr++) {
      for (let vc = 0; vc < 8; vc++) {
        const br = this.boardFlipped ? 7 - vr : vr;
        const bc = this.boardFlipped ? 7 - vc : vc;
        const isLight = (br + bc) % 2 === 0;
        const x = vc * cell;
        const y = vr * cell;

        ctx.fillStyle = isLight ? AtelierPalette.BOARD_LIGHT : AtelierPalette.BOARD_DARK;
        ctx.fillRect(x, y, cell + 0.5, cell + 0.5);

        // 暗格叠加极轻微 Riso 印刷微网点（克制质感）
        if (!isLight) {
          ctx.fillStyle = 'rgba(14, 29, 36, 0.045)';
          const step = cell / 5;
          for (let dy = step * 0.6; dy < cell; dy += step) {
            for (let dx = step * 0.6; dx < cell; dx += step) {
              ctx.beginPath();
              ctx.arc(x + dx, y + dy, 0.75, 0, Math.PI * 2);
              ctx.fill();
            }
          }
        }
      }
    }

    // 2. 绘制上一步落子轨迹（钴蓝套印叠层 + 边角对位线）
    if (this.lastMove) {
      this.drawSquareHighlight(this.lastMove.fromRow, this.lastMove.fromCol, cell, AtelierPalette.BOARD_LAST_FROM, false);
      this.drawSquareHighlight(this.lastMove.toRow, this.lastMove.toCol, cell, AtelierPalette.BOARD_LAST_TO, true);
    }

    // 3. 绘制选中棋格（翠绿高亮 + 2px 瑞士内框）
    if (this.selectedSquare) {
      const sv = this.toVisual(this.selectedSquare.row, this.selectedSquare.col);
      const x = sv.col * cell;
      const y = sv.row * cell;
      ctx.fillStyle = AtelierPalette.BOARD_SELECTED;
      ctx.fillRect(x, y, cell, cell);
      ctx.strokeStyle = AtelierPalette.INK;
      ctx.lineWidth = 2;
      ctx.strokeRect(x + 1, y + 1, cell - 2, cell - 2);
    }

    // 4. 绘制将军警示（印章朱红）
    if (this.checkedKingSquare) {
      const kv = this.toVisual(this.checkedKingSquare.row, this.checkedKingSquare.col);
      const x = kv.col * cell;
      const y = kv.row * cell;
      ctx.fillStyle = AtelierPalette.CHECK_GLOW;
      ctx.fillRect(x, y, cell, cell);
      ctx.strokeStyle = AtelierPalette.CHECK_STAMP;
      ctx.lineWidth = 2.5;
      ctx.strokeRect(x + 1.5, y + 1.5, cell - 3, cell - 3);
    }

    // 5. 绘制棋盘坐标（严格瑞士小号粗体无衬线）
    this.drawCoordinates(cell);

    // 6. 绘制所有棋子（同机双人面对面模式下，黑棋旋转 180°）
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

    // 7. 绘制 Stockfish 提示箭头（位于棋子之上清晰可读）
    if (this.hintMove) {
      this.drawHintArrow(this.hintMove, cell);
    }

    // 8. 绘制合法目标格指示点 / 吃子框（位于棋子之上清晰可读）
    this.drawLegalMoveHints(cell);
  }

  private toVisual(row: number, col: number): SquareCoord {
    return {
      row: this.boardFlipped ? 7 - row : row,
      col: this.boardFlipped ? 7 - col : col
    };
  }

  private drawSquareHighlight(row: number, col: number, cell: number, fill: string, drawBrackets: boolean): void {
    const v = this.toVisual(row, col);
    const x = v.col * cell;
    const y = v.row * cell;
    const ctx = this.ctx;
    ctx.fillStyle = fill;
    ctx.fillRect(x, y, cell, cell);

    if (drawBrackets) {
      const len = cell * 0.22;
      ctx.strokeStyle = AtelierPalette.COBALT;
      ctx.lineWidth = 2;
      ctx.beginPath();
      // 左上角标
      ctx.moveTo(x + 2, y + 2 + len);
      ctx.lineTo(x + 2, y + 2);
      ctx.lineTo(x + 2 + len, y + 2);
      // 右下角标
      ctx.moveTo(x + cell - 2 - len, y + cell - 2);
      ctx.lineTo(x + cell - 2, y + cell - 2);
      ctx.lineTo(x + cell - 2, y + cell - 2 - len);
      ctx.stroke();
    }
  }

  private drawCoordinates(cell: number): void {
    const ctx = this.ctx;
    const fontSize = Math.max(8, Math.round(cell * 0.21));
    ctx.font = `700 ${fontSize}vp sans-serif`;

    // 左侧行号 1-8
    for (let vr = 0; vr < 8; vr++) {
      const br = this.boardFlipped ? 7 - vr : vr;
      const bc = this.boardFlipped ? 7 : 0;
      const isLight = (br + bc) % 2 === 0;
      ctx.fillStyle = isLight ? AtelierPalette.VIRIDIAN : AtelierPalette.INK;
      ctx.textAlign = 'left';
      ctx.textBaseline = 'top';
      ctx.fillText(RANKS[br], 3, vr * cell + 2.5);
    }

    // 底部列号 a-h
    for (let vc = 0; vc < 8; vc++) {
      const br = this.boardFlipped ? 0 : 7;
      const bc = this.boardFlipped ? 7 - vc : vc;
      const isLight = (br + bc) % 2 === 0;
      ctx.fillStyle = isLight ? AtelierPalette.VIRIDIAN : AtelierPalette.INK;
      ctx.textAlign = 'right';
      ctx.textBaseline = 'bottom';
      ctx.fillText(FILES[bc], (vc + 1) * cell - 3, 8 * cell - 2);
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
        // 可吃子格：四角翠绿实线折角框（硬核瑞士几何标示）
        const corner = cell * 0.24;
        ctx.strokeStyle = AtelierPalette.VIRIDIAN;
        ctx.lineWidth = 2.6;
        ctx.beginPath();
        // 左上
        ctx.moveTo(x + 3, y + 3 + corner);
        ctx.lineTo(x + 3, y + 3);
        ctx.lineTo(x + 3 + corner, y + 3);
        // 右上
        ctx.moveTo(x + cell - 3 - corner, y + 3);
        ctx.lineTo(x + cell - 3, y + 3);
        ctx.lineTo(x + cell - 3, y + 3 + corner);
        // 左下
        ctx.moveTo(x + 3, y + cell - 3 - corner);
        ctx.lineTo(x + 3, y + cell - 3);
        ctx.lineTo(x + 3 + corner, y + cell - 3);
        // 右下
        ctx.moveTo(x + cell - 3 - corner, y + cell - 3);
        ctx.lineTo(x + cell - 3, y + cell - 3);
        ctx.lineTo(x + cell - 3, y + cell - 3 - corner);
        ctx.stroke();
      } else {
        // 合法空格：翠绿实心几何圆点 + 微墨描边
        ctx.beginPath();
        ctx.arc(cx, cy, cell * 0.145, 0, Math.PI * 2);
        ctx.fillStyle = AtelierPalette.VIRIDIAN;
        ctx.fill();
        ctx.lineWidth = 1.2;
        ctx.strokeStyle = AtelierPalette.PAPER_CARD;
        ctx.stroke();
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
    const shorten = cell * 0.14;
    const ex = x2 - Math.cos(angle) * shorten;
    const ey = y2 - Math.sin(angle) * shorten;

    ctx.save();
    ctx.strokeStyle = 'rgba(18, 86, 168, 0.82)';
    ctx.fillStyle = 'rgba(18, 86, 168, 0.88)';
    ctx.lineWidth = cell * 0.13;
    ctx.lineCap = 'butt';

    ctx.beginPath();
    ctx.moveTo(x1, y1);
    ctx.lineTo(ex - Math.cos(angle) * headLen * 0.65, ey - Math.sin(angle) * headLen * 0.65);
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

  /**
   * 绘制高工艺建筑几何 Staunton 国际象棋棋子（含 Riso 印刷微偏移底影）
   */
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

    // 第一层：Riso 套印硬边微阴影（钴蓝微偏 1.8vp，零模糊）
    ctx.save();
    ctx.translate(cx + 1.8, cy + 1.8);
    if (rotate180) {
      ctx.rotate(Math.PI);
    }
    ctx.scale(scale, scale);
    this.tracePiecePath(ctx, kind);
    ctx.fillStyle = color === 'w' ? 'rgba(18, 86, 168, 0.24)' : 'rgba(14, 124, 107, 0.30)';
    ctx.fill();
    ctx.restore();

    // 第二层：棋子实体与精致轮廓线
    ctx.save();
    ctx.translate(cx, cy);
    if (rotate180) {
      ctx.rotate(Math.PI);
    }
    ctx.scale(scale, scale);

    const fill = color === 'w' ? AtelierPalette.PIECE_WHITE_FILL : AtelierPalette.PIECE_BLACK_FILL;
    const stroke = color === 'w' ? AtelierPalette.PIECE_WHITE_STROKE : AtelierPalette.PIECE_BLACK_STROKE;
    const accent = color === 'w' ? AtelierPalette.PIECE_WHITE_ACCENT : AtelierPalette.PIECE_BLACK_ACCENT;

    this.tracePiecePath(ctx, kind);
    ctx.fillStyle = fill;
    ctx.fill();
    ctx.lineWidth = 4.2;
    ctx.lineJoin = 'round';
    ctx.lineCap = 'round';
    ctx.strokeStyle = stroke;
    ctx.stroke();

    // 第三层：棋子内部精致建筑细节线（赋予雕塑高级感）
    this.drawPieceInteriorDetail(ctx, kind, stroke, accent);

    ctx.restore();
  }

  private tracePiecePath(ctx: CanvasRenderingContext2D, kind: PieceKind): void {
    ctx.beginPath();
    if (kind === 'p') {
      // 兵：几何圆头 + 领环 + 建筑斜身底座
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
      // 车：三齿棱堡城垛 + 刚直建筑塔身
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
      // 马：雕塑感折线马首轮廓 + 稳重基座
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
      // 象：圆顶冠珠 + 修长主教冠 + 领座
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
      // 后：五芒放射王冠 + 优雅收腰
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
      // 王：瑞士几何十字王冠 + 双瓣拱肩 + 建筑基台
      // 顶部十字
      ctx.rect(-3.5, -42, 7, 18);
      ctx.rect(-10, -36, 20, 6.5);
      // 王冠主体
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
    stroke: string,
    accent: string
  ): void {
    ctx.strokeStyle = accent;
    ctx.lineWidth = 3.2;
    ctx.beginPath();
    // 统一底座水平装饰线
    ctx.moveTo(-19, 28);
    ctx.lineTo(19, 28);
    ctx.stroke();

    if (kind === 'r') {
      ctx.beginPath();
      ctx.moveTo(-16, -9);
      ctx.lineTo(16, -9);
      ctx.stroke();
    } else if (kind === 'b') {
      // 主教冠经典斜切口
      ctx.strokeStyle = stroke;
      ctx.lineWidth = 3.5;
      ctx.beginPath();
      ctx.moveTo(-5, -14);
      ctx.lineTo(9, -3);
      ctx.stroke();
      ctx.strokeStyle = accent;
      ctx.lineWidth = 2.8;
      ctx.beginPath();
      ctx.moveTo(-11, 14);
      ctx.lineTo(11, 14);
      ctx.stroke();
    } else if (kind === 'n') {
      // 马眼与鬃毛装饰线
      ctx.fillStyle = accent;
      ctx.beginPath();
      ctx.arc(-9, -11, 3.0, 0, Math.PI * 2);
      ctx.fill();
      ctx.strokeStyle = accent;
      ctx.lineWidth = 2.8;
      ctx.beginPath();
      ctx.moveTo(7, -21);
      ctx.quadraticCurveTo(15, -4, 9, 15);
      ctx.stroke();
    } else if (kind === 'q') {
      // 王冠珠点
      ctx.fillStyle = accent;
      const crownTips: number[][] = [[-31, -21], [-13, -30], [0, -35], [13, -30], [31, -21]];
      for (const pt of crownTips) {
        ctx.beginPath();
        ctx.arc(pt[0], pt[1], 3.3, 0, Math.PI * 2);
        ctx.fill();
      }
      ctx.strokeStyle = accent;
      ctx.lineWidth = 2.8;
      ctx.beginPath();
      ctx.moveTo(-17, 17);
      ctx.lineTo(17, 17);
      ctx.stroke();
    } else if (kind === 'k') {
      ctx.strokeStyle = accent;
      ctx.lineWidth = 2.8;
      ctx.beginPath();
      ctx.moveTo(0, -8);
      ctx.lineTo(0, 17);
      ctx.moveTo(-16, 17);
      ctx.lineTo(16, 17);
      ctx.stroke();
    }
  }
}
