/**
 * Atelier Chess 规则引擎与战术题库完整单元测试套（HarmonyOS Hypium）
 * 覆盖：FIDE 全套走法与特殊规则、吃过路兵、升变、王车易位、绝对牵制、将杀/逼和/50步/三次重复/子力不足、
 * SAN 歧义消解与反向解析、无损悔棋与 UCI 回放、AI 本地兜底走法、以及全部 60 道内置战术题库校验。
 */
import { describe, it, expect } from '@ohos/hypium';
import { ChessEngine } from '../main/ets/engine/ChessEngine';
import { CHESS_PUZZLES } from '../main/ets/engine/ChessPuzzles';
import {
  AI_DIFFICULTY_PRESETS,
  squareToAlgebraic,
  TIME_CONTROL_PRESETS
} from '../main/ets/engine/ChessTypes';
import {
  classifyMoveQuality,
  cpToWinPercent,
  summarizeSideAnalysis,
  winLossToMoveAccuracy
} from '../main/ets/engine/GameAnalysisService';
import { analyzeTacticalBoard, evaluateMoveSafety } from '../main/ets/engine/TacticalAnalyzer';
import {
  BOARD_SKIN_PRESETS,
  DARK_THEME,
  LIGHT_THEME,
  PIECE_SKIN_PRESETS,
  resolveBoardSkinColors,
  resolvePieceSkinPalette
} from '../main/ets/model/AtelierTheme';
import { chessStatsService } from '../main/ets/service/ChessStatsService';
import {
  getTodayUtcDateKey,
  normalizePuzzleStartFen,
  parseLichessApiPayload
} from '../main/ets/service/LichessPuzzleService';
import { buildPgnString, STANDARD_INITIAL_FEN } from '../main/ets/service/PgnService';

function playUciSequence(engine: ChessEngine, moves: string[]): boolean {
  for (const uci of moves) {
    const legal = engine.findLegalMoveByUci(uci);
    if (!legal) {
      return false;
    }
    engine.makeMove(legal);
  }
  return true;
}

