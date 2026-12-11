/**
 * Atelier Chess 双主题设计系统（素影浅色 × 影金暗色）
 * - light（素影 Sunlit Atelier）：沉浸建筑摄影美学——日光石灰华实拍舞台 + 唯一采样松柏青强调色 + 三层高透光学液态玻璃
 * - dark（影金 Midnight Gold）：Cinematic 电影暗场与暖金流光，深邃克制、沉浸高级
 */
import { uiMaterial } from '@kit.ArkUI';

export type ThemeMode = 'light' | 'dark';

export interface AtelierThemeColors {
  mode: ThemeMode;
  isDark: boolean;

  // 背景基底与文字层级
  canvasBg: string;
  heroTitleColor: string;
  heroSubtitleColor: string;
  heroTagColor: string;
  inkPrimary: string;
  inkMuted: string;
  inkSubtle: string;

  // 唯一主强调色与主行动按钮
  accent: string;
  accentBright: string;
  accentDeep: string;
  accentTextOnFill: string;
  accentGlow: string;
  accentSoftFill: string;
  accentSoftBorder: string;

  // 棋盘与棋子
  boardLight: string;
  boardDark: string;
  boardFrameBg: string;
  boardRimTop: string;
  boardRimBottom: string;
  boardRimSide: string;
  boardShadow: string;
  boardSelected: string;
  boardLastFrom: string;
  boardLastTo: string;
  boardLastRim: string;
  boardLegalDot: string;
  boardHintArrow: string;
  boardHintHead: string;
  coordOnLight: string;
  coordOnDark: string;

  pieceWhiteFill: string;
  pieceWhiteStroke: string;
  pieceWhiteAccent: string;
  pieceWhiteCrown: string;
  pieceBlackFill: string;
  pieceBlackRim: string;
  pieceBlackAccent: string;
  pieceBlackCrown: string;
  pieceShadowRgb: string;
  pieceShadowBaseAlpha: number;

  checkStamp: string;

  // 光学液态玻璃表面、内外双折射描边与弹层
  glassClearFill: string;
  glassClearPressed: string;
  glassDockFill: string;
  glassSheetFill: string;
  glassGradTop: string;
  glassGradUpper: string;
  glassGradMid: string;
  glassGradLower: string;
  glassGradBottom: string;
  glassOuterRimTop: string;
  glassOuterRimBottom: string;
  glassOuterRimSide: string;
  glassRimTop: string;
  glassRimBottom: string;
  glassRimSide: string;
  glassSpecularPeak: string;
  glassCausticPeak: string;
  glassShadow: string;
  glassLightFeedback: string;
  scrimColor: string;

  // 滑动分段器与芯片轨道
  segmentTrackBg: string;
  segmentTrackBorder: string;
  segmentCompactThumbBg: string;
  segmentCompactThumbText: string;
  chipIdleBg: string;
  chipActiveBg: string;
  chipActiveGradTop: string;
  chipActiveGradBottom: string;
  chipActiveBorderTop: string;
  chipActiveBorderOther: string;
  chipActiveText: string;
  chipActiveShadow: string;

  // 次级玻璃按钮
  pillGlassBg: string;
  pillGlassPressed: string;
  pillGlassBorder: string;
  pillGlassShadow: string;

  // 顶部栏与胜势条
  evalTrackBg: string;
  sheetHandleColor: string;
  promoTileBg: string;
}

/**
 * 浅色主题：素影（Sunlit Atelier — 日光石灰华画廊摄影 × 深松柏青单一强调色）
 */
