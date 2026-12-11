/**
 * 丝滑液态玻璃弹性交互控件库（HarmonyOS Spring Motion）
 * 解决普通按钮与分段切换生硬跳变的问题：
 * 1. LiquidSlidingSegment：滑块真正随弹簧惯性横向滑移（curves.springMotion），配微按压形变
 * 2. LiquidSlidingChipBar：多档位（如五档棋力）暖金玻璃光环丝滑横移跟踪
 * 3. SpringPillButton：全圆角弹簧压感按钮（100ms 轻压至 0.94 + 380ms 弹性回弹）
 */
import { curves } from '@kit.ArkUI';
import { AtelierMetrics, AtelierPalette } from '../model/AtelierTheme';

/**
 * 丝滑滑动分段选择器（用于：人机/双人切换、执白/执黑切换）
 */
@Component
export struct LiquidSlidingSegment {
  @Prop options: string[] = [];
  @Prop selectedIndex: number = 0;
  @Prop trackHeight: number = 44;
  @Prop compact: boolean = false;
  @Prop activeFill: string = AtelierPalette.WARM_GOLD;
  @Prop activeTextColor: string = AtelierPalette.FILM_BLACK;
  onSelect: (index: number) => void = () => {};

  @State private trackWidthVp: number = 0;
  @State private pressedIdx: number = -1;

  private getThumbWidth(): number {
    const pad = this.compact ? 3 : 4;
    const count = Math.max(1, this.options.length);
    return Math.max(0, (this.trackWidthVp - pad * 2) / count);
  }

  private getThumbOffsetX(): number {
    return this.selectedIndex * this.getThumbWidth();
  }

  build() {
    Stack({ alignContent: Alignment.Start }) {
      // 滑动高亮液态胶囊滑块（原生 GPU 合成位移动画，带柔和弹性）
      if (this.trackWidthVp > 0 && this.options.length > 0) {
        Row()
          .width(this.getThumbWidth())
          .height(this.trackHeight - (this.compact ? 6 : 8))
          .borderRadius(AtelierMetrics.PILL_RADIUS)
          .backgroundColor(this.activeFill)
          .shadow({
            radius: this.compact ? 10 : 18,
            color: this.activeFill === AtelierPalette.WARM_GOLD
              ? 'rgba(228, 192, 99, 0.30)'
              : 'rgba(243, 239, 232, 0.18)',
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

      // 前景文字层
      Row() {
        ForEach(this.options, (label: string, idx: number) => {
          Text(label)
            .fontSize(this.compact ? 11.5 : 13.5)
            .fontWeight(this.selectedIndex === idx ? FontWeight.Bold : FontWeight.Medium)
            .fontColor(this.selectedIndex === idx ? this.activeTextColor : AtelierPalette.SILVER)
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
              } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
                this.pressedIdx = -1;
              }
            })
            .onClick(() => {
              if (idx !== this.selectedIndex) {
                this.onSelect(idx);
              }
            })
        }, (label: string, idx: number) => `${idx}_${label}`)
      }
      .width('100%')
      .height('100%')
    }
    .width(this.compact ? 112 : '100%')
    .height(this.trackHeight)
    .padding(this.compact ? 3 : 4)
    .borderRadius(AtelierMetrics.PILL_RADIUS)
    .backgroundColor('rgba(255, 255, 255, 0.06)')
    .border({
      width: 0.7,
      color: 'rgba(255, 255, 255, 0.12)'
    })
    .onAreaChange((_oldVal: Area, newVal: Area) => {
      const w = Number(newVal.width);
      if (w > 10 && Math.abs(w - this.trackWidthVp) > 0.5) {
        this.trackWidthVp = w;
      }
    })
  }
}

/**
 * 多档位液态玻璃滑动光环选择器（用于 Stockfish 5 档棋力：入门 / 进阶 / 俱乐部 / 大师 / 宗师）
 * 选中暖金液态玻璃框随点击丝滑横移并带轻微弹性阻尼，告别生硬闪切
 */
@Component
export struct LiquidSlidingChipBar {
  @Prop labels: string[] = [];
  @Prop selectedIndex: number = 0;
  @Prop barHeight: number = 38;
  onSelect: (index: number) => void = () => {};

  @State private barWidthVp: number = 0;
  @State private pressedIdx: number = -1;

  private getSlotWidth(): number {
    const count = Math.max(1, this.labels.length);
    return Math.max(0, (this.barWidthVp - 4) / count);
  }

