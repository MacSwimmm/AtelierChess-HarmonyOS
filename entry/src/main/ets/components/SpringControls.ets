/**
 * 冰川蓝白丝滑液态弹性交互控件库（HarmonyOS Spring Motion）
 * 1. LiquidSlidingSegment：蔚蓝/纯白液态胶囊弹簧横移分段器
 * 2. LiquidSlidingChipBar：五档棋力蔚蓝晶透玻璃光环丝滑横移
 * 3. SpringPillButton：全圆角弹簧压感按钮
 */
import { curves } from '@kit.ArkUI';
import { AtelierMetrics, AtelierPalette } from '../model/AtelierTheme';

@Component
export struct LiquidSlidingSegment {
  @Prop options: string[] = [];
  @Prop selectedIndex: number = 0;
  @Prop trackHeight: number = 44;
  @Prop compact: boolean = false;
  @Prop activeFill: string = AtelierPalette.AZURE;
  @Prop activeTextColor: string = AtelierPalette.SURFACE_PURE;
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
      // 滑动高亮液态胶囊滑块
      if (this.trackWidthVp > 0 && this.options.length > 0) {
        Row()
          .width(this.getThumbWidth())
          .height(this.trackHeight - (this.compact ? 6 : 8))
          .borderRadius(AtelierMetrics.PILL_RADIUS)
          .backgroundColor(this.activeFill)
          .shadow({
            radius: this.compact ? 10 : 18,
            color: this.activeFill === AtelierPalette.AZURE
              ? 'rgba(30, 110, 235, 0.28)'
              : 'rgba(15, 52, 108, 0.14)',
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
            .fontColor(this.selectedIndex === idx ? this.activeTextColor : AtelierPalette.INK_MUTED)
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
    .backgroundColor('rgba(30, 110, 235, 0.08)')
    .border({
      width: 0.8,
      color: 'rgba(255, 255, 255, 0.72)'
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
  onSelect: (index: number) => void = () => {};

  @State private barWidthVp: number = 0;
  @State private pressedIdx: number = -1;

  private getSlotWidth(): number {
    const count = Math.max(1, this.labels.length);
    return Math.max(0, (this.barWidthVp - 4) / count);
  }

  build() {
    Stack({ alignContent: Alignment.Start }) {
      // 底层轻盈冰白槽位
      Row({ space: 4 }) {
        ForEach(this.labels, (_label: string, idx: number) => {
          Row()
            .layoutWeight(1)
            .height(this.barHeight - 4)
            .borderRadius(AtelierMetrics.PILL_RADIUS)
            .backgroundColor('rgba(30, 110, 235, 0.05)')
        }, (_label: string, idx: number) => `bg_${idx}`)
      }
      .width('100%')
      .height('100%')
      .padding({ left: 2, right: 2 })
      .hitTestBehavior(HitTestMode.None)

      // 丝滑横移的晶透冰蓝选中光环
      if (this.barWidthVp > 0 && this.labels.length > 0) {
        Row()
          .width(this.getSlotWidth() - 2)
          .height(this.barHeight - 4)
          .borderRadius(AtelierMetrics.PILL_RADIUS)
          .backgroundColor('rgba(255, 255, 255, 0.84)')
          .linearGradient({
            angle: 180,
            colors: [
              ['rgba(255, 255, 255, 0.96)', 0.0],
              ['rgba(220, 236, 255, 0.72)', 1.0]
            ]
          })
          .border({
            width: { top: 1.1, bottom: 0.9, left: 0.9, right: 0.9 },
            color: {
              top: 'rgba(255, 255, 255, 1.0)',
              bottom: 'rgba(30, 110, 235, 0.45)',
              left: 'rgba(30, 110, 235, 0.34)',
              right: 'rgba(30, 110, 235, 0.34)'
            }
          })
          .shadow({
            radius: 12,
            color: 'rgba(30, 110, 235, 0.20)',
            offsetX: 0,
            offsetY: 3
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
            .fontWeight(this.selectedIndex === idx ? FontWeight.Bold : FontWeight.Medium)
            .fontColor(this.selectedIndex === idx ? AtelierPalette.AZURE_DEEP : AtelierPalette.INK_MUTED)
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

@Component
export struct SpringPillButton {
  @Prop label: string = '';
  @Prop styleVariant: string = 'glass'; // 'primary' | 'glass' | 'subtle'
  @Prop btnHeight: number = 46;
  @Prop fontSizeVp: number = 13.5;
  onAction: () => void = () => {};

  @State private isPressed: boolean = false;

  build() {
    Row() {
      Text(this.label)
        .fontSize(this.fontSizeVp)
        .fontWeight(this.styleVariant === 'primary' ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(
          this.styleVariant === 'primary'
            ? AtelierPalette.SURFACE_PURE
            : (this.styleVariant === 'subtle' ? AtelierPalette.AZURE_DEEP : AtelierPalette.INK_PRIMARY)
        )
        .letterSpacing(0.4)
    }
    .width('100%')
    .height(this.btnHeight)
    .justifyContent(FlexAlign.Center)
    .borderRadius(AtelierMetrics.PILL_RADIUS)
    .backgroundColor(
      this.styleVariant === 'primary'
        ? (this.isPressed ? AtelierPalette.AZURE_BRIGHT : AtelierPalette.AZURE)
        : (this.styleVariant === 'subtle'
          ? (this.isPressed ? 'rgba(30, 110, 235, 0.20)' : 'rgba(30, 110, 235, 0.11)')
          : (this.isPressed ? 'rgba(255, 255, 255, 0.88)' : 'rgba(255, 255, 255, 0.62)'))
    )
    .border({
      width: this.styleVariant === 'primary' ? 0 : 1.0,
      color: this.styleVariant === 'subtle'
        ? 'rgba(30, 110, 235, 0.28)'
        : 'rgba(255, 255, 255, 0.92)'
    })
    .shadow(
      this.styleVariant === 'primary'
        ? { radius: 20, color: 'rgba(30, 110, 235, 0.28)', offsetX: 0, offsetY: 6 }
        : { radius: 14, color: 'rgba(15, 52, 108, 0.08)', offsetX: 0, offsetY: 4 }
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
