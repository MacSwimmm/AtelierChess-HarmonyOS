/**
 * 双主题沉浸式海洋光影舞台与「X 型海中浮沉双棋子雕塑」（Cinematic Ocean Stage）
 * 设计理念：
 * - 全应用统一程序化流动丝绸海洋舞台（彻底移除静态底图照片，首页、对弈棋盘、设置页与残局题库视觉一脉相承）：
 *   · 素影浅色：晨曦珍珠雾海 × 玉青与香槟金三层丝绸浪涛，纯净通透；
 *   · 影金暗色：深邃午夜蓝海 × 鎏金与月蓝三层极光海浪，幽邃奢华。
 * - 防抽搐动画架构：
 *   · 三层海浪采用独立外层定位过渡 + 内层一次性显式 animateTo 永续 GPU 合成，
 *     主题切换、页面切换（首页/对弈/设置/题库）永不重置波浪相位，彻底杜绝光影跳变与抽搐；
 *   · 首页专属「X 型双棋子雕塑」拆分为独立子组件，挂载时独立启动永续浮沉与入场弹簧，不干扰背景海浪。
 */
import { curves } from '@kit.ArkUI';
import { ThemeMode } from '../model/AtelierTheme';

@Component
struct HomeFloatingPiecesStage {
  @Prop @Watch('onThemeChanged') themeMode: ThemeMode = 'light';
  @Prop @Watch('onReactionTriggered') reactionSeq: number = 0;

