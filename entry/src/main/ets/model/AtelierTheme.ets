/**
 * Atelier Chess 电影暗场 × 鸿蒙液态玻璃设计系统令牌
 * 严格遵循 Cinematic 配色规范（#05060a / #141821 / #f3efe8 / #e4c063 / #9aa6b8）
 * 配合高通透、强曲面高光与真实背景折射的液态玻璃材质层。
 */
import { uiMaterial } from '@kit.ArkUI';

export class AtelierPalette {
  // Cinematic 核心五色
  static readonly FILM_BLACK: string = '#05060A';
  static readonly CARD_DARK: string = '#141821';
  static readonly CARD_ELEVATED: string = '#1B2130';
  static readonly WARM_WHITE: string = '#F3EFE8';
  static readonly WARM_GOLD: string = '#E4C063';
  static readonly WARM_GOLD_BRIGHT: string = '#EFCE78';
  static readonly SILVER: string = '#9AA6B8';
  static readonly SILVER_DIM: string = 'rgba(154, 166, 184, 0.56)';

  // 棋盘电影暗场柔和板岩配色（低刺眼、高质感、凸显棋子立体轮廓）
  static readonly BOARD_LIGHT: string = '#2B3343';
  static readonly BOARD_DARK: string = '#141925';
  static readonly BOARD_FRAME_RIM: string = 'rgba(243, 239, 232, 0.16)';
  static readonly BOARD_SELECTED: string = 'rgba(228, 192, 99, 0.34)';
  static readonly BOARD_LAST_FROM: string = 'rgba(228, 192, 99, 0.13)';
  static readonly BOARD_LAST_TO: string = 'rgba(228, 192, 99, 0.24)';
  static readonly BOARD_LEGAL_DOT: string = 'rgba(228, 192, 99, 0.86)';
  static readonly BOARD_HINT_ARROW: string = 'rgba(228, 192, 99, 0.86)';

  // 雕塑感白象牙 / 黑曜石棋子配色
  static readonly PIECE_WHITE_FILL: string = '#F3EFE8';
  static readonly PIECE_WHITE_STROKE: string = '#090C14';
  static readonly PIECE_WHITE_ACCENT: string = '#CFA94E';
  static readonly PIECE_BLACK_FILL: string = '#111724';
  static readonly PIECE_BLACK_STROKE: string = '#020306';
  static readonly PIECE_BLACK_ACCENT: string = '#AAB6C8';
  static readonly PIECE_BLACK_RIM: string = 'rgba(243, 239, 232, 0.42)';

  // 将军警示暗红光晕
  static readonly CHECK_STAMP: string = '#E05A5A';
  static readonly CHECK_GLOW: string = 'rgba(224, 90, 90, 0.36)';

  // 高通透液态玻璃表面层与高光边
  static readonly GLASS_CLEAR_FILL: string = 'rgba(255, 255, 255, 0.09)';
  static readonly GLASS_CLEAR_PRESSED: string = 'rgba(255, 255, 255, 0.17)';
  static readonly GLASS_SHEET_FILL: string = 'rgba(20, 24, 33, 0.72)';
  static readonly GLASS_GLINT_TOP: string = 'rgba(255, 255, 255, 0.56)';
  static readonly GLASS_GLINT_GOLD: string = 'rgba(228, 192, 99, 0.32)';
  static readonly GLASS_GLINT_SIDE: string = 'rgba(255, 255, 255, 0.15)';
  static readonly GLASS_GLINT_BOTTOM: string = 'rgba(243, 239, 232, 0.24)';
  static readonly GLASS_LIGHT_FEEDBACK: string = '#EFCE78';
  static readonly GOLD_SHADOW: string = 'rgba(228, 192, 99, 0.28)';
}

export class AtelierMetrics {
  static readonly CARD_RADIUS: number = 14;
  static readonly BOARD_RADIUS: number = 16;
  static readonly PILL_RADIUS: number = 999;
  static readonly SHEET_RADIUS: number = 28;

  static readonly GLASS_PRESS_MS: number = 110;
  static readonly GLASS_SPRING_MS: number = 420;
  static readonly CTA_TRANSITION_MS: number = 280;
}

/**
 * 构建鸿蒙 API 26 原生沉静光感液态玻璃材质（ImmersiveMaterial）
 */
export function buildHarmonyLiquidGlass(
  style: uiMaterial.ImmersiveStyle,
  tintColor: string,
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
          color: AtelierPalette.GLASS_LIGHT_FEEDBACK
        }
      });
    }
  } catch (_err) {
    // 模拟器或不支持沉浸材质的设备自动使用多层光学 backgroundEffect 渲染
  }
  return undefined;
}
