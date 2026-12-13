/**
 * Atelier Chess 局域网联机大厅（双主题高透光学液态玻璃全屏浮层）
 * - 零服务器 / 零登录：同一 Wi-Fi 或热点下，一方建房、另一方自动发现或输入 IP 直连开局
 * - 支持自定义昵称、执白/执黑、费舍尔棋钟配置、一键复制本机局域网地址与实时 mDNS 房间列表
 */
import { curves } from '@kit.ArkUI';
import { pasteboard } from '@kit.BasicServicesKit';
import { PieceColor, TIME_CONTROL_PRESETS } from '../engine/ChessTypes';
import {
  AtelierMetrics,
  AtelierThemeColors,
  getAtelierTheme,
  glassBlurRadius,
  glassBrightness,
  glassSaturation,
  ThemeMode
} from '../model/AtelierTheme';
import { feedbackService } from '../service/FeedbackService';
import {
  LAN_DEFAULT_PORT,
  LanDiscoveredRoom,
  parseHostPortInput
} from '../service/LanProtocol';
import { LanHostStatus } from '../service/LanChessService';
import { CinematicGoldButton, GlassOpticalRim, LiquidGlassCard } from './LiquidGlassDock';
import { LiquidSlidingChipBar, LiquidSlidingSegment, SpringPillButton } from './SpringControls';

@Component
export struct LanLobbyOverlay {
  @Prop themeMode: ThemeMode = 'light';
  @Prop topSafeVp: number = 0;
  @Prop bottomSafeVp: number = 0;
  @Prop nickname: string = '格弈棋手';
  @Prop localIp: string = '';
  @Prop isHosting: boolean = false;
  @Prop isConnecting: boolean = false;
  @Prop isScanning: boolean = false;
  @Prop hostStatus: LanHostStatus | undefined = undefined;
  @Prop discoveredRooms: LanDiscoveredRoom[] = [];
  @Prop errorMessage: string = '';
  @Prop initialTimeControlIdx: number = 0;

  onClose: () => void = () => {};
  onNicknameChange: (name: string) => void = () => {};
  onStartHosting: (hostColor: PieceColor, timeControlIdx: number) => void = () => {};
  onStopHosting: () => void = () => {};
  onRefreshScan: () => void = () => {};
  onJoinAddress: (host: string, port: number) => void = () => {};

  @State private activeTabIdx: number = 0; // 0 = 创建房间, 1 = 加入房间
  @State private hostColorIdx: number = 0; // 0 = 执白先手, 1 = 执黑后手
  @State private hostTimeIdx: number = 0;
  @State private nicknameInput: string = '';
  @State private addressInput: string = '';
  @State private localValidationError: string = '';
  @State private copyFeedback: string = '';
  @State private backPressed: boolean = false;
  private copyTimer: number = -1;

  private readonly tabLabels: string[] = ['创建房间', '加入房间'];
  private readonly sideLabels: string[] = ['执白先手', '执黑后手'];
  private readonly timeLabels: string[] = TIME_CONTROL_PRESETS.map((p) => p.label);

  aboutToAppear(): void {
    this.nicknameInput = this.nickname;
    this.hostTimeIdx = Math.max(0, Math.min(TIME_CONTROL_PRESETS.length - 1, this.initialTimeControlIdx));
    if (this.isHosting) {
      this.activeTabIdx = 0;
    }
  }

  aboutToDisappear(): void {
    if (this.copyTimer !== -1) {
      clearTimeout(this.copyTimer);
      this.copyTimer = -1;
    }
  }

  private t(): AtelierThemeColors {
    return getAtelierTheme(this.themeMode);
  }

  private formatHostAddress(): string {
    if (!this.hostStatus) {
      return this.localIp.length > 0 ? `${this.localIp}:${LAN_DEFAULT_PORT}` : `端口 ${LAN_DEFAULT_PORT}`;
    }
    if (this.hostStatus.localIp.length > 0) {
      return `${this.hostStatus.localIp}:${this.hostStatus.port}`;
    }
    return `本机Wi-Fi IP:${this.hostStatus.port}`;
  }

