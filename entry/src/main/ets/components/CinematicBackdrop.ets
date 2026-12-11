/**
 * 电影级暗场大气光影背景层（Cinematic Light Stage）
 * 作用：
 * 1. 为 Film Black (#05060a) 营造深邃克制的银幕氛围，避免死黑单调
 * 2. 在悬浮液态玻璃胶囊与卡片正下方提供柔和的暖金/银蓝光学焦散光带与透视细线，
 *    使液态玻璃的背景模糊、边缘亮边折射与通透感极其鲜明清晰。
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

    // 1. 电影影黑基底
    ctx.fillStyle = '#05060A';
    ctx.fillRect(0, 0, w, h);

    if (this.variant === 'home') {
      // 首页：银幕聚光灯（右上方暖金主光 + 中下银蓝冷光 + 底部液态玻璃折射暖金光弧）
      this.drawRadialGlow(ctx, w * 0.82, h * 0.22, w * 0.78, 'rgba(228, 192, 99, 0.24)', 'rgba(228, 192, 99, 0.0)');
      this.drawRadialGlow(ctx, w * 0.16, h * 0.46, w * 0.70, 'rgba(92, 134, 196, 0.20)', 'rgba(92, 134, 196, 0.0)');
      this.drawRadialGlow(ctx, w * 0.52, h * 0.86, w * 0.72, 'rgba(228, 192, 99, 0.18)', 'rgba(228, 192, 99, 0.0)');

      // 首页远景细透视网格线（赋予空间纵深与玻璃折射参照）
      this.drawPerspectiveGrid(ctx, w, h, h * 0.56, 0.09);

      // 首页大型电影级骑士剪影线稿（极克制低透明度，如预告片第一镜）
      this.drawHeroKnightWatermark(ctx, w * 0.74, h * 0.34, Math.min(w, h) * 0.46);

      // 底部电影可读性渐变遮罩（Scrim: rgba(5,6,10,0.78) -> transparent）
      const scrim = ctx.createLinearGradient(0, h, 0, h * 0.44);
      scrim.addColorStop(0.0, 'rgba(5, 6, 10, 0.72)');
      scrim.addColorStop(0.55, 'rgba(5, 6, 10, 0.25)');
      scrim.addColorStop(1.0, 'rgba(5, 6, 10, 0.0)');
      ctx.fillStyle = scrim;
      ctx.fillRect(0, h * 0.44, w, h * 0.56);
    } else {
      // 对弈舞台：克制暗场 + 顶部微银光 + 底部专为悬浮液态玻璃胶囊打造的暖金/银蓝光学折射光带
      this.drawRadialGlow(ctx, w * 0.5, h * 0.04, w * 0.62, 'rgba(228, 192, 99, 0.14)', 'rgba(228, 192, 99, 0.0)');
      this.drawRadialGlow(ctx, w * 0.24, h * 0.90, w * 0.52, 'rgba(228, 192, 99, 0.34)', 'rgba(228, 192, 99, 0.0)');
      this.drawRadialGlow(ctx, w * 0.78, h * 0.90, w * 0.52, 'rgba(116, 168, 230, 0.32)', 'rgba(116, 168, 230, 0.0)');

      // 底部液态玻璃胶囊背后的光学细线与暖金/银蓝流动光弧（透过清透玻璃产生鲜明弯曲折射感）
      ctx.save();
      ctx.strokeStyle = 'rgba(243, 239, 232, 0.12)';
      ctx.lineWidth = 1;
      const bandTop = h * 0.82;
      for (let i = 0; i < 6; i++) {
        const y = bandTop + i * ((h - bandTop) / 6);
        ctx.beginPath();
        ctx.moveTo(0, y);
        ctx.lineTo(w, y);
        ctx.stroke();
      }
      const arcGrad = ctx.createLinearGradient(0, h * 0.90, w, h * 0.90);
      arcGrad.addColorStop(0.0, 'rgba(228, 192, 99, 0.05)');
      arcGrad.addColorStop(0.28, 'rgba(228, 192, 99, 0.62)');
      arcGrad.addColorStop(0.55, 'rgba(243, 239, 232, 0.42)');
      arcGrad.addColorStop(0.76, 'rgba(136, 188, 248, 0.58)');
      arcGrad.addColorStop(1.0, 'rgba(136, 188, 248, 0.05)');
      ctx.strokeStyle = arcGrad;
      ctx.lineWidth = 22;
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
    ctx.strokeStyle = `rgba(243, 239, 232, ${alpha})`;
    ctx.lineWidth = 0.8;

    // 透视辐射纵线
    const vx = w * 0.5;
    for (let i = -5; i <= 5; i++) {
      ctx.beginPath();
      ctx.moveTo(vx + i * (w * 0.06), horizonY);
      ctx.lineTo(vx + i * (w * 0.28), h);
      ctx.stroke();
    }

    // 指数递增横线模拟棋盘景深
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

    // 柔和暗金外光环
    ctx.strokeStyle = 'rgba(228, 192, 99, 0.22)';
    ctx.lineWidth = 1.4;
    ctx.beginPath();
    ctx.arc(0, 0, 56, 0, Math.PI * 2);
    ctx.stroke();

    ctx.strokeStyle = 'rgba(243, 239, 232, 0.12)';
    ctx.lineWidth = 0.9;
    ctx.beginPath();
    ctx.arc(0, 0, 72, 0, Math.PI * 2);
    ctx.stroke();

    // 骑士雕塑轮廓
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
    fillGrad.addColorStop(0, 'rgba(228, 192, 99, 0.22)');
    fillGrad.addColorStop(0.55, 'rgba(243, 239, 232, 0.08)');
    fillGrad.addColorStop(1, 'rgba(20, 24, 33, 0.02)');
    ctx.fillStyle = fillGrad;
    ctx.fill();

    ctx.strokeStyle = 'rgba(228, 192, 99, 0.55)';
    ctx.lineWidth = 1.8;
    ctx.stroke();

    ctx.restore();
  }
}
