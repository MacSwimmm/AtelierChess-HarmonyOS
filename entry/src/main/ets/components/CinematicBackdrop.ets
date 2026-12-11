/**
 * 双主题沉浸式背景舞台（素影建筑摄影舞台 × 影金暗场丝绸海浪）
 * - 浅色「素影」：遵循沉浸摄影设计纪律——照片即界面本体，采用全幅石灰华静物/光影实拍图，
 *   配合石材基色 LQIP 占位 420ms 平滑淡入 + 20 秒纯 GPU transform Ken Burns 慢漂移（1.00 -> 1.06）
 *   以及克制的方向性可读性遮罩，为上层高透光学液态玻璃提供真实明暗折射纹理。
 * - 深色「影金」：电影暗场夜海——深海影黑之上，暖金与午夜蓝极光丝带由 GPU 合成器零卡顿呼吸驱动。
 */
import { ThemeMode } from '../model/AtelierTheme';

@Component
export struct CinematicBackdrop {
  @Prop @Watch('onBackdropChanged') variant: string = 'home'; // 'home' | 'game'
  @Prop @Watch('onBackdropChanged') themeMode: ThemeMode = 'light';

  // 深色主题三层独立丝绸海浪画布 + 首页漂浮骑士雕塑画布
  private wave1Settings: RenderingContextSettings = new RenderingContextSettings(true);
  private wave1Ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.wave1Settings);
  private wave1Ready: boolean = false;

  private wave2Settings: RenderingContextSettings = new RenderingContextSettings(true);
  private wave2Ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.wave2Settings);
  private wave2Ready: boolean = false;

  private wave3Settings: RenderingContextSettings = new RenderingContextSettings(true);
  private wave3Ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.wave3Settings);
  private wave3Ready: boolean = false;

  private knightSettings: RenderingContextSettings = new RenderingContextSettings(true);
  private knightCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.knightSettings);
  private knightReady: boolean = false;

  // GPU 无限循环驱动状态
  @State private kenBurnsActive: boolean = false;
  @State private homePhotoLoaded: boolean = false;
  @State private gamePhotoLoaded: boolean = false;
  @State private wavePhase1: boolean = false;
  @State private wavePhase2: boolean = false;
  @State private wavePhase3: boolean = false;
  @State private knightFloat: boolean = false;

  aboutToAppear(): void {
    setTimeout(() => {
      this.kenBurnsActive = true;
      this.wavePhase1 = true;
      this.wavePhase2 = true;
      this.wavePhase3 = true;
      this.knightFloat = true;
    }, 80);
  }

  onBackdropChanged(): void {
    if (this.themeMode === 'dark') {
      this.redrawDarkLayers();
    }
  }

  private redrawDarkLayers(): void {
    if (this.wave1Ready) {
      this.drawBackWave();
    }
    if (this.wave2Ready) {
      this.drawMidWave();
    }
    if (this.wave3Ready) {
      this.drawCausticWave();
    }
    if (this.knightReady) {
      this.drawFloatingKnight();
    }
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.themeMode === 'light') {
        // 1. 浅色「素影」：石材 LQIP 占位底色（防首帧闪烁与 CLS）
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor('#EAE6DE')

        // 2. 全幅建筑摄影舞台（20s 纯 GPU transform Ken Burns 慢漂移，420ms LQIP 淡入）
        if (this.variant === 'home') {
          Image($rawfile('photo_home_light.jpg'))
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Cover)
            .opacity(this.homePhotoLoaded ? 1.0 : 0.0)
            .animation({ duration: 420, curve: Curve.EaseOut })
            .scale({
              x: this.kenBurnsActive ? 1.06 : 1.0,
              y: this.kenBurnsActive ? 1.06 : 1.0
            })
            .translate({
              x: this.kenBurnsActive ? -6 : 6,
              y: this.kenBurnsActive ? -8 : 4
            })
            .animation({
              duration: 20000,
              curve: Curve.EaseInOut,
              iterations: -1,
              playMode: PlayMode.Alternate
            })
            .onComplete(() => {
              this.homePhotoLoaded = true;
            })
        } else {
          Image($rawfile('photo_game_light.jpg'))
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Cover)
            .opacity(this.gamePhotoLoaded ? 1.0 : 0.0)
            .animation({ duration: 420, curve: Curve.EaseOut })
            .scale({
              x: this.kenBurnsActive ? 1.05 : 1.0,
              y: this.kenBurnsActive ? 1.05 : 1.0
            })
            .translate({
              x: this.kenBurnsActive ? 5 : -5,
              y: this.kenBurnsActive ? -6 : 6
            })
            .animation({
              duration: 22000,
              curve: Curve.EaseInOut,
              iterations: -1,
              playMode: PlayMode.Alternate
            })
            .onComplete(() => {
              this.gamePhotoLoaded = true;
            })
        }

        // 3. 克制的方向性可读性遮罩（确保标题高对比可读，同时保留底部真实石材叶影供液态玻璃折射）
        Column()
          .width('100%')
          .height('100%')
          .linearGradient({
            angle: 180,
            colors: this.variant === 'home'
              ? [
                ['rgba(244, 242, 237, 0.38)', 0.0],
                ['rgba(244, 242, 237, 0.08)', 0.28],
                ['rgba(244, 242, 237, 0.0)', 0.56],
                ['rgba(22, 26, 23, 0.14)', 1.0]
              ]
              : [
                ['rgba(248, 247, 243, 0.12)', 0.0],
                ['rgba(248, 247, 243, 0.16)', 0.48],
                ['rgba(248, 247, 243, 0.04)', 0.78],
                ['rgba(24, 28, 25, 0.08)', 1.0]
              ]
          })
      } else {
        // 暗色「影金」：电影暗场渐变基底 + GPU 丝绸流光海浪
        Column()
          .width('100%')
          .height('100%')
          .linearGradient({
            angle: 172,
            colors: [
              ['#05060A', 0.0],
              ['#090D18', 0.50],
              ['#05070D', 1.0]
            ]
          })

        Canvas(this.wave1Ctx)
          .width('144%')
          .height('92%')
          .position({ x: '-22%', y: this.variant === 'home' ? '24%' : '40%' })
          .translate({
            x: this.wavePhase1 ? 26 : -26,
            y: this.wavePhase1 ? -14 : 14
          })
          .rotate({ angle: this.wavePhase1 ? 2.4 : -2.4 })
          .animation({
            duration: 9200,
            curve: Curve.EaseInOut,
            iterations: -1,
            playMode: PlayMode.Alternate
          })
          .onReady(() => {
            this.wave1Ready = true;
            this.drawBackWave();
          })
          .onAreaChange(() => {
            if (this.wave1Ready) {
              this.drawBackWave();
            }
          })

        Canvas(this.wave2Ctx)
          .width('144%')
          .height('76%')
          .position({ x: '-22%', y: this.variant === 'home' ? '44%' : '56%' })
          .translate({
            x: this.wavePhase2 ? -30 : 30,
            y: this.wavePhase2 ? 12 : -12
          })
          .scale({
            x: this.wavePhase2 ? 1.04 : 0.99,
            y: this.wavePhase2 ? 1.05 : 0.98
          })
          .animation({
            duration: 6800,
            curve: Curve.EaseInOut,
            iterations: -1,
            playMode: PlayMode.Alternate
          })
          .onReady(() => {
            this.wave2Ready = true;
            this.drawMidWave();
          })
          .onAreaChange(() => {
            if (this.wave2Ready) {
              this.drawMidWave();
            }
          })

        Canvas(this.wave3Ctx)
          .width('146%')
          .height('44%')
          .position({ x: '-23%', y: this.variant === 'home' ? '68%' : '72%' })
          .translate({
            x: this.wavePhase3 ? 34 : -34,
            y: this.wavePhase3 ? -12 : 10
          })
          .rotate({ angle: this.wavePhase3 ? -2.2 : 2.2 })
          .scale({
            x: this.wavePhase3 ? 1.03 : 0.99,
            y: this.wavePhase3 ? 1.05 : 0.97
          })
          .animation({
            duration: 5400,
            curve: Curve.EaseInOut,
            iterations: -1,
            playMode: PlayMode.Alternate
          })
          .onReady(() => {
            this.wave3Ready = true;
            this.drawCausticWave();
          })
          .onAreaChange(() => {
            if (this.wave3Ready) {
              this.drawCausticWave();
            }
          })

        if (this.variant === 'home') {
          Canvas(this.knightCtx)
            .width(220)
            .height(220)
            .position({ x: '46%', y: '18%' })
            .translate({
              x: 0,
              y: this.knightFloat ? -10 : 10
            })
            .rotate({ angle: this.knightFloat ? 1.8 : -1.8 })
            .animation({
              duration: 4600,
              curve: Curve.EaseInOut,
              iterations: -1,
              playMode: PlayMode.Alternate
            })
            .transition(TransitionEffect.OPACITY.animation({ duration: 300, curve: Curve.EaseOut }))
            .onReady(() => {
              this.knightReady = true;
              this.drawFloatingKnight();
            })
        }
      }
    }
    .width('100%')
    .height('100%')
    .clip(true)
    .hitTestBehavior(HitTestMode.None)
  }

  private drawBackWave(): void {
    const w = this.wave1Ctx.width;
    const h = this.wave1Ctx.height;
    if (w <= 0 || h <= 0) {
      return;
    }
    const ctx = this.wave1Ctx;
    ctx.clearRect(0, 0, w, h);

    ctx.beginPath();
    ctx.moveTo(0, h * 0.34);
    ctx.bezierCurveTo(w * 0.28, h * 0.48, w * 0.62, h * 0.12, w, h * 0.22);
    ctx.lineTo(w, h);
    ctx.lineTo(0, h);
    ctx.closePath();

    const fill = ctx.createLinearGradient(0, h * 0.12, w * 0.85, h);
    fill.addColorStop(0.0, 'rgba(66, 108, 178, 0.24)');
    fill.addColorStop(0.42, 'rgba(28, 44, 78, 0.18)');
    fill.addColorStop(1.0, 'rgba(5, 6, 10, 0.0)');
    ctx.fillStyle = fill;
    ctx.fill();

    ctx.beginPath();
    ctx.moveTo(0, h * 0.34);
    ctx.bezierCurveTo(w * 0.28, h * 0.48, w * 0.62, h * 0.12, w, h * 0.22);
    ctx.strokeStyle = 'rgba(228, 192, 99, 0.28)';
    ctx.lineWidth = 1.8;
    ctx.stroke();
  }

  private drawMidWave(): void {
    const w = this.wave2Ctx.width;
    const h = this.wave2Ctx.height;
    if (w <= 0 || h <= 0) {
      return;
    }
    const ctx = this.wave2Ctx;
    ctx.clearRect(0, 0, w, h);

    ctx.beginPath();
    ctx.moveTo(0, h * 0.44);
    ctx.bezierCurveTo(w * 0.34, h * 0.18, w * 0.68, h * 0.54, w, h * 0.24);
    ctx.lineTo(w, h);
    ctx.lineTo(0, h);
    ctx.closePath();

    const fill = ctx.createLinearGradient(0, h * 0.18, w, h * 0.96);
    fill.addColorStop(0.0, 'rgba(228, 192, 99, 0.20)');
    fill.addColorStop(0.48, 'rgba(84, 128, 198, 0.16)');
    fill.addColorStop(1.0, 'rgba(5, 6, 10, 0.0)');
    ctx.fillStyle = fill;
    ctx.fill();

    ctx.beginPath();
    ctx.moveTo(0, h * 0.44);
    ctx.bezierCurveTo(w * 0.34, h * 0.18, w * 0.68, h * 0.54, w, h * 0.24);
    ctx.strokeStyle = 'rgba(243, 239, 232, 0.22)';
    ctx.lineWidth = 1.4;
    ctx.stroke();
  }

  private drawCausticWave(): void {
    const w = this.wave3Ctx.width;
    const h = this.wave3Ctx.height;
    if (w <= 0 || h <= 0) {
      return;
    }
    const ctx = this.wave3Ctx;
    ctx.clearRect(0, 0, w, h);

    const steps = 80;
    const waveY = (u: number): number => {
      return h * (0.34 + 0.11 * Math.sin(u * Math.PI * 3.2 + 0.4) + 0.045 * Math.sin(u * Math.PI * 5.6 + 1.9));
    };

    ctx.beginPath();
    ctx.moveTo(0, waveY(0));
    for (let i = 1; i <= steps; i++) {
      const u = i / steps;
      ctx.lineTo(u * w, waveY(u));
    }
    ctx.lineTo(w, h);
    ctx.lineTo(0, h);
    ctx.closePath();

    const fill = ctx.createLinearGradient(0, h * 0.16, w * 0.9, h);
    fill.addColorStop(0.0, 'rgba(228, 192, 99, 0.22)');
    fill.addColorStop(0.38, 'rgba(92, 140, 212, 0.18)');
    fill.addColorStop(0.76, 'rgba(28, 46, 82, 0.14)');
    fill.addColorStop(1.0, 'rgba(5, 6, 10, 0.04)');
    ctx.fillStyle = fill;
    ctx.fill();

    ctx.beginPath();
    ctx.moveTo(0, waveY(0));
    for (let i = 1; i <= steps; i++) {
      const u = i / steps;
      ctx.lineTo(u * w, waveY(u));
    }
    ctx.strokeStyle = 'rgba(243, 239, 232, 0.32)';
    ctx.lineWidth = 1.5;
    ctx.stroke();

    const causticY = (u: number): number => {
      return h * (0.50 + 0.085 * Math.sin(u * Math.PI * 2.8 + 2.4) + 0.035 * Math.sin(u * Math.PI * 5.0 + 0.6));
    };
    const ribbonGrad = ctx.createLinearGradient(0, h * 0.5, w, h * 0.5);
    ribbonGrad.addColorStop(0.0, 'rgba(228, 192, 99, 0.05)');
    ribbonGrad.addColorStop(0.32, 'rgba(228, 192, 99, 0.42)');
    ribbonGrad.addColorStop(0.68, 'rgba(126, 178, 244, 0.40)');
    ribbonGrad.addColorStop(1.0, 'rgba(126, 178, 244, 0.05)');
    ctx.beginPath();
    ctx.moveTo(0, causticY(0));
    for (let i = 1; i <= steps; i++) {
      const u = i / steps;
      ctx.lineTo(u * w, causticY(u));
    }
    ctx.strokeStyle = ribbonGrad;
    ctx.lineWidth = 10;
    ctx.lineCap = 'round';
    ctx.stroke();
  }

  private drawFloatingKnight(): void {
    const w = this.knightCtx.width;
    const h = this.knightCtx.height;
    if (w <= 0 || h <= 0) {
      return;
    }
    const ctx = this.knightCtx;
    ctx.clearRect(0, 0, w, h);

    const cx = w / 2;
    const cy = h / 2;
    const s = Math.min(w, h) / 148.0;

    ctx.save();
    ctx.translate(cx, cy);
    ctx.scale(s, s);

    ctx.strokeStyle = 'rgba(228, 192, 99, 0.24)';
    ctx.lineWidth = 1.4;
    ctx.beginPath();
    ctx.arc(0, 0, 54, 0, Math.PI * 2);
    ctx.stroke();

    ctx.strokeStyle = 'rgba(243, 239, 232, 0.12)';
    ctx.lineWidth = 0.9;
    ctx.beginPath();
    ctx.arc(0, 0, 68, 0, Math.PI * 2);
    ctx.stroke();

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
    fillGrad.addColorStop(0, 'rgba(228, 192, 99, 0.24)');
    fillGrad.addColorStop(0.55, 'rgba(243, 239, 232, 0.08)');
    fillGrad.addColorStop(1, 'rgba(20, 24, 33, 0.02)');
    ctx.fillStyle = fillGrad;
    ctx.fill();

    ctx.strokeStyle = 'rgba(228, 192, 99, 0.56)';
    ctx.lineWidth = 1.9;
    ctx.stroke();

    ctx.restore();
  }
}
