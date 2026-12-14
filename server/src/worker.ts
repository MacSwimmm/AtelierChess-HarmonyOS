/**
 * Atelier Chess 免费公网联机后端（Cloudflare Workers + SQLite Durable Objects）
 * - 支持 6 位好友房间码建房 / 加房、实时路人在线匹配队列、走法/棋钟中转、提和/认输/超时/再战换边与心跳测延迟
 * - 使用 WebSocket Hibernation API + new_sqlite_classes，可直接部署于 Cloudflare Workers Free Plan（¥0/月）
 */

export interface Env {
  MATCHMAKING_HUB: DurableObjectNamespace;
  CHESS_ROOM: DurableObjectNamespace;
}

type PieceColor = 'w' | 'b';

interface RoomSocketAttachment {
  seat: 'host' | 'guest';
  userId: string;
  name: string;
  color: PieceColor;
  leaveNotified?: boolean;
  replaced?: boolean;
  rateWindowStartMs?: number;
  rateCount?: number;
}

interface MatchSocketAttachment {
  userId: string;
  name: string;
  timeControlIdx: number;
  joinedAtMs: number;
  lastSeenMs: number;
}

interface RoomConfig {
  roomId: string;
  hostColor: PieceColor;
  timeControlIdx: number;
  mode: 'friend' | 'match';
  started: boolean;
  closed: boolean;
  hostUserId: string;
  guestUserId: string;
  hostName: string;
  guestName: string;
  uciHistory: string[];
  whiteTimeMs: number;
  blackTimeMs: number;
  disconnectedSeat?: 'host' | 'guest';
  disconnectDeadlineMs?: number;
}

const TIME_CONTROL_INITIAL_SEC: number[] = [0, 180, 300, 600];
const ROOM_ALPHABET = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
const ROOM_DIGITS = '23456789';
const ROOM_LETTERS = 'ABCDEFGHJKLMNPQRSTUVWXYZ';
const MATCH_STALE_MS = 25000;
const RECONNECT_GRACE_MS = 25000;
const MAX_WS_MESSAGE_BYTES = 8192;
const RATE_LIMIT_WINDOW_MS = 5000;
const RATE_LIMIT_MAX_MSGS = 60;
const ALLOWED_RELAY_TYPES = new Set<string>([
  'move',
  'draw_offer',
  'draw_reply',
  'resign',
  'timeout',
  'rematch_offer',
  'rematch_reply',
  'leave'
]);

function generateRoomCode(): string {
  const bytes = new Uint8Array(8);
  crypto.getRandomValues(bytes);
  const chars: string[] = [
    ROOM_DIGITS.charAt(bytes[0] % ROOM_DIGITS.length),
    ROOM_LETTERS.charAt(bytes[1] % ROOM_LETTERS.length)
  ];
  for (let i = 2; i < 6; i++) {
    chars.push(ROOM_ALPHABET.charAt(bytes[i] % ROOM_ALPHABET.length));
  }
  for (let i = chars.length - 1; i > 0; i--) {
    const j = bytes[6 + (i % 2)] % (i + 1);
    const tmp = chars[i];
    chars[i] = chars[j];
    chars[j] = tmp;
  }
  return chars.join('');
}

function randomHostColor(): PieceColor {
  const b = new Uint8Array(1);
  crypto.getRandomValues(b);
  return (b[0] & 1) === 0 ? 'w' : 'b';
}

function clampTimeIdx(raw: string | null): number {
  const n = Number(raw ?? '0');
  if (!Number.isInteger(n) || n < 0 || n >= TIME_CONTROL_INITIAL_SEC.length) {
    return 0;
  }
  return n;
}

function sanitizeName(raw: string | null, fallback: string): string {
  const clean = (raw ?? '').replace(/[\r\n\t]/g, ' ').trim();
  if (!clean) {
    return fallback;
  }
  return clean.length > 16 ? clean.slice(0, 16) : clean;
}

