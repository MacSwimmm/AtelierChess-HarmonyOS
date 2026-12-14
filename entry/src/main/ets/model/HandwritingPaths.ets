/**
 * Apple 风格「Atelier Chess」手写体开屏路径与笔锋调制引擎
 * - 设计坐标系：640 × 336，双行视觉居中排布（上行 Atelier / 下行 Chess）；
 * - 采用平滑三次贝塞尔样条按弧长预采样，结合下行顿笔增粗、上行提笔轻盈与起收笔柔和渐细，
 *   在纯白画布上呈现接近 Apple「hello」启幕动画的自然连笔手写质感。
 */

export interface CubicBezierSegment {
  cx1: number;
  cy1: number;
  cx2: number;
  cy2: number;
  x: number;
  y: number;
}

export interface HandwritingStrokeSpec {
  name: string;
  weight: number;
  isDot: boolean;
  startX: number;
  startY: number;
  windowStart: number;
  windowEnd: number;
  segments: CubicBezierSegment[];
}

export interface SampledStrokePoint {
  x: number;
  y: number;
  arcLen: number;
  downFactor: number;
}

export interface SampledHandwritingStroke {
  name: string;
  weight: number;
  isDot: boolean;
  windowStart: number;
  windowEnd: number;
  totalLength: number;
  points: SampledStrokePoint[];
}

export const HANDWRITING_DESIGN_WIDTH: number = 640;
export const HANDWRITING_DESIGN_HEIGHT: number = 336;
export const HANDWRITING_CONTENT_WIDTH: number = 452;
export const HANDWRITING_CONTENT_HEIGHT: number = 266;
export const HANDWRITING_CONTENT_CENTER_X: number = 318;
export const HANDWRITING_CONTENT_CENTER_Y: number = 151;
export const HANDWRITING_BASE_STROKE_UNITS: number = 8.4;

/**
 * 「Atelier Chess」苹果风手写连笔贝塞尔路径定义（共 6 笔，严格复现真人运笔顺序）
 * 1. 大写 A 主拱 → 2. A 横折 → 3. 一笔连写 telier → 4. t 横撇 → 5. i 轻点 → 停顿提笔 → 6. 一笔连写 Chess
 */
