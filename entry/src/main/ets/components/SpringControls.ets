/**
 * 双主题自适应丝滑液态弹性交互控件库（HarmonyOS Spring Motion）
 * 1. LiquidSlidingSegment：弹簧滑动液态分段器（支持素影浅色 & 影金暗色）
 * 2. LiquidSlidingChipBar：五档棋力晶透玻璃光环丝滑横移
 * 3. SpringPillButton：全圆角弹簧压感按钮
 */
import { curves } from '@kit.ArkUI';
import {
  AtelierMetrics,
  AtelierThemeColors,
  getAtelierTheme,
  ThemeMode
} from '../model/AtelierTheme';
import { feedbackService } from '../service/FeedbackService';

@Component
export struct LiquidSlidingSegment {
  @Prop options: string[] = [];
  @Prop selectedIndex: number = 0;
  @Prop trackHeight: number = 44;
  @Prop compact: boolean = false;
  @Prop themeMode: ThemeMode = 'light';
  @Prop useAccentThumb: boolean = true;
  onSelect: (index: number) => void = () => {};

  @State private trackWidthVp: number = 0;
  @State private pressedIdx: number = -1;

  private t(): AtelierThemeColors {
    return getAtelierTheme(this.themeMode);
  }

  private getThumbWidth(): number {
    const pad = this.compact ? 3 : 4;
    const count = Math.max(1, this.options.length);
    return Math.max(0, (this.trackWidthVp - pad * 2) / count);
  }

  private getSafeSelectedIndex(): number {
    if (this.options.length === 0) {
      return 0;
    }
    return Math.max(0, Math.min(this.options.length - 1, this.selectedIndex));
  }

  private getThumbOffsetX(): number {
    return this.getSafeSelectedIndex() * this.getThumbWidth();
  }

  build() {
    Stack({ alignContent: Alignment.Start }) {
      if (this.trackWidthVp > 0 && this.options.length > 0) {
        Row()
          .width(this.getThumbWidth())
          .height(this.trackHeight - (this.compact ? 6 : 8))
          .borderRadius(AtelierMetrics.PILL_RADIUS)
          .backgroundColor(this.useAccentThumb ? this.t().accent : this.t().segmentCompactThumbBg)
          .shadow({
            radius: this.compact ? 10 : 18,
            color: this.useAccentThumb ? this.t().accentGlow : this.t().pillGlassShadow,
            offsetX: 0,
            offsetY: 3
          })
          .translate({ x: this.getThumbOffsetX(), y: 0 })
          .scale({
            x: this.pressedIdx >= 0 ? 0.96 : 1.0,
            y: this.pressedIdx >= 0 ? 0.94 : 1.0
          })
          .animation({
            curve: curves.springMotion(0.34, 0.80)
          })
          .hitTestBehavior(HitTestMode.None)
      }

      Row() {
        ForEach(this.options, (label: string, idx: number) => {
          Text(label)
            .fontSize(this.compact ? 11.5 : 13.5)
            .fontWeight(this.selectedIndex === idx ? FontWeight.Bold : FontWeight.Medium)
            .fontColor(
              this.selectedIndex === idx
                ? (this.useAccentThumb ? this.t().accentTextOnFill : this.t().segmentCompactThumbText)
                : this.t().inkMuted
            )
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .height('100%')
            .scale({
              x: this.pressedIdx === idx ? 0.94 : 1.0,
              y: this.pressedIdx === idx ? 0.94 : 1.0
            })
            .animation({ duration: 180, curve: Curve.EaseOut })
            .onTouch((event: TouchEvent) => {
              if (event.type === TouchType.Down) {
                this.pressedIdx = idx;
                feedbackService.tap();
              } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
                this.pressedIdx = -1;
              }
            })
            .onClick(() => {
              if (idx !== this.selectedIndex) {
                this.onSelect(idx);
              }
            })
        }, (label: string, idx: number) => `seg_${idx}_${label}`)
      }
      .width('100%')
      .height('100%')
    }
    .width(this.compact ? 112 : '100%')
    .height(this.trackHeight)
    .padding(this.compact ? 3 : 4)
    .borderRadius(AtelierMetrics.PILL_RADIUS)
    .backgroundColor(this.t().segmentTrackBg)
    .border({
      width: 0.8,
      color: this.t().segmentTrackBorder
    })
    .onAreaChange((_oldVal: Area, newVal: Area) => {
      const w = Number(newVal.width);
      if (w > 10 && Math.abs(w - this.trackWidthVp) > 0.5) {
        this.trackWidthVp = w;
      }
    })
  }
}