function corsHeaders(): Record<string, string> {
  return {
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type'
  };
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);

    if (request.method === 'OPTIONS') {
      return new Response(null, { status: 204, headers: corsHeaders() });
    }

    if (url.pathname === '/' || url.pathname === '/health') {
      return new Response(
        JSON.stringify({
          ok: true,
          service: 'atelier-chess-online',
          version: 1,
          runtime: 'cloudflare-workers'
        }),
        {
          status: 200,
          headers: { 'Content-Type': 'application/json; charset=utf-8', ...corsHeaders() }
        }
      );
    }

    if (url.pathname === '/ws/match') {
      const hubId = env.MATCHMAKING_HUB.idFromName('global');
      return env.MATCHMAKING_HUB.get(hubId).fetch(request);
    }

    if (url.pathname === '/ws/room') {
      const action = url.searchParams.get('action') ?? 'create';
      let code = (url.searchParams.get('code') ?? '').toUpperCase().replace(/[^A-Z0-9]/g, '');
      if (action === 'create' && code.length !== 6) {
        code = generateRoomCode();
        url.searchParams.set('code', code);
        request = new Request(url.toString(), request);
      }
      if (code.length !== 6) {
        return new Response(JSON.stringify({ ok: false, error: '无效的 6 位房间码' }), {
          status: 400,
          headers: { 'Content-Type': 'application/json; charset=utf-8', ...corsHeaders() }
        });
      }
      const roomId = env.CHESS_ROOM.idFromName(code);
      return env.CHESS_ROOM.get(roomId).fetch(request);
    }

    return new Response(JSON.stringify({ ok: false, error: 'Not Found' }), {
      status: 404,
      headers: { 'Content-Type': 'application/json; charset=utf-8', ...corsHeaders() }
    });
  }
};

/**
 * 全局实时匹配中心（按棋钟档位自动撮合两名在线玩家并分配 6 位独立房间）
 */
export class MatchmakingHub implements DurableObject {
  private readonly ctx: DurableObjectState;

  constructor(ctx: DurableObjectState) {
    this.ctx = ctx;
  }

  async fetch(request: Request): Promise<Response> {
    if (request.headers.get('Upgrade')?.toLowerCase() !== 'websocket') {
      return new Response('Expected WebSocket', { status: 426 });
    }
    const url = new URL(request.url);
    const userId = (url.searchParams.get('userId') ?? '').trim() || `anon_${generateRoomCode()}`;
    const name = sanitizeName(url.searchParams.get('name'), '格弈棋手');
    const timeControlIdx = clampTimeIdx(url.searchParams.get('timeControlIdx'));
    const now = Date.now();

    const pair = new WebSocketPair();
    const client = pair[0];
    const server = pair[1];

    const attachment: MatchSocketAttachment = {
      userId,
      name,
      timeControlIdx,
      joinedAtMs: now,
      lastSeenMs: now
    };
    this.ctx.acceptWebSocket(server);
    server.serializeAttachment(attachment);

    // 清理同 userId 的陈旧重连及长时间无心跳的幽灵连接，并搜寻健康的同档位对手
    const allSockets = this.ctx.getWebSockets();
    const candidates: Array<{ ws: WebSocket; meta: MatchSocketAttachment }> = [];
    let sameBucketCount = 0;

    for (const ws of allSockets) {
      if (ws === server) {
        continue;
      }
      const peerMeta = ws.deserializeAttachment() as MatchSocketAttachment | null;
      if (!peerMeta) {
        try {
          ws.close(1000, 'invalid_meta');
        } catch (_err) {}
        continue;
      }
      const lastSeen = typeof peerMeta.lastSeenMs === 'number' ? peerMeta.lastSeenMs : peerMeta.joinedAtMs;
      if (now - lastSeen > MATCH_STALE_MS) {
        try {
          ws.close(1000, 'stale_timeout');
        } catch (_err) {}
        continue;
      }
      if (peerMeta.userId === userId) {
        // 同一账号重入匹配队列：关闭旧连接防止幽灵排队
        try {
          ws.close(1000, 'replaced');
        } catch (_err) {}
        continue;
      }
      if (peerMeta.timeControlIdx === timeControlIdx) {
        sameBucketCount++;
        candidates.push({ ws, meta: peerMeta });
      }
    }

    // 按入队先后排序，逐一验证对手连接可写后再成局，避免把活人匹配给死连接
    candidates.sort((a, b) => a.meta.joinedAtMs - b.meta.joinedAtMs);
    let matched = false;
    for (const candidate of candidates) {
      const roomId = generateRoomCode();
      const hostColor = randomHostColor();
      let peerDelivered = false;
      try {
        candidate.ws.send(JSON.stringify({
          t: 'matched',
          roomId,
          seat: 'host',
          hostColor,
          timeControlIdx,
          opponentName: name
        }));
        peerDelivered = true;
      } catch (_err) {
        try {
          candidate.ws.close(1011, 'peer_send_failed');
        } catch (_e) {}
      }
      if (!peerDelivered) {
        sameBucketCount = Math.max(0, sameBucketCount - 1);
        continue;
      }

      try {
        server.send(JSON.stringify({
          t: 'matched',
          roomId,
          seat: 'guest',
          hostColor,
          timeControlIdx,
          opponentName: candidate.meta.name
        }));
      } catch (_err) {}

      try {
        candidate.ws.close(1000, 'matched');
      } catch (_err) {}
      try {
        server.close(1000, 'matched');
      } catch (_err) {}
      matched = true;
      break;
    }

    if (!matched) {
      server.send(JSON.stringify({
        t: 'match_waiting',
        timeControlIdx,
        waitingCount: sameBucketCount + 1
      }));
    }

    return new Response(null, { status: 101, webSocket: client });
  }

