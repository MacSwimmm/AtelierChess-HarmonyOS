/**
 * 「浮光跃金 · 水波碎芒」GPU 硬件合成光影层（Water-Surface Glitter & Crystal Caustics）
 * 设计理念（真正呼应「浮光跃金，静影沉璧」的真实光学物理）：
 * - 彻底摒弃廉价违和的圆点黄斑与浑浊大光球，回归日光/月光掠过真实海面涟漪时的物理光影：
 *   1. 全景斜向柔光扫光幕：极清透的香槟珠光光幕单向连贯巡游，营造流动天光感；
 *   2. 双层异相清透水光焦散网（Dual-Canvas Crystal Caustics）：无色银白细丝一次预绘，
 *      GPU 120Hz 逆向错相滑动产生轻盈水波折光干涉，JS 线程 0% 持续开销；
 *   3. 18 枚「水面跃金波光片」（Water-Surface Glint Shards）：极细长的水平梭形香槟金/珠白高光切片，
 *      贴合海浪波峰顺势横向游移、呼吸伸展与错相闪耀，如真实阳光在海浪上跳跃闪烁；
 *   4. 6 处极细锐利「碎钻星芒」（Pinpoint Diamond Glints）：1px 发丝级四芒星芒 + renderGroup 合批，
 *      在波峰与棋子边缘间歇骤亮一闪，高级克制、灵动流畅。
 */
import { ThemeMode } from '../model/AtelierTheme';

interface WaterGlintShard {
  id: number;
  xPct: string;
  yPct: string;
  widthVp: number;
  heightVp: number;
  dx: number;
  dy: number;
  tiltDeg: number;
  durationMs: number;
  phaseGroup: number; // 0 | 1 | 2 三组错相
  gameOnlyMargin: boolean;
}

interface DiamondSparkSpec {
  id: number;
  xPct: string;
  yPct: string;
  gameYPct: string;
  span: number;
  durationMs: number;
  phaseGroup: number;
  homeOnly: boolean;
}

// 18 枚贴合海浪起伏的水平细长「水面跃金波光片」（模拟阳光/月光在浪尖跳跃拉长的水光）
const WATER_GLINT_SHARDS: WaterGlintShard[] = [
  { id: 1, xPct: '10%', yPct: '26%', widthVp: 36, heightVp: 1.8, dx: 26, dy: -6, tiltDeg: -4, durationMs: 2900, phaseGroup: 0, gameOnlyMargin: true },
  { id: 2, xPct: '64%', yPct: '22%', widthVp: 44, heightVp: 2.0, dx: -30, dy: 5, tiltDeg: 3, durationMs: 3600, phaseGroup: 1, gameOnlyMargin: true },
  { id: 3, xPct: '78%', yPct: '31%', widthVp: 28, heightVp: 1.6, dx: -22, dy: -7, tiltDeg: -3, durationMs: 2600, phaseGroup: 2, gameOnlyMargin: true },
  { id: 4, xPct: '16%', yPct: '38%', widthVp: 48, heightVp: 2.0, dx: 34, dy: 6, tiltDeg: 2, durationMs: 3400, phaseGroup: 1, gameOnlyMargin: false },
  { id: 5, xPct: '44%', yPct: '35%', widthVp: 32, heightVp: 1.6, dx: -24, dy: -5, tiltDeg: -2, durationMs: 2700, phaseGroup: 0, gameOnlyMargin: false },
  { id: 6, xPct: '72%', yPct: '43%', widthVp: 52, heightVp: 2.2, dx: -36, dy: 8, tiltDeg: 4, durationMs: 3900, phaseGroup: 2, gameOnlyMargin: false },
  { id: 7, xPct: '8%', yPct: '49%', widthVp: 40, heightVp: 1.8, dx: 32, dy: -6, tiltDeg: -3, durationMs: 3100, phaseGroup: 2, gameOnlyMargin: false },
  { id: 8, xPct: '32%', yPct: '52%', widthVp: 58, heightVp: 2.2, dx: 38, dy: 7, tiltDeg: 2, durationMs: 4100, phaseGroup: 0, gameOnlyMargin: false },
  { id: 9, xPct: '58%', yPct: '50%', widthVp: 34, heightVp: 1.7, dx: -28, dy: -6, tiltDeg: -4, durationMs: 2800, phaseGroup: 1, gameOnlyMargin: false },
  { id: 10, xPct: '82%', yPct: '54%', widthVp: 30, heightVp: 1.6, dx: -24, dy: 5, tiltDeg: 3, durationMs: 3300, phaseGroup: 0, gameOnlyMargin: false },
  { id: 11, xPct: '20%', yPct: '58%', widthVp: 54, heightVp: 2.2, dx: 36, dy: -7, tiltDeg: -2, durationMs: 3700, phaseGroup: 1, gameOnlyMargin: false },
  { id: 12, xPct: '48%', yPct: '61%', widthVp: 64, heightVp: 2.4, dx: -40, dy: 6, tiltDeg: 2, durationMs: 4300, phaseGroup: 2, gameOnlyMargin: false },
  { id: 13, xPct: '74%', yPct: '63%', widthVp: 42, heightVp: 1.8, dx: -32, dy: -5, tiltDeg: -3, durationMs: 3000, phaseGroup: 0, gameOnlyMargin: false },
  { id: 14, xPct: '12%', yPct: '70%', widthVp: 46, heightVp: 2.0, dx: 34, dy: 6, tiltDeg: 3, durationMs: 3500, phaseGroup: 2, gameOnlyMargin: false },
  { id: 15, xPct: '54%', yPct: '73%', widthVp: 56, heightVp: 2.2, dx: -38, dy: -6, tiltDeg: -2, durationMs: 3800, phaseGroup: 1, gameOnlyMargin: false },
  { id: 16, xPct: '18%', yPct: '84%', widthVp: 48, heightVp: 2.0, dx: 32, dy: -5, tiltDeg: -2, durationMs: 3200, phaseGroup: 0, gameOnlyMargin: true },
  { id: 17, xPct: '50%', yPct: '88%', widthVp: 58, heightVp: 2.2, dx: -34, dy: 6, tiltDeg: 2, durationMs: 4000, phaseGroup: 2, gameOnlyMargin: true },
  { id: 18, xPct: '76%', yPct: '85%', widthVp: 40, heightVp: 1.8, dx: -28, dy: -5, tiltDeg: -3, durationMs: 2900, phaseGroup: 1, gameOnlyMargin: true }
];

