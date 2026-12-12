/**
 * 「浮光跃金」GPU 硬件合成光影氛围层（Luminous Caustics & Floating Gold Motes）
 * 设计理念：
 * - 呼应「浮光跃金，静影沉璧」：无廉价霓虹或杂乱特效，采用自然窗光斜向流金光束、
 *   12 枚景深虚实错落的跃金微尘以及 3 处极细水光星芒，全由 HarmonyOS RenderService GPU 合成器
 *   驱动 60/120Hz 独立异周期呼吸与缓慢漂移，JS 线程 0% 持续开销。
 * - 双主题深度适配：
 *   · 素影浅色：晨曦香槟金流光与暖金浮尘，仿佛清晨树影微动时掠过石灰华石壁的碎金日光；
 *   · 影金暗色：深海月夜暖金焦散与鎏金星屑，静谧奢华、流光溢彩。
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
  baseAlphaLight: number;
  peakAlphaLight: number;
  baseAlphaDark: number;
  peakAlphaDark: number;
  gameOnlyMargin: boolean; // 对弈页仅在上下外围光带展示，避免遮挡棋盘专注度
}

const GOLD_MOTES: GoldMoteSpec[] = [
  { id: 1, xPct: '16%', yPct: '14%', size: 4.5, dx: 14, dy: -26, durationMs: 5600, baseAlphaLight: 0.16, peakAlphaLight: 0.86, baseAlphaDark: 0.14, peakAlphaDark: 0.88, gameOnlyMargin: true },
  { id: 2, xPct: '34%', yPct: '22%', size: 6.0, dx: -12, dy: -32, durationMs: 7200, baseAlphaLight: 0.12, peakAlphaLight: 0.78, baseAlphaDark: 0.12, peakAlphaDark: 0.82, gameOnlyMargin: true },
  { id: 3, xPct: '62%', yPct: '16%', size: 3.5, dx: 18, dy: -22, durationMs: 4900, baseAlphaLight: 0.18, peakAlphaLight: 0.90, baseAlphaDark: 0.16, peakAlphaDark: 0.92, gameOnlyMargin: true },
  { id: 4, xPct: '80%', yPct: '24%', size: 5.0, dx: -16, dy: -28, durationMs: 6500, baseAlphaLight: 0.14, peakAlphaLight: 0.80, baseAlphaDark: 0.12, peakAlphaDark: 0.86, gameOnlyMargin: true },
  { id: 5, xPct: '26%', yPct: '38%', size: 3.8, dx: 20, dy: -30, durationMs: 8100, baseAlphaLight: 0.10, peakAlphaLight: 0.74, baseAlphaDark: 0.10, peakAlphaDark: 0.80, gameOnlyMargin: false },
  { id: 6, xPct: '48%', yPct: '46%', size: 6.5, dx: -14, dy: -34, durationMs: 9200, baseAlphaLight: 0.12, peakAlphaLight: 0.76, baseAlphaDark: 0.14, peakAlphaDark: 0.86, gameOnlyMargin: false },
  { id: 7, xPct: '74%', yPct: '42%', size: 4.2, dx: 12, dy: -26, durationMs: 5900, baseAlphaLight: 0.16, peakAlphaLight: 0.88, baseAlphaDark: 0.16, peakAlphaDark: 0.90, gameOnlyMargin: false },
  { id: 8, xPct: '18%', yPct: '56%', size: 5.2, dx: 16, dy: -24, durationMs: 6800, baseAlphaLight: 0.14, peakAlphaLight: 0.80, baseAlphaDark: 0.12, peakAlphaDark: 0.84, gameOnlyMargin: false },
  { id: 9, xPct: '56%', yPct: '60%', size: 3.2, dx: -18, dy: -28, durationMs: 5200, baseAlphaLight: 0.16, peakAlphaLight: 0.92, baseAlphaDark: 0.18, peakAlphaDark: 0.94, gameOnlyMargin: false },
  { id: 10, xPct: '24%', yPct: '82%', size: 4.8, dx: 16, dy: -22, durationMs: 6100, baseAlphaLight: 0.16, peakAlphaLight: 0.86, baseAlphaDark: 0.15, peakAlphaDark: 0.88, gameOnlyMargin: true },
  { id: 11, xPct: '54%', yPct: '88%', size: 5.8, dx: -14, dy: -26, durationMs: 7600, baseAlphaLight: 0.14, peakAlphaLight: 0.84, baseAlphaDark: 0.14, peakAlphaDark: 0.90, gameOnlyMargin: true },
  { id: 12, xPct: '82%', yPct: '84%', size: 3.6, dx: -16, dy: -24, durationMs: 5400, baseAlphaLight: 0.18, peakAlphaLight: 0.90, baseAlphaDark: 0.16, peakAlphaDark: 0.92, gameOnlyMargin: true }
];

@Component
export struct LuminousCausticsLayer {
  @Prop variant: string = 'home'; // 'home' | 'game'
  @Prop themeMode: ThemeMode = 'light';

  @State private beamPhaseA: boolean = false;
  @State private beamPhaseB: boolean = false;
  @State private motePhase: boolean = false;
  @State private glintPhaseA: boolean = false;
  @State private glintPhaseB: boolean = false;

  aboutToAppear(): void {
    setTimeout(() => {
      this.beamPhaseA = true;
      this.motePhase = true;
      this.glintPhaseA = true;
    }, 90);
    setTimeout(() => {
      this.beamPhaseB = true;
      this.glintPhaseB = true;
    }, 420);
  }

  private isDark(): boolean {
    return this.themeMode === 'dark';
  }

  private moteCoreColor(): string {
    return this.isDark() ? '#F7D982' : '#FFF6DC';
  }

  private moteGlowColor(): string {
    return this.isDark() ? 'rgba(232, 192, 92, 0.88)' : 'rgba(218, 174, 86, 0.82)';
  }

  private glintColor(): string {
    return this.isDark() ? '#FBE39A' : '#FFF8E3';
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      // 1. 主斜向流金光束（顺应首屏晨光 32° 入射角，11.5s 缓慢游移呼吸）
      Row()
        .width('150%')
        .height(this.variant === 'home' ? 210 : 160)
        .position({ x: '-25%', y: this.variant === 'home' ? '26%' : '8%' })
        .rotate({ angle: 32 })
        .linearGradient({
          angle: 180,
          colors: this.isDark()
            ? [
              ['rgba(232, 194, 99, 0.0)', 0.0],
              ['rgba(232, 194, 99, 0.14)', 0.36],
              ['rgba(255, 232, 168, 0.24)', 0.50],
              ['rgba(232, 194, 99, 0.12)', 0.64],
              ['rgba(232, 194, 99, 0.0)', 1.0]
            ]
            : [
              ['rgba(255, 248, 224, 0.0)', 0.0],
              ['rgba(244, 214, 146, 0.18)', 0.34],
              ['rgba(255, 250, 232, 0.36)', 0.50],
              ['rgba(244, 214, 146, 0.16)', 0.66],
              ['rgba(255, 248, 224, 0.0)', 1.0]
            ]
        })
        .translate({
          x: this.beamPhaseA ? 36 : -36,
          y: this.beamPhaseA ? -18 : 22
        })
        .opacity(this.beamPhaseA ? 0.92 : 0.48)
        .animation({
          duration: 11500,
          curve: Curve.EaseInOut,
          iterations: -1,
          playMode: PlayMode.Alternate
        })

      // 2. 次级底景浮光跃金焦散带（15.2s 反向游移，为底部液态玻璃增加灵动跃金折射）
      Row()
        .width('150%')
        .height(150)
        .position({ x: '-25%', y: this.variant === 'home' ? '68%' : '76%' })
        .rotate({ angle: -18 })
        .linearGradient({
          angle: 180,
          colors: this.isDark()
            ? [
              ['rgba(228, 192, 99, 0.0)', 0.0],
              ['rgba(228, 192, 99, 0.16)', 0.46],
              ['rgba(255, 234, 174, 0.22)', 0.54],
              ['rgba(228, 192, 99, 0.0)', 1.0]
            ]
            : [
              ['rgba(255, 248, 224, 0.0)', 0.0],
              ['rgba(234, 198, 124, 0.20)', 0.44],
              ['rgba(255, 250, 232, 0.34)', 0.54],
              ['rgba(255, 248, 224, 0.0)', 1.0]
            ]
        })
        .translate({
          x: this.beamPhaseB ? -42 : 42,
          y: this.beamPhaseB ? 14 : -16
        })
        .opacity(this.beamPhaseB ? 0.88 : 0.42)
        .animation({
          duration: 15200,
          curve: Curve.EaseInOut,
          iterations: -1,
          playMode: PlayMode.Alternate
        })

      // 3. 浮光跃金微尘粒子群（各粒子独立周期缓慢上浮 + 闪烁呼吸）
      ForEach(GOLD_MOTES, (mote: GoldMoteSpec) => {
        if (this.variant === 'home' || mote.gameOnlyMargin) {
          Row()
            .width(mote.size)
            .height(mote.size)
            .borderRadius(999)
            .backgroundColor(this.moteCoreColor())
            .shadow({
              radius: mote.size * 2.4,
              color: this.moteGlowColor(),
              offsetX: 0,
              offsetY: 0
            })
            .position({ x: mote.xPct, y: mote.yPct })
            .translate({
              x: this.motePhase ? mote.dx : -mote.dx * 0.4,
              y: this.motePhase ? mote.dy : 6
            })
            .scale({
              x: this.motePhase ? 1.22 : 0.72,
              y: this.motePhase ? 1.22 : 0.72
            })
            .opacity(
              this.motePhase
                ? (this.isDark() ? mote.peakAlphaDark : mote.peakAlphaLight)
                : (this.isDark() ? mote.baseAlphaDark : mote.baseAlphaLight)
            )
            .animation({
              duration: mote.durationMs,
              curve: Curve.EaseInOut,
              iterations: -1,
              playMode: PlayMode.Alternate
            })
        }
      }, (mote: GoldMoteSpec) => `${this.themeMode}_${this.variant}_mote_${mote.id}`)

      // 4. 三处极细「跃金」星芒闪烁（纯几何十字细光，模拟水光/石面反光一瞬）
      this.GoldStarGlint('68%', this.variant === 'home' ? '45%' : '11%', 16, this.glintPhaseA, 5800)
      this.GoldStarGlint('26%', this.variant === 'home' ? '30%' : '86%', 13, this.glintPhaseB, 7300)
      this.GoldStarGlint('78%', this.variant === 'home' ? '74%' : '83%', 14, this.glintPhaseA, 6600)
    }
    .width('100%')
    .height('100%')
    .clip(true)
    .hitTestBehavior(HitTestMode.None)
  }

  @Builder
  GoldStarGlint(xPct: string, yPct: string, span: number, active: boolean, durationMs: number) {
    Stack({ alignContent: Alignment.Center }) {
      // 横向细光丝
      Row()
        .width(span)
        .height(1.2)
        .linearGradient({
          angle: 90,
          colors: [
            ['rgba(255, 255, 255, 0.0)', 0.0],
            [this.glintColor(), 0.5],
            ['rgba(255, 255, 255, 0.0)', 1.0]
          ]
        })
      // 纵向细光丝
      Column()
        .width(1.2)
        .height(span)
        .linearGradient({
          angle: 180,
          colors: [
            ['rgba(255, 255, 255, 0.0)', 0.0],
            [this.glintColor(), 0.5],
            ['rgba(255, 255, 255, 0.0)', 1.0]
          ]
        })
      // 核心高亮光珠
      Row()
        .width(3.2)
        .height(3.2)
        .borderRadius(999)
        .backgroundColor(this.glintColor())
        .shadow({ radius: 8, color: this.moteGlowColor(), offsetX: 0, offsetY: 0 })
    }
    .width(span)
    .height(span)
    .position({ x: xPct, y: yPct })
    .rotate({ angle: active ? 24 : -12 })
    .scale({ x: active ? 1.15 : 0.42, y: active ? 1.15 : 0.42 })
    .opacity(active ? (this.isDark() ? 0.88 : 0.82) : 0.08)
    .animation({
      duration: durationMs,
      curve: Curve.EaseInOut,
      iterations: -1,
      playMode: PlayMode.Alternate
    })
  }
}