export const LIGHT_THEME: AtelierThemeColors = {
  mode: 'light',
  isDark: false,

  canvasBg: '#EAE6DE',
  heroTitleColor: '#1E2320',
  heroSubtitleColor: 'rgba(30, 35, 32, 0.66)',
  heroTagColor: '#23594C',
  inkPrimary: '#1D221F',
  inkMuted: '#575D59',
  inkSubtle: 'rgba(66, 72, 68, 0.56)',

  accent: '#23594C',
  accentBright: '#2F6E5F',
  accentDeep: '#184439',
  accentTextOnFill: '#FFFFFF',
  accentGlow: 'rgba(35, 89, 76, 0.26)',
  accentSoftFill: 'rgba(35, 89, 76, 0.11)',
  accentSoftBorder: 'rgba(35, 89, 76, 0.28)',

  boardLight: '#FAF9F5',
  boardDark: '#CDD3CB',
  boardFrameBg: 'rgba(255, 255, 255, 0.72)',
  boardRimTop: 'rgba(255, 255, 255, 0.96)',
  boardRimBottom: 'rgba(28, 34, 30, 0.18)',
  boardRimSide: 'rgba(255, 255, 255, 0.76)',
  boardShadow: 'rgba(24, 28, 25, 0.18)',
  boardSelected: 'rgba(35, 89, 76, 0.26)',
  boardLastFrom: 'rgba(35, 89, 76, 0.10)',
  boardLastTo: 'rgba(35, 89, 76, 0.20)',
  boardLastRim: 'rgba(35, 89, 76, 0.48)',
  boardLegalDot: 'rgba(35, 89, 76, 0.74)',
  boardHintArrow: 'rgba(35, 89, 76, 0.80)',
  boardHintHead: '#184439',
  coordOnLight: 'rgba(42, 54, 48, 0.46)',
  coordOnDark: 'rgba(29, 34, 31, 0.50)',

  pieceWhiteFill: '#FCFBF8',
  pieceWhiteStroke: '#222824',
  pieceWhiteAccent: '#7C9E93',
  pieceWhiteCrown: '#23594C',
  pieceBlackFill: '#202623',
  pieceBlackRim: 'rgba(236, 238, 232, 0.54)',
  pieceBlackAccent: '#9DB5AC',
  pieceBlackCrown: '#A9C7BC',
  pieceShadowRgb: '22, 26, 23',
  pieceShadowBaseAlpha: 0.20,

  checkStamp: '#C5463E',

  // 浅色三层光学晶透液态玻璃：极低微白底 + 外层微暗全反射轮廓 + 内层纯白镜面高光边 + 底部焦散回光
  glassClearFill: 'rgba(255, 255, 255, 0.14)',
  glassClearPressed: 'rgba(255, 255, 255, 0.30)',
  glassDockFill: 'rgba(255, 255, 255, 0.15)',
  glassSheetFill: 'rgba(250, 249, 246, 0.56)',
  glassGradTop: 'rgba(255, 255, 255, 0.46)',
  glassGradUpper: 'rgba(255, 255, 255, 0.10)',
  glassGradMid: 'rgba(255, 255, 255, 0.0)',
  glassGradLower: 'rgba(255, 255, 255, 0.03)',
  glassGradBottom: 'rgba(255, 255, 255, 0.26)',
  glassOuterRimTop: 'rgba(22, 28, 25, 0.09)',
  glassOuterRimBottom: 'rgba(22, 28, 25, 0.20)',
  glassOuterRimSide: 'rgba(22, 28, 25, 0.13)',
  glassRimTop: 'rgba(255, 255, 255, 0.98)',
  glassRimBottom: 'rgba(255, 255, 255, 0.80)',
  glassRimSide: 'rgba(255, 255, 255, 0.68)',
  glassSpecularPeak: 'rgba(255, 255, 255, 1.0)',
  glassCausticPeak: 'rgba(255, 255, 255, 0.88)',
  glassShadow: 'rgba(22, 28, 25, 0.15)',
  glassLightFeedback: '#F5F7F4',
  scrimColor: 'rgba(20, 24, 22, 0.22)',

  segmentTrackBg: 'rgba(26, 34, 30, 0.07)',
  segmentTrackBorder: 'rgba(255, 255, 255, 0.72)',
  segmentCompactThumbBg: 'rgba(255, 255, 255, 0.92)',
  segmentCompactThumbText: '#184439',
  chipIdleBg: 'rgba(26, 34, 30, 0.05)',
  chipActiveBg: 'rgba(255, 255, 255, 0.86)',
  chipActiveGradTop: 'rgba(255, 255, 255, 0.98)',
  chipActiveGradBottom: 'rgba(242, 245, 242, 0.74)',
  chipActiveBorderTop: 'rgba(255, 255, 255, 1.0)',
  chipActiveBorderOther: 'rgba(35, 89, 76, 0.26)',
  chipActiveText: '#184439',
  chipActiveShadow: 'rgba(22, 30, 26, 0.12)',

  pillGlassBg: 'rgba(255, 255, 255, 0.42)',
  pillGlassPressed: 'rgba(255, 255, 255, 0.66)',
  pillGlassBorder: 'rgba(255, 255, 255, 0.88)',
  pillGlassShadow: 'rgba(22, 28, 25, 0.11)',

  evalTrackBg: 'rgba(26, 34, 30, 0.12)',
  sheetHandleColor: 'rgba(42, 50, 46, 0.28)',
  promoTileBg: 'rgba(255, 255, 255, 0.56)'
};

