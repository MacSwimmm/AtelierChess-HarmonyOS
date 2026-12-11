/**
 * 电影暗场高通透液态玻璃控件组（HarmonyOS Liquid Glass × Cinematic）
 * 光学层次：
 * 1. HarmonyOS API 26 原生 uiMaterial.ImmersiveMaterial (ULTRA_THIN + interactive + lightEffect)
 * 2. 强通透多层背景折射 backgroundEffect（高饱和度 + 适度提亮，让背后暖金/银蓝光带清晰穿透）
 * 3. 顶部曲面光学高光弯月（Inner Specular Sheen）+ 1.2vp 定向玻璃亮边 + 底部暖金折射反光边
 * 4. 110ms 轻压缩放至 0.95 + 420ms 弹性回弹（curves.springMotion）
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
 * Cinematic 主行动按钮（暖金胶囊，悬停提亮，按压微缩）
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
          .fontColor(AtelierPalette.FILM_BLACK)
      }
      Column({ space: 1 }) {
        Text(this.label)
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(AtelierPalette.FILM_BLACK)
          .letterSpacing(0.4)
        if (this.subLabel.length > 0) {
          Text(this.subLabel)
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor('rgba(5, 6, 10, 0.72)')
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Text('→')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor(AtelierPalette.FILM_BLACK)
    }
    .width('100%')
    .height(58)
    .padding({ left: 24, right: 22 })
    .borderRadius(AtelierMetrics.PILL_RADIUS)
    .backgroundColor(this.isPressed ? AtelierPalette.WARM_GOLD_BRIGHT : AtelierPalette.WARM_GOLD)
    .shadow({
      radius: 26,
      color: AtelierPalette.GOLD_SHADOW,
      offsetX: 0,
      offsetY: 8
    })
    .scale({ x: this.isPressed ? 0.975 : 1.0, y: this.isPressed ? 0.975 : 1.0 })
    .animation({
      duration: this.isPressed ? AtelierMetrics.GLASS_PRESS_MS : AtelierMetrics.CTA_TRANSITION_MS,
      curve: this.isPressed ? Curve.EaseOut : curves.springMotion(0.42, 0.78)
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
 * 高通透液态玻璃胶囊按钮（用于次级行动与入口）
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
      // 液态玻璃主体
      Row({ space: 12 }) {
        if (this.icon.length > 0) {
          Text(this.icon)
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor(AtelierPalette.WARM_GOLD)
        }
        Column({ space: 1 }) {
          Text(this.label)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(AtelierPalette.WARM_WHITE)
            .letterSpacing(0.4)
          if (this.subLabel.length > 0) {
            Text(this.subLabel)
              .fontSize(11)
              .fontWeight(FontWeight.Regular)
              .fontColor(AtelierPalette.SILVER)
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Text('→')
          .fontSize(17)
          .fontWeight(FontWeight.Regular)
          .fontColor(AtelierPalette.SILVER)
      }
      .width('100%')
      .height(58)
      .padding({ left: 22, right: 22 })
      .borderRadius(AtelierMetrics.PILL_RADIUS)
      .backgroundEffect({
        radius: 30,
        saturation: 2.0,
        brightness: 1.12,
        color: this.isPressed ? 'rgba(255, 255, 255, 0.14)' : 'rgba(255, 255, 255, 0.05)'
      })
      .systemMaterial(this.immersiveGlass)
      .linearGradient({
        angle: 180,
        colors: [
          ['rgba(255, 255, 255, 0.14)', 0.0],
          ['rgba(255, 255, 255, 0.02)', 0.42],
          ['rgba(228, 192, 99, 0.06)', 1.0]
        ]
      })
      .border({
        width: { top: 1.2, bottom: 0.9, left: 0.8, right: 0.8 },
        color: {
          top: AtelierPalette.GLASS_GLINT_TOP,
          bottom: AtelierPalette.GLASS_GLINT_GOLD,
          left: AtelierPalette.GLASS_GLINT_SIDE,
          right: AtelierPalette.GLASS_GLINT_SIDE
        }
      })
      .shadow({
        radius: 28,
        color: 'rgba(0, 0, 0, 0.42)',
        offsetX: 0,
        offsetY: 10
      })

      // 顶部 1vp 弧面受光高光线（Glancing Light）
      Row()
        .width('64%')
        .height(1)
        .linearGradient({
          angle: 90,
          colors: [
            ['rgba(255, 255, 255, 0.0)', 0.0],
            ['rgba(255, 255, 255, 0.78)', 0.5],
            ['rgba(255, 255, 255, 0.0)', 1.0]
          ]
        })
        .margin({ top: 0.8 })
        .hitTestBehavior(HitTestMode.None)
    }
    .width('100%')
    .scale({ x: this.isPressed ? 0.965 : 1.0, y: this.isPressed ? 0.965 : 1.0 })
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
            ? 'rgba(154, 166, 184, 0.35)'
            : (this.isActive ? AtelierPalette.WARM_GOLD : AtelierPalette.WARM_WHITE)
        )
      Text(this.label)
        .fontSize(10)
        .fontWeight(FontWeight.Medium)
        .letterSpacing(0.8)
        .fontColor(
          this.isDisabled
            ? 'rgba(154, 166, 184, 0.35)'
            : (this.isActive ? AtelierPalette.WARM_GOLD : AtelierPalette.SILVER)
        )
    }
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .layoutWeight(1)
    .height(48)
    .borderRadius(AtelierMetrics.PILL_RADIUS)
    .backgroundColor(
      this.isActive
        ? 'rgba(228, 192, 99, 0.16)'
        : (this.isPressed ? 'rgba(255, 255, 255, 0.14)' : Color.Transparent)
    )
    .border({
      width: this.isActive ? 0.8 : 0,
      color: this.isActive ? 'rgba(228, 192, 99, 0.45)' : Color.Transparent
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
 * 底部高通透悬浮液态玻璃控制胶囊（漂浮于暗场光带之上）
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
        saturation: 2.1,
        brightness: 1.14,
        color: 'rgba(255, 255, 255, 0.05)'
      })
      .systemMaterial(this.immersiveGlass)
      .linearGradient({
        angle: 180,
        colors: [
          ['rgba(255, 255, 255, 0.15)', 0.0],
          ['rgba(255, 255, 255, 0.02)', 0.40],
          ['rgba(228, 192, 99, 0.06)', 1.0]
        ]
      })
      .border({
        width: { top: 1.3, bottom: 0.9, left: 0.85, right: 0.85 },
        color: {
          top: 'rgba(255, 255, 255, 0.64)',
          bottom: 'rgba(228, 192, 99, 0.34)',
          left: 'rgba(255, 255, 255, 0.20)',
          right: 'rgba(255, 255, 255, 0.20)'
        }
      })
      .shadow({
        radius: 32,
        color: 'rgba(0, 0, 0, 0.52)',
        offsetX: 0,
        offsetY: 12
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

      // 沿曲面玻璃上缘的一像素镜面高光（Glancing Light）
      Row()
        .width('70%')
        .height(1.1)
        .linearGradient({
          angle: 90,
          colors: [
            ['rgba(255, 255, 255, 0.0)', 0.0],
            ['rgba(255, 255, 255, 0.88)', 0.5],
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
