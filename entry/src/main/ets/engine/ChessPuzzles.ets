/**
 * 精选国际象棋战术残局 / 杀棋题库（12 道经 FIDE 规则校验的经典名局）
 * 包含一步杀、两步杀、底线杀、闷杀、阿拉伯杀、安娜斯塔西娅杀、莫菲歌剧院弃后杀、博登双象杀等。
 * solutionUci 按 [玩家走法, 对手唯一应着, 玩家绝杀] 交替排列。
 */
import { PieceColor } from './ChessTypes';

export interface ChessPuzzle {
  id: string;
  indexLabel: string;
  title: string;
  themeTag: string;
  difficulty: number; // 1 = 入门, 2 = 进阶, 3 = 大师
  playerColor: PieceColor;
  fen: string;
  solutionUci: string[];
  hintText: string;
}

export const CHESS_PUZZLES: ChessPuzzle[] = [
  {
    id: 'p01_back_rank',
    indexLabel: '01',
    title: '底线铁骑',
    themeTag: '一步杀 · 底线弱点',
    difficulty: 1,
    playerColor: 'w',
    fen: '6k1/5ppp/8/8/8/8/5PPP/3R2K1 w - - 0 1',
    solutionUci: ['d1d8'],
    hintText: '黑王被己方三兵挡住退路，白车直插底线 d8。'
  },
  {
    id: 'p02_queen_kiss',
    indexLabel: '02',
    title: '王后之吻',
    themeTag: '一步杀 · 象后配合',
    difficulty: 1,
    playerColor: 'w',
    fen: 'r1bqkbnr/pppp1ppp/2n5/4p2Q/2B1P3/8/PPPP1PPP/RNB1K1NR w KQkq - 4 4',
    solutionUci: ['h5f7'],
    hintText: '瞄准黑方最薄弱的 f7 格，白象 c4 已做好掩护。'
  },
  {
    id: 'p03_smothered_one',
    indexLabel: '03',
    title: '角隅闷杀',
    themeTag: '一步杀 · 骑士绝杀',
    difficulty: 1,
    playerColor: 'w',
    fen: '6rk/6pp/7N/8/8/8/5PPP/6K1 w - - 0 1',
    solutionUci: ['h6f7'],
    hintText: '白马跃至 f7，黑王被自家车与兵完全锁死。'
  },
  {
    id: 'p04_arabian_mate',
    indexLabel: '04',
    title: '阿拉伯杀法',
    themeTag: '一步杀 · 车马协同',
    difficulty: 1,
    playerColor: 'w',
    fen: '7k/5R2/5N2/8/8/8/8/6K1 w - - 0 1',
    solutionUci: ['f7h7'],
    hintText: '白马封锁逃生格并保护 h7，白车顺势贴身绝杀。'
  },
  {
    id: 'p05_promotion_mate',
    indexLabel: '05',
    title: '冲兵登基',
    themeTag: '一步杀 · 兵升变',
    difficulty: 1,
    playerColor: 'w',
    fen: '6k1/4Pppp/8/8/8/8/5PPP/6K1 w - - 0 1',
    solutionUci: ['e7e8q'],
    hintText: 'e7 通路兵直冲底线升变为后即可完成底线绝杀。'
  },
  {
    id: 'p06_black_revenge',
    indexLabel: '06',
    title: '暗夜反击',
    themeTag: '执黑一步杀 · 象车配合',
    difficulty: 1,
    playerColor: 'b',
    fen: '6k1/5ppp/8/8/8/3b4/4rPPP/6K1 b - - 0 1',
    solutionUci: ['e2e1'],
    hintText: '黑象 d3 护卫 e1 格，黑车直下底线绝杀白王。'
  },
  {
    id: 'p07_opera_mate',
    indexLabel: '07',
    title: '巴黎歌剧院名局',
    themeTag: '两步杀 · 莫菲弃后',
    difficulty: 2,
    playerColor: 'w',
    fen: '4kb1r/p2n1ppp/4q3/4p1B1/4P3/1Q6/PPP2PPP/2KR4 w k - 1 16',
    solutionUci: ['b3b8', 'd7b8', 'd1d8'],
    hintText: '莫菲名局：弃后 Qb8+ 引离黑马，随后白车 Rd8# 绝杀！'
  },
  {
    id: 'p08_anastasia_mate',
    indexLabel: '08',
    title: '安娜斯塔西娅杀',
    themeTag: '两步杀 · 弃后开线',
    difficulty: 2,
    playerColor: 'w',
    fen: '5r1k/4N1pp/8/5Q2/8/4R3/5PPP/6K1 w - - 0 1',
    solutionUci: ['f5h7', 'h8h7', 'e3h3'],
    hintText: '先弃后 Qxh7+ 诱王出角，再用白车平移 h3 完成经典封杀！'
  },
  {
    id: 'p09_deflect_mate',
    indexLabel: '09',
    title: '弃后破底线',
    themeTag: '两步杀 · 诱离防守',
    difficulty: 2,
    playerColor: 'w',
    fen: '2r3k1/5ppp/8/8/8/4Q3/5PPP/4R1K1 w - - 0 1',
    solutionUci: ['e3e8', 'c8e8', 'e1e8'],
    hintText: '白后强插 e8 迫使黑车吃后，白车趁机回收底线一击毙命。'
  },
  {
    id: 'p10_d8_sacrifice',
    indexLabel: '10',
    title: '双纵线强攻',
    themeTag: '两步杀 · 车后叠炮',
    difficulty: 2,
    playerColor: 'w',
    fen: 'r5k1/5ppp/8/8/8/3Q4/5PPP/3R2K1 w - - 0 1',
    solutionUci: ['d3d8', 'a8d8', 'd1d8'],
    hintText: '沿 d 线直接弃后 Qd8+，黑车回防后白车 Rd8# 锁喉。'
  },
  {
    id: 'p11_smothered_classic',
    indexLabel: '11',
    title: '菲利多尔闷杀',
    themeTag: '两步杀 · 弃后闷杀',
    difficulty: 3,
    playerColor: 'w',
    fen: 'r4r1k/6pp/7N/8/8/1Q6/5PPP/6K1 w - - 0 1',
    solutionUci: ['b3g8', 'f8g8', 'h6f7'],
    hintText: '用白后 Qg8+ 强迫黑车封死自家王的退路，再以白马 Nf7# 闷杀！'
  },
  {
    id: 'p12_bodens_mate',
    indexLabel: '12',
    title: '博登双象杀',
    themeTag: '两步杀 · 弃后双象',
    difficulty: 3,
    playerColor: 'w',
    fen: '2kr3r/pp1n1ppp/2p5/8/5B2/2Q5/PPP2PPP/2KR1B2 w - - 0 1',
    solutionUci: ['c3c6', 'b7c6', 'f1a6'],
    hintText: '弃后 Qxc6+ 撕碎黑王前方兵盾，随后双象交叉 Ba6# 绝杀！'
  }
];