/**
 * 深色主题：影金（Midnight Gold — Cinematic 电影暗场与暖金极光丝浪）
 */
export const DARK_THEME: AtelierThemeColors = {
  mode: 'dark',
  isDark: true,

  canvasBg: '#05060A',
  heroTitleColor: '#F3EFE8',
  heroSubtitleColor: '#9AA6B8',
  heroTagColor: '#E4C063',
  inkPrimary: '#F3EFE8',
  inkMuted: '#9AA6B8',
  inkSubtle: 'rgba(154, 166, 184, 0.58)',

  accent: '#E4C063',
  accentBright: '#EFCE78',
  accentDeep: '#C9A243',
  accentTextOnFill: '#05060A',
  accentGlow: 'rgba(228, 192, 99, 0.28)',
  accentSoftFill: 'rgba(228, 192, 99, 0.16)',
  accentSoftBorder: 'rgba(228, 192, 99, 0.44)',

  boardLight: '#2B3343',
  boardDark: '#141925',
  boardFrameBg: '#141821',
  boardRimTop: 'rgba(243, 239, 232, 0.30)',
  boardRimBottom: 'rgba(228, 192, 99, 0.20)',
  boardRimSide: 'rgba(243, 239, 232, 0.12)',
  boardShadow: 'rgba(0, 0, 0, 0.62)',
  boardSelected: 'rgba(228, 192, 99, 0.34)',
  boardLastFrom: 'rgba(228, 192, 99, 0.13)',
  boardLastTo: 'rgba(228, 192, 99, 0.25)',
  boardLastRim: 'rgba(228, 192, 99, 0.54)',
  boardLegalDot: 'rgba(228, 192, 99, 0.86)',
  boardHintArrow: 'rgba(228, 192, 99, 0.86)',
  boardHintHead: '#E4C063',
  coordOnLight: 'rgba(243, 239, 232, 0.44)',
  coordOnDark: 'rgba(154, 166, 184, 0.44)',

  pieceWhiteFill: '#F3EFE8',
  pieceWhiteStroke: '#090C14',
  pieceWhiteAccent: '#CFA94E',
  pieceWhiteCrown: '#E4C063',
  pieceBlackFill: '#111724',
  pieceBlackRim: 'rgba(243, 239, 232, 0.42)',
  pieceBlackAccent: '#AAB6C8',
  pieceBlackCrown: '#E4C063',
  pieceShadowRgb: '0, 0, 0',
  pieceShadowBaseAlpha: 0.36,

  checkStamp: '#E05A5A',

  glassClearFill: 'rgba(255, 255, 255, 0.018)',
  glassClearPressed: 'rgba(255, 255, 255, 0.09)',
  glassDockFill: 'rgba(255, 255, 255, 0.022)',
  glassSheetFill: 'rgba(14, 19, 30, 0.44)',
  glassGradTop: 'rgba(255, 255, 255, 0.15)',
  glassGradUpper: 'rgba(255, 255, 255, 0.02)',
  glassGradMid: 'rgba(255, 255, 255, 0.0)',
  glassGradLower: 'rgba(228, 192, 99, 0.01)',
  glassGradBottom: 'rgba(228, 192, 99, 0.08)',
  glassOuterRimTop: 'rgba(0, 0, 0, 0.25)',
  glassOuterRimBottom: 'rgba(0, 0, 0, 0.40)',
  glassOuterRimSide: 'rgba(0, 0, 0, 0.28)',
  glassRimTop: 'rgba(255, 255, 255, 0.78)',
  glassRimBottom: 'rgba(228, 192, 99, 0.46)',
  glassRimSide: 'rgba(255, 255, 255, 0.22)',
  glassSpecularPeak: 'rgba(255, 255, 255, 0.90)',
  glassCausticPeak: 'rgba(228, 192, 99, 0.52)',
  glassShadow: 'rgba(0, 0, 0, 0.50)',
  glassLightFeedback: '#EFCE78',
  scrimColor: 'rgba(5, 6, 10, 0.54)',

  segmentTrackBg: 'rgba(255, 255, 255, 0.06)',
  segmentTrackBorder: 'rgba(255, 255, 255, 0.12)',
  segmentCompactThumbBg: '#F3EFE8',
  segmentCompactThumbText: '#05060A',
  chipIdleBg: 'rgba(255, 255, 255, 0.04)',
  chipActiveBg: 'rgba(228, 192, 99, 0.18)',
  chipActiveGradTop: 'rgba(255, 255, 255, 0.16)',
  chipActiveGradBottom: 'rgba(228, 192, 99, 0.10)',
  chipActiveBorderTop: 'rgba(239, 206, 120, 0.85)',
  chipActiveBorderOther: 'rgba(228, 192, 99, 0.55)',
  chipActiveText: '#E4C063',
  chipActiveShadow: 'rgba(228, 192, 99, 0.24)',

  pillGlassBg: 'rgba(255, 255, 255, 0.09)',
  pillGlassPressed: 'rgba(255, 255, 255, 0.18)',
  pillGlassBorder: 'rgba(255, 255, 255, 0.24)',
  pillGlassShadow: 'rgba(0, 0, 0, 0.22)',

  evalTrackBg: 'rgba(154, 166, 184, 0.22)',
  sheetHandleColor: 'rgba(243, 239, 232, 0.28)',
  promoTileBg: 'rgba(255, 255, 255, 0.08)'
};

