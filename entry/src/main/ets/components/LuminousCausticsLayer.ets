/**
 * 「浮光跃金 · 鎏金焦散」旗舰级 GPU 硬件合成动态光影层（Luminous Liquid-Gold Caustics）
 * 架构与美学亮点：
 * 1. 全景斜向丁达尔鎏金扫光幕：单向连续巡游（PlayMode.Normal）+ 次级反向焦散光幕，
 *    采用双主题高显色蜂蜜金/熔金调色，彻底杜绝浅色模式白底白光不可见的问题；
 * 2. 双层异相液态焦散波纹网（Dual-Canvas Moiré Caustics）：两张水波金丝画布仅在 onReady 绘制一次，
 *    通过质数比周期（5.4s / 4.1s）逆向错相 GPU 滑动产生真实的水光焦散干涉律动，JS 线程 0% 逐帧开销；
 * 3. 三枚电影景深暖金 Bokeh 光斑：纯 radialGradient 广幅漫游，为底部高透液态玻璃提供流动鎏金折射源；
 * 4. 16 枚三组错相升腾跃金微尘：舍弃昂贵 .shadow()，改用纯径向光学辉光粒子，大幅度灵动升腾闪烁；
 * 5. 五处八芒碎钻「跃金」星芒：搭配 .renderGroup(true) 硬件合批，骤亮旋转绽放，极度流畅。
 */
import { ThemeMode } from '../model/AtelierTheme';

interface GoldMoteSpec {
  id: number;
  xPct: string;
  yPct: string;
  size: number;
  dx: number;
  dy: number;
  durationMs: number;
  phaseGroup: number; // 0 | 1 | 2 错相启动组
  gameOnlyMargin: boolean;
}

interface BokehOrbSpec {
  id: number;
  xPct: string;
  yPct: string;
  size: number;
  dx: number;
  dy: number;
  durationMs: number;
  phaseGroup: number;
}

interface StarGlintSpec {
  id: number;
  xPct: string;
  yPct: string;
  gameYPct: string;
  span: number;
  durationMs: number;
  phaseGroup: number;
  homeOnly: boolean;
}

const GOLD_MOTES: GoldMoteSpec[] = [
  { id: 1, xPct: '10%', yPct: '18%', size: 11, dx: 34, dy: -82, durationMs: 3400, phaseGroup: 0, gameOnlyMargin: true },
  { id: 2, xPct: '26%', yPct: '28%', size: 15, dx: -28, dy: -98, durationMs: 4200, phaseGroup: 1, gameOnlyMargin: true },
  { id: 3, xPct: '44%', yPct: '20%', size: 9, dx: 42, dy: -76, durationMs: 2900, phaseGroup: 2, gameOnlyMargin: true },
  { id: 4, xPct: '66%', yPct: '16%', size: 13, dx: -36, dy: -90, durationMs: 3800, phaseGroup: 0, gameOnlyMargin: true },
  { id: 5, xPct: '84%', yPct: '24%', size: 10, dx: -26, dy: -84, durationMs: 3200, phaseGroup: 1, gameOnlyMargin: true },
  { id: 6, xPct: '18%', yPct: '44%', size: 14, dx: 46, dy: -112, durationMs: 4500, phaseGroup: 2, gameOnlyMargin: false },
  { id: 7, xPct: '38%', yPct: '48%', size: 17, dx: -34, dy: -124, durationMs: 4900, phaseGroup: 0, gameOnlyMargin: false },
  { id: 8, xPct: '56%', yPct: '40%', size: 10, dx: 38, dy: -94, durationMs: 3100, phaseGroup: 1, gameOnlyMargin: false },
  { id: 9, xPct: '76%', yPct: '46%', size: 15, dx: -44, dy: -116, durationMs: 4100, phaseGroup: 2, gameOnlyMargin: false },
  { id: 10, xPct: '88%', yPct: '54%', size: 11, dx: -32, dy: -88, durationMs: 3500, phaseGroup: 0, gameOnlyMargin: false },
  { id: 11, xPct: '28%', yPct: '62%', size: 12, dx: 50, dy: -108, durationMs: 3900, phaseGroup: 1, gameOnlyMargin: false },
  { id: 12, xPct: '52%', yPct: '64%', size: 16, dx: -38, dy: -128, durationMs: 4700, phaseGroup: 2, gameOnlyMargin: false },
  { id: 13, xPct: '72%', yPct: '60%', size: 9, dx: 30, dy: -82, durationMs: 2800, phaseGroup: 0, gameOnlyMargin: false },
  { id: 14, xPct: '16%', yPct: '84%', size: 13, dx: 40, dy: -86, durationMs: 3600, phaseGroup: 1, gameOnlyMargin: true },
  { id: 15, xPct: '50%', yPct: '88%', size: 15, dx: -34, dy: -96, durationMs: 4300, phaseGroup: 2, gameOnlyMargin: true },
  { id: 16, xPct: '82%', yPct: '85%', size: 11, dx: -38, dy: -80, durationMs: 3300, phaseGroup: 0, gameOnlyMargin: true }
];

