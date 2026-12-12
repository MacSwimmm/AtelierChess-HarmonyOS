/**
 * 「浮光微澜 · 高定星尘」GPU 硬件合成光影氛围层（Quiet Luxury Micro-Pearl & Champagne Mist）
 * 设计理念（静奢高级感，彻底杜绝廉价高饱和亮黄点与突兀贴纸感）：
 * 1. 极简高定斜向天光薄纱：一道极清透的象牙珠光/月白漫射光幕缓缓掠过画面，营造电影级空气透视；
 * 2. 双层异相无色晶透水光焦散网：超低不透明度银白细丝一次预绘，GPU 120Hz 逆向错相滑动，
 *    在海域深处隐约勾勒出清澈流动的水波折光；
 * 3. 26 枚三层景深微距珠光星尘（Micro-Pearl Stardust）：
 *    · 彻底放弃刺眼的土豪金黄，采用低饱和高级「象牙白 / 淡香槟铂金 / 银月冰白」调色；
 *    · 严格控制粒子精细度（2.0~4.8vp 精致微点 + 少量 7vp 极淡远景雾斑），分 4 组错相异步轻盈上浮呼吸，
 *      如同阳光穿透晨雾海面或月光洒在深海里的细腻微尘，高级克制、灵动通透、120Hz 丝滑零卡顿。
 */
import { ThemeMode } from '../model/AtelierTheme';

interface MicroDustSpec {
  id: number;
  xPct: string;
  yPct: string;
  size: number;
  dx: number;
  dy: number;
  durationMs: number;
  phaseGroup: number; // 0 | 1 | 2 | 3 四组错相异步
  tone: number; // 0 = 纯净珠白, 1 = 淡香槟铂金, 2 = 银月冷白
  peakAlphaDark: number;
  peakAlphaLight: number;
  minAlpha: number;
  gameOnlyMargin: boolean;
}