export function getAtelierTheme(mode: ThemeMode): AtelierThemeColors {
  return mode === 'dark' ? DARK_THEME : LIGHT_THEME;
}

/**
 * 光学液态玻璃斜向菲涅尔透镜高光：极窄左上入射光 + 中部完全晶莹通透 + 底部折射焦散回光
 */
export function glassLensStops(theme: AtelierThemeColors): [ResourceColor, number][] {
  return [
    [theme.glassGradTop, 0.0],
    [theme.glassGradUpper, 0.15],
    [theme.glassGradMid, 0.46],
    [theme.glassGradLower, 0.82],
    [theme.glassGradBottom, 1.0]
  ];
}

/**
 * 统一光学折射参数：
 * - 浅色模式在实拍石灰华光影之上采用低半径（9）+ 主动提亮（1.10），让玻璃比背景石材更透亮闪耀
 * - 深色模式维持通透暗场折射（7）+ 高饱和（2.05）
 */
export function glassBlurRadius(isSheet: boolean, isDark: boolean = false): number {
  if (isSheet) {
    return isDark ? 16 : 18;
  }
  return isDark ? 7 : 9;
}

export function glassSaturation(theme: AtelierThemeColors): number {
  return theme.isDark ? 2.05 : 1.65;
}

export function glassBrightness(theme: AtelierThemeColors): number {
  return theme.isDark ? 1.12 : 1.10;
}

export class AtelierMetrics {
  static readonly CARD_RADIUS: number = 16;
  static readonly BOARD_RADIUS: number = 16;
  static readonly PILL_RADIUS: number = 999;
  static readonly SHEET_RADIUS: number = 28;

  static readonly GLASS_PRESS_MS: number = 100;
  static readonly GLASS_SPRING_MS: number = 400;
  static readonly CTA_TRANSITION_MS: number = 280;
}

/**
 * 构建鸿蒙 API 26 原生沉静光感液态玻璃材质（ImmersiveMaterial）
 * - 深色主题启用原生 ImmersiveMaterial（暗场下光学通透且带交互形变与光感反馈）
 * - 浅色主题改由独立三层硬件 backgroundEffect + 内外双折射描边渲染，彻底规避系统浅色材质偏雾白的问题
 */
export function buildHarmonyLiquidGlass(
  style: uiMaterial.ImmersiveStyle,
  theme: AtelierThemeColors,
  interactive: boolean
): uiMaterial.ImmersiveMaterial | undefined {
  if (!theme.isDark) {
    return undefined;
  }
  try {
    if (uiMaterial.isImmersiveMaterialSupported()) {
      return new uiMaterial.ImmersiveMaterial({
        style: style,
        colorInvert: false,
        applyShadow: false,
        interactive: interactive,
        lightEffect: {
          color: theme.glassLightFeedback
        }
      });
    }
  } catch (_err) {
    // 模拟器或不支持沉浸材质的设备自动回退至 backgroundEffect
  }
  return undefined;
}
