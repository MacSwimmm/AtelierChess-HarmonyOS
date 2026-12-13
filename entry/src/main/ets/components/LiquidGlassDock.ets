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
    .renderGroup(true)
    .hitTestBehavior(HitTestMode.None)
  }
}

/**
 * 唯一主行动胶囊按钮（极致通透水润液态玻璃：素影态为清透翡翠水光玻璃 + 深松柏锐利文字，影金态为透亮琥珀金玻璃）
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
      return this.isPressed ? 'rgba(239, 206, 120, 0.52)' : 'rgba(228, 192, 99, 0.34)';
    }
    return this.isPressed ? 'rgba(24, 102, 82, 0.24)' : 'rgba(24, 102, 82, 0.13)';
  }

  private getPrimaryInkColor(): string {
    return this.t().isDark ? '#FFF8E6' : '#113A2F';
  }

  private getSubInkColor(): string {
    return this.t().isDark ? 'rgba(255, 245, 218, 0.80)' : 'rgba(17, 58, 47, 0.78)';
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Row({ space: 10 }) {
        if (this.icon.length > 0) {
          Text(this.icon)
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.getPrimaryInkColor())
        }
        Column({ space: 1 }) {
          Text(this.label)
            .fontSize(15.5)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.getPrimaryInkColor())
            .letterSpacing(0.4)
          if (this.subLabel.length > 0) {
            Text(this.subLabel)
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.getSubInkColor())
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Text('→')
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.getPrimaryInkColor())
      }
      .width('100%')
      .height(56)
      .padding({ left: 24, right: 22 })
      .borderRadius(AtelierMetrics.PILL_RADIUS)
      .backgroundEffect({
        radius: this.t().isDark ? 6 : 3.2,
        saturation: 2.1,
        brightness: this.t().isDark ? 1.12 : 1.11,
        color: this.getTintedGlassColor()
      })
      .shadow({
        radius: this.isPressed ? 28 : 22,
        color: this.t().isDark ? this.t().accentGlow : 'rgba(20, 56, 46, 0.16)',
        offsetX: 0,
        offsetY: 8
      })

      GlassOpticalRim({
        themeMode: this.themeMode,
        cornerRadius: AtelierMetrics.PILL_RADIUS,
        specularWidth: '70%',
        causticWidth: '52%'
      })
        .hitTestBehavior(HitTestMode.None)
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
        .hitTestBehavior(HitTestMode.None)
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
 * 通用高透光学液态玻璃卡片容器（首页、设置页与长列表复用）
 * - fastGlass = false：完整实时折射（backgroundEffect / 原生 ImmersiveMaterial）
 * - fastGlass = true：专供残局列表等滚动场景，保留完整光学透镜渐层、内外双折射描边与顶部灯丝高光，
 *   配合 renderGroup 硬件离屏缓存，避免每帧多卡并发高斯模糊造成的掉帧卡顿
 */
@Component
export struct LiquidGlassCard {
  @Prop themeMode: ThemeMode = 'light';
  @Prop cardRadius: number = 22;
  @Prop padH: number = 18;
  @Prop padV: number = 6;
  @Prop isSheet: boolean = false;
  @Prop fastGlass: boolean = false;
  @BuilderParam content: () => void;

  private t(): AtelierThemeColors {
    return getAtelierTheme(this.themeMode);
  }

  private getMaterial(): uiMaterial.ImmersiveMaterial | undefined {
    if (this.fastGlass) {
      return undefined;
    }
    return buildHarmonyLiquidGlass(uiMaterial.ImmersiveStyle.ULTRA_THIN, this.t(), false);
  }

  private fastGlassStops(): [ResourceColor, number][] {
    if (this.t().isDark) {
      return [
        ['rgba(34, 46, 72, 0.64)', 0.0],
        ['rgba(14, 20, 35, 0.50)', 0.48],
        ['rgba(30, 36, 52, 0.60)', 1.0]
      ];
    }
    return [
      ['rgba(255, 255, 255, 0.74)', 0.0],
      ['rgba(250, 252, 250, 0.48)', 0.46],
      ['rgba(244, 248, 246, 0.64)', 1.0]
    ];
  }

  @Builder
  private TopSpecularFilament() {
    Row()
      .width('60%')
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
      .hitTestBehavior(HitTestMode.None)
  }

  @Builder
  private BottomCausticFilament() {
    Row()
      .width('44%')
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
      .hitTestBehavior(HitTestMode.None)
  }

  build() {
    if (this.fastGlass) {
      Column() {
        this.content()
      }
      .width('100%')
      .padding({ left: this.padH, right: this.padH, top: this.padV, bottom: this.padV })
      .borderRadius(this.cardRadius)
      .linearGradient({
        angle: 152,
        colors: this.fastGlassStops()
      })
      .border({
        width: { top: 1.4, bottom: 1.0, left: 0.9, right: 0.9 },
        color: {
          top: this.t().glassRimTop,
          bottom: this.t().glassRimBottom,
          left: this.t().glassRimSide,
          right: this.t().glassRimSide
        }
      })
      .overlay(this.TopSpecularFilament(), { align: Alignment.Top })
      .overlay(this.BottomCausticFilament(), { align: Alignment.Bottom })
      .shadow({
        radius: 14,
        color: this.t().isDark ? 'rgba(0, 0, 0, 0.36)' : 'rgba(22, 28, 25, 0.11)',
        offsetX: 0,
        offsetY: 5
      })
      .renderGroup(true)
    } else {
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
      .linearGradient({
        angle: 152,
        colors: glassLensStops(this.t())
      })
      .border({
        width: { top: 1.4, bottom: 1.0, left: 0.9, right: 0.9 },
        color: {
          top: this.t().glassRimTop,
          bottom: this.t().glassRimBottom,
          left: this.t().glassRimSide,
          right: this.t().glassRimSide
        }
      })
      .overlay(this.TopSpecularFilament(), { align: Alignment.Top })
      .overlay(this.BottomCausticFilament(), { align: Alignment.Bottom })
      .systemMaterial(this.getMaterial())
      .shadow({
        radius: this.isSheet ? 36 : 24,
        color: this.t().glassShadow,
        offsetX: 0,
        offsetY: this.isSheet ? 12 : 9
      })
    }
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
        .hitTestBehavior(HitTestMode.None)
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