const BOKEH_ORBS: BokehOrbSpec[] = [
  { id: 1, xPct: '14%', yPct: '28%', size: 96, dx: 58, dy: -36, durationMs: 5200, phaseGroup: 0 },
  { id: 2, xPct: '66%', yPct: '42%', size: 118, dx: -64, dy: 42, durationMs: 6100, phaseGroup: 1 },
  { id: 3, xPct: '34%', yPct: '74%', size: 108, dx: 52, dy: -46, durationMs: 4800, phaseGroup: 2 }
];

const STAR_GLINTS: StarGlintSpec[] = [
  { id: 1, xPct: '70%', yPct: '32%', gameYPct: '10%', span: 34, durationMs: 2900, phaseGroup: 0, homeOnly: false },
  { id: 2, xPct: '28%', yPct: '38%', gameYPct: '86%', span: 26, durationMs: 3600, phaseGroup: 1, homeOnly: false },
  { id: 3, xPct: '54%', yPct: '52%', gameYPct: '84%', span: 30, durationMs: 2500, phaseGroup: 2, homeOnly: true },
  { id: 4, xPct: '82%', yPct: '58%', gameYPct: '12%', span: 24, durationMs: 3300, phaseGroup: 1, homeOnly: true },
  { id: 5, xPct: '22%', yPct: '66%', gameYPct: '88%', span: 28, durationMs: 4000, phaseGroup: 0, homeOnly: false }
];

@Component
export struct LuminousCausticsLayer {
  @Prop @Watch('onConfigChanged') variant: string = 'home'; // 'home' | 'game'
  @Prop @Watch('onConfigChanged') themeMode: ThemeMode = 'light';

