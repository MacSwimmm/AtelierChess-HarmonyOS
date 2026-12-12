/**
 * 双主题高透光学液态玻璃控件组（素影日光 × 影金暗场）
 * 三层物理光学架构：
 * 1. 底层实时背景折射（backgroundEffect 低模糊 + 主动提亮，暗色叠加原生 ImmersiveMaterial）
 * 2. 独立斜向菲涅尔透镜光面（152° 入射高光 + 中部全透明 + 底部焦散回光）
 * 3. 内外双折射倒角描边（外层微暗全内反射轮廓 + 内层纯白镜面切边 + 上下灯丝高光）
 */
import { curves, uiMaterial } from '@kit.ArkUI';
import {
  AtelierMetrics,
  AtelierThemeColors,
  buildHarmonyLiquidGlass,
  getAtelierTheme,
  glassBlurRadius,
  glassBrightness,
  glassLensStops,
  glassSaturation,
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
 * 独立光学倒角与菲涅尔折射叠加层（放在 Stack 顶层并透传触摸，绝不被 systemMaterial 覆盖）
 */
@Component
export struct GlassOpticalRim {
  @Prop themeMode: ThemeMode = 'light';
  @Prop cornerRadius: number = AtelierMetrics.PILL_RADIUS;
  @Prop specularWidth: string = '64%';
  @Prop causticWidth: string = '46%';

  private t(): AtelierThemeColors {
    return getAtelierTheme(this.themeMode);
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      // 1. 外层微暗全内反射轮廓 + 152° 斜向光学透镜高光（中部完全通透）
      Row()
        .width('100%')
        .height('100%')
        .borderRadius(this.cornerRadius)
        .linearGradient({
          angle: 152,
          colors: glassLensStops(this.t())
        })
        .border({
          width: { top: 0.7, bottom: 0.85, left: 0.7, right: 0.7 },
          color: {
            top: this.t().glassOuterRimTop,
            bottom: this.t().glassOuterRimBottom,
            left: this.t().glassOuterRimSide,
            right: this.t().glassOuterRimSide
          }
        })

      // 2. 内层 0.7vp 缩进纯白镜面高光切边（立体厚玻璃倒角质感）
      Row()
        .width('100%')
        .height('100%')
        .padding(0.7)
        .borderRadius(this.cornerRadius)
        .border({
          width: { top: 1.5, bottom: 1.0, left: 0.9, right: 0.9 },
          color: {
            top: this.t().glassRimTop,
            bottom: this.t().glassRimBottom,
            left: this.t().glassRimSide,
            right: this.t().glassRimSide
          }
        })

      // 3. 顶部镜面灯丝高光
      Row()
        .width(this.specularWidth)
        .height(1.2)
        .linearGradient({
          angle: 90,
          colors: [
            ['rgba(255, 255, 255, 0.0)', 0.0],
            [this.t().glassSpecularPeak, 0.5],
            ['rgba(255, 255, 255, 0.0)', 1.0]
          ]
        })
        .margin({ top: 1.0 })

      // 4. 底部焦散折射微光
      Column() {
        Blank()
        Row()
          .width(this.causticWidth)
          .height(1.0)
          .linearGradient({
            angle: 90,
            colors: [
              ['rgba(255, 255, 255, 0.0)', 0.0],
              [this.t().glassCausticPeak, 0.5],
              ['rgba(255, 255, 255, 0.0)', 1.0]
            ]
          })
          .margin({ bottom: 1.0 })
      }
      .width('100%')
      .height('100%')
      .alignItems(HorizontalAlign.Center)
    }
    .width('100%')
    .height('100%')
    .borderRadius(this.cornerRadius)
    .clip(true)
    .hitTestBehavior(HitTestMode.None)
  }
}

