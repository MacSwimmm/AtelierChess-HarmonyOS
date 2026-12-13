/**
 * Atelier Chess 公网在线联机 WebSocket 客户端服务（HarmonyOS NEXT @kit.NetworkKit）
 * - 支持：服务器健康测速 (/health)、6 位好友房建房/加房、实时路人快速匹配与完整对局同步
 * - 内置 5 秒心跳测延迟（ms）、15 秒断线超时检测与代次令牌防旧会话回调串扰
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
const HEARTBEAT_TIMEOUT_MS: number = 15000;

export type OnlinePhase = 'idle' | 'connecting' | 'waiting_friend' | 'matching' | 'playing';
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
  onDisconnected?: (reason: string) => void;
  onError?: (message: string) => void;
}

interface HealthResponsePayload {
  ok?: boolean;
  service?: string;
  runtime?: string;
}

class OnlineChessService {
  private ws: webSocket.WebSocket | undefined = undefined;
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
   */
  async checkServerHealth(rawServerUrl: string): Promise<OnlineHealthCheckResult> {
    const endpoints = normalizeOnlineServerUrl(rawServerUrl);
    if (!endpoints) {
      return {
        ok: false,
        rttMs: 0,
        runtime: '',
        message: '服务器地址格式无效，请输入 https://xxx.workers.dev 或 IP:端口'
      };
    }

    const startMs = Date.now();
    const req = http.createHttp();
    try {
      const res = await req.request(`${endpoints.httpBase}/health`, {
        method: http.RequestMethod.GET,
        connectTimeout: 6000,
        readTimeout: 6000,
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
      return {
        ok: false,
        rttMs: 0,
        runtime: '',
        message: `无法连接服务器（${biz?.code ?? '网络超时'}）`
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
    return this.openWebSocket(url, gen, false);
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
    return this.openWebSocket(url, gen, false);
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
    this.role = 'none';
    this.matchKind = 'match';
    this.phase = 'matching';

    const url = buildMatchWsUrl(endpoints.wsBase, this.localUserId, this.localNickname, this.timeControlIdx);
    return this.openWebSocket(url, gen, true);
  }

  private async openWebSocket(wsUrl: string, gen: number, isMatchQueue: boolean): Promise<boolean> {
    const sock = webSocket.createWebSocket();
    this.ws = sock;
    this.lastRecvMs = Date.now();

    sock.on('open', (err: BusinessError, _value: Object) => {
      if (gen !== this.sessionGen) {
        return;
      }
      if (err) {
        hilog.warn(LOG_DOMAIN, LOG_TAG, 'ws open err: %{public}s', JSON.stringify(err));
        this.handleUnexpectedDisconnect('连接联机服务器失败');
        return;
      }
      this.lastRecvMs = Date.now();
      this.startHeartbeat(gen);
      hilog.info(LOG_DOMAIN, LOG_TAG, 'ws opened (matchQueue=%{public}s)', isMatchQueue ? 'yes' : 'no');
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
      // 匹配成功切换到正式房间时，会主动递增 sessionGen，故此处仅处理真正意外断开
      const reason = (closeInfo && closeInfo.reason && closeInfo.reason !== 'CLOSE_NORMAL')
        ? `联机已断开 (${closeInfo.reason})`
        : '与联机服务器的连接已断开';
      this.handleUnexpectedDisconnect(reason);
    });

    sock.on('error', (err: BusinessError) => {
      if (gen !== this.sessionGen) {
        return;
      }
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'ws error: %{public}s', JSON.stringify(err));
      this.handleUnexpectedDisconnect('网络波动导致联机中断，请检查服务器地址与网络');
    });

    try {
      await sock.connect(wsUrl);
      return true;
    } catch (err) {
      if (gen === this.sessionGen) {
        const biz = err as BusinessError;
        this.cleanupSocketOnly();
        this.phase = 'idle';
        this.role = 'none';
        this.emitError(`连接联机服务器失败（错误码 ${biz?.code ?? -1}）`);
      }
      return false;
    }
  }

  private dispatchMessage(msg: OnlineMessage, gen: number): void {
    if (msg.t === 'ping') {
      this.sendMessage({ t: 'pong', ts: msg.ts ?? Date.now() });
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
      this.sessionGen++;
      this.cleanupSocketOnly();
      this.phase = 'idle';
      this.role = 'none';
      this.emitError(reason);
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

      const nextGen = ++this.sessionGen;
      this.cleanupSocketOnly();
      this.role = seat;
      this.roomId = roomCode;
      this.hostColor = nextHostColor;
      this.localColor = seat === 'host' ? nextHostColor : (nextHostColor === 'w' ? 'b' : 'w');
      this.timeControlIdx = nextTimeIdx;
      this.matchKind = 'match';
      this.phase = 'connecting';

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
      this.openWebSocket(roomUrl, nextGen, false).catch(() => {});
      return;
    }

    if (msg.t === 'start') {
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

  private startHeartbeat(gen: number): void {
    this.stopHeartbeat();
    this.lastRecvMs = Date.now();
    this.heartbeatTimer = setInterval(() => {
      if (gen !== this.sessionGen || this.phase === 'idle') {
        this.stopHeartbeat();
        return;
      }
      if (Date.now() - this.lastRecvMs > HEARTBEAT_TIMEOUT_MS) {
        this.handleUnexpectedDisconnect('网络心跳超时，与服务器连接中断');
        return;
      }
      this.sendMessage({ t: 'ping', ts: Date.now() });
    }, HEARTBEAT_INTERVAL_MS);
  }

  private stopHeartbeat(): void {
    if (this.heartbeatTimer !== -1) {
      clearInterval(this.heartbeatTimer);
      this.heartbeatTimer = -1;
    }
  }

  private handleUnexpectedDisconnect(reason: string): void {
    const wasActive = this.phase !== 'idle';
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
    });
  }

  sendDrawOffer(senderColor: PieceColor): void {
    this.sendMessage({ t: 'draw_offer', senderColor: senderColor });
  }

  sendDrawReply(accepted: boolean): void {
    this.sendMessage({ t: 'draw_reply', accepted: accepted });
  }

  sendResign(senderColor: PieceColor): void {
    this.sendMessage({ t: 'resign', senderColor: senderColor });
  }

  sendTimeout(loserColor: PieceColor): void {
    this.sendMessage({ t: 'timeout', loserColor: loserColor });
  }

  sendRematchOffer(swapColors: boolean = true): void {
    this.sendMessage({ t: 'rematch_offer', swapColors: swapColors });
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
    });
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

  private sendMessage(msg: OnlineMessage): void {
    if (!this.ws) {
      return;
    }
    this.ws.send(JSON.stringify(msg)).catch((err: BusinessError) => {
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'ws send failed: %{public}s', JSON.stringify(err));
    });
  }

  private cleanupSocketOnly(): void {
    this.stopHeartbeat();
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
    this.sessionGen++;
    if (notifyPeer && this.ws) {
      try {
        await this.ws.send(JSON.stringify({ t: 'leave', reason: '对手已离开房间' }));
      } catch (_e) {}
    }
    this.cleanupSocketOnly();
    this.phase = 'idle';
    this.role = 'none';
  }
}

export const onlineChessService: OnlineChessService = new OnlineChessService();
