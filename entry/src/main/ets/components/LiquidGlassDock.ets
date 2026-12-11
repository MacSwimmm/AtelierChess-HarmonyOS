/**
 * 冰川蓝白晶透液态玻璃控件组（HarmonyOS Liquid Glass）
 * 光学层次：
 * 1. HarmonyOS API 26 原生 uiMaterial.ImmersiveMaterial (ULTRA_THIN + interactive + lightEffect)
 * 2. 浅色晶透高饱和背景折射 backgroundEffect（让背后蔚蓝/冰青光弧清澈透射）
 * 3. 顶部纯白镜面高光弯月 + 1.3vp 冰晶上亮边 + 底部淡蔚蓝折射反光边 + 轻盈冷蓝浮影
 * 4. 100ms 轻压缩放 + 400ms 弹簧回弹（curves.springMotion）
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

/**
 * 主行动按钮（蔚蓝胶囊，白字、蓝色柔光影、按压弹簧缩放）
 */
@Component
export struct CinematicGoldButton {
  @Prop icon: string = '▸';
  @Prop label: string = '';
  @Prop subLabel: string = '';
  onAction: () => void = () => {};

  @State private isPressed: boolean = false;

  build() {
    Row({ space: 10 }) {
      if (this.icon.length > 0) {
        Text(this.icon)
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor(AtelierPalette.SURFACE_PURE)
      }
      Column({ space: 1 }) {
        Text(this.label)
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(AtelierPalette.SURFACE_PURE)
          .letterSpacing(0.4)
        if (this.subLabel.length > 0) {
          Text(this.subLabel)
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor('rgba(255, 255, 255, 0.80)')
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Text('→')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor(AtelierPalette.SURFACE_PURE)
    }
    .width('100%')
    .height(58)
    .padding({ left: 24, right: 22 })
    .borderRadius(AtelierMetrics.PILL_RADIUS)
    .linearGradient({
      angle: 135,
      colors: this.isPressed
        ? [[AtelierPalette.AZURE_BRIGHT, 0.0], [AtelierPalette.AZURE, 1.0]]
        : [[AtelierPalette.AZURE, 0.0], [AtelierPalette.AZURE_DEEP, 1.0]]
    })
    .shadow({
      radius: 26,
      color: AtelierPalette.AZURE_GLOW,
      offsetX: 0,
      offsetY: 10
    })
    .scale({ x: this.isPressed ? 0.97 : 1.0, y: this.isPressed ? 0.97 : 1.0 })
    .animation({
      duration: this.isPressed ? AtelierMetrics.GLASS_PRESS_MS : AtelierMetrics.CTA_TRANSITION_MS,
      curve: this.isPressed ? Curve.EaseOut : curves.springMotion(0.40, 0.78)
    })
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.isPressed = true;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.isPressed = false;
      }
    })
    .onClick(() => {
      this.onAction();
    })
  }
}

/**
 * 浅色晶透液态玻璃胶囊按钮（用于次级行动与入口）
 */
@Component
export struct LiquidGlassPillButton {
  @Prop icon: string = '';
  @Prop label: string = '';
  @Prop subLabel: string = '';
  onAction: () => void = () => {};

