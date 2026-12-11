/**
 * Atelier Chess 双主题设计系统（晴澜浅色 × 影金暗色）
 * - light（晴澜 Cerulean Silk）：灵感源自鸿蒙标志性蔚蓝/冰青/浅薰衣草流动丝绸海浪，清新通透、晶莹明亮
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

  // 主强调色与按钮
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

  // 液态玻璃表面、高光与弹层
  glassClearFill: string;
  glassClearPressed: string;
  glassDockFill: string;
  glassSheetFill: string;
  glassGradTop: string;
  glassGradUpper: string;
  glassGradMid: string;
  glassGradLower: string;
  glassGradBottom: string;
  glassRimTop: string;
  glassRimBottom: string;
  glassRimSide: string;
  glassSpecularPeak: string;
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
 * 浅色主题：晴澜（Cerulean Silk — 蔚蓝、冰青、柔紫流动丝绸海浪）
 */
export const LIGHT_THEME: AtelierThemeColors = {
  mode: 'light',
  isDark: false,

  canvasBg: '#F7FAFF',
  heroTitleColor: '#0C2344',
  heroSubtitleColor: 'rgba(20, 52, 96, 0.60)',
  heroTagColor: '#3684F6',
  inkPrimary: '#0E2647',
  inkMuted: '#587498',
  inkSubtle: 'rgba(78, 108, 148, 0.54)',

  accent: '#3684F6',
  accentBright: '#64AAFF',
  accentDeep: '#2164D6',
  accentTextOnFill: '#FFFFFF',
  accentGlow: 'rgba(54, 132, 246, 0.25)',
  accentSoftFill: 'rgba(54, 132, 246, 0.08)',
  accentSoftBorder: 'rgba(54, 132, 246, 0.22)',

  boardLight: '#FFFFFF',
  boardDark: '#D8E7F9',
  boardFrameBg: 'rgba(255, 255, 255, 0.88)',
  boardRimTop: 'rgba(255, 255, 255, 1.0)',
  boardRimBottom: 'rgba(130, 178, 242, 0.30)',
  boardRimSide: 'rgba(255, 255, 255, 0.90)',
  boardShadow: 'rgba(38, 88, 160, 0.13)',
  boardSelected: 'rgba(60, 142, 242, 0.28)',
  boardLastFrom: 'rgba(60, 142, 242, 0.11)',
  boardLastTo: 'rgba(60, 142, 242, 0.22)',
  boardLastRim: 'rgba(60, 142, 242, 0.48)',
  boardLegalDot: 'rgba(42, 118, 220, 0.70)',
  boardHintArrow: 'rgba(42, 118, 220, 0.76)',
  boardHintHead: '#2A76DC',
  coordOnLight: 'rgba(56, 114, 188, 0.50)',
  coordOnDark: 'rgba(23, 53, 87, 0.52)',

  pieceWhiteFill: '#FFFFFF',
  pieceWhiteStroke: '#244670',
  pieceWhiteAccent: '#84B8F6',
  pieceWhiteCrown: '#3C8EF2',
  pieceBlackFill: '#1E385C',
  pieceBlackRim: 'rgba(204, 232, 255, 0.58)',
  pieceBlackAccent: '#9CCCF8',
  pieceBlackCrown: '#A8E2FF',
  pieceShadowRgb: '26, 68, 124',
  pieceShadowBaseAlpha: 0.16,

  checkStamp: '#E04D5B',

  glassClearFill: 'rgba(255, 255, 255, 0.03)',
  glassClearPressed: 'rgba(255, 255, 255, 0.16)',
  glassDockFill: 'rgba(255, 255, 255, 0.04)',
  glassSheetFill: 'rgba(252, 254, 255, 0.36)',
  glassGradTop: 'rgba(255, 255, 255, 0.28)',
  glassGradUpper: 'rgba(255, 255, 255, 0.04)',
  glassGradMid: 'rgba(255, 255, 255, 0.0)',
  glassGradLower: 'rgba(236, 246, 255, 0.02)',
  glassGradBottom: 'rgba(255, 255, 255, 0.18)',
  glassRimTop: 'rgba(255, 255, 255, 1.0)',
  glassRimBottom: 'rgba(255, 255, 255, 0.76)',
  glassRimSide: 'rgba(255, 255, 255, 0.50)',
  glassSpecularPeak: 'rgba(255, 255, 255, 1.0)',
  glassShadow: 'rgba(38, 92, 168, 0.09)',
  glassLightFeedback: '#ECF7FF',
  scrimColor: 'rgba(18, 46, 94, 0.12)',

  segmentTrackBg: 'rgba(30, 80, 150, 0.05)',
  segmentTrackBorder: 'rgba(255, 255, 255, 0.86)',
  segmentCompactThumbBg: 'rgba(255, 255, 255, 0.94)',
  segmentCompactThumbText: '#2468D8',
  chipIdleBg: 'rgba(30, 80, 150, 0.04)',
  chipActiveBg: 'rgba(255, 255, 255, 0.80)',
  chipActiveGradTop: 'rgba(255, 255, 255, 0.98)',
  chipActiveGradBottom: 'rgba(236, 246, 255, 0.66)',
  chipActiveBorderTop: 'rgba(255, 255, 255, 1.0)',
  chipActiveBorderOther: 'rgba(96, 160, 240, 0.30)',
  chipActiveText: '#2468D8',
  chipActiveShadow: 'rgba(58, 134, 244, 0.16)',

  pillGlassBg: 'rgba(255, 255, 255, 0.40)',
  pillGlassPressed: 'rgba(255, 255, 255, 0.64)',
  pillGlassBorder: 'rgba(255, 255, 255, 0.95)',
  pillGlassShadow: 'rgba(40, 96, 170, 0.08)',

  evalTrackBg: 'rgba(30, 80, 150, 0.10)',
  sheetHandleColor: 'rgba(80, 112, 152, 0.26)',
  promoTileBg: 'rgba(255, 255, 255, 0.52)'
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
  glassSheetFill: 'rgba(14, 19, 30, 0.42)',
  glassGradTop: 'rgba(255, 255, 255, 0.15)',
  glassGradUpper: 'rgba(255, 255, 255, 0.02)',
  glassGradMid: 'rgba(255, 255, 255, 0.0)',
  glassGradLower: 'rgba(228, 192, 99, 0.01)',
  glassGradBottom: 'rgba(228, 192, 99, 0.08)',
  glassRimTop: 'rgba(255, 255, 255, 0.78)',
  glassRimBottom: 'rgba(228, 192, 99, 0.46)',
  glassRimSide: 'rgba(255, 255, 255, 0.22)',
  glassSpecularPeak: 'rgba(255, 255, 255, 0.88)',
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
 * 光学液态玻璃菲涅尔折射渐变：仅在极窄上下边缘呈现镜面反光与底部焦散回光，中间 75% 完全晶莹通透
 */
export function glassLensStops(theme: AtelierThemeColors): [ResourceColor, number][] {
  return [
    [theme.glassGradTop, 0.0],
    [theme.glassGradUpper, 0.10],
    [theme.glassGradMid, 0.45],
    [theme.glassGradLower, 0.86],
    [theme.glassGradBottom, 1.0]
  ];
}

/**
 * 统一的高通透光学折射参数：超低模糊半径清晰透出底层流动海浪与色彩，高饱和 + 微提亮增强水晶质感
 */
export function glassBlurRadius(isSheet: boolean): number {
  return isSheet ? 16 : 7;
}

export function glassBrightness(theme: AtelierThemeColors): number {
  return theme.isDark ? 1.12 : 1.07;
}

export const GLASS_SATURATION: number = 2.05;

export class AtelierMetrics {
  static readonly CARD_RADIUS: number = 16;
  static readonly BOARD_RADIUS: number = 18;
  static readonly PILL_RADIUS: number = 999;
  static readonly SHEET_RADIUS: number = 28;

  static readonly GLASS_PRESS_MS: number = 100;
  static readonly GLASS_SPRING_MS: number = 400;
  static readonly CTA_TRANSITION_MS: number = 280;
}

/**
 * 构建鸿蒙 API 26 原生沉静光感液态玻璃材质（ImmersiveMaterial）
 * 注：不传入 materialColor（保持 undefined）避免叠混雾白纯色，呈现最通透的原生光学玻璃折射；
 * applyShadow=false 交由组件自定义通透微蓝/暖金环境阴影承托，避免浅色主题底部发灰。
 */
export function buildHarmonyLiquidGlass(
  style: uiMaterial.ImmersiveStyle,
  _tintColor: string,
  lightFeedbackColor: string,
  interactive: boolean
): uiMaterial.ImmersiveMaterial | undefined {
  try {
    if (uiMaterial.isImmersiveMaterialSupported()) {
      return new uiMaterial.ImmersiveMaterial({
        style: style,
        colorInvert: false,
        applyShadow: false,
        interactive: interactive,
        lightEffect: {
          color: lightFeedbackColor
        }
      });
    }
  } catch (_err) {
    // 模拟器或不支持沉浸材质的设备自动使用多层晶透 backgroundEffect 渲染
  }
  return undefined;
}
