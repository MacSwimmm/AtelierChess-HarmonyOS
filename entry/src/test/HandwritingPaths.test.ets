import { describe, expect, it } from '@ohos/hypium';
import {
  appleHandwritingEase,
  ATELIER_CHESS_STROKES,
  computeCalligraphicWidth,
  computeStrokeLocalProgress,
  HANDWRITING_DESIGN_HEIGHT,
  HANDWRITING_DESIGN_WIDTH,
  sampleHandwritingStrokes,
  smoothstep
} from '../main/ets/model/HandwritingPaths';

export default function handwritingPathsTest() {
  describe('HandwritingPathsTest', () => {
    it('samples_all_atelier_chess_strokes_within_bounds_and_monotonic_arc', 0, () => {
      const sampled = sampleHandwritingStrokes(20);
      expect(sampled.length).assertEqual(ATELIER_CHESS_STROKES.length);
      expect(sampled.length).assertEqual(6);

      for (let i = 0; i < sampled.length; i++) {
        const stroke = sampled[i];
        expect(stroke.points.length > 10).assertTrue();
        expect(stroke.totalLength > 0).assertTrue();
        expect(stroke.windowStart >= 0 && stroke.windowStart < stroke.windowEnd && stroke.windowEnd <= 1).assertTrue();

        let prevArc = -1;
        for (let j = 0; j < stroke.points.length; j++) {
          const pt = stroke.points[j];
          expect(Number.isFinite(pt.x) && Number.isFinite(pt.y)).assertTrue();
          expect(pt.x >= 0 && pt.x <= HANDWRITING_DESIGN_WIDTH).assertTrue();
          expect(pt.y >= 0 && pt.y <= HANDWRITING_DESIGN_HEIGHT).assertTrue();
          expect(pt.arcLen >= prevArc).assertTrue();
          expect(pt.downFactor >= -1.001 && pt.downFactor <= 1.001).assertTrue();
          prevArc = pt.arcLen;
        }
      }
    });

    it('eases_handwriting_monotonically_from_zero_to_one', 0, () => {
      expect(appleHandwritingEase(-0.5)).assertEqual(0);
      expect(appleHandwritingEase(0)).assertEqual(0);
      expect(appleHandwritingEase(1)).assertEqual(1);
      expect(appleHandwritingEase(1.5)).assertEqual(1);

      let prev = -1;
      for (let step = 0; step <= 20; step++) {
        const val = appleHandwritingEase(step / 20);
        expect(val >= prev).assertTrue();
        prev = val;
      }

      expect(smoothstep(0, 1, 0)).assertEqual(0);
      expect(smoothstep(0, 1, 0.5)).assertEqual(0.5);
      expect(smoothstep(0, 1, 1)).assertEqual(1);
    });

    it('schedules_atelier_then_pen_lift_then_chess_cleanly', 0, () => {
      const sampled = sampleHandwritingStrokes(12);
      const firstStroke = sampled[0];
      const iDotStroke = sampled[4];
      const chessStroke = sampled[5];

      // 起点前全部未落笔
      expect(computeStrokeLocalProgress(firstStroke, 0)).assertEqual(0);
      expect(computeStrokeLocalProgress(chessStroke, 0)).assertEqual(0);

      // Atelier 写完、提笔停顿期（0.60）：Atelier 已完成，Chess 尚未起笔
      expect(computeStrokeLocalProgress(firstStroke, 0.60)).assertEqual(1);
      expect(computeStrokeLocalProgress(iDotStroke, 0.60)).assertEqual(1);
      expect(computeStrokeLocalProgress(chessStroke, 0.60)).assertEqual(0);

      // 终点全部书写完毕
      expect(computeStrokeLocalProgress(chessStroke, 1.0)).assertEqual(1);
    });

    it('modulates_calligraphic_width_with_downstroke_heavier_than_upstroke', 0, () => {
      const sampled = sampleHandwritingStrokes(12);
      const stroke = sampled[2]; // telier
      const midArc = stroke.totalLength * 0.5;
      const downWidth = computeCalligraphicWidth(
        { x: 300, y: 100, arcLen: midArc, downFactor: 1.0 },
        stroke,
        10.0,
        stroke.totalLength,
        false
      );
      const upWidth = computeCalligraphicWidth(
        { x: 300, y: 100, arcLen: midArc, downFactor: -1.0 },
        stroke,
        10.0,
        stroke.totalLength,
        false
      );
      expect(downWidth > upWidth).assertTrue();
      expect(upWidth > 5.0).assertTrue();
    });
  });
}