  // 双层预绘「浮光跃金」水光焦散画布（一次绘制，GPU 120Hz 逆向错相干涉）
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
    }, 940);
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

  private glintCoreColor(): string {
    return this.isDark() ? '#FFF3C4' : '#E3A42B';
  }

  private glintMidColor(): string {
    return this.isDark() ? 'rgba(255, 224, 128, 0.92)' : 'rgba(224, 162, 42, 0.88)';
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      // 1. 全景斜向丁达尔「鎏金光幕」单向连贯扫光（PlayMode.Normal 持续掠过全屏）
      Row()
        .width('92%')
        .height('165%')
        .position({ x: '4%', y: '-32%' })
        .rotate({ angle: 30 })
        .linearGradient({
          angle: 90,
          colors: this.isDark()
            ? [
              ['rgba(232, 184, 72, 0.0)', 0.0],
              ['rgba(232, 184, 72, 0.16)', 0.28],
              ['rgba(255, 226, 134, 0.34)', 0.48],
              ['rgba(255, 246, 206, 0.40)', 0.53],
              ['rgba(232, 184, 72, 0.14)', 0.72],
              ['rgba(232, 184, 72, 0.0)', 1.0]
            ]
            : [
              ['rgba(232, 174, 48, 0.0)', 0.0],
              ['rgba(228, 168, 42, 0.18)', 0.26],
              ['rgba(248, 204, 88, 0.38)', 0.47],
              ['rgba(255, 244, 196, 0.54)', 0.53],
              ['rgba(224, 162, 38, 0.16)', 0.74],
              ['rgba(232, 174, 48, 0.0)', 1.0]
            ]
        })
        .translate({
          x: this.sweepActive ? 360 : -360,
          y: this.sweepActive ? 54 : -54
        })
        .opacity(this.variant === 'home' ? 0.96 : 0.42)
        .animation({
          duration: this.variant === 'home' ? 5400 : 7800,
          curve: Curve.EaseInOut,
          iterations: -1,
          playMode: PlayMode.Normal
        })

      // 2. 次级反向焦散流金光幕（为中下海域与液态玻璃提供持续交错的鎏金折射）
      Row()
        .width('155%')
        .height(this.variant === 'home' ? 210 : 140)
        .position({ x: '-27%', y: this.variant === 'home' ? '56%' : '76%' })
        .rotate({ angle: -19 })
        .linearGradient({
          angle: 180,
          colors: this.isDark()
            ? [
              ['rgba(232, 188, 78, 0.0)', 0.0],
              ['rgba(232, 188, 78, 0.22)', 0.40],
              ['rgba(255, 232, 154, 0.34)', 0.52],
              ['rgba(232, 188, 78, 0.16)', 0.66],
              ['rgba(232, 188, 78, 0.0)', 1.0]
            ]
            : [
              ['rgba(236, 182, 62, 0.0)', 0.0],
              ['rgba(232, 176, 54, 0.24)', 0.38],
              ['rgba(255, 236, 168, 0.46)', 0.52],
              ['rgba(232, 176, 54, 0.18)', 0.68],
              ['rgba(236, 182, 62, 0.0)', 1.0]
            ]
        })
        .translate({
          x: this.counterBeamActive ? -92 : 92,
          y: this.counterBeamActive ? 22 : -22
        })
        .opacity(this.counterBeamActive ? 0.94 : 0.38)
        .animation({
          duration: 6200,
          curve: Curve.EaseInOut,
          iterations: -1,
          playMode: PlayMode.Alternate
        })

      // 3. 首页专属：双层异相「浮光跃金」液态焦散波纹网（一次预绘 + GPU 逆向滑动干涉）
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
          .opacity(this.causticPhaseA ? 0.96 : 0.48)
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
          .opacity(this.causticPhaseB ? 0.94 : 0.42)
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

        // 4. 三枚电影景深暖金 Bokeh 光斑（纯径向渐变，极低开销）
        ForEach(BOKEH_ORBS, (orb: BokehOrbSpec) => {
          Row()
            .width(orb.size)
            .height(orb.size)
            .borderRadius(999)
            .radialGradient({
              center: ['50%', '50%'],
              radius: '50%',
              colors: this.isDark()
                ? [
                  ['rgba(255, 224, 130, 0.34)', 0.0],
                  ['rgba(232, 182, 68, 0.16)', 0.48],
                  ['rgba(232, 182, 68, 0.0)', 1.0]
                ]
                : [
                  ['rgba(255, 232, 146, 0.46)', 0.0],
                  ['rgba(232, 178, 56, 0.22)', 0.50],
                  ['rgba(232, 178, 56, 0.0)', 1.0]
                ]
            })
            .position({ x: orb.xPct, y: orb.yPct })
            .translate({
              x: this.isPhaseActive(orb.phaseGroup) ? orb.dx : -orb.dx * 0.55,
              y: this.isPhaseActive(orb.phaseGroup) ? orb.dy : -orb.dy * 0.55
            })
            .scale({
              x: this.isPhaseActive(orb.phaseGroup) ? 1.24 : 0.78,
              y: this.isPhaseActive(orb.phaseGroup) ? 1.24 : 0.78
            })
            .opacity(this.isPhaseActive(orb.phaseGroup) ? 0.92 : 0.34)
            .animation({
              duration: orb.durationMs,
              curve: Curve.EaseInOut,
              iterations: -1,
              playMode: PlayMode.Alternate
            })
        }, (orb: BokehOrbSpec) => `${this.themeMode}_bokeh_${orb.id}`)
      }

      // 5. 16 枚三组错相升腾「跃金微尘」（纯径向光学辉光，零 .shadow() 开销）
      ForEach(GOLD_MOTES, (mote: GoldMoteSpec) => {
        if (this.variant === 'home' || mote.gameOnlyMargin) {
          Row()
            .width(mote.size)
            .height(mote.size)
            .borderRadius(999)
            .radialGradient({
              center: ['50%', '50%'],
              radius: '50%',
              colors: this.isDark()
                ? [
                  ['rgba(255, 250, 224, 1.0)', 0.0],
                  ['rgba(252, 212, 102, 0.90)', 0.34],
                  ['rgba(228, 176, 54, 0.36)', 0.66],
                  ['rgba(228, 176, 54, 0.0)', 1.0]
                ]
                : [
                  ['rgba(255, 250, 214, 1.0)', 0.0],
                  ['rgba(232, 162, 28, 0.96)', 0.36],
                  ['rgba(196, 126, 14, 0.44)', 0.68],
                  ['rgba(196, 126, 14, 0.0)', 1.0]
                ]
            })
            .position({ x: mote.xPct, y: mote.yPct })
            .translate({
              x: this.isPhaseActive(mote.phaseGroup) ? mote.dx : -mote.dx * 0.45,
              y: this.isPhaseActive(mote.phaseGroup) ? mote.dy : 18
            })
            .scale({
              x: this.isPhaseActive(mote.phaseGroup) ? 1.38 : 0.54,
              y: this.isPhaseActive(mote.phaseGroup) ? 1.38 : 0.54
            })
            .opacity(this.isPhaseActive(mote.phaseGroup) ? 1.0 : 0.24)
            .animation({
              duration: mote.durationMs,
              curve: Curve.EaseInOut,
              iterations: -1,
              playMode: PlayMode.Alternate
            })
        }
      }, (mote: GoldMoteSpec) => `${this.themeMode}_${this.variant}_mote_${mote.id}`)

      // 6. 五处「跃金」八芒碎钻星芒（renderGroup 合批，骤亮旋转绽放）
      ForEach(STAR_GLINTS, (glint: StarGlintSpec) => {
        if (this.variant === 'home' || !glint.homeOnly) {
          this.GoldStarGlint(
            glint.xPct,
            this.variant === 'home' ? glint.yPct : glint.gameYPct,
            this.variant === 'home' ? glint.span : Math.round(glint.span * 0.62),
            this.isPhaseActive(glint.phaseGroup),
            glint.durationMs
          )
        }
      }, (glint: StarGlintSpec) => `${this.themeMode}_${this.variant}_glint_${glint.id}`)
    }
    .width('100%')
    .height('100%')
    .clip(true)
    .hitTestBehavior(HitTestMode.None)
  }

  /**
   * 预绘焦散波纹网 A：宽柔鎏金水波光带 + 椭圆形水光折射斑（仅绘制一次）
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

    // 绘制 4 条交织的有机鎏金焦散丝带
    for (let k = 0; k < 4; k++) {
      const baseY = h * (0.18 + k * 0.21);
      const amp = h * (0.075 + (k % 2) * 0.032);
      const freq = 2.4 + k * 0.65;
      const phase = k * 1.45;

      const grad = ctx.createLinearGradient(0, baseY - amp, w, baseY + amp);
      if (dark) {
        grad.addColorStop(0.0, 'rgba(232, 186, 74, 0.0)');
        grad.addColorStop(0.28, 'rgba(246, 206, 98, 0.26)');
        grad.addColorStop(0.52, 'rgba(255, 240, 178, 0.42)');
        grad.addColorStop(0.76, 'rgba(232, 186, 74, 0.22)');
        grad.addColorStop(1.0, 'rgba(232, 186, 74, 0.0)');
      } else {
        grad.addColorStop(0.0, 'rgba(222, 164, 42, 0.0)');
        grad.addColorStop(0.26, 'rgba(234, 180, 56, 0.28)');
        grad.addColorStop(0.52, 'rgba(255, 244, 194, 0.52)');
        grad.addColorStop(0.76, 'rgba(222, 164, 42, 0.24)');
        grad.addColorStop(1.0, 'rgba(222, 164, 42, 0.0)');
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
      ctx.lineWidth = k % 2 === 0 ? 11 : 6;
      ctx.lineCap = 'round';
      ctx.stroke();

      // 叠一条锐利金丝芯线增强水面折光锋芒
      ctx.strokeStyle = dark ? 'rgba(255, 244, 198, 0.38)' : 'rgba(255, 248, 214, 0.62)';
      ctx.lineWidth = 1.6;
      ctx.stroke();
    }

    // 点缀 3 处波峰跃金折射光节点
    const nodes: [number, number, number][] = [
      [w * 0.32, h * 0.30, 38],
      [w * 0.62, h * 0.48, 46],
      [w * 0.46, h * 0.72, 34]
    ];
    for (const n of nodes) {
      const rGrad = ctx.createRadialGradient(n[0], n[1], 2, n[0], n[1], n[2]);
      rGrad.addColorStop(0.0, dark ? 'rgba(255, 244, 196, 0.46)' : 'rgba(255, 246, 204, 0.62)');
      rGrad.addColorStop(0.45, dark ? 'rgba(240, 194, 82, 0.18)' : 'rgba(232, 174, 48, 0.24)');
      rGrad.addColorStop(1.0, 'rgba(232, 174, 48, 0.0)');
      ctx.fillStyle = rGrad;
      ctx.beginPath();
      ctx.arc(n[0], n[1], n[2], 0, Math.PI * 2);
      ctx.fill();
    }
  }

  /**
   * 预绘焦散波纹网 B：逆向高频碎金丝线与折射水纹环（与网 A 逆向交错产生水波跃金干涉）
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
        grad.addColorStop(0.0, 'rgba(246, 206, 98, 0.0)');
        grad.addColorStop(0.32, 'rgba(255, 224, 128, 0.34)');
        grad.addColorStop(0.64, 'rgba(136, 192, 250, 0.24)');
        grad.addColorStop(1.0, 'rgba(246, 206, 98, 0.0)');
      } else {
        grad.addColorStop(0.0, 'rgba(226, 166, 38, 0.0)');
        grad.addColorStop(0.34, 'rgba(238, 182, 54, 0.36)');
        grad.addColorStop(0.62, 'rgba(255, 246, 202, 0.56)');
        grad.addColorStop(1.0, 'rgba(226, 166, 38, 0.0)');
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
      ctx.lineWidth = k === 1 ? 8.5 : 4.5;
      ctx.lineCap = 'round';
      ctx.stroke();
    }

    // 两组细锐折射水波光弧
    ctx.strokeStyle = dark ? 'rgba(255, 232, 152, 0.34)' : 'rgba(232, 174, 48, 0.38)';
    ctx.lineWidth = 1.5;
    ctx.beginPath();
    ctx.ellipse(w * 0.44, h * 0.44, w * 0.16, h * 0.11, -0.24, 0, Math.PI * 1.45);
    ctx.stroke();

    ctx.beginPath();
    ctx.ellipse(w * 0.62, h * 0.62, w * 0.13, h * 0.08, 0.28, Math.PI * 0.35, Math.PI * 1.85);
    ctx.stroke();
  }

  /**
   * 碎钻八芒「跃金」星芒（renderGroup 硬件合批，旋转骤亮绽放）
   */
  @Builder
  GoldStarGlint(xPct: string, yPct: string, span: number, active: boolean, durationMs: number) {
    Stack({ alignContent: Alignment.Center }) {
      // 主横向锋芒
      Row()
        .width(span)
        .height(1.8)
        .linearGradient({
          angle: 90,
          colors: [
            ['rgba(255, 255, 255, 0.0)', 0.0],
            [this.glintMidColor(), 0.36],
            ['#FFFDF2', 0.50],
            [this.glintMidColor(), 0.64],
            ['rgba(255, 255, 255, 0.0)', 1.0]
          ]
        })
      // 主纵向锋芒
      Column()
        .width(1.8)
        .height(span)
        .linearGradient({
          angle: 180,
          colors: [
            ['rgba(255, 255, 255, 0.0)', 0.0],
            [this.glintMidColor(), 0.36],
            ['#FFFDF2', 0.50],
            [this.glintMidColor(), 0.64],
            ['rgba(255, 255, 255, 0.0)', 1.0]
          ]
        })
      // 45° 斜向次级碎芒
      Row()
        .width(span * 0.56)
        .height(1.1)
        .rotate({ angle: 45 })
        .linearGradient({
          angle: 90,
          colors: [
            ['rgba(255, 255, 255, 0.0)', 0.0],
            [this.glintMidColor(), 0.50],
            ['rgba(255, 255, 255, 0.0)', 1.0]
          ]
        })
      Row()
        .width(span * 0.56)
        .height(1.1)
        .rotate({ angle: -45 })
        .linearGradient({
          angle: 90,
          colors: [
            ['rgba(255, 255, 255, 0.0)', 0.0],
            [this.glintMidColor(), 0.50],
            ['rgba(255, 255, 255, 0.0)', 1.0]
          ]
        })
      // 核心鎏金径向光晕
      Row()
        .width(span * 0.42)
        .height(span * 0.42)
        .borderRadius(999)
        .radialGradient({
          center: ['50%', '50%'],
          radius: '50%',
          colors: [
            ['#FFFDF4', 0.0],
            [this.glintCoreColor(), 0.40],
            ['rgba(232, 178, 52, 0.0)', 1.0]
          ]
        })
    }
    .width(span)
    .height(span)
    .renderGroup(true)
    .position({ x: xPct, y: yPct })
    .rotate({ angle: active ? 46 : -26 })
    .scale({ x: active ? 1.36 : 0.34, y: active ? 1.36 : 0.34 })
    .opacity(active ? 1.0 : 0.18)
    .animation({
      duration: durationMs,
      curve: Curve.EaseInOut,
      iterations: -1,
      playMode: PlayMode.Alternate
    })
  }
}