// 6 处极细锐利发丝级碎钻星芒（无浑浊大圆斑，纯粹珠宝级微光一闪）
const DIAMOND_SPARKS: DiamondSparkSpec[] = [
  { id: 1, xPct: '74%', yPct: '29%', gameYPct: '9%', span: 22, durationMs: 2800, phaseGroup: 0, homeOnly: false },
  { id: 2, xPct: '24%', yPct: '34%', gameYPct: '86%', span: 18, durationMs: 3500, phaseGroup: 1, homeOnly: false },
  { id: 3, xPct: '52%', yPct: '47%', gameYPct: '84%', span: 20, durationMs: 2400, phaseGroup: 2, homeOnly: true },
  { id: 4, xPct: '84%', yPct: '52%', gameYPct: '12%', span: 16, durationMs: 3100, phaseGroup: 1, homeOnly: true },
  { id: 5, xPct: '16%', yPct: '56%', gameYPct: '88%', span: 19, durationMs: 3800, phaseGroup: 0, homeOnly: true },
  { id: 6, xPct: '62%', yPct: '66%', gameYPct: '87%', span: 17, durationMs: 2700, phaseGroup: 2, homeOnly: false }
];

@Component
export struct LuminousCausticsLayer {
  @Prop @Watch('onConfigChanged') variant: string = 'home'; // 'home' | 'game'
  @Prop @Watch('onConfigChanged') themeMode: ThemeMode = 'light';

