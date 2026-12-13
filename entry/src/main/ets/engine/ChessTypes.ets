/**
 * 国际象棋核心领域模型定义（严格 ArkTS 类型）
 */

export type PieceColor = 'w' | 'b';
export type PieceKind = 'p' | 'n' | 'b' | 'r' | 'q' | 'k';
export type GameMode = 'ai' | 'local' | 'puzzle' | 'lan' | 'online';
export type TabletopOrientation = 'face_to_face' | 'classic';

export interface TimeControlPreset {
  id: string;
  label: string;
  initialSeconds: number;   // 0 表示不限时
  incrementSeconds: number; // 每步加秒（Fischer）
}

export const TIME_CONTROL_PRESETS: TimeControlPreset[] = [
  { id: 'unlimited', label: '不限时', initialSeconds: 0, incrementSeconds: 0 },
  { id: 'blitz32', label: '3+2', initialSeconds: 180, incrementSeconds: 2 },
  { id: 'blitz50', label: '5+0', initialSeconds: 300, incrementSeconds: 0 },
  { id: 'rapid10', label: '10+0', initialSeconds: 600, incrementSeconds: 0 }
];

export type GameStatus =
  | 'playing'
  | 'check'
  | 'checkmate'
  | 'stalemate'
  | 'draw_fifty'
  | 'draw_insufficient'
  | 'draw_repetition';

export interface Piece {
  color: PieceColor;
  kind: PieceKind;
}

export interface SquareCoord {
  row: number; // 0 = rank 8 (顶部), 7 = rank 1 (底部)
  col: number; // 0 = file a (左侧), 7 = file h (右侧)
}

export interface ChessMove {
  fromRow: number;
  fromCol: number;
  toRow: number;
  toCol: number;
  piece: Piece;
  captured?: Piece;
  promotion?: PieceKind;
  isEnPassant: boolean;
  isCastleKingside: boolean;
  isCastleQueenside: boolean;
}

export interface MoveRecord {
  moveNumber: number;
  color: PieceColor;
  san: string;
  uci: string;
  move: ChessMove;
}

export interface CastlingRights {
  whiteKingside: boolean;
  whiteQueenside: boolean;
  blackKingside: boolean;
  blackQueenside: boolean;
}

export interface MaterialSummary {
  whiteCaptured: PieceKind[]; // 白方吃掉的黑棋
  blackCaptured: PieceKind[]; // 黑方吃掉的白棋
  whiteAdvantage: number;     // 正数表示白方子力领先，负数表示黑方领先
}

export interface AiDifficultyPreset {
  id: string;
  code: string;
  label: string;
  eloTag: string;
  skillLevel: number;
  searchDepth: number;
  moveTimeMs: number;
}

export const AI_DIFFICULTY_PRESETS: AiDifficultyPreset[] = [
  {
    id: 'novice',
    code: '01',
    label: '入门',
    eloTag: 'ELO ~900',
    skillLevel: 1,
    searchDepth: 4,
    moveTimeMs: 220
  },
  {
    id: 'casual',
    code: '02',
    label: '进阶',
    eloTag: 'ELO ~1350',
    skillLevel: 5,
    searchDepth: 7,
    moveTimeMs: 360
  },
  {
    id: 'club',
    code: '03',
    label: '俱乐部',
    eloTag: 'ELO ~1850',
    skillLevel: 10,
    searchDepth: 10,
    moveTimeMs: 550
  },
  {
    id: 'master',
    code: '04',
    label: '大师',
    eloTag: 'ELO ~2400',
    skillLevel: 15,
    searchDepth: 13,
    moveTimeMs: 800
  },
  {
    id: 'grandmaster',
    code: '05',
    label: '宗师',
    eloTag: 'ELO 3000+',
    skillLevel: 20,
    searchDepth: 16,
    moveTimeMs: 1100
  }
];

export const FILES: string[] = ['a', 'b', 'c', 'd', 'e', 'f', 'g', 'h'];
export const RANKS: string[] = ['8', '7', '6', '5', '4', '3', '2', '1'];

export function oppositeColor(color: PieceColor): PieceColor {
  return color === 'w' ? 'b' : 'w';
}

export function squareToAlgebraic(row: number, col: number): string {
  if (row < 0 || row > 7 || col < 0 || col > 7) {
    return '';
  }
  return `${FILES[col]}${RANKS[row]}`;
}

export function algebraicToSquare(sq: string): SquareCoord | undefined {
  if (sq.length !== 2) {
    return undefined;
  }
  const col = FILES.indexOf(sq.charAt(0));
  const row = RANKS.indexOf(sq.charAt(1));
  if (col < 0 || row < 0) {
    return undefined;
  }
  return { row: row, col: col };
}

export function pieceMaterialValue(kind: PieceKind): number {
  switch (kind) {
    case 'p':
      return 1;
    case 'n':
    case 'b':
      return 3;
    case 'r':
      return 5;
    case 'q':
      return 9;
    default:
      return 0;
  }
}