/**
 * 唯一主行动胶囊按钮（通透染色液态玻璃：素影态为松柏翡翠透亮玻璃白字，影金态为琥珀金透亮玻璃黑字）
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

  private getTintedGlassColor(): string {
    if (this.t().isDark) {
      return this.isPressed ? 'rgba(239, 206, 120, 0.72)' : 'rgba(228, 192, 99, 0.56)';
    }
    return this.isPressed ? 'rgba(32, 92, 78, 0.48)' : 'rgba(22, 76, 63, 0.34)';
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Row({ space: 10 }) {
        if (this.icon.length > 0) {
          Text(this.icon)
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.t().accentTextOnFill)
        }
        Column({ space: 1 }) {
          Text(this.label)
            .fontSize(15.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.t().accentTextOnFill)
            .letterSpacing(0.4)
            .textShadow(
              this.t().isDark
                ? { radius: 0, color: Color.Transparent, offsetX: 0, offsetY: 0 }
                : { radius: 6, color: 'rgba(10, 32, 26, 0.30)', offsetX: 0, offsetY: 1 }
            )
          if (this.subLabel.length > 0) {
            Text(this.subLabel)
              .fontSize(11)
              .fontWeight(FontWeight.Regular)
              .fontColor(this.t().isDark ? 'rgba(5, 6, 10, 0.78)' : 'rgba(255, 255, 255, 0.90)')
              .textShadow(
                this.t().isDark
                  ? { radius: 0, color: Color.Transparent, offsetX: 0, offsetY: 0 }
                  : { radius: 4, color: 'rgba(10, 32, 26, 0.26)', offsetX: 0, offsetY: 1 }
              )
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Text('→')
          .fontSize(17)
          .fontWeight(FontWeight.Regular)
          .fontColor(this.t().accentTextOnFill)
      }
      .width('100%')
      .height(56)
      .padding({ left: 24, right: 22 })
      .borderRadius(AtelierMetrics.PILL_RADIUS)
      .backgroundEffect({
        radius: glassBlurRadius(false, this.t().isDark),
        saturation: glassSaturation(this.t()),
        brightness: this.t().isDark ? 1.08 : 1.05,
        color: this.getTintedGlassColor()
      })
      .shadow({
        radius: this.isPressed ? 32 : 24,
        color: this.t().accentGlow,
        offsetX: 0,
        offsetY: 8
      })

      GlassOpticalRim({
        themeMode: this.themeMode,
        cornerRadius: AtelierMetrics.PILL_RADIUS,
        specularWidth: '68%',
        causticWidth: '50%'
      })
    }
    .width('100%')
    .height(56)
    .scale({ x: this.isPressed ? 0.975 : 1.0, y: this.isPressed ? 0.975 : 1.0 })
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
 * 双主题高透光学液态玻璃胶囊按钮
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
    return buildHarmonyLiquidGlass(uiMaterial.ImmersiveStyle.ULTRA_THIN, this.t(), true);
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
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
      .height(56)
      .padding({ left: 22, right: 22 })
      .borderRadius(AtelierMetrics.PILL_RADIUS)
      .backgroundEffect({
        radius: glassBlurRadius(false, this.t().isDark),
        saturation: glassSaturation(this.t()),
        brightness: glassBrightness(this.t()),
        color: this.isPressed ? this.t().glassClearPressed : this.t().glassClearFill
      })
      .systemMaterial(this.getMaterial())
      .shadow({
        radius: 26,
        color: this.t().glassShadow,
        offsetX: 0,
        offsetY: 10
      })

      GlassOpticalRim({
        themeMode: this.themeMode,
        cornerRadius: AtelierMetrics.PILL_RADIUS,
        specularWidth: '64%',
        causticWidth: '46%'
      })
    }
    .width('100%')
    .height(56)
    .scale({ x: this.isPressed ? 0.965 : 1.0, y: this.isPressed ? 0.965 : 1.0 })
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
            ? (this.t().isDark ? 'rgba(154, 166, 184, 0.34)' : 'rgba(54, 62, 58, 0.34)')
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
            ? (this.t().isDark ? 'rgba(154, 166, 184, 0.34)' : 'rgba(54, 62, 58, 0.34)')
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
          ? (this.t().isDark ? 'rgba(255, 255, 255, 0.14)' : 'rgba(35, 89, 76, 0.08)')
          : Color.Transparent)
    )
    .border({
      width: this.isActive ? 0.85 : 0,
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
 * 通用高透光学液态玻璃卡片容器（首页与设置页分组复用）
 */