  @State private isPressed: boolean = false;
  private immersiveGlass: uiMaterial.ImmersiveMaterial | undefined = buildHarmonyLiquidGlass(
    uiMaterial.ImmersiveStyle.ULTRA_THIN,
    AtelierPalette.GLASS_CLEAR_FILL,
    true
  );

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Row({ space: 12 }) {
        if (this.icon.length > 0) {
          Text(this.icon)
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor(AtelierPalette.AZURE)
        }
        Column({ space: 1 }) {
          Text(this.label)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(AtelierPalette.INK_PRIMARY)
            .letterSpacing(0.4)
          if (this.subLabel.length > 0) {
            Text(this.subLabel)
              .fontSize(11)
              .fontWeight(FontWeight.Regular)
              .fontColor(AtelierPalette.INK_MUTED)
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Text('→')
          .fontSize(17)
          .fontWeight(FontWeight.Regular)
          .fontColor(AtelierPalette.AZURE)
      }
      .width('100%')
      .height(58)
      .padding({ left: 22, right: 22 })
      .borderRadius(AtelierMetrics.PILL_RADIUS)
      .backgroundEffect({
        radius: 30,
        saturation: 1.85,
        brightness: 1.06,
        color: this.isPressed ? AtelierPalette.GLASS_CLEAR_PRESSED : AtelierPalette.GLASS_CLEAR_FILL
      })
      .systemMaterial(this.immersiveGlass)
      .linearGradient({
        angle: 180,
        colors: [
          ['rgba(255, 255, 255, 0.56)', 0.0],
          ['rgba(255, 255, 255, 0.14)', 0.45],
          ['rgba(216, 236, 255, 0.24)', 1.0]
        ]
      })
      .border({
        width: { top: 1.3, bottom: 0.9, left: 0.85, right: 0.85 },
        color: {
          top: AtelierPalette.GLASS_GLINT_TOP,
          bottom: AtelierPalette.GLASS_GLINT_BLUE,
          left: AtelierPalette.GLASS_GLINT_SIDE,
          right: AtelierPalette.GLASS_GLINT_SIDE
        }
      })
      .shadow({
        radius: 26,
        color: AtelierPalette.GLASS_SHADOW,
        offsetX: 0,
        offsetY: 10
      })

      // 顶部 1.1vp 弧面纯白高光
      Row()
        .width('64%')
        .height(1.1)
        .linearGradient({
          angle: 90,
          colors: [
            ['rgba(255, 255, 255, 0.0)', 0.0],
            ['rgba(255, 255, 255, 0.98)', 0.5],
            ['rgba(255, 255, 255, 0.0)', 1.0]
          ]
        })
        .margin({ top: 0.8 })
        .hitTestBehavior(HitTestMode.None)
    }
    .width('100%')
    .scale({ x: this.isPressed ? 0.96 : 1.0, y: this.isPressed ? 0.96 : 1.0 })
    .animation({
      duration: this.isPressed ? AtelierMetrics.GLASS_PRESS_MS : AtelierMetrics.GLASS_SPRING_MS,
      curve: this.isPressed ? Curve.EaseOut : curves.springMotion(0.38, 0.74)
    })
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.isPressed = true;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.isPressed = false;
      }
    })
    .onClick(() => {
      this.onAction();
    })
  }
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
        .fontWeight(FontWeight.Medium)
        .fontColor(
          this.isDisabled
            ? 'rgba(86, 114, 146, 0.36)'
            : (this.isActive ? AtelierPalette.AZURE_DEEP : AtelierPalette.INK_PRIMARY)
        )
      Text(this.label)
        .fontSize(10)
        .fontWeight(FontWeight.Medium)
        .letterSpacing(0.8)
        .fontColor(
          this.isDisabled
            ? 'rgba(86, 114, 146, 0.36)'
            : (this.isActive ? AtelierPalette.AZURE_DEEP : AtelierPalette.INK_MUTED)
        )
    }
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .layoutWeight(1)
    .height(48)
    .borderRadius(AtelierMetrics.PILL_RADIUS)
    .backgroundColor(
      this.isActive
        ? 'rgba(30, 110, 235, 0.14)'
        : (this.isPressed ? 'rgba(30, 110, 235, 0.08)' : Color.Transparent)
    )
    .border({
      width: this.isActive ? 0.9 : 0,
      color: this.isActive ? 'rgba(30, 110, 235, 0.36)' : Color.Transparent
    })
    .scale({ x: this.isPressed ? 0.91 : 1.0, y: this.isPressed ? 0.91 : 1.0 })
    .animation({
      duration: this.isPressed ? AtelierMetrics.GLASS_PRESS_MS : AtelierMetrics.GLASS_SPRING_MS,
      curve: this.isPressed ? Curve.EaseOut : curves.springMotion(0.38, 0.72)
    })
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
 * 底部晶透悬浮液态玻璃控制胶囊（漂浮于蔚蓝/冰青光学折射光弧之上）
 */
@Component
export struct FloatingLiquidGlassDock {
  @Prop actions: GlassDockAction[] = [];
  onSelectAction: (actionId: string) => void = () => {};

  @State private dockPressed: boolean = false;
  private immersiveGlass: uiMaterial.ImmersiveMaterial | undefined = buildHarmonyLiquidGlass(
    uiMaterial.ImmersiveStyle.ULTRA_THIN,
    AtelierPalette.GLASS_CLEAR_FILL,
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
      .height(60)
      .padding({ left: 8, right: 8 })
      .borderRadius(AtelierMetrics.PILL_RADIUS)
      .backgroundEffect({
        radius: 28,
        saturation: 2.0,
        brightness: 1.06,
        color: 'rgba(255, 255, 255, 0.36)'
      })
      .systemMaterial(this.immersiveGlass)
      .linearGradient({
        angle: 180,
        colors: [
          ['rgba(255, 255, 255, 0.56)', 0.0],
          ['rgba(255, 255, 255, 0.14)', 0.42],
          ['rgba(208, 232, 255, 0.24)', 1.0]
        ]
      })
      .border({
        width: { top: 1.4, bottom: 0.9, left: 0.9, right: 0.9 },
        color: {
          top: 'rgba(255, 255, 255, 0.98)',
          bottom: 'rgba(30, 110, 235, 0.28)',
          left: 'rgba(255, 255, 255, 0.78)',
          right: 'rgba(255, 255, 255, 0.78)'
        }
      })
      .shadow({
        radius: 28,
        color: 'rgba(15, 52, 108, 0.16)',
        offsetX: 0,
        offsetY: 10
      })
      .scale({ x: this.dockPressed ? 0.975 : 1.0, y: this.dockPressed ? 0.96 : 1.0 })
      .animation({
        duration: this.dockPressed ? AtelierMetrics.GLASS_PRESS_MS : AtelierMetrics.GLASS_SPRING_MS,
        curve: this.dockPressed ? Curve.EaseOut : curves.springMotion(0.38, 0.74)
      })
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Down) {
          this.dockPressed = true;
        } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
          this.dockPressed = false;
        }
      })

      // 顶部 1.2vp 冰晶镜面高光
      Row()
        .width('70%')
        .height(1.2)
        .linearGradient({
          angle: 90,
          colors: [
            ['rgba(255, 255, 255, 0.0)', 0.0],
            ['rgba(255, 255, 255, 1.0)', 0.5],
            ['rgba(255, 255, 255, 0.0)', 1.0]
          ]
        })
        .margin({ top: 0.8 })
        .hitTestBehavior(HitTestMode.None)
    }
    .width('90%')
    .constraintSize({ maxWidth: 410 })
  }
}
