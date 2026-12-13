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
}

interface MatchSocketAttachment {
  userId: string;
  name: string;
  timeControlIdx: number;
  joinedAtMs: number;
}

interface RoomConfig {
  roomId: string;
  hostColor: PieceColor;
  timeControlIdx: number;
  mode: 'friend' | 'match';
  started: boolean;
}

const TIME_CONTROL_INITIAL_SEC: number[] = [0, 180, 300, 600];
const ROOM_ALPHABET = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';

function generateRoomCode(): string {
  const bytes = new Uint8Array(6);
  crypto.getRandomValues(bytes);
  let out = '';
  for (let i = 0; i < 6; i++) {
    out += ROOM_ALPHABET.charAt(bytes[i] % ROOM_ALPHABET.length);
  }
  return out;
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

    const pair = new WebSocketPair();
    const client = pair[0];
    const server = pair[1];

    const attachment: MatchSocketAttachment = {
      userId,
      name,
      timeControlIdx,
      joinedAtMs: Date.now()
    };
    this.ctx.acceptWebSocket(server);
    server.serializeAttachment(attachment);

    // 尝试立即在同棋钟队列中匹配一名等待中的对手
    const allSockets = this.ctx.getWebSockets();
    let matchedPeer: WebSocket | undefined = undefined;
    let sameBucketCount = 0;

    for (const ws of allSockets) {
      if (ws === server) {
        continue;
      }
      const peerMeta = ws.deserializeAttachment() as MatchSocketAttachment | null;
      if (!peerMeta || peerMeta.timeControlIdx !== timeControlIdx) {
        continue;
      }
      sameBucketCount++;
      if (!matchedPeer && peerMeta.userId !== userId) {
        matchedPeer = ws;
      }
    }

    if (matchedPeer) {
      const peerMeta = matchedPeer.deserializeAttachment() as MatchSocketAttachment;
      const roomId = generateRoomCode();
      const hostColor: PieceColor = (Date.now() % 2 === 0) ? 'w' : 'b';

      try {
        matchedPeer.send(JSON.stringify({
          t: 'matched',
          roomId,
          seat: 'host',
          hostColor,
          timeControlIdx,
          opponentName: name
        }));
      } catch (_err) {}

      try {
        server.send(JSON.stringify({
          t: 'matched',
          roomId,
          seat: 'guest',
          hostColor,
          timeControlIdx,
          opponentName: peerMeta.name
        }));
      } catch (_err) {}

      try {
        matchedPeer.close(1000, 'matched');
      } catch (_err) {}
      try {
        server.close(1000, 'matched');
      } catch (_err) {}
    } else {
      server.send(JSON.stringify({
        t: 'match_waiting',
        timeControlIdx,
        waitingCount: sameBucketCount + 1
      }));
    }

    return new Response(null, { status: 101, webSocket: client });
  }

  async webSocketMessage(ws: WebSocket, message: string | ArrayBuffer): Promise<void> {
    if (typeof message !== 'string') {
      return;
    }
    try {
      const msg = JSON.parse(message) as Record<string, unknown>;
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

    const existingSockets = this.ctx.getWebSockets();
    let cfg = await this.ctx.storage.get<RoomConfig>('config');

    if (action === 'join' && (!cfg || existingSockets.length === 0)) {
      const pair = new WebSocketPair();
      this.ctx.acceptWebSocket(pair[1]);
      pair[1].send(JSON.stringify({ t: 'error', reason: `房间 #${roomId} 不存在或已关闭` }));
      pair[1].close(4004, 'room_not_found');
      return new Response(null, { status: 101, webSocket: pair[0] });
    }

    if (existingSockets.length >= 2) {
      const pair = new WebSocketPair();
      this.ctx.acceptWebSocket(pair[1]);
      pair[1].send(JSON.stringify({ t: 'error', reason: `房间 #${roomId} 已满，正在对局中` }));
      pair[1].close(4009, 'room_full');
      return new Response(null, { status: 101, webSocket: pair[0] });
    }

    if (action === 'create' || (action === 'match_join' && !cfg)) {
      cfg = {
        roomId,
        hostColor: reqHostColor,
        timeControlIdx: reqTimeIdx,
        mode: action === 'match_join' ? 'match' : 'friend',
        started: false
      };
      await this.ctx.storage.put('config', cfg);
    }

    const activeCfg = cfg!;
    const seat: 'host' | 'guest' = action === 'create'
      ? 'host'
      : (action === 'join' ? 'guest' : reqSeat);
    const color: PieceColor = seat === 'host'
      ? activeCfg.hostColor
      : (activeCfg.hostColor === 'w' ? 'b' : 'w');

    const pair = new WebSocketPair();
    const client = pair[0];
    const server = pair[1];

    const attachment: RoomSocketAttachment = { seat, userId, name, color };
    this.ctx.acceptWebSocket(server);
    server.serializeAttachment(attachment);

    const socketsNow = this.ctx.getWebSockets();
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
    cfg.started = true;
    await this.ctx.storage.put('config', cfg);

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
    let msg: Record<string, unknown>;
    try {
      msg = JSON.parse(message) as Record<string, unknown>;
    } catch (_err) {
      return;
    }

    if (msg.t === 'ping') {
      ws.send(JSON.stringify({ t: 'pong', ts: typeof msg.ts === 'number' ? msg.ts : Date.now() }));
      return;
    }

    if (msg.t === 'rematch_reply' && msg.accepted === true) {
      const cfg = await this.ctx.storage.get<RoomConfig>('config');
      if (cfg && (msg.hostColor === 'w' || msg.hostColor === 'b')) {
        cfg.hostColor = msg.hostColor as PieceColor;
        await this.ctx.storage.put('config', cfg);
      }
    }

    // 转发给同房间另一位棋手
    const peers = this.ctx.getWebSockets();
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
    const remaining = this.ctx.getWebSockets().filter((s) => s !== ws);
    for (const peer of remaining) {
      try {
        peer.send(JSON.stringify({ t: 'leave', reason: '对手已离开房间' }));
      } catch (_err) {}
    }
    if (remaining.length === 0) {
      await this.ctx.storage.delete('config');
    }
  }

  async webSocketError(ws: WebSocket): Promise<void> {
    await this.webSocketClose(ws);
    try {
      ws.close(1011, 'socket_error');
    } catch (_err) {}
  }
}
