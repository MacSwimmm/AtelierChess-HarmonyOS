/**
 * Stockfish 11 原生 NAPI 服务封装
 * 负责异步预热与异步调用 C++ Stockfish 引擎，返回最佳着法与实时局面评估值。
 * 所有引擎初始化、新局重置与深度搜索均在后台串行工作队列执行，绝不阻塞 ArkTS 主线程。
 */
import stockfishNapi, { StockfishMoveResult } from 'libstockfish_napi.so';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AiDifficultyPreset } from './ChessTypes';

const LOG_DOMAIN = 0x3201;
const LOG_TAG = 'StockfishService';

export interface EngineAnalysisResult {
  bestMoveUci: string;
  evalLabel: string;
  evalWhiteCp: number; // 白方视角厘兵评分（正值白优，负值黑优，±10000 代表必杀）
  evalWhiteAdvantageRatio: number; // 0.0 (黑方必胜) ~ 0.5 (均势) ~ 1.0 (白方必胜)
  depth: number;
  ok: boolean;
  error: string;
}

class StockfishServiceImpl {
  private initialized: boolean = false;
  private initPromise: Promise<boolean> | undefined = undefined;
  private versionLabel: string = 'Stockfish 11';

  /**
   * 后台异步预热原生引擎（用于冷启动 aboutToAppear，零主线程阻塞）
   */
  public prewarmAsync(): Promise<boolean> {
    if (this.initialized) {
      return Promise.resolve(true);
    }
    if (this.initPromise !== undefined) {
      return this.initPromise;
    }
    this.initPromise = stockfishNapi.initEngineAsync().then((ready: boolean) => {
      this.initialized = ready;
      if (ready) {
        try {
          this.versionLabel = stockfishNapi.getEngineVersion();
        } catch (_err) {
          // 忽略版本读取异常
        }
        hilog.info(LOG_DOMAIN, LOG_TAG, 'Native engine async ready: %{public}s', this.versionLabel);
      }
      this.initPromise = undefined;
      return ready;
    }).catch((err: Error) => {
      hilog.error(LOG_DOMAIN, LOG_TAG, 'Failed to async-init native Stockfish: %{public}s', JSON.stringify(err));
      this.initPromise = undefined;
      return false;
    });
    return this.initPromise;
  }

  public getVersion(): string {
    return this.versionLabel;
  }

  public startNewGame(): void {
    try {
      stockfishNapi.newGame();
    } catch (err) {
      hilog.error(LOG_DOMAIN, LOG_TAG, 'newGame failed: %{public}s', JSON.stringify(err));
    }
  }

  public stopSearch(): void {
    try {
      stockfishNapi.stopSearch();
    } catch (_err) {
      // 忽略未启动状态下的中止调用
    }
  }

  public findBestMove(fen: string, preset: AiDifficultyPreset): Promise<EngineAnalysisResult> {
    try {
      return stockfishNapi.getBestMoveAsync(
        fen,
        preset.skillLevel,
        preset.moveTimeMs,
        preset.searchDepth
      ).then((raw: StockfishMoveResult): EngineAnalysisResult => {
        if (raw.ok) {
          this.initialized = true;
        }
        return this.formatResult(raw);
      }).catch((err: Error): EngineAnalysisResult => {
        hilog.error(LOG_DOMAIN, LOG_TAG, 'getBestMoveAsync error: %{public}s', JSON.stringify(err));
        return this.createErrorResult('引擎计算异常');
      });
    } catch (err) {
      hilog.error(LOG_DOMAIN, LOG_TAG, 'getBestMoveAsync error: %{public}s', JSON.stringify(err));
      return Promise.resolve(this.createErrorResult('引擎计算异常'));
    }
  }

  public findHintMove(fen: string): Promise<EngineAnalysisResult> {
    try {
      return stockfishNapi.getBestMoveAsync(fen, 18, 450, 12)
        .then((raw: StockfishMoveResult): EngineAnalysisResult => {
          if (raw.ok) {
            this.initialized = true;
          }
          return this.formatResult(raw);
        })
        .catch((): EngineAnalysisResult => this.createErrorResult('提示计算失败'));
    } catch (_err) {
      return Promise.resolve(this.createErrorResult('提示计算失败'));
    }
  }

  /**
   * 轻量高速局面评估（用于赛后全盘逐手分析、自由残局对手应着与 AI 提和评估）
   */
  public evaluatePositionQuick(
    fen: string,
    depth: number = 9,
    moveTimeMs: number = 55
  ): Promise<EngineAnalysisResult> {
    try {
      return stockfishNapi.getBestMoveAsync(fen, 20, moveTimeMs, depth)
        .then((raw: StockfishMoveResult): EngineAnalysisResult => {
          if (raw.ok) {
            this.initialized = true;
          }
          return this.formatResult(raw);
        })
        .catch((): EngineAnalysisResult => this.createErrorResult('分析评估失败'));
    } catch (_err) {
      return Promise.resolve(this.createErrorResult('分析评估失败'));
    }
  }

  private createErrorResult(errorMsg: string): EngineAnalysisResult {
    return {
      bestMoveUci: '',
      evalLabel: '0.0',
      evalWhiteCp: 0,
      evalWhiteAdvantageRatio: 0.5,
      depth: 0,
      ok: false,
      error: errorMsg
    };
  }

  private formatResult(raw: StockfishMoveResult): EngineAnalysisResult {
    if (!raw.ok) {
      return {
        bestMoveUci: '',
        evalLabel: '0.0',
        evalWhiteCp: 0,
        evalWhiteAdvantageRatio: 0.5,
        depth: raw.depth,
        ok: false,
        error: raw.error
      };
    }

    let label = '0.0';
    let ratio = 0.5;
    let whiteCp = raw.evalCp;
    if (raw.isMate && raw.mateIn !== 0) {
      const sign = raw.mateIn > 0 ? '+' : '-';
      label = `${sign}M${Math.abs(raw.mateIn)}`;
      ratio = raw.mateIn > 0 ? 0.96 : 0.04;
      whiteCp = raw.mateIn > 0 ? 10000 : -10000;
    } else {
      const pawns = raw.evalCp / 100.0;
      const sign = pawns > 0.05 ? '+' : '';
      label = `${sign}${pawns.toFixed(1)}`;
      // Sigmoid 映射，将厘兵优势平滑转换为胜势条比例
      const clamped = Math.max(-1000, Math.min(1000, raw.evalCp));
      ratio = 1.0 / (1.0 + Math.exp(-clamped / 320.0));
    }

    return {
      bestMoveUci: raw.bestMove,
      evalLabel: label,
      evalWhiteCp: whiteCp,
      evalWhiteAdvantageRatio: ratio,
      depth: raw.depth,
      ok: true,
      error: ''
    };
  }
}

export const stockfishService = new StockfishServiceImpl();