  async webSocketMessage(ws: WebSocket, message: string | ArrayBuffer): Promise<void> {
    if (typeof message !== 'string' || message.length > MAX_WS_MESSAGE_BYTES) {
      return;
    }
    try {
      const msg = JSON.parse(message) as Record<string, unknown>;
      const meta = ws.deserializeAttachment() as MatchSocketAttachment | null;
      if (meta) {
        meta.lastSeenMs = Date.now();
        ws.serializeAttachment(meta);
      }
      if (msg.t === 'ping') {
        ws.send(JSON.stringify({ t: 'pong', ts: typeof msg.ts === 'number' ? msg.ts : Date.now() }));
      } else if (msg.t === 'cancel_match') {
        ws.close(1000, 'cancelled');
      }
    } catch (_err) {
      // 忽略畸形帧
    }
  }

  async webSocketClose(_ws: WebSocket): Promise<void> {
    // WebSocket 自动从 getWebSockets() 移除
  }

  async webSocketError(ws: WebSocket): Promise<void> {
    try {
      ws.close(1011, 'socket_error');
    } catch (_err) {}
  }
}

/**
 * 单个对局房间 Durable Object（好友房间 & 匹配成局共用同一套房间状态机）
 */
export class ChessRoom implements DurableObject {
  private readonly ctx: DurableObjectState;

  constructor(ctx: DurableObjectState) {
    this.ctx = ctx;
  }

  private getActiveRoomSockets(): WebSocket[] {
    return this.ctx.getWebSockets().filter((s) => {
      const m = s.deserializeAttachment() as RoomSocketAttachment | null;
      return m !== null && m.replaced !== true;
    });
  }

  private rejectWithError(code: number, closeReason: string, message: string): Response {
    const pair = new WebSocketPair();
    this.ctx.acceptWebSocket(pair[1]);
    // 标记为 replaced，避免关闭被拒连接时触发 webSocketClose 误向房间内正常棋手发 peer_offline / leave
    pair[1].serializeAttachment({
      seat: 'guest',
      userId: '',
      name: '',
      color: 'w',
      leaveNotified: true,
      replaced: true
    } as RoomSocketAttachment);
    pair[1].send(JSON.stringify({ t: 'error', reason: message }));
    pair[1].close(code, closeReason);
    return new Response(null, { status: 101, webSocket: pair[0] });
  }

