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
  glassGradMid: string;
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

  canvasBg: '#3687DC',
  heroTitleColor: '#ECF9FF',
  heroSubtitleColor: 'rgba(232, 247, 255, 0.88)',
  heroTagColor: '#B8F3FF',
  inkPrimary: '#0E2440',
  inkMuted: '#42648A',
  inkSubtle: 'rgba(54, 86, 124, 0.65)',

  accent: '#1E6EEB',
  accentBright: '#3988FA',
  accentDeep: '#1550B8',
  accentTextOnFill: '#FFFFFF',
  accentGlow: 'rgba(24, 96, 214, 0.34)',
  accentSoftFill: 'rgba(30, 110, 235, 0.14)',
  accentSoftBorder: 'rgba(30, 110, 235, 0.34)',

  boardLight: '#F8FCFF',
  boardDark: '#B3D1EE',
  boardFrameBg: 'rgba(255, 255, 255, 0.90)',
  boardRimTop: 'rgba(255, 255, 255, 0.98)',
  boardRimBottom: 'rgba(40, 118, 226, 0.28)',
  boardRimSide: 'rgba(255, 255, 255, 0.82)',
  boardShadow: 'rgba(18, 60, 128, 0.18)',
  boardSelected: 'rgba(30, 110, 235, 0.34)',
  boardLastFrom: 'rgba(30, 110, 235, 0.14)',
  boardLastTo: 'rgba(30, 110, 235, 0.27)',
  boardLastRim: 'rgba(30, 110, 235, 0.58)',
  boardLegalDot: 'rgba(21, 80, 184, 0.78)',
  boardHintArrow: 'rgba(21, 80, 184, 0.84)',
  boardHintHead: '#1550B8',
  coordOnLight: 'rgba(24, 84, 178, 0.56)',
  coordOnDark: 'rgba(14, 36, 64, 0.58)',

  pieceWhiteFill: '#FFFFFF',
  pieceWhiteStroke: '#18345C',
  pieceWhiteAccent: '#6EA8F0',
  pieceWhiteCrown: '#1E6EEB',
  pieceBlackFill: '#152B4A',
  pieceBlackRim: 'rgba(190, 224, 255, 0.56)',
  pieceBlackAccent: '#8BC2F5',
  pieceBlackCrown: '#92D8FF',
  pieceShadowRgb: '14, 42, 86',
  pieceShadowBaseAlpha: 0.20,

  checkStamp: '#E04D5B',

  glassClearFill: 'rgba(255, 255, 255, 0.36)',
  glassClearPressed: 'rgba(255, 255, 255, 0.56)',
  glassDockFill: 'rgba(255, 255, 255, 0.34)',
  glassSheetFill: 'rgba(242, 249, 255, 0.82)',
  glassGradTop: 'rgba(255, 255, 255, 0.62)',
  glassGradMid: 'rgba(255, 255, 255, 0.18)',
  glassGradBottom: 'rgba(202, 232, 255, 0.28)',
  glassRimTop: 'rgba(255, 255, 255, 0.98)',
  glassRimBottom: 'rgba(104, 176, 252, 0.44)',
  glassRimSide: 'rgba(255, 255, 255, 0.78)',
  glassSpecularPeak: 'rgba(255, 255, 255, 1.0)',
  glassShadow: 'rgba(16, 58, 126, 0.18)',
  glassLightFeedback: '#C4F0FF',
  scrimColor: 'rgba(14, 42, 86, 0.26)',

  segmentTrackBg: 'rgba(30, 110, 235, 0.10)',
  segmentTrackBorder: 'rgba(255, 255, 255, 0.76)',
  segmentCompactThumbBg: '#FFFFFF',
  segmentCompactThumbText: '#1550B8',
  chipIdleBg: 'rgba(255, 255, 255, 0.28)',
  chipActiveBg: 'rgba(255, 255, 255, 0.88)',
  chipActiveGradTop: 'rgba(255, 255, 255, 0.98)',
  chipActiveGradBottom: 'rgba(216, 238, 255, 0.78)',
  chipActiveBorderTop: 'rgba(255, 255, 255, 1.0)',
  chipActiveBorderOther: 'rgba(30, 110, 235, 0.44)',
  chipActiveText: '#1550B8',
  chipActiveShadow: 'rgba(30, 110, 235, 0.22)',

  pillGlassBg: 'rgba(255, 255, 255, 0.66)',
  pillGlassPressed: 'rgba(255, 255, 255, 0.90)',
  pillGlassBorder: 'rgba(255, 255, 255, 0.94)',
  pillGlassShadow: 'rgba(16, 58, 126, 0.10)',

  evalTrackBg: 'rgba(14, 36, 64, 0.14)',
  sheetHandleColor: 'rgba(66, 100, 138, 0.30)',
  promoTileBg: 'rgba(255, 255, 255, 0.78)'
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

  glassClearFill: 'rgba(255, 255, 255, 0.06)',
  glassClearPressed: 'rgba(255, 255, 255, 0.15)',
  glassDockFill: 'rgba(255, 255, 255, 0.05)',
  glassSheetFill: 'rgba(20, 24, 33, 0.74)',
  glassGradTop: 'rgba(255, 255, 255, 0.15)',
  glassGradMid: 'rgba(255, 255, 255, 0.02)',
  glassGradBottom: 'rgba(228, 192, 99, 0.06)',
  glassRimTop: 'rgba(255, 255, 255, 0.62)',
  glassRimBottom: 'rgba(228, 192, 99, 0.34)',
  glassRimSide: 'rgba(255, 255, 255, 0.18)',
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
 */
export function buildHarmonyLiquidGlass(
  style: uiMaterial.ImmersiveStyle,
  tintColor: string,
  lightFeedbackColor: string,
  interactive: boolean
): uiMaterial.ImmersiveMaterial | undefined {
  try {
    if (uiMaterial.isImmersiveMaterialSupported()) {
      return new uiMaterial.ImmersiveMaterial({
        style: style,
        materialColor: tintColor,
        colorInvert: false,
        applyShadow: true,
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
