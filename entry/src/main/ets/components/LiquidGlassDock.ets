/**
 * 双主题自适应高通透液态玻璃控件组（晴澜浅色 × 影金暗色）
 * 结合 HarmonyOS API 26 原生 uiMaterial.ImmersiveMaterial + 高饱和折射 backgroundEffect + 顶部镜面亮边
 */
import { curves, uiMaterial } from '@kit.ArkUI';
import {
  AtelierMetrics,
  AtelierThemeColors,
  buildHarmonyLiquidGlass,
  getAtelierTheme,
  GLASS_SATURATION,
  glassBlurRadius,
  glassBrightness,
  glassLensStops,
  ThemeMode
} from '../model/AtelierTheme';
import { feedbackService } from '../service/FeedbackService';

export interface GlassDockAction {
  id: string;
  symbol: string;
  label: string;
  active?: boolean;
  disabled?: boolean;
}

/**
 * 主行动胶囊按钮（晴澜态为蔚蓝渐变白字，影金态为暖金黑字）
 */
@Component
export struct CinematicGoldButton {
  @Prop icon: string = '▸';
  @Prop label: string = '';
  @Prop subLabel: string = '';
  @Prop themeMode: ThemeMode = 'light';
  onAction: () => void = () => {};

  @State private isPressed: boolean = false;

  private t(): AtelierThemeColors {
    return getAtelierTheme(this.themeMode);
  }

