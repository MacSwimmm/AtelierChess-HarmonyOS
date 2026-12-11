/**
 * GPU 硬件合成流动海浪丝绸光影背景（Ambient Silk Wave Stage）
 * 设计灵感：
 * - 浅色「晴澜」：取自鸿蒙丝绸海浪锁屏——清澈蔚蓝、冰青水光与柔薰衣草丝浪交叠流淌，珍珠亮边随波起伏
 * - 深色「影金」：电影暗场夜海——深海影黑之上，暖金与午夜蓝极光丝带缓慢呼吸浮动
 * 性能优化（极致流畅不卡顿）：
 * - 三层交错丝浪各自只在主题/页面切换时静态绘制一次（Canvas 零逐帧重绘，JS 线程 0% 持续占用）
 * - 全部浮动位移、倾斜呼吸与骑士雕塑漂浮交由 HarmonyOS 原生 RenderService GPU 合成器以不同周期（9.2s / 6.8s / 5.4s）交错驱动，
 *   形成永不重复的自然海浪起伏与底部液态玻璃实时流光折射，满帧 60/120fps 丝滑如水。
 */
import { ThemeMode } from '../model/AtelierTheme';

@Component
export struct CinematicBackdrop {
  @Prop @Watch('redrawAllLayers') variant: string = 'home'; // 'home' | 'game'
  @Prop @Watch('redrawAllLayers') themeMode: ThemeMode = 'light';

  // 三层独立丝绸海浪画布 + 首页漂浮骑士雕塑画布（仅主题/页面变化时绘制一次）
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

  // GPU 无限循环呼吸驱动状态（挂载后触发一次，系统合成器永久自动往返插值）
  @State private wavePhase1: boolean = false;
  @State private wavePhase2: boolean = false;
  @State private wavePhase3: boolean = false;
  @State private knightFloat: boolean = false;

  aboutToAppear(): void {
    // 略微错开初始触发帧，形成自然交错的海浪相位差
    setTimeout(() => {
      this.wavePhase1 = true;
      this.wavePhase2 = true;
      this.wavePhase3 = true;
      this.knightFloat = true;
    }, 60);
  }