  private copyAddressToClipboard(): void {
    const addr = this.formatHostAddress();
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, addr);
      pasteboard.getSystemPasteboard().setData(data).then(() => {
        this.showCopyFeedback('✓ 已复制房间地址');
      }).catch(() => {
        this.showCopyFeedback('请手动记下上方地址');
      });
    } catch (_err) {
      this.showCopyFeedback('请手动记下上方地址');
    }
  }

  private showCopyFeedback(msg: string): void {
    this.copyFeedback = msg;
    if (this.copyTimer !== -1) {
      clearTimeout(this.copyTimer);
    }
    this.copyTimer = setTimeout(() => {
      this.copyTimer = -1;
      this.copyFeedback = '';
    }, 2400);
  }

  private submitDirectConnect(): void {
    this.localValidationError = '';
    const parsed = parseHostPortInput(this.addressInput, LAN_DEFAULT_PORT);
    if (!parsed) {
      this.localValidationError = '请输入有效的局域网 IP（如 192.168.1.8 或 192.168.1.8:29876）';
      return;
    }
    this.onNicknameChange(this.nicknameInput);
    this.onJoinAddress(parsed.host, parsed.port);
  }

  private getEffectiveError(): string {
    if (this.localValidationError.length > 0) {
      return this.localValidationError;
    }
    return this.errorMessage;
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Scroll() {
        Column({ space: 14 }) {
          // 顶部导航：返回 + 标题 + 本机 IP 胶囊
          Row({ space: 12 }) {
            Stack({ alignContent: Alignment.Center }) {
              Stack({ alignContent: Alignment.Center }) {
                Text('←')
                  .fontSize(18)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.t().inkPrimary)
              }
              .width(40)
              .height(40)
              .borderRadius(AtelierMetrics.PILL_RADIUS)
              .backgroundEffect({
                radius: glassBlurRadius(false, this.t().isDark),
                saturation: glassSaturation(this.t()),
                brightness: glassBrightness(this.t()),
                color: this.backPressed ? this.t().glassClearPressed : this.t().glassClearFill
              })
              .shadow({ radius: 18, color: this.t().glassShadow, offsetX: 0, offsetY: 6 })

              GlassOpticalRim({
                themeMode: this.themeMode,
                cornerRadius: AtelierMetrics.PILL_RADIUS,
                specularWidth: '58%',
                causticWidth: '40%'
              })
                .hitTestBehavior(HitTestMode.None)
            }
            .width(40)
            .height(40)
            .scale({ x: this.backPressed ? 0.90 : 1.0, y: this.backPressed ? 0.90 : 1.0 })
            .animation({
              duration: this.backPressed ? 90 : 360,
              curve: this.backPressed ? Curve.EaseOut : curves.springMotion(0.36, 0.74)
            })
            .onTouch((event: TouchEvent) => {
              if (event.type === TouchType.Down) {
                this.backPressed = true;
                feedbackService.tap();
              } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
                this.backPressed = false;
              }
            })
            .onClick(() => {
              this.onClose();
            })

            Column({ space: 2 }) {
              Text('LAN ARENA  ·  零服务器直连')
                .fontSize(10)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.t().accent)
                .letterSpacing(1.8)
              Text('局域网联机')
                .fontSize(22)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.t().inkPrimary)
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)

            // 本机局域网状态标签
            Text(this.localIp.length > 0 ? this.localIp : '未检测到 Wi-Fi')
              .fontSize(10.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.localIp.length > 0
                ? (this.t().isDark ? this.t().accent : this.t().accentDeep)
                : this.t().inkMuted)
              .padding({ left: 10, right: 10, top: 5, bottom: 5 })
              .borderRadius(AtelierMetrics.PILL_RADIUS)
              .backgroundColor(this.localIp.length > 0 ? this.t().accentSoftFill : this.t().segmentTrackBg)
              .border({
                width: 0.8,
                color: this.localIp.length > 0 ? this.t().accentSoftBorder : this.t().segmentTrackBorder
              })
          }
          .width('100%')
          .padding({ top: this.topSafeVp + 10, bottom: 2 })

          // 1. 棋手昵称卡片
          LiquidGlassCard({
            themeMode: this.themeMode,
            cardRadius: 20,
            padH: 18,
            padV: 14
          }) {
            Column({ space: 8 }) {
              Row() {
                Text('PLAYER  ·  联机昵称')
                  .fontSize(10.5)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.t().accent)
                  .letterSpacing(1.6)
                Blank()
                Text('无需登录注册')
                  .fontSize(10.5)
                  .fontColor(this.t().inkMuted)
              }
              .width('100%')

              TextInput({ text: this.nicknameInput, placeholder: '输入你在对局中展示的昵称' })
                .height(42)
                .width('100%')
                .fontSize(14)
                .fontColor(this.t().inkPrimary)
                .placeholderColor(this.t().inkSubtle)
                .backgroundColor(this.t().segmentTrackBg)
                .borderRadius(12)
                .padding({ left: 14, right: 14 })
                .maxLength(16)
                .enabled(!this.isHosting && !this.isConnecting)
                .onChange((val: string) => {
                  this.nicknameInput = val;
                })
                .onSubmit(() => {
                  this.onNicknameChange(this.nicknameInput);
                })
                .onBlur(() => {
                  this.onNicknameChange(this.nicknameInput);
                })
            }
            .width('100%')
          }

          // 2. 创建房间 / 加入房间 切换滑块
          LiquidSlidingSegment({
            options: this.tabLabels,
            selectedIndex: this.activeTabIdx,
            trackHeight: 42,
            compact: false,
            themeMode: this.themeMode,
            useAccentThumb: true,
            onSelect: (idx: number) => {
              if (this.isHosting && idx === 1) {
                this.onStopHosting();
              }
              this.activeTabIdx = idx;
              this.localValidationError = '';
              if (idx === 1) {
                this.onRefreshScan();
              }
            }
          })

          // 错误提示条（如有）
          if (this.getEffectiveError().length > 0) {
            Row({ space: 8 }) {
              Text('!')
                .fontSize(12)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.t().checkStamp)
              Text(this.getEffectiveError())
                .fontSize(12)
                .fontColor(this.t().checkStamp)
                .layoutWeight(1)
            }
            .width('100%')
            .padding({ left: 14, right: 14, top: 10, bottom: 10 })
            .borderRadius(14)
            .backgroundColor(this.t().isDark ? 'rgba(255, 107, 107, 0.14)' : 'rgba(197, 70, 62, 0.10)')
            .border({
              width: 0.8,
              color: this.t().isDark ? 'rgba(255, 107, 107, 0.35)' : 'rgba(197, 70, 62, 0.28)'
            })
          }

          if (this.activeTabIdx === 0) {
            // ================= Tab 1：创建房间 =================
            if (!this.isHosting) {
              LiquidGlassCard({
                themeMode: this.themeMode,
                cardRadius: 20,
                padH: 18,
                padV: 16
              }) {
                Column({ space: 14 }) {
                  Row() {
                    Text('房主执子')
                      .fontSize(12)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.t().inkMuted)
                    Blank()
                    LiquidSlidingSegment({
                      options: this.sideLabels,
                      selectedIndex: this.hostColorIdx,
                      trackHeight: 32,
                      compact: true,
                      themeMode: this.themeMode,
                      useAccentThumb: false,
                      onSelect: (idx: number) => {
                        this.hostColorIdx = idx;
                      }
                    })
                  }
                  .width('100%')

                  Column({ space: 8 }) {
                    Text('费舍尔棋钟')
                      .fontSize(12)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.t().inkMuted)
                      .width('100%')

                    LiquidSlidingChipBar({
                      labels: this.timeLabels,
                      selectedIndex: this.hostTimeIdx,
                      barHeight: 34,
                      themeMode: this.themeMode,
                      onSelect: (idx: number) => {
                        this.hostTimeIdx = idx;
                      }
                    })
                  }
                  .width('100%')

                  Text('两台手机连入同一 Wi-Fi（或一方开启手机热点）即可自动搜到房间，也可以通过本机局域网地址直连。')
                    .fontSize(11.5)
                    .lineHeight(18)
                    .fontColor(this.t().inkMuted)
                    .width('100%')

                  CinematicGoldButton({
                    icon: '◉',
                    label: '开启局域网房间',
                    subLabel: `${this.hostColorIdx === 0 ? '房主执白' : '房主执黑'} · ${this.timeLabels[this.hostTimeIdx]} · 零延迟直连`,
                    themeMode: this.themeMode,
                    onAction: () => {
                      this.localValidationError = '';
                      this.onNicknameChange(this.nicknameInput);
                      this.onStartHosting(this.hostColorIdx === 0 ? 'w' : 'b', this.hostTimeIdx);
                    }
                  })
                }
                .width('100%')
              }
            } else {
              // 正在等待对手加入卡片
              LiquidGlassCard({
                themeMode: this.themeMode,
                cardRadius: 22,
                padH: 20,
                padV: 20,
                isSheet: true
              }) {
                Column({ space: 14 }) {
                  Row({ space: 8 }) {
                    Row()
                      .width(9)
                      .height(9)
                      .borderRadius(999)
                      .backgroundColor(this.t().accent)
                      .shadow({ radius: 10, color: this.t().accentGlow, offsetX: 0, offsetY: 0 })

                    Text('房间已开启 · 等待对手加入…')
                      .fontSize(14)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(this.t().inkPrimary)

                    Blank()

                    if (this.hostStatus) {
                      Text(`#${this.hostStatus.roomCode}`)
                        .fontSize(11.5)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(this.t().isDark ? this.t().accent : this.t().accentDeep)
                        .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                        .borderRadius(AtelierMetrics.PILL_RADIUS)
                        .backgroundColor(this.t().accentSoftFill)
                    }
                  }
                  .width('100%')

                  // 地址大字展示框
                  Column({ space: 6 }) {
                    Text('直连地址（对手可在「加入房间」输入此地址）')
                      .fontSize(11)
                      .fontColor(this.t().inkMuted)

                    Text(this.formatHostAddress())
                      .fontSize(22)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(this.t().isDark ? this.t().accent : this.t().accentDeep)
                      .letterSpacing(0.6)
                      .copyOption(CopyOptions.LocalDevice)

                    Text(
                      this.hostStatus?.mdnsPublished
                        ? '✓ 已开启同 Wi-Fi 自动发现 · 对手点「加入房间」即可看到你'
                        : '• 当前网络环境请使用上方地址直连加入'
                    )
                      .fontSize(11)
                      .fontColor(this.t().inkMuted)
                      .textAlign(TextAlign.Center)
                  }
                  .width('100%')
                  .padding({ left: 14, right: 14, top: 14, bottom: 14 })
                  .borderRadius(16)
                  .backgroundColor(this.t().segmentTrackBg)
                  .alignItems(HorizontalAlign.Center)

                  if (this.copyFeedback.length > 0) {
                    Text(this.copyFeedback)
                      .fontSize(11.5)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.t().isDark ? this.t().accent : this.t().accentDeep)
                  }

                  Row({ space: 10 }) {
                    Row() {
                      SpringPillButton({
                        label: '⎘ 复制地址',
                        styleVariant: 'subtle',
                        btnHeight: 44,
                        fontSizeVp: 13.5,
                        themeMode: this.themeMode,
                        onAction: () => {
                          this.copyAddressToClipboard();
                        }
                      })
                    }
                    .layoutWeight(1)

                    Row() {
                      SpringPillButton({
                        label: '取消房间',
                        styleVariant: 'glass',
                        btnHeight: 44,
                        fontSizeVp: 13.5,
                        themeMode: this.themeMode,
                        onAction: () => {
                          this.onStopHosting();
                        }
                      })
                    }
                    .layoutWeight(1)
                  }
                  .width('100%')
                }
                .width('100%')
                .alignItems(HorizontalAlign.Center)
              }
            }
          } else {
            // ================= Tab 2：加入房间 =================
            // 2A. mDNS 自动发现列表
            LiquidGlassCard({
              themeMode: this.themeMode,
              cardRadius: 20,
              padH: 18,
              padV: 16
            }) {
              Column({ space: 12 }) {
                Row() {
                  Column({ space: 2 }) {
                    Text('NEARBY  ·  同 Wi-Fi 自动发现')
                      .fontSize(10.5)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(this.t().accent)
                      .letterSpacing(1.5)
                    Text(this.isScanning ? '正在搜索局域网内的棋局…' : '点击房间卡片立即开战')
                      .fontSize(12)
                      .fontColor(this.t().inkMuted)
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)

                  Row() {
                    SpringPillButton({
                      label: '↻ 刷新',
                      styleVariant: 'subtle',
                      btnHeight: 32,
                      fontSizeVp: 12,
                      themeMode: this.themeMode,
                      onAction: () => {
                        this.onRefreshScan();
                      }
                    })
                  }
                  .width(78)
                }
                .width('100%')

                if (this.discoveredRooms.length === 0) {
                  Column({ space: 6 }) {
                    Text('暂未发现同局域网房间')
                      .fontSize(13)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.t().inkMuted)
                    Text('请确认房主已点击「开启局域网房间」，且双方在同一 Wi-Fi 或热点下；也可直接使用下方地址直连。')
                      .fontSize(11)
                      .lineHeight(17)
                      .fontColor(this.t().inkSubtle)
                      .textAlign(TextAlign.Center)
                  }
                  .width('100%')
                  .padding({ left: 12, right: 12, top: 18, bottom: 18 })
                  .borderRadius(14)
                  .backgroundColor(this.t().segmentTrackBg)
                } else {
                  Column({ space: 8 }) {
                    ForEach(this.discoveredRooms, (room: LanDiscoveredRoom) => {
                      Row({ space: 12 }) {
                        Column({ space: 3 }) {
                          Row({ space: 6 }) {
                            Text(room.hostName)
                              .fontSize(14.5)
                              .fontWeight(FontWeight.Bold)
                              .fontColor(this.t().inkPrimary)
                              .maxLines(1)
                              .textOverflow({ overflow: TextOverflow.Ellipsis })
                            Text(`#${room.roomCode}`)
                              .fontSize(10.5)
                              .fontWeight(FontWeight.Bold)
                              .fontColor(this.t().isDark ? this.t().accent : this.t().accentDeep)
                              .padding({ left: 6, right: 6, top: 1, bottom: 1 })
                              .borderRadius(AtelierMetrics.PILL_RADIUS)
                              .backgroundColor(this.t().accentSoftFill)
                          }
                          Text(
                            `你将执${room.hostColor === 'w' ? '黑' : '白'} · ${TIME_CONTROL_PRESETS[room.timeControlIdx]?.label ?? '不限时'} · ${room.host}:${room.port}`
                          )
                            .fontSize(11)
                            .fontColor(this.t().inkMuted)
                            .maxLines(1)
                            .textOverflow({ overflow: TextOverflow.Ellipsis })
                        }
                        .alignItems(HorizontalAlign.Start)
                        .layoutWeight(1)

                        Text(this.isConnecting ? '连接中…' : '加入 →')
                          .fontSize(12.5)
                          .fontWeight(FontWeight.Bold)
                          .fontColor(this.t().isDark ? this.t().accent : this.t().accentDeep)
                      }
                      .width('100%')
                      .padding({ left: 14, right: 14, top: 12, bottom: 12 })
                      .borderRadius(14)
                      .backgroundColor(this.t().segmentTrackBg)
                      .border({ width: 0.8, color: this.t().accentSoftBorder })
                      .onClick(() => {
                        if (this.isConnecting) {
                          return;
                        }
                        feedbackService.tap();
                        this.localValidationError = '';
                        this.onNicknameChange(this.nicknameInput);
                        this.onJoinAddress(room.host, room.port);
                      })
                    }, (room: LanDiscoveredRoom) => `${room.serviceName}_${room.host}_${room.port}`)
                  }
                  .width('100%')
                }
              }
              .width('100%')
            }

            // 2B. 手动输入 IP 直连卡片
            LiquidGlassCard({
              themeMode: this.themeMode,
              cardRadius: 20,
              padH: 18,
              padV: 16
            }) {
              Column({ space: 12 }) {
                Row() {
                  Text('DIRECT  ·  输入地址直连')
                    .fontSize(10.5)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.t().accent)
                    .letterSpacing(1.5)
                  Blank()
                  Text(`默认端口 ${LAN_DEFAULT_PORT}`)
                    .fontSize(10.5)
                    .fontColor(this.t().inkMuted)
                }
                .width('100%')

                TextInput({
                  text: this.addressInput,
                  placeholder: `例如 192.168.1.8 或 192.168.1.8:${LAN_DEFAULT_PORT}`
                })
                  .height(44)
                  .width('100%')
                  .fontSize(14)
                  .fontColor(this.t().inkPrimary)
                  .placeholderColor(this.t().inkSubtle)
                  .backgroundColor(this.t().segmentTrackBg)
                  .borderRadius(12)
                  .padding({ left: 14, right: 14 })
                  .enabled(!this.isConnecting)
                  .onChange((val: string) => {
                    this.addressInput = val;
                    if (this.localValidationError.length > 0) {
                      this.localValidationError = '';
                    }
                  })
                  .onSubmit(() => {
                    this.submitDirectConnect();
                  })

                CinematicGoldButton({
                  icon: this.isConnecting ? '◌' : '▸',
                  label: this.isConnecting ? '正在连接房主…' : '直连房间并开局',
                  subLabel: '支持 IP 或 IP:端口（跨路由器/热点直连可用）',
                  themeMode: this.themeMode,
                  onAction: () => {
                    if (!this.isConnecting) {
                      this.submitDirectConnect();
                    }
                  }
                })
              }
              .width('100%')
            }
          }
        }
        .width('100%')
        .padding({ left: 20, right: 20, bottom: this.bottomSafeVp + 28 })
      }
      .width('100%')
      .height('100%')
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .height('100%')
    .transition(
      TransitionEffect.translate({ x: 48 })
        .combine(TransitionEffect.OPACITY)
        .animation({ duration: 280, curve: curves.springMotion(0.4, 0.86) })
    )
  }
}
