/**
 * 清新冰川蓝白光影氛围背景层（Glacial Sky Light Stage）
 * 作用：
 * 1. 以清澈瓷白雾蓝渐变打底，保持空间轻盈、通透、洁净
 * 2. 在悬浮液态玻璃胶囊与卡片正下方绘制柔和流动的蔚蓝/冰青光学色带与极细空间透视线，
 *    使浅色晶透液态玻璃产生极其清澈、明亮的水晶折射层次。
 */
@Component
export struct CinematicBackdrop {
  @Prop @Watch('drawStage') variant: string = 'home'; // 'home' | 'game'

  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);

  build() {
    Canvas(this.ctx)
      .width('100%')
      .height('100%')
      .hitTestBehavior(HitTestMode.None)
      .onReady(() => {
        this.drawStage();
      })
      .onAreaChange(() => {
        this.drawStage();
      })
  }

  private drawStage(): void {
    const w = this.ctx.width;
    const h = this.ctx.height;
    if (w <= 0 || h <= 0) {
      return;
    }
    const ctx = this.ctx;

    // 1. 清爽晨雾蓝白纵向基底渐变
    const baseGrad = ctx.createLinearGradient(0, 0, 0, h);
    baseGrad.addColorStop(0.0, '#E8F2FC');
    baseGrad.addColorStop(0.45, '#F6FAFF');
    baseGrad.addColorStop(1.0, '#DDEBF9');
    ctx.fillStyle = baseGrad;
    ctx.fillRect(0, 0, w, h);

    if (this.variant === 'home') {
      // 首页：右上晴空蔚蓝光晕 + 中左冰川清透光晕 + 底部玻璃折射柔光
      this.drawRadialGlow(ctx, w * 0.84, h * 0.20, w * 0.76, 'rgba(56, 145, 245, 0.26)', 'rgba(56, 145, 245, 0.0)');
      this.drawRadialGlow(ctx, w * 0.14, h * 0.44, w * 0.68, 'rgba(72, 198, 224, 0.18)', 'rgba(72, 198, 224, 0.0)');
      this.drawRadialGlow(ctx, w * 0.50, h * 0.84, w * 0.72, 'rgba(30, 110, 235, 0.20)', 'rgba(30, 110, 235, 0.0)');

      // 首页远景极细冰蓝透视网格线（赋予空间通透景深与玻璃折射参照）
      this.drawPerspectiveGrid(ctx, w, h, h * 0.56, 0.13);

      // 首页大型冰雕骑士线稿剪影
      this.drawHeroKnightWatermark(ctx, w * 0.74, h * 0.34, Math.min(w, h) * 0.46);

      // 底部液态玻璃背后的蔚蓝流光弧（穿过玻璃卡片营造晶透感）
      ctx.save();
      const homeArc = ctx.createLinearGradient(0, h * 0.74, w, h * 0.74);
      homeArc.addColorStop(0.0, 'rgba(56, 145, 245, 0.04)');
      homeArc.addColorStop(0.35, 'rgba(30, 110, 235, 0.30)');
      homeArc.addColorStop(0.70, 'rgba(64, 192, 224, 0.28)');
      homeArc.addColorStop(1.0, 'rgba(64, 192, 224, 0.04)');
      ctx.strokeStyle = homeArc;
      ctx.lineWidth = 26;
      ctx.beginPath();
      ctx.moveTo(-20, h * 0.76);
      ctx.bezierCurveTo(w * 0.32, h * 0.68, w * 0.68, h * 0.82, w + 20, h * 0.72);
      ctx.stroke();
      ctx.restore();
    } else {
      // 对弈舞台：上部极致洁净留白 + 底部专为悬浮晶透液态玻璃胶囊打造的蔚蓝/冰青光学折射光带
      this.drawRadialGlow(ctx, w * 0.50, h * 0.04, w * 0.60, 'rgba(56, 145, 245, 0.16)', 'rgba(56, 145, 245, 0.0)');
      this.drawRadialGlow(ctx, w * 0.24, h * 0.90, w * 0.52, 'rgba(30, 110, 235, 0.30)', 'rgba(30, 110, 235, 0.0)');
      this.drawRadialGlow(ctx, w * 0.78, h * 0.90, w * 0.52, 'rgba(52, 186, 218, 0.28)', 'rgba(52, 186, 218, 0.0)');

      ctx.save();
      ctx.strokeStyle = 'rgba(30, 110, 235, 0.10)';
      ctx.lineWidth = 1;
      const bandTop = h * 0.82;
      for (let i = 0; i < 6; i++) {
        const y = bandTop + i * ((h - bandTop) / 6);
        ctx.beginPath();
        ctx.moveTo(0, y);
        ctx.lineTo(w, y);
        ctx.stroke();
      }
      // 柔和流动的蔚蓝 → 天青光学带横穿底部玻璃胶囊正后方
      const arcGrad = ctx.createLinearGradient(0, h * 0.90, w, h * 0.90);
      arcGrad.addColorStop(0.0, 'rgba(30, 110, 235, 0.06)');
      arcGrad.addColorStop(0.28, 'rgba(30, 110, 235, 0.56)');
      arcGrad.addColorStop(0.54, 'rgba(92, 174, 248, 0.48)');
      arcGrad.addColorStop(0.76, 'rgba(52, 192, 220, 0.54)');
      arcGrad.addColorStop(1.0, 'rgba(52, 192, 220, 0.06)');
      ctx.strokeStyle = arcGrad;
      ctx.lineWidth = 24;
      ctx.beginPath();
      ctx.moveTo(-20, h * 0.93);
      ctx.bezierCurveTo(w * 0.30, h * 0.85, w * 0.68, h * 0.96, w + 20, h * 0.88);
      ctx.stroke();
      ctx.restore();
    }
  }

  private drawRadialGlow(
    ctx: CanvasRenderingContext2D,
    cx: number,
    cy: number,
    radius: number,
    innerColor: string,
    outerColor: string
  ): void {
    const grad = ctx.createRadialGradient(cx, cy, 0, cx, cy, radius);
    grad.addColorStop(0, innerColor);
    grad.addColorStop(1, outerColor);
    ctx.fillStyle = grad;
    ctx.beginPath();
    ctx.arc(cx, cy, radius, 0, Math.PI * 2);
    ctx.fill();
  }

  private drawPerspectiveGrid(
    ctx: CanvasRenderingContext2D,
    w: number,
    h: number,
    horizonY: number,
    alpha: number
  ): void {
    ctx.save();
    ctx.strokeStyle = `rgba(30, 110, 235, ${alpha})`;
    ctx.lineWidth = 0.8;

    const vx = w * 0.5;
    for (let i = -5; i <= 5; i++) {
      ctx.beginPath();
      ctx.moveTo(vx + i * (w * 0.06), horizonY);
      ctx.lineTo(vx + i * (w * 0.28), h);
      ctx.stroke();
    }

    for (let j = 0; j <= 7; j++) {
      const t = Math.pow(j / 7, 1.85);
      const y = horizonY + t * (h - horizonY);
      ctx.beginPath();
      ctx.moveTo(0, y);
      ctx.lineTo(w, y);
      ctx.stroke();
    }
    ctx.restore();
  }

  private drawHeroKnightWatermark(
    ctx: CanvasRenderingContext2D,
    cx: number,
    cy: number,
    size: number
  ): void {
    const s = size / 100.0;
    ctx.save();
    ctx.translate(cx, cy);
    ctx.scale(s, s);

    // 清透冰蓝外光环
    ctx.strokeStyle = 'rgba(30, 110, 235, 0.20)';
    ctx.lineWidth = 1.4;
    ctx.beginPath();
    ctx.arc(0, 0, 56, 0, Math.PI * 2);
    ctx.stroke();

    ctx.strokeStyle = 'rgba(30, 110, 235, 0.10)';
    ctx.lineWidth = 0.9;
    ctx.beginPath();
    ctx.arc(0, 0, 72, 0, Math.PI * 2);
    ctx.stroke();

    // 冰雕骑士剪影
    ctx.beginPath();
    ctx.moveTo(-26, 37);
    ctx.lineTo(26, 37);
    ctx.lineTo(26, 28);
    ctx.lineTo(18, 22);
    ctx.quadraticCurveTo(25, -4, 15, -24);
    ctx.lineTo(4, -36);
    ctx.lineTo(-3, -28);
    ctx.lineTo(-10, -35);
    ctx.lineTo(-13, -21);
    ctx.lineTo(-28, -4);
    ctx.lineTo(-22, 6);
    ctx.lineTo(-8, 1);
    ctx.quadraticCurveTo(-4, 12, -19, 23);
    ctx.lineTo(-26, 28);
    ctx.closePath();

    const fillGrad = ctx.createLinearGradient(-28, -36, 28, 37);
    fillGrad.addColorStop(0, 'rgba(255, 255, 255, 0.72)');
    fillGrad.addColorStop(0.55, 'rgba(130, 184, 248, 0.22)');
    fillGrad.addColorStop(1, 'rgba(30, 110, 235, 0.06)');
    ctx.fillStyle = fillGrad;
    ctx.fill();

    ctx.strokeStyle = 'rgba(30, 110, 235, 0.42)';
    ctx.lineWidth = 1.8;
    ctx.stroke();

    ctx.restore();
  }
}