export const ATELIER_CHESS_STROKES: HandwritingStrokeSpec[] = [
  {
    name: 'A_arch',
    weight: 1.03,
    isDot: false,
    startX: 92,
    startY: 122,
    windowStart: 0.00,
    windowEnd: 0.13,
    segments: [
      { cx1: 102, cy1: 128, cx2: 116, cy2: 114, x: 131, y: 86 },
      { cx1: 147, cy1: 56, cx2: 162, cy2: 29, x: 173, y: 26 },
      { cx1: 181, cy1: 24, cx2: 185, cy2: 33, x: 182, y: 56 },
      { cx1: 178, cy1: 84, cx2: 172, cy2: 110, x: 174, y: 121 },
      { cx1: 176, cy1: 129, cx2: 184, cy2: 129, x: 195, y: 118 }
    ]
  },
  {
    name: 'A_bar',
    weight: 0.85,
    isDot: false,
    startX: 124,
    startY: 91,
    windowStart: 0.14,
    windowEnd: 0.18,
    segments: [
      { cx1: 142, cy1: 87, cx2: 164, cy2: 84, x: 185, y: 84 }
    ]
  },
  {
    name: 'telier',
    weight: 1.00,
    isDot: false,
    startX: 208,
    startY: 115,
    windowStart: 0.19,
    windowEnd: 0.51,
    segments: [
      // t
      { cx1: 223, cy1: 102, cx2: 238, cy2: 70, x: 245, y: 40 },
      { cx1: 239, cy1: 69, cx2: 228, cy2: 106, x: 230, y: 120 },
      { cx1: 232, cy1: 129, cx2: 245, cy2: 129, x: 261, y: 115 },
      // e
      { cx1: 278, cy1: 101, cx2: 296, cy2: 92, x: 295, y: 81 },
      { cx1: 294, cy1: 72, cx2: 278, cy2: 73, x: 270, y: 86 },
      { cx1: 261, cy1: 101, cx2: 265, cy2: 124, x: 283, y: 126 },
      { cx1: 298, cy1: 128, cx2: 315, cy2: 116, x: 330, y: 98 },
      // l（经典 Apple hello 舒展高环）
      { cx1: 348, cy1: 74, cx2: 367, cy2: 42, x: 365, y: 27 },
      { cx1: 363, cy1: 18, cx2: 349, cy2: 22, x: 341, y: 44 },
      { cx1: 331, cy1: 70, cx2: 325, cy2: 106, x: 331, y: 120 },
      { cx1: 336, cy1: 129, cx2: 351, cy2: 128, x: 366, y: 113 },
      // i
      { cx1: 376, cy1: 102, cx2: 385, cy2: 87, x: 389, y: 79 },
      { cx1: 383, cy1: 93, cx2: 375, cy2: 113, x: 378, y: 122 },
      { cx1: 381, cy1: 129, cx2: 394, cy2: 128, x: 410, y: 114 },
      // e
      { cx1: 427, cy1: 100, cx2: 445, cy2: 91, x: 444, y: 81 },
      { cx1: 443, cy1: 72, cx2: 427, cy2: 73, x: 419, y: 86 },
      { cx1: 410, cy1: 101, cx2: 414, cy2: 124, x: 432, y: 126 },
      { cx1: 447, cy1: 128, cx2: 464, cy2: 116, x: 478, y: 98 },
      // r
      { cx1: 486, cy1: 88, cx2: 492, cy2: 79, x: 496, y: 77 },
      { cx1: 499, cy1: 76, cx2: 501, cy2: 83, x: 509, y: 82 },
      { cx1: 514, cy1: 81, cx2: 515, cy2: 84, x: 511, y: 94 },
      { cx1: 506, cy1: 104, cx2: 502, cy2: 117, x: 507, y: 123 },
      { cx1: 513, cy1: 129, cx2: 528, cy2: 126, x: 544, y: 111 }
    ]
  },
  {
    name: 't_bar',
    weight: 0.84,
    isDot: false,
    startX: 223,
    startY: 63,
    windowStart: 0.52,
    windowEnd: 0.55,
    segments: [
      { cx1: 239, cy1: 60, cx2: 255, cy2: 58, x: 267, y: 57 }
    ]
  },
  {
    name: 'i_dot',
    weight: 1.06,
    isDot: true,
    startX: 394,
    startY: 57,
    windowStart: 0.56,
    windowEnd: 0.585,
    segments: [
      { cx1: 394.4, cy1: 57.4, cx2: 395.1, cy2: 58.1, x: 395.6, y: 58.8 }
    ]
  },
  {
    name: 'Chess',
    weight: 1.00,
    isDot: false,
    startX: 211,
    startY: 198,
    windowStart: 0.62,
    windowEnd: 1.00,
    segments: [
      // 大写 C
      { cx1: 214, cy1: 181, cx2: 198, cy2: 170, x: 177, y: 177 },
      { cx1: 149, cy1: 186, cx2: 127, cy2: 218, x: 125, y: 248 },
      { cx1: 123, cy1: 272, cx2: 143, cy2: 284, x: 172, y: 278 },
      { cx1: 196, cy1: 273, cx2: 214, cy2: 258, x: 230, y: 238 },
      // h（经典 Apple hello 舒展高环与拱肩）
      { cx1: 248, cy1: 214, cx2: 265, cy2: 184, x: 263, y: 170 },
      { cx1: 261, cy1: 160, cx2: 247, cy2: 164, x: 239, y: 186 },
      { cx1: 229, cy1: 214, cx2: 223, cy2: 252, x: 219, y: 272 },
      { cx1: 225, cy1: 251, cx2: 240, cy2: 224, x: 257, y: 223 },
      { cx1: 271, cy1: 222, cx2: 273, cy2: 235, x: 269, y: 255 },
      { cx1: 266, cy1: 268, cx2: 272, cy2: 276, x: 285, y: 273 },
      { cx1: 296, cy1: 270, cx2: 307, cy2: 262, x: 318, y: 250 },
      // e
      { cx1: 334, cy1: 238, cx2: 351, cy2: 230, x: 350, y: 221 },
      { cx1: 349, cy1: 213, cx2: 333, cy2: 214, x: 325, y: 226 },
      { cx1: 316, cy1: 240, cx2: 320, cy2: 266, x: 338, y: 272 },
      { cx1: 353, cy1: 276, cx2: 370, cy2: 266, x: 384, y: 246 },
      // 第一个 s
      { cx1: 393, cy1: 234, cx2: 401, cy2: 222, x: 406, y: 217 },
      { cx1: 410, cy1: 214, cx2: 415, cy2: 224, x: 419, y: 238 },
      { cx1: 423, cy1: 254, cx2: 415, cy2: 272, x: 398, y: 274 },
      { cx1: 389, cy1: 275, cx2: 382, cy2: 271, x: 383, y: 266 },
      { cx1: 385, cy1: 269, cx2: 396, cy2: 275, x: 410, y: 272 },
      { cx1: 422, cy1: 270, cx2: 432, cy2: 261, x: 442, y: 246 },
      // 第二个 s 与轻盈上扬收锋
      { cx1: 451, cy1: 234, cx2: 459, cy2: 222, x: 464, y: 217 },
      { cx1: 468, cy1: 214, cx2: 473, cy2: 224, x: 477, y: 238 },
      { cx1: 481, cy1: 254, cx2: 473, cy2: 272, x: 456, y: 274 },
      { cx1: 447, cy1: 275, cx2: 440, cy2: 271, x: 441, y: 266 },
      { cx1: 443, cy1: 269, cx2: 454, cy2: 275, x: 470, y: 272 },
      { cx1: 486, cy1: 269, cx2: 502, cy2: 259, x: 516, y: 243 }
    ]
  }
];

