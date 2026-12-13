/**
 * Atelier Chess（格弈）电影级应用启动开屏动画层（LaunchSplashOverlay）
 * 设计理念：
 * - 无缝承接 HarmonyOS 系统冷启动窗口（#29443D 素影玉青 / #10191C 影金墨蓝），消除生硬闪屏跳变；
 * - 全程 100% GPU 合成变换（缩放、位移、透明度、高光扫光与旋转光环），零逐帧 JS 重绘，不阻塞 Stockfish 后台预热；
 * - 视觉层次：透视 8×8 棋盘鎏金细线网格 → 双层水波金环扩散 → 精雕白玉骑士徽章与斜向流金扫光 →
 *   中轴星芒分割线 → 「格 弈 / ATELIER CHESS」杂志级排印揭示 → 丝绒上浮溶散过渡至实时海洋双棋子首页；
 * - 支持任意位置轻触立即丝滑跳过，结束即彻底卸载，零常驻内存与渲染开销。
 */
import { curves } from '@kit.ArkUI';
import { AtelierMetrics, ThemeMode } from '../model/AtelierTheme';

@Component
export struct LaunchSplashOverlay {
  @Prop themeMode: ThemeMode = 'light';
  @Prop bottomSafeVp: number = 18;
  onRevealStart: () => void = () => {};
  onFinished: () => void = () => {};

