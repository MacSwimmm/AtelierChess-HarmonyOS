/**
 * 赛后全盘分析服务（逐手 Stockfish 评估 + Lichess 胜率准确率模型 + 每步质量分级）
 * 分类标准：
 * - brilliant（!! 妙手）：打出唯一引擎最佳且逆转/大优战术一击
 * - best（★ 好棋）：命中引擎首选或胜率损失 <= 2.0%
 * - good（✓ 稳健）：胜率损失 <= 6.5%
 * - inaccuracy（?! 欠妥）：胜率损失 <= 13.5%
 * - mistake（? 失误）：胜率损失 <= 24.0%
 * - blunder（?? 恶手）：胜率损失 > 24.0%
 */
import { ChessEngine } from './ChessEngine';
import { MoveRecord, PieceColor } from './ChessTypes';
import { stockfishService } from './StockfishService';

export type MoveQuality = 'brilliant' | 'best' | 'good' | 'inaccuracy' | 'mistake' | 'blunder';

export interface AnalyzedMoveItem {
  ply: number; // 1-based 半步序号
  moveNumber: number;
  color: PieceColor;
  san: string;
  uci: string;
  bestUci: string;
  bestSan: string;
  evalBeforeWhiteCp: number;
  evalAfterWhiteCp: number;
  whiteRatioAfter: number;
  cpLoss: number;
  winPctLoss: number;
  accuracy: number; // 0..100
  quality: MoveQuality;
  badge: string;
  label: string;
}

export interface SideAnalysisStats {
  accuracy: number; // 0..100
  brilliant: number;
  best: number;
  good: number;
  inaccuracy: number;
  mistake: number;
  blunder: number;
  totalMoves: number;
}

export interface FullGameAnalysisReport {
  moves: AnalyzedMoveItem[];
  whiteStats: SideAnalysisStats;
  blackStats: SideAnalysisStats;
  turningPointPly: number;
  turningPointSwingLabel: string;
  completedAtMs: number;
}

export interface AnalysisProgress {
  completedPlies: number;
  totalPlies: number;
}

/**
 * Lichess 官方公开胜率曲线公式：将己方视角厘兵评分映射为 0 ~ 100 胜率百分比
 */
export function cpToWinPercent(cpForSide: number): number {
  const clamped = Math.max(-1200, Math.min(1200, cpForSide));
  return 50.0 + 50.0 * (2.0 / (1.0 + Math.exp(-0.00368208 * clamped)) - 1.0);
}

/**
 * Lichess 单步准确率公式：根据该步胜率损失计算 0 ~ 100 单步准确率
 */
export function winLossToMoveAccuracy(winPctLoss: number): number {
  const clampedLoss = Math.max(0, winPctLoss);
  const raw = 103.1668 * Math.exp(-0.04354 * clampedLoss) - 3.1669;
  return Math.max(0, Math.min(100, raw));
}

export function qualityBadgeOf(quality: MoveQuality): string {
  switch (quality) {
    case 'brilliant':
      return '!!';
    case 'best':
      return '★';
    case 'good':
      return '✓';
    case 'inaccuracy':
      return '?!';
    case 'mistake':
      return '?';
    default:
      return '??';
  }
}

export function qualityLabelOf(quality: MoveQuality): string {
  switch (quality) {
    case 'brilliant':
      return '妙手';
    case 'best':
      return '好棋';
    case 'good':
      return '稳健';
    case 'inaccuracy':
      return '欠妥';
    case 'mistake':
      return '失误';
    default:
      return '恶手';
  }
}

/**
 * 根据落子前后评分变化与是否命中引擎首选着法，判定单步棋质量（纯函数，可直接单元测试）
 */
