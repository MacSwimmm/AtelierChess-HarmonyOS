/**
 * 双主题沉浸式海洋光影舞台与「X 型海中浮沉双棋子雕塑」（Cinematic Ocean Stage）
 * 设计理念：
 * - 首页（home）：彻底告别静态桌面照片，构建双主题程序化流动海洋舞台——
 *   · 素影浅色：晨曦珍珠雾海 × 玉青与香槟金三层丝绸浪涛，纯净高级且为底部液态玻璃提供真实流动折射；
 *   · 影金暗色：深邃午夜蓝海 × 鎏金与月蓝三层极光海浪，幽邃奢华。
 * - 视觉主角：白玉鎏金王后（Queen）与黑曜鎏金骑士（Knight）以 X 型交错悬浮于海流中央，
 *   由双层独立 GPU 变换驱动：
 *   1. 外层（入场与交互响应层）：进入 APP / 返回首页 / 轻触海域时，双棋子自深海以流体弹簧浮升破水交错，
 *      同时于交点激起双环「浮光金漪」水波光环；
 *   2. 内层（永续海中漂浮层）：双棋子以异相质数比周期（4.6s / 3.8s）独立沉浮、横摆与轻柔摇曳，
 *      RenderService GPU 120Hz 原生合成，JS 线程 0% 持续开销。
 * - 对弈与子页（game）：浅色保留静谧石灰华建筑光影墙面，深色保留低幅暗海丝绸波光，专注对弈不抢戏。
 */
import { curves } from '@kit.ArkUI';
import { ThemeMode } from '../model/AtelierTheme';

@Component
export struct CinematicBackdrop {
  @Prop @Watch('onBackdropChanged') variant: string = 'home'; // 'home' | 'game'
  @Prop @Watch('onBackdropChanged') themeMode: ThemeMode = 'light';
  @Prop @Watch('onReactionTriggered') reactionSeq: number = 0;

