/**
 * Apple 风格纯白手写开屏动画层（LaunchSplashOverlay）
 * 设计理念：
 * - 承接纯白系统冷启动窗口（#FFFFFF），开场留白静谧呼吸 220ms，呈现纯净无杂质的「一片白屏」；
 * - 由 UIContext.createAnimator 绑定 VSync（60~120Hz 自适应刷新率），在纯白画布上流畅手写
 *   「Atelier Chess」英文连笔花体，还原 Apple「hello」启幕动画的圆润笔锋、下行顿笔粗细与收锋余韵；
 * - 书写完成后静静定格 460ms，随即以轻盈的透明溶散与微幅呼吸缩放过渡至应用主舞台；
 * - 支持任意位置轻触跳过，退场完毕立即彻底卸载并释放 Animator 与定时器，零常驻开销。
 */
import { AnimatorOptions, AnimatorResult } from '@kit.ArkUI';
import {
  computeCalligraphicWidth,
  computeStrokeLocalProgress,
  HANDWRITING_BASE_STROKE_UNITS,
  HANDWRITING_CONTENT_CENTER_X,
  HANDWRITING_CONTENT_CENTER_Y,
  HANDWRITING_CONTENT_HEIGHT,
  HANDWRITING_CONTENT_WIDTH,
  SampledHandwritingStroke,
  sampleHandwritingStrokes,
  smoothstep
} from '../model/HandwritingPaths';
import { ThemeMode } from '../model/AtelierTheme';

@Component
export struct LaunchSplashOverlay {
  @Prop themeMode: ThemeMode = 'light';
  @Prop bottomSafeVp: number = 18;
  onPrepareStage: () => void = () => {};
  onRevealStart: () => void = () => {};
  onFinished: () => void = () => {};