export function classifyMoveQuality(
  color: PieceColor,
  playedUci: string,
  bestUci: string,
  evalBeforeWhiteCp: number,
  evalAfterWhiteCp: number,
  isCaptureOrCheck: boolean
): AnalyzedMoveItem {
  const sign = color === 'w' ? 1 : -1;
  const sideBefore = evalBeforeWhiteCp * sign;
  const sideAfter = evalAfterWhiteCp * sign;
  const clampedBefore = Math.max(-1000, Math.min(1000, sideBefore));
  const clampedAfter = Math.max(-1000, Math.min(1000, sideAfter));
  const cpLoss = Math.max(0, clampedBefore - clampedAfter);

  const winBefore = cpToWinPercent(sideBefore);
  const winAfter = cpToWinPercent(sideAfter);
  const winLoss = Math.max(0, winBefore - winAfter);
  const isExactBest = bestUci.length >= 4 && playedUci === bestUci;

  let quality: MoveQuality = 'good';
  if (isExactBest && isCaptureOrCheck && sideAfter >= sideBefore + 80 && sideBefore > -500 && sideBefore < 600) {
    quality = 'brilliant';
  } else if (isExactBest || winLoss <= 2.0) {
    quality = 'best';
  } else if (winLoss <= 6.5) {
    quality = 'good';
  } else if (winLoss <= 13.5) {
    quality = 'inaccuracy';
  } else if (winLoss <= 24.0) {
    quality = 'mistake';
  } else {
    quality = 'blunder';
  }

  const moveAcc = isExactBest ? 100.0 : winLossToMoveAccuracy(winLoss);
  const ratioAfter = 1.0 / (1.0 + Math.exp(-Math.max(-1000, Math.min(1000, evalAfterWhiteCp)) / 320.0));

  return {
    ply: 0,
    moveNumber: 1,
    color: color,
    san: '',
    uci: playedUci,
    bestUci: bestUci,
    bestSan: '',
    evalBeforeWhiteCp: evalBeforeWhiteCp,
    evalAfterWhiteCp: evalAfterWhiteCp,
    whiteRatioAfter: ratioAfter,
    cpLoss: cpLoss,
    winPctLoss: winLoss,
    accuracy: Math.round(moveAcc * 10) / 10,
    quality: quality,
    badge: qualityBadgeOf(quality),
    label: qualityLabelOf(quality)
  };
}

/**
 * 汇总单方全盘准确率与各等级着法计数（纯函数，可直接单元测试）
 */
export function summarizeSideAnalysis(items: AnalyzedMoveItem[], color: PieceColor): SideAnalysisStats {
  let brilliant = 0;
  let best = 0;
  let good = 0;
  let inaccuracy = 0;
  let mistake = 0;
  let blunder = 0;
  let accSum = 0;
  let count = 0;

  for (const item of items) {
    if (item.color !== color) {
      continue;
    }
    count++;
    accSum += item.accuracy;
    if (item.quality === 'brilliant') {
      brilliant++;
    } else if (item.quality === 'best') {
      best++;
    } else if (item.quality === 'good') {
      good++;
    } else if (item.quality === 'inaccuracy') {
      inaccuracy++;
    } else if (item.quality === 'mistake') {
      mistake++;
    } else {
      blunder++;
    }
  }

  const avgAcc = count > 0 ? Math.round((accSum / count) * 10) / 10 : 100.0;
  return {
    accuracy: avgAcc,
    brilliant: brilliant,
    best: best,
    good: good,
    inaccuracy: inaccuracy,
    mistake: mistake,
    blunder: blunder,
    totalMoves: count
  };
}

/**
 * 运行完整赛后逐手 Stockfish 全盘分析（可随时取消）
 */
