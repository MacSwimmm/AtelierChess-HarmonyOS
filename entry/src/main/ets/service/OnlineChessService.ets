/**
 * Atelier Chess 公网在线联机 WebSocket 客户端服务（HarmonyOS NEXT @kit.NetworkKit）
 * - 支持：服务器健康测速 (/health)、6 位好友房建房/加房、实时路人快速匹配与完整对局同步
 * - 内置：10 秒建连握手超时、12 秒匹配入房超时、5 秒心跳测延迟（ms）、20 秒心跳断线检测、
 *   发送失败断线保护与代次令牌防旧会话回调串扰
 */
import { BusinessError } from '@kit.BasicServicesKit';
import { http, webSocket } from '@kit.NetworkKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { PieceColor, TIME_CONTROL_PRESETS } from '../engine/ChessTypes';
import { decodeLanUtf8, sanitizeLanNickname } from './LanProtocol';
import {
  buildMatchWsUrl,
  buildRoomWsUrl,
  normalizeOnlineServerUrl,
  OnlineMessage,
  parseOnlineMessage
} from './OnlineProtocol';

const LOG_DOMAIN = 0x3210;
const LOG_TAG = 'AtelierOnline';
const HEARTBEAT_INTERVAL_MS: number = 5000;
const HEARTBEAT_TIMEOUT_MS: number = 20000;
const CONNECT_TIMEOUT_MS: number = 15000;
const MATCH_JOIN_TIMEOUT_MS: number = 15000;
const RECONNECT_DELAYS_MS: number[] = [800, 2000, 3500, 5000];

export type OnlinePhase = 'idle' | 'connecting' | 'waiting_friend' | 'matching' | 'playing' | 'reconnecting';
export type OnlineRole = 'none' | 'host' | 'guest';

export interface OnlineHealthCheckResult {
  ok: boolean;
  rttMs: number;
  runtime: string;
  message: string;
}

export interface OnlineMatchStartInfo {
  role: OnlineRole;
  roomId: string;
  matchKind: 'friend' | 'match';
  localColor: PieceColor;
  localName: string;
  opponentName: string;
  timeControlIdx: number;
  whiteTimeMs: number;
  blackTimeMs: number;
}

export interface OnlineServiceCallbacks {
  onRoomCreated?: (roomCode: string, hostColor: PieceColor, timeControlIdx: number) => void;
  onMatchWaiting?: (waitingCount: number, timeControlIdx: number) => void;
  onMatchFound?: (roomId: string, opponentName: string) => void;
  onMatchStarted?: (info: OnlineMatchStartInfo) => void;
  onMoveReceived?: (uci: string, ply: number, whiteTimeMs: number, blackTimeMs: number) => void;
  onDrawOfferReceived?: (senderColor: PieceColor) => void;
  onDrawReplyReceived?: (accepted: boolean) => void;
  onResignReceived?: (senderColor: PieceColor) => void;
  onTimeoutReceived?: (loserColor: PieceColor) => void;
  onRematchOfferReceived?: (swapColors: boolean) => void;
  onRematchReplyReceived?: (
    accepted: boolean,
    hostColor: PieceColor,
    timeControlIdx: number,
    whiteTimeMs: number,
    blackTimeMs: number
  ) => void;
  onLatencyUpdated?: (rttMs: number) => void;
  onReconnecting?: (attempt: number, maxAttempts: number) => void;
  onResynced?: (uciHistory: string[], whiteTimeMs: number, blackTimeMs: number, hostColor: PieceColor) => void;
  onPeerOffline?: (reason: string, graceSec: number) => void;
  onPeerReconnected?: () => void;
  onDisconnected?: (reason: string) => void;
  onError?: (message: string) => void;
}

interface HealthResponsePayload {
  ok?: boolean;
  service?: string;
  runtime?: string;
}

function formatNetworkError(code: number | undefined, prefix: string): string {
  switch (code) {
    case 200:
      return `${prefix}：连接被拒绝或服务器不可达，请检查服务器地址与端口`;
    case 201:
      return `${prefix}：缺少网络访问权限`;
    case 401:
      return `${prefix}：请求参数异常`;
    case 2300006:
      return `${prefix}：无法解析服务器域名，请检查地址或网络`;
    case 2300007:
      return `${prefix}：服务器拒绝连接，请确认服务已启动且端口放行`;
    case 2300028:
      return `${prefix}：连接超时，请检查网络或更换服务器地址`;
    case 2300060:
      return `${prefix}：TLS/SSL 证书校验失败`;
    case 2302001:
      return `${prefix}：WebSocket 地址格式错误或协议受限`;
    case 2302002:
      return `${prefix}：TLS 证书配置异常`;
    case 2302998:
    case 1007900201:
      return `${prefix}：当前域名或明文连接被系统策略拦截`;
    default:
      if (code !== undefined && code >= 0) {
        return `${prefix}（错误码 ${code}）`;
      }
      return prefix;
  }
}