  // 棋盘建筑细线底纹画布（仅 onReady 绘制一次）
  private gridSettings: RenderingContextSettings = new RenderingContextSettings(true);
  private gridCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.gridSettings);

  // 动画阶段状态（全部由 RenderService GPU 合成驱动）
  @State private curtainOpacity: number = 1.0;
  @State private contentLiftY: number = 0;
  @State private contentExitScale: number = 1.0;

  @State private gridOpacity: number = 0.0;
  @State private gridScale: number = 1.08;

  @State private auraScale: number = 0.72;
  @State private auraOpacity: number = 0.0;

  @State private emblemScale: number = 0.86;
  @State private emblemY: number = 10;
  @State private emblemOpacity: number = 0.0;

  @State private sheenTranslateX: number = -150;
  @State private sheenOpacity: number = 0.0;

  @State private orbitAngle: number = -28;
  @State private orbitOpacity: number = 0.0;

  @State private ring1Scale: number = 0.72;
  @State private ring1Opacity: number = 0.0;
  @State private ring2Scale: number = 0.62;
  @State private ring2Opacity: number = 0.0;

  @State private ruleWidth: number = 0;
  @State private ruleOpacity: number = 0.0;

  @State private titleOpacity: number = 0.0;
  @State private titleY: number = 16;
  @State private titleSpacing: number = 9;

  @State private subtitleOpacity: number = 0.0;
  @State private subtitleY: number = 12;

  @State private footerOpacity: number = 0.0;

  private timers: number[] = [];
  private canSkip: boolean = false;
  private isExiting: boolean = false;

  aboutToAppear(): void {
    this.startChoreography();
  }

  aboutToDisappear(): void {
    this.clearTimers();
  }

  private schedule(fn: () => void, delayMs: number): void {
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

  private isDark(): boolean {
    return this.themeMode === 'dark';
  }

  private startChoreography(): void {
    const uiCtx = this.getUIContext();

    // 1. 首帧即刻唤醒：建筑棋盘细线缓缓收束，白玉骑士徽章以近临界弹簧升起，双金环同步漾开
    this.schedule(() => {
      this.ring1Opacity = 0.62;

      uiCtx.animateTo({ duration: 680, curve: Curve.EaseOut }, () => {
        this.gridOpacity = 1.0;
        this.gridScale = 1.0;
        this.auraOpacity = 1.0;
        this.auraScale = 1.04;
      });

      uiCtx.animateTo({ curve: curves.springMotion(0.42, 0.80) }, () => {
        this.emblemScale = 1.0;
        this.emblemY = 0;
        this.emblemOpacity = 1.0;
      });

      uiCtx.animateTo({ duration: 1500, curve: Curve.EaseOut }, () => {
        this.orbitAngle = 42;
        this.orbitOpacity = 1.0;
      });

      uiCtx.animateTo({ duration: 760, curve: Curve.EaseOut }, () => {
        this.ring1Scale = 1.48;
        this.ring1Opacity = 0.0;
      });
    }, 30);

    // 2. 第二层扩散涟漪 + 徽章斜向流金扫光 + 中轴鎏金细线展开
    this.schedule(() => {
      this.canSkip = true;
      this.ring2Opacity = 0.44;
      this.sheenOpacity = 0.92;

      uiCtx.animateTo({ duration: 860, curve: Curve.EaseOut }, () => {
        this.ring2Scale = 1.72;
        this.ring2Opacity = 0.0;
      });

      uiCtx.animateTo({ duration: 640, curve: Curve.EaseInOut }, () => {
        this.sheenTranslateX = 165;
      });

      uiCtx.animateTo({ duration: 480, curve: Curve.EaseOut }, () => {
        this.ruleWidth = 56;
        this.ruleOpacity = 1.0;
      });
    }, 200);

    // 3. 杂志级中文主标「格 弈」舒展浮现
    this.schedule(() => {
      uiCtx.animateTo({ duration: 540, curve: Curve.EaseOut }, () => {
        this.titleOpacity = 1.0;
        this.titleY = 0;
        this.titleSpacing = 14;
      });
    }, 260);

    // 4. 暖金英文副标「ATELIER CHESS」与底部引擎铭文错峰渐显
    this.schedule(() => {
      uiCtx.animateTo({ duration: 480, curve: Curve.EaseOut }, () => {
        this.subtitleOpacity = 1.0;
        this.subtitleY = 0;
        this.footerOpacity = 1.0;
      });
    }, 380);

    // 5. 扫光收尾淡出
    this.schedule(() => {
      uiCtx.animateTo({ duration: 220, curve: Curve.EaseOut }, () => {
        this.sheenOpacity = 0.0;
      });
    }, 780);

    // 6. 自动丝绒揭幕，过渡至首页实时流动海洋舞台
    this.schedule(() => {
      this.triggerSmoothExit();
    }, 1260);
  }

  public triggerSmoothExit(): void {
    if (this.isExiting) {
      return;
    }
    this.isExiting = true;
    this.clearTimers();
    this.onRevealStart();

    const uiCtx = this.getUIContext();
    uiCtx.animateTo({ duration: 420, curve: Curve.EaseInOut }, () => {
      this.curtainOpacity = 0.0;
      this.contentLiftY = -18;
      this.contentExitScale = 1.06;
      this.gridScale = 1.04;
    });

    this.schedule(() => {
      this.onFinished();
    }, 440);
  }

  /**
   * 一次性绘制超细建筑透视 8×8 棋盘网格与中心同心罗盘刻度
   */
  private drawArchitecturalGrid(): void {
    const w = this.gridCtx.width;
    const h = this.gridCtx.height;
    if (w <= 0 || h <= 0) {
      return;
    }
    const ctx = this.gridCtx;
    ctx.clearRect(0, 0, w, h);

    const cx = w * 0.5;
    const cy = h * 0.44;
    const dark = this.isDark();
    const lineColor = dark ? 'rgba(228, 192, 99, 0.075)' : 'rgba(235, 224, 196, 0.085)';
    const accentLineColor = dark ? 'rgba(228, 192, 99, 0.14)' : 'rgba(240, 214, 148, 0.14)';

    // 1. 中心柔和 8×8 建筑格线（外缘径向自然隐没）
    const gridSpan = Math.min(w, h) * 0.88;
    const cell = gridSpan / 8.0;
    const startX = cx - gridSpan / 2;
    const startY = cy - gridSpan / 2;

    ctx.save();
    ctx.lineWidth = 0.7;
    for (let i = 0; i <= 8; i++) {
      const distFromCenter = Math.abs(i - 4) / 4.0;
      const alphaScale = Math.max(0.18, 1.0 - distFromCenter * 0.72);
      ctx.strokeStyle = i === 4 ? accentLineColor : lineColor;
      ctx.globalAlpha = alphaScale;

      const x = startX + i * cell;
      ctx.beginPath();
      ctx.moveTo(x, startY);
      ctx.lineTo(x, startY + gridSpan);
      ctx.stroke();

      const y = startY + i * cell;
      ctx.beginPath();
      ctx.moveTo(startX, y);
      ctx.lineTo(startX + gridSpan, y);
      ctx.stroke();
    }

    // 2. 棋盘交点微尘星点（建筑标尺质感）
    ctx.globalAlpha = 0.32;
    ctx.fillStyle = dark ? '#E4C063' : '#EFE2BE';
    for (let r = 1; r <= 7; r += 2) {
      for (let c = 1; c <= 7; c += 2) {
        const px = startX + c * cell;
        const py = startY + r * cell;
        const d = Math.hypot(px - cx, py - cy);
        if (d > 68 && d < gridSpan * 0.44) {
          ctx.beginPath();
          ctx.arc(px, py, 1.15, 0, Math.PI * 2);
          ctx.fill();
        }
      }
    }

    // 3. 大径罗盘星轨弧线
    ctx.globalAlpha = 0.22;
    ctx.strokeStyle = dark ? '#E8C56C' : '#F2DEAA';
    ctx.lineWidth = 0.8;
    ctx.beginPath();
    ctx.arc(cx, cy, Math.min(w, h) * 0.34, 0, Math.PI * 2);
    ctx.stroke();
    ctx.restore();
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      // 1. 深玉石 / 午夜墨蓝电影幕布（无缝衔接 start_window_background）
      Column()
        .width('100%')
        .height('100%')
        .linearGradient({
          angle: 162,
          colors: this.isDark()
            ? [
                ['#0B1217', 0.0],
                ['#101B22', 0.48],
                ['#080E12', 1.0]
              ]
            : [
                ['#223C36', 0.0],
                ['#2B4840', 0.46],
                ['#1B312C', 1.0]
              ]
        })

      // 2. 顶部极光暖金呼吸漫射光斑
      Row()
        .width(340)
        .height(340)
        .borderRadius(170)
        .radialGradient({
          center: ['50%', '50%'],
          radius: '50%',
          colors: this.isDark()
            ? [['rgba(228, 192, 99, 0.22)', 0.0], ['rgba(78, 134, 152, 0.08)', 0.52], ['rgba(0, 0, 0, 0.0)', 1.0]]
            : [['rgba(234, 206, 132, 0.24)', 0.0], ['rgba(126, 184, 168, 0.12)', 0.55], ['rgba(0, 0, 0, 0.0)', 1.0]]
        })
        .position({ x: '50%', y: '44%' })
        .markAnchor({ x: '50%', y: '50%' })
        .scale({ x: this.auraScale, y: this.auraScale })
        .opacity(this.auraOpacity)
        .hitTestBehavior(HitTestMode.None)

      // 3. 建筑 8×8 棋盘细线底纹画布
      Canvas(this.gridCtx)
        .width('100%')
        .height('100%')
        .scale({ x: this.gridScale, y: this.gridScale })
        .opacity(this.gridOpacity)
        .onReady(() => {
          this.drawArchitecturalGrid();
        })
        .hitTestBehavior(HitTestMode.None)

      // 4. 视觉中心舞台：双层金环 + 旋转星轨 + 精雕白玉骑士徽章 + 标题排印
      Column() {
        Stack({ alignContent: Alignment.Center }) {
          // 扩散水波金环 1
          Circle()
            .width(124)
            .height(124)
            .fill(Color.Transparent)
            .stroke(this.isDark() ? 'rgba(236, 199, 106, 0.72)' : 'rgba(244, 222, 164, 0.68)')
            .strokeWidth(1.2)
            .scale({ x: this.ring1Scale, y: this.ring1Scale })
            .opacity(this.ring1Opacity)
            .hitTestBehavior(HitTestMode.None)

          // 扩散水波金环 2
          Circle()
            .width(124)
            .height(124)
            .fill(Color.Transparent)
            .stroke(this.isDark() ? 'rgba(236, 199, 106, 0.42)' : 'rgba(244, 222, 164, 0.42)')
            .strokeWidth(0.9)
            .scale({ x: this.ring2Scale, y: this.ring2Scale })
            .opacity(this.ring2Opacity)
            .hitTestBehavior(HitTestMode.None)

          // 旋转细金星轨圆环（带南北双鎏金刻度点）
          Stack({ alignContent: Alignment.Center }) {
            Circle()
              .width(142)
              .height(142)
              .fill(Color.Transparent)
              .stroke(this.isDark() ? 'rgba(228, 192, 99, 0.28)' : 'rgba(240, 220, 168, 0.30)')
              .strokeWidth(0.9)
              .strokeDashArray([5, 6])

            Row()
              .width(5)
              .height(5)
              .borderRadius(3)
              .backgroundColor('#E9C978')
              .shadow({ radius: 8, color: 'rgba(233, 201, 120, 0.85)', offsetX: 0, offsetY: 0 })
              .translate({ x: 0, y: -71 })

            Row()
              .width(3.5)
              .height(3.5)
              .borderRadius(2)
              .backgroundColor('rgba(246, 236, 206, 0.72)')
              .translate({ x: 0, y: 71 })
          }
          .width(148)
          .height(148)
          .rotate({ angle: this.orbitAngle })
          .opacity(this.orbitOpacity)
          .hitTestBehavior(HitTestMode.None)

          // 中心雕塑白玉骑士徽章（含光学流金扫光）
          Stack({ alignContent: Alignment.Center }) {
            Image($r('app.media.startIcon'))
              .width(106)
              .height(106)
              .objectFit(ImageFit.Cover)
              .borderRadius(26)

            // 斜向流金镜面扫光（纯 GPU 位移）
            Row()
              .width(34)
              .height(160)
              .linearGradient({
                angle: 90,
                colors: [
                  ['rgba(255, 246, 214, 0.0)', 0.0],
                  ['rgba(255, 242, 200, 0.44)', 0.5],
                  ['rgba(255, 246, 214, 0.0)', 1.0]
                ]
              })
              .rotate({ angle: 24 })
              .translate({ x: this.sheenTranslateX, y: 0 })
              .opacity(this.sheenOpacity)
              .hitTestBehavior(HitTestMode.None)
          }
          .width(106)
          .height(106)
          .borderRadius(26)
          .clip(true)
          .border({
            width: 1.2,
            color: this.isDark() ? 'rgba(236, 198, 108, 0.56)' : 'rgba(246, 230, 184, 0.52)'
          })
          .shadow({
            radius: 32,
            color: this.isDark() ? 'rgba(0, 0, 0, 0.62)' : 'rgba(10, 22, 18, 0.46)',
            offsetX: 0,
            offsetY: 14
          })
          .scale({ x: this.emblemScale, y: this.emblemScale })
          .translate({ x: 0, y: this.emblemY })
          .opacity(this.emblemOpacity)
        }
        .width(156)
        .height(156)

        // 中轴星芒鎏金细线
        Row({ space: 8 }) {
          Row()
            .width(this.ruleWidth)
            .height(1)
            .linearGradient({
              angle: 90,
              colors: [['rgba(232, 200, 122, 0.0)', 0.0], ['rgba(232, 200, 122, 0.82)', 1.0]]
            })

          Text('✦')
            .fontSize(9)
            .fontColor('#E8C87A')

          Row()
            .width(this.ruleWidth)
            .height(1)
            .linearGradient({
              angle: 90,
              colors: [['rgba(232, 200, 122, 0.82)', 0.0], ['rgba(232, 200, 122, 0.0)', 1.0]]
            })
        }
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .opacity(this.ruleOpacity)
        .margin({ top: 24, bottom: 18 })

        // 主标「格 弈」
        Text('格弈')
          .fontSize(34)
          .fontWeight(FontWeight.Medium)
          .fontColor('#F6F2E8')
          .letterSpacing(this.titleSpacing)
          .padding({ left: this.titleSpacing })
          .textShadow({
            radius: 14,
            color: this.isDark() ? 'rgba(228, 192, 99, 0.28)' : 'rgba(12, 26, 22, 0.36)',
            offsetX: 0,
            offsetY: 2
          })
          .translate({ x: 0, y: this.titleY })
          .opacity(this.titleOpacity)

        // 副标「ATELIER CHESS」
        Text('ATELIER  CHESS')
          .fontSize(11.5)
          .fontWeight(FontWeight.Bold)
          .fontColor('#E5C474')
          .letterSpacing(4.2)
          .padding({ left: 4.2 })
          .translate({ x: 0, y: this.subtitleY })
          .opacity(this.subtitleOpacity)
          .margin({ top: 8 })
      }
      .alignItems(HorizontalAlign.Center)
      .offset({ y: -32 })
      .translate({ x: 0, y: this.contentLiftY })
      .scale({ x: this.contentExitScale, y: this.contentExitScale })
      .hitTestBehavior(HitTestMode.None)

      // 5. 底部极简引擎铭文与轻触跳过提示
      Column({ space: 6 }) {
        Text('STOCKFISH 11 NATIVE  ·  FIDE RULES')
          .fontSize(10)
          .fontWeight(FontWeight.Medium)
          .fontColor('rgba(242, 236, 220, 0.54)')
          .letterSpacing(2.0)

        Row()
          .width(24)
          .height(2)
          .borderRadius(AtelierMetrics.PILL_RADIUS)
          .backgroundColor('rgba(232, 200, 122, 0.42)')
      }
      .alignItems(HorizontalAlign.Center)
      .position({ x: '50%', y: '100%' })
      .markAnchor({ x: '50%', y: '100%' })
      .padding({ bottom: this.bottomSafeVp + 28 })
      .opacity(this.footerOpacity)
      .hitTestBehavior(HitTestMode.None)
    }
    .width('100%')
    .height('100%')
    .opacity(this.curtainOpacity)
    .onClick(() => {
      if (this.canSkip) {
        this.triggerSmoothExit();
      }
    })
  }
}
