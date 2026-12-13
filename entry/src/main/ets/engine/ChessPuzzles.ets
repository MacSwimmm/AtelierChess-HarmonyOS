/**
 * 精选国际象棋战术残局 / 杀棋题库（60 道经 FIDE 规则严格校验的经典与 Lichess 风格战术题）
 * 保留原始 p01~p12 ID 以完全兼容已有通关进度，扩充涵盖 5 大战术分类：
 * - 杀棋（mate）：底线杀、闷杀、阿拉伯杀、肩章杀、达米亚诺杀、阶梯杀、七线双车杀、象马角杀、双象杀、愚人杀、多步杀
 * - 捉双与闪击（fork）：皇家马捉双、家族捉双、后捉双、车捉双、兵捉双、闪将抽后
 * - 牵制与串击（pin）：底线串击、斜线串击、绝对牵制、利用牵制白吃子
 * - 弃子与引离（sacrifice）：莫菲歌剧院弃后、安娜斯塔西娅杀、菲利多尔闷杀、博登双象杀、诱离护卫、弃车吸引捉双
 * - 残局精粹（endgame）：冲兵登基、低升变马捉双、经典三兵突破、升变弃后连杀
 * solutionUci 按 [玩家走法, 对手应着, 玩家续着, ...] 交替排列。
 */
import { PieceColor } from './ChessTypes';

export type PuzzleCategory = 'all' | 'mate' | 'fork' | 'pin' | 'sacrifice' | 'endgame';

export interface PuzzleCategoryTab {
  id: PuzzleCategory;
  label: string;
}

export const PUZZLE_CATEGORY_TABS: PuzzleCategoryTab[] = [
  { id: 'all', label: '全部' },
  { id: 'mate', label: '杀棋' },
  { id: 'fork', label: '捉双' },
  { id: 'pin', label: '牵制' },
  { id: 'sacrifice', label: '弃子' },
  { id: 'endgame', label: '残局' }
];

export interface ChessPuzzle {
  id: string;
  indexLabel: string;
  title: string;
  themeTag: string;
  category: PuzzleCategory;
  difficulty: number; // 1 = 入门, 2 = 进阶, 3 = 大师
  rating: number;
  playerColor: PieceColor;
  fen: string;
  solutionUci: string[];
  hintText: string;
  isLichessOnline?: boolean;
  lichessId?: string;
}