  private inkSettings: RenderingContextSettings = new RenderingContextSettings(true);
  private inkCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.inkSettings);
  private canvasReady: boolean = false;
  private lastCanvasW: number = 0;
  private lastCanvasH: number = 0;

  // 预采样后的手写连笔点列（仅构建一次，零逐帧对象分配压力）
  private strokes: SampledHandwritingStroke[] = [];
  private writeProgress: number = 0.0;

  // VSync 驱动动画器及兼容降级定时器
  private writeAnimator: AnimatorResult | undefined = undefined;
  private fallbackTimerId: number = -1;
  private timers: number[] = [];

  // 退场 GPU 合成状态
  @State private curtainOpacity: number = 1.0;
  @State private scriptScale: number = 1.0;

  private canSkip: boolean = false;
  private isExiting: boolean = false;
  private stagePrepared: boolean = false;

  // 节奏编排常数（毫秒）：纯白冷启动衔接 → 舒缓从容手写 4.2s → 写完优雅定格 1.0s → 柔和溶散进入主页
  private static readonly WHITE_BREATH_MS: number = 120;
  private static readonly WRITE_DURATION_MS: number = 4200;
  private static readonly HOLD_AFTER_WRITE_MS: number = 1000;
  private static readonly EXIT_FADE_MS: number = 600;
  private static readonly HORIZONTAL_FILL_RATIO: number = 0.82;
  private static readonly VERTICAL_STRETCH_RATIO: number = 1.24;
  private static readonly MAX_VERTICAL_FILL_RATIO: number = 0.44;
  private static readonly INK_COLOR: string = '#1D1D1F';

  aboutToAppear(): void {
    this.strokes = sampleHandwritingStrokes(22);
    this.startHandwritingSequence();
  }

  aboutToDisappear(): void {
    this.stopWriteDriver();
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

  private stopWriteDriver(): void {
    if (this.writeAnimator) {
      try {
        this.writeAnimator.cancel();
      } catch (_err) {
        // 忽略重复取消异常
      }
      this.writeAnimator = undefined;
    }
    if (this.fallbackTimerId !== -1) {
      clearInterval(this.fallbackTimerId);
      this.fallbackTimerId = -1;
    }
  }

  private startHandwritingSequence(): void {
    // 320ms 后允许轻触任意处立即丝滑跳过
    this.schedule(() => {
      this.canSkip = true;
    }, 320);

    // 静谧纯白屏呼吸 220ms 后正式落笔手写
    this.schedule(() => {
      if (this.isExiting) {
        return;
      }
      this.launchWriteAnimator();
    }, LaunchSplashOverlay.WHITE_BREATH_MS);
  }

  private launchWriteAnimator(): void {
    try {
      const options: AnimatorOptions = {
        duration: LaunchSplashOverlay.WRITE_DURATION_MS,
        easing: 'linear',
        delay: 0,
        fill: 'forwards',
        direction: 'normal',
        iterations: 1,
        begin: 0.0,
        end: 1.0
      };
      const anim = this.getUIContext().createAnimator(options);
      try {
        anim.setExpectedFrameRateRange({
          expected: 120,
          min: 60,
          max: 120
        });
      } catch (_rateErr) {
        // 部分设备或预览器不支持动态帧率范围设置时安全降级
      }
      anim.onFrame = (progress: number) => {
        if (this.isExiting) {
          return;
        }
        this.writeProgress = Math.max(0.0, Math.min(1.0, progress));
        this.drawHandwritingFrame();
      };
      anim.onFinish = () => {
        if (this.isExiting) {
          return;
        }
        this.writeProgress = 1.0;
        this.drawHandwritingFrame();
        // 书写完毕后先在 100% 不透明纯白幕布背后静默挂载主舞台，利用 460ms 定格时间完成首帧预渲染
        this.ensureStagePrepared();
        this.schedule(() => {
          this.triggerSmoothExit();
        }, LaunchSplashOverlay.HOLD_AFTER_WRITE_MS);
      };
      this.writeAnimator = anim;
      anim.play();
    } catch (_err) {
      // 极端环境（如受限预览器）自动回退至高精度时间步进，确保绝不卡死在白屏
      this.launchFallbackTimerDriver();
    }
  }

  private launchFallbackTimerDriver(): void {
    const startMs = Date.now();
    this.fallbackTimerId = setInterval(() => {
      if (this.isExiting) {
        this.stopWriteDriver();
        return;
      }
      const elapsed = Date.now() - startMs;
      const p = Math.max(0.0, Math.min(1.0, elapsed / LaunchSplashOverlay.WRITE_DURATION_MS));
      this.writeProgress = p;
      this.drawHandwritingFrame();
      if (p >= 1.0) {
        this.stopWriteDriver();
        this.ensureStagePrepared();
        this.schedule(() => {
          this.triggerSmoothExit();
        }, LaunchSplashOverlay.HOLD_AFTER_WRITE_MS);
      }
    }, 16);
  }

  private ensureStagePrepared(): void {
    if (!this.stagePrepared) {
      this.stagePrepared = true;
      this.onPrepareStage();
    }
  }

  private startExitFade(): void {
    this.onRevealStart();
    const uiCtx = this.getUIContext();
    uiCtx.animateTo({ duration: LaunchSplashOverlay.EXIT_FADE_MS, curve: Curve.EaseInOut }, () => {
      this.curtainOpacity = 0.0;
      this.scriptScale = 1.035;
    });

    this.schedule(() => {
      this.onFinished();
    }, LaunchSplashOverlay.EXIT_FADE_MS + 20);
  }

  public triggerSmoothExit(): void {
    if (this.isExiting) {
      return;
    }
    this.isExiting = true;
    this.stopWriteDriver();
    this.clearTimers();

    if (!this.stagePrepared) {
      // 用户提前轻触跳过：先在实心白幕下挂载主舞台，等待 48ms 完成首帧布局后再平滑溶散
      this.ensureStagePrepared();
      this.schedule(() => {
        this.startExitFade();
      }, 48);
      return;
    }

    this.startExitFade();
  }

  /**
   * 绘制当前进度的 Apple 风格手写帧：
   * - 按线宽 0.25vp 量化合批连续折线，兼顾 120Hz 极低绘制耗时与顺滑的顿笔笔锋；
   * - 活动笔尖采用亚像素线性弧长插值，杜绝高刷屏上的微小步进抖动。
   */
  private drawHandwritingFrame(): void {
    if (!this.canvasReady) {
      return;
    }
    const ctx = this.inkCtx;
    const w = ctx.width;
    const h = ctx.height;
    if (w <= 0 || h <= 0) {
      return;
    }

    ctx.clearRect(0, 0, w, h);
    if (this.writeProgress <= 0.0005) {
      return;
    }

    // 按紧致墨迹边界放大部分字号，并施加 1.24 倍修长纵向拉伸（同时在横屏/大屏下限制最大高度占比）
    const rawScaleX = (w * LaunchSplashOverlay.HORIZONTAL_FILL_RATIO) / HANDWRITING_CONTENT_WIDTH;
    const rawScaleY = rawScaleX * LaunchSplashOverlay.VERTICAL_STRETCH_RATIO;
    const maxScaleY = (h * LaunchSplashOverlay.MAX_VERTICAL_FILL_RATIO) / HANDWRITING_CONTENT_HEIGHT;
    let scaleX = rawScaleX;
    let scaleY = rawScaleY;
    if (rawScaleY > maxScaleY) {
      scaleY = maxScaleY;
      scaleX = scaleY / LaunchSplashOverlay.VERTICAL_STRETCH_RATIO;
    }

    const screenCenterX = w * 0.5;
    // 光学居中略偏上（0.475），符合 Apple 欢迎页黄金视觉落点
    const screenCenterY = h * 0.475;
    const offsetX = screenCenterX - HANDWRITING_CONTENT_CENTER_X * scaleX;
    const offsetY = screenCenterY - HANDWRITING_CONTENT_CENTER_Y * scaleY;
    const baseLineWidth = HANDWRITING_BASE_STROKE_UNITS * scaleX;

    ctx.save();
    ctx.strokeStyle = LaunchSplashOverlay.INK_COLOR;
    ctx.fillStyle = LaunchSplashOverlay.INK_COLOR;
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';

    for (let sIdx = 0; sIdx < this.strokes.length; sIdx++) {
      const stroke = this.strokes[sIdx];
      const localP = computeStrokeLocalProgress(stroke, this.writeProgress);
      if (localP <= 0.0) {
        continue;
      }

      if (stroke.isDot) {
        const rawSpan = Math.max(1e-6, stroke.windowEnd - stroke.windowStart);
        const rawDot = Math.max(0.0, Math.min(1.0, (this.writeProgress - stroke.windowStart) / rawSpan));
        const dotScale = smoothstep(0.0, 1.0, rawDot);
        const dotRadius = baseLineWidth * 0.575 * dotScale;
        if (dotRadius > 0.2 && stroke.points.length > 0) {
          const p0 = stroke.points[0];
          ctx.beginPath();
          ctx.arc(offsetX + p0.x * scaleX, offsetY + p0.y * scaleY, dotRadius, 0, Math.PI * 2);
          ctx.fill();
        }
        continue;
      }

      this.drawVariableWidthStroke(ctx, stroke, localP, scaleX, scaleY, offsetX, offsetY, baseLineWidth);
    }

    ctx.restore();
  }

  private drawVariableWidthStroke(
    ctx: CanvasRenderingContext2D,
    stroke: SampledHandwritingStroke,
    localProgress: number,
    scaleX: number,
    scaleY: number,
    offsetX: number,
    offsetY: number,
    baseLineWidth: number
  ): void {
    const pts = stroke.points;
    if (pts.length < 2) {
      return;
    }

    const maxArc = stroke.totalLength * localProgress;
    const isWritingActive = localProgress < 0.999;

    let batchActive = false;
    let batchQuantizedWidth = -1;
    let prevX = offsetX + pts[0].x * scaleX;
    let prevY = offsetY + pts[0].y * scaleY;

    for (let i = 1; i < pts.length; i++) {
      const prevPt = pts[i - 1];
      const currPt = pts[i];
      if (prevPt.arcLen > maxArc) {
        break;
      }

      let targetX = offsetX + currPt.x * scaleX;
      let targetY = offsetY + currPt.y * scaleY;
      let reachedTip = false;

      if (currPt.arcLen > maxArc) {
        const segLen = Math.max(1e-6, currPt.arcLen - prevPt.arcLen);
        const frac = Math.max(0.0, Math.min(1.0, (maxArc - prevPt.arcLen) / segLen));
        targetX = offsetX + (prevPt.x + (currPt.x - prevPt.x) * frac) * scaleX;
        targetY = offsetY + (prevPt.y + (currPt.y - prevPt.y) * frac) * scaleY;
        reachedTip = true;
      }

      const rawWidth = computeCalligraphicWidth(currPt, stroke, baseLineWidth, maxArc, isWritingActive);
      // 以 0.25vp 步进量化线宽：相邻段无缝衔接且大幅减少 Skia stroke 提交次数
      const quantizedWidth = Math.max(0.5, Math.round(rawWidth * 4.0) / 4.0);

      if (!batchActive) {
        ctx.beginPath();
        ctx.lineWidth = quantizedWidth;
        ctx.moveTo(prevX, prevY);
        ctx.lineTo(targetX, targetY);
        batchActive = true;
        batchQuantizedWidth = quantizedWidth;
      } else if (quantizedWidth === batchQuantizedWidth) {
        ctx.lineTo(targetX, targetY);
      } else {
        ctx.stroke();
        ctx.beginPath();
        ctx.lineWidth = quantizedWidth;
        ctx.moveTo(prevX, prevY);
        ctx.lineTo(targetX, targetY);
        batchQuantizedWidth = quantizedWidth;
      }

      prevX = targetX;
      prevY = targetY;

      if (reachedTip) {
        break;
      }
    }

    if (batchActive) {
      ctx.stroke();
    }
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      // 1. 纯净 Apple 白屏底布（无缝衔接系统 start_window_background: #FFFFFF）
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#FFFFFF')

      // 2. 全屏手写连笔墨迹画布
      Canvas(this.inkCtx)
        .width('100%')
        .height('100%')
        .scale({ x: this.scriptScale, y: this.scriptScale })
        .onReady(() => {
          this.canvasReady = true;
          this.lastCanvasW = this.inkCtx.width;
          this.lastCanvasH = this.inkCtx.height;
          this.drawHandwritingFrame();
        })
        .onAreaChange((_oldVal: Area, newVal: Area) => {
          const w = Number(newVal.width);
          const h = Number(newVal.height);
          if (this.canvasReady && (Math.abs(w - this.lastCanvasW) >= 1 || Math.abs(h - this.lastCanvasH) >= 1)) {
            this.lastCanvasW = w;
            this.lastCanvasH = h;
            this.drawHandwritingFrame();
          }
        })
        .hitTestBehavior(HitTestMode.None)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#FFFFFF')
    .zIndex(999)
    .opacity(this.curtainOpacity)
    .onClick(() => {
      if (this.canSkip) {
        this.triggerSmoothExit();
      }
    })
  }
}