  // 双层预绘清透水光焦散画布（一次绘制，GPU 120Hz 逆向错相干涉）
  private causticASettings: RenderingContextSettings = new RenderingContextSettings(true);
  private causticACtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.causticASettings);
  private causticAReady: boolean = false;

  private causticBSettings: RenderingContextSettings = new RenderingContextSettings(true);
  private causticBCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.causticBSettings);
  private causticBReady: boolean = false;

  // 错相 GPU 驱动状态
  @State private sweepActive: boolean = false;
  @State private counterBeamActive: boolean = false;
  @State private causticPhaseA: boolean = false;
  @State private causticPhaseB: boolean = false;
  @State private phase0: boolean = false;
  @State private phase1: boolean = false;
  @State private phase2: boolean = false;

  private timers: number[] = [];

  aboutToAppear(): void {
    this.igniteAnimations();
  }

  aboutToDisappear(): void {
    this.clearTimers();
  }

  private clearTimers(): void {
    for (const id of this.timers) {
      clearTimeout(id);
    }
    this.timers = [];
  }

  private scheduleTimer(fn: () => void, delayMs: number): void {
    const id = setTimeout(() => {
      fn();
    }, delayMs);
    this.timers.push(id);
  }

  private igniteAnimations(): void {
    this.clearTimers();
    this.sweepActive = false;
    this.counterBeamActive = false;
    this.causticPhaseA = false;
    this.causticPhaseB = false;
    this.phase0 = false;
    this.phase1 = false;
    this.phase2 = false;

    this.scheduleTimer(() => {
      this.sweepActive = true;
      this.causticPhaseA = true;
      this.phase0 = true;
    }, 60);

    this.scheduleTimer(() => {
      this.counterBeamActive = true;
      this.causticPhaseB = true;
      this.phase1 = true;
    }, 460);

    this.scheduleTimer(() => {
      this.phase2 = true;
    }, 920);
  }

  onConfigChanged(): void {
    if (this.causticAReady) {
      this.drawCausticMeshA();
    }
    if (this.causticBReady) {
      this.drawCausticMeshB();
    }
    this.igniteAnimations();
  }

  private isDark(): boolean {
    return this.themeMode === 'dark';
  }

  private isPhaseActive(group: number): boolean {
    if (group === 0) {
      return this.phase0;
    }
    if (group === 1) {
      return this.phase1;
    }
    return this.phase2;
  }

  private shardMidColor(): string {
    return this.isDark() ? 'rgba(246, 214, 126, 0.72)' : 'rgba(232, 188, 86, 0.56)';
  }

  private shardPeakColor(): string {
    return this.isDark() ? '#FFF9E6' : '#FFFFFF';
  }

  private sparkEdgeColor(): string {
    return this.isDark() ? 'rgba(246, 212, 122, 0.78)' : 'rgba(224, 178, 74, 0.68)';
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      // 1. 全景斜向柔光扫光幕（极克制香槟清光，单向连贯巡游）
      Row()
        .width('84%')
        .height('165%')
        .position({ x: '8%', y: '-32%' })
        .rotate({ angle: 30 })
        .linearGradient({
          angle: 90,
          colors: this.isDark()
            ? [
              ['rgba(245, 232, 198, 0.0)', 0.0],
              ['rgba(238, 214, 152, 0.07)', 0.28],
              ['rgba(255, 244, 212, 0.14)', 0.50],
              ['rgba(238, 214, 152, 0.06)', 0.72],
              ['rgba(245, 232, 198, 0.0)', 1.0]
            ]
            : [
              ['rgba(255, 252, 242, 0.0)', 0.0],
              ['rgba(255, 250, 236, 0.12)', 0.28],
              ['rgba(255, 254, 248, 0.28)', 0.50],
              ['rgba(255, 250, 236, 0.10)', 0.72],
              ['rgba(255, 252, 242, 0.0)', 1.0]
            ]
        })
        .translate({
          x: this.sweepActive ? 360 : -360,
          y: this.sweepActive ? 54 : -54
        })
        .opacity(this.variant === 'home' ? 0.86 : 0.34)
        .animation({
          duration: this.variant === 'home' ? 5800 : 8200,
          curve: Curve.EaseInOut,
          iterations: -1,
          playMode: PlayMode.Normal
        })

      // 2. 次级反向清透水光折射幕（为底部液态玻璃提供柔和流光折射）
      Row()
        .width('155%')
        .height(this.variant === 'home' ? 185 : 128)
        .position({ x: '-27%', y: this.variant === 'home' ? '58%' : '76%' })
        .rotate({ angle: -19 })
        .linearGradient({
          angle: 180,
          colors: this.isDark()
            ? [
              ['rgba(220, 232, 248, 0.0)', 0.0],
              ['rgba(226, 214, 184, 0.07)', 0.42],
              ['rgba(244, 240, 224, 0.13)', 0.52],
              ['rgba(226, 214, 184, 0.05)', 0.66],
              ['rgba(220, 232, 248, 0.0)', 1.0]
            ]
            : [
              ['rgba(255, 255, 255, 0.0)', 0.0],
              ['rgba(255, 254, 248, 0.14)', 0.40],
              ['rgba(255, 255, 255, 0.26)', 0.52],
              ['rgba(255, 254, 248, 0.10)', 0.68],
              ['rgba(255, 255, 255, 0.0)', 1.0]
            ]
        })
        .translate({
          x: this.counterBeamActive ? -84 : 84,
          y: this.counterBeamActive ? 18 : -18
        })
        .opacity(this.counterBeamActive ? 0.82 : 0.30)
        .animation({
          duration: 6600,
          curve: Curve.EaseInOut,
          iterations: -1,
          playMode: PlayMode.Alternate
        })

      // 3. 首页专属：双层异相清透水光焦散波纹网（一次预绘 + GPU 120Hz 逆向干涉）
      if (this.variant === 'home') {
        Canvas(this.causticACtx)
          .width('156%')
          .height('68%')
          .position({ x: '-28%', y: '14%' })
          .translate({
            x: this.causticPhaseA ? 74 : -74,
            y: this.causticPhaseA ? -26 : 26
          })
          .rotate({ angle: this.causticPhaseA ? 5.2 : -5.2 })
          .scale({
            x: this.causticPhaseA ? 1.09 : 0.96,
            y: this.causticPhaseA ? 1.07 : 0.96
          })
          .opacity(this.causticPhaseA ? 0.94 : 0.46)
          .animation({
            duration: 5400,
            curve: Curve.EaseInOut,
            iterations: -1,
            playMode: PlayMode.Alternate
          })
          .onReady(() => {
            this.causticAReady = true;
            this.drawCausticMeshA();
          })
          .onAreaChange(() => {
            if (this.causticAReady) {
              this.drawCausticMeshA();
            }
          })

        Canvas(this.causticBCtx)
          .width('156%')
          .height('64%')
          .position({ x: '-28%', y: '22%' })
          .translate({
            x: this.causticPhaseB ? -68 : 68,
            y: this.causticPhaseB ? 24 : -24
          })
          .rotate({ angle: this.causticPhaseB ? -6.0 : 4.6 })
          .scale({
            x: this.causticPhaseB ? 0.95 : 1.08,
            y: this.causticPhaseB ? 1.08 : 0.95
          })
          .opacity(this.causticPhaseB ? 0.92 : 0.40)
          .animation({
            duration: 4100,
            curve: Curve.EaseInOut,
            iterations: -1,
            playMode: PlayMode.Alternate
          })
          .onReady(() => {
            this.causticBReady = true;
            this.drawCausticMeshB();
          })
          .onAreaChange(() => {
            if (this.causticBReady) {
              this.drawCausticMeshB();
            }
          })
      }

      // 4. 18 枚「水面跃金波光片」（贴合海浪波峰的水平梭形鎏金/珠白高光切片，真实水光跳跃）
      ForEach(WATER_GLINT_SHARDS, (shard: WaterGlintShard) => {
        if (this.variant === 'home' || shard.gameOnlyMargin) {
          Row()
            .width(shard.widthVp)
            .height(shard.heightVp)
            .borderRadius(999)
            .linearGradient({
              angle: 90,
              colors: [
                ['rgba(255, 255, 255, 0.0)', 0.0],
                [this.shardMidColor(), 0.24],
                [this.shardPeakColor(), 0.50],
                [this.shardMidColor(), 0.76],
                ['rgba(255, 255, 255, 0.0)', 1.0]
              ]
            })
            .position({ x: shard.xPct, y: shard.yPct })
            .rotate({ angle: shard.tiltDeg })
            .translate({
              x: this.isPhaseActive(shard.phaseGroup) ? shard.dx : -shard.dx * 0.5,
              y: this.isPhaseActive(shard.phaseGroup) ? shard.dy : -shard.dy * 0.5
            })
            .scale({
              x: this.isPhaseActive(shard.phaseGroup) ? 1.42 : 0.36,
              y: this.isPhaseActive(shard.phaseGroup) ? 1.15 : 0.65
            })
            .opacity(this.isPhaseActive(shard.phaseGroup) ? (this.isDark() ? 0.92 : 0.88) : 0.05)
            .animation({
              duration: shard.durationMs,
              curve: Curve.EaseInOut,
              iterations: -1,
              playMode: PlayMode.Alternate
            })
        }
      }, (shard: WaterGlintShard) => `${this.themeMode}_${this.variant}_shard_${shard.id}`)

      // 5. 6 处极细发丝级「碎钻星芒」（克制锐利，无违和大圆斑，renderGroup 合批）
      ForEach(DIAMOND_SPARKS, (spark: DiamondSparkSpec) => {
        if (this.variant === 'home' || !spark.homeOnly) {
          this.PinpointDiamondSpark(
            spark.xPct,
            this.variant === 'home' ? spark.yPct : spark.gameYPct,
            this.variant === 'home' ? spark.span : Math.round(spark.span * 0.68),
            this.isPhaseActive(spark.phaseGroup),
            spark.durationMs
          )
        }
      }, (spark: DiamondSparkSpec) => `${this.themeMode}_${this.variant}_spark_${spark.id}`)
    }
    .width('100%')
    .height('100%')
    .clip(true)
    .hitTestBehavior(HitTestMode.None)
  }

  /**
   * 预绘焦散波纹网 A：无色清透珠光水波折射丝（仅绘制一次）
   */
  private drawCausticMeshA(): void {
    const w = this.causticACtx.width;
    const h = this.causticACtx.height;
    if (w <= 0 || h <= 0) {
      return;
    }
    const ctx = this.causticACtx;
    ctx.clearRect(0, 0, w, h);

    const dark = this.isDark();
    const steps = 64;

    for (let k = 0; k < 4; k++) {
      const baseY = h * (0.18 + k * 0.21);
      const amp = h * (0.075 + (k % 2) * 0.032);
      const freq = 2.4 + k * 0.65;
      const phase = k * 1.45;

      const grad = ctx.createLinearGradient(0, baseY - amp, w, baseY + amp);
      if (dark) {
        grad.addColorStop(0.0, 'rgba(220, 232, 248, 0.0)');
        grad.addColorStop(0.30, 'rgba(226, 236, 248, 0.09)');
        grad.addColorStop(0.52, 'rgba(255, 252, 242, 0.16)');
        grad.addColorStop(0.76, 'rgba(216, 230, 246, 0.08)');
        grad.addColorStop(1.0, 'rgba(220, 232, 248, 0.0)');
      } else {
        grad.addColorStop(0.0, 'rgba(255, 255, 255, 0.0)');
        grad.addColorStop(0.28, 'rgba(255, 255, 255, 0.16)');
        grad.addColorStop(0.52, 'rgba(255, 255, 255, 0.34)');
        grad.addColorStop(0.76, 'rgba(255, 255, 255, 0.14)');
        grad.addColorStop(1.0, 'rgba(255, 255, 255, 0.0)');
      }

      ctx.beginPath();
      for (let i = 0; i <= steps; i++) {
        const u = i / steps;
        const x = u * w;
        const y = baseY + amp * Math.sin(u * Math.PI * freq + phase) + amp * 0.35 * Math.cos(u * Math.PI * (freq * 1.8) - phase);
        if (i === 0) {
          ctx.moveTo(x, y);
        } else {
          ctx.lineTo(x, y);
        }
      }
      ctx.strokeStyle = grad;
      ctx.lineWidth = k % 2 === 0 ? 4.6 : 2.5;
      ctx.lineCap = 'round';
      ctx.stroke();

      ctx.strokeStyle = dark ? 'rgba(255, 255, 255, 0.13)' : 'rgba(255, 255, 255, 0.40)';
      ctx.lineWidth = 1.0;
      ctx.stroke();
    }
  }

  /**
   * 预绘焦散波纹网 B：逆向极细无色水纹折射丝（与网 A 交错呈现纯净水波折光）
   */
  private drawCausticMeshB(): void {
    const w = this.causticBCtx.width;
    const h = this.causticBCtx.height;
    if (w <= 0 || h <= 0) {
      return;
    }
    const ctx = this.causticBCtx;
    ctx.clearRect(0, 0, w, h);

    const dark = this.isDark();
    const steps = 64;

    for (let k = 0; k < 3; k++) {
      const baseY = h * (0.24 + k * 0.26);
      const amp = h * (0.09 + (k % 2) * 0.03);
      const freq = 3.1 + k * 0.8;
      const phase = 2.1 + k * 1.7;

      const grad = ctx.createLinearGradient(w, baseY - amp, 0, baseY + amp);
      if (dark) {
        grad.addColorStop(0.0, 'rgba(220, 234, 250, 0.0)');
        grad.addColorStop(0.34, 'rgba(232, 240, 252, 0.11)');
        grad.addColorStop(0.64, 'rgba(148, 196, 248, 0.11)');
        grad.addColorStop(1.0, 'rgba(220, 234, 250, 0.0)');
      } else {
        grad.addColorStop(0.0, 'rgba(255, 255, 255, 0.0)');
        grad.addColorStop(0.34, 'rgba(255, 255, 255, 0.18)');
        grad.addColorStop(0.62, 'rgba(246, 252, 250, 0.32)');
        grad.addColorStop(1.0, 'rgba(255, 255, 255, 0.0)');
      }

      ctx.beginPath();
      for (let i = 0; i <= steps; i++) {
        const u = i / steps;
        const x = u * w;
        const y = baseY - amp * Math.sin(u * Math.PI * freq + phase) + amp * 0.4 * Math.sin(u * Math.PI * (freq * 1.6) + 0.8);
        if (i === 0) {
          ctx.moveTo(x, y);
        } else {
          ctx.lineTo(x, y);
        }
      }
      ctx.strokeStyle = grad;
      ctx.lineWidth = k === 1 ? 3.8 : 2.0;
      ctx.lineCap = 'round';
      ctx.stroke();
    }

    ctx.strokeStyle = dark ? 'rgba(226, 238, 252, 0.12)' : 'rgba(255, 255, 255, 0.28)';
    ctx.lineWidth = 1.0;
    ctx.beginPath();
    ctx.ellipse(w * 0.44, h * 0.44, w * 0.16, h * 0.11, -0.24, 0, Math.PI * 1.45);
    ctx.stroke();

    ctx.beginPath();
    ctx.ellipse(w * 0.62, h * 0.62, w * 0.13, h * 0.08, 0.28, Math.PI * 0.35, Math.PI * 1.85);
    ctx.stroke();
  }

  /**
   * 极细发丝级四芒「碎钻星芒」（renderGroup 硬件合批，清透锐利、绝不浑浊）
   */
  @Builder
  PinpointDiamondSpark(xPct: string, yPct: string, span: number, active: boolean, durationMs: number) {
    Stack({ alignContent: Alignment.Center }) {
      // 横向极细光针（略长，呼应水面水平反光）
      Row()
        .width(span * 1.35)
        .height(1.1)
        .linearGradient({
          angle: 90,
          colors: [
            ['rgba(255, 255, 255, 0.0)', 0.0],
            [this.sparkEdgeColor(), 0.34],
            ['#FFFFFF', 0.50],
            [this.sparkEdgeColor(), 0.66],
            ['rgba(255, 255, 255, 0.0)', 1.0]
          ]
        })
      // 纵向极细光针
      Column()
        .width(1.1)
        .height(span)
        .linearGradient({
          angle: 180,
          colors: [
            ['rgba(255, 255, 255, 0.0)', 0.0],
            [this.sparkEdgeColor(), 0.34],
            ['#FFFFFF', 0.50],
            [this.sparkEdgeColor(), 0.66],
            ['rgba(255, 255, 255, 0.0)', 1.0]
          ]
        })
      // 针尖纯白星核
      Row()
        .width(2.4)
        .height(2.4)
        .borderRadius(999)
        .backgroundColor('#FFFFFF')
    }
    .width(span * 1.35)
    .height(span)
    .renderGroup(true)
    .position({ x: xPct, y: yPct })
    .rotate({ angle: active ? 22 : -14 })
    .scale({ x: active ? 1.24 : 0.28, y: active ? 1.24 : 0.28 })
    .opacity(active ? 0.96 : 0.04)
    .animation({
      duration: durationMs,
      curve: Curve.EaseInOut,
      iterations: -1,
      playMode: PlayMode.Alternate
    })
  }
}