@Component
export struct LiquidGlassCard {
  @Prop themeMode: ThemeMode = 'light';
  @Prop cardRadius: number = 22;
  @Prop padH: number = 18;
  @Prop padV: number = 6;
  @Prop isSheet: boolean = false;
  @BuilderParam content: () => void;

  @State private measuredHeight: number = 0;

  private t(): AtelierThemeColors {
    return getAtelierTheme(this.themeMode);
  }

  private getMaterial(): uiMaterial.ImmersiveMaterial | undefined {
    return buildHarmonyLiquidGlass(uiMaterial.ImmersiveStyle.ULTRA_THIN, this.t(), false);
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Column() {
        this.content()
      }
      .width('100%')
      .padding({ left: this.padH, right: this.padH, top: this.padV, bottom: this.padV })
      .borderRadius(this.cardRadius)
      .backgroundEffect({
        radius: glassBlurRadius(this.isSheet, this.t().isDark),
        saturation: glassSaturation(this.t()),
        brightness: glassBrightness(this.t()),
        color: this.isSheet ? this.t().glassSheetFill : this.t().glassClearFill
      })
      .systemMaterial(this.getMaterial())
      .shadow({
        radius: this.isSheet ? 40 : 28,
        color: this.t().glassShadow,
        offsetX: 0,
        offsetY: this.isSheet ? 14 : 10
      })
      .onAreaChange((_oldVal: Area, newVal: Area) => {
        const h = Number(newVal.height);
        if (h > 4 && Math.abs(h - this.measuredHeight) > 0.5) {
          this.measuredHeight = h;
        }
      })

      if (this.measuredHeight > 0) {
        Row() {
          GlassOpticalRim({
            themeMode: this.themeMode,
            cornerRadius: this.cardRadius,
            specularWidth: '60%',
            causticWidth: '44%'
          })
        }
        .width('100%')
        .height(this.measuredHeight)
        .hitTestBehavior(HitTestMode.None)
      }
    }
    .width('100%')
  }
}

/**
 * 底部悬浮高透光学液态玻璃控制胶囊（下方实拍石材叶影 / 暗场流光实时透射）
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
    return buildHarmonyLiquidGlass(uiMaterial.ImmersiveStyle.ULTRA_THIN, this.t(), true);
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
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
        radius: glassBlurRadius(false, this.t().isDark),
        saturation: glassSaturation(this.t()),
        brightness: glassBrightness(this.t()),
        color: this.t().glassDockFill
      })
      .systemMaterial(this.getMaterial())
      .shadow({
        radius: 30,
        color: this.t().glassShadow,
        offsetX: 0,
        offsetY: 12
      })
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Down) {
          this.dockPressed = true;
        } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
          this.dockPressed = false;
        }
      })

      GlassOpticalRim({
        themeMode: this.themeMode,
        cornerRadius: AtelierMetrics.PILL_RADIUS,
        specularWidth: '72%',
        causticWidth: '54%'
      })
    }
    .width('90%')
    .height(60)
    .constraintSize({ maxWidth: 410 })
    .scale({ x: this.dockPressed ? 0.975 : 1.0, y: this.dockPressed ? 0.96 : 1.0 })
    .animation({
      duration: this.dockPressed ? AtelierMetrics.GLASS_PRESS_MS : AtelierMetrics.GLASS_SPRING_MS,
      curve: this.dockPressed ? Curve.EaseOut : curves.springMotion(0.38, 0.74)
    })
  }
}