export default function chessEngineTest() {
  describe('ChessEngine_FIDE_Rules_TestSuite', () => {
    it('initial_position_has_20_legal_moves_and_valid_fen', 0, () => {
      const engine = new ChessEngine();
      expect(engine.toFen()).assertEqual('rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1');
      expect(engine.getTurn()).assertEqual('w');
      expect(engine.getAllLegalMoves().length).assertEqual(20);
      expect(engine.getGameStatus()).assertEqual('playing');
      expect(engine.isGameOver()).assertFalse();
    });

    it('en_passant_capture_expiration_and_undo', 0, () => {
      const engine = new ChessEngine();
      // 1. e4 a6 2. e5 d5 -> 白方 e5 兵可吃过路兵 exd6
      expect(playUciSequence(engine, ['e2e4', 'a7a6', 'e4e5', 'd7d5'])).assertTrue();
      const epMove = engine.findLegalMoveByUci('e5d6');
      expect(epMove !== undefined).assertTrue();
      expect(epMove!.isEnPassant).assertTrue();

      const fenBeforeEp = engine.toFen();
      const rec = engine.makeMove(epMove!);
      expect(rec.san).assertEqual('exd6');
      // d5 上的黑兵必须已被移除
      expect(engine.getPiece(3, 3) === undefined).assertTrue();
      // d6 上为白兵
      expect(engine.getPiece(2, 3)?.color).assertEqual('w');
      expect(engine.getPiece(2, 3)?.kind).assertEqual('p');

      // 悔棋后 d5 黑兵与 e5 白兵必须完全恢复，且 FEN 逐字一致
      expect(engine.undoMove()).assertTrue();
      expect(engine.toFen()).assertEqual(fenBeforeEp);

      // 若不立即吃过路兵（走 a2a3 h7h6），下一回合吃过路兵权限必须过期
      expect(playUciSequence(engine, ['a2a3', 'h7h6'])).assertTrue();
      expect(engine.findLegalMoveByUci('e5d6') === undefined).assertTrue();
    });

    it('pawn_promotion_all_four_pieces_and_checkmate', 0, () => {
      const engine = new ChessEngine();
      engine.loadFen('6k1/4Pppp/8/8/8/8/5PPP/6K1 w - - 0 1');
      const promoMoves = engine.getLegalMovesForSquare(1, 4);
      expect(promoMoves.length).assertEqual(4); // Q, R, B, N

      const promoQ = engine.findLegalMoveByUci('e7e8q');
      expect(promoQ !== undefined).assertTrue();
      const rec = engine.makeMove(promoQ!);
      expect(rec.san).assertEqual('e8=Q#');
      expect(engine.getGameStatus()).assertEqual('checkmate');
      expect(engine.isGameOver()).assertTrue();

      // 悔棋还原升变前白兵
      expect(engine.undoMove()).assertTrue();
      expect(engine.getPiece(1, 4)?.kind).assertEqual('p');
      expect(engine.getPiece(0, 4) === undefined).assertTrue();
    });

    it('castling_kingside_queenside_attack_guard_and_revocation', 0, () => {
      const engine = new ChessEngine();
      // 正常短易位与长易位均合法
      engine.loadFen('r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1');
      const oo = engine.findLegalMoveByUci('e1g1');
      const ooo = engine.findLegalMoveByUci('e1c1');
      expect(oo !== undefined && oo.isCastleKingside).assertTrue();
      expect(ooo !== undefined && ooo.isCastleQueenside).assertTrue();

      const rec = engine.makeMove(oo!);
      expect(rec.san).assertEqual('O-O');
      expect(engine.getPiece(7, 6)?.kind).assertEqual('k');
      expect(engine.getPiece(7, 5)?.kind).assertEqual('r');
      expect(engine.undoMove()).assertTrue();
      expect(engine.getPiece(7, 4)?.kind).assertEqual('k');
      expect(engine.getPiece(7, 7)?.kind).assertEqual('r');

      // 途经 f1 受黑车攻击时，禁止短易位但允许长易位
      engine.loadFen('r3kr2/8/8/8/8/8/8/R3K2R w KQ - 0 1');
      expect(engine.findLegalMoveByUci('e1g1') === undefined).assertTrue();
      expect(engine.findLegalMoveByUci('e1c1') !== undefined).assertTrue();

      // 被将军状态下禁止任何易位
      engine.loadFen('4r2k/8/8/8/8/8/8/R3K2R w KQ - 0 1');
      expect(engine.isInCheck('w')).assertTrue();
      expect(engine.findLegalMoveByUci('e1g1') === undefined).assertTrue();
      expect(engine.findLegalMoveByUci('e1c1') === undefined).assertTrue();
    });

    it('absolute_pin_prevents_illegal_king_exposure', 0, () => {
      const engine = new ChessEngine();
      // 黑车 e8 绝对牵制白车 e2 在白王 e1 身前：e2 车只能沿 e 线移动，不能横移 d2/f2
      engine.loadFen('4r1k1/8/8/8/8/8/4R3/4K3 w - - 0 1');
      expect(engine.findLegalMoveByUci('e2d2') === undefined).assertTrue();
      expect(engine.findLegalMoveByUci('e2f2') === undefined).assertTrue();
      expect(engine.findLegalMoveByUci('e2e5') !== undefined).assertTrue();
      expect(engine.findLegalMoveByUci('e2e8') !== undefined).assertTrue();
    });

    it('checkmate_and_stalemate_detection', 0, () => {
      // 愚人杀（2 回合将杀）
      const fool = new ChessEngine();
      expect(playUciSequence(fool, ['f2f3', 'e7e5', 'g2g4', 'd8h4'])).assertTrue();
      expect(fool.getGameStatus()).assertEqual('checkmate');
      expect(fool.getHistory()[3].san).assertEqual('Qh4#');

      // 逼和（无子可动但未被将军）
      const stale = new ChessEngine();
      stale.loadFen('7k/5Q2/6K1/8/8/8/8/8 b - - 0 1');
      expect(stale.isInCheck('b')).assertFalse();
      expect(stale.getAllLegalMoves().length).assertEqual(0);
      expect(stale.getGameStatus()).assertEqual('stalemate');
      expect(stale.isGameOver()).assertTrue();
    });

    it('draw_by_insufficient_material_fifty_moves_and_repetition', 0, () => {
      const engine = new ChessEngine();
      // 王对王
      engine.loadFen('8/8/4k3/8/8/4K3/8/8 w - - 0 1');
      expect(engine.getGameStatus()).assertEqual('draw_insufficient');

      // 王象对王象（同色格象 -> 和棋）
      engine.loadFen('8/8/4k3/3b4/8/3B4/4K3/8 w - - 0 1');
      expect(engine.getGameStatus()).assertEqual('draw_insufficient');

      // 王象对王象（异色格象 -> 仍可继续）
      engine.loadFen('8/8/4k3/3b4/8/2B5/4K3/8 w - - 0 1');
      expect(engine.getGameStatus()).assertEqual('playing');

      // 五十步规则（halfMoveClock >= 100）
      engine.loadFen('4k3/8/8/8/8/8/4R3/4K3 w - - 100 60');
      expect(engine.getGameStatus()).assertEqual('draw_fifty');

      // 三次重复局面判和 + 悔棋解除
      const rep = new ChessEngine();
      expect(playUciSequence(rep, ['g1f3', 'g8f6', 'f3g1', 'f6g8', 'g1f3', 'g8f6', 'f3g1', 'f6g8'])).assertTrue();
      expect(rep.getGameStatus()).assertEqual('draw_repetition');
      expect(rep.undoMove()).assertTrue();
      expect(rep.getGameStatus()).assertEqual('playing');
    });

    it('san_disambiguation_and_findLegalMoveBySan', 0, () => {
      const engine = new ChessEngine();
      // 双车同行歧义消解：a1 与 h1 双车都可到 d1（白王在 g2 不阻挡）-> Rad1 / Rhd1
      engine.loadFen('6k1/8/8/8/8/8/6K1/R6R w - - 0 1');
      const moveA = engine.findLegalMoveBySan('Rad1');
      expect(moveA !== undefined).assertTrue();
      expect(moveA!.fromCol).assertEqual(0);
      expect(moveA!.toCol).assertEqual(3);
      const moveH = engine.findLegalMoveBySan('Rhd1');
      expect(moveH !== undefined).assertTrue();
      expect(moveH!.fromCol).assertEqual(7);

      // 纵线双车（a1 与 a8 都可到 a4 -> R1a4，黑王在 g7 不被将军）
      engine.loadFen('R7/6k1/8/8/8/8/8/R5K1 w - - 0 1');
      const moveR1 = engine.findLegalMoveBySan('R1a4');
      expect(moveR1 !== undefined).assertTrue();
      expect(moveR1!.fromRow).assertEqual(7);
      const rec = engine.makeMove(moveR1!);
      expect(rec.san).assertEqual('R1a4');

      // 完整 SAN 棋谱回放（模拟 Lichess PGN 解析：含王车易位、吃子、将军标记）
      const pgnReplay = new ChessEngine();
      const sanMoves = ['e4', 'e5', 'Nf3', 'Nc6', 'Bc4', 'Bc5', 'O-O', 'Nf6', 'd3', 'O-O'];
      for (const san of sanMoves) {
        const m = pgnReplay.findLegalMoveBySan(san);
        expect(m !== undefined).assertTrue();
        pgnReplay.makeMove(m!);
      }
      expect(pgnReplay.getHistory().length).assertEqual(10);
      expect(pgnReplay.getPiece(7, 6)?.kind).assertEqual('k');
      expect(pgnReplay.getPiece(0, 6)?.kind).assertEqual('k');
    });

    it('material_summary_and_skin_presets_integrity', 0, () => {
      const engine = new ChessEngine();
      expect(playUciSequence(engine, ['e2e4', 'd7d5', 'e4d5'])).assertTrue();
      const mat = engine.getMaterialSummary();
      expect(mat.whiteAdvantage).assertEqual(1);
      expect(mat.whiteCaptured.length).assertEqual(1);
      expect(mat.whiteCaptured[0]).assertEqual('p');

      expect(AI_DIFFICULTY_PRESETS.length).assertEqual(5);
      expect(TIME_CONTROL_PRESETS.length).assertEqual(4);
      expect(BOARD_SKIN_PRESETS.length).assertEqual(5);
      expect(PIECE_SKIN_PRESETS.length).assertEqual(4);

      // 默认皮肤必须与原主题颜色完全一致（零破坏原有视效）
      const defaultLightBoard = resolveBoardSkinColors('atelier', LIGHT_THEME);
      expect(defaultLightBoard.boardLight).assertEqual(LIGHT_THEME.boardLight);
      expect(defaultLightBoard.boardDark).assertEqual(LIGHT_THEME.boardDark);
      const defaultDarkPiece = resolvePieceSkinPalette('atelier', DARK_THEME);
      expect(defaultDarkPiece.whiteFill).assertEqual(DARK_THEME.pieceWhiteFill);
      expect(defaultDarkPiece.blackFill).assertEqual(DARK_THEME.pieceBlackFill);
    });

    it('lossless_uci_replay_snapshot_and_fallback_move', 0, () => {
      const engine = new ChessEngine();
      const seq = ['e2e4', 'e7e5', 'g1f3', 'b8c6', 'f1c4', 'f8c5', 'e1g1', 'g8f6'];
      expect(playUciSequence(engine, seq)).assertTrue();
      const targetFen = engine.toFen();

      const restored = new ChessEngine();
      expect(restored.replayFromUci(engine.getInitialFen(), engine.getUciHistory())).assertTrue();
      expect(restored.toFen()).assertEqual(targetFen);
      expect(restored.getHistory().length).assertEqual(seq.length);

      const snap0 = restored.getSnapshotAtPly(0);
      expect(snap0.turn).assertEqual('w');
      expect(snap0.lastMove === undefined).assertTrue();

      const fallback = restored.pickHeuristicFallbackMove();
      expect(fallback !== undefined).assertTrue();
    });

    it('all_60_builtin_puzzles_are_valid_and_legal', 0, () => {
      expect(CHESS_PUZZLES.length >= 60).assertTrue();
      const seenIds = new Set<string>();
      for (const puzzle of CHESS_PUZZLES) {
        expect(seenIds.has(puzzle.id)).assertFalse();
        seenIds.add(puzzle.id);

        const eng = new ChessEngine();
        eng.loadFen(puzzle.fen);
        expect(eng.findKing('w') !== undefined).assertTrue();
        expect(eng.findKing('b') !== undefined).assertTrue();
        expect(eng.getTurn()).assertEqual(puzzle.playerColor);
        const opp = puzzle.playerColor === 'w' ? 'b' : 'w';
        expect(eng.isInCheck(opp)).assertFalse();

        for (const uci of puzzle.solutionUci) {
          const legal = eng.findLegalMoveByUci(uci);
          expect(legal !== undefined).assertTrue();
          eng.makeMove(legal!);
        }
        if (puzzle.category === 'mate' || puzzle.themeTag.includes('杀')) {
          expect(eng.getGameStatus()).assertEqual('checkmate');
        } else {
          // 非杀棋战术题：走完标准解后对手不可存在一步反杀（防 p51/p52 类底线漏算）
          const oppReplies = eng.getAllLegalMoves();
          let oppHasMateIn1 = false;
          for (const reply of oppReplies) {
            eng.makeMove(reply);
            if (eng.getGameStatus() === 'checkmate') {
              oppHasMateIn1 = true;
            }
            eng.undoMove();
            if (oppHasMateIn1) {
              break;
            }
          }
          expect(oppHasMateIn1).assertFalse();
        }

        // 多步杀题必须不存在一步杀捷径（防 p08/p29/p31 类 cook）
        if ((puzzle.category === 'mate' || puzzle.themeTag.includes('杀')) && puzzle.solutionUci.length >= 3) {
          const checkCook = new ChessEngine();
          checkCook.loadFen(puzzle.fen);
          let hasMateIn1Cook = false;
          for (const m of checkCook.getAllLegalMoves()) {
            checkCook.makeMove(m);
            if (checkCook.getGameStatus() === 'checkmate') {
              hasMateIn1Cook = true;
            }
            checkCook.undoMove();
            if (hasMateIn1Cook) {
              break;
            }
          }
          expect(hasMateIn1Cook).assertFalse();
        }
      }
    });

    it('fixed_puzzles_p27_p32_p50_p55_are_tactically_sound', 0, () => {
      // p50: f7 兵被绝对牵制，白后 Qxg6 后黑方无法吃掉 g6 白后
      const p50 = CHESS_PUZZLES.find((p) => p.id === 'p50_exploit_pinned_pawn');
      expect(p50 !== undefined).assertTrue();
      const eng50 = new ChessEngine();
      eng50.loadFen(p50!.fen);
      const m50 = eng50.findLegalMoveByUci(p50!.solutionUci[0]);
      expect(m50 !== undefined).assertTrue();
      eng50.makeMove(m50!);
      const captureQueen = eng50.getAllLegalMoves().find((m) => m.toRow === 2 && m.toCol === 6);
      expect(captureQueen === undefined).assertTrue();

      // p32: 1. Re8+ Rxe8 2. Qxf7+ 后黑王不可反吃 f7 白后（有 g5 马保护）
      const p32 = CHESS_PUZZLES.find((p) => p.id === 'p32_overload_f7_m3');
      expect(p32 !== undefined).assertTrue();
      const eng32 = new ChessEngine();
      eng32.loadFen(p32!.fen);
      expect(playUciSequence(eng32, ['e2e8', 'd8e8', 'b3f7'])).assertTrue();
      expect(eng32.findLegalMoveByUci('g8f7') === undefined).assertTrue();
      expect(eng32.getAllLegalMoves().length).assertEqual(1); // 唯一合法应着 g8h8

      // p27: 1. Bxg7+ 后黑王不可反吃 g7，唯一合法应着 g8g7；2. Rd8+ 后唯一合法应着 c6e8
      const p27 = CHESS_PUZZLES.find((p) => p.id === 'p27_morphy_corner_m3');
      expect(p27 !== undefined).assertTrue();
      const eng27 = new ChessEngine();
      eng27.loadFen(p27!.fen);
      expect(playUciSequence(eng27, ['c3g7'])).assertTrue();
      expect(eng27.getAllLegalMoves().length).assertEqual(1);
      expect(playUciSequence(eng27, ['g8g7', 'd1d8'])).assertTrue();
      expect(eng27.getAllLegalMoves().length).assertEqual(1);
      expect(playUciSequence(eng27, ['c6e8', 'd8e8'])).assertTrue();
      expect(eng27.getGameStatus()).assertEqual('checkmate');

      // p55: 1. Qd8+ 与 2. Rxd8+ 均必须是将军
      const p55 = CHESS_PUZZLES.find((p) => p.id === 'p55_double_sacrifice_backrank');
      expect(p55 !== undefined).assertTrue();
      const eng55 = new ChessEngine();
      eng55.loadFen(p55!.fen);
      const r1 = eng55.makeMove(eng55.findLegalMoveByUci('d3d8')!);
      expect(r1.san.endsWith('+')).assertTrue();
      eng55.makeMove(eng55.findLegalMoveByUci('a8d8')!);
      const r2 = eng55.makeMove(eng55.findLegalMoveByUci('d2d8')!);
      expect(r2.san.endsWith('+')).assertTrue();
    });

    it('edge_cases_bounds_fen_san_and_stats_catalog_count', 0, () => {
      expect(squareToAlgebraic(-1, 0)).assertEqual('');
      expect(squareToAlgebraic(8, 7)).assertEqual('');
      expect(squareToAlgebraic(7, 4)).assertEqual('e1');

      // 畸形 halfMoveClock/fullMoveNumber 不会产生 NaN
      const eng = new ChessEngine();
      eng.loadFen('4k3/8/8/8/8/8/8/4K3 w - - abc xyz');
      expect(eng.getFullMoveNumber()).assertEqual(1);
      expect(eng.getGameStatus()).assertEqual('draw_insufficient');

      // 每日一题时间戳 ID 不得使题库已破数量超过题库总数
      const catalogIds = ['p01', 'p02', 'p03'];
      const csv = 'p01,daily_2026-12-13_p01,lichess_abc12,p03';
      expect(chessStatsService.getSolvedCountForIds(catalogIds, csv)).assertEqual(2);
    });

    it('pgn_builder_escaping_and_normalization', 0, () => {
      const eng = new ChessEngine();
      expect(playUciSequence(eng, ['e2e4', 'e7e5', 'g1f3'])).assertTrue();
      const pgn = buildPgnString(eng.getHistory(), {
        event: 'Match "A"\nLine2\\Test',
        whiteName: 'Alice',
        blackName: 'Bob',
        result: 'invalid-result',
        timeControl: '180+2',
        initialFen: '   '
      });
      expect(pgn.includes('[Event "Match \\"A\\" Line2\\\\Test"]')).assertTrue();
      expect(pgn.includes('[Result "*"]')).assertTrue();
      expect(pgn.includes('[SetUp "1"]')).assertFalse();
      expect(pgn.includes('1. e4 e5 2. Nf3 *')).assertTrue();

      const customPgn = buildPgnString([], {
        event: 'Custom',
        whiteName: 'W',
        blackName: 'B',
        result: '1-0',
        timeControl: '-',
        initialFen: STANDARD_INITIAL_FEN
      });
      expect(customPgn.includes('[SetUp "1"]')).assertFalse();
    });

    it('lichess_payload_parser_and_utc_date_key', 0, () => {
      const parsed = parseLichessApiPayload({
        game: {
          id: 'g1',
          pgn: '[Event "Rated"] 1. f3 {weak} e5 $1 2. g4 (2. e4) Qh4#'
        },
        puzzle: {
          id: 'test1',
          rating: 1200,
          initialPly: 2,
          solution: ['d8h4'],
          themes: ['mateIn1']
        }
      }, '今日', 'Lichess 每日真题');
      expect(parsed !== undefined).assertTrue();
      expect(parsed!.playerColor).assertEqual('b');
      expect(parsed!.solutionUci[0]).assertEqual('d8h4');

      // NaN initialPly 不得绕过校验
      const badParsed = parseLichessApiPayload({
        game: { id: 'g2', pgn: '1. e4 e5' },
        puzzle: { id: 'bad', initialPly: Number.NaN, solution: ['e2e4'] }
      }, '1', 'Bad');
      // 合法回退或解析均不得崩溃
      expect(badParsed === undefined || badParsed.id === 'lichess_bad').assertTrue();

      // UTC 日期格式化验证
      const utcKey = getTodayUtcDateKey(Date.UTC(2026, 11, 13, 0, 30, 0));
      expect(utcKey).assertEqual('2026-12-13');

      // 直接使用 Lichess puzzle.fen 且将高 halfMoveClock 归零，避免中途误触 50 步判和锁死
      expect(normalizePuzzleStartFen('8/p2k2P1/1p3Pr1/2b5/4K2P/2P5/P7/8 w - - 98 46'))
        .assertEqual('8/p2k2P1/1p3Pr1/2b5/4K2P/2P5/P7/8 w - - 0 46');
      const fenDirect = parseLichessApiPayload({
        puzzle: {
          id: 'KzuXs',
          rating: 1931,
          fen: '8/p2k2P1/1p3Pr1/2b5/4K2P/2P5/P7/8 w - - 99 46',
          solution: ['h4h5', 'g6f6', 'g7g8q'],
          themes: ['endgame', 'promotion']
        }
      }, '今日', 'Lichess 每日真题');
      expect(fenDirect !== undefined).assertTrue();
      expect(fenDirect!.playerColor).assertEqual('w');
      expect(fenDirect!.fen).assertEqual('8/p2k2P1/1p3Pr1/2b5/4K2P/2P5/P7/8 w - - 0 46');
      expect(fenDirect!.solutionUci[2]).assertEqual('g7g8q');

      // 兼容 Lichess 王车易位 UCI（e1h1 -> 归一化为标准 e1g1）
      const castlePuz = parseLichessApiPayload({
        puzzle: {
          id: 'castle1',
          rating: 1400,
          fen: 'r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1',
          solution: ['e1h1'],
          themes: ['short']
        }
      }, '1', 'Lichess');
      expect(castlePuz !== undefined).assertTrue();
      expect(castlePuz!.solutionUci[0]).assertEqual('e1g1');
    });

    it('strict_mode_equivalent_forced_mates_and_p41_discovered_check', 0, () => {
      // p34: 标准解 e7d8q，等效最优变招 d1d8 与 e7d8r 均构成强制两步杀
      const p34 = CHESS_PUZZLES.find((p) => p.id === 'p34_promo_sac_m2');
      expect(p34 !== undefined).assertTrue();
      for (const altUci of ['d1d8', 'e7d8r', 'e7d8q']) {
        const eng = new ChessEngine();
        eng.loadFen(p34!.fen);
        const m = eng.findLegalMoveByUci(altUci);
        expect(m !== undefined).assertTrue();
        eng.makeMove(m!);
        expect(eng.isOpponentForcedMatedIn(1)).assertTrue();
      }

      // p32: 标准解 e2e8，等效最优变招 b3f7（Qxf7+）同样构成强制三步杀
      const p32 = CHESS_PUZZLES.find((p) => p.id === 'p32_overload_f7_m3');
      expect(p32 !== undefined).assertTrue();
      const eng32 = new ChessEngine();
      eng32.loadFen(p32!.fen);
      const altQxf7 = eng32.findLegalMoveByUci('b3f7');
      expect(altQxf7 !== undefined).assertTrue();
      eng32.makeMove(altQxf7!);
      expect(eng32.isOpponentForcedMatedIn(2)).assertTrue();

      // p41: 白马跳离 g 线制造白车 g1 真实闪将（Ne6+）
      const p41 = CHESS_PUZZLES.find((p) => p.id === 'p41_discovered_check_queen');
      expect(p41 !== undefined).assertTrue();
      const eng41 = new ChessEngine();
      eng41.loadFen(p41!.fen);
      const ne6 = eng41.findLegalMoveByUci('g5e6');
      expect(ne6 !== undefined).assertTrue();
      const rec41 = eng41.makeMove(ne6!);
      expect(rec41.san).assertEqual('Ne6+');
      expect(eng41.isInCheck('b')).assertTrue();
    });

    it('game_analysis_and_tactical_analyzer_accuracy', 0, () => {
      expect(Math.round(cpToWinPercent(0))).assertEqual(50);
      expect(winLossToMoveAccuracy(0) >= 99.9).assertTrue();
      const bestMove = classifyMoveQuality('w', 'e2e4', 'e2e4', 20, 25, false);
      expect(bestMove.quality).assertEqual('best');
      const blunderMove = classifyMoveQuality('w', 'f2f3', 'e2e4', 50, -600, false);
      expect(blunderMove.quality).assertEqual('blunder');
      const summary = summarizeSideAnalysis([bestMove, blunderMove], 'w');
      expect(summary.totalMoves).assertEqual(2);
      expect(summary.best).assertEqual(1);
      expect(summary.blunder).assertEqual(1);

      // TacticalAnalyzer 识别无保护悬子与送后险地
      const eng = new ChessEngine();
      eng.loadFen('4k3/8/8/3q4/8/8/3R4/4K3 w - - 0 1');
      const map = analyzeTacticalBoard(eng.getBoardSnapshot());
      expect(map.hangingPieces.some((h) => h.row === 3 && h.col === 3)).assertTrue();
      const winCapture = eng.findLegalMoveByUci('d2d5');
      expect(winCapture !== undefined).assertTrue();
      expect(evaluateMoveSafety(eng.getBoardSnapshot(), winCapture!)).assertEqual('win');
    });
  });
}