  build() {
    Stack({ alignContent: Alignment.Start }) {
      // 底层暗透静态槽位（柔和微衬底）
      Row({ space: 4 }) {
        ForEach(this.labels, (_label: string, idx: number) => {
          Row()
            .layoutWeight(1)
            .height(this.barHeight - 4)
            .borderRadius(AtelierMetrics.PILL_RADIUS)
            .backgroundColor('rgba(255, 255, 255, 0.04)')
        }, (_label: string, idx: number) => `bg_${idx}`)
      }
      .width('100%')
      .height('100%')
      .padding({ left: 2, right: 2 })
      .hitTestBehavior(HitTestMode.None)

      // 丝滑横移的暖金液态玻璃选中框
      if (this.barWidthVp > 0 && this.labels.length > 0) {
        Row()
          .width(this.getSlotWidth() - 2)
          .height(this.barHeight - 4)
          .borderRadius(AtelierMetrics.PILL_RADIUS)
          .backgroundColor('rgba(228, 192, 99, 0.18)')
          .linearGradient({
            angle: 180,
            colors: [
              ['rgba(255, 255, 255, 0.16)', 0.0],
              ['rgba(228, 192, 99, 0.10)', 1.0]
            ]
          })
          .border({
            width: { top: 1.0, bottom: 0.9, left: 0.9, right: 0.9 },
            color: {
              top: 'rgba(239, 206, 120, 0.85)',
              bottom: 'rgba(228, 192, 99, 0.55)',
              left: 'rgba(228, 192, 99, 0.55)',
              right: 'rgba(228, 192, 99, 0.55)'
            }
          })
          .shadow({
            radius: 14,
            color: 'rgba(228, 192, 99, 0.24)',
            offsetX: 0,
            offsetY: 2
          })
          .translate({
            x: 3 + this.selectedIndex * this.getSlotWidth(),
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

      // 选项文字层
      Row() {
        ForEach(this.labels, (label: string, idx: number) => {
          Text(label)
            .fontSize(12)
            .fontWeight(this.selectedIndex === idx ? FontWeight.Bold : FontWeight.Regular)
            .fontColor(this.selectedIndex === idx ? AtelierPalette.WARM_GOLD : AtelierPalette.SILVER)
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
              } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
                this.pressedIdx = -1;
              }
            })
            .onClick(() => {
              if (idx !== this.selectedIndex) {
                this.onSelect(idx);
              }
            })
        }, (label: string, idx: number) => `${idx}_${label}`)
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
 * 弹簧液态按压全圆角按钮（用于设定页、弹层、顶部完成/返回等操作按钮）
 */
@Component
export struct SpringPillButton {
  @Prop label: string = '';
  @Prop styleVariant: string = 'glass'; // 'gold' | 'glass' | 'subtle'
  @Prop btnHeight: number = 46;
  @Prop fontSizeVp: number = 13.5;
  onAction: () => void = () => {};

  @State private isPressed: boolean = false;

  build() {
    Row() {
      Text(this.label)
        .fontSize(this.fontSizeVp)
        .fontWeight(this.styleVariant === 'gold' ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(
          this.styleVariant === 'gold'
            ? AtelierPalette.FILM_BLACK
            : (this.styleVariant === 'subtle' ? AtelierPalette.WARM_GOLD : AtelierPalette.WARM_WHITE)
        )
        .letterSpacing(0.4)
    }
    .width('100%')
    .height(this.btnHeight)
    .justifyContent(FlexAlign.Center)
    .borderRadius(AtelierMetrics.PILL_RADIUS)
    .backgroundColor(
      this.styleVariant === 'gold'
        ? (this.isPressed ? AtelierPalette.WARM_GOLD_BRIGHT : AtelierPalette.WARM_GOLD)
        : (this.styleVariant === 'subtle'
          ? (this.isPressed ? 'rgba(228, 192, 99, 0.24)' : 'rgba(228, 192, 99, 0.14)')
          : (this.isPressed ? 'rgba(255, 255, 255, 0.18)' : 'rgba(255, 255, 255, 0.09)'))
    )
    .border({
      width: this.styleVariant === 'gold' ? 0 : 0.9,
      color: this.styleVariant === 'subtle'
        ? 'rgba(228, 192, 99, 0.35)'
        : 'rgba(255, 255, 255, 0.24)'
    })
    .shadow(
      this.styleVariant === 'gold'
        ? { radius: 20, color: 'rgba(228, 192, 99, 0.28)', offsetX: 0, offsetY: 6 }
        : { radius: 0, color: Color.Transparent, offsetX: 0, offsetY: 0 }
    )
    .scale({ x: this.isPressed ? 0.945 : 1.0, y: this.isPressed ? 0.945 : 1.0 })
    .animation({
      duration: this.isPressed ? 95 : 380,
      curve: this.isPressed ? Curve.EaseOut : curves.springMotion(0.36, 0.74)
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
