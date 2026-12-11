/**
 * Risograph 印刷风与瑞士海报风可复用视觉原语
 * 包含：网点底（HalftoneBed）、套印对位十字标（RegistrationMark）、双墨错位硬阴影按钮（RisoBlockButton）
 */
import { AtelierMetrics, AtelierPalette } from '../model/AtelierTheme';

/**
 * 真实 Canvas 绘制的 15° 倾角 Risograph 网点底
 */
@Component
export struct HalftoneBed {
  @Prop dotColor: string = 'rgba(18, 86, 168, 0.14)';
  @Prop pitch: number = 6;
  @Prop dotRadius: number = 1.05;
  @Prop angleDeg: number = 15;

  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);

  build() {
    Canvas(this.ctx)
      .width('100%')
      .height('100%')
      .hitTestBehavior(HitTestMode.None)
      .onReady(() => {
        this.drawHalftone();
      })
      .onAreaChange(() => {
        this.drawHalftone();
      })
  }

  private drawHalftone(): void {
    const w = this.ctx.width;
    const h = this.ctx.height;
    if (w <= 0 || h <= 0) {
      return;
    }
    this.ctx.clearRect(0, 0, w, h);
    this.ctx.save();
    this.ctx.translate(w / 2, h / 2);
    this.ctx.rotate((this.angleDeg * Math.PI) / 180);

    const diag = Math.sqrt(w * w + h * h);
    const half = diag / 2 + this.pitch;
    this.ctx.fillStyle = this.dotColor;

    for (let y = -half; y <= half; y += this.pitch) {
      for (let x = -half; x <= half; x += this.pitch) {
        this.ctx.beginPath();
        this.ctx.arc(x, y, this.dotRadius, 0, Math.PI * 2);
        this.ctx.fill();
      }
    }
    this.ctx.restore();
  }
}

/**
 * 经典印刷套印对位标：钴蓝圆环叠翠绿十字，中心留空
 */
@Component
export struct RegistrationMark {
  @Prop markSize: number = 20;
  @Prop primaryInk: string = AtelierPalette.COBALT;
  @Prop secondaryInk: string = AtelierPalette.VIRIDIAN;

  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);

  build() {
    Canvas(this.ctx)
      .width(this.markSize)
      .height(this.markSize)
      .hitTestBehavior(HitTestMode.None)
      .onReady(() => {
        this.drawMark();
      })
  }

  private drawMark(): void {
    const s = this.markSize;
    const c = s / 2;
    const r = s * 0.34;
    this.ctx.clearRect(0, 0, s, s);

    // 翠绿十字（中心留空）
    this.ctx.strokeStyle = this.secondaryInk;
    this.ctx.lineWidth = 1.2;
    this.ctx.beginPath();
    this.ctx.moveTo(c, 1);
    this.ctx.lineTo(c, c - r * 0.42);
    this.ctx.moveTo(c, c + r * 0.42);
    this.ctx.lineTo(c, s - 1);
    this.ctx.moveTo(1, c);
    this.ctx.lineTo(c - r * 0.42, c);
    this.ctx.moveTo(c + r * 0.42, c);
    this.ctx.lineTo(s - 1, c);
    this.ctx.stroke();

    // 钴蓝圆环
    this.ctx.strokeStyle = this.primaryInk;
    this.ctx.lineWidth = 1.2;
    this.ctx.beginPath();
    this.ctx.arc(c, c, r, 0, Math.PI * 2);
    this.ctx.stroke();
  }
}

/**
 * SwissPoster × Risograph 双向套印错位硬阴影按钮
 * 静止态：右下钴蓝硬阴影 + 左上翠绿硬阴影（零模糊）
 * 按下态：100ms linear 机械位移 (2, 2)，阴影瞬间归零，底色硬切
 */
@Component
export struct RisoBlockButton {
  @Prop label: string = '';
  @Prop subLabel: string = '';
  @Prop bgColor: string = AtelierPalette.INK;
  @Prop activeBgColor: string = AtelierPalette.COBALT;
  @Prop textColor: string = AtelierPalette.PAPER_CARD;
  @Prop shadowPrimary: string = AtelierPalette.COBALT;
  @Prop shadowSecondary: string = AtelierPalette.VIRIDIAN;
  @Prop fullWidth: boolean = true;
  @Prop compact: boolean = false;
  onAction: () => void = () => {};

  @State private isPressed: boolean = false;

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      // 墨版二：左上翠绿套印偏移层（零模糊硬阴影）
      if (!this.isPressed) {
        Column()
          .width('100%')
          .height(this.compact ? 46 : 64)
          .backgroundColor(this.shadowSecondary)
          .translate({ x: -3, y: -3 })
      }

      // 墨版一：右下钴蓝套印偏移层（零模糊硬阴影）
      if (!this.isPressed) {
        Column()
          .width('100%')
          .height(this.compact ? 46 : 64)
          .backgroundColor(this.shadowPrimary)
          .translate({ x: 4, y: 4 })
      }

      // 按钮主体（零圆角、2px 瑞士硬边框、100ms 线性机械位移）
      Row() {
        Column({ space: 2 }) {
          Text(this.label)
            .fontSize(this.compact ? 14 : 18)
            .fontWeight(FontWeight.Bolder)
            .fontColor(this.textColor)
            .letterSpacing(this.compact ? 1.2 : 0.8)
          if (this.subLabel.length > 0) {
            Text(this.subLabel)
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.textColor)
              .opacity(0.76)
              .letterSpacing(1.4)
          }
        }
        .alignItems(HorizontalAlign.Start)

        Blank()

        Text('→')
          .fontSize(this.compact ? 16 : 22)
          .fontWeight(FontWeight.Bolder)
          .fontColor(this.textColor)
      }
      .width('100%')
      .height(this.compact ? 46 : 64)
      .padding({ left: this.compact ? 16 : 20, right: this.compact ? 16 : 20 })
      .backgroundColor(this.isPressed ? this.activeBgColor : this.bgColor)
      .border({ width: AtelierMetrics.RULE_WIDTH, color: AtelierPalette.INK })
      .borderRadius(AtelierMetrics.POSTER_RADIUS)
      .translate({ x: this.isPressed ? 2 : 0, y: this.isPressed ? 2 : 0 })
      .animation({
        duration: AtelierMetrics.RISO_DURATION_MS,
        curve: Curve.Linear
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
    .width(this.fullWidth ? '100%' : 'auto')
    .padding({ top: 3, left: 3, right: 4, bottom: 4 })
  }
}
