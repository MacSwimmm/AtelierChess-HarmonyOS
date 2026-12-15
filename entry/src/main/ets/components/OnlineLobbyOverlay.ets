/**
 * Atelier Chess 公网在线联机大厅（华为账号登录 + 6 位好友房间码 + 实时快速匹配）
 * - 登录体系：接入鸿蒙原生 Account Kit（华为账号登录，免短信验证码），并保留游客试玩兜底
 * - 联机后端：支持免费 Cloudflare Workers (https/wss) 或自建 Node.js 服务地址，支持界面内一键测速切换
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
import { AccountProviderType } from '../service/AccountService';
import { DEFAULT_ONLINE_SERVER_URL } from '../service/AppSettingsService';
import { feedbackService } from '../service/FeedbackService';
import {
  buildFriendInviteText,
  extractOnlineRoomCode,
  normalizeOnlineServerUrl
} from '../service/OnlineProtocol';
import { CinematicGoldButton, GlassOpticalRim, LiquidGlassCard } from './LiquidGlassDock';
import { LiquidSlidingChipBar, LiquidSlidingSegment, SpringPillButton } from './SpringControls';

@Component
export struct OnlineLobbyOverlay {
  @Prop themeMode: ThemeMode = 'light';
  @Prop topSafeVp: number = 0;
  @Prop bottomSafeVp: number = 0;

  @Prop accountSignedIn: boolean = false;
  @Prop accountProvider: AccountProviderType = 'none';
  @Prop accountShortTag: string = '';
  @Prop isSigningIn: boolean = false;
  @Prop @Watch('onNicknamePropChanged') nickname: string = '格弈棋手';
  @Prop initialTimeControlIdx: number = 0;

  @Prop @Watch('onServerUrlPropChanged') serverUrl: string = '';
  @Prop serverStatusText: string = '';
  @Prop serverStatusOk: boolean = false;
  @Prop isCheckingServer: boolean = false;

  @Prop isConnecting: boolean = false;
  @Prop isWaitingFriend: boolean = false;
  @Prop createdRoomCode: string = '';
  @Prop createdRoomColor: PieceColor = 'w';
  @Prop createdRoomTimeIdx: number = 0;
  @Prop isMatching: boolean = false;
  @Prop matchingCount: number = 1;
  @Prop connectingHint: string = '';
  @Prop errorMessage: string = '';

  onClose: () => void = () => {};
  onHuaweiSignIn: () => void = () => {};
  onGuestSignIn: () => void = () => {};
  onSignOut: () => void = () => {};
  onNicknameChange: (name: string) => void = () => {};
  onSaveServerUrl: (url: string) => void = () => {};
  onSaveAndTestServer: (url: string) => void = () => {};
  onClearError: () => void = () => {};
  onCreateFriendRoom: (hostColor: PieceColor, timeControlIdx: number) => void = () => {};
  onJoinFriendRoom: (roomCode: string) => void = () => {};
  onStartQuickMatch: (timeControlIdx: number) => void = () => {};
  onCancelPending: () => void = () => {};

  @State private activeTabIdx: number = 0; // 0 = 好友建房, 1 = 输码加入, 2 = 快速匹配
  @State private hostColorIdx: number = 0;
  @State private selectedTimeIdx: number = 1; // 默认 3+2 快棋
  @State private nicknameInput: string = '';
  @State private roomCodeInput: string = '';
  @State private serverUrlInput: string = '';
  @State private showServerEditor: boolean = false;
  @State private localValidationError: string = '';
  @State private copyFeedback: string = '';
  @State private backPressed: boolean = false;
  private copyTimer: number = -1;

  private readonly tabLabels: string[] = ['好友建房', '输码加入', '快速匹配'];
  private readonly sideLabels: string[] = ['执白先手', '执黑后手'];
  private readonly timeLabels: string[] = TIME_CONTROL_PRESETS.map((p) => p.label);

  aboutToAppear(): void {
    this.nicknameInput = this.nickname;
    this.serverUrlInput = this.serverUrl;
    this.selectedTimeIdx = Math.max(0, Math.min(TIME_CONTROL_PRESETS.length - 1, this.initialTimeControlIdx));
    if (this.serverUrl.trim().length === 0) {
      this.showServerEditor = true;
    }
  }

  private onNicknamePropChanged(): void {
    if (this.nickname && this.nickname !== this.nicknameInput) {
      this.nicknameInput = this.nickname;
    }
  }

  private onServerUrlPropChanged(): void {
    if (this.serverUrl && this.serverUrl !== this.serverUrlInput) {
      this.serverUrlInput = this.serverUrl;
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

  private getEffectiveError(): string {
    return this.localValidationError.length > 0 ? this.localValidationError : this.errorMessage;
  }

  private ensureReadyForOnline(): boolean {
    this.localValidationError = '';
    if (!this.accountSignedIn) {
      this.localValidationError = '请先使用「华为账号登录」或「游客试玩」后再进入公网对弈';
      return false;
    }
    const rawCandidate = this.serverUrlInput.trim().length > 0 ? this.serverUrlInput : this.serverUrl;
    const normalized = normalizeOnlineServerUrl(rawCandidate);
    if (!normalized) {
      this.showServerEditor = true;
      this.localValidationError = '请先在下方填写有效的联机服务器地址并保存';
      return false;
    }
    // 自动将输入框中已填写但尚未点击「保存」的合法地址同步落盘，避免建房/加房/匹配仍读旧地址
    if (normalized.httpBase !== this.serverUrl) {
      this.serverUrlInput = normalized.httpBase;
      this.onSaveServerUrl(normalized.httpBase);
    }
    return true;
  }

  private copyInviteToClipboard(): void {
    if (!this.createdRoomCode) {
      return;
    }
    const text = buildFriendInviteText(this.createdRoomCode, this.nicknameInput || this.nickname, this.createdRoomTimeIdx);
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
      pasteboard.getSystemPasteboard().setData(data).then(() => {
        this.showCopyFeedback('✓ 已复制好友邀请口令，可直接发给微信/QQ 好友');
      }).catch(() => {
        this.showCopyFeedback(`请告知好友房间码：${this.createdRoomCode}`);
      });
    } catch (_err) {
      this.showCopyFeedback(`请告知好友房间码：${this.createdRoomCode}`);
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
    }, 2800);
  }

  private submitJoinByCode(): void {
    if (!this.ensureReadyForOnline()) {
      return;
    }
    const code = extractOnlineRoomCode(this.roomCodeInput);
    if (code.length !== 6) {
      this.localValidationError = '请输入 6 位好友房间码（也可直接粘贴好友发来的整段邀请口令）';
      return;
    }
    this.roomCodeInput = code;
    this.onNicknameChange(this.nicknameInput);
    this.onJoinFriendRoom(code);
  }

  private isBusyWaiting(): boolean {
    return this.isConnecting || this.isWaitingFriend || this.isMatching;
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Scroll() {
        Column({ space: 13 }) {
          // 顶部导航行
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
              Text('ONLINE ARENA  ·  公网联机')
                .fontSize(10)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.t().accent)
                .letterSpacing(1.8)
              Text('在线对弈大厅')
                .fontSize(22)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.t().inkPrimary)
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)

            // 账号状态小胶囊
            Text(
              this.accountSignedIn
                ? (this.accountProvider === 'huawei' ? `华为 #${this.accountShortTag}` : `游客 #${this.accountShortTag}`)
                : '未登录'
            )
              .fontSize(10.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(
                this.accountSignedIn
                  ? (this.t().isDark ? this.t().accent : this.t().accentDeep)
                  : this.t().inkMuted
              )
              .padding({ left: 10, right: 10, top: 5, bottom: 5 })
              .borderRadius(AtelierMetrics.PILL_RADIUS)
              .backgroundColor(this.accountSignedIn ? this.t().accentSoftFill : this.t().segmentTrackBg)
              .border({
                width: 0.8,
                color: this.accountSignedIn ? this.t().accentSoftBorder : this.t().segmentTrackBorder
              })
          }
          .width('100%')
          .padding({ top: this.topSafeVp + 10, bottom: 2 })

          // 1. 华为账号身份卡（免短信验证码）
          LiquidGlassCard({
            themeMode: this.themeMode,
            cardRadius: 20,
            padH: 18,
            padV: 15
          }) {
            if (!this.accountSignedIn) {
              Column({ space: 12 }) {
                Row() {
                  Text('HUAWEI ID  ·  账号登录')
                    .fontSize(10.5)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.t().accent)
                    .letterSpacing(1.5)
                  Blank()
                  Text('免短信验证码 · 免费')
                    .fontSize(10.5)
                    .fontColor(this.t().inkMuted)
                }
                .width('100%')

                Text('使用本机华为账号一键授权建立专属棋手身份，无需填写手机号或接收短信验证码。')
                  .fontSize(12)
                  .lineHeight(18)
                  .fontColor(this.t().inkMuted)
                  .width('100%')

                CinematicGoldButton({
                  icon: this.isSigningIn ? '◌' : '◉',
                  label: this.isSigningIn ? '正在拉起华为账号授权…' : '华为账号一键登录',
                  subLabel: 'HarmonyOS Account Kit · 安全零密码',
                  themeMode: this.themeMode,
                  onAction: () => {
                    if (!this.isSigningIn) {
                      this.localValidationError = '';
                      this.onHuaweiSignIn();
                    }
                  }
                })

                SpringPillButton({
                  label: '先用游客身份快速体验',
                  styleVariant: 'glass',
                  btnHeight: 40,
                  fontSizeVp: 12.5,
                  themeMode: this.themeMode,
                  onAction: () => {
                    this.localValidationError = '';
                    this.onGuestSignIn();
                  }
                })
              }
              .width('100%')
            } else {
              Column({ space: 10 }) {
                Row() {
                  Row({ space: 6 }) {
                    Row()
                      .width(7)
                      .height(7)
                      .borderRadius(999)
                      .backgroundColor(this.t().accent)
                    Text(
                      this.accountProvider === 'huawei'
                        ? `华为账号已登录 · #${this.accountShortTag}`
                        : `游客试玩中 · #${this.accountShortTag}`
                    )
                      .fontSize(11.5)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(this.t().isDark ? this.t().accent : this.t().accentDeep)
                  }

                  Blank()

                  if (this.accountProvider === 'guest' && !this.isBusyWaiting()) {
                    Text(this.isSigningIn ? '授权中…' : '绑华为号')
                      .fontSize(11)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.t().isDark ? this.t().accent : this.t().accentDeep)
                      .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                      .borderRadius(AtelierMetrics.PILL_RADIUS)
                      .backgroundColor(this.t().accentSoftFill)
                      .margin({ right: 6 })
                      .onClick(() => {
                        if (!this.isSigningIn) {
                          feedbackService.tap();
                          this.localValidationError = '';
                          this.onHuaweiSignIn();
                        }
                      })
                  }

                  if (!this.isBusyWaiting()) {
                    Text('退出')
                      .fontSize(11)
                      .fontColor(this.t().inkMuted)
                      .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                      .borderRadius(AtelierMetrics.PILL_RADIUS)
                      .backgroundColor(this.t().segmentTrackBg)
                      .onClick(() => {
                        feedbackService.tap();
                        this.onSignOut();
                      })
                  }
                }
                .width('100%')

                TextInput({ text: this.nicknameInput, placeholder: '设置对局中展示的昵称' })
                  .height(40)
                  .width('100%')
                  .fontSize(14)
                  .fontColor(this.t().inkPrimary)
                  .placeholderColor(this.t().inkSubtle)
                  .backgroundColor(this.t().segmentTrackBg)
                  .borderRadius(12)
                  .padding({ left: 14, right: 14 })
                  .maxLength(16)
                  .enabled(!this.isBusyWaiting())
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
          }

          // 错误提示条
          if (this.getEffectiveError().length > 0) {
            Row({ space: 8 }) {
              Text('!')
                .fontSize(12)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.t().checkStamp)
              Text(this.getEffectiveError())
                .fontSize(12)
                .lineHeight(18)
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

          // 2. 三态功能滑块（好友建房 / 输码加入 / 快速匹配）
          LiquidSlidingSegment({
            options: this.tabLabels,
            selectedIndex: this.activeTabIdx,
            trackHeight: 40,
            compact: false,
            themeMode: this.themeMode,
            useAccentThumb: true,
            onSelect: (idx: number) => {
              if (this.isBusyWaiting()) {
                this.onCancelPending();
              }
              this.activeTabIdx = idx;
              this.localValidationError = '';
              this.onClearError();
            }
          })

          // 3. 主交互卡片
          if (this.activeTabIdx === 0) {
            // ===== Tab 0：好友建房（6 位房间码） =====
            if (!this.isWaitingFriend) {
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
                      selectedIndex: this.selectedTimeIdx,
                      barHeight: 34,
                      themeMode: this.themeMode,
                      onSelect: (idx: number) => {
                        this.selectedTimeIdx = idx;
                      }
                    })
                  }
                  .width('100%')

                  CinematicGoldButton({
                    icon: this.isConnecting ? '◌' : '✦',
                    label: this.isConnecting ? '正在创建好友房间…' : '创建 6 位好友房间',
                    subLabel: `异地跨网约战 · ${this.hostColorIdx === 0 ? '你执白' : '你执黑'} · ${this.timeLabels[this.selectedTimeIdx]}`,
                    themeMode: this.themeMode,
                    onAction: () => {
                      if (!this.isBusyWaiting() && this.ensureReadyForOnline()) {
                        this.onNicknameChange(this.nicknameInput);
                        this.onCreateFriendRoom(this.hostColorIdx === 0 ? 'w' : 'b', this.selectedTimeIdx);
                      }
                    }
                  })

                  if (this.isConnecting) {
                    SpringPillButton({
                      label: '取消连接',
                      styleVariant: 'glass',
                      btnHeight: 40,
                      fontSizeVp: 13,
                      themeMode: this.themeMode,
                      onAction: () => {
                        this.onCancelPending();
                      }
                    })
                  }
                }
                .width('100%')
              }
            } else {
              // 好友房间等待中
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
                    Text('好友房间已创建 · 等待对手加入…')
                      .fontSize(14)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(this.t().inkPrimary)
                  }
                  .width('100%')

                  Column({ space: 6 }) {
                    Text('6 位好友房间码（发给微信/QQ 好友即可跨网加入）')
                      .fontSize(11)
                      .fontColor(this.t().inkMuted)

                    Text(this.createdRoomCode)
                      .fontSize(34)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(this.t().isDark ? this.t().accent : this.t().accentDeep)
                      .letterSpacing(6)
                      .copyOption(CopyOptions.LocalDevice)

                    Text(`${this.createdRoomColor === 'w' ? '你执白先手' : '你执黑后手'} · ${this.timeLabels[this.createdRoomTimeIdx]}`)
                      .fontSize(11.5)
                      .fontColor(this.t().inkMuted)
                  }
                  .width('100%')
                  .padding({ left: 14, right: 14, top: 16, bottom: 16 })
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
                        label: '⎘ 复制邀请口令',
                        styleVariant: 'subtle',
                        btnHeight: 44,
                        fontSizeVp: 13.5,
                        themeMode: this.themeMode,
                        onAction: () => {
                          this.copyInviteToClipboard();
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
                          this.onCancelPending();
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
          } else if (this.activeTabIdx === 1) {
            // ===== Tab 1：输码加入好友房间 =====
            LiquidGlassCard({
              themeMode: this.themeMode,
              cardRadius: 20,
              padH: 18,
              padV: 16
            }) {
              Column({ space: 13 }) {
                Row() {
                  Text('JOIN  ·  输入 6 位房间码')
                    .fontSize(10.5)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.t().accent)
                    .letterSpacing(1.5)
                  Blank()
                  Text('支持直接粘贴邀请口令')
                    .fontSize(10.5)
                    .fontColor(this.t().inkMuted)
                }
                .width('100%')

                TextInput({ text: this.roomCodeInput, placeholder: '输入 6 位房间码（如 K7M9P2）或粘贴口令' })
                  .height(46)
                  .width('100%')
                  .fontSize(16)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.t().inkPrimary)
                  .placeholderColor(this.t().inkSubtle)
                  .backgroundColor(this.t().segmentTrackBg)
                  .borderRadius(12)
                  .padding({ left: 14, right: 14 })
                  .enabled(!this.isBusyWaiting())
                  .onChange((val: string) => {
                    this.roomCodeInput = val;
                    if (this.localValidationError.length > 0) {
                      this.localValidationError = '';
                    }
                    if (this.errorMessage.length > 0) {
                      this.onClearError();
                    }
                  })
                  .onSubmit(() => {
                    this.submitJoinByCode();
                  })

                CinematicGoldButton({
                  icon: this.isConnecting ? '◌' : '▸',
                  label: this.isConnecting ? '正在加入好友房间…' : '加入好友对局',
                  subLabel: '输入房间码自动匹配黑白与棋钟',
                  themeMode: this.themeMode,
                  onAction: () => {
                    if (!this.isBusyWaiting()) {
                      this.submitJoinByCode();
                    }
                  }
                })

                if (this.isConnecting) {
                  SpringPillButton({
                    label: '取消连接',
                    styleVariant: 'glass',
                    btnHeight: 40,
                    fontSizeVp: 13,
                    themeMode: this.themeMode,
                    onAction: () => {
                      this.onCancelPending();
                    }
                  })
                }
              }
              .width('100%')
            }
          } else {
            // ===== Tab 2：实时在线快速匹配 =====
            LiquidGlassCard({
              themeMode: this.themeMode,
              cardRadius: 20,
              padH: 18,
              padV: 16
            }) {
              if (!this.isMatching) {
                Column({ space: 14 }) {
                  Column({ space: 8 }) {
                    Text('选择匹配棋钟档位')
                      .fontSize(12)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.t().inkMuted)
                      .width('100%')
                    LiquidSlidingChipBar({
                      labels: this.timeLabels,
                      selectedIndex: this.selectedTimeIdx,
                      barHeight: 34,
                      themeMode: this.themeMode,
                      onSelect: (idx: number) => {
                        this.selectedTimeIdx = idx;
                      }
                    })
                  }
                  .width('100%')

                  Text('系统将自动为你匹配相同棋钟档位的在线棋友，配对成功后随机分配黑白先手并秒进对弈。')
                    .fontSize(11.5)
                    .lineHeight(18)
                    .fontColor(this.t().inkMuted)
                    .width('100%')

                  CinematicGoldButton({
                    icon: this.isConnecting ? '◌' : '⚡',
                    label: this.isConnecting
                      ? (this.connectingHint.length > 0 ? this.connectingHint : '正在连接匹配队列…')
                      : '开始在线匹配',
                    subLabel: `${this.timeLabels[this.selectedTimeIdx]} · 实时配对全球在线棋友`,
                    themeMode: this.themeMode,
                    onAction: () => {
                      if (!this.isBusyWaiting() && this.ensureReadyForOnline()) {
                        this.onNicknameChange(this.nicknameInput);
                        this.onStartQuickMatch(this.selectedTimeIdx);
                      }
                    }
                  })

                  if (this.isConnecting) {
                    SpringPillButton({
                      label: '取消匹配',
                      styleVariant: 'glass',
                      btnHeight: 40,
                      fontSizeVp: 13,
                      themeMode: this.themeMode,
                      onAction: () => {
                        this.onCancelPending();
                      }
                    })
                  }
                }
                .width('100%')
              } else {
                Column({ space: 14 }) {
                  Row({ space: 8 }) {
                    Row()
                      .width(9)
                      .height(9)
                      .borderRadius(999)
                      .backgroundColor(this.t().accent)
                      .shadow({ radius: 10, color: this.t().accentGlow, offsetX: 0, offsetY: 0 })
                    Text(`正在匹配 ${this.timeLabels[this.selectedTimeIdx]} 对手…`)
                      .fontSize(15)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(this.t().inkPrimary)
                  }

                  Text(`当前档位排队人数：${Math.max(1, this.matchingCount)} 人 · 找到对手将自动开局`)
                    .fontSize(12)
                    .fontColor(this.t().inkMuted)
                    .textAlign(TextAlign.Center)

                  SpringPillButton({
                    label: '取消匹配',
                    styleVariant: 'glass',
                    btnHeight: 44,
                    fontSizeVp: 13.5,
                    themeMode: this.themeMode,
                    onAction: () => {
                      this.onCancelPending();
                    }
                  })
                }
                .width('100%')
                .alignItems(HorizontalAlign.Center)
              }
            }
          }

          // 4. 免费公网服务器设置（支持 Cloudflare Workers / 本地自建服免重编直换）
          LiquidGlassCard({
            themeMode: this.themeMode,
            cardRadius: 18,
            padH: 16,
            padV: 13
          }) {
            Column({ space: 10 }) {
              Row() {
                Column({ space: 2 }) {
                  Text('SERVER  ·  联机服务器')
                    .fontSize(10)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.t().accent)
                    .letterSpacing(1.4)
                  Text(
                    this.serverStatusText.length > 0
                      ? this.serverStatusText
                      : (this.serverUrl.length > 0 ? this.serverUrl : '尚未配置联机服务器地址')
                  )
                    .fontSize(11.5)
                    .fontColor(
                      this.serverStatusText.length > 0
                        ? (this.serverStatusOk
                          ? (this.t().isDark ? this.t().accent : this.t().accentDeep)
                          : this.t().checkStamp)
                        : this.t().inkMuted
                    )
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                Text(this.showServerEditor ? '收起 ▲' : '配置 ▼')
                  .fontSize(11.5)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.t().isDark ? this.t().accent : this.t().accentDeep)
                  .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                  .borderRadius(AtelierMetrics.PILL_RADIUS)
                  .backgroundColor(this.t().accentSoftFill)
                  .onClick(() => {
                    feedbackService.tap();
                    this.showServerEditor = !this.showServerEditor;
                  })
              }
              .width('100%')

              if (this.showServerEditor) {
                TextInput({
                  text: this.serverUrlInput,
                  placeholder: '例如 https://chess.example.com 或 192.168.1.8:8787'
                })
                  .height(42)
                  .width('100%')
                  .fontSize(13)
                  .fontColor(this.t().inkPrimary)
                  .placeholderColor(this.t().inkSubtle)
                  .backgroundColor(this.t().segmentTrackBg)
                  .borderRadius(12)
                  .padding({ left: 12, right: 12 })
                  .onChange((val: string) => {
                    this.serverUrlInput = val;
                    if (this.localValidationError.length > 0) {
                      this.localValidationError = '';
                    }
                    if (this.errorMessage.length > 0) {
                      this.onClearError();
                    }
                  })
                  .onSubmit(() => {
                    this.onSaveAndTestServer(this.serverUrlInput);
                  })

                Row({ space: 8 }) {
                  Row() {
                    SpringPillButton({
                      label: this.isCheckingServer ? '◌ 正在测速…' : '保存并测通服务器',
                      styleVariant: 'subtle',
                      btnHeight: 38,
                      fontSizeVp: 12.5,
                      themeMode: this.themeMode,
                      onAction: () => {
                        if (!this.isCheckingServer) {
                          this.localValidationError = '';
                          this.onSaveAndTestServer(this.serverUrlInput);
                        }
                      }
                    })
                  }
                  .layoutWeight(1)

                  if (DEFAULT_ONLINE_SERVER_URL.length > 0 && this.serverUrlInput.trim() !== DEFAULT_ONLINE_SERVER_URL) {
                    SpringPillButton({
                      label: '恢复默认',
                      styleVariant: 'glass',
                      btnHeight: 38,
                      fontSizeVp: 12,
                      themeMode: this.themeMode,
                      onAction: () => {
                        if (!this.isCheckingServer) {
                          this.localValidationError = '';
                          this.serverUrlInput = DEFAULT_ONLINE_SERVER_URL;
                          this.onSaveAndTestServer(DEFAULT_ONLINE_SERVER_URL);
                        }
                      }
                    })
                  }
                }
                .width('100%')

                Text('默认已接入免费官方联机节点（国内直连），如需切换自建或局域网调试节点可在此修改。')
                  .fontSize(10.5)
                  .lineHeight(16)
                  .fontColor(this.t().inkSubtle)
                  .width('100%')
              }
            }
            .width('100%')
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