// 26 枚精细微距景深星尘：远景极淡微光 + 中景柔和珠点 + 近景针尖星芒
const MICRO_DUST: MicroDustSpec[] = [
  // 近景精细针尖星尘（2.8 ~ 3.8vp，锐利通透，绝不浑浊）
  { id: 1, xPct: '12%', yPct: '19%', size: 3.0, dx: 16, dy: -46, durationMs: 4800, phaseGroup: 0, tone: 0, peakAlphaDark: 0.96, peakAlphaLight: 0.98, minAlpha: 0.20, gameOnlyMargin: true },
  { id: 2, xPct: '34%', yPct: '26%', size: 3.6, dx: -14, dy: -54, durationMs: 5600, phaseGroup: 1, tone: 1, peakAlphaDark: 0.92, peakAlphaLight: 0.94, minAlpha: 0.18, gameOnlyMargin: true },
  { id: 3, xPct: '62%', yPct: '17%', size: 2.8, dx: 18, dy: -42, durationMs: 4300, phaseGroup: 2, tone: 2, peakAlphaDark: 0.90, peakAlphaLight: 0.94, minAlpha: 0.16, gameOnlyMargin: true },
  { id: 4, xPct: '82%', yPct: '24%', size: 3.2, dx: -16, dy: -48, durationMs: 5100, phaseGroup: 3, tone: 0, peakAlphaDark: 0.98, peakAlphaLight: 0.98, minAlpha: 0.22, gameOnlyMargin: true },
  { id: 5, xPct: '18%', yPct: '38%', size: 3.0, dx: 20, dy: -58, durationMs: 6100, phaseGroup: 2, tone: 1, peakAlphaDark: 0.92, peakAlphaLight: 0.94, minAlpha: 0.18, gameOnlyMargin: false },
  { id: 6, xPct: '46%', yPct: '34%', size: 3.8, dx: -15, dy: -62, durationMs: 5400, phaseGroup: 0, tone: 0, peakAlphaDark: 0.98, peakAlphaLight: 1.0, minAlpha: 0.22, gameOnlyMargin: false },
  { id: 7, xPct: '74%', yPct: '36%', size: 2.8, dx: -18, dy: -50, durationMs: 4600, phaseGroup: 1, tone: 2, peakAlphaDark: 0.90, peakAlphaLight: 0.92, minAlpha: 0.16, gameOnlyMargin: false },
  { id: 8, xPct: '89%', yPct: '44%', size: 3.4, dx: -14, dy: -56, durationMs: 5900, phaseGroup: 3, tone: 1, peakAlphaDark: 0.92, peakAlphaLight: 0.94, minAlpha: 0.18, gameOnlyMargin: false },
  { id: 9, xPct: '9%', yPct: '52%', size: 3.2, dx: 22, dy: -52, durationMs: 5200, phaseGroup: 1, tone: 0, peakAlphaDark: 0.94, peakAlphaLight: 0.96, minAlpha: 0.20, gameOnlyMargin: false },
  { id: 10, xPct: '30%', yPct: '49%', size: 2.8, dx: 14, dy: -48, durationMs: 4500, phaseGroup: 3, tone: 2, peakAlphaDark: 0.88, peakAlphaLight: 0.92, minAlpha: 0.16, gameOnlyMargin: false },
  { id: 11, xPct: '56%', yPct: '53%', size: 3.6, dx: -16, dy: -64, durationMs: 6300, phaseGroup: 2, tone: 0, peakAlphaDark: 0.96, peakAlphaLight: 0.98, minAlpha: 0.22, gameOnlyMargin: false },
  { id: 12, xPct: '78%', yPct: '56%', size: 3.0, dx: -20, dy: -54, durationMs: 4900, phaseGroup: 0, tone: 1, peakAlphaDark: 0.92, peakAlphaLight: 0.94, minAlpha: 0.18, gameOnlyMargin: false },
  { id: 13, xPct: '24%', yPct: '84%', size: 3.2, dx: 16, dy: -46, durationMs: 5300, phaseGroup: 0, tone: 0, peakAlphaDark: 0.92, peakAlphaLight: 0.96, minAlpha: 0.18, gameOnlyMargin: true },
  { id: 14, xPct: '72%', yPct: '87%', size: 3.0, dx: -16, dy: -44, durationMs: 4700, phaseGroup: 2, tone: 1, peakAlphaDark: 0.92, peakAlphaLight: 0.94, minAlpha: 0.18, gameOnlyMargin: true },

  // 中景柔和珠光微粒（4.8 ~ 6.2vp，径向柔光过渡，自带轻柔光学辉晕）
  { id: 15, xPct: '22%', yPct: '29%', size: 5.4, dx: 22, dy: -66, durationMs: 6800, phaseGroup: 1, tone: 1, peakAlphaDark: 0.80, peakAlphaLight: 0.88, minAlpha: 0.14, gameOnlyMargin: true },
  { id: 16, xPct: '68%', yPct: '28%', size: 6.0, dx: -24, dy: -70, durationMs: 7400, phaseGroup: 3, tone: 0, peakAlphaDark: 0.84, peakAlphaLight: 0.92, minAlpha: 0.14, gameOnlyMargin: true },
  { id: 17, xPct: '14%', yPct: '45%', size: 5.0, dx: 26, dy: -62, durationMs: 6500, phaseGroup: 0, tone: 2, peakAlphaDark: 0.76, peakAlphaLight: 0.86, minAlpha: 0.12, gameOnlyMargin: false },
  { id: 18, xPct: '42%', yPct: '44%', size: 6.2, dx: -18, dy: -74, durationMs: 7900, phaseGroup: 2, tone: 1, peakAlphaDark: 0.82, peakAlphaLight: 0.90, minAlpha: 0.14, gameOnlyMargin: false },
  { id: 19, xPct: '64%', yPct: '46%', size: 4.8, dx: 20, dy: -60, durationMs: 6200, phaseGroup: 1, tone: 0, peakAlphaDark: 0.80, peakAlphaLight: 0.88, minAlpha: 0.12, gameOnlyMargin: false },
  { id: 20, xPct: '84%', yPct: '59%', size: 5.6, dx: -22, dy: -68, durationMs: 7100, phaseGroup: 3, tone: 2, peakAlphaDark: 0.76, peakAlphaLight: 0.86, minAlpha: 0.12, gameOnlyMargin: false },
  { id: 21, xPct: '36%', yPct: '64%', size: 5.4, dx: 24, dy: -72, durationMs: 7600, phaseGroup: 0, tone: 1, peakAlphaDark: 0.80, peakAlphaLight: 0.88, minAlpha: 0.14, gameOnlyMargin: false },
  { id: 22, xPct: '52%', yPct: '85%', size: 5.2, dx: -20, dy: -56, durationMs: 6600, phaseGroup: 3, tone: 0, peakAlphaDark: 0.82, peakAlphaLight: 0.90, minAlpha: 0.14, gameOnlyMargin: true },

  // 远景虚化呼吸微斑（7.0 ~ 8.8vp，极低透明度的空气景深，似有若无）
  { id: 23, xPct: '28%', yPct: '36%', size: 7.6, dx: 24, dy: -56, durationMs: 8400, phaseGroup: 2, tone: 0, peakAlphaDark: 0.34, peakAlphaLight: 0.48, minAlpha: 0.05, gameOnlyMargin: false },
  { id: 24, xPct: '70%', yPct: '41%', size: 8.6, dx: -26, dy: -64, durationMs: 9200, phaseGroup: 0, tone: 1, peakAlphaDark: 0.36, peakAlphaLight: 0.46, minAlpha: 0.05, gameOnlyMargin: false },
  { id: 25, xPct: '20%', yPct: '60%', size: 7.2, dx: 22, dy: -58, durationMs: 8100, phaseGroup: 3, tone: 2, peakAlphaDark: 0.30, peakAlphaLight: 0.44, minAlpha: 0.04, gameOnlyMargin: false },
  { id: 26, xPct: '60%', yPct: '62%', size: 8.2, dx: -24, dy: -62, durationMs: 8800, phaseGroup: 1, tone: 0, peakAlphaDark: 0.34, peakAlphaLight: 0.48, minAlpha: 0.05, gameOnlyMargin: false }
];

