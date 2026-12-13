/**
 * Atelier Chess 双主题设计系统（素影浅色 × 影金暗色）
 * - light（素影 Sunlit Atelier）：沉浸建筑摄影美学——日光石灰华实拍舞台 + 唯一采样松柏青强调色 + 三层高透光学液态玻璃
 * - dark（影金 Midnight Gold）：Cinematic 电影暗场与暖金流光，深邃克制、沉浸高级
 */
import { uiMaterial } from '@kit.ArkUI';

export type ThemeMode = 'light' | 'dark';
export type ThemePreference = 'system' | 'light' | 'dark';
export type BoardSkinId = 'atelier' | 'walnut' | 'travertine' | 'jade' | 'ocean';
export type PieceSkinId = 'atelier' | 'staunton' | 'imperial' | 'minimal';

export interface BoardSkinPalette {
  boardLight: string;
  boardDark: string;
  boardFrameBg: string;
  coordOnLight: string;
  coordOnDark: string;
  grainTint: string;
}

export interface BoardSkinPreset {
  id: BoardSkinId;
  label: string;
  subtitle: string;
  swatchLight: string;
  swatchDark: string;
}

export interface PieceSkinPalette {
  whiteFill: string;
  whiteStroke: string;
  whiteAccent: string;
  whiteCrown: string;
  blackFill: string;
  blackRim: string;
  blackAccent: string;
  blackCrown: string;
}

export interface PieceSkinPreset {
  id: PieceSkinId;
  label: string;
  subtitle: string;
  previewGlyph: string;
}

export const BOARD_SKIN_PRESETS: BoardSkinPreset[] = [
  { id: 'atelier', label: '原色', subtitle: '跟随主题', swatchLight: '#FAF9F5', swatchDark: '#CDD3CB' },
  { id: 'walnut', label: '胡桃木', subtitle: '古典实木', swatchLight: '#F3E5C8', swatchDark: '#9A6B46' },
  { id: 'travertine', label: '石灰华', subtitle: '罗马洞石', swatchLight: '#F7F2E7', swatchDark: '#C6B7A3' },
  { id: 'jade', label: '松烟玉', subtitle: '东方青瓷', swatchLight: '#F1F7F4', swatchDark: '#9BBBAE' },
  { id: 'ocean', label: '冰海珀', subtitle: '极地蓝雾', swatchLight: '#F2F6FA', swatchDark: '#B4C7DC' }
];

export const PIECE_SKIN_PRESETS: PieceSkinPreset[] = [
  { id: 'atelier', label: '格弈雕塑', subtitle: '默认几何浮雕', previewGlyph: '♕' },
  { id: 'staunton', label: '斯汤顿', subtitle: '经典锦标赛', previewGlyph: '♔' },
  { id: 'imperial', label: '鎏金黑曜', subtitle: '象牙与 24K 金', previewGlyph: '♛' },
  { id: 'minimal', label: '包豪斯', subtitle: '现代建筑极简', previewGlyph: '▲' }
];

export function resolveBoardSkinColors(skinId: BoardSkinId, theme: AtelierThemeColors): BoardSkinPalette {
  if (skinId === 'walnut') {
    if (theme.isDark) {
      return {
        boardLight: '#5C422E',
        boardDark: '#2B1D14',
        boardFrameBg: '#1C130D',
        coordOnLight: 'rgba(243, 228, 204, 0.56)',
        coordOnDark: 'rgba(212, 184, 152, 0.50)',
        grainTint: 'rgba(255, 228, 192, 0.045)'
      };
    }
    return {
      boardLight: '#F3E5C8',
      boardDark: '#9A6B46',
      boardFrameBg: 'rgba(136, 94, 60, 0.36)',
      coordOnLight: 'rgba(104, 68, 40, 0.66)',
      coordOnDark: 'rgba(250, 238, 214, 0.78)',
      grainTint: 'rgba(72, 42, 18, 0.055)'
    };
  }
  if (skinId === 'travertine') {
    if (theme.isDark) {
      return {
        boardLight: '#3E3830',
        boardDark: '#1F1C18',
        boardFrameBg: '#171512',
        coordOnLight: 'rgba(240, 232, 218, 0.48)',
        coordOnDark: 'rgba(176, 164, 148, 0.48)',
        grainTint: 'rgba(255, 244, 226, 0.04)'
      };
    }
    return {
      boardLight: '#F7F2E7',
      boardDark: '#C6B7A3',
      boardFrameBg: 'rgba(245, 238, 226, 0.74)',
      coordOnLight: 'rgba(84, 72, 58, 0.56)',
      coordOnDark: 'rgba(56, 48, 38, 0.58)',
      grainTint: 'rgba(92, 76, 56, 0.045)'
    };
  }
  if (skinId === 'jade') {
    if (theme.isDark) {
      return {
        boardLight: '#233B34',
        boardDark: '#101F1B',
        boardFrameBg: '#0C1714',
        coordOnLight: 'rgba(218, 238, 230, 0.48)',
        coordOnDark: 'rgba(146, 184, 170, 0.48)',
        grainTint: ''
      };
    }
    return {
      boardLight: '#F1F7F4',
      boardDark: '#9BBBAE',
      boardFrameBg: 'rgba(232, 244, 238, 0.72)',
      coordOnLight: 'rgba(35, 89, 76, 0.54)',
      coordOnDark: 'rgba(24, 62, 52, 0.62)',
      grainTint: ''
    };
  }
  if (skinId === 'ocean') {
    if (theme.isDark) {
      return {
        boardLight: '#27384D',
        boardDark: '#121C29',
        boardFrameBg: '#0E1520',
        coordOnLight: 'rgba(224, 236, 248, 0.48)',
        coordOnDark: 'rgba(148, 172, 198, 0.48)',
        grainTint: ''
      };
    }
    return {
      boardLight: '#F2F6FA',
      boardDark: '#B4C7DC',
      boardFrameBg: 'rgba(236, 244, 252, 0.72)',
      coordOnLight: 'rgba(42, 68, 96, 0.52)',
      coordOnDark: 'rgba(30, 52, 76, 0.58)',
      grainTint: ''
    };
  }
  return {
    boardLight: theme.boardLight,
    boardDark: theme.boardDark,
    boardFrameBg: theme.boardFrameBg,
    coordOnLight: theme.coordOnLight,
    coordOnDark: theme.coordOnDark,
    grainTint: ''
  };
}