@Component
export struct LiquidSlidingChipBar {
  @Prop labels: string[] = [];
  @Prop selectedIndex: number = 0;
  @Prop barHeight: number = 38;
  @Prop themeMode: ThemeMode = 'light';
  onSelect: (index: number) => void = () => {};

  @State private barWidthVp: number = 0;
  @State private pressedIdx: number = -1;

  private t(): AtelierThemeColors {
    return getAtelierTheme(this.themeMode);
  }

  private getSafeSelectedIndex(): number {
    if (this.labels.length === 0) {
      return 0;
    }
    return Math.max(0, Math.min(this.labels.length - 1, this.selectedIndex));
  }

  private getPillWidth(): number {
    const count = Math.max(1, this.labels.length);
    const totalGaps = Math.max(0, count - 1) * 4;
    return Math.max(0, (this.barWidthVp - 4 - totalGaps) / count);
  }

  private getThumbOffsetX(): number {
    const idx = this.getSafeSelectedIndex();
    return 2 + idx * (this.getPillWidth() + 4);
  }

  build() {
    Stack({ alignContent: Alignment.Start }) {
      Row({ space: 4 }) {
        ForEach(this.labels, (_label: string, idx: number) => {
          Row()
            .layoutWeight(1)
            .height(this.barHeight - 4)
            .borderRadius(AtelierMetrics.PILL_RADIUS)
            .backgroundColor(this.t().chipIdleBg)
        }, (_label: string, idx: number) => `chip_bg_${idx}`)
      }
      .width('100%')
      .height('100%')
      .padding({ left: 2, right: 2 })
      .hitTestBehavior(HitTestMode.None)

      if (this.barWidthVp > 0 && this.labels.length > 0) {
        Row()
          .width(this.getPillWidth())
          .height(this.barHeight - 4)
          .borderRadius(AtelierMetrics.PILL_RADIUS)
          .backgroundColor(this.t().chipActiveBg)
          .linearGradient({
            angle: 180,
            colors: [
              [this.t().chipActiveGradTop, 0.0],
              [this.t().chipActiveGradBottom, 1.0]
            ]
          })
          .border({
            width: { top: 1.1, bottom: 0.9, left: 0.9, right: 0.9 },
            color: {
              top: this.t().chipActiveBorderTop,
              bottom: this.t().chipActiveBorderOther,
              left: this.t().chipActiveBorderOther,
              right: this.t().chipActiveBorderOther
            }
          })
          .shadow({
            radius: 12,
            color: this.t().chipActiveShadow,
            offsetX: 0,
            offsetY: 3
          })
          .translate({
            x: this.getThumbOffsetX(),
            y: 0
          })
          .scale({
            x: this.pressedIdx >= 0 ? 0.95 : 1.0,
            y: this.pressedIdx >= 0 ? 0.93 : 1.0
          })
          .animation({
            curve: curves.springMotion(0.32, 0.76)
          })
          .hitTestBehavior(HitTestMode.None)
      }

      Row({ space: 4 }) {
        ForEach(this.labels, (label: string, idx: number) => {
          Text(label)
            .fontSize(12)
            .fontWeight(this.selectedIndex === idx ? FontWeight.Bold : FontWeight.Medium)
            .fontColor(this.selectedIndex === idx ? this.t().chipActiveText : this.t().inkMuted)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .height('100%')
            .scale({
              x: this.pressedIdx === idx ? 0.92 : 1.0,
              y: this.pressedIdx === idx ? 0.92 : 1.0
            })
            .animation({ duration: 160, curve: Curve.EaseOut })
            .onTouch((event: TouchEvent) => {
              if (event.type === TouchType.Down) {
                this.pressedIdx = idx;
                feedbackService.tap();
              } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
                this.pressedIdx = -1;
              }
            })
            .onClick(() => {
              if (idx !== this.selectedIndex) {
                this.onSelect(idx);
              }
            })
        }, (label: string, idx: number) => `chip_${idx}_${label}`)
      }
      .width('100%')
      .height('100%')
      .padding({ left: 2, right: 2 })
    }
    .width('100%')
    .height(this.barHeight)
    .onAreaChange((_oldVal: Area, newVal: Area) => {
      const w = Number(newVal.width);
      if (w > 10 && Math.abs(w - this.barWidthVp) > 0.5) {
        this.barWidthVp = w;
      }
    })
  }
}

/**
 * 液态玻璃弹簧开关（按压时滑块横向拉伸，松手弹簧回弹归位）
 */
@Component
export struct LiquidGlassToggle {
  @Prop isOn: boolean = false;
  @Prop themeMode: ThemeMode = 'light';
  onToggle: (next: boolean) => void = () => {};

  @State private isPressed: boolean = false;

  private readonly trackW: number = 54;
  private readonly trackH: number = 32;
  private readonly thumbSize: number = 26;