@Component
export struct LuminousCausticsLayer {
  @Prop @Watch('onConfigChanged') variant: string = 'home'; // 'home' | 'game'
  @Prop @Watch('onConfigChanged') themeMode: ThemeMode = 'light';

  // 双层预绘清透无色水光焦散画布（一次绘制，GPU 120Hz 逆向错相干涉）
  private causticASettings: RenderingContextSettings = new RenderingContextSettings(true);
  private causticACtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.causticASettings);
  private causticAReady: boolean = false;

  private causticBSettings: RenderingContextSettings = new RenderingContextSettings(true);
  private causticBCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.causticBSettings);
  private causticBReady: boolean = false;

  // 四组错相 GPU 驱动状态
  @State private sweepActive: boolean = false;
  @State private causticPhaseA: boolean = false;
  @State private causticPhaseB: boolean = false;
  @State private phase0: boolean = false;
  @State private phase1: boolean = false;
  @State private phase2: boolean = false;
  @State private phase3: boolean = false;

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
    this.causticPhaseA = false;
    this.causticPhaseB = false;
    this.phase0 = false;
    this.phase1 = false;
    this.phase2 = false;
    this.phase3 = false;

    this.scheduleTimer(() => {
      this.sweepActive = true;
      this.causticPhaseA = true;
      this.phase0 = true;
    }, 60);

    this.scheduleTimer(() => {
      this.causticPhaseB = true;
      this.phase1 = true;
    }, 420);

    this.scheduleTimer(() => {
      this.phase2 = true;
    }, 860);

    this.scheduleTimer(() => {
      this.phase3 = true;
    }, 1320);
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
    if (group === 2) {
      return this.phase2;
    }
    return this.phase3;
  }

  /**
   * 高定微距星尘低饱和配色（摒弃刺眼亮黄，改用珠白 / 淡香槟铂金 / 银月冷白）
   */
  private dustGradientColors(tone: number): [ResourceColor, number][] {
    if (this.isDark()) {
      if (tone === 1) {
        // 淡香槟铂金（克制高级，不发黄）
        return [
          ['rgba(252, 246, 232, 1.0)', 0.0],
          ['rgba(232, 218, 184, 0.72)', 0.42],
          ['rgba(216, 200, 166, 0.0)', 1.0]
        ];
      }
      if (tone === 2) {
        // 银月冰白
        return [
          ['rgba(246, 250, 255, 1.0)', 0.0],
          ['rgba(196, 218, 246, 0.68)', 0.42],
          ['rgba(164, 198, 240, 0.0)', 1.0]
        ];
      }
      // 纯净象牙珠白
      return [
        ['rgba(255, 255, 255, 1.0)', 0.0],
        ['rgba(244, 242, 236, 0.72)', 0.42],
        ['rgba(244, 242, 236, 0.0)', 1.0]
      ];
    }

    // 浅色「素影」晨海：纯净日光珠白 + 极淡香槟丝绒光晕 + 浅海玉雾点缀，清雅通透
    if (tone === 1) {
      return [
        ['rgba(255, 254, 250, 1.0)', 0.0],
        ['rgba(232, 218, 186, 0.78)', 0.44],
        ['rgba(220, 206, 174, 0.0)', 1.0]
      ];
    }
    if (tone === 2) {
      return [
        ['rgba(255, 255, 255, 1.0)', 0.0],
        ['rgba(196, 222, 214, 0.76)', 0.44],
        ['rgba(182, 210, 202, 0.0)', 1.0]
      ];
    }
    return [
      ['rgba(255, 255, 255, 1.0)', 0.0],
      ['rgba(255, 255, 255, 0.80)', 0.46],
      ['rgba(255, 255, 255, 0.0)', 1.0]
    ];
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      // 1. 极简斜向柔光薄纱（单向缓缓掠过全屏，赋予空气透视与流动天光）
      Row()
        .width('78%')
        .height('165%')
        .position({ x: '11%', y: '-32%' })
        .rotate({ angle: 28 })
        .linearGradient({
          angle: 90,
          colors: this.isDark()
            ? [
              ['rgba(242, 240, 232, 0.0)', 0.0],
              ['rgba(232, 224, 204, 0.05)', 0.30],
              ['rgba(250, 248, 240, 0.11)', 0.50],
              ['rgba(232, 224, 204, 0.05)', 0.70],
              ['rgba(242, 240, 232, 0.0)', 1.0]
            ]
            : [
              ['rgba(255, 255, 255, 0.0)', 0.0],
              ['rgba(255, 254, 250, 0.12)', 0.30],
              ['rgba(255, 255, 255, 0.28)', 0.50],
              ['rgba(255, 254, 250, 0.10)', 0.70],
              ['rgba(255, 255, 255, 0.0)', 1.0]
            ]
        })
        .translate({
          x: this.sweepActive ? 360 : -360,
          y: this.sweepActive ? 48 : -48
        })
        .opacity(this.variant === 'home' ? 0.85 : 0.30)
        .animation({
          duration: this.variant === 'home' ? 6800 : 8800,
          curve: Curve.EaseInOut,
          iterations: -1,
          playMode: PlayMode.Normal
        })

      // 2. 首页专属：双层异相无色晶透水光焦散网（极低饱和银白细丝，隐约折射海水深度）
      if (this.variant === 'home') {
        Canvas(this.causticACtx)
          .width('156%')
          .height('68%')
          .position({ x: '-28%', y: '14%' })
          .translate({
            x: this.causticPhaseA ? 68 : -68,
            y: this.causticPhaseA ? -22 : 22
          })
          .rotate({ angle: this.causticPhaseA ? 4.8 : -4.8 })
          .scale({
            x: this.causticPhaseA ? 1.08 : 0.96,
            y: this.causticPhaseA ? 1.06 : 0.96
          })
          .opacity(this.causticPhaseA ? 0.82 : 0.38)
          .animation({
            duration: 5800,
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
            x: this.causticPhaseB ? -62 : 62,
            y: this.causticPhaseB ? 20 : -20
          })
          .rotate({ angle: this.causticPhaseB ? -5.4 : 4.2 })
          .scale({
            x: this.causticPhaseB ? 0.96 : 1.07,
            y: this.causticPhaseB ? 1.07 : 0.96
          })
          .opacity(this.causticPhaseB ? 0.78 : 0.34)
          .animation({
            duration: 4500,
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

      // 3. 26 枚三层景深微距珠光星尘（四组错相异步轻盈上浮呼吸，高级克制、灵动通透）
      ForEach(MICRO_DUST, (dust: MicroDustSpec) => {
        if (this.variant === 'home' || dust.gameOnlyMargin) {
          Row()
            .width(dust.size)
            .height(dust.size)
            .borderRadius(999)
            .radialGradient({
              center: ['50%', '50%'],
              radius: '50%',
              colors: this.dustGradientColors(dust.tone)
            })
            .position({ x: dust.xPct, y: dust.yPct })
            .translate({
              x: this.isPhaseActive(dust.phaseGroup) ? dust.dx : -dust.dx * 0.45,
              y: this.isPhaseActive(dust.phaseGroup) ? dust.dy : 12
            })
            .scale({
              x: this.isPhaseActive(dust.phaseGroup) ? 1.24 : 0.62,
              y: this.isPhaseActive(dust.phaseGroup) ? 1.24 : 0.62
            })
            .opacity(
              this.isPhaseActive(dust.phaseGroup)
                ? (this.isDark() ? dust.peakAlphaDark : dust.peakAlphaLight)
                : dust.minAlpha
            )
            .animation({
              duration: dust.durationMs,
              curve: Curve.EaseInOut,
              iterations: -1,
              playMode: PlayMode.Alternate
            })
        }
      }, (dust: MicroDustSpec) => `${this.themeMode}_${this.variant}_dust_${dust.id}`)
    }
    .width('100%')
    .height('100%')
    .clip(true)
    .hitTestBehavior(HitTestMode.None)
  }

  /**
   * 预绘焦散波纹网 A：无色极细银白水波折光丝（仅绘制一次）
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
        grad.addColorStop(0.30, 'rgba(226, 236, 248, 0.08)');
        grad.addColorStop(0.52, 'rgba(255, 254, 248, 0.14)');
        grad.addColorStop(0.76, 'rgba(216, 230, 246, 0.07)');
        grad.addColorStop(1.0, 'rgba(220, 232, 248, 0.0)');
      } else {
        grad.addColorStop(0.0, 'rgba(255, 255, 255, 0.0)');
        grad.addColorStop(0.28, 'rgba(255, 255, 255, 0.15)');
        grad.addColorStop(0.52, 'rgba(255, 255, 255, 0.32)');
        grad.addColorStop(0.76, 'rgba(255, 255, 255, 0.13)');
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
      ctx.lineWidth = k % 2 === 0 ? 4.2 : 2.2;
      ctx.lineCap = 'round';
      ctx.stroke();

      ctx.strokeStyle = dark ? 'rgba(255, 255, 255, 0.11)' : 'rgba(255, 255, 255, 0.36)';
      ctx.lineWidth = 0.9;
      ctx.stroke();
    }
  }

  /**
   * 预绘焦散波纹网 B：逆向极细银白水波折射丝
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
        grad.addColorStop(0.34, 'rgba(232, 240, 252, 0.10)');
        grad.addColorStop(0.64, 'rgba(148, 196, 248, 0.10)');
        grad.addColorStop(1.0, 'rgba(220, 234, 250, 0.0)');
      } else {
        grad.addColorStop(0.0, 'rgba(255, 255, 255, 0.0)');
        grad.addColorStop(0.34, 'rgba(255, 255, 255, 0.17)');
        grad.addColorStop(0.62, 'rgba(246, 252, 250, 0.30)');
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
      ctx.lineWidth = k === 1 ? 3.4 : 1.8;
      ctx.lineCap = 'round';
      ctx.stroke();
    }
  }
}