  build() {
    Row({ space: 10 }) {
      if (this.icon.length > 0) {
        Text(this.icon)
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.t().accentTextOnFill)
      }
      Column({ space: 1 }) {
        Text(this.label)
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.t().accentTextOnFill)
          .letterSpacing(0.4)
        if (this.subLabel.length > 0) {
          Text(this.subLabel)
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.t().isDark ? 'rgba(5, 6, 10, 0.72)' : 'rgba(255, 255, 255, 0.84)')
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Text('→')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.t().accentTextOnFill)
    }
    .width('100%')
    .height(58)
    .padding({ left: 24, right: 22 })
    .borderRadius(AtelierMetrics.PILL_RADIUS)
    .linearGradient({
      angle: 135,
      colors: this.t().isDark
        ? (this.isPressed
          ? [[this.t().accentBright, 0.0], [this.t().accent, 1.0]]
          : [[this.t().accent, 0.0], [this.t().accent, 1.0]])
        : (this.isPressed
          ? [['rgba(102, 174, 252, 0.92)', 0.0], ['rgba(60, 142, 242, 0.90)', 1.0]]
          : [['rgba(92, 166, 255, 0.90)', 0.0], ['rgba(44, 116, 230, 0.92)', 1.0]])
    })
    .border({
      width: this.t().isDark ? 0 : { top: 1.2, bottom: 0.7, left: 0.7, right: 0.7 },
      color: this.t().isDark
        ? Color.Transparent
        : {
          top: 'rgba(255, 255, 255, 0.70)',
          bottom: 'rgba(36, 104, 216, 0.30)',
          left: 'rgba(255, 255, 255, 0.30)',
          right: 'rgba(255, 255, 255, 0.30)'
        }
    })
    .shadow({
      radius: 26,
      color: this.t().accentGlow,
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
        feedbackService.tap();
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
 * 双主题高通透液态玻璃胶囊按钮
 */
@Component
export struct LiquidGlassPillButton {
  @Prop icon: string = '';
  @Prop label: string = '';
  @Prop subLabel: string = '';
  @Prop themeMode: ThemeMode = 'light';
  onAction: () => void = () => {};

  @State private isPressed: boolean = false;

  private t(): AtelierThemeColors {
    return getAtelierTheme(this.themeMode);
  }

  private getMaterial(): uiMaterial.ImmersiveMaterial | undefined {
    const theme = this.t();
    return buildHarmonyLiquidGlass(
      uiMaterial.ImmersiveStyle.ULTRA_THIN,
      theme.glassClearFill,
      theme.glassLightFeedback,
      true
    );
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Row({ space: 12 }) {
        if (this.icon.length > 0) {
          Text(this.icon)
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.t().accent)
        }
        Column({ space: 1 }) {
          Text(this.label)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.t().inkPrimary)
            .letterSpacing(0.4)
          if (this.subLabel.length > 0) {
            Text(this.subLabel)
              .fontSize(11)
              .fontWeight(FontWeight.Regular)
              .fontColor(this.t().inkMuted)
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Text('→')
          .fontSize(17)
          .fontWeight(FontWeight.Regular)
          .fontColor(this.t().isDark ? this.t().inkMuted : this.t().accent)
      }
      .width('100%')
      .height(58)
      .padding({ left: 22, right: 22 })
      .borderRadius(AtelierMetrics.PILL_RADIUS)
      .backgroundEffect({
        radius: glassBlurRadius(false),
        saturation: GLASS_SATURATION,
        brightness: glassBrightness(this.t()),
        color: this.isPressed ? this.t().glassClearPressed : this.t().glassClearFill
      })
      .systemMaterial(this.getMaterial())
      .linearGradient({
        angle: 180,
        colors: glassLensStops(this.t())
      })
      .border({
        width: { top: 1.3, bottom: 1.0, left: 0.8, right: 0.8 },
        color: {
          top: this.t().glassRimTop,
          bottom: this.t().glassRimBottom,
          left: this.t().glassRimSide,
          right: this.t().glassRimSide
        }
      })
      .shadow({
        radius: 26,
        color: this.t().glassShadow,
        offsetX: 0,
        offsetY: 10
      })

      Row()
        .width('64%')
        .height(1.1)
        .linearGradient({
          angle: 90,
          colors: [
            ['rgba(255, 255, 255, 0.0)', 0.0],
            [this.t().glassSpecularPeak, 0.5],
            ['rgba(255, 255, 255, 0.0)', 1.0]
          ]
        })
        .margin({ top: 0.8 })
        .hitTestBehavior(HitTestMode.None)

      Row()
        .width('44%')
        .height(0.9)
        .linearGradient({
          angle: 90,
          colors: [
            ['rgba(255, 255, 255, 0.0)', 0.0],
            [this.t().glassRimBottom, 0.5],
            ['rgba(255, 255, 255, 0.0)', 1.0]
          ]
        })
        .margin({ top: 56.2 })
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
        feedbackService.tap();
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
  @Prop themeMode: ThemeMode = 'light';
  onTap: () => void = () => {};

  @State private isPressed: boolean = false;

  private t(): AtelierThemeColors {
    return getAtelierTheme(this.themeMode);
  }

  build() {
    Column({ space: 2 }) {
      Text(this.symbol)
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor(
          this.isDisabled
            ? (this.t().isDark ? 'rgba(154, 166, 184, 0.34)' : 'rgba(66, 100, 138, 0.36)')
            : (this.isActive
              ? (this.t().isDark ? this.t().accent : this.t().accentDeep)
              : this.t().inkPrimary)
        )
      Text(this.label)
        .fontSize(10)
        .fontWeight(FontWeight.Medium)
        .letterSpacing(0.8)
        .fontColor(
          this.isDisabled
            ? (this.t().isDark ? 'rgba(154, 166, 184, 0.34)' : 'rgba(66, 100, 138, 0.36)')
            : (this.isActive
              ? (this.t().isDark ? this.t().accent : this.t().accentDeep)
              : this.t().inkMuted)
        )
    }
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .layoutWeight(1)
    .height(48)
    .borderRadius(AtelierMetrics.PILL_RADIUS)
    .backgroundColor(
      this.isActive
        ? this.t().accentSoftFill
        : (this.isPressed
          ? (this.t().isDark ? 'rgba(255, 255, 255, 0.14)' : 'rgba(58, 134, 244, 0.08)')
          : Color.Transparent)
    )
    .border({
      width: this.isActive ? 0.9 : 0,
      color: this.isActive ? this.t().accentSoftBorder : Color.Transparent
    })
    .scale({ x: this.isPressed ? 0.91 : 1.0, y: this.isPressed ? 0.91 : 1.0 })
    .animation({
      duration: this.isPressed ? AtelierMetrics.GLASS_PRESS_MS : AtelierMetrics.GLASS_SPRING_MS,
      curve: this.isPressed ? Curve.EaseOut : curves.springMotion(0.38, 0.72)
    })
    .enabled(!this.isDisabled)
    .onTouch((event: TouchEvent) => {
      if (this.isDisabled) {
        return;
      }
      if (event.type === TouchType.Down) {
        this.isPressed = true;
        feedbackService.tap();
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
 * 通用高通透液态玻璃卡片容器（设置页分组等场景复用）
 */
@Component
export struct LiquidGlassCard {
  @Prop themeMode: ThemeMode = 'light';
  @Prop cardRadius: number = 24;
  @BuilderParam content: () => void;

  private t(): AtelierThemeColors {
    return getAtelierTheme(this.themeMode);
  }

  private getMaterial(): uiMaterial.ImmersiveMaterial | undefined {
    const theme = this.t();
    return buildHarmonyLiquidGlass(
      uiMaterial.ImmersiveStyle.ULTRA_THIN,
      theme.glassClearFill,
      theme.glassLightFeedback,
      false
    );
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Column() {
        this.content()
      }
      .width('100%')
      .padding({ left: 18, right: 18, top: 6, bottom: 6 })
      .borderRadius(this.cardRadius)
      .backgroundEffect({
        radius: glassBlurRadius(false),
        saturation: GLASS_SATURATION,
        brightness: glassBrightness(this.t()),
        color: this.t().glassClearFill
      })
      .systemMaterial(this.getMaterial())
      .linearGradient({
        angle: 180,
        colors: glassLensStops(this.t())
      })
      .border({
        width: { top: 1.3, bottom: 1.0, left: 0.8, right: 0.8 },
        color: {
          top: this.t().glassRimTop,
          bottom: this.t().glassRimBottom,
          left: this.t().glassRimSide,
          right: this.t().glassRimSide
        }
      })
      .shadow({ radius: 26, color: this.t().glassShadow, offsetX: 0, offsetY: 10 })

      Row()
        .width('58%')
        .height(1.1)
        .linearGradient({
          angle: 90,
          colors: [
            ['rgba(255, 255, 255, 0.0)', 0.0],
            [this.t().glassSpecularPeak, 0.5],
            ['rgba(255, 255, 255, 0.0)', 1.0]
          ]
        })
        .margin({ top: 0.8 })
        .hitTestBehavior(HitTestMode.None)
    }
    .width('100%')
  }
}

/**
 * 底部悬浮液态玻璃控制胶囊（随海浪流光实时透射微漾）
 */
@Component
export struct FloatingLiquidGlassDock {
  @Prop actions: GlassDockAction[] = [];
  @Prop themeMode: ThemeMode = 'light';
  onSelectAction: (actionId: string) => void = () => {};

  @State private dockPressed: boolean = false;

  private t(): AtelierThemeColors {
    return getAtelierTheme(this.themeMode);
  }

  private getMaterial(): uiMaterial.ImmersiveMaterial | undefined {
    const theme = this.t();
    return buildHarmonyLiquidGlass(
      uiMaterial.ImmersiveStyle.ULTRA_THIN,
      theme.glassDockFill,
      theme.glassLightFeedback,
      true
    );
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Row({ space: 4 }) {
        ForEach(this.actions, (item: GlassDockAction) => {
          GlassDockItem({
            symbol: item.symbol,
            label: item.label,
            isActive: item.active === true,
            isDisabled: item.disabled === true,
            themeMode: this.themeMode,
            onTap: () => {
              this.onSelectAction(item.id);
            }
          })
        }, (item: GlassDockAction) => `${this.themeMode}_${item.id}_${item.active}_${item.disabled}_${item.label}`)
      }
      .width('100%')
      .height(60)
      .padding({ left: 8, right: 8 })
      .borderRadius(AtelierMetrics.PILL_RADIUS)
      .backgroundEffect({
        radius: glassBlurRadius(false),
        saturation: GLASS_SATURATION,
        brightness: glassBrightness(this.t()),
        color: this.t().glassDockFill
      })
      .systemMaterial(this.getMaterial())
      .linearGradient({
        angle: 180,
        colors: glassLensStops(this.t())
      })
      .border({
        width: { top: 1.4, bottom: 1.0, left: 0.85, right: 0.85 },
        color: {
          top: this.t().glassRimTop,
          bottom: this.t().glassRimBottom,
          left: this.t().glassRimSide,
          right: this.t().glassRimSide
        }
      })
      .shadow({
        radius: 30,
        color: this.t().glassShadow,
        offsetX: 0,
        offsetY: 11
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

      Row()
        .width('70%')
        .height(1.2)
        .linearGradient({
          angle: 90,
          colors: [
            ['rgba(255, 255, 255, 0.0)', 0.0],
            [this.t().glassSpecularPeak, 0.5],
            ['rgba(255, 255, 255, 0.0)', 1.0]
          ]
        })
        .margin({ top: 0.8 })
        .hitTestBehavior(HitTestMode.None)

      Row()
        .width('52%')
        .height(1.0)
        .linearGradient({
          angle: 90,
          colors: [
            ['rgba(255, 255, 255, 0.0)', 0.0],
            [this.t().glassRimBottom, 0.5],
            ['rgba(255, 255, 255, 0.0)', 1.0]
          ]
        })
        .margin({ top: 58.2 })
        .hitTestBehavior(HitTestMode.None)
    }
    .width('90%')
    .constraintSize({ maxWidth: 410 })
  }
}