export function smoothstep(edge0: number, edge1: number, x: number): number {
  const span = edge1 - edge0;
  if (Math.abs(span) < 1e-9) {
    return x >= edge1 ? 1.0 : 0.0;
  }
  const t = Math.max(0.0, Math.min(1.0, (x - edge0) / span));
  return t * t * (3.0 - 2.0 * t);
}

/**
 * Apple 手写缓动曲线：起笔轻缓、中段流畅匀速滑行、收锋柔和减速
 */
export function appleHandwritingEase(t: number): number {
  const clamped = Math.max(0.0, Math.min(1.0, t));
  const smooth = clamped * clamped * (3.0 - 2.0 * clamped);
  return smooth * 0.65 + clamped * 0.35;
}

/**
 * 一次性预采样全部贝塞尔笔画为等参数高精度点列并累计弧长
 */
export function sampleHandwritingStrokes(stepsPerSegment: number = 22): SampledHandwritingStroke[] {
  const safeSteps = Math.max(4, Math.floor(stepsPerSegment));
  const result: SampledHandwritingStroke[] = [];

  for (let sIdx = 0; sIdx < ATELIER_CHESS_STROKES.length; sIdx++) {
    const spec = ATELIER_CHESS_STROKES[sIdx];
    const pts: SampledStrokePoint[] = [];
    let curX = spec.startX;
    let curY = spec.startY;
    let totalLen = 0.0;

    for (let segIdx = 0; segIdx < spec.segments.length; segIdx++) {
      const seg = spec.segments[segIdx];
      for (let i = 0; i <= safeSteps; i++) {
        if (i === 0 && pts.length > 0) {
          continue;
        }
        const t = i / safeSteps;
        const mt = 1.0 - t;
        const mt2 = mt * mt;
        const t2 = t * t;

        const x = mt2 * mt * curX + 3.0 * mt2 * t * seg.cx1 + 3.0 * mt * t2 * seg.cx2 + t2 * t * seg.x;
        const y = mt2 * mt * curY + 3.0 * mt2 * t * seg.cy1 + 3.0 * mt * t2 * seg.cy2 + t2 * t * seg.y;
        const dx = 3.0 * mt2 * (seg.cx1 - curX) + 6.0 * mt * t * (seg.cx2 - seg.cx1) + 3.0 * t2 * (seg.x - seg.cx2);
        const dy = 3.0 * mt2 * (seg.cy1 - curY) + 6.0 * mt * t * (seg.cy2 - seg.cy1) + 3.0 * t2 * (seg.y - seg.cy2);

        if (pts.length > 0) {
          const prev = pts[pts.length - 1];
          totalLen += Math.hypot(x - prev.x, y - prev.y);
        }
        const mag = Math.hypot(dx, dy) + 1e-6;
        pts.push({
          x: x,
          y: y,
          arcLen: totalLen,
          downFactor: dy / mag
        });
      }
      curX = seg.x;
      curY = seg.y;
    }

    result.push({
      name: spec.name,
      weight: spec.weight,
      isDot: spec.isDot,
      windowStart: spec.windowStart,
      windowEnd: spec.windowEnd,
      totalLength: totalLen,
      points: pts
    });
  }

  return result;
}

/**
 * 计算单笔在全局进度 [0, 1] 下的局部缓动书写进度 [0, 1]
 */
export function computeStrokeLocalProgress(stroke: SampledHandwritingStroke, globalProgress: number): number {
  if (globalProgress <= stroke.windowStart) {
    return 0.0;
  }
  if (globalProgress >= stroke.windowEnd) {
    return 1.0;
  }
  const span = Math.max(1e-6, stroke.windowEnd - stroke.windowStart);
  const raw = (globalProgress - stroke.windowStart) / span;
  return appleHandwritingEase(raw);
}

/**
 * 计算采样点处的自然书法线宽（下行顿笔微粗、上行提笔微轻、起笔收锋及活动笔尖柔和渐细）
 */
export function computeCalligraphicWidth(
  point: SampledStrokePoint,
  stroke: SampledHandwritingStroke,
  baseLineWidth: number,
  activeMaxArc: number,
  isWritingActive: boolean
): number {
  if (stroke.isDot) {
    return baseLineWidth * 1.15;
  }
  const safeTotal = Math.max(1e-6, stroke.totalLength);
  const u = point.arcLen / safeTotal;
  const taperIn = 0.62 + 0.38 * smoothstep(0.0, 0.04, u);
  const taperOut = 0.50 + 0.50 * smoothstep(0.0, 0.055, 1.0 - u);
  let nibTaper = 1.0;
  if (isWritingActive) {
    const nibDist = Math.max(0.0, activeMaxArc - point.arcLen) / safeTotal;
    nibTaper = 0.72 + 0.28 * smoothstep(0.0, 0.028, nibDist);
  }
  const calligraphy = 1.0 + 0.16 * point.downFactor;
  return baseLineWidth * stroke.weight * calligraphy * Math.min(taperIn, taperOut, nibTaper);
}