export function resolvePieceSkinPalette(skinId: PieceSkinId, theme: AtelierThemeColors): PieceSkinPalette {
  if (skinId === 'staunton') {
    return {
      whiteFill: '#FFFDF5',
      whiteStroke: '#2A211B',
      whiteAccent: '#B59B76',
      whiteCrown: '#8C6239',
      blackFill: '#231D19',
      blackRim: 'rgba(240, 226, 204, 0.62)',
      blackAccent: '#C9B190',
      blackCrown: '#E2C69B'
    };
  }
  if (skinId === 'imperial') {
    return {
      whiteFill: '#FCF8EE',
      whiteStroke: '#7A5B1F',
      whiteAccent: '#D4A84B',
      whiteCrown: '#C5932C',
      blackFill: '#0D1017',
      blackRim: '#E5C168',
      blackAccent: '#D4AF57',
      blackCrown: '#F5D67B'
    };
  }
  if (skinId === 'minimal') {
    return {
      whiteFill: theme.isDark ? '#F5F2EB' : '#FFFFFF',
      whiteStroke: theme.isDark ? '#121620' : '#1E2421',
      whiteAccent: theme.accent,
      whiteCrown: theme.accent,
      blackFill: theme.isDark ? '#151B29' : '#1D221F',
      blackRim: theme.isDark ? 'rgba(243, 239, 232, 0.58)' : 'rgba(240, 242, 238, 0.50)',
      blackAccent: theme.isDark ? '#E4C063' : '#8FB3A5',
      blackCrown: theme.isDark ? '#E4C063' : '#9EC2B5'
    };
  }
  return {
    whiteFill: theme.pieceWhiteFill,
    whiteStroke: theme.pieceWhiteStroke,
    whiteAccent: theme.pieceWhiteAccent,
    whiteCrown: theme.pieceWhiteCrown,
    blackFill: theme.pieceBlackFill,
    blackRim: theme.pieceBlackRim,
    blackAccent: theme.pieceBlackAccent,
    blackCrown: theme.pieceBlackCrown
  };
}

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
 * 浅色主题：素影（Sunlit Atelier — 晨曦珍珠雾海与玉青丝绸浪涛 × 深松柏青单一强调色）
 */
export const LIGHT_THEME: AtelierThemeColors = {
  mode: 'light',
  isDark: false,

  canvasBg: '#E5ECE8',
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

  // 浅色三层光学晶透液态玻璃：极低微透底 + 水润低模糊 + 锐利双边镜面高光，通透如水
  glassClearFill: 'rgba(255, 255, 255, 0.04)',
  glassClearPressed: 'rgba(255, 255, 255, 0.16)',
  glassDockFill: 'rgba(255, 255, 255, 0.05)',
  glassSheetFill: 'rgba(250, 249, 246, 0.42)',
  glassGradTop: 'rgba(255, 255, 255, 0.22)',
  glassGradUpper: 'rgba(255, 255, 255, 0.02)',
  glassGradMid: 'rgba(255, 255, 255, 0.0)',
  glassGradLower: 'rgba(255, 255, 255, 0.01)',
  glassGradBottom: 'rgba(255, 255, 255, 0.14)',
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
    return isDark ? 15 : 13;
  }
  return isDark ? 6 : 3.5;
}

export function glassSaturation(theme: AtelierThemeColors): number {
  return theme.isDark ? 2.05 : 1.9;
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

let cachedImmersiveSupported: boolean | undefined = undefined;
const immersiveMaterialCache: Map<string, uiMaterial.ImmersiveMaterial> = new Map<string, uiMaterial.ImmersiveMaterial>();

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
    if (cachedImmersiveSupported === undefined) {
      cachedImmersiveSupported = uiMaterial.isImmersiveMaterialSupported();
    }
    if (cachedImmersiveSupported) {
      const cacheKey = `${style}_${interactive ? '1' : '0'}_${theme.glassLightFeedback}`;
      let mat = immersiveMaterialCache.get(cacheKey);
      if (!mat) {
        mat = new uiMaterial.ImmersiveMaterial({
          style: style,
          colorInvert: false,
          applyShadow: false,
          interactive: interactive,
          lightEffect: {
            color: theme.glassLightFeedback
          }
        });
        immersiveMaterialCache.set(cacheKey, mat);
      }
      return mat;
    }
  } catch (_err) {
    cachedImmersiveSupported = false;
  }
  return undefined;
}