  async fetch(request: Request): Promise<Response> {
    if (request.headers.get('Upgrade')?.toLowerCase() !== 'websocket') {
      return new Response('Expected WebSocket', { status: 426 });
    }
    const url = new URL(request.url);
    const action = url.searchParams.get('action') ?? 'create';
    const roomId = (url.searchParams.get('code') ?? '').toUpperCase();
    const userId = (url.searchParams.get('userId') ?? '').trim() || `u_${generateRoomCode()}`;
    const name = sanitizeName(url.searchParams.get('name'), '格弈棋手');
    const reqHostColor: PieceColor = url.searchParams.get('hostColor') === 'b' ? 'b' : 'w';
    const reqTimeIdx = clampTimeIdx(url.searchParams.get('timeControlIdx'));
    const reqSeat = url.searchParams.get('seat') === 'guest' ? 'guest' : 'host';

    const existingSockets = this.getActiveRoomSockets();
    let cfg = await this.ctx.storage.get<RoomConfig>('config');

    // 断线自动重连通道（严格校验房间状态、宽限期与原玩家 userId + seat，杜绝陌生人顶替）
    if (action === 'reconnect') {
      if (!cfg || !cfg.started || cfg.closed) {
        return this.rejectWithError(4004, 'room_not_found', `对局房间 #${roomId} 已结束，无法重连`);
      }
      if (cfg.disconnectDeadlineMs && Date.now() > cfg.disconnectDeadlineMs) {
        cfg.closed = true;
        await this.ctx.storage.put('config', cfg);
        return this.rejectWithError(4004, 'reconnect_expired', '断线重连已超时，对局已结束');
      }
      const expectedUserId = reqSeat === 'host' ? cfg.hostUserId : cfg.guestUserId;
      if (!expectedUserId || expectedUserId !== userId) {
        return this.rejectWithError(4011, 'duplicate_seat', '重连身份校验失败，无法恢复该席位');
      }

      // 清理同席位尚未释放的旧僵尸连接（标记 replaced 防止触发 peer_offline）
      for (const oldWs of existingSockets) {
        const oldMeta = oldWs.deserializeAttachment() as RoomSocketAttachment | null;
        if (oldMeta && oldMeta.seat === reqSeat) {
          oldMeta.replaced = true;
          oldWs.serializeAttachment(oldMeta);
          try {
            oldWs.close(1000, 'reconnected_replaced');
          } catch (_err) {}
        }
      }

      const seatColor: PieceColor = reqSeat === 'host'
        ? cfg.hostColor
        : (cfg.hostColor === 'w' ? 'b' : 'w');
      const seatName = reqSeat === 'host' ? cfg.hostName : cfg.guestName;

      const pair = new WebSocketPair();
      const client = pair[0];
      const server = pair[1];
      const attachment: RoomSocketAttachment = {
        seat: reqSeat,
        userId,
        name: seatName || name,
        color: seatColor,
        leaveNotified: false,
        replaced: false,
        rateWindowStartMs: Date.now(),
        rateCount: 0
      };
      this.ctx.acceptWebSocket(server);
      server.serializeAttachment(attachment);

      cfg.disconnectedSeat = undefined;
      cfg.disconnectDeadlineMs = undefined;
      await this.ctx.storage.put('config', cfg);
      await this.ctx.storage.deleteAlarm();

      server.send(JSON.stringify({
        t: 'resync',
        v: 1,
        roomId: cfg.roomId,
        mode: cfg.mode,
        hostName: cfg.hostName,
        guestName: cfg.guestName,
        hostColor: cfg.hostColor,
        timeControlIdx: cfg.timeControlIdx,
        whiteTimeMs: cfg.whiteTimeMs,
        blackTimeMs: cfg.blackTimeMs,
        uciHistory: cfg.uciHistory
      }));

      for (const peer of this.getActiveRoomSockets()) {
        if (peer !== server) {
          try {
            peer.send(JSON.stringify({ t: 'peer_reconnected', roomId: cfg.roomId }));
          } catch (_err) {}
        }
      }
      return new Response(null, { status: 101, webSocket: client });
    }

    if (action === 'create' && existingSockets.length > 0) {
      return this.rejectWithError(4010, 'room_conflict', '房间号已被占用，请重试创建');
    }

    if (action === 'join') {
      if (!cfg || existingSockets.length === 0 || cfg.closed) {
        return this.rejectWithError(4004, 'room_not_found', `房间 #${roomId} 不存在或已关闭`);
      }
      if (cfg.started) {
        return this.rejectWithError(4009, 'room_started', `房间 #${roomId} 已开始对局或已结束`);
      }
    }

    if (existingSockets.length >= 2) {
      return this.rejectWithError(4009, 'room_full', `房间 #${roomId} 已满，正在对局中`);
    }

    if (action === 'match_join' && cfg && (cfg.started || cfg.closed)) {
      return this.rejectWithError(4009, 'room_started', `对局房间 #${roomId} 已失效，请重新匹配`);
    }

    if (action === 'create' || (action === 'match_join' && (!cfg || existingSockets.length === 0))) {
      const initMs = TIME_CONTROL_INITIAL_SEC[reqTimeIdx] * 1000;
      cfg = {
        roomId,
        hostColor: reqHostColor,
        timeControlIdx: reqTimeIdx,
        mode: action === 'match_join' ? 'match' : 'friend',
        started: false,
        closed: false,
        hostUserId: '',
        guestUserId: '',
        hostName: '',
        guestName: '',
        uciHistory: [],
        whiteTimeMs: initMs,
        blackTimeMs: initMs
      };
      await this.ctx.storage.put('config', cfg);
    }

    const activeCfg = cfg!;
    const seat: 'host' | 'guest' = action === 'create'
      ? 'host'
      : (action === 'join' ? 'guest' : reqSeat);

    if (existingSockets.length === 1) {
      const existingMeta = existingSockets[0].deserializeAttachment() as RoomSocketAttachment | null;
      if (existingMeta && (existingMeta.seat === seat || existingMeta.userId === userId)) {
        return this.rejectWithError(4011, 'duplicate_seat', '不能重复加入同一对局房间');
      }
    }

    const color: PieceColor = seat === 'host'
      ? activeCfg.hostColor
      : (activeCfg.hostColor === 'w' ? 'b' : 'w');

    const pair = new WebSocketPair();
    const client = pair[0];
    const server = pair[1];

    const attachment: RoomSocketAttachment = {
      seat,
      userId,
      name,
      color,
      leaveNotified: false,
      replaced: false,
      rateWindowStartMs: Date.now(),
      rateCount: 0
    };
    this.ctx.acceptWebSocket(server);
    server.serializeAttachment(attachment);

    const socketsNow = this.getActiveRoomSockets();
    if (socketsNow.length === 1) {
      server.send(JSON.stringify({
        t: 'room_created',
        roomId: activeCfg.roomId,
        hostColor: activeCfg.hostColor,
        timeControlIdx: activeCfg.timeControlIdx,
        mode: activeCfg.mode
      }));
    } else if (socketsNow.length === 2) {
      await this.startMatchForPair(socketsNow, activeCfg);
    }

    return new Response(null, { status: 101, webSocket: client });
  }