export async function runFullGameAnalysis(
  initialFen: string,
  history: MoveRecord[],
  isCancelled: () => boolean,
  onProgress: (prog: AnalysisProgress) => void
): Promise<FullGameAnalysisReport | undefined> {
  if (history.length === 0) {
    return undefined;
  }

  const replay = new ChessEngine();
  replay.loadFen(initialFen);

  const fens: string[] = [replay.toFen()];
  for (const rec of history) {
    const legal = replay.findLegalMoveByUci(rec.uci);
    if (!legal) {
      break;
    }
    replay.makeMove(legal);
    fens.push(replay.toFen());
  }

  const totalPositions = fens.length;
  const whiteCps: number[] = [];
  const bestUcis: string[] = [];

  for (let i = 0; i < totalPositions; i++) {
    if (isCancelled()) {
      return undefined;
    }
    onProgress({ completedPlies: i, totalPlies: totalPositions });

    // 终局局面直接由规则引擎判定，无需再调 Stockfish
    if (i === totalPositions - 1) {
      const endStatus = replay.getGameStatus();
      if (endStatus === 'checkmate') {
        const winnerIsWhite = replay.getTurn() === 'b';
        whiteCps.push(winnerIsWhite ? 10000 : -10000);
        bestUcis.push('');
        continue;
      }
      if (
        endStatus === 'stalemate' ||
        endStatus === 'draw_fifty' ||
        endStatus === 'draw_insufficient' ||
        endStatus === 'draw_repetition'
      ) {
        whiteCps.push(0);
        bestUcis.push('');
        continue;
      }
    }

    const res = await stockfishService.evaluatePositionQuick(fens[i], 9, 45);
    if (isCancelled()) {
      return undefined;
    }
    if (res.ok) {
      whiteCps.push(res.evalWhiteCp);
      bestUcis.push(res.bestMoveUci);
    } else {
      whiteCps.push(whiteCps.length > 0 ? whiteCps[whiteCps.length - 1] : 0);
      bestUcis.push('');
    }
  }

  onProgress({ completedPlies: totalPositions, totalPlies: totalPositions });

  // 逐手对比落子前后评估与最佳着法 SAN
  const moves: AnalyzedMoveItem[] = [];
  const sanHelper = new ChessEngine();
  sanHelper.loadFen(initialFen);

  let maxSwing = 0;
  let turningPly = -1;
  let turningSigned = 0;

  for (let i = 0; i < history.length && i + 1 < whiteCps.length; i++) {
    const rec = history[i];
    const beforeCp = whiteCps[i];
    const afterCp = whiteCps[i + 1];
    const bestUci = bestUcis[i] ?? '';

    let bestSan = bestUci;
    if (bestUci.length >= 4) {
      const bestLegal = sanHelper.findLegalMoveByUci(bestUci);
      if (bestLegal) {
        const probe = new ChessEngine();
        probe.loadFen(sanHelper.toFen());
        const probeMove = probe.findLegalMoveByUci(bestUci);
        if (probeMove) {
          bestSan = probe.makeMove(probeMove).san;
        }
      }
    }

    const isTactical = rec.move.captured !== undefined || rec.san.includes('+') || rec.san.includes('#');
    const classified = classifyMoveQuality(rec.color, rec.uci, bestUci, beforeCp, afterCp, isTactical);
    classified.ply = i + 1;
    classified.moveNumber = rec.moveNumber;
    classified.san = rec.san;
    classified.bestSan = bestSan;
    moves.push(classified);

    const swing = Math.abs(Math.max(-1000, Math.min(1000, afterCp)) - Math.max(-1000, Math.min(1000, beforeCp)));
    if (swing > maxSwing) {
      maxSwing = swing;
      turningPly = i + 1;
      turningSigned = Math.max(-1000, Math.min(1000, afterCp)) - Math.max(-1000, Math.min(1000, beforeCp));
    }

    const actualLegal = sanHelper.findLegalMoveByUci(rec.uci);
    if (actualLegal) {
      sanHelper.makeMove(actualLegal);
    }
  }

  const swingSign = turningSigned >= 0 ? '+' : '-';
  const turningLabel = turningPly > 0 && maxSwing >= 100
    ? `${swingSign}${(Math.abs(turningSigned) / 100.0).toFixed(1)}`
    : '';

  return {
    moves: moves,
    whiteStats: summarizeSideAnalysis(moves, 'w'),
    blackStats: summarizeSideAnalysis(moves, 'b'),
    turningPointPly: maxSwing >= 100 ? turningPly : -1,
    turningPointSwingLabel: turningLabel,
    completedAtMs: Date.now()
  };
}
