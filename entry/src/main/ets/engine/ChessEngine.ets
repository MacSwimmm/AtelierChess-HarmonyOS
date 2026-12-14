/**
 * 完整 FIDE 国际象棋规则引擎（纯 ArkTS 实现）
 * 支持：全套合法走法校验、王车易位、吃过路兵、兵升变、将军/将杀/逼和/50步/三次重复/子力不足判定、FEN 与 SAN 记谱、悔棋栈。
 */
import {
  algebraicToSquare,
  CastlingRights,
  ChessMove,
  FILES,
  GameStatus,
  MaterialSummary,
  MoveRecord,
  oppositeColor,
  Piece,
  PieceColor,
  PieceKind,
  pieceMaterialValue,
  RANKS,
  SquareCoord,
  squareToAlgebraic
} from './ChessTypes';

interface UndoSnapshot {
  move: ChessMove;
  prevCastling: CastlingRights;
  prevEnPassant?: SquareCoord;
  prevHalfMoveClock: number;
  prevFullMoveNumber: number;
  prevPositionKey: string;
}

interface MinorPieceInfo {
  color: PieceColor;
  kind: PieceKind;
  sqColor: number;
}

export interface ReplaySnapshot {
  boardMatrix: (Piece | undefined)[][];
  lastMove: ChessMove | undefined;
  checkedKingSquare: SquareCoord | undefined;
  turn: PieceColor;
  moveNumber: number;
}

export class ChessEngine {
  private initialFen: string = 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1';
  private board: (Piece | undefined)[][] = [];
  private turn: PieceColor = 'w';
  private castling: CastlingRights = {
    whiteKingside: true,
    whiteQueenside: true,
    blackKingside: true,
    blackQueenside: true
  };
  private enPassantTarget?: SquareCoord = undefined;
  private halfMoveClock: number = 0;
  private fullMoveNumber: number = 1;

  private undoStack: UndoSnapshot[] = [];
  private history: MoveRecord[] = [];
  private positionCounts: Map<string, number> = new Map<string, number>();

  constructor() {
    this.reset();
  }

  public reset(): void {
    this.loadFen('rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1');
  }

  public loadFen(fen: string): void {
    this.initialFen = fen.trim();
    this.board = [];
    for (let r = 0; r < 8; r++) {
      const rowArr: (Piece | undefined)[] = [];
      for (let c = 0; c < 8; c++) {
        rowArr.push(undefined);
      }
      this.board.push(rowArr);
    }

    const parts = fen.trim().split(/\s+/);
    const placement = parts[0] ?? '';
    const rows = placement.split('/');
    for (let r = 0; r < 8 && r < rows.length; r++) {
      let c = 0;
      const rankStr = rows[r];
      for (let i = 0; i < rankStr.length && c < 8; i++) {
        const ch = rankStr.charAt(i);
        if (ch >= '1' && ch <= '8') {
          c += Number(ch);
        } else {
          const isUpper = ch === ch.toUpperCase();
          const lower = ch.toLowerCase();
          if (lower === 'p' || lower === 'n' || lower === 'b' || lower === 'r' || lower === 'q' || lower === 'k') {
            this.board[r][c] = {
              color: isUpper ? 'w' : 'b',
              kind: lower as PieceKind
            };
          }
          c++;
        }
      }
    }

    this.turn = (parts[1] === 'b') ? 'b' : 'w';

    const castleStr = parts[2] ?? '-';
    this.castling = {
      whiteKingside: castleStr.includes('K'),
      whiteQueenside: castleStr.includes('Q'),
      blackKingside: castleStr.includes('k'),
      blackQueenside: castleStr.includes('q')
    };

    const epStr = parts[3] ?? '-';
    this.enPassantTarget = epStr === '-' ? undefined : algebraicToSquare(epStr);
    const parsedHalf = parts[4] ? Number(parts[4]) : 0;
    const parsedFull = parts[5] ? Number(parts[5]) : 1;
    this.halfMoveClock = Number.isFinite(parsedHalf) && parsedHalf >= 0 ? Math.floor(parsedHalf) : 0;
    this.fullMoveNumber = Number.isFinite(parsedFull) && parsedFull >= 1 ? Math.floor(parsedFull) : 1;

    this.undoStack = [];
    this.history = [];
    this.positionCounts.clear();
    const initialKey = this.computePositionKey();
    this.positionCounts.set(initialKey, 1);
  }

  public getTurn(): PieceColor {
    return this.turn;
  }

  public getFullMoveNumber(): number {
    return this.fullMoveNumber;
  }

