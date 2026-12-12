/**
 * Atelier Chess 规则引擎与战术题库完整单元测试套（HarmonyOS Hypium）
 * 覆盖：FIDE 全套走法与特殊规则、吃过路兵、升变、王车易位、绝对牵制、将杀/逼和/50步/三次重复/子力不足、
 * SAN 歧义消解与反向解析、无损悔棋与 UCI 回放、AI 本地兜底走法、以及全部 60 道内置战术题库校验。
 */
import { describe, it, expect } from '@ohos/hypium';
import { ChessEngine } from '../main/ets/engine/ChessEngine';
import { CHESS_PUZZLES } from '../main/ets/engine/ChessPuzzles';
import { AI_DIFFICULTY_PRESETS, TIME_CONTROL_PRESETS } from '../main/ets/engine/ChessTypes';
import {
  BOARD_SKIN_PRESETS,
  DARK_THEME,
  LIGHT_THEME,
  PIECE_SKIN_PRESETS,
  resolveBoardSkinColors,
  resolvePieceSkinPalette
} from '../main/ets/model/AtelierTheme';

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
        }
      }
    });
  });
}