  private queenSettings: RenderingContextSettings = new RenderingContextSettings(true);
  private queenCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.queenSettings);
  private queenReady: boolean = false;

  private knightSettings: RenderingContextSettings = new RenderingContextSettings(true);
  private knightCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.knightSettings);
  private knightReady: boolean = false;

  // 永续海中浮沉相位（仅在 aboutToAppear 一次性启动，后续永不重置，杜绝抽搐）
  @State private seaAuraPulse: boolean = false;
  @State private queenFloat: boolean = false;
  @State private knightFloat: boolean = false;

  // 外层入场 & 海流拨动弹簧状态
  @State private queenLaunchX: number = -54;
  @State private queenLaunchY: number = 92;
  @State private queenLaunchRot: number = -14;
  @State private queenLaunchScale: number = 0.70;
  @State private queenOpacity: number = 0.0;

  @State private knightLaunchX: number = 58;
  @State private knightLaunchY: number = 108;
  @State private knightLaunchRot: number = 16;
  @State private knightLaunchScale: number = 0.66;
  @State private knightOpacity: number = 0.0;

  // 入场/交互交汇水波金环
  @State private ripple1Scale: number = 0.32;
  @State private ripple1Opacity: number = 0.0;
  @State private ripple2Scale: number = 0.24;
  @State private ripple2Opacity: number = 0.0;

  private mountTimers: number[] = [];
  private reactTimers: number[] = [];

  aboutToAppear(): void {
    this.startContinuousFloatOnce();
    this.playPiecesEntrance();
  }

  aboutToDisappear(): void {
    this.clearMountTimers();
    this.clearReactTimers();
  }

  private scheduleMountTimer(fn: () => void, delayMs: number): void {
    const id = setTimeout(() => {
      fn();
    }, delayMs);
    this.mountTimers.push(id);
  }

  private clearMountTimers(): void {
    for (const id of this.mountTimers) {
      clearTimeout(id);
    }
    this.mountTimers = [];
  }

  private scheduleReactTimer(fn: () => void, delayMs: number): void {
    const id = setTimeout(() => {
      fn();
    }, delayMs);
    this.reactTimers.push(id);
  }

  private clearReactTimers(): void {
    for (const id of this.reactTimers) {
      clearTimeout(id);
    }
    this.reactTimers = [];
  }

  private isDark(): boolean {
    return this.themeMode === 'dark';
  }

  private startContinuousFloatOnce(): void {
    const uiCtx = this.getUIContext();
    this.scheduleMountTimer(() => {
      uiCtx.animateTo({
        duration: 4400,
        curve: Curve.EaseInOut,
        iterations: -1,
        playMode: PlayMode.Alternate
      }, () => {
        this.seaAuraPulse = true;
      });
      uiCtx.animateTo({
        duration: 4600,
        curve: Curve.EaseInOut,
        iterations: -1,
        playMode: PlayMode.Alternate
      }, () => {
        this.queenFloat = true;
      });
    }, 60);

    this.scheduleMountTimer(() => {
      uiCtx.animateTo({
        duration: 3800,
        curve: Curve.EaseInOut,
        iterations: -1,
        playMode: PlayMode.Alternate
      }, () => {
        this.knightFloat = true;
      });
    }, 520);
  }

  onThemeChanged(): void {
    if (this.queenReady) {
      this.drawSculptedQueen();
    }
    if (this.knightReady) {
      this.drawSculptedKnight();
    }
    this.playBuoyantWaveReact();
  }

  onReactionTriggered(): void {
    this.playBuoyantWaveReact();
  }

  private playPiecesEntrance(): void {
    this.clearReactTimers();
    const uiCtx = this.getUIContext();
    this.queenLaunchX = -54;
    this.queenLaunchY = 92;
    this.queenLaunchRot = -14;
    this.queenLaunchScale = 0.70;
    this.queenOpacity = 0.0;

    this.knightLaunchX = 58;
    this.knightLaunchY = 108;
    this.knightLaunchRot = 16;
    this.knightLaunchScale = 0.66;
    this.knightOpacity = 0.0;

    this.scheduleReactTimer(() => {
      uiCtx.animateTo({
        curve: curves.springMotion(0.66, 0.70)
      }, () => {
        this.queenLaunchX = 0;
        this.queenLaunchY = 0;
        this.queenLaunchRot = 0;
        this.queenLaunchScale = 1.0;
        this.queenOpacity = 1.0;
      });
    }, 55);

    this.scheduleReactTimer(() => {
      uiCtx.animateTo({
        curve: curves.springMotion(0.62, 0.66)
      }, () => {
        this.knightLaunchX = 0;
        this.knightLaunchY = 0;
        this.knightLaunchRot = 0;
        this.knightLaunchScale = 1.0;
        this.knightOpacity = 1.0;
      });
    }, 175);

    this.scheduleReactTimer(() => {
      this.triggerOceanRipple();
    }, 240);
  }

  private playBuoyantWaveReact(): void {
    this.clearReactTimers();
    const uiCtx = this.getUIContext();
    uiCtx.animateTo({
      duration: 210,
      curve: Curve.EaseOut
    }, () => {
      this.queenLaunchX = -14;
      this.queenLaunchY = 18;
      this.queenLaunchRot = -9;
      this.queenLaunchScale = 0.94;

      this.knightLaunchX = 16;
      this.knightLaunchY = 22;
      this.knightLaunchRot = 10;
      this.knightLaunchScale = 0.93;
    });

    this.scheduleReactTimer(() => {
      this.triggerOceanRipple();
      uiCtx.animateTo({
        curve: curves.springMotion(0.56, 0.64)
      }, () => {
        this.queenLaunchX = 0;
        this.queenLaunchY = 0;
        this.queenLaunchRot = 0;
        this.queenLaunchScale = 1.0;
        this.queenOpacity = 1.0;

        this.knightLaunchX = 0;
        this.knightLaunchY = 0;
        this.knightLaunchRot = 0;
        this.knightLaunchScale = 1.0;
        this.knightOpacity = 1.0;
      });
    }, 200);
  }

  private triggerOceanRipple(): void {
    const uiCtx = this.getUIContext();
    this.ripple1Scale = 0.30;
    this.ripple1Opacity = this.isDark() ? 0.85 : 0.78;
    this.ripple2Scale = 0.22;
    this.ripple2Opacity = this.isDark() ? 0.70 : 0.65;

    this.scheduleReactTimer(() => {
      uiCtx.animateTo({
        duration: 1050,
        curve: Curve.EaseOut
      }, () => {
        this.ripple1Scale = 1.88;
        this.ripple1Opacity = 0.0;
      });
    }, 16);

    this.scheduleReactTimer(() => {
      uiCtx.animateTo({
        duration: 1220,
        curve: Curve.EaseOut
      }, () => {
        this.ripple2Scale = 2.18;
        this.ripple2Opacity = 0.0;
      });
    }, 130);
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      // 海底折射呼吸光晕（外层仅做永续呼吸缩放，内层承载主题渐变，避免切换主题时干扰呼吸动画）
      Stack() {
        Row()
          .width('100%')
          .height('100%')
          .borderRadius(999)
          .radialGradient({
            center: ['50%', '50%'],
            radius: '50%',
            colors: this.isDark()
              ? [
                ['rgba(220, 206, 174, 0.16)', 0.0],
                ['rgba(78, 134, 212, 0.14)', 0.48],
                ['rgba(6, 10, 20, 0.0)', 1.0]
              ]
              : [
                ['rgba(255, 253, 246, 0.34)', 0.0],
                ['rgba(204, 224, 218, 0.20)', 0.48],
                ['rgba(180, 208, 200, 0.0)', 1.0]
              ]
          })
      }
      .width(290)
      .height(290)
      .scale({
        x: this.seaAuraPulse ? 1.12 : 0.92,
        y: this.seaAuraPulse ? 1.12 : 0.92
      })
      .opacity(this.seaAuraPulse ? 0.90 : 0.56)

      // 入场 / 海流拨动双环「浮光水漪」光环
      Circle()
        .width(156)
        .height(156)
        .fill(Color.Transparent)
        .stroke(this.isDark() ? 'rgba(246, 224, 168, 0.52)' : 'rgba(255, 252, 242, 0.72)')
        .strokeWidth(1.5)
        .scale({ x: this.ripple1Scale, y: this.ripple1Scale })
        .opacity(this.ripple1Opacity)

      Circle()
        .width(156)
        .height(156)
        .fill(Color.Transparent)
        .stroke(this.isDark() ? 'rgba(134, 188, 250, 0.44)' : 'rgba(142, 182, 172, 0.56)')
        .strokeWidth(1.2)
        .scale({ x: this.ripple2Scale, y: this.ripple2Scale })
        .opacity(this.ripple2Opacity)

      // 棋子 A：白玉鎏金王后
      Stack({ alignContent: Alignment.Center }) {
        Canvas(this.queenCtx)
          .width(268)
          .height(326)
          .translate({
            x: this.queenFloat ? 9 : -9,
            y: this.queenFloat ? -8 : 14
          })
          .rotate({ angle: this.queenFloat ? -25.0 : -31.0 })
          .scale({
            x: this.queenFloat ? 1.028 : 0.982,
            y: this.queenFloat ? 1.028 : 0.982
          })
          .onReady(() => {
            this.queenReady = true;
            this.drawSculptedQueen();
          })
      }
      .translate({ x: this.queenLaunchX - 62, y: this.queenLaunchY - 2 })
      .rotate({ angle: this.queenLaunchRot })
      .scale({ x: this.queenLaunchScale, y: this.queenLaunchScale })
      .opacity(this.queenOpacity)

      // 棋子 B：黑曜鎏金骑士
      Stack({ alignContent: Alignment.Center }) {
        Canvas(this.knightCtx)
          .width(268)
          .height(326)
          .translate({
            x: this.knightFloat ? -10 : 10,
            y: this.knightFloat ? 14 : -14
          })
          .rotate({ angle: this.knightFloat ? 31.0 : 25.0 })
          .scale({
            x: this.knightFloat ? 0.985 : 1.032,
            y: this.knightFloat ? 0.985 : 1.032
          })
          .onReady(() => {
            this.knightReady = true;
            this.drawSculptedKnight();
          })
      }
      .translate({ x: this.knightLaunchX + 62, y: this.knightLaunchY + 12 })
      .rotate({ angle: this.knightLaunchRot })
      .scale({ x: this.knightLaunchScale, y: this.knightLaunchScale })
      .opacity(this.knightOpacity)
    }
    .width('100%')
    .height(340)
    .position({ x: '0%', y: '23.2%' })
    .hitTestBehavior(HitTestMode.None)
  }

  /**
   * 精雕白玉鎏金王后（Queen）：立体大理石光泽 + 五尖王冠 + 鎏金颈环与底座浮雕
   */
  private drawSculptedQueen(): void {
    const w = this.queenCtx.width;
    const h = this.queenCtx.height;
    if (w <= 0 || h <= 0) {
      return;
    }
    const ctx = this.queenCtx;
    ctx.clearRect(0, 0, w, h);

    const cx = w / 2;
    const cy = h / 2;
    const s = Math.min(w, h) / 156.0;
    const dark = this.isDark();

    ctx.save();
    ctx.translate(cx, cy);
    ctx.scale(s, s);

    // 1. 水中柔和景深光晕投影
    const halo = ctx.createRadialGradient(4, 8, 8, 4, 8, 72);
    halo.addColorStop(0.0, dark ? 'rgba(245, 204, 102, 0.24)' : 'rgba(24, 62, 54, 0.16)');
    halo.addColorStop(1.0, 'rgba(0, 0, 0, 0.0)');
    ctx.fillStyle = halo;
    ctx.beginPath();
    ctx.arc(4, 8, 72, 0, Math.PI * 2);
    ctx.fill();

    // 2. 王后主体雕塑轮廓路径
    ctx.beginPath();
    ctx.moveTo(-34, 66);
    ctx.lineTo(34, 66);
    ctx.quadraticCurveTo(36, 56, 28, 52);
    ctx.lineTo(24, 46);
    ctx.quadraticCurveTo(22, 22, 16, -2);
    ctx.quadraticCurveTo(13, -14, 19, -20);
    ctx.lineTo(28, -46);
    ctx.lineTo(14, -30);
    ctx.lineTo(10, -56);
    ctx.lineTo(0, -34);
    ctx.lineTo(-10, -56);
    ctx.lineTo(-14, -30);
    ctx.lineTo(-28, -46);
    ctx.lineTo(-19, -20);
    ctx.quadraticCurveTo(-13, -14, -16, -2);
    ctx.quadraticCurveTo(-22, 22, -24, 46);
    ctx.lineTo(-28, 52);
    ctx.quadraticCurveTo(-36, 56, -34, 66);
    ctx.closePath();

    const bodyGrad = ctx.createLinearGradient(-34, -56, 36, 66);
    if (dark) {
      bodyGrad.addColorStop(0.0, '#FFF8E6');
      bodyGrad.addColorStop(0.32, '#EFE2C4');
      bodyGrad.addColorStop(0.68, '#C8A86A');
      bodyGrad.addColorStop(1.0, '#6E5A36');
    } else {
      bodyGrad.addColorStop(0.0, '#FFFFFF');
      bodyGrad.addColorStop(0.36, '#F5F0E4');
      bodyGrad.addColorStop(0.72, '#D8D4C8');
      bodyGrad.addColorStop(1.0, '#A5B2AC');
    }
    ctx.fillStyle = bodyGrad;
    ctx.fill();

    ctx.strokeStyle = dark ? 'rgba(255, 226, 146, 0.82)' : 'rgba(34, 58, 50, 0.42)';
    ctx.lineWidth = 1.8;
    ctx.stroke();

    // 3. 左侧镜面水光高光脊线
    const ridgeGrad = ctx.createLinearGradient(-14, -22, -6, 54);
    ridgeGrad.addColorStop(0.0, 'rgba(255, 255, 255, 0.85)');
    ridgeGrad.addColorStop(0.6, 'rgba(255, 250, 232, 0.42)');
    ridgeGrad.addColorStop(1.0, 'rgba(255, 255, 255, 0.0)');
    ctx.beginPath();
    ctx.moveTo(-11, -14);
    ctx.quadraticCurveTo(-15, 18, -18, 46);
    ctx.strokeStyle = ridgeGrad;
    ctx.lineWidth = 4.2;
    ctx.lineCap = 'round';
    ctx.stroke();

    // 4. 冠顶宝珠
    const finials: [number, number, number][] = [
      [-29, -49, 3.6],
      [-10.5, -59.5, 4.1],
      [0, -64.5, 4.8],
      [10.5, -59.5, 4.1],
      [29, -49, 3.6]
    ];
    for (const f of finials) {
      ctx.beginPath();
      ctx.arc(f[0], f[1], f[2], 0, Math.PI * 2);
      ctx.fillStyle = dark ? '#FFE6A0' : '#FFFDF6';
      ctx.fill();
      ctx.strokeStyle = dark ? 'rgba(228, 182, 74, 0.90)' : 'rgba(196, 146, 46, 0.78)';
      ctx.lineWidth = 1.2;
      ctx.stroke();
    }

    // 5. 鎏金颈环与底座双刻线
    const goldStroke = dark ? 'rgba(255, 224, 134, 0.85)' : 'rgba(198, 146, 42, 0.76)';
    ctx.strokeStyle = goldStroke;
    ctx.lineWidth = 2.0;
    ctx.beginPath();
    ctx.moveTo(-18, -18);
    ctx.quadraticCurveTo(0, -13, 18, -18);
    ctx.stroke();

    ctx.lineWidth = 1.8;
    ctx.beginPath();
    ctx.moveTo(-25, 48);
    ctx.quadraticCurveTo(0, 53, 25, 48);
    ctx.stroke();

    ctx.lineWidth = 1.5;
    ctx.beginPath();
    ctx.moveTo(-31, 58);
    ctx.quadraticCurveTo(0, 62, 31, 58);
    ctx.stroke();

    ctx.restore();
  }

  /**
   * 精雕黑曜鎏金骑士（Knight）：立体雕塑切面 + 骏马鬃毛棱线 + 鎏金边缘高光
   */
  private drawSculptedKnight(): void {
    const w = this.knightCtx.width;
    const h = this.knightCtx.height;
    if (w <= 0 || h <= 0) {
      return;
    }
    const ctx = this.knightCtx;
    ctx.clearRect(0, 0, w, h);

    const cx = w / 2;
    const cy = h / 2;
    const s = Math.min(w, h) / 156.0;
    const dark = this.isDark();

    ctx.save();
    ctx.translate(cx, cy);
    ctx.scale(s, s);

    // 1. 雕塑底部深水投影光环
    const shadowGlow = ctx.createRadialGradient(0, 12, 6, 0, 12, 74);
    shadowGlow.addColorStop(0.0, dark ? 'rgba(228, 188, 86, 0.22)' : 'rgba(16, 36, 32, 0.22)');
    shadowGlow.addColorStop(1.0, 'rgba(0, 0, 0, 0.0)');
    ctx.fillStyle = shadowGlow;
    ctx.beginPath();
    ctx.arc(0, 12, 74, 0, Math.PI * 2);
    ctx.fill();

    // 2. 骏马骑士雕塑轮廓
    ctx.beginPath();
    ctx.moveTo(-35, 64);
    ctx.lineTo(35, 64);
    ctx.quadraticCurveTo(37, 54, 29, 49);
    ctx.lineTo(24, 42);
    ctx.quadraticCurveTo(36, 4, 24, -26);
    ctx.quadraticCurveTo(18, -42, 6, -54);
    ctx.lineTo(-2, -42);
    ctx.lineTo(-11, -52);
    ctx.lineTo(-16, -34);
    ctx.lineTo(-36, -12);
    ctx.quadraticCurveTo(-39, -3, -29, 2);
    ctx.lineTo(-12, -4);
    ctx.quadraticCurveTo(-4, 14, -23, 38);
    ctx.lineTo(-29, 49);
    ctx.quadraticCurveTo(-37, 54, -35, 64);
    ctx.closePath();

    const obsidianGrad = ctx.createLinearGradient(-36, -54, 36, 64);
    if (dark) {
      obsidianGrad.addColorStop(0.0, '#4A5B78');
      obsidianGrad.addColorStop(0.28, '#202A3E');
      obsidianGrad.addColorStop(0.68, '#101624');
      obsidianGrad.addColorStop(1.0, '#070A12');
    } else {
      obsidianGrad.addColorStop(0.0, '#445750');
      obsidianGrad.addColorStop(0.30, '#24322D');
      obsidianGrad.addColorStop(0.70, '#16201C');
      obsidianGrad.addColorStop(1.0, '#0C1210');
    }
    ctx.fillStyle = obsidianGrad;
    ctx.fill();

    // 3. 鎏金轮廓边光
    const rimGrad = ctx.createLinearGradient(-34, -52, 34, 62);
    rimGrad.addColorStop(0.0, dark ? 'rgba(255, 228, 144, 0.92)' : 'rgba(244, 200, 96, 0.86)');
    rimGrad.addColorStop(0.5, dark ? 'rgba(228, 186, 84, 0.52)' : 'rgba(222, 174, 72, 0.45)');
    rimGrad.addColorStop(1.0, dark ? 'rgba(130, 178, 240, 0.65)' : 'rgba(255, 248, 228, 0.68)');
    ctx.strokeStyle = rimGrad;
    ctx.lineWidth = 2.0;
    ctx.stroke();

    // 4. 鬃毛雕塑棱线与颈部镜面反光
    ctx.beginPath();
    ctx.moveTo(6, -42);
    ctx.quadraticCurveTo(22, -16, 18, 26);
    ctx.strokeStyle = dark ? 'rgba(255, 224, 134, 0.46)' : 'rgba(246, 206, 108, 0.42)';
    ctx.lineWidth = 2.4;
    ctx.lineCap = 'round';
    ctx.stroke();

    ctx.beginPath();
    ctx.moveTo(0, -34);
    ctx.quadraticCurveTo(13, -10, 10, 28);
    ctx.strokeStyle = 'rgba(255, 255, 255, 0.18)';
    ctx.lineWidth = 1.4;
    ctx.stroke();

    // 5. 骏马瞳孔流金点睛
    ctx.beginPath();
    ctx.arc(-14, -22, 2.5, 0, Math.PI * 2);
    ctx.fillStyle = '#FFE28A';
    ctx.fill();

    // 6. 底座双层鎏金嵌线
    ctx.strokeStyle = dark ? 'rgba(246, 208, 110, 0.78)' : 'rgba(232, 186, 84, 0.74)';
    ctx.lineWidth = 1.8;
    ctx.beginPath();
    ctx.moveTo(-26, 48);
    ctx.quadraticCurveTo(0, 52, 26, 48);
    ctx.stroke();

    ctx.lineWidth = 1.4;
    ctx.beginPath();
    ctx.moveTo(-32, 57);
    ctx.quadraticCurveTo(0, 61, 32, 57);
    ctx.stroke();

    ctx.restore();
  }
}

