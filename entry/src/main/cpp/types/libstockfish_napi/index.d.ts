export interface StockfishMoveResult {
  bestMove: string;
  evalCp: number;
  isMate: boolean;
  mateIn: number;
  depth: number;
  ok: boolean;
  error: string;
}

export interface StockfishNapiModule {
  initEngine: () => boolean;
  initEngineAsync: () => Promise<boolean>;
  newGame: () => void;
  stopSearch: () => void;
  getEngineVersion: () => string;
  getBestMoveAsync: (
    fen: string,
    skillLevel: number,
    moveTimeMs: number,
    depth: number
  ) => Promise<StockfishMoveResult>;
}

export const initEngine: () => boolean;
export const initEngineAsync: () => Promise<boolean>;
export const newGame: () => void;
export const stopSearch: () => void;
export const getEngineVersion: () => string;
export const getBestMoveAsync: (
  fen: string,
  skillLevel: number,
  moveTimeMs: number,
  depth: number
) => Promise<StockfishMoveResult>;

declare const stockfishNapi: StockfishNapiModule;
export default stockfishNapi;