  // 三层丝绸海浪画布（仅 onReady / 切换主题时绘制一次，动画全由 GPU 合成）
  private wave1Settings: RenderingContextSettings = new RenderingContextSettings(true);
  private wave1Ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.wave1Settings);
  private wave1Ready: boolean = false;

  private wave2Settings: RenderingContextSettings = new RenderingContextSettings(true);
  private wave2Ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.wave2Settings);
  private wave2Ready: boolean = false;

  private wave3Settings: RenderingContextSettings = new RenderingContextSettings(true);
  private wave3Ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.wave3Settings);
  private wave3Ready: boolean = false;

  // 首页 X 型交错双棋子雕塑画布（白玉王后 × 黑曜骑士）
  private queenSettings: RenderingContextSettings = new RenderingContextSettings(true);
  private queenCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.queenSettings);
  private queenReady: boolean = false;

  private knightSettings: RenderingContextSettings = new RenderingContextSettings(true);
  private knightCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.knightSettings);
  private knightReady: boolean = false;

  // 通用背景 GPU 永续波动状态
  @State private kenBurnsActive: boolean = false;
  @State private gamePhotoLoaded: boolean = false;
  @State private wavePhase1: boolean = false;
  @State private wavePhase2: boolean = false;
  @State private wavePhase3: boolean = false;

  // 双棋子永续海中浮沉相位（异相异步）
  @State private queenFloat: boolean = false;
  @State private knightFloat: boolean = false;
  @State private seaAuraPulse: boolean = false;

  // 双棋子入场 & 海流拨动弹性反应状态（外层弹簧容器）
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

  private timers: number[] = [];
  private lastVariant: string = 'home';

  private restartContinuousFloat(): void {
    this.wavePhase1 = false;
    this.wavePhase2 = false;
    this.wavePhase3 = false;
    this.seaAuraPulse = false;
    this.queenFloat = false;
    this.knightFloat = false;
    this.scheduleTimer(() => {
      this.kenBurnsActive = true;
      this.wavePhase1 = true;
      this.wavePhase2 = true;
      this.wavePhase3 = true;
      this.seaAuraPulse = true;
      this.queenFloat = true;
    }, 60);
    this.scheduleTimer(() => {
      this.knightFloat = true;
    }, 520);
  }

  aboutToAppear(): void {
    this.lastVariant = this.variant;
    this.restartContinuousFloat();

    if (this.variant === 'home') {
      this.playPiecesEntrance(true);
    }
  }

  aboutToDisappear(): void {
    this.clearTimers();
  }

  private scheduleTimer(fn: () => void, delayMs: number): void {
    const id = setTimeout(() => {
      fn();
    }, delayMs);
    this.timers.push(id);
  }

  private clearTimers(): void {
    for (const id of this.timers) {
      clearTimeout(id);
    }
    this.timers = [];
  }

  onBackdropChanged(): void {
    this.clearTimers();
    this.redrawOceanLayers();
    if (this.variant === 'home' && this.lastVariant !== 'home') {
      this.restartContinuousFloat();
      this.playPiecesEntrance(true);
    } else if (this.variant === 'home') {
      // 切换素影 / 影金主题时触发一次灵动浮力波涌反应，并确保海浪持续运转
      this.restartContinuousFloat();
      this.playBuoyantWaveReact();
    } else {
      this.restartContinuousFloat();
    }
    this.lastVariant = this.variant;
  }

  onReactionTriggered(): void {
    if (this.variant === 'home') {
      this.playBuoyantWaveReact();
    }
  }

  /**
   * 进入 APP 或返回首页时的电影级「深海浮升 · X 型交错汇聚」入场反应
   */
  private playPiecesEntrance(fromDeep: boolean): void {
    const uiCtx = this.getUIContext();
    if (fromDeep) {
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
    }

    this.scheduleTimer(() => {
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

    this.scheduleTimer(() => {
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

    this.scheduleTimer(() => {
      this.triggerOceanRipple();
    }, 240);
  }

  /**
   * 主题切换或轻触海域时：双棋子如被海浪托举般微沉-旋摆-弹性回浮，并激起浮光水环
   */
  private playBuoyantWaveReact(): void {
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

    this.scheduleTimer(() => {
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
    this.ripple1Opacity = this.themeMode === 'dark' ? 0.85 : 0.78;
    this.ripple2Scale = 0.22;
    this.ripple2Opacity = this.themeMode === 'dark' ? 0.70 : 0.65;

    this.scheduleTimer(() => {
      uiCtx.animateTo({
        duration: 1050,
        curve: Curve.EaseOut
      }, () => {
        this.ripple1Scale = 1.88;
        this.ripple1Opacity = 0.0;
      });
    }, 16);

    this.scheduleTimer(() => {
      uiCtx.animateTo({
        duration: 1220,
        curve: Curve.EaseOut
      }, () => {
        this.ripple2Scale = 2.18;
        this.ripple2Opacity = 0.0;
      });
    }, 130);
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
    if (this.queenReady) {
      this.drawSculptedQueen();
    }
    if (this.knightReady) {
      this.drawSculptedKnight();
    }
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.themeMode === 'light' && this.variant !== 'home') {
        // 对弈/子页浅色：静谧石灰华建筑光影墙面（低干扰、专注棋盘与残局列表）
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor('#EAE6DE')

        Image($rawfile('photo_game_light.jpg'))
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Cover)
          .opacity(this.gamePhotoLoaded ? 1.0 : 0.0)
          .animation({ duration: 380, curve: Curve.EaseOut })
          .scale({
            x: this.kenBurnsActive ? 1.04 : 1.0,
            y: this.kenBurnsActive ? 1.04 : 1.0
          })
          .translate({
            x: this.kenBurnsActive ? 4 : -4,
            y: this.kenBurnsActive ? -5 : 5
          })
          .animation({
            duration: 24000,
            curve: Curve.EaseInOut,
            iterations: -1,
            playMode: PlayMode.Alternate
          })
          .onComplete(() => {
            this.gamePhotoLoaded = true;
          })

        Column()
          .width('100%')
          .height('100%')
          .linearGradient({
            angle: 180,
            colors: [
              ['rgba(248, 247, 243, 0.14)', 0.0],
              ['rgba(248, 247, 243, 0.18)', 0.48],
              ['rgba(248, 247, 243, 0.06)', 0.78],
              ['rgba(24, 28, 25, 0.08)', 1.0]
            ]
          })
      } else {
        // 首页（素影晨海 / 影金深海）与深色对弈页：程序化流动丝绸海洋舞台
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

        // 1. 远景深海丝绸浪涛
        Canvas(this.wave1Ctx)
          .width('148%')
          .height('92%')
          .position({ x: '-24%', y: this.variant === 'home' ? '22%' : '42%' })
          .translate({
            x: this.wavePhase1 ? 30 : -30,
            y: this.wavePhase1 ? -14 : 14
          })
          .rotate({ angle: this.wavePhase1 ? 2.6 : -2.6 })
          .animation({
            duration: 8400,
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

        // 2. 中景跃金流光海浪
        Canvas(this.wave2Ctx)
          .width('148%')
          .height('78%')
          .position({ x: '-24%', y: this.variant === 'home' ? '40%' : '56%' })
          .translate({
            x: this.wavePhase2 ? -34 : 34,
            y: this.wavePhase2 ? 14 : -14
          })
          .scale({
            x: this.wavePhase2 ? 1.05 : 0.98,
            y: this.wavePhase2 ? 1.06 : 0.97
          })
          .animation({
            duration: 6200,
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

        // 3. 近景焦散丝带浪花（在底部玻璃卡片下方真实流动折射）
        Canvas(this.wave3Ctx)
          .width('150%')
          .height('46%')
          .position({ x: '-25%', y: this.variant === 'home' ? '64%' : '72%' })
          .translate({
            x: this.wavePhase3 ? 38 : -38,
            y: this.wavePhase3 ? -14 : 12
          })
          .rotate({ angle: this.wavePhase3 ? -2.4 : 2.4 })
          .scale({
            x: this.wavePhase3 ? 1.04 : 0.98,
            y: this.wavePhase3 ? 1.06 : 0.96
          })
          .animation({
            duration: 4900,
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

        // 4. 首页专属主角：海中漂浮的「X 型交错双棋子雕塑」（白玉鎏金王后 × 黑曜鎏金骑士）
        if (this.variant === 'home') {
          this.FloatingCrossedPiecesStage()
        }
      }
    }
    .width('100%')
    .height('100%')
    .clip(true)
    .hitTestBehavior(HitTestMode.None)
  }

  /**
   * 首页「X 型海中浮沉双棋子雕塑」舞台
   */
  @Builder
  private FloatingCrossedPiecesStage() {
    Stack({ alignContent: Alignment.Center }) {
      // 海底折射呼吸光晕（托起交错双子，克制柔和）
      Row()
        .width(290)
        .height(290)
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
        .scale({
          x: this.seaAuraPulse ? 1.12 : 0.92,
          y: this.seaAuraPulse ? 1.12 : 0.92
        })
        .opacity(this.seaAuraPulse ? 0.90 : 0.56)
        .animation({
          duration: 4400,
          curve: Curve.EaseInOut,
          iterations: -1,
          playMode: PlayMode.Alternate
        })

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

      // 棋子 A（后景左上向右下斜摆，大间距舒展构图构成大气通透的 X 「\」臂）：白玉鎏金王后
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
          .animation({
            duration: 4600,
            curve: Curve.EaseInOut,
            iterations: -1,
            playMode: PlayMode.Alternate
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

      // 棋子 B（前景右上向左下斜摆，大间距舒展构图构成大气通透的 X 「/」臂）：黑曜鎏金骑士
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
          .animation({
            duration: 3800,
            curve: Curve.EaseInOut,
            iterations: -1,
            playMode: PlayMode.Alternate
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

    // 立体白玉/象牙鎏金光照渐变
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

    // 外轮廓鎏金/深松柏雕刻描边
    ctx.strokeStyle = dark ? 'rgba(255, 226, 146, 0.82)' : 'rgba(34, 58, 50, 0.42)';
    ctx.lineWidth = 1.8;
    ctx.stroke();

    // 3. 左侧镜面水光高光脊线（赋予圆柱雕塑立体感）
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

    // 4. 冠顶宝珠（五颗珍珠 + 顶端流金珠）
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

    // 3. 鎏金轮廓边光（Rim Light，水下折射感极强）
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