  private async startMatchForPair(sockets: WebSocket[], cfg: RoomConfig): Promise<void> {
    let hostWs = sockets[0];
    let guestWs = sockets[1];
    let hostMeta = hostWs.deserializeAttachment() as RoomSocketAttachment;
    let guestMeta = guestWs.deserializeAttachment() as RoomSocketAttachment;

    if (hostMeta.seat === 'guest' && guestMeta.seat === 'host') {
      const tmpWs = hostWs;
      hostWs = guestWs;
      guestWs = tmpWs;
      const tmpMeta = hostMeta;
      hostMeta = guestMeta;
      guestMeta = tmpMeta;
    }

    const initMs = TIME_CONTROL_INITIAL_SEC[cfg.timeControlIdx] * 1000;
    cfg.started = true;
    cfg.closed = false;
    cfg.hostUserId = hostMeta.userId;
    cfg.guestUserId = guestMeta.userId;
    cfg.hostName = hostMeta.name;
    cfg.guestName = guestMeta.name;
    cfg.uciHistory = [];
    cfg.whiteTimeMs = initMs;
    cfg.blackTimeMs = initMs;
    cfg.disconnectedSeat = undefined;
    cfg.disconnectDeadlineMs = undefined;
    await this.ctx.storage.put('config', cfg);

    const payload = JSON.stringify({
      t: 'start',
      v: 1,
      roomId: cfg.roomId,
      mode: cfg.mode,
      hostName: hostMeta.name,
      guestName: guestMeta.name,
      hostColor: cfg.hostColor,
      timeControlIdx: cfg.timeControlIdx,
      whiteTimeMs: initMs,
      blackTimeMs: initMs
    });

    try {
      hostWs.send(payload);
    } catch (_err) {}
    try {
      guestWs.send(payload);
    } catch (_err) {}
  }