  public getPiece(row: number, col: number): Piece | undefined {
    if (row < 0 || row > 7 || col < 0 || col > 7) {
      return undefined;
    }
    return this.board[row][col];
  }

  public getBoardSnapshot(): (Piece | undefined)[][] {
    const copy: (Piece | undefined)[][] = [];
    for (let r = 0; r < 8; r++) {
      const rowCopy: (Piece | undefined)[] = [];
      for (let c = 0; c < 8; c++) {
        const p = this.board[r][c];
        rowCopy.push(p ? { color: p.color, kind: p.kind } : undefined);
      }
      copy.push(rowCopy);
    }
    return copy;
  }

  public getInitialFen(): string {
    return this.initialFen;
  }

  public getHistory(): MoveRecord[] {
    return this.history.slice();
  }

  public getUciHistory(): string[] {
    return this.history.map((rec: MoveRecord) => rec.uci);
  }

  /**
   * 从初始 FEN 与完整 UCI 历史序列无损恢复棋局（包含悔棋栈、王车易位权限与三次重复状态）
   */
  public replayFromUci(initialFen: string, uciList: string[]): boolean {
    this.loadFen(initialFen);
    for (const uci of uciList) {
      const legal = this.findLegalMoveByUci(uci);
      if (!legal) {
        return false;
      }
      this.makeMove(legal);
    }
    return true;
  }