function formatCloseReason(code: number | undefined, rawReason: string | undefined, roomId: string): string {
  const reason = (rawReason ?? '').trim();
  if (code === 4004 || reason === 'room_not_found') {
    return roomId ? `房间 #${roomId} 不存在或已关闭` : '房间不存在或已关闭';
  }
  if (code === 4009 || reason === 'room_full' || reason === 'room_started') {
    return roomId ? `房间 #${roomId} 已满或已开始对局` : '房间已满或已开始对局';
  }
  if (code === 4000 || reason === 'invalid_code') {
    return '无效的 6 位房间码';
  }
  if (code === 4010 || reason === 'room_conflict') {
    return '房间号冲突，请重试创建';
  }
  if (code === 4011 || reason === 'duplicate_seat') {
    return '重复进入同一对局席位，请重试';
  }
  if (reason.length > 0 && reason !== 'CLOSE_NORMAL' && reason !== 'client_disconnect' && reason !== 'matched') {
    return `联机已断开 (${reason})`;
  }
  return '与联机服务器的连接已断开';
}

class OnlineChessService {
  private ws: webSocket.WebSocket | undefined = undefined;
  private wsOpened: boolean = false;
  private phase: OnlinePhase = 'idle';
  private role: OnlineRole = 'none';
  private sessionGen: number = 0;

  private callbacks: OnlineServiceCallbacks = {};
  private serverWsBase: string = '';
  private localUserId: string = '';
  private localNickname: string = '格弈棋手';
  private opponentNickname: string = '在线棋友';
  private hostColor: PieceColor = 'w';
  private localColor: PieceColor = 'w';
  private timeControlIdx: number = 0;
  private roomId: string = '';
  private matchKind: 'friend' | 'match' = 'friend';

  private heartbeatTimer: number = -1;
  private connectTimeoutTimer: number = -1;
  private matchJoinTimeoutTimer: number = -1;
  private reconnectTimer: number = -1;
  private reconnectAttempt: number = 0;
  private lastRecvMs: number = 0;

  setCallbacks(callbacks: OnlineServiceCallbacks): void {
    this.callbacks = callbacks;
  }

  getPhase(): OnlinePhase {
    return this.phase;
  }

  getRole(): OnlineRole {
    return this.role;
  }

  /**
   * 探测公网/本地联机服务器的 /health 状态与延迟
   * 公网 HTTPS 默认优先 IPv4（规避国内校园网/家用路由器 IPv6 路由黑洞导致的 5s 假超时），失败后自动回退双栈默认策略
   */
  async checkServerHealth(rawServerUrl: string): Promise<OnlineHealthCheckResult> {
    const endpoints = normalizeOnlineServerUrl(rawServerUrl);
    if (!endpoints) {
      return {
        ok: false,
        rttMs: 0,
        runtime: '',
        message: '服务器地址格式无效，请输入 https://域名 或 IP:端口'
      };
    }

    const isPublicHttps = endpoints.httpBase.startsWith('https://');
    if (isPublicHttps) {
      const v4Res = await this.probeHealthOnce(endpoints.httpBase, http.AddressFamily.ONLY_V4, 8000);
      if (v4Res.ok) {
        return v4Res;
      }
      // 兼容纯 IPv6 网络环境：IPv4 探测未通时自动回退系统双栈默认解析
      const fallbackRes = await this.probeHealthOnce(endpoints.httpBase, http.AddressFamily.DEFAULT, 8000);
      return fallbackRes.ok ? fallbackRes : v4Res;
    }
    return this.probeHealthOnce(endpoints.httpBase, http.AddressFamily.DEFAULT, 8000);
  }