  async webSocketMessage(ws: WebSocket, message: string | ArrayBuffer): Promise<void> {
    if (typeof message !== 'string') {
      return;
    }
    if (message.length > MAX_WS_MESSAGE_BYTES) {
      try {
        ws.close(1009, 'message_too_large');
      } catch (_err) {}
      return;
    }

    // 单连接简单限流保护，防止异常客户端高频刷屏
    const meta = ws.deserializeAttachment() as RoomSocketAttachment | null;
    if (meta) {
      const now = Date.now();
      if (!meta.rateWindowStartMs || now - meta.rateWindowStartMs > RATE_LIMIT_WINDOW_MS) {
        meta.rateWindowStartMs = now;
        meta.rateCount = 1;
      } else {
        meta.rateCount = (meta.rateCount ?? 0) + 1;
      }
      if (meta.rateCount > RATE_LIMIT_MAX_MSGS) {
        try {
          ws.send(JSON.stringify({ t: 'error', reason: '操作过于频繁，请稍后重试' }));
          ws.close(1008, 'rate_limited');
        } catch (_err) {}
        return;
      }
      ws.serializeAttachment(meta);
    }

    let msg: Record<string, unknown>;
    try {
      msg = JSON.parse(message) as Record<string, unknown>;
    } catch (_err) {
      return;
    }
    if (!msg || typeof msg !== 'object' || typeof msg.t !== 'string') {
      return;
    }

    if (msg.t === 'ping') {
      ws.send(JSON.stringify({ t: 'pong', ts: typeof msg.ts === 'number' ? msg.ts : Date.now() }));
      return;
    }

    // 仅允许白名单内的棋局协议消息在房间内转发
    if (!ALLOWED_RELAY_TYPES.has(msg.t)) {
      return;
    }

    if (msg.t === 'move') {
      const uci = typeof msg.uci === 'string' ? msg.uci.trim() : '';
      if (uci.length < 4 || uci.length > 5) {
        return;
      }
      const cfg = await this.ctx.storage.get<RoomConfig>('config');
      if (cfg && cfg.started && !cfg.closed) {
        const ply = typeof msg.ply === 'number' ? msg.ply : cfg.uciHistory.length + 1;
        if (ply === cfg.uciHistory.length + 1 && cfg.uciHistory.length < 1000) {
          cfg.uciHistory.push(uci);
        }
        if (typeof msg.whiteTimeMs === 'number' && Number.isFinite(msg.whiteTimeMs) && msg.whiteTimeMs >= 0) {
          cfg.whiteTimeMs = Math.floor(msg.whiteTimeMs);
        }
        if (typeof msg.blackTimeMs === 'number' && Number.isFinite(msg.blackTimeMs) && msg.blackTimeMs >= 0) {
          cfg.blackTimeMs = Math.floor(msg.blackTimeMs);
        }
        await this.ctx.storage.put('config', cfg);
      }
    }

    if (msg.t === 'rematch_reply' && msg.accepted === true) {
      const cfg = await this.ctx.storage.get<RoomConfig>('config');
      if (cfg) {
        if (msg.hostColor === 'w' || msg.hostColor === 'b') {
          cfg.hostColor = msg.hostColor as PieceColor;
        }
        const initMs = TIME_CONTROL_INITIAL_SEC[cfg.timeControlIdx] * 1000;
        cfg.uciHistory = [];
        cfg.whiteTimeMs = typeof msg.whiteTimeMs === 'number' && msg.whiteTimeMs >= 0 ? Math.floor(msg.whiteTimeMs) : initMs;
        cfg.blackTimeMs = typeof msg.blackTimeMs === 'number' && msg.blackTimeMs >= 0 ? Math.floor(msg.blackTimeMs) : initMs;
        cfg.disconnectedSeat = undefined;
        cfg.disconnectDeadlineMs = undefined;
        await this.ctx.storage.put('config', cfg);
      }
    }

    if (msg.t === 'leave') {
      if (meta) {
        meta.leaveNotified = true;
        ws.serializeAttachment(meta);
      }
      const cfg = await this.ctx.storage.get<RoomConfig>('config');
      if (cfg) {
        cfg.started = true;
        cfg.closed = true;
        await this.ctx.storage.put('config', cfg);
      }
      await this.ctx.storage.deleteAlarm();
    }

    // 转发给同房间另一位棋手
    const peers = this.getActiveRoomSockets();
    for (const peer of peers) {
      if (peer !== ws) {
        try {
          peer.send(message);
        } catch (_err) {}
      }
    }

    if (msg.t === 'leave') {
      try {
        ws.close(1000, 'leave');
      } catch (_err) {}
    }
  }