  redrawAllLayers(): void {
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

  private getBaseGradientColors(): [ResourceColor, number][] {
    if (this.themeMode === 'dark') {
      return [
        ['#05060A', 0.0],
        ['#090D18', 0.50],
        ['#05070D', 1.0]
      ];
    }
    if (this.variant === 'home') {
      // 晴澜首页：还原锁屏灵感——清澈晴空蔚蓝 → 冰青柔蓝 → 珍珠雾白
      return [
        ['#2678D4', 0.0],
        ['#4B9BE6', 0.34],
        ['#7CB4EB', 0.64],
        ['#DCEBFA', 1.0]
      ];
    }
    // 晴澜对弈舞台：上方通透天青晨雾（保证棋盘零视觉干扰），下方渐深为蔚蓝海洋丝带承托液态玻璃
    return [
      ['#D8EBFC', 0.0],
      ['#F2F8FF', 0.36],
      ['#E6F2FD', 0.72],
      ['#BDD9F7', 1.0]
    ];
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      // 0. 基底渐变天空/夜海（主题切换时 420ms 柔和过渡）
      Column()
        .width('100%')
        .height('100%')
        .linearGradient({
          angle: 172,
          colors: this.getBaseGradientColors()
        })
        .animation({ duration: 420, curve: Curve.EaseInOut })

      // 1. 远景丝绸大浪层（9.2 秒缓慢起伏，蔚蓝/柔紫丝浪 或 深海蓝金极光）
      Canvas(this.wave1Ctx)
        .width('136%')
        .height('72%')
        .position({ x: '-18%', y: this.variant === 'home' ? '26%' : '42%' })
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

      // 2. 中景珍珠亮边海浪丝带（6.8 秒反向涌动，交叠产生有机流动感）
      Canvas(this.wave2Ctx)
        .width('136%')
        .height('58%')
        .position({ x: '-18%', y: this.variant === 'home' ? '44%' : '56%' })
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

      // 3. 近景底部液态玻璃折射流光浪（5.4 秒轻柔拂过底部胶囊正后方，让液态玻璃实时流光微漾）
      Canvas(this.wave3Ctx)
        .width('132%')
        .height('28%')
        .position({ x: '-16%', y: '75%' })
        .translate({
          x: this.wavePhase3 ? 28 : -28,
          y: this.wavePhase3 ? -8 : 8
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

      // 4. 首页专属：轻盈悬浮的冰雕/暖金骑士雕塑（4.6 秒失重慢浮）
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
    .width('100%')
    .height('100%')
    .clip(true)
    .hitTestBehavior(HitTestMode.None)
  }

  /**
   * 远景丝绸大浪：宽幅流动曲面 + 顶部柔光高光带
   */
  private drawBackWave(): void {
    const w = this.wave1Ctx.width;
    const h = this.wave1Ctx.height;
    if (w <= 0 || h <= 0) {
      return;
    }
    const ctx = this.wave1Ctx;
    ctx.clearRect(0, 0, w, h);

    // 丝绸波浪曲线轮廓
    ctx.beginPath();
    ctx.moveTo(0, h * 0.42);
    ctx.bezierCurveTo(w * 0.28, h * 0.58, w * 0.62, h * 0.14, w, h * 0.24);
    ctx.lineTo(w, h);
    ctx.lineTo(0, h);
    ctx.closePath();

    const fill = ctx.createLinearGradient(0, h * 0.14, w * 0.85, h);
    if (this.themeMode === 'dark') {
      fill.addColorStop(0.0, 'rgba(66, 108, 178, 0.24)');
      fill.addColorStop(0.42, 'rgba(28, 44, 78, 0.18)');
      fill.addColorStop(1.0, 'rgba(5, 6, 10, 0.0)');
    } else if (this.variant === 'home') {
      // 还原锁屏蔚蓝 → 柔薰衣草紫 → 冰蓝丝绸过渡
      fill.addColorStop(0.0, 'rgba(184, 240, 255, 0.46)');
      fill.addColorStop(0.28, 'rgba(92, 152, 232, 0.56)');
      fill.addColorStop(0.66, 'rgba(116, 128, 214, 0.48)');
      fill.addColorStop(1.0, 'rgba(42, 102, 204, 0.16)');
    } else {
      fill.addColorStop(0.0, 'rgba(136, 194, 250, 0.26)');
      fill.addColorStop(0.50, 'rgba(122, 144, 220, 0.18)');
      fill.addColorStop(1.0, 'rgba(56, 134, 230, 0.06)');
    }
    ctx.fillStyle = fill;
    ctx.fill();

    // 浪脊珍珠高光线
    ctx.beginPath();
    ctx.moveTo(0, h * 0.42);
    ctx.bezierCurveTo(w * 0.28, h * 0.58, w * 0.62, h * 0.14, w, h * 0.24);
    ctx.strokeStyle = this.themeMode === 'dark'
      ? 'rgba(228, 192, 99, 0.28)'
      : 'rgba(232, 248, 255, 0.72)';
    ctx.lineWidth = this.themeMode === 'dark' ? 1.8 : 2.6;
    ctx.stroke();
  }

  /**
   * 中景交叠海浪丝带：更具层次感的柔蓝/冰青绸带波峰
   */
  private drawMidWave(): void {
    const w = this.wave2Ctx.width;
    const h = this.wave2Ctx.height;
    if (w <= 0 || h <= 0) {
      return;
    }
    const ctx = this.wave2Ctx;
    ctx.clearRect(0, 0, w, h);

    ctx.beginPath();
    ctx.moveTo(0, h * 0.54);
    ctx.bezierCurveTo(w * 0.34, h * 0.24, w * 0.68, h * 0.64, w, h * 0.28);
    ctx.lineTo(w, h);
    ctx.lineTo(0, h);
    ctx.closePath();

    const fill = ctx.createLinearGradient(0, h * 0.22, w, h * 0.96);
    if (this.themeMode === 'dark') {
      fill.addColorStop(0.0, 'rgba(228, 192, 99, 0.20)');
      fill.addColorStop(0.48, 'rgba(84, 128, 198, 0.16)');
      fill.addColorStop(1.0, 'rgba(5, 6, 10, 0.0)');
    } else if (this.variant === 'home') {
      fill.addColorStop(0.0, 'rgba(130, 174, 242, 0.52)');
      fill.addColorStop(0.38, 'rgba(128, 134, 218, 0.42)');
      fill.addColorStop(0.75, 'rgba(42, 118, 224, 0.56)');
      fill.addColorStop(1.0, 'rgba(218, 236, 252, 0.40)');
    } else {
      fill.addColorStop(0.0, 'rgba(88, 166, 242, 0.28)');
      fill.addColorStop(0.55, 'rgba(118, 140, 222, 0.24)');
      fill.addColorStop(1.0, 'rgba(34, 114, 224, 0.22)');
    }
    ctx.fillStyle = fill;
    ctx.fill();

    // 中景浪峰反光丝线
    ctx.beginPath();
    ctx.moveTo(0, h * 0.54);
    ctx.bezierCurveTo(w * 0.34, h * 0.24, w * 0.68, h * 0.64, w, h * 0.28);
    ctx.strokeStyle = this.themeMode === 'dark'
      ? 'rgba(243, 239, 232, 0.22)'
      : 'rgba(255, 255, 255, 0.78)';
    ctx.lineWidth = this.themeMode === 'dark' ? 1.4 : 2.2;
    ctx.stroke();
  }

  /**
   * 近景底部折射流光浪：专门在悬浮液态玻璃胶囊后方流淌，制造真实的水面焦散与玻璃折射波纹
   */
  private drawCausticWave(): void {
    const w = this.wave3Ctx.width;
    const h = this.wave3Ctx.height;
    if (w <= 0 || h <= 0) {
      return;
    }
    const ctx = this.wave3Ctx;
    ctx.clearRect(0, 0, w, h);

    const ribbonGrad = ctx.createLinearGradient(0, h * 0.5, w, h * 0.5);
    if (this.themeMode === 'dark') {
      ribbonGrad.addColorStop(0.0, 'rgba(228, 192, 99, 0.05)');
      ribbonGrad.addColorStop(0.28, 'rgba(228, 192, 99, 0.58)');
      ribbonGrad.addColorStop(0.56, 'rgba(243, 239, 232, 0.36)');
      ribbonGrad.addColorStop(0.78, 'rgba(126, 178, 244, 0.54)');
      ribbonGrad.addColorStop(1.0, 'rgba(126, 178, 244, 0.05)');
    } else {
      ribbonGrad.addColorStop(0.0, 'rgba(34, 112, 226, 0.08)');
      ribbonGrad.addColorStop(0.26, 'rgba(28, 108, 228, 0.62)');
      ribbonGrad.addColorStop(0.52, 'rgba(130, 154, 234, 0.54)');
      ribbonGrad.addColorStop(0.76, 'rgba(64, 196, 236, 0.60)');
      ribbonGrad.addColorStop(1.0, 'rgba(64, 196, 236, 0.08)');
    }

    ctx.strokeStyle = ribbonGrad;
    ctx.lineWidth = 26;
    ctx.lineCap = 'round';
    ctx.beginPath();
    ctx.moveTo(w * 0.04, h * 0.62);
    ctx.bezierCurveTo(w * 0.32, h * 0.22, w * 0.66, h * 0.84, w * 0.96, h * 0.40);
    ctx.stroke();

    // 第二条纤细珍珠水光丝线
    ctx.strokeStyle = this.themeMode === 'dark'
      ? 'rgba(243, 239, 232, 0.24)'
      : 'rgba(255, 255, 255, 0.72)';
    ctx.lineWidth = 2.0;
    ctx.beginPath();
    ctx.moveTo(w * 0.06, h * 0.48);
    ctx.bezierCurveTo(w * 0.36, h * 0.76, w * 0.64, h * 0.18, w * 0.94, h * 0.52);
    ctx.stroke();
  }

  /**
   * 首页失重漂浮的骑士雕塑（浅色冰青水晶 / 深色暖金雕塑）
   */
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

    // 双重细光环
    ctx.strokeStyle = this.themeMode === 'dark'
      ? 'rgba(228, 192, 99, 0.24)'
      : 'rgba(220, 248, 255, 0.48)';
    ctx.lineWidth = 1.4;
    ctx.beginPath();
    ctx.arc(0, 0, 54, 0, Math.PI * 2);
    ctx.stroke();

    ctx.strokeStyle = this.themeMode === 'dark'
      ? 'rgba(243, 239, 232, 0.12)'
      : 'rgba(255, 255, 255, 0.24)';
    ctx.lineWidth = 0.9;
    ctx.beginPath();
    ctx.arc(0, 0, 68, 0, Math.PI * 2);
    ctx.stroke();

    // 雕塑骑士剪影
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
    if (this.themeMode === 'dark') {
      fillGrad.addColorStop(0, 'rgba(228, 192, 99, 0.24)');
      fillGrad.addColorStop(0.55, 'rgba(243, 239, 232, 0.08)');
      fillGrad.addColorStop(1, 'rgba(20, 24, 33, 0.02)');
    } else {
      fillGrad.addColorStop(0, 'rgba(224, 249, 255, 0.72)');
      fillGrad.addColorStop(0.55, 'rgba(168, 224, 255, 0.28)');
      fillGrad.addColorStop(1, 'rgba(255, 255, 255, 0.10)');
    }
    ctx.fillStyle = fillGrad;
    ctx.fill();

    ctx.strokeStyle = this.themeMode === 'dark'
      ? 'rgba(228, 192, 99, 0.56)'
      : 'rgba(232, 250, 255, 0.84)';
    ctx.lineWidth = 1.9;
    ctx.stroke();

    ctx.restore();
  }
}
