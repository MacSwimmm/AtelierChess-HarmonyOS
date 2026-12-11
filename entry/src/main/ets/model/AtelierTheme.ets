/**
 * Atelier Chess 设计系统令牌
 * 视觉融合：SwissPoster（主骨架） × Risograph（辅质感） × HarmonyOS Liquid Glass（浮层光感）
 * 配色主轴：用户定制清新冷调矿物蓝绿三墨版（深海墨 / 冰川钴蓝 / 植物翠绿 / 矿物棉纸）
 */
import { uiMaterial } from '@kit.ArkUI';

export class AtelierPalette {
  // 纸张底色与主墨色（瑞士海报对比骨架 + Riso 纸张微暖质感）
  static readonly PAPER: string = '#F3F6F4';
  static readonly PAPER_CARD: string = '#FAFDFB';
  static readonly INK: string = '#0E1D24';
  static readonly INK_MUTED: string = '#465D66';
  static readonly INK_SUBTLE: string = '#7C939B';

  // 墨版一：冰川钴蓝（Cobalt Ink — 主强调蓝）
  static readonly COBALT: string = '#1256A8';
  static readonly COBALT_BRIGHT: string = '#2575D6';
  static readonly COBALT_MIST: string = '#DDEBF8';
  static readonly COBALT_OVERPRINT: string = 'rgba(18, 86, 168, 0.24)';

  // 墨版二：植物翠绿（Viridian Ink — 副强调绿）
  static readonly VIRIDIAN: string = '#0E7C6B';
  static readonly VIRIDIAN_BRIGHT: string = '#179E88';
  static readonly VIRIDIAN_MIST: string = '#D7EFE8';
  static readonly VIRIDIAN_OVERPRINT: string = 'rgba(14, 124, 107, 0.24)';

  // 棋盘专属色：清爽护眼蓝绿矿物格
  static readonly BOARD_LIGHT: string = '#F3F7F5';
  static readonly BOARD_DARK: string = '#AED2C9';
  static readonly BOARD_SELECTED: string = 'rgba(14, 124, 107, 0.42)';
  static readonly BOARD_LAST_FROM: string = 'rgba(18, 86, 168, 0.18)';
  static readonly BOARD_LAST_TO: string = 'rgba(18, 86, 168, 0.30)';
  static readonly BOARD_HINT: string = 'rgba(23, 158, 136, 0.46)';

  // 棋子实体配色（白瓷与深海墨）
  static readonly PIECE_WHITE_FILL: string = '#FCFDFC';
  static readonly PIECE_WHITE_STROKE: string = '#0E1D24';
  static readonly PIECE_WHITE_ACCENT: string = '#9EC4DC';
  static readonly PIECE_BLACK_FILL: string = '#122933';
  static readonly PIECE_BLACK_STROKE: string = '#071217';
  static readonly PIECE_BLACK_ACCENT: string = '#8EC9BE';

  // 仅用于将军警示的印章朱红（极小面积克制使用）
  static readonly CHECK_STAMP: string = '#C93A2B';
  static readonly CHECK_GLOW: string = 'rgba(201, 58, 43, 0.34)';

  // 液态玻璃表面着色与高光
  static readonly GLASS_TINT_CLEAR: string = 'rgba(243, 249, 247, 0.62)';
  static readonly GLASS_TINT_SHEET: string = 'rgba(244, 249, 247, 0.86)';
  static readonly GLASS_TINT_DARK: string = 'rgba(14, 29, 36, 0.72)';
  static readonly GLASS_GLINT: string = 'rgba(255, 255, 255, 0.84)';
  static readonly GLASS_BORDER: string = 'rgba(14, 29, 36, 0.14)';
  static readonly GLASS_LIGHT_FEEDBACK: string = '#C7EFE6';
}

export class AtelierMetrics {
  // SwissPoster 硬核结构规则
  static readonly RULE_WIDTH: number = 2;
  static readonly THIN_RULE: number = 1;
  static readonly POSTER_RADIUS: number = 0;

  // Risograph 机械印版动效
  static readonly RISO_DURATION_MS: number = 100;
  static readonly RISO_OFFSET_X: number = 4;
  static readonly RISO_OFFSET_Y: number = 4;

  // LiquidGlass 悬浮交互动效
  static readonly GLASS_CAPSULE_RADIUS: number = 999;
  static readonly GLASS_SHEET_RADIUS: number = 26;
  static readonly GLASS_PRESS_MS: number = 110;
  static readonly GLASS_SPRING_MS: number = 420;
}

/**
 * 构建鸿蒙原生 API 26 沉静光感液态玻璃材质（ImmersiveMaterial）
 * 在不支持沉浸材质的设备上安全返回 undefined，由降级 backgroundEffect 接管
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
    // 模拟器或低算力设备降级到 backgroundEffect 磨砂玻璃
  }
  return undefined;
}
