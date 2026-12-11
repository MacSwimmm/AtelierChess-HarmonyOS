/**
 * HarmonyOS 沉静光感液态玻璃控件（Floating Liquid Glass Capsule & Tinted Glass Sheet）
 * 严格遵循 LiquidGlass.md 规范：
 * - 优先启用 HarmonyOS API 26 原生 uiMaterial.ImmersiveMaterial（含 interactive 形变与 lightEffect 沉静光感）
 * - 低算力/模拟器自动优雅降级为 backgroundEffect 磨砂 + 1vp 顶部受光高光 + 轻柔环境投影
 * - 按下 110ms 轻压至 0.95，释放 420ms 弹性回弹（curves.springMotion）
 */
import { curves, uiMaterial } from '@kit.ArkUI';
import { AtelierMetrics, AtelierPalette, buildHarmonyLiquidGlass } from '../model/AtelierTheme';

export interface GlassDockAction {
  id: string;
  symbol: string;
  label: string;
  active?: boolean;
  disabled?: boolean;
}

@Component
export struct GlassDockItem {
  @Prop symbol: string = '';
  @Prop label: string = '';
  @Prop isActive: boolean = false;
  @Prop isDisabled: boolean = false;
  onTap: () => void = () => {};

  @State private isPressed: boolean = false;

  build() {
    Column({ space: 2 }) {
      Text(this.symbol)
        .fontSize(17)
        .fontWeight(FontWeight.Bold)
        .fontColor(
          this.isDisabled
            ? AtelierPalette.INK_SUBTLE
            : (this.isActive ? AtelierPalette.COBALT : AtelierPalette.INK)
        )
      Text(this.label)
        .fontSize(10)
        .fontWeight(FontWeight.Bold)
        .letterSpacing(0.6)
        .fontColor(
          this.isDisabled
            ? AtelierPalette.INK_SUBTLE
            : (this.isActive ? AtelierPalette.COBALT : AtelierPalette.INK_MUTED)
        )
    }
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .layoutWeight(1)
    .height(48)
    .borderRadius(AtelierMetrics.GLASS_CAPSULE_RADIUS)
    .backgroundColor(
      this.isActive
        ? 'rgba(18, 86, 168, 0.14)'
        : (this.isPressed ? 'rgba(14, 124, 107, 0.12)' : Color.Transparent)
    )
    .scale({ x: this.isPressed ? 0.93 : 1.0, y: this.isPressed ? 0.93 : 1.0 })
    .animation({
      duration: this.isPressed ? AtelierMetrics.GLASS_PRESS_MS : AtelierMetrics.GLASS_SPRING_MS,
      curve: this.isPressed ? Curve.EaseOut : curves.springMotion(0.42, 0.78)
    })
    .opacity(this.isDisabled ? 0.45 : 1.0)
    .enabled(!this.isDisabled)
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.isPressed = true;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.isPressed = false;
      }
    })
    .onClick(() => {
      if (!this.isDisabled) {
        this.onTap();
      }
    })
  }
}

/**
 * 底部悬浮液态玻璃控制胶囊
 */
@Component
export struct FloatingLiquidGlassDock {
  @Prop actions: GlassDockAction[] = [];
  onSelectAction: (actionId: string) => void = () => {};

  @State private dockPressed: boolean = false;
  private immersiveGlass: uiMaterial.ImmersiveMaterial | undefined = buildHarmonyLiquidGlass(
    uiMaterial.ImmersiveStyle.THIN,
    AtelierPalette.GLASS_TINT_CLEAR,
    true
  );

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Row({ space: 4 }) {
        ForEach(this.actions, (item: GlassDockAction) => {
          GlassDockItem({
            symbol: item.symbol,
            label: item.label,
            isActive: item.active === true,
            isDisabled: item.disabled === true,
            onTap: () => {
              this.onSelectAction(item.id);
            }
          })
        }, (item: GlassDockAction) => `${item.id}_${item.active}_${item.disabled}_${item.label}`)
      }
      .width('100%')
      .height(58)
      .padding({ left: 8, right: 8 })
      .borderRadius(AtelierMetrics.GLASS_CAPSULE_RADIUS)
      .backgroundEffect({
        radius: 26,
        saturation: 1.45,
        brightness: 1.06,
        color: AtelierPalette.GLASS_TINT_CLEAR
      })
      .systemMaterial(this.immersiveGlass)
      .border({
        width: { top: 1.2, bottom: 0.8, left: 0.8, right: 0.8 },
        color: {
          top: AtelierPalette.GLASS_GLINT,
          bottom: AtelierPalette.GLASS_BORDER,
          left: 'rgba(255, 255, 255, 0.55)',
          right: 'rgba(255, 255, 255, 0.55)'
        }
      })
      .shadow({
        radius: 24,
        color: 'rgba(14, 29, 36, 0.16)',
        offsetX: 0,
        offsetY: 8
      })
      .scale({ x: this.dockPressed ? 0.985 : 1.0, y: this.dockPressed ? 0.975 : 1.0 })
      .animation({
        duration: this.dockPressed ? AtelierMetrics.GLASS_PRESS_MS : AtelierMetrics.GLASS_SPRING_MS,
        curve: this.dockPressed ? Curve.EaseOut : curves.springMotion(0.42, 0.82)
      })
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Down) {
          this.dockPressed = true;
        } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
          this.dockPressed = false;
        }
      })

      // 沿胶囊上缘的 1vp 曲面定向高光（Glancing Light）
      Row()
        .width('72%')
        .height(1)
        .backgroundColor(AtelierPalette.GLASS_GLINT)
        .margin({ top: 1 })
        .hitTestBehavior(HitTestMode.None)
    }
    .width('92%')
    .constraintSize({ maxWidth: 420 })
  }
}