  async webSocketClose(ws: WebSocket): Promise<void> {
    const meta = ws.deserializeAttachment() as RoomSocketAttachment | null;
    if (!meta || meta.replaced === true) {
      return;
    }
    const alreadyNotified = meta.leaveNotified === true;
    const remaining = this.getActiveRoomSockets().filter((s) => s !== ws);
    const cfg = await this.ctx.storage.get<RoomConfig>('config');

    // 若对局进行中且对手并非主动退出，则进入 25 秒断线重连宽限期
    if (!alreadyNotified && cfg && cfg.started && !cfg.closed) {
      const deadline = Date.now() + RECONNECT_GRACE_MS;
      cfg.disconnectedSeat = meta?.seat;
      cfg.disconnectDeadlineMs = deadline;
      await this.ctx.storage.put('config', cfg);
      await this.ctx.storage.setAlarm(deadline);
      const graceSec = Math.ceil(RECONNECT_GRACE_MS / 1000);
      for (const peer of remaining) {
        try {
          peer.send(JSON.stringify({
            t: 'peer_offline',
            reason: `对手网络波动，正在等待重连（${graceSec} 秒）…`,
            graceSec
          }));
        } catch (_err) {}
      }
      return;
    }

    if (!alreadyNotified) {
      for (const peer of remaining) {
        try {
          peer.send(JSON.stringify({ t: 'leave', reason: '对手已离开房间' }));
        } catch (_err) {}
      }
    }
    if (remaining.length === 0) {
      await this.ctx.storage.deleteAlarm();
      await this.ctx.storage.delete('config');
    } else if (cfg) {
      cfg.started = true;
      cfg.closed = true;
      await this.ctx.storage.put('config', cfg);
    }
  }

  async alarm(): Promise<void> {
    const cfg = await this.ctx.storage.get<RoomConfig>('config');
    if (!cfg || cfg.closed) {
      return;
    }
    const activeSockets = this.getActiveRoomSockets();
    if (activeSockets.length >= 2) {
      cfg.disconnectedSeat = undefined;
      cfg.disconnectDeadlineMs = undefined;
      await this.ctx.storage.put('config', cfg);
      return;
    }
    cfg.closed = true;
    for (const peer of activeSockets) {
      try {
        peer.send(JSON.stringify({ t: 'leave', reason: '对手断线超时，对局已中断' }));
      } catch (_err) {}
    }
    if (activeSockets.length === 0) {
      await this.ctx.storage.delete('config');
    } else {
      await this.ctx.storage.put('config', cfg);
    }
  }

  async webSocketError(ws: WebSocket): Promise<void> {
    await this.webSocketClose(ws);
    try {
      ws.close(1011, 'socket_error');
    } catch (_err) {}
  }
}