export const CHESS_PUZZLES: ChessPuzzle[] = [
  // ===================== 01–12：原始经典 12 题（ID 保持不变） =====================
  {
    id: 'p01_back_rank',
    indexLabel: '01',
    title: '底线铁骑',
    themeTag: '一步杀 · 底线弱点',
    category: 'mate',
    difficulty: 1,
    rating: 850,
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
    category: 'mate',
    difficulty: 1,
    rating: 900,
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
    category: 'mate',
    difficulty: 1,
    rating: 1000,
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
    category: 'mate',
    difficulty: 1,
    rating: 1050,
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
    category: 'endgame',
    difficulty: 1,
    rating: 950,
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
    category: 'mate',
    difficulty: 1,
    rating: 1000,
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
    category: 'sacrifice',
    difficulty: 2,
    rating: 1550,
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
    category: 'sacrifice',
    difficulty: 2,
    rating: 1620,
    playerColor: 'w',
    fen: 'r4r1k/4N1pp/8/5Q2/8/4R3/5PPP/6K1 w - - 0 1',
    solutionUci: ['f5h7', 'h8h7', 'e3h3'],
    hintText: '先弃后 Qxh7+ 诱王出角，再用白车平移 h3 完成经典封杀！'
  },
  {
    id: 'p09_deflect_mate',
    indexLabel: '09',
    title: '弃后破底线',
    themeTag: '两步杀 · 诱离防守',
    category: 'sacrifice',
    difficulty: 2,
    rating: 1450,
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
    category: 'sacrifice',
    difficulty: 2,
    rating: 1480,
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
    category: 'sacrifice',
    difficulty: 3,
    rating: 1850,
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
    category: 'sacrifice',
    difficulty: 3,
    rating: 1920,
    playerColor: 'w',
    fen: '2kr3r/pp1n1ppp/2p5/8/5B2/2Q5/PPP2PPP/2KR1B2 w - - 1 1',
    solutionUci: ['c3c6', 'b7c6', 'f1a6'],
    hintText: '弃后 Qxc6+ 撕碎黑王前方兵盾，随后双象交叉 Ba6# 绝杀！'
  },

  // ===================== 13–24：经典一步杀图谱 =====================
  {
    id: 'p13_epaulette_mate',
    indexLabel: '13',
    title: '肩章绝杀',
    themeTag: '一步杀 · 双车夹王',
    category: 'mate',
    difficulty: 1,
    rating: 920,
    playerColor: 'w',
    fen: '3rkr2/8/8/8/2Q5/8/8/6K1 w - - 0 1',
    solutionUci: ['c4e6'],
    hintText: '黑王两侧被自家双车堵死，白后斜进 e6 一锤定音。'
  },
  {
    id: 'p14_damiano_mate',
    indexLabel: '14',
    title: '达米亚诺杀',
    themeTag: '一步杀 · 兵护王后',
    category: 'mate',
    difficulty: 1,
    rating: 960,
    playerColor: 'w',
    fen: '6k1/5p2/5P1Q/8/8/8/8/6K1 w - - 0 1',
    solutionUci: ['h6g7'],
    hintText: 'f6 白兵如铜墙铁壁守护 g7，白后贴身 Qg7# 绝杀。'
  },
  {
    id: 'p15_hook_mate',
    indexLabel: '15',
    title: '铁钩锁王',
    themeTag: '一步杀 · 车马兵铁钩',
    category: 'mate',
    difficulty: 1,
    rating: 1080,
    playerColor: 'w',
    fen: 'R7/5Npk/4P1p1/8/8/8/8/6K1 w - - 0 1',
    solutionUci: ['a8h8'],
    hintText: '白马 f7 守护底线 h8 格，白车横扫八线 Rh8# 完成铁钩杀。'
  },
  {
    id: 'p16_ladder_mate',
    indexLabel: '16',
    title: '双车阶梯',
    themeTag: '一步杀 · 边线封锁',
    category: 'mate',
    difficulty: 1,
    rating: 800,
    playerColor: 'w',
    fen: '3k4/R7/8/8/8/8/1R6/6K1 w - - 0 1',
    solutionUci: ['b2b8'],
    hintText: '七线白车切断黑王退路，另一车直抵八线 b8 阶梯绝杀。'
  },
  {
    id: 'p17_lolli_mate',
    indexLabel: '17',
    title: '洛利三角杀',
    themeTag: '一步杀 · 兵后三角网',
    category: 'mate',
    difficulty: 1,
    rating: 1020,
    playerColor: 'w',
    fen: '5rk1/5p1p/5PpQ/8/8/8/6PP/6K1 w - - 0 1',
    solutionUci: ['h6g7'],
    hintText: '白兵深入 f6 钉死黑王逃生孔，白后跃入 g7 完成洛利绝杀。'
  },
  {
    id: 'p18_black_back_rank',
    indexLabel: '18',
    title: '黑车突袭一线',
    themeTag: '执黑一步杀 · 底线弱点',
    category: 'mate',
    difficulty: 1,
    rating: 880,
    playerColor: 'b',
    fen: '6k1/5ppp/8/8/8/2r5/5PPP/6K1 b - - 0 1',
    solutionUci: ['c3c1'],
    hintText: '白王被自家三兵封锁在一线，黑车直扑 c1 绝杀。'
  },
  {
    id: 'p19_blind_swine',
    indexLabel: '19',
    title: '七线双车合围',
    themeTag: '一步杀 · 双车七线',
    category: 'mate',
    difficulty: 1,
    rating: 980,
    playerColor: 'w',
    fen: '6rk/5RR1/8/8/8/8/8/1K6 w - - 0 1',
    solutionUci: ['g7h7'],
    hintText: '白方双车占据七线，右车贴身进击 h7 形成无解杀网。'
  },
  {
    id: 'p20_corner_queen_mate',
    indexLabel: '20',
    title: '王后角隅贴杀',
    themeTag: '一步杀 · 王后配合',
    category: 'mate',
    difficulty: 1,
    rating: 840,
    playerColor: 'w',
    fen: '7k/5K2/8/6Q1/8/8/8/8 w - - 0 1',
    solutionUci: ['g5g7'],
    hintText: '白王 f7 稳固控制 g8 与 g7，白后贴身 Qg7# 轻松收官。'
  },
  {
    id: 'p21_knight_bishop_corner',
    indexLabel: '21',
    title: '象马角隅合击',
    themeTag: '一步杀 · 象马终局杀',
    category: 'mate',
    difficulty: 2,
    rating: 1320,
    playerColor: 'w',
    fen: '7k/5K2/8/6N1/1B6/8/8/8 w - - 0 1',
    solutionUci: ['b4c3'],
    hintText: '白王与白马封死黑王周围全部逃路，白象退回长斜线 c3 完成经典象马杀！'
  },
  {
    id: 'p22_black_bishop_queen',
    indexLabel: '22',
    title: '黑后长斜线绝杀',
    themeTag: '执黑一步杀 · 象后配合',
    category: 'mate',
    difficulty: 1,
    rating: 940,
    playerColor: 'b',
    fen: '6k1/1b3ppp/8/8/8/7q/5PPP/6K1 b - - 0 1',
    solutionUci: ['h3g2'],
    hintText: '黑象 b7 沿长斜线瞄准 g2，黑后直取 g2 完成绝杀。'
  },
  {
    id: 'p23_double_bishop_mate',
    indexLabel: '23',
    title: '双象交叉斜杀',
    themeTag: '一步杀 · 双象锋刃',
    category: 'mate',
    difficulty: 1,
    rating: 1120,
    playerColor: 'w',
    fen: '7k/5Kp1/8/8/3B4/3B4/8/8 w - - 0 1',
    solutionUci: ['d4g7'],
    hintText: '白王 f7 与黑格象 d3 封锁逃路，白格象 d4 斜插 g7 完成双象杀。'
  },
  {
    id: 'p24_fools_mate_finish',
    indexLabel: '24',
    title: '斜线闪电绝杀',
    themeTag: '执黑一步杀 · 愚人杀法',
    category: 'mate',
    difficulty: 1,
    rating: 820,
    playerColor: 'b',
    fen: 'rnbqkbnr/pppp1ppp/8/4p3/6P1/5P2/PPPPP2P/RNBQKBNR b KQkq - 0 2',
    solutionUci: ['d8h4'],
    hintText: '白方 f3、g4 两兵打开致命 e1-h4 斜线，黑后 Qh4# 闪电绝杀！'
  },

  // ===================== 25–36：强制两步杀与三步杀 =====================
  {
    id: 'p25_double_rook_backrank',
    indexLabel: '25',
    title: '双车接力破底线',
    themeTag: '两步杀 · 弃车清障',
    category: 'mate',
    difficulty: 2,
    rating: 1360,
    playerColor: 'w',
    fen: 'r2r2k1/5ppp/8/8/8/8/3R1PPP/3R2K1 w - - 0 1',
    solutionUci: ['d2d8', 'a8d8', 'd1d8'],
    hintText: '白方双车叠在 d 线，先用前车换掉黑车引离防守，后车顺势底线绝杀。'
  },
  {
    id: 'p26_black_double_rook_m2',
    indexLabel: '26',
    title: '黑方双车破底线',
    themeTag: '执黑两步杀 · 底线突击',
    category: 'mate',
    difficulty: 2,
    rating: 1380,
    playerColor: 'b',
    fen: '6k1/5ppp/8/8/8/3r4/3r1PPP/R2R2K1 b - - 0 1',
    solutionUci: ['d2d1', 'a1d1', 'd3d1'],
    hintText: '黑方双车在 d 线叠炮，先弃前车吃掉白车，后车立即跟进底线绝杀！'
  },
  {
    id: 'p27_morphy_corner_m3',
    indexLabel: '27',
    title: '莫菲弃象三步杀',
    themeTag: '三步杀 · 弃象撕开角隅',
    category: 'mate',
    difficulty: 3,
    rating: 1820,
    playerColor: 'w',
    fen: '6rk/6pp/2b5/8/8/2B5/1Q3PPP/3R2K1 w - - 0 1',
    solutionUci: ['c3g7', 'g8g7', 'd1d8', 'c6e8', 'd8e8'],
    hintText: '白后 b2 遥护 g7！先弃象 Bxg7+ 迫使黑车吃象被绝对牵制，再由白车 Rd8+ 追杀底线！'
  },
  {
    id: 'p28_rook_battery_e8',
    indexLabel: '28',
    title: '纵线叠车强杀',
    themeTag: '两步杀 · e 线叠车',
    category: 'mate',
    difficulty: 2,
    rating: 1340,
    playerColor: 'w',
    fen: '2r3k1/5ppp/8/8/8/8/4RPPP/4R1K1 w - - 0 1',
    solutionUci: ['e2e8', 'c8e8', 'e1e8'],
    hintText: '沿 e 线直插底线强行兑车，第二辆白车立即接管八线绝杀。'
  },
  {
    id: 'p29_black_queen_rook_m2',
    indexLabel: '29',
    title: '黑方弃后底线杀',
    themeTag: '执黑两步杀 · 弃后破防',
    category: 'mate',
    difficulty: 2,
    rating: 1440,
    playerColor: 'b',
    fen: '4r1k1/5ppp/8/8/8/8/N3qPPP/2R3K1 b - - 0 1',
    solutionUci: ['e2e1', 'c1e1', 'e8e1'],
    hintText: '黑后强行突入 e1 吸引白车吃后，e 线后方黑车紧随其后完成底线绝杀！'
  },
  {
    id: 'p30_black_smothered_m2',
    indexLabel: '30',
    title: '暗夜菲利多尔闷杀',
    themeTag: '执黑两步杀 · 弃后闷杀',
    category: 'sacrifice',
    difficulty: 3,
    rating: 1880,
    playerColor: 'b',
    fen: '6k1/5ppp/1q6/8/8/7n/6PP/R4R1K b - - 0 1',
    solutionUci: ['b6g1', 'f1g1', 'h3f2'],
    hintText: '黑后 Qg1+ 迫使白车自堵白王退路，随后黑马 Nf2# 经典闷杀！'
  },
  {
    id: 'p31_black_anastasia_m2',
    indexLabel: '31',
    title: '暗夜安娜斯塔西娅杀',
    themeTag: '执黑两步杀 · 弃后开线',
    category: 'sacrifice',
    difficulty: 3,
    rating: 1760,
    playerColor: 'b',
    fen: '6k1/5ppp/8/8/5qp1/4r3/4n1NP/R4R1K b - - 0 1',
    solutionUci: ['f4h2', 'h1h2', 'e3h3'],
    hintText: '先弃后 Qxh2+ 把白王拽出角落，黑车平移 h3 在 g4 兵保护下完成绝杀！'
  },
  {
    id: 'p32_overload_f7_m3',
    indexLabel: '32',
    title: '底线引离三步杀',
    themeTag: '三步杀 · 弃车破 f7',
    category: 'mate',
    difficulty: 3,
    rating: 1790,
    playerColor: 'w',
    fen: '3r2k1/5ppp/8/6N1/8/1Q6/4RPPP/6K1 w - - 0 1',
    solutionUci: ['e2e8', 'd8e8', 'b3f7', 'g8h8', 'f7e8'],
    hintText: '先弃车 Re8+ 把黑车引到 e8，再由白后在 g5 骑士掩护下 Qxf7+ 追击并吃掉黑车绝杀！'
  },
  {
    id: 'p33_cfile_queen_sac_m2',
    indexLabel: '33',
    title: 'c 线弃后破城',
    themeTag: '两步杀 · 车后叠炮',
    category: 'mate',
    difficulty: 2,
    rating: 1410,
    playerColor: 'w',
    fen: '1r4k1/5ppp/8/8/8/2Q5/5PPP/2R3K1 w - - 0 1',
    solutionUci: ['c3c8', 'b8c8', 'c1c8'],
    hintText: '沿 c 线果断弃后 Qc8+，迫使黑车吃后，白车立即回收绝杀。'
  },
  {
    id: 'p34_promo_sac_m2',
    indexLabel: '34',
    title: '升变弃后两步杀',
    themeTag: '两步杀 · 冲兵升变弃后',
    category: 'endgame',
    difficulty: 2,
    rating: 1560,
    playerColor: 'w',
    fen: 'r2r2k1/4Pppp/8/8/8/8/5PPP/3R2K1 w - - 0 1',
    solutionUci: ['e7d8q', 'a8d8', 'd1d8'],
    hintText: 'e7 兵斜吃 d8 黑车并升变为后将军，引离 a8 黑车后白车 Rd8# 终结！'
  },
  {
    id: 'p35_black_bodens_m2',
    indexLabel: '35',
    title: '暗夜博登双象杀',
    themeTag: '执黑两步杀 · 弃后双象',
    category: 'sacrifice',
    difficulty: 3,
    rating: 1940,
    playerColor: 'b',
    fen: '2kr1b2/ppp2ppp/2q5/5b2/8/2P5/PP1N1PPP/2KR3R b - - 0 1',
    solutionUci: ['c6c3', 'b2c3', 'f8a3'],
    hintText: '黑后弃子 Qxc3+ 轰开白王前方兵盾，黑方双象交叉 Ba3# 绝杀！'
  },
  {
    id: 'p36_double_rook_e8_sac',
    indexLabel: '36',
    title: '双车穿透双防',
    themeTag: '两步杀 · 强冲 e8',
    category: 'mate',
    difficulty: 2,
    rating: 1490,
    playerColor: 'w',
    fen: '2r1r1k1/5ppp/8/8/8/2Q5/4RPPP/4R1K1 w - - 0 1',
    solutionUci: ['e2e8', 'c8e8', 'e1e8'],
    hintText: '尽管黑方有双车防守，但白方两车与后协同，先用 e2 车强换即可破局！'
  },

  // ===================== 37–44：捉双与闪击战术 =====================
  {
    id: 'p37_royal_knight_fork',
    indexLabel: '37',
    title: '骑士皇家捉双',
    themeTag: '捉双战术 · 马叉王后',
    category: 'fork',
    difficulty: 1,
    rating: 1120,
    playerColor: 'w',
    fen: '4k3/pp3ppp/4q3/1N6/8/8/PPP2PPP/6K1 w - - 0 1',
    solutionUci: ['b5c7', 'e8d7', 'c7e6'],
    hintText: '寻找能同时攻击黑王 e8 与黑后 e6 的骑士落点——c7！'
  },
  {
    id: 'p38_family_fork',
    indexLabel: '38',
    title: '骑士全家福捉双',
    themeTag: '捉双战术 · 王后车三叉',
    category: 'fork',
    difficulty: 1,
    rating: 1160,
    playerColor: 'w',
    fen: 'r3k3/pp3ppp/4q3/1N6/8/8/PPP2PPP/R2Q2K1 w - - 0 1',
    solutionUci: ['b5c7', 'e8e7', 'c7e6'],
    hintText: '白马跃上 c7，一举同时威胁黑王、黑后与黑车，稳稳白吃黑后！'
  },
  {
    id: 'p39_black_knight_fork',
    indexLabel: '39',
    title: '黑马突袭捉双',
    themeTag: '执黑捉双 · 马叉王后',
    category: 'fork',
    difficulty: 1,
    rating: 1150,
    playerColor: 'b',
    fen: '6k1/pp3ppp/8/8/1n6/4Q3/PP3PPP/4K3 b - - 0 1',
    solutionUci: ['b4c2', 'e1d2', 'c2e3'],
    hintText: '黑马跃入 c2 将军同时攻击白后 e3，白方无力双保。'
  },
  {
    id: 'p40_queen_double_attack',
    indexLabel: '40',
    title: '王后斜线抽车',
    themeTag: '捉双战术 · 将军抽无根车',
    category: 'fork',
    difficulty: 1,
    rating: 1180,
    playerColor: 'w',
    fen: '7k/r4p1p/8/8/8/8/5PPP/3Q2K1 w - - 0 1',
    solutionUci: ['d1d4', 'h8g8', 'd4a7'],
    hintText: '白后出击中心 d4 格，一边沿长斜线将军黑王，一边瞄准无根黑车 a7！'
  },
  {
    id: 'p41_discovered_check_queen',
    indexLabel: '41',
    title: '闪将奇袭抽后',
    themeTag: '闪击战术 · 骑士闪将',
    category: 'fork',
    difficulty: 2,
    rating: 1540,
    playerColor: 'w',
    fen: '6k1/2q1p2p/8/6N1/8/8/5PPP/6RK w - - 0 1',
    solutionUci: ['g5e6', 'g8h8', 'e6c7'],
    hintText: '白马移开 g 线制造白车闪将，顺势落在 e6 格直接捉死黑后 c7！'
  },
  {
    id: 'p42_rook_fork_knight',
    indexLabel: '42',
    title: '横线战车捉双',
    themeTag: '捉双战术 · 车叉王马',
    category: 'fork',
    difficulty: 1,
    rating: 1090,
    playerColor: 'w',
    fen: '8/1n3kpp/8/8/8/8/5PPP/2R3K1 w - - 0 1',
    solutionUci: ['c1c7', 'f7f6', 'c7b7'],
    hintText: '白车突入七线 c7，同时将军黑王并攻击无根黑马 b7！'
  },
  {
    id: 'p43_pawn_fork_minor',
    indexLabel: '43',
    title: '小兵中路捉双',
    themeTag: '捉双战术 · 兵叉双轻子',
    category: 'fork',
    difficulty: 1,
    rating: 1040,
    playerColor: 'w',
    fen: '6k1/5ppp/8/2b1n3/8/2PP4/5PPP/6K1 w - - 0 1',
    solutionUci: ['d3d4', 'c5d6', 'd4e5'],
    hintText: '在 c3 兵掩护下，推进 d4 同时攻击黑象 c5 与黑马 e5，必得一轻子！'
  },
  {
    id: 'p44_black_queen_fork',
    indexLabel: '44',
    title: '黑后斜线抽车',
    themeTag: '执黑捉双 · 将军抽车',
    category: 'fork',
    difficulty: 1,
    rating: 1200,
    playerColor: 'b',
    fen: '3q2k1/5ppp/8/8/8/8/R4P1P/7K b - - 0 1',
    solutionUci: ['d8d5', 'h1g1', 'd5a2'],
    hintText: '黑后直下中心 d5，同时将军白王并瞄准无根白车 a2！'
  },

  // ===================== 45–50：牵制与串击战术 =====================
  {
    id: 'p45_rook_skewer_queen',
    indexLabel: '45',
    title: '底线战车串击',
    themeTag: '串击战术 · 穿王抽后',
    category: 'pin',
    difficulty: 1,
    rating: 1140,
    playerColor: 'w',
    fen: '4k2q/5ppp/8/8/8/8/5PPP/1R4K1 w - - 0 1',
    solutionUci: ['b1b8', 'e8e7', 'b8h8'],
    hintText: '黑王与黑后同在八线，白车上底线 Rb8+ 穿刺黑王，随后白吃黑后！'
  },
  {
    id: 'p46_bishop_skewer_rook',
    indexLabel: '46',
    title: '长斜线象串击',
    themeTag: '串击战术 · 象穿王车',
    category: 'pin',
    difficulty: 1,
    rating: 1170,
    playerColor: 'w',
    fen: 'r7/8/2k5/8/8/8/4BPPP/6K1 w - - 0 1',
    solutionUci: ['e2f3', 'c6d6', 'f3a8'],
    hintText: '黑王 c6 与黑车 a8 同在长斜线，白象 Bf3+ 一箭双雕！'
  },
  {
    id: 'p47_absolute_pin_queen',
    indexLabel: '47',
    title: '纵线绝对牵制',
    themeTag: '牵制战术 · 钉死黑后',
    category: 'pin',
    difficulty: 2,
    rating: 1300,
    playerColor: 'w',
    fen: '4k3/5ppp/4q3/8/8/2B5/5PPP/1R4K1 w - - 0 1',
    solutionUci: ['b1e1', 'e6e1', 'c3e1'],
    hintText: '白车在白象 c3 保护下移至 e1，将黑后死死钉在黑王身前，稳赚后换车！'
  },
  {
    id: 'p48_black_bishop_skewer',
    indexLabel: '48',
    title: '暗夜长斜线串击',
    themeTag: '执黑串击 · 象穿王车',
    category: 'pin',
    difficulty: 1,
    rating: 1190,
    playerColor: 'b',
    fen: '6k1/4bppp/8/8/8/2K5/8/R7 b - - 0 1',
    solutionUci: ['e7f6', 'c3d3', 'f6a1'],
    hintText: '黑象跳至 f6 将军白王，白王避让后黑象直取角落白车 a1！'
  },
  {
    id: 'p49_diagonal_pin_rook',
    indexLabel: '49',
    title: '斜线钉死黑车',
    themeTag: '牵制战术 · 象钉黑车',
    category: 'pin',
    difficulty: 1,
    rating: 1220,
    playerColor: 'w',
    fen: '6k1/5rpp/8/8/8/8/5PPP/1B4K1 w - - 0 1',
    solutionUci: ['b1a2', 'g8f8', 'a2f7'],
    hintText: '白象退至角落 a2 沿斜线绝对牵制黑车 f7，黑车寸步难移！'
  },
  {
    id: 'p50_exploit_pinned_pawn',
    indexLabel: '50',
    title: '借牵制白吃黑马',
    themeTag: '牵制战术 · 瘫痪护卫兵',
    category: 'pin',
    difficulty: 2,
    rating: 1380,
    playerColor: 'w',
    fen: '6k1/5pp1/6np/8/6Q1/1B6/5PPP/6K1 w - - 0 1',
    solutionUci: ['g4g6'],
    hintText: '注意白象 b3 已把 f7 兵绝对牵制在黑王前！别动象，直接用白后白吃 g6 黑马！'
  },

  // ===================== 51–55：高级弃子、诱离与吸引战术 =====================
  {
    id: 'p51_deflection_win_queen',
    indexLabel: '51',
    title: '底线诱离夺后',
    themeTag: '诱离战术 · 过载黑车',
    category: 'sacrifice',
    difficulty: 2,
    rating: 1580,
    playerColor: 'w',
    fen: '3r2k1/5ppp/8/8/3q4/2Q4P/5PP1/4R1K1 w - - 0 1',
    solutionUci: ['e1e8', 'd8e8', 'c3d4'],
    hintText: '黑车 d8 既要守底线又要保黑后！先用白车 Re8+ 诱离黑车，再白吃黑后！'
  },
  {
    id: 'p52_black_deflection_queen',
    indexLabel: '52',
    title: '暗夜诱离夺白后',
    themeTag: '执黑诱离 · 过载白车',
    category: 'sacrifice',
    difficulty: 2,
    rating: 1600,
    playerColor: 'b',
    fen: '4r1k1/5pp1/2q4p/3Q4/8/8/5PPP/3R2K1 b - - 0 1',
    solutionUci: ['e8e1', 'd1e1', 'c6d5'],
    hintText: '白车 d1 负担过重！黑车强插 Re1+ 迫使白车离岗，黑后顺手吃掉白后！'
  },
  {
    id: 'p53_attraction_royal_fork',
    indexLabel: '53',
    title: '弃车吸引皇家捉双',
    themeTag: '弃子战术 · 吸引入网',
    category: 'sacrifice',
    difficulty: 3,
    rating: 1960,
    playerColor: 'w',
    fen: '5k2/pp3ppp/3P4/1N1q4/8/8/PPP2PPP/4R1K1 w - - 0 1',
    solutionUci: ['e1e8', 'f8e8', 'b5c7', 'e8d7', 'c7d5'],
    hintText: '大师战术：先弃车 Re8+ 把黑王吸引至 e8，随后白马 Nc7+ 皇家捉双夺后！'
  },
  {
    id: 'p54_black_attraction_fork',
    indexLabel: '54',
    title: '暗夜弃车吸引捉双',
    themeTag: '执黑弃子 · 吸引入网',
    category: 'sacrifice',
    difficulty: 3,
    rating: 1980,
    playerColor: 'b',
    fen: '4r1k1/ppp2ppp/8/8/1n1Q4/3p4/PP3PPP/5K2 b - - 0 1',
    solutionUci: ['e8e1', 'f1e1', 'b4c2', 'e1d2', 'c2d4'],
    hintText: '弃车 Re1+ 强行把白王诱至 e1 格，接着黑马 Nc2+ 皇家捉双吃掉白后！'
  },
  {
    id: 'p55_double_sacrifice_backrank',
    indexLabel: '55',
    title: '双车一后连环强攻',
    themeTag: '弃子战术 · 三连击绝杀',
    category: 'sacrifice',
    difficulty: 3,
    rating: 1860,
    playerColor: 'w',
    fen: 'r5k1/2q2ppp/8/8/8/3Q4/3R1PPP/3R2K1 w - - 0 1',
    solutionUci: ['d3d8', 'a8d8', 'd2d8', 'c7d8', 'd1d8'],
    hintText: '面对黑方双子守底线，白方后车三连击沿 d 线倾泻火力：先弃后 Qd8+！'
  },

  // ===================== 56–60：残局精粹战术 =====================
  {
    id: 'p56_underpromotion_knight_fork',
    indexLabel: '56',
    title: '低升变马皇家捉双',
    themeTag: '残局精粹 · 低升变奇谋',
    category: 'endgame',
    difficulty: 3,
    rating: 2050,
    playerColor: 'w',
    fen: '8/4P1k1/3q4/8/8/8/8/6K1 w - - 0 1',
    solutionUci: ['e7e8n', 'g7f7', 'e8d6'],
    hintText: '别急着变后！将 e7 兵低升变为「马」e8=N+，直接皇家捉双吃掉黑后！'
  },
  {
    id: 'p57_black_promotion_mate',
    indexLabel: '57',
    title: '黑兵冲线登基绝杀',
    themeTag: '执黑残局 · 升变一步杀',
    category: 'endgame',
    difficulty: 1,
    rating: 940,
    playerColor: 'b',
    fen: '6k1/5ppp/8/8/8/8/4pPPP/6K1 b - - 0 1',
    solutionUci: ['e2e1q'],
    hintText: '黑方通路兵直冲一线升变为后，立即完成底线绝杀。'
  },
  {
    id: 'p58_three_pawn_breakthrough',
    indexLabel: '58',
    title: '经典三兵突破术',
    themeTag: '残局精粹 · 弃双兵造通路',
    category: 'endgame',
    difficulty: 3,
    rating: 2020,
    playerColor: 'w',
    fen: '8/ppp5/8/PPP5/8/8/8/4K2k w - - 0 1',
    solutionUci: ['b5b6', 'a7b6', 'c5c6', 'b7c6', 'a5a6'],
    hintText: '残局教科书名题：先推中兵 b6!! 无论黑方吃哪边，再弃另一翼冲出无敌通路兵！'
  },
  {
    id: 'p59_promo_rook_combo_m2',
    indexLabel: '59',
    title: '斜吃升变连环绝杀',
    themeTag: '残局精粹 · 升变弃后杀',
    category: 'endgame',
    difficulty: 2,
    rating: 1640,
    playerColor: 'w',
    fen: 'r3r1k1/3P1ppp/8/8/8/8/5PPP/4R1K1 w - - 0 1',
    solutionUci: ['d7e8q', 'a8e8', 'e1e8'],
    hintText: 'd7 兵斜吃 e8 黑车升后将军，黑车被迫吃后，白车顺势底线收官！'
  },
  {
    id: 'p60_corner_promo_mate_m2',
    indexLabel: '60',
    title: '角隅升变弃后绝杀',
    themeTag: '残局精粹 · 兵车协同两步杀',
    category: 'endgame',
    difficulty: 2,
    rating: 1680,
    playerColor: 'w',
    fen: 'r4r1k/4P1pp/8/8/8/8/6PP/5RK1 w - - 0 1',
    solutionUci: ['e7f8q', 'a8f8', 'f1f8'],
    hintText: 'e7 兵斜吃 f8 黑车变后将军，引来 a8 黑车后由白车 Rxf8# 一击毙命！'
  }
];
