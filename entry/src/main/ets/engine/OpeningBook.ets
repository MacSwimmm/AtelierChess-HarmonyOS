/**
 * 国际象棋开局百科识别库（ECO 编号 + 中英文开局名称）
 * 按最长匹配 UCI 序列实时识别当前对弈开局。
 */
import { MoveRecord } from './ChessTypes';

export interface OpeningInfo {
  eco: string;
  zhName: string;
  enName: string;
  moves: string; // 空格分隔的 UCI 序列
}

const OPENING_BOOK: OpeningInfo[] = [
  // 一手开局基线
  { eco: 'B00', zhName: '王兵开局', enName: 'King Pawn', moves: 'e2e4' },
  { eco: 'A40', zhName: '后兵开局', enName: 'Queen Pawn', moves: 'd2d4' },
  { eco: 'A10', zhName: '英国式开局', enName: 'English Opening', moves: 'c2c4' },
  { eco: 'A04', zhName: '列蒂开局', enName: 'Reti Opening', moves: 'g1f3' },

  // 王兵核心体系
  { eco: 'C20', zhName: '开放性开局', enName: 'Open Game', moves: 'e2e4 e7e5' },
  { eco: 'B20', zhName: '西西里防御', enName: 'Sicilian Defense', moves: 'e2e4 c7c5' },
  { eco: 'C00', zhName: '法兰西防御', enName: 'French Defense', moves: 'e2e4 e7e6' },
  { eco: 'B10', zhName: '卡罗-卡恩防御', enName: 'Caro-Kann Defense', moves: 'e2e4 c7c6' },
  { eco: 'B01', zhName: '斯堪的纳维亚防御', enName: 'Scandinavian Defense', moves: 'e2e4 d7d5' },
  { eco: 'B07', zhName: '皮尔茨防御', enName: 'Pirc Defense', moves: 'e2e4 d7d6' },
  { eco: 'B02', zhName: '阿廖欣防御', enName: 'Alekhine Defense', moves: 'e2e4 g8f6' },

  // 王兵经典变例
  { eco: 'C30', zhName: '王翼弃兵', enName: 'King Gambit', moves: 'e2e4 e7e5 f2f4' },
  { eco: 'C25', zhName: '维也纳开局', enName: 'Vienna Game', moves: 'e2e4 e7e5 b1c3' },
  { eco: 'C23', zhName: '象开局', enName: 'Bishop Opening', moves: 'e2e4 e7e5 f1c4' },
  { eco: 'C42', zhName: '俄罗斯防御', enName: 'Petrov Defense', moves: 'e2e4 e7e5 g1f3 g8f6' },
  { eco: 'C41', zhName: '菲利多尔防御', enName: 'Philidor Defense', moves: 'e2e4 e7e5 g1f3 d7d6' },
  { eco: 'C44', zhName: '苏格兰开局', enName: 'Scotch Game', moves: 'e2e4 e7e5 g1f3 b8c6 d2d4' },
  { eco: 'C46', zhName: '三马开局', enName: 'Three Knights', moves: 'e2e4 e7e5 g1f3 b8c6 b1c3' },
  { eco: 'C47', zhName: '四马开局', enName: 'Four Knights', moves: 'e2e4 e7e5 g1f3 b8c6 b1c3 g8f6' },
  { eco: 'C50', zhName: '意大利开局', enName: 'Italian Game', moves: 'e2e4 e7e5 g1f3 b8c6 f1c4' },
  { eco: 'C53', zhName: '静谧意大利', enName: 'Giuoco Piano', moves: 'e2e4 e7e5 g1f3 b8c6 f1c4 f8c5' },
  { eco: 'C55', zhName: '双马防御', enName: 'Two Knights Defense', moves: 'e2e4 e7e5 g1f3 b8c6 f1c4 g8f6' },
  { eco: 'C51', zhName: '伊文斯弃兵', enName: 'Evans Gambit', moves: 'e2e4 e7e5 g1f3 b8c6 f1c4 f8c5 b2b4' },
  { eco: 'C60', zhName: '西班牙开局', enName: 'Ruy Lopez', moves: 'e2e4 e7e5 g1f3 b8c6 f1b5' },
  { eco: 'C65', zhName: '西班牙 · 柏林防御', enName: 'Ruy Lopez Berlin', moves: 'e2e4 e7e5 g1f3 b8c6 f1b5 g8f6' },
  { eco: 'C70', zhName: '西班牙 · 莫菲防御', enName: 'Ruy Lopez Morphy', moves: 'e2e4 e7e5 g1f3 b8c6 f1b5 a7a6' },

  // 西西里变例
  { eco: 'B23', zhName: '封闭西西里', enName: 'Closed Sicilian', moves: 'e2e4 c7c5 b1c3' },
  { eco: 'B22', zhName: '阿拉平西西里', enName: 'Alapin Sicilian', moves: 'e2e4 c7c5 c2c3' },
  { eco: 'B50', zhName: '开放西西里', enName: 'Open Sicilian', moves: 'e2e4 c7c5 g1f3 d7d6 d2d4' },
  { eco: 'B90', zhName: '西西里 · 纳道尔夫', enName: 'Sicilian Najdorf', moves: 'e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6 b1c3 a7a6' },
  { eco: 'B70', zhName: '西西里 · 龙式变例', enName: 'Sicilian Dragon', moves: 'e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6 b1c3 g7g6' },

  // 后兵体系
  { eco: 'D00', zhName: '伦敦体系', enName: 'London System', moves: 'd2d4 d7d5 c1f4' },
  { eco: 'D02', zhName: '伦敦体系', enName: 'London System', moves: 'd2d4 g8f6 g1f3 d7d5 c1f4' },
  { eco: 'D06', zhName: '后翼弃兵', enName: 'Queen Gambit', moves: 'd2d4 d7d5 c2c4' },
  { eco: 'D20', zhName: '接受后翼弃兵', enName: 'QGA', moves: 'd2d4 d7d5 c2c4 d5c4' },
  { eco: 'D30', zhName: '拒绝后翼弃兵', enName: 'QGD', moves: 'd2d4 d7d5 c2c4 e7e6' },
  { eco: 'D10', zhName: '斯拉夫防御', enName: 'Slav Defense', moves: 'd2d4 d7d5 c2c4 c7c6' },
  { eco: 'E60', zhName: '古印度防御', enName: 'King Indian Defense', moves: 'd2d4 g8f6 c2c4 g7g6' },
  { eco: 'E20', zhName: '尼姆佐-印度防御', enName: 'Nimzo-Indian', moves: 'd2d4 g8f6 c2c4 e7e6 b1c3 f8b4' },
  { eco: 'E12', zhName: '后翼印度防御', enName: 'Queen Indian', moves: 'd2d4 g8f6 c2c4 e7e6 g1f3 b7b6' },
  { eco: 'D80', zhName: '格林菲尔德防御', enName: 'Grunfeld Defense', moves: 'd2d4 g8f6 c2c4 g7g6 b1c3 d7d5' },
  { eco: 'A80', zhName: '荷兰防御', enName: 'Dutch Defense', moves: 'd2d4 f7f5' }
];

export function detectOpening(history: MoveRecord[]): OpeningInfo | undefined {
  if (history.length === 0) {
    return undefined;
  }
  const uciLine = history.slice(0, 12).map((r: MoveRecord) => r.uci).join(' ');
  let bestMatch: OpeningInfo | undefined = undefined;
  let bestLen = 0;

  for (const item of OPENING_BOOK) {
    if (uciLine === item.moves || uciLine.startsWith(`${item.moves} `)) {
      if (item.moves.length > bestLen) {
        bestLen = item.moves.length;
        bestMatch = item;
      }
    }
  }
  return bestMatch;
}