  private async probeHealthOnce(
    httpBase: string,
    family: http.AddressFamily,
    timeoutMs: number
  ): Promise<OnlineHealthCheckResult> {
    const startMs = Date.now();
    const req = http.createHttp();
    try {
      const res = await req.request(`${httpBase}/health`, {
        method: http.RequestMethod.GET,
        connectTimeout: timeoutMs,
        readTimeout: timeoutMs,
        addressFamily: family,
        expectDataType: http.HttpDataType.STRING
      });
      const rtt = Math.max(1, Date.now() - startMs);
      if (res.responseCode === 200 && typeof res.result === 'string') {
        const payload = JSON.parse(res.result) as HealthResponsePayload;
        if (payload && payload.ok === true) {
          return {
            ok: true,
            rttMs: rtt,
            runtime: payload.runtime ?? 'online',
            message: `服务在线 · ${rtt}ms`
          };
        }
      }
      return {
        ok: false,
        rttMs: rtt,
        runtime: '',
        message: `服务器返回异常状态 (${res.responseCode})`
      };
    } catch (err) {
      const biz = err as BusinessError;
      const code = typeof biz?.code === 'number' ? biz.code : undefined;
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'health probe failed family=%{public}s code=%{public}d',
        String(family), code ?? -1);
      return {
        ok: false,
        rttMs: 0,
        runtime: '',
        message: formatNetworkError(code, '无法连接服务器')
      };
    } finally {
      try {
        req.destroy();
      } catch (_e) {}
    }
  }

  /**
   * 创建 6 位好友房间
   */
  async createFriendRoom(
    rawServerUrl: string,
    userId: string,
    nickname: string,
    hostColor: PieceColor,
    timeControlIdx: number
  ): Promise<boolean> {
    const endpoints = normalizeOnlineServerUrl(rawServerUrl);
    if (!endpoints) {
      this.emitError('请先在下方设置有效的联机服务器地址');
      return false;
    }
    await this.disconnectAll(false);
    const gen = ++this.sessionGen;

    this.serverWsBase = endpoints.wsBase;
    this.localUserId = userId;
    this.localNickname = sanitizeLanNickname(nickname);
    this.hostColor = hostColor;
    this.localColor = hostColor;
    this.timeControlIdx = Math.max(0, Math.min(TIME_CONTROL_PRESETS.length - 1, Math.floor(timeControlIdx)));
    this.roomId = '';
    this.role = 'host';
    this.matchKind = 'friend';
    this.phase = 'connecting';

    const url = buildRoomWsUrl(
      endpoints.wsBase,
      'create',
      this.localUserId,
      this.localNickname,
      '',
      this.hostColor,
      this.timeControlIdx,
      'host'
    );
    return this.openWebSocket(url, gen, false, false);
  }

  /**
   * 通过 6 位房间码加入好友房间
   */
  async joinFriendRoom(
    rawServerUrl: string,
    userId: string,
    nickname: string,
    roomCode: string
  ): Promise<boolean> {
    const endpoints = normalizeOnlineServerUrl(rawServerUrl);
    if (!endpoints) {
      this.emitError('请先在下方设置有效的联机服务器地址');
      return false;
    }
    await this.disconnectAll(false);
    const gen = ++this.sessionGen;

    this.serverWsBase = endpoints.wsBase;
    this.localUserId = userId;
    this.localNickname = sanitizeLanNickname(nickname);
    this.roomId = roomCode;
    this.role = 'guest';
    this.matchKind = 'friend';
    this.phase = 'connecting';

    const url = buildRoomWsUrl(
      endpoints.wsBase,
      'join',
      this.localUserId,
      this.localNickname,
      roomCode,
      'w',
      0,
      'guest'
    );
    return this.openWebSocket(url, gen, false, false);
  }

  /**
   * 进入实时在线快速匹配队列
   */
  async startQuickMatch(
    rawServerUrl: string,
    userId: string,
    nickname: string,
    timeControlIdx: number
  ): Promise<boolean> {
    const endpoints = normalizeOnlineServerUrl(rawServerUrl);
    if (!endpoints) {
      this.emitError('请先在下方设置有效的联机服务器地址');
      return false;
    }
    await this.disconnectAll(false);
    const gen = ++this.sessionGen;

    this.serverWsBase = endpoints.wsBase;
    this.localUserId = userId;
    this.localNickname = sanitizeLanNickname(nickname);
    this.timeControlIdx = Math.max(0, Math.min(TIME_CONTROL_PRESETS.length - 1, Math.floor(timeControlIdx)));
    this.roomId = '';
    this.role = 'none';
    this.matchKind = 'match';
    this.phase = 'connecting';

    const url = buildMatchWsUrl(endpoints.wsBase, this.localUserId, this.localNickname, this.timeControlIdx);
    return this.openWebSocket(url, gen, true, false);
  }

  private async openWebSocket(
    wsUrl: string,
    gen: number,
    isMatchQueue: boolean,
    isMatchedRoomJoin: boolean
  ): Promise<boolean> {
    const sock = webSocket.createWebSocket();
    this.ws = sock;
    this.wsOpened = false;
    this.lastRecvMs = Date.now();
    this.startConnectTimeout(gen);

    sock.on('open', (err: BusinessError, _value: Object) => {
      if (gen !== this.sessionGen) {
        return;
      }
      this.stopConnectTimeout();
      if (err) {
        hilog.warn(LOG_DOMAIN, LOG_TAG, 'ws open err: %{public}s', JSON.stringify(err));
        const code = typeof err?.code === 'number' ? err.code : undefined;
        const errText = formatNetworkError(code, '连接联机服务器失败');
        if (this.phase === 'reconnecting') {
          this.scheduleReconnect(errText);
        } else {
          this.failBeforePlaying(errText);
        }
        return;
      }
      this.wsOpened = true;
      this.lastRecvMs = Date.now();
      this.startHeartbeat(gen);
      if (isMatchedRoomJoin) {
        this.startMatchJoinTimeout(gen);
      }
      // 握手成功后立刻发首帧 ping，尽快刷新延迟并验证双向链路
      this.sendMessage({ t: 'ping', ts: Date.now() }, gen);
      hilog.info(LOG_DOMAIN, LOG_TAG, 'ws opened (matchQueue=%{public}s, matchJoin=%{public}s)',
        isMatchQueue ? 'yes' : 'no', isMatchedRoomJoin ? 'yes' : 'no');
    });

    sock.on('message', (err: BusinessError, value: string | ArrayBuffer) => {
      if (gen !== this.sessionGen || err) {
        return;
      }
      this.lastRecvMs = Date.now();
      const text = typeof value === 'string' ? value : decodeLanUtf8(new Uint8Array(value));
      const msg = parseOnlineMessage(text);
      if (!msg) {
        return;
      }
      this.dispatchMessage(msg, gen);
    });

    sock.on('close', (_err: BusinessError, closeInfo: webSocket.CloseResult) => {
      if (gen !== this.sessionGen) {
        return;
      }
      const closeCode = closeInfo ? closeInfo.code : undefined;
      const closeReason = closeInfo ? closeInfo.reason : undefined;
      const reason = formatCloseReason(closeCode, closeReason, this.roomId);
      const isFatalClose = closeCode === 4004 || closeCode === 4009 || closeCode === 4011 ||
        closeCode === 1008 || closeCode === 1009;
      if ((this.phase === 'playing' || this.phase === 'reconnecting') && !isFatalClose) {
        this.scheduleReconnect(reason);
      } else if (this.phase === 'playing' || this.phase === 'reconnecting') {
        this.handleUnexpectedDisconnect(reason);
      } else {
        this.failBeforePlaying(reason);
      }
    });

    sock.on('error', (err: BusinessError) => {
      if (gen !== this.sessionGen) {
        return;
      }
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'ws error: %{public}s', JSON.stringify(err));
      const code = typeof err?.code === 'number' ? err.code : undefined;
      if (this.phase === 'playing' || this.phase === 'reconnecting') {
        this.scheduleReconnect(formatNetworkError(code, '网络波动导致联机中断'));
      } else {
        this.failBeforePlaying(formatNetworkError(code, '无法连接联机服务器'));
      }
    });

    try {
      await sock.connect(wsUrl);
      return true;
    } catch (err) {
      if (gen === this.sessionGen) {
        const biz = err as BusinessError;
        const code = typeof biz?.code === 'number' ? biz.code : undefined;
        const errText = formatNetworkError(code, '连接联机服务器失败');
        if (this.phase === 'reconnecting') {
          this.scheduleReconnect(errText);
        } else {
          this.failBeforePlaying(errText);
        }
      }
      return false;
    }
  }

  private dispatchMessage(msg: OnlineMessage, gen: number): void {
    if (msg.t === 'ping') {
      this.sendMessage({ t: 'pong', ts: msg.ts ?? Date.now() }, gen);
      return;
    }
    if (msg.t === 'pong') {
      if (typeof msg.ts === 'number') {
        const rtt = Math.max(1, Date.now() - msg.ts);
        if (this.callbacks.onLatencyUpdated) {
          this.callbacks.onLatencyUpdated(rtt);
        }
      }
      return;
    }

    if (msg.t === 'error') {
      const reason = msg.reason && msg.reason.length > 0 ? msg.reason : '联机请求失败';
      if (this.phase === 'playing' || this.phase === 'reconnecting') {
        this.handleUnexpectedDisconnect(reason);
      } else {
        this.failBeforePlaying(reason);
      }
      return;
    }

    if (msg.t === 'peer_offline') {
      const reason = msg.reason && msg.reason.length > 0 ? msg.reason : '对手网络波动，正在等待重连…';
      const graceSec = typeof msg.graceSec === 'number' && msg.graceSec > 0 ? Math.floor(msg.graceSec) : 25;
      if (this.callbacks.onPeerOffline) {
        this.callbacks.onPeerOffline(reason, graceSec);
      }
      return;
    }

    if (msg.t === 'peer_reconnected') {
      if (this.callbacks.onPeerReconnected) {
        this.callbacks.onPeerReconnected();
      }
      return;
    }

    if (msg.t === 'resync') {
      this.stopReconnectTimer();
      this.stopConnectTimeout();
      this.reconnectAttempt = 0;
      this.phase = 'playing';
      const hc: PieceColor = msg.hostColor === 'b' ? 'b' : 'w';
      this.hostColor = hc;
      this.localColor = this.role === 'host' ? hc : (hc === 'w' ? 'b' : 'w');
      const history: string[] = Array.isArray(msg.uciHistory)
        ? msg.uciHistory.filter((item: string) => typeof item === 'string' && item.length >= 4)
        : [];
      const initMs = TIME_CONTROL_PRESETS[this.timeControlIdx].initialSeconds * 1000;
      const whiteMs = typeof msg.whiteTimeMs === 'number' ? msg.whiteTimeMs : initMs;
      const blackMs = typeof msg.blackTimeMs === 'number' ? msg.blackTimeMs : initMs;
      if (this.callbacks.onResynced) {
        this.callbacks.onResynced(history, whiteMs, blackMs, hc);
      }
      return;
    }

    if (msg.t === 'room_created') {
      this.roomId = msg.roomId ?? this.roomId;
      this.hostColor = msg.hostColor === 'b' ? 'b' : 'w';
      this.timeControlIdx = msg.timeControlIdx ?? this.timeControlIdx;
      if (this.matchKind === 'friend') {
        this.phase = 'waiting_friend';
        if (this.callbacks.onRoomCreated) {
          this.callbacks.onRoomCreated(this.roomId, this.hostColor, this.timeControlIdx);
        }
      }
      return;
    }

    if (msg.t === 'match_waiting') {
      this.phase = 'matching';
      if (this.callbacks.onMatchWaiting) {
        this.callbacks.onMatchWaiting(msg.waitingCount ?? 1, msg.timeControlIdx ?? this.timeControlIdx);
      }
      return;
    }

    if (msg.t === 'matched' && msg.roomId) {
      // 匹配成功：平滑切换连接至专属房间 ChessRoom
      const seat: 'host' | 'guest' = msg.seat === 'guest' ? 'guest' : 'host';
      const nextHostColor: PieceColor = msg.hostColor === 'b' ? 'b' : 'w';
      const nextTimeIdx = msg.timeControlIdx ?? this.timeControlIdx;
      const roomCode = msg.roomId;
      const matchedOpponent = sanitizeLanNickname(msg.opponentName ?? '', '在线棋友');

      const nextGen = ++this.sessionGen;
      this.cleanupSocketOnly();
      this.role = seat;
      this.roomId = roomCode;
      this.hostColor = nextHostColor;
      this.localColor = seat === 'host' ? nextHostColor : (nextHostColor === 'w' ? 'b' : 'w');
      this.timeControlIdx = nextTimeIdx;
      this.opponentNickname = matchedOpponent;
      this.matchKind = 'match';
      this.phase = 'connecting';

      if (this.callbacks.onMatchFound) {
        this.callbacks.onMatchFound(roomCode, matchedOpponent);
      }

      const roomUrl = buildRoomWsUrl(
        this.serverWsBase,
        'match_join',
        this.localUserId,
        this.localNickname,
        roomCode,
        nextHostColor,
        nextTimeIdx,
        seat
      );
      this.openWebSocket(roomUrl, nextGen, false, true).catch(() => {});
      return;
    }

    if (msg.t === 'start') {
      if (this.phase === 'playing') {
        return;
      }
      this.stopConnectTimeout();
      this.stopMatchJoinTimeout();
      this.stopReconnectTimer();
      this.reconnectAttempt = 0;
      this.phase = 'playing';
      const hc: PieceColor = msg.hostColor === 'b' ? 'b' : 'w';
      this.hostColor = hc;
      this.roomId = msg.roomId ?? this.roomId;
      this.timeControlIdx = msg.timeControlIdx ?? this.timeControlIdx;
      this.matchKind = msg.mode === 'match' ? 'match' : 'friend';
      this.localColor = this.role === 'host' ? hc : (hc === 'w' ? 'b' : 'w');
      const opponent = this.role === 'host'
        ? sanitizeLanNickname(msg.guestName ?? '', '在线棋友')
        : sanitizeLanNickname(msg.hostName ?? '', '房主棋友');
      this.opponentNickname = opponent;

      const initMs = TIME_CONTROL_PRESETS[this.timeControlIdx].initialSeconds * 1000;
      const whiteMs = msg.whiteTimeMs ?? initMs;
      const blackMs = msg.blackTimeMs ?? initMs;

      if (this.callbacks.onMatchStarted) {
        this.callbacks.onMatchStarted({
          role: this.role,
          roomId: this.roomId,
          matchKind: this.matchKind,
          localColor: this.localColor,
          localName: this.localNickname,
          opponentName: this.opponentNickname,
          timeControlIdx: this.timeControlIdx,
          whiteTimeMs: whiteMs,
          blackTimeMs: blackMs
        });
      }
      return;
    }

    if (msg.t === 'move' && msg.uci) {
      if (this.callbacks.onMoveReceived) {
        this.callbacks.onMoveReceived(
          msg.uci,
          msg.ply ?? -1,
          msg.whiteTimeMs ?? 0,
          msg.blackTimeMs ?? 0
        );
      }
      return;
    }

    if (msg.t === 'draw_offer') {
      const sender: PieceColor = msg.senderColor ?? (this.localColor === 'w' ? 'b' : 'w');
      if (this.callbacks.onDrawOfferReceived) {
        this.callbacks.onDrawOfferReceived(sender);
      }
      return;
    }

    if (msg.t === 'draw_reply') {
      if (this.callbacks.onDrawReplyReceived) {
        this.callbacks.onDrawReplyReceived(msg.accepted === true);
      }
      return;
    }

    if (msg.t === 'resign') {
      const sender: PieceColor = msg.senderColor ?? (this.localColor === 'w' ? 'b' : 'w');
      if (this.callbacks.onResignReceived) {
        this.callbacks.onResignReceived(sender);
      }
      return;
    }

    if (msg.t === 'timeout') {
      const loser: PieceColor = msg.loserColor ?? (this.localColor === 'w' ? 'b' : 'w');
      if (this.callbacks.onTimeoutReceived) {
        this.callbacks.onTimeoutReceived(loser);
      }
      return;
    }

    if (msg.t === 'rematch_offer') {
      if (this.callbacks.onRematchOfferReceived) {
        this.callbacks.onRematchOfferReceived(msg.swapColors !== false);
      }
      return;
    }

    if (msg.t === 'rematch_reply') {
      const accepted = msg.accepted === true;
      const nextHostColor: PieceColor = msg.hostColor === 'b' ? 'b' : 'w';
      const nextTimeIdx = msg.timeControlIdx ?? this.timeControlIdx;
      const initMs = TIME_CONTROL_PRESETS[nextTimeIdx].initialSeconds * 1000;
      if (accepted) {
        this.hostColor = nextHostColor;
        this.timeControlIdx = nextTimeIdx;
        this.localColor = this.role === 'host' ? nextHostColor : (nextHostColor === 'w' ? 'b' : 'w');
      }
      if (this.callbacks.onRematchReplyReceived) {
        this.callbacks.onRematchReplyReceived(
          accepted,
          nextHostColor,
          nextTimeIdx,
          msg.whiteTimeMs ?? initMs,
          msg.blackTimeMs ?? initMs
        );
      }
      return;
    }

    if (msg.t === 'leave') {
      const reason = msg.reason && msg.reason.length > 0 ? msg.reason : '对手已离开房间';
      if (gen === this.sessionGen) {
        this.handleUnexpectedDisconnect(reason);
      }
    }
  }

  private startConnectTimeout(gen: number): void {
    this.stopConnectTimeout();
    this.connectTimeoutTimer = setTimeout(() => {
      this.connectTimeoutTimer = -1;
      if (gen !== this.sessionGen || this.wsOpened) {
        return;
      }
      if (this.phase === 'reconnecting') {
        this.scheduleReconnect('重连超时，正在重试…');
      } else {
        this.failBeforePlaying('连接联机服务器超时，请检查服务器地址与网络状态');
      }
    }, CONNECT_TIMEOUT_MS);
  }

  private stopConnectTimeout(): void {
    if (this.connectTimeoutTimer !== -1) {
      clearTimeout(this.connectTimeoutTimer);
      this.connectTimeoutTimer = -1;
    }
  }

  private startMatchJoinTimeout(gen: number): void {
    this.stopMatchJoinTimeout();
    this.matchJoinTimeoutTimer = setTimeout(() => {
      this.matchJoinTimeoutTimer = -1;
      if (gen !== this.sessionGen || this.phase === 'playing') {
        return;
      }
      this.failBeforePlaying('对手未能及时进入对局房间，请重新发起匹配');
    }, MATCH_JOIN_TIMEOUT_MS);
  }

  private stopMatchJoinTimeout(): void {
    if (this.matchJoinTimeoutTimer !== -1) {
      clearTimeout(this.matchJoinTimeoutTimer);
      this.matchJoinTimeoutTimer = -1;
    }
  }

  private startHeartbeat(gen: number): void {
    this.stopHeartbeat();
    this.lastRecvMs = Date.now();
    this.heartbeatTimer = setInterval(() => {
      if (gen !== this.sessionGen || this.phase === 'idle') {
        this.stopHeartbeat();
        return;
      }
      if (Date.now() - this.lastRecvMs > HEARTBEAT_TIMEOUT_MS) {
        if (this.phase === 'playing') {
          this.scheduleReconnect('网络心跳超时，正在尝试重连…');
        } else {
          this.handleUnexpectedDisconnect('网络心跳超时，与服务器连接中断');
        }
        return;
      }
      this.sendMessage({ t: 'ping', ts: Date.now() }, gen);
    }, HEARTBEAT_INTERVAL_MS);
  }

  private stopHeartbeat(): void {
    if (this.heartbeatTimer !== -1) {
      clearInterval(this.heartbeatTimer);
      this.heartbeatTimer = -1;
    }
  }

  private stopReconnectTimer(): void {
    if (this.reconnectTimer !== -1) {
      clearTimeout(this.reconnectTimer);
      this.reconnectTimer = -1;
    }
  }

  /**
   * 回到前台时主动发送一次探活心跳，快速检测系统挂起期间产生的半开断链
   */
  sendPingNow(): void {
    if (this.phase === 'playing' && this.ws && this.wsOpened) {
      this.sendMessage({ t: 'ping', ts: Date.now() }, this.sessionGen);
    }
  }

  /**
   * 对局中发生非主动断链时，在 25 秒服务端宽限期内自动指数退避重连并拉取最新着法快照
   */
  private scheduleReconnect(lastReason: string): void {
    if (
      !this.serverWsBase ||
      this.roomId.length !== 6 ||
      (this.role !== 'host' && this.role !== 'guest') ||
      this.reconnectAttempt >= RECONNECT_DELAYS_MS.length
    ) {
      this.handleUnexpectedDisconnect(lastReason || '网络中断且重连失败，对局已结束');
      return;
    }

    const attempt = this.reconnectAttempt + 1;
    const delayMs = RECONNECT_DELAYS_MS[this.reconnectAttempt];
    this.reconnectAttempt = attempt;
    const nextGen = ++this.sessionGen;
    this.cleanupSocketOnly();
    this.phase = 'reconnecting';

    if (this.callbacks.onReconnecting) {
      this.callbacks.onReconnecting(attempt, RECONNECT_DELAYS_MS.length);
    }
    hilog.info(LOG_DOMAIN, LOG_TAG, 'Scheduling reconnect attempt %{public}d/%{public}d in %{public}dms',
      attempt, RECONNECT_DELAYS_MS.length, delayMs);

    this.stopReconnectTimer();
    this.reconnectTimer = setTimeout(() => {
      this.reconnectTimer = -1;
      if (nextGen !== this.sessionGen || this.phase !== 'reconnecting') {
        return;
      }
      const seat: 'host' | 'guest' = this.role === 'guest' ? 'guest' : 'host';
      const url = buildRoomWsUrl(
        this.serverWsBase,
        'reconnect',
        this.localUserId,
        this.localNickname,
        this.roomId,
        this.hostColor,
        this.timeControlIdx,
        seat
      );
      this.openWebSocket(url, nextGen, false, false).catch(() => {});
    }, delayMs);
  }

  private failBeforePlaying(reason: string): void {
    this.reconnectAttempt = 0;
    this.sessionGen++;
    this.cleanupSocketOnly();
    this.phase = 'idle';
    this.role = 'none';
    this.emitError(reason);
  }

  private handleUnexpectedDisconnect(reason: string): void {
    const wasActive = this.phase !== 'idle';
    this.reconnectAttempt = 0;
    this.sessionGen++;
    this.cleanupSocketOnly();
    this.phase = 'idle';
    this.role = 'none';
    if (wasActive && this.callbacks.onDisconnected) {
      this.callbacks.onDisconnected(reason);
    }
  }

  private emitError(msg: string): void {
    if (this.callbacks.onError) {
      this.callbacks.onError(msg);
    }
  }

  sendMove(uci: string, ply: number, fen: string, whiteTimeMs: number, blackTimeMs: number): void {
    this.sendMessage({
      t: 'move',
      uci: uci,
      ply: ply,
      fen: fen,
      whiteTimeMs: whiteTimeMs,
      blackTimeMs: blackTimeMs
    }, this.sessionGen);
  }

  sendDrawOffer(senderColor: PieceColor): void {
    this.sendMessage({ t: 'draw_offer', senderColor: senderColor }, this.sessionGen);
  }

  sendDrawReply(accepted: boolean): void {
    this.sendMessage({ t: 'draw_reply', accepted: accepted }, this.sessionGen);
  }

  sendResign(senderColor: PieceColor): void {
    this.sendMessage({ t: 'resign', senderColor: senderColor }, this.sessionGen);
  }

  sendTimeout(loserColor: PieceColor): void {
    this.sendMessage({ t: 'timeout', loserColor: loserColor }, this.sessionGen);
  }

  sendRematchOffer(swapColors: boolean = true): void {
    this.sendMessage({ t: 'rematch_offer', swapColors: swapColors }, this.sessionGen);
  }

  sendRematchReply(accepted: boolean, swapColors: boolean = true): OnlineMatchStartInfo | undefined {
    const nextHostColor: PieceColor = accepted && swapColors
      ? (this.hostColor === 'w' ? 'b' : 'w')
      : this.hostColor;
    const initMs = TIME_CONTROL_PRESETS[this.timeControlIdx].initialSeconds * 1000;
    this.sendMessage({
      t: 'rematch_reply',
      accepted: accepted,
      hostColor: nextHostColor,
      timeControlIdx: this.timeControlIdx,
      whiteTimeMs: initMs,
      blackTimeMs: initMs
    }, this.sessionGen);
    if (!accepted) {
      return undefined;
    }
    this.hostColor = nextHostColor;
    this.localColor = this.role === 'host' ? nextHostColor : (nextHostColor === 'w' ? 'b' : 'w');
    return {
      role: this.role,
      roomId: this.roomId,
      matchKind: this.matchKind,
      localColor: this.localColor,
      localName: this.localNickname,
      opponentName: this.opponentNickname,
      timeControlIdx: this.timeControlIdx,
      whiteTimeMs: initMs,
      blackTimeMs: initMs
    };
  }

  private sendMessage(msg: OnlineMessage, gen: number): void {
    if (!this.ws || !this.wsOpened || gen !== this.sessionGen) {
      return;
    }
    this.ws.send(JSON.stringify(msg)).catch((err: BusinessError) => {
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'ws send failed: %{public}s', JSON.stringify(err));
      if (gen === this.sessionGen && this.phase === 'playing') {
        this.scheduleReconnect('网络发送失败，正在尝试重连…');
      }
    });
  }

  private cleanupSocketOnly(): void {
    this.stopHeartbeat();
    this.stopConnectTimeout();
    this.stopMatchJoinTimeout();
    this.stopReconnectTimer();
    this.wsOpened = false;
    const sock = this.ws;
    this.ws = undefined;
    if (sock) {
      try {
        sock.off('open');
        sock.off('message');
        sock.off('close');
        sock.off('error');
      } catch (_e) {}
      sock.close({ code: 1000, reason: 'client_disconnect' }).catch(() => {});
    }
  }

  async disconnectAll(notifyPeer: boolean = true): Promise<void> {
    const prevPhase = this.phase;
    const sock = this.ws;
    const opened = this.wsOpened;
    this.reconnectAttempt = 0;
    this.sessionGen++;
    if (sock && opened) {
      if (prevPhase === 'matching') {
        try {
          await sock.send(JSON.stringify({ t: 'cancel_match' }));
        } catch (_e) {}
      } else if (notifyPeer && prevPhase === 'playing') {
        try {
          await sock.send(JSON.stringify({ t: 'leave', reason: '对手已离开房间' }));
        } catch (_e) {}
      }
    }
    this.cleanupSocketOnly();
    this.phase = 'idle';
    this.role = 'none';
  }
}

export const onlineChessService: OnlineChessService = new OnlineChessService();