@Component
export struct CinematicBackdrop {
  @Prop variant: string = 'home'; // 'home' | 'game'
  @Prop @Watch('onThemeModeChanged') themeMode: ThemeMode = 'light';
  @Prop reactionSeq: number = 0;

  // 三层丝绸海浪画布（仅 onReady / 尺寸变化 / 切换主题时重绘，动画全由 GPU 合成且永不重置相位）
  private wave1Settings: RenderingContextSettings = new RenderingContextSettings(true);
  private wave1Ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.wave1Settings);
  private wave1Ready: boolean = false;
  private wave1LastW: number = 0;
  private wave1LastH: number = 0;

  private wave2Settings: RenderingContextSettings = new RenderingContextSettings(true);
  private wave2Ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.wave2Settings);
  private wave2Ready: boolean = false;
  private wave2LastW: number = 0;
  private wave2LastH: number = 0;

  private wave3Settings: RenderingContextSettings = new RenderingContextSettings(true);
  private wave3Ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.wave3Settings);
  private wave3Ready: boolean = false;
  private wave3LastW: number = 0;
  private wave3LastH: number = 0;

  // 永续波动相位（仅在 aboutToAppear 通过显式 animateTo 启动一次，杜绝中途重置引起的抽搐）
  @State private wavePhase1: boolean = false;
  @State private wavePhase2: boolean = false;
  @State private wavePhase3: boolean = false;

  private initTimer: number = -1;

  aboutToAppear(): void {
    const uiCtx = this.getUIContext();
    this.initTimer = setTimeout(() => {
      this.initTimer = -1;
      uiCtx.animateTo({
        duration: 8400,
        curve: Curve.EaseInOut,
        iterations: -1,
        playMode: PlayMode.Alternate
      }, () => {
        this.wavePhase1 = true;
      });
      uiCtx.animateTo({
        duration: 6200,
        curve: Curve.EaseInOut,
        iterations: -1,
        playMode: PlayMode.Alternate
      }, () => {
        this.wavePhase2 = true;
      });
      uiCtx.animateTo({
        duration: 4900,
        curve: Curve.EaseInOut,
        iterations: -1,
        playMode: PlayMode.Alternate
      }, () => {
        this.wavePhase3 = true;
      });
    }, 60);
  }

  aboutToDisappear(): void {
    if (this.initTimer !== -1) {
      clearTimeout(this.initTimer);
      this.initTimer = -1;
    }
  }

  onThemeModeChanged(): void {
    this.redrawOceanLayers();
  }

  private isDark(): boolean {
    return this.themeMode === 'dark';
  }

  private redrawOceanLayers(): void {
    if (this.wave1Ready) {
      this.drawBackWave();
    }
    if (this.wave2Ready) {
      this.drawMidWave();
    }
    if (this.wave3Ready) {
      this.drawCausticWave();
    }
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      // 全应用统一双主题程序化流动丝绸海洋舞台（首页、对弈棋盘、设置与题库一致呈现素影晨海 / 影金深海）
      Column()
        .width('100%')
        .height('100%')
        .linearGradient({
          angle: 174,
          colors: this.isDark()
            ? [
              ['#04060B', 0.0],
              ['#091122', 0.42],
              ['#0C1830', 0.74],
              ['#04070E', 1.0]
            ]
            : [
              ['#F5F1E7', 0.0],
              ['#E5ECE8', 0.34],
              ['#C5D9D2', 0.68],
              ['#94B5AC', 1.0]
            ]
        })

      // 1. 远景深海丝绸浪涛（外层单次平滑位移，内层恒定永续 GPU 浮动，零耦合零抽搐）
      Stack() {
        Canvas(this.wave1Ctx)
          .width('100%')
          .height('100%')
          .translate({
            x: this.wavePhase1 ? 30 : -30,
            y: this.wavePhase1 ? -14 : 14
          })
          .rotate({ angle: this.wavePhase1 ? 2.6 : -2.6 })
          .onReady(() => {
            this.wave1Ready = true;
            this.wave1LastW = this.wave1Ctx.width;
            this.wave1LastH = this.wave1Ctx.height;
            this.drawBackWave();
          })
          .onAreaChange((_oldVal: Area, newVal: Area) => {
            const w = Number(newVal.width);
            const h = Number(newVal.height);
            if (this.wave1Ready && (Math.abs(w - this.wave1LastW) >= 1 || Math.abs(h - this.wave1LastH) >= 1)) {
              this.wave1LastW = w;
              this.wave1LastH = h;
              this.drawBackWave();
            }
          })
      }
      .width('148%')
      .height('92%')
      .position({ x: '-24%', y: this.variant === 'home' ? '22%' : '42%' })
      .animation({ duration: 420, curve: Curve.EaseOut })

      // 2. 中景跃金流光海浪
      Stack() {
        Canvas(this.wave2Ctx)
          .width('100%')
          .height('100%')
          .translate({
            x: this.wavePhase2 ? -34 : 34,
            y: this.wavePhase2 ? 14 : -14
          })
          .scale({
            x: this.wavePhase2 ? 1.05 : 0.98,
            y: this.wavePhase2 ? 1.06 : 0.97
          })
          .onReady(() => {
            this.wave2Ready = true;
            this.wave2LastW = this.wave2Ctx.width;
            this.wave2LastH = this.wave2Ctx.height;
            this.drawMidWave();
          })
          .onAreaChange((_oldVal: Area, newVal: Area) => {
            const w = Number(newVal.width);
            const h = Number(newVal.height);
            if (this.wave2Ready && (Math.abs(w - this.wave2LastW) >= 1 || Math.abs(h - this.wave2LastH) >= 1)) {
              this.wave2LastW = w;
              this.wave2LastH = h;
              this.drawMidWave();
            }
          })
      }
      .width('148%')
      .height('78%')
      .position({ x: '-24%', y: this.variant === 'home' ? '40%' : '56%' })
      .animation({ duration: 420, curve: Curve.EaseOut })

      // 3. 近景焦散丝带浪花（在底部玻璃卡片下方真实流动折射）
      Stack() {
        Canvas(this.wave3Ctx)
          .width('100%')
          .height('100%')
          .translate({
            x: this.wavePhase3 ? 38 : -38,
            y: this.wavePhase3 ? -14 : 12
          })
          .rotate({ angle: this.wavePhase3 ? -2.4 : 2.4 })
          .scale({
            x: this.wavePhase3 ? 1.04 : 0.98,
            y: this.wavePhase3 ? 1.06 : 0.96
          })
          .onReady(() => {
            this.wave3Ready = true;
            this.wave3LastW = this.wave3Ctx.width;
            this.wave3LastH = this.wave3Ctx.height;
            this.drawCausticWave();
          })
          .onAreaChange((_oldVal: Area, newVal: Area) => {
            const w = Number(newVal.width);
            const h = Number(newVal.height);
            if (this.wave3Ready && (Math.abs(w - this.wave3LastW) >= 1 || Math.abs(h - this.wave3LastH) >= 1)) {
              this.wave3LastW = w;
              this.wave3LastH = h;
              this.drawCausticWave();
            }
          })
      }
      .width('150%')
      .height('46%')
      .position({ x: '-25%', y: this.variant === 'home' ? '64%' : '72%' })
      .animation({ duration: 420, curve: Curve.EaseOut })

      // 4. 首页专属主角：海中漂浮的「X 型交错双棋子雕塑」（独立组件隔离动画生命周期）
      if (this.variant === 'home') {
        HomeFloatingPiecesStage({
          themeMode: this.themeMode,
          reactionSeq: this.reactionSeq
        })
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
    ctx.bezierCurveTo(w * 0.28, h * 0.48, w * 0.62, h * 0.12, w, h * 0.24);
    ctx.lineTo(w, h);
    ctx.lineTo(0, h);
    ctx.closePath();

    const fill = ctx.createLinearGradient(0, h * 0.12, w * 0.88, h);
    if (this.isDark()) {
      fill.addColorStop(0.0, 'rgba(66, 114, 188, 0.28)');
      fill.addColorStop(0.42, 'rgba(28, 48, 86, 0.22)');
      fill.addColorStop(1.0, 'rgba(5, 6, 10, 0.0)');
    } else {
      fill.addColorStop(0.0, 'rgba(122, 168, 158, 0.26)');
      fill.addColorStop(0.45, 'rgba(156, 190, 180, 0.20)');
      fill.addColorStop(1.0, 'rgba(220, 232, 226, 0.0)');
    }
    ctx.fillStyle = fill;
    ctx.fill();

    ctx.beginPath();
    ctx.moveTo(0, h * 0.34);
    ctx.bezierCurveTo(w * 0.28, h * 0.48, w * 0.62, h * 0.12, w, h * 0.24);
    ctx.strokeStyle = this.isDark() ? 'rgba(196, 214, 240, 0.16)' : 'rgba(255, 255, 255, 0.38)';
    ctx.lineWidth = 1.4;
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
    ctx.moveTo(0, h * 0.42);
    ctx.bezierCurveTo(w * 0.32, h * 0.16, w * 0.68, h * 0.54, w, h * 0.22);
    ctx.lineTo(w, h);
    ctx.lineTo(0, h);
    ctx.closePath();

    const fill = ctx.createLinearGradient(0, h * 0.16, w, h * 0.96);
    if (this.isDark()) {
      fill.addColorStop(0.0, 'rgba(92, 136, 206, 0.20)');
      fill.addColorStop(0.48, 'rgba(56, 94, 158, 0.18)');
      fill.addColorStop(1.0, 'rgba(5, 6, 10, 0.0)');
    } else {
      fill.addColorStop(0.0, 'rgba(138, 178, 168, 0.22)');
      fill.addColorStop(0.48, 'rgba(96, 146, 136, 0.18)');
      fill.addColorStop(1.0, 'rgba(162, 194, 186, 0.0)');
    }
    ctx.fillStyle = fill;
    ctx.fill();

    ctx.beginPath();
    ctx.moveTo(0, h * 0.42);
    ctx.bezierCurveTo(w * 0.32, h * 0.16, w * 0.68, h * 0.54, w, h * 0.22);
    ctx.strokeStyle = this.isDark() ? 'rgba(220, 232, 248, 0.18)' : 'rgba(255, 255, 255, 0.48)';
    ctx.lineWidth = 1.3;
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
      return h * (0.32 + 0.11 * Math.sin(u * Math.PI * 3.2 + 0.4) + 0.045 * Math.sin(u * Math.PI * 5.6 + 1.9));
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

    const fill = ctx.createLinearGradient(0, h * 0.14, w * 0.92, h);
    if (this.isDark()) {
      fill.addColorStop(0.0, 'rgba(84, 132, 206, 0.22)');
      fill.addColorStop(0.45, 'rgba(48, 86, 152, 0.18)');
      fill.addColorStop(0.78, 'rgba(22, 40, 74, 0.16)');
      fill.addColorStop(1.0, 'rgba(5, 6, 10, 0.04)');
    } else {
      fill.addColorStop(0.0, 'rgba(116, 162, 152, 0.22)');
      fill.addColorStop(0.44, 'rgba(72, 124, 114, 0.20)');
      fill.addColorStop(0.78, 'rgba(44, 86, 78, 0.18)');
      fill.addColorStop(1.0, 'rgba(34, 68, 62, 0.08)');
    }
    ctx.fillStyle = fill;
    ctx.fill();

    ctx.beginPath();
    ctx.moveTo(0, waveY(0));
    for (let i = 1; i <= steps; i++) {
      const u = i / steps;
      ctx.lineTo(u * w, waveY(u));
    }
    ctx.strokeStyle = this.isDark() ? 'rgba(224, 236, 250, 0.22)' : 'rgba(255, 255, 255, 0.52)';
    ctx.lineWidth = 1.4;
    ctx.stroke();

    const causticY = (u: number): number => {
      return h * (0.48 + 0.085 * Math.sin(u * Math.PI * 2.8 + 2.4) + 0.035 * Math.sin(u * Math.PI * 5.0 + 0.6));
    };
    const ribbonGrad = ctx.createLinearGradient(0, h * 0.5, w, h * 0.5);
    if (this.isDark()) {
      ribbonGrad.addColorStop(0.0, 'rgba(132, 184, 248, 0.02)');
      ribbonGrad.addColorStop(0.35, 'rgba(196, 218, 246, 0.16)');
      ribbonGrad.addColorStop(0.68, 'rgba(132, 184, 248, 0.18)');
      ribbonGrad.addColorStop(1.0, 'rgba(132, 184, 248, 0.02)');
    } else {
      ribbonGrad.addColorStop(0.0, 'rgba(255, 255, 255, 0.02)');
      ribbonGrad.addColorStop(0.36, 'rgba(255, 255, 255, 0.24)');
      ribbonGrad.addColorStop(0.68, 'rgba(228, 242, 238, 0.22)');
      ribbonGrad.addColorStop(1.0, 'rgba(255, 255, 255, 0.02)');
    }
    ctx.beginPath();
    ctx.moveTo(0, causticY(0));
    for (let i = 1; i <= steps; i++) {
      const u = i / steps;
      ctx.lineTo(u * w, causticY(u));
    }
    ctx.strokeStyle = ribbonGrad;
    ctx.lineWidth = 7;
    ctx.lineCap = 'round';
    ctx.stroke();
  }
}
