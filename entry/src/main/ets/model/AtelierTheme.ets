/**
 * Atelier Chess 冰川蓝白 × 晶透液态玻璃设计系统令牌
 * 视觉调性：清新通透的瓷白雾底 + 阿尔卑斯冰川蔚蓝 + 晶透折射液态玻璃
 */
import { uiMaterial } from '@kit.ArkUI';

export class AtelierPalette {
  // 核心蓝白通透体系
  static readonly CANVAS_BG: string = '#EEF5FC';          // 清透冰雾白底
  static readonly SURFACE_PURE: string = '#FFFFFF';       // 瓷白高光面
  static readonly SURFACE_SOFT: string = '#F5F9FE';       // 柔和云白面
  static readonly INK_PRIMARY: string = '#0F243D';        // 深邃北欧海军蓝墨（替代死黑）
  static readonly INK_MUTED: string = '#567292';          // 雾蓝次级文字
  static readonly INK_SUBTLE: string = 'rgba(86, 114, 146, 0.62)';

  // 主强调色：清澈蔚蓝 / 冰川蓝
  static readonly AZURE: string = '#1E6EEB';
  static readonly AZURE_BRIGHT: string = '#3584F7';
  static readonly AZURE_DEEP: string = '#1452B8';
  static readonly AZURE_MIST: string = '#DCEBFB';
  static readonly AZURE_GLOW: string = 'rgba(30, 110, 235, 0.28)';

  // 棋盘蓝白通透配色（久看不刺眼、棋子对比清晰）
  static readonly BOARD_LIGHT: string = '#F9FCFF';        // 瓷雪白格
  static readonly BOARD_DARK: string = '#BED5EC';         // 冰川雾蓝格
  static readonly BOARD_SELECTED: string = 'rgba(30, 110, 235, 0.34)';
  static readonly BOARD_LAST_FROM: string = 'rgba(30, 110, 235, 0.14)';
  static readonly BOARD_LAST_TO: string = 'rgba(30, 110, 235, 0.26)';
  static readonly BOARD_LEGAL_DOT: string = 'rgba(20, 82, 184, 0.78)';
  static readonly BOARD_HINT_ARROW: string = 'rgba(20, 82, 184, 0.84)';

  // 雕塑感白瓷与深海蓝宝棋子
  static readonly PIECE_WHITE_FILL: string = '#FFFFFF';
  static readonly PIECE_WHITE_STROKE: string = '#183459';
  static readonly PIECE_WHITE_ACCENT: string = '#68A4EC';
  static readonly PIECE_BLACK_FILL: string = '#152A47';   // 深海午夜蓝，与蓝白体系高度融合
  static readonly PIECE_BLACK_STROKE: string = '#0A1628';
  static readonly PIECE_BLACK_ACCENT: string = '#88BCEF';
  static readonly PIECE_BLACK_RIM: string = 'rgba(182, 214, 248, 0.52)';

  // 将军警示珊瑚红
  static readonly CHECK_STAMP: string = '#E04D5B';
  static readonly CHECK_GLOW: string = 'rgba(224, 77, 91, 0.34)';

  // 浅色晶透液态玻璃材质与镜面高光
  static readonly GLASS_CLEAR_FILL: string = 'rgba(255, 255, 255, 0.44)';
  static readonly GLASS_CLEAR_PRESSED: string = 'rgba(255, 255, 255, 0.64)';
  static readonly GLASS_SHEET_FILL: string = 'rgba(244, 249, 255, 0.80)';
  static readonly GLASS_GLINT_TOP: string = 'rgba(255, 255, 255, 0.96)';
  static readonly GLASS_GLINT_BLUE: string = 'rgba(30, 110, 235, 0.28)';
  static readonly GLASS_GLINT_SIDE: string = 'rgba(255, 255, 255, 0.72)';
  static readonly GLASS_SHADOW: string = 'rgba(15, 52, 108, 0.14)';
  static readonly GLASS_LIGHT_FEEDBACK: string = '#BCE0FF';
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
    // 模拟器或不支持沉浸材质的设备自动使用多层晶透 backgroundEffect 渲染
  }
  return undefined;
}