  /**
   * 按标准 SAN 记谱查找当前局面的唯一合法着法（供 Lichess PGN 解析使用）
   */
  public findLegalMoveBySan(rawSan: string): ChessMove | undefined {
    const clean = rawSan.trim().replace(/[+#!?]+$/g, '').replace(/0-0-0/g, 'O-O-O').replace(/0-0/g, 'O-O');
    if (clean.length === 0) {
      return undefined;
    }
    const allLegal = this.getAllLegalMoves();
    for (const m of allLegal) {
      const prefix = this.buildSanPrefix(m, allLegal);
      if (prefix === clean) {
        return m;
      }
    }
    return undefined;
  }

  /**
   * 引擎连续失败时的本地战术启发式兜底选步（优先吃高价值子力与中心控制，保证 AI 绝不卡死）
   */
  public pickHeuristicFallbackMove(): ChessMove | undefined {
    const allLegal = this.getAllLegalMoves();
    if (allLegal.length === 0) {
      return undefined;
    }
    let bestMove: ChessMove = allLegal[0];
    let bestScore = -100000;
    for (const m of allLegal) {
      let score = 0;
      if (m.captured) {
        score += pieceMaterialValue(m.captured.kind) * 100 - pieceMaterialValue(m.piece.kind) * 10;
      }
      if (m.promotion) {
        score += pieceMaterialValue(m.promotion) * 90;
      }
      if (m.isCastleKingside || m.isCastleQueenside) {
        score += 40;
      }
      const centerDist = Math.abs(m.toRow - 3.5) + Math.abs(m.toCol - 3.5);
      score += Math.round((7 - centerDist) * 4);
      if (score > bestScore) {
        bestScore = score;
        bestMove = m;
      }
    }
    return bestMove;
  }

  public getLastMove(): ChessMove | undefined {
    if (this.history.length === 0) {
      return undefined;
    }
    return this.history[this.history.length - 1].move;
  }

  public canUndo(): boolean {
    return this.undoStack.length > 0;
  }

  /**
   * 无损获取指定半步数（0 = 开局，history.length = 当前局面）的复盘盘面快照
   */
  public getSnapshotAtPly(ply: number): ReplaySnapshot {
    const targetPly = Math.max(0, Math.min(ply, this.history.length));
    const replay = new ChessEngine();
    replay.loadFen(this.initialFen);
    for (let i = 0; i < targetPly; i++) {
      const uci = this.history[i].uci;
      const legal = replay.findLegalMoveByUci(uci);
      if (legal) {
        replay.makeMove(legal);
      }
    }
    const status = replay.getGameStatus();
    const checkedKing = (status === 'check' || status === 'checkmate')
      ? replay.findKing(replay.getTurn())
      : undefined;
    return {
      boardMatrix: replay.getBoardSnapshot(),
      lastMove: replay.getLastMove(),
      checkedKingSquare: checkedKing,
      turn: replay.getTurn(),
      moveNumber: replay.getFullMoveNumber()
    };
  }

  public toFen(): string {
    const rankStrings: string[] = [];
    for (let r = 0; r < 8; r++) {
      let emptyCount = 0;
      let rankStr = '';
      for (let c = 0; c < 8; c++) {
        const piece = this.board[r][c];
        if (!piece) {
          emptyCount++;
        } else {
          if (emptyCount > 0) {
            rankStr += emptyCount.toString();
            emptyCount = 0;
          }
          rankStr += piece.color === 'w' ? piece.kind.toUpperCase() : piece.kind;
        }
      }
      if (emptyCount > 0) {
        rankStr += emptyCount.toString();
      }
      rankStrings.push(rankStr);
    }

    let castleStr = '';
    if (this.castling.whiteKingside) {
      castleStr += 'K';
    }
    if (this.castling.whiteQueenside) {
      castleStr += 'Q';
    }
    if (this.castling.blackKingside) {
      castleStr += 'k';
    }
    if (this.castling.blackQueenside) {
      castleStr += 'q';
    }
    if (castleStr.length === 0) {
      castleStr = '-';
    }

    const epStr = this.enPassantTarget
      ? squareToAlgebraic(this.enPassantTarget.row, this.enPassantTarget.col)
      : '-';

    return `${rankStrings.join('/')} ${this.turn} ${castleStr} ${epStr} ${this.halfMoveClock} ${this.fullMoveNumber}`;
  }

  private computePositionKey(): string {
    const fenParts = this.toFen().split(' ');
    return `${fenParts[0]} ${fenParts[1]} ${fenParts[2]} ${fenParts[3]}`;
  }

  public findKing(color: PieceColor): SquareCoord | undefined {
    for (let r = 0; r < 8; r++) {
      for (let c = 0; c < 8; c++) {
        const p = this.board[r][c];
        if (p && p.color === color && p.kind === 'k') {
          return { row: r, col: c };
        }
      }
    }
    return undefined;
  }

  public isSquareAttacked(targetRow: number, targetCol: number, byColor: PieceColor): boolean {
    // 1. 兵攻击
    const pawnAttackRow = byColor === 'w' ? targetRow + 1 : targetRow - 1;
    if (pawnAttackRow >= 0 && pawnAttackRow < 8) {
      for (const dc of [-1, 1]) {
        const pc = targetCol + dc;
        if (pc >= 0 && pc < 8) {
          const p = this.board[pawnAttackRow][pc];
          if (p && p.color === byColor && p.kind === 'p') {
            return true;
          }
        }
      }
    }

    // 2. 马攻击
    const knightOffsets: number[][] = [
      [-2, -1], [-2, 1], [-1, -2], [-1, 2],
      [1, -2], [1, 2], [2, -1], [2, 1]
    ];
    for (const off of knightOffsets) {
      const nr = targetRow + off[0];
      const nc = targetCol + off[1];
      if (nr >= 0 && nr < 8 && nc >= 0 && nc < 8) {
        const p = this.board[nr][nc];
        if (p && p.color === byColor && p.kind === 'n') {
          return true;
        }
      }
    }

    // 3. 直线滑行攻击（车、后）
    const rookDirs: number[][] = [[-1, 0], [1, 0], [0, -1], [0, 1]];
    for (const dir of rookDirs) {
      let nr = targetRow + dir[0];
      let nc = targetCol + dir[1];
      while (nr >= 0 && nr < 8 && nc >= 0 && nc < 8) {
        const p = this.board[nr][nc];
        if (p) {
          if (p.color === byColor && (p.kind === 'r' || p.kind === 'q')) {
            return true;
          }
          break;
        }
        nr += dir[0];
        nc += dir[1];
      }
    }

    // 4. 斜线滑行攻击（象、后）
    const bishopDirs: number[][] = [[-1, -1], [-1, 1], [1, -1], [1, 1]];
    for (const dir of bishopDirs) {
      let nr = targetRow + dir[0];
      let nc = targetCol + dir[1];
      while (nr >= 0 && nr < 8 && nc >= 0 && nc < 8) {
        const p = this.board[nr][nc];
        if (p) {
          if (p.color === byColor && (p.kind === 'b' || p.kind === 'q')) {
            return true;
          }
          break;
        }
        nr += dir[0];
        nc += dir[1];
      }
    }

    // 5. 王攻击
    for (let dr = -1; dr <= 1; dr++) {
      for (let dc = -1; dc <= 1; dc++) {
        if (dr === 0 && dc === 0) {
          continue;
        }
        const nr = targetRow + dr;
        const nc = targetCol + dc;
        if (nr >= 0 && nr < 8 && nc >= 0 && nc < 8) {
          const p = this.board[nr][nc];
          if (p && p.color === byColor && p.kind === 'k') {
            return true;
          }
        }
      }
    }

    return false;
  }

  public isInCheck(color: PieceColor): boolean {
    const king = this.findKing(color);
    if (!king) {
      return false;
    }
    return this.isSquareAttacked(king.row, king.col, oppositeColor(color));
  }

  private generatePseudoLegalMovesForSquare(row: number, col: number): ChessMove[] {
    const piece = this.board[row][col];
    if (!piece) {
      return [];
    }

    const moves: ChessMove[] = [];
    const enemy = oppositeColor(piece.color);

    if (piece.kind === 'p') {
      const dir = piece.color === 'w' ? -1 : 1;
      const startRow = piece.color === 'w' ? 6 : 1;
      const promoRow = piece.color === 'w' ? 0 : 7;

      const oneStep = row + dir;
      if (oneStep >= 0 && oneStep < 8 && !this.board[oneStep][col]) {
        this.pushPawnMove(moves, row, col, oneStep, col, piece, undefined, false, promoRow);
        const twoStep = row + dir * 2;
        if (row === startRow && !this.board[twoStep][col]) {
          moves.push({
            fromRow: row,
            fromCol: col,
            toRow: twoStep,
            toCol: col,
            piece: piece,
            isEnPassant: false,
            isCastleKingside: false,
            isCastleQueenside: false
          });
        }
      }

      for (const dc of [-1, 1]) {
        const tc = col + dc;
        if (tc < 0 || tc > 7 || oneStep < 0 || oneStep > 7) {
          continue;
        }
        const target = this.board[oneStep][tc];
        if (target && target.color === enemy) {
          this.pushPawnMove(moves, row, col, oneStep, tc, piece, target, false, promoRow);
        } else if (
          this.enPassantTarget &&
          this.enPassantTarget.row === oneStep &&
          this.enPassantTarget.col === tc
        ) {
          const epPawn = this.board[row][tc];
          if (epPawn && epPawn.color === enemy && epPawn.kind === 'p') {
            moves.push({
              fromRow: row,
              fromCol: col,
              toRow: oneStep,
              toCol: tc,
              piece: piece,
              captured: epPawn,
              isEnPassant: true,
              isCastleKingside: false,
              isCastleQueenside: false
            });
          }
        }
      }
      return moves;
    }

    if (piece.kind === 'n') {
      const offsets: number[][] = [
        [-2, -1], [-2, 1], [-1, -2], [-1, 2],
        [1, -2], [1, 2], [2, -1], [2, 1]
      ];
      for (const off of offsets) {
        const nr = row + off[0];
        const nc = col + off[1];
        if (nr >= 0 && nr < 8 && nc >= 0 && nc < 8) {
          const target = this.board[nr][nc];
          if (!target || target.color === enemy) {
            moves.push({
              fromRow: row,
              fromCol: col,
              toRow: nr,
              toCol: nc,
              piece: piece,
              captured: target,
              isEnPassant: false,
              isCastleKingside: false,
              isCastleQueenside: false
            });
          }
        }
      }
      return moves;
    }

    if (piece.kind === 'b' || piece.kind === 'r' || piece.kind === 'q') {
      const dirs: number[][] = [];
      if (piece.kind === 'b' || piece.kind === 'q') {
        dirs.push([-1, -1], [-1, 1], [1, -1], [1, 1]);
      }
      if (piece.kind === 'r' || piece.kind === 'q') {
        dirs.push([-1, 0], [1, 0], [0, -1], [0, 1]);
      }
      for (const d of dirs) {
        let nr = row + d[0];
        let nc = col + d[1];
        while (nr >= 0 && nr < 8 && nc >= 0 && nc < 8) {
          const target = this.board[nr][nc];
          if (!target) {
            moves.push({
              fromRow: row,
              fromCol: col,
              toRow: nr,
              toCol: nc,
              piece: piece,
              isEnPassant: false,
              isCastleKingside: false,
              isCastleQueenside: false
            });
          } else {
            if (target.color === enemy) {
              moves.push({
                fromRow: row,
                fromCol: col,
                toRow: nr,
                toCol: nc,
                piece: piece,
                captured: target,
                isEnPassant: false,
                isCastleKingside: false,
                isCastleQueenside: false
              });
            }
            break;
          }
          nr += d[0];
          nc += d[1];
        }
      }
      return moves;
    }

    if (piece.kind === 'k') {
      for (let dr = -1; dr <= 1; dr++) {
        for (let dc = -1; dc <= 1; dc++) {
          if (dr === 0 && dc === 0) {
            continue;
          }
          const nr = row + dr;
          const nc = col + dc;
          if (nr >= 0 && nr < 8 && nc >= 0 && nc < 8) {
            const target = this.board[nr][nc];
            if (!target || target.color === enemy) {
              moves.push({
                fromRow: row,
                fromCol: col,
                toRow: nr,
                toCol: nc,
                piece: piece,
                captured: target,
                isEnPassant: false,
                isCastleKingside: false,
                isCastleQueenside: false
              });
            }
          }
        }
      }

      // 王车易位判定（不可在被将军状态下易位，且王经过和到达的格子均不可被攻击）
      const homeRow = piece.color === 'w' ? 7 : 0;
      if (row === homeRow && col === 4 && !this.isSquareAttacked(homeRow, 4, enemy)) {
        const canShort = piece.color === 'w' ? this.castling.whiteKingside : this.castling.blackKingside;
        if (
          canShort &&
          !this.board[homeRow][5] &&
          !this.board[homeRow][6] &&
          this.board[homeRow][7]?.kind === 'r' &&
          this.board[homeRow][7]?.color === piece.color &&
          !this.isSquareAttacked(homeRow, 5, enemy) &&
          !this.isSquareAttacked(homeRow, 6, enemy)
        ) {
          moves.push({
            fromRow: homeRow,
            fromCol: 4,
            toRow: homeRow,
            toCol: 6,
            piece: piece,
            isEnPassant: false,
            isCastleKingside: true,
            isCastleQueenside: false
          });
        }

        const canLong = piece.color === 'w' ? this.castling.whiteQueenside : this.castling.blackQueenside;
        if (
          canLong &&
          !this.board[homeRow][3] &&
          !this.board[homeRow][2] &&
          !this.board[homeRow][1] &&
          this.board[homeRow][0]?.kind === 'r' &&
          this.board[homeRow][0]?.color === piece.color &&
          !this.isSquareAttacked(homeRow, 3, enemy) &&
          !this.isSquareAttacked(homeRow, 2, enemy)
        ) {
          moves.push({
            fromRow: homeRow,
            fromCol: 4,
            toRow: homeRow,
            toCol: 2,
            piece: piece,
            isEnPassant: false,
            isCastleKingside: false,
            isCastleQueenside: true
          });
        }
      }
    }

    return moves;
  }

  private pushPawnMove(
    moves: ChessMove[],
    fromRow: number,
    fromCol: number,
    toRow: number,
    toCol: number,
    piece: Piece,
    captured: Piece | undefined,
    isEnPassant: boolean,
    promoRow: number
  ): void {
    if (toRow === promoRow) {
      const promoKinds: PieceKind[] = ['q', 'r', 'b', 'n'];
      for (const pk of promoKinds) {
        moves.push({
          fromRow: fromRow,
          fromCol: fromCol,
          toRow: toRow,
          toCol: toCol,
          piece: piece,
          captured: captured,
          promotion: pk,
          isEnPassant: isEnPassant,
          isCastleKingside: false,
          isCastleQueenside: false
        });
      }
    } else {
      moves.push({
        fromRow: fromRow,
        fromCol: fromCol,
        toRow: toRow,
        toCol: toCol,
        piece: piece,
        captured: captured,
        isEnPassant: isEnPassant,
        isCastleKingside: false,
        isCastleQueenside: false
      });
    }
  }

  private isMoveLegal(move: ChessMove): boolean {
    const movingColor = move.piece.color;
    // 临时落子检查是否导致己方王被将军
    const savedFrom = this.board[move.fromRow][move.fromCol];
    const savedTo = this.board[move.toRow][move.toCol];
    const savedEp = move.isEnPassant ? this.board[move.fromRow][move.toCol] : undefined;

    this.board[move.fromRow][move.fromCol] = undefined;
    this.board[move.toRow][move.toCol] = move.promotion
      ? { color: movingColor, kind: move.promotion }
      : savedFrom;
    if (move.isEnPassant) {
      this.board[move.fromRow][move.toCol] = undefined;
    }

    const kingSafe = !this.isInCheck(movingColor);

    // 还原棋盘
    this.board[move.fromRow][move.fromCol] = savedFrom;
    this.board[move.toRow][move.toCol] = savedTo;
    if (move.isEnPassant) {
      this.board[move.fromRow][move.toCol] = savedEp;
    }
    return kingSafe;
  }

  public getLegalMovesForSquare(row: number, col: number): ChessMove[] {
    const piece = this.board[row][col];
    if (!piece || piece.color !== this.turn) {
      return [];
    }
    const pseudo = this.generatePseudoLegalMovesForSquare(row, col);
    return pseudo.filter((m: ChessMove) => this.isMoveLegal(m));
  }

  public getAllLegalMoves(): ChessMove[] {
    const all: ChessMove[] = [];
    for (let r = 0; r < 8; r++) {
      for (let c = 0; c < 8; c++) {
        const p = this.board[r][c];
        if (p && p.color === this.turn) {
          const moves = this.getLegalMovesForSquare(r, c);
          for (const m of moves) {
            all.push(m);
          }
        }
      }
    }
    return all;
  }

  public moveToUci(move: ChessMove): string {
    const base = `${squareToAlgebraic(move.fromRow, move.fromCol)}${squareToAlgebraic(move.toRow, move.toCol)}`;
    return move.promotion ? `${base}${move.promotion}` : base;
  }

  public findLegalMoveByUci(uci: string): ChessMove | undefined {
    const trimmed = uci.trim().toLowerCase();
    if (trimmed.length < 4) {
      return undefined;
    }
    const fromSq = algebraicToSquare(trimmed.substring(0, 2));
    const toSq = algebraicToSquare(trimmed.substring(2, 4));
    if (!fromSq || !toSq) {
      return undefined;
    }
    const promoChar = trimmed.length >= 5 ? trimmed.charAt(4) : '';
    const legal = this.getLegalMovesForSquare(fromSq.row, fromSq.col);
    for (const m of legal) {
      if (m.toRow === toSq.row && m.toCol === toSq.col) {
        if (!m.promotion && promoChar.length === 0) {
          return m;
        }
        if (m.promotion && m.promotion === promoChar) {
          return m;
        }
      }
      // 兼容 Lichess / Chess960 王车易位 UCI（如 e1h1 -> 短易位，e1a1 -> 长易位）
      if (promoChar.length === 0 && m.piece.kind === 'k' && m.fromRow === toSq.row) {
        if (m.isCastleKingside && toSq.col === 7) {
          return m;
        }
        if (m.isCastleQueenside && toSq.col === 0) {
          return m;
        }
      }
    }
    return undefined;
  }

  /**
   * 判断当前轮走方是否存在一步直接将杀着法
   */
  public hasForcedMateInOne(): boolean {
    const legal = this.getAllLegalMoves();
    for (const m of legal) {
      this.makeMove(m);
      const isMate = this.getGameStatus() === 'checkmate';
      this.undoMove();
      if (isMate) {
        return true;
      }
    }
    return false;
  }

  /**
   * 玩家刚落子后（当前轮到对手），同步快速校验对手是否已落入强制 N 步被杀网（支持 1~2 步剩余玩家着法）
   * 用于「仅最优解」模式下即时认可等效强制杀棋变招（如 p32/p34/p59/p60），零引擎延迟。
   */
  public isOpponentForcedMatedIn(playerMovesRemaining: number): boolean {
    const status = this.getGameStatus();
    if (status === 'checkmate') {
      return true;
    }
    if (status !== 'playing' && status !== 'check') {
      return false;
    }
    if (playerMovesRemaining <= 0) {
      return false;
    }
    const opponentReplies = this.getAllLegalMoves();
    if (opponentReplies.length === 0) {
      return false;
    }
    for (const reply of opponentReplies) {
      this.makeMove(reply);
      let playerCanForceMate = false;
      if (playerMovesRemaining === 1) {
        playerCanForceMate = this.hasForcedMateInOne();
      } else {
        // 2 步剩余杀棋（即 3 步杀首着）：要求玩家续着为将军以保证毫秒级无卡顿响应
        const nextMoves = this.getAllLegalMoves();
        for (const nm of nextMoves) {
          this.makeMove(nm);
          const nextStatus = this.getGameStatus();
          if (nextStatus === 'checkmate') {
            playerCanForceMate = true;
          } else if (nextStatus === 'check' && this.isOpponentForcedMatedIn(playerMovesRemaining - 1)) {
            playerCanForceMate = true;
          }
          this.undoMove();
          if (playerCanForceMate) {
            break;
          }
        }
      }
      this.undoMove();
      if (!playerCanForceMate) {
        return false;
      }
    }
    return true;
  }

  public makeMove(move: ChessMove): MoveRecord {
    const allLegalBefore = this.getAllLegalMoves();
    const sanPrefix = this.buildSanPrefix(move, allLegalBefore);
    const moveNum = this.fullMoveNumber;
    const movingColor = this.turn;
    const prevKey = this.computePositionKey();

    this.undoStack.push({
      move: move,
      prevCastling: {
        whiteKingside: this.castling.whiteKingside,
        whiteQueenside: this.castling.whiteQueenside,
        blackKingside: this.castling.blackKingside,
        blackQueenside: this.castling.blackQueenside
      },
      prevEnPassant: this.enPassantTarget
        ? { row: this.enPassantTarget.row, col: this.enPassantTarget.col }
        : undefined,
      prevHalfMoveClock: this.halfMoveClock,
      prevFullMoveNumber: this.fullMoveNumber,
      prevPositionKey: prevKey
    });

    // 执行落子
    this.board[move.fromRow][move.fromCol] = undefined;
    this.board[move.toRow][move.toCol] = move.promotion
      ? { color: movingColor, kind: move.promotion }
      : { color: movingColor, kind: move.piece.kind };

    if (move.isEnPassant) {
      this.board[move.fromRow][move.toCol] = undefined;
    }
    if (move.isCastleKingside) {
      this.board[move.fromRow][5] = this.board[move.fromRow][7];
      this.board[move.fromRow][7] = undefined;
    } else if (move.isCastleQueenside) {
      this.board[move.fromRow][3] = this.board[move.fromRow][0];
      this.board[move.fromRow][0] = undefined;
    }

    // 更新王车易位权限
    if (move.piece.kind === 'k') {
      if (movingColor === 'w') {
        this.castling.whiteKingside = false;
        this.castling.whiteQueenside = false;
      } else {
        this.castling.blackKingside = false;
        this.castling.blackQueenside = false;
      }
    }
    if (move.fromRow === 7 && move.fromCol === 0 || move.toRow === 7 && move.toCol === 0) {
      this.castling.whiteQueenside = false;
    }
    if (move.fromRow === 7 && move.fromCol === 7 || move.toRow === 7 && move.toCol === 7) {
      this.castling.whiteKingside = false;
    }
    if (move.fromRow === 0 && move.fromCol === 0 || move.toRow === 0 && move.toCol === 0) {
      this.castling.blackQueenside = false;
    }
    if (move.fromRow === 0 && move.fromCol === 7 || move.toRow === 0 && move.toCol === 7) {
      this.castling.blackKingside = false;
    }

    // 更新吃过路兵目标格
    if (move.piece.kind === 'p' && Math.abs(move.toRow - move.fromRow) === 2) {
      this.enPassantTarget = {
        row: (move.fromRow + move.toRow) / 2,
        col: move.fromCol
      };
    } else {
      this.enPassantTarget = undefined;
    }

    // 更新半回合计数与完整回合数
    if (move.piece.kind === 'p' || move.captured) {
      this.halfMoveClock = 0;
    } else {
      this.halfMoveClock++;
    }
    if (movingColor === 'b') {
      this.fullMoveNumber++;
    }

    this.turn = oppositeColor(movingColor);

    const newKey = this.computePositionKey();
    const prevCount = this.positionCounts.get(newKey) ?? 0;
    this.positionCounts.set(newKey, prevCount + 1);

    // 补充将军 / 将杀记谱后缀（即使同时触发 50 步或三次重复判和，将军记号 '+' 仍应保留）
    const status = this.getGameStatus();
    let suffix = '';
    if (status === 'checkmate') {
      suffix = '#';
    } else if (status === 'check' || this.isInCheck(this.turn)) {
      suffix = '+';
    }

    const record: MoveRecord = {
      moveNumber: moveNum,
      color: movingColor,
      san: `${sanPrefix}${suffix}`,
      uci: this.moveToUci(move),
      move: move
    };
    this.history.push(record);
    return record;
  }

  public undoMove(): boolean {
    const snap = this.undoStack.pop();
    if (!snap) {
      return false;
    }

    const currentKey = this.computePositionKey();
    const currentCount = this.positionCounts.get(currentKey) ?? 1;
    if (currentCount <= 1) {
      this.positionCounts.delete(currentKey);
    } else {
      this.positionCounts.set(currentKey, currentCount - 1);
    }

    const move = snap.move;
    this.turn = move.piece.color;
    this.castling = snap.prevCastling;
    this.enPassantTarget = snap.prevEnPassant;
    this.halfMoveClock = snap.prevHalfMoveClock;
    this.fullMoveNumber = snap.prevFullMoveNumber;

    this.board[move.fromRow][move.fromCol] = { color: move.piece.color, kind: move.piece.kind };
    if (move.isEnPassant) {
      this.board[move.toRow][move.toCol] = undefined;
      this.board[move.fromRow][move.toCol] = move.captured;
    } else {
      this.board[move.toRow][move.toCol] = move.captured;
    }

    if (move.isCastleKingside) {
      this.board[move.fromRow][7] = this.board[move.fromRow][5];
      this.board[move.fromRow][5] = undefined;
    } else if (move.isCastleQueenside) {
      this.board[move.fromRow][0] = this.board[move.fromRow][3];
      this.board[move.fromRow][3] = undefined;
    }

    this.history.pop();
    return true;
  }

  private buildSanPrefix(move: ChessMove, allLegal: ChessMove[]): string {
    if (move.isCastleKingside) {
      return 'O-O';
    }
    if (move.isCastleQueenside) {
      return 'O-O-O';
    }
    const dest = squareToAlgebraic(move.toRow, move.toCol);
    if (move.piece.kind === 'p') {
      const cap = move.captured ? `${FILES[move.fromCol]}x` : '';
      const promo = move.promotion ? `=${move.promotion.toUpperCase()}` : '';
      return `${cap}${dest}${promo}`;
    }

    const pieceLetter = move.piece.kind.toUpperCase();
    // 消除同类棋子到达同格的歧义
    const rivals = allLegal.filter((other: ChessMove) =>
      other.piece.kind === move.piece.kind &&
      other.toRow === move.toRow &&
      other.toCol === move.toCol &&
      (other.fromRow !== move.fromRow || other.fromCol !== move.fromCol)
    );
    let disambig = '';
    if (rivals.length > 0) {
      const sameFile = rivals.some((r: ChessMove) => r.fromCol === move.fromCol);
      const sameRank = rivals.some((r: ChessMove) => r.fromRow === move.fromRow);
      if (!sameFile) {
        disambig = FILES[move.fromCol];
      } else if (!sameRank) {
        disambig = RANKS[move.fromRow];
      } else {
        disambig = squareToAlgebraic(move.fromRow, move.fromCol);
      }
    }

    const captureMark = move.captured ? 'x' : '';
    return `${pieceLetter}${disambig}${captureMark}${dest}`;
  }

  public getGameStatus(): GameStatus {
    const legalMoves = this.getAllLegalMoves();
    const inCheck = this.isInCheck(this.turn);

    if (legalMoves.length === 0) {
      return inCheck ? 'checkmate' : 'stalemate';
    }
    if (this.halfMoveClock >= 100) {
      return 'draw_fifty';
    }
    const key = this.computePositionKey();
    if ((this.positionCounts.get(key) ?? 0) >= 3) {
      return 'draw_repetition';
    }
    if (this.hasInsufficientMaterial()) {
      return 'draw_insufficient';
    }
    return inCheck ? 'check' : 'playing';
  }

  public isGameOver(): boolean {
    const status = this.getGameStatus();
    return status !== 'playing' && status !== 'check';
  }

  private hasInsufficientMaterial(): boolean {
    const minorPieces: MinorPieceInfo[] = [];
    for (let r = 0; r < 8; r++) {
      for (let c = 0; c < 8; c++) {
        const p = this.board[r][c];
        if (!p || p.kind === 'k') {
          continue;
        }
        if (p.kind === 'p' || p.kind === 'r' || p.kind === 'q') {
          return false;
        }
        minorPieces.push({ color: p.color, kind: p.kind, sqColor: (r + c) % 2 });
      }
    }
    if (minorPieces.length <= 1) {
      return true;
    }
    if (
      minorPieces.length === 2 &&
      minorPieces[0].kind === 'b' &&
      minorPieces[1].kind === 'b' &&
      minorPieces[0].color !== minorPieces[1].color &&
      minorPieces[0].sqColor === minorPieces[1].sqColor
    ) {
      return true;
    }
    return false;
  }

  public getMaterialSummary(): MaterialSummary {
    const whiteCaptured: PieceKind[] = [];
    const blackCaptured: PieceKind[] = [];

    for (const rec of this.history) {
      if (rec.move.captured) {
        if (rec.color === 'w') {
          whiteCaptured.push(rec.move.captured.kind);
        } else {
          blackCaptured.push(rec.move.captured.kind);
        }
      }
    }

    const order: PieceKind[] = ['q', 'r', 'b', 'n', 'p'];
    whiteCaptured.sort((a: PieceKind, b: PieceKind) => order.indexOf(a) - order.indexOf(b));
    blackCaptured.sort((a: PieceKind, b: PieceKind) => order.indexOf(a) - order.indexOf(b));

    let whiteScore = 0;
    let blackScore = 0;
    for (let r = 0; r < 8; r++) {
      for (let c = 0; c < 8; c++) {
        const p = this.board[r][c];
        if (!p) {
          continue;
        }
        if (p.color === 'w') {
          whiteScore += pieceMaterialValue(p.kind);
        } else {
          blackScore += pieceMaterialValue(p.kind);
        }
      }
    }

    return {
      whiteCaptured: whiteCaptured,
      blackCaptured: blackCaptured,
      whiteAdvantage: whiteScore - blackScore
    };
  }
}