  private t(): AtelierThemeColors {
    return getAtelierTheme(this.themeMode);
  }

  private getThumbWidth(): number {
    return this.isPressed ? this.thumbSize + 6 : this.thumbSize;
  }

  private getThumbX(): number {
    const pad = (this.trackH - this.thumbSize) / 2;
    return this.isOn ? this.trackW - pad - this.getThumbWidth() : pad;
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Row()
        .width(this.getThumbWidth())
        .height(this.thumbSize)
        .borderRadius(AtelierMetrics.PILL_RADIUS)
        .linearGradient({
          angle: 180,
          colors: [['#FFFFFF', 0.0], [this.t().isDark ? '#E9E4DA' : '#F2F3EE', 1.0]]
        })
        .shadow({ radius: 8, color: 'rgba(0, 0, 0, 0.16)', offsetX: 0, offsetY: 2 })
        .translate({ x: this.getThumbX(), y: (this.trackH - this.thumbSize) / 2 })
        .animation({ curve: curves.springMotion(0.32, 0.72) })
        .hitTestBehavior(HitTestMode.None)
    }
    .width(this.trackW)
    .height(this.trackH)
    .borderRadius(AtelierMetrics.PILL_RADIUS)
    .backgroundColor(this.isOn ? this.t().accent : this.t().segmentTrackBg)
    .border({
      width: { top: 1.0, bottom: 0.7, left: 0.7, right: 0.7 },
      color: {
        top: this.isOn ? 'rgba(255, 255, 255, 0.55)' : this.t().segmentTrackBorder,
        bottom: this.isOn ? this.t().accentDeep : this.t().segmentTrackBorder,
        left: this.isOn ? 'rgba(255, 255, 255, 0.25)' : this.t().segmentTrackBorder,
        right: this.isOn ? 'rgba(255, 255, 255, 0.25)' : this.t().segmentTrackBorder
      }
    })
    .shadow(this.isOn
      ? { radius: 14, color: this.t().accentGlow, offsetX: 0, offsetY: 3 }
      : { radius: 0, color: Color.Transparent, offsetX: 0, offsetY: 0 })
    .animation({ duration: 240, curve: Curve.EaseOut })
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.isPressed = true;
        feedbackService.tap();
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.isPressed = false;
      }
    })
    .onClick(() => {
      this.onToggle(!this.isOn);
    })
  }
}

@Component
export struct SpringPillButton {
  @Prop label: string = '';
  @Prop styleVariant: string = 'glass'; // 'primary' | 'glass' | 'subtle'
  @Prop btnHeight: number = 46;
  @Prop fontSizeVp: number = 13.5;
  @Prop themeMode: ThemeMode = 'light';
  onAction: () => void = () => {};

  @State private isPressed: boolean = false;

  private t(): AtelierThemeColors {
    return getAtelierTheme(this.themeMode);
  }

  build() {
    Row() {
      Text(this.label)
        .fontSize(this.fontSizeVp)
        .fontWeight(this.styleVariant === 'primary' ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(
          this.styleVariant === 'primary'
            ? this.t().accentTextOnFill
            : (this.styleVariant === 'subtle'
              ? (this.t().isDark ? this.t().accent : this.t().accentDeep)
              : this.t().inkPrimary)
        )
        .letterSpacing(0.4)
    }
    .width('100%')
    .height(this.btnHeight)
    .justifyContent(FlexAlign.Center)
    .borderRadius(AtelierMetrics.PILL_RADIUS)
    .backgroundColor(
      this.styleVariant === 'primary'
        ? (this.isPressed ? this.t().accentBright : this.t().accent)
        : (this.styleVariant === 'subtle'
          ? (this.isPressed ? this.t().accentSoftBorder : this.t().accentSoftFill)
          : (this.isPressed ? this.t().pillGlassPressed : this.t().pillGlassBg))
    )
    .border({
      width: this.styleVariant === 'primary' ? 0 : 1.0,
      color: this.styleVariant === 'subtle'
        ? this.t().accentSoftBorder
        : this.t().pillGlassBorder
    })
    .shadow(
      this.styleVariant === 'primary'
        ? { radius: 20, color: this.t().accentGlow, offsetX: 0, offsetY: 6 }
        : { radius: 14, color: this.t().pillGlassShadow, offsetX: 0, offsetY: 4 }
    )
    .scale({ x: this.isPressed ? 0.945 : 1.0, y: this.isPressed ? 0.945 : 1.0 })
    .animation({
      duration: this.isPressed ? 95 : 380,
      curve: this.isPressed ? Curve.EaseOut : curves.springMotion(0.36, 0.74)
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
