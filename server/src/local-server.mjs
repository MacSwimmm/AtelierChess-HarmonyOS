/**
 * Atelier Chess 零依赖 Node.js 公网/本地联机服务端（与 Cloudflare Workers 版本 100% 协议一致）
 * - 仅使用 Node 内置 http + crypto 模块，无需任何第三方依赖，支持本机真机/模拟器端到端联调，也可直接部署到国内轻量云服务器
 * - 启动方式：node src/local-server.mjs [--port 8787] [--host 0.0.0.0]
 */
import http from 'node:http';
import crypto from 'node:crypto';
import { URL } from 'node:url';

const WS_GUID = '258EAFA5-E914-47DA-95CA-C5AB0DC85B11';
const TIME_CONTROL_INITIAL_SEC = [0, 180, 300, 600];
const ROOM_ALPHABET = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';

function generateRoomCode() {
  const bytes = crypto.randomBytes(6);
  let out = '';
  for (let i = 0; i < 6; i++) {
    out += ROOM_ALPHABET.charAt(bytes[i] % ROOM_ALPHABET.length);
  }
  return out;
}

function clampTimeIdx(raw) {
  const n = Number(raw ?? '0');
  if (!Number.isInteger(n) || n < 0 || n >= TIME_CONTROL_INITIAL_SEC.length) {
    return 0;
  }
  return n;
}

function sanitizeName(raw, fallback) {
  const clean = String(raw ?? '').replace(/[\r\n\t]/g, ' ').trim();
  if (!clean) {
    return fallback;
  }
  return clean.length > 16 ? clean.slice(0, 16) : clean;
}

/**
 * 极简 RFC6455 服务端 WebSocket 连接封装（支持完整帧掩码解包、16/64 位长度、Ping/Pong 与优雅关闭）
 */
class SimpleWsSocket {
  constructor(netSocket) {
    this.netSocket = netSocket;
    this.buffer = Buffer.alloc(0);
    this.closed = false;
    this.onMessage = null;
    this.onClose = null;

    netSocket.on('data', (chunk) => this._onData(chunk));
    netSocket.on('close', () => this._handleClosed());
    netSocket.on('error', () => this._handleClosed());
  }

  _handleClosed() {
    if (this.closed) {
      return;
    }
    this.closed = true;
    if (this.onClose) {
      this.onClose();
    }
  }

  _onData(chunk) {
    this.buffer = Buffer.concat([this.buffer, chunk]);
    while (this.buffer.length >= 2) {
      const b0 = this.buffer[0];
      const b1 = this.buffer[1];
      const opcode = b0 & 0x0F;
      const masked = (b1 & 0x80) !== 0;
      let payloadLen = b1 & 0x7F;
      let offset = 2;

      if (payloadLen === 126) {
        if (this.buffer.length < 4) return;
        payloadLen = this.buffer.readUInt16BE(2);
        offset = 4;
      } else if (payloadLen === 127) {
        if (this.buffer.length < 10) return;
        const bigLen = this.buffer.readBigUInt64BE(2);
        if (bigLen > 1048576n) {
          this.close(1009, 'message_too_large');
          return;
        }
        payloadLen = Number(bigLen);
        offset = 10;
      }

      const maskLen = masked ? 4 : 0;
      if (this.buffer.length < offset + maskLen + payloadLen) {
        return;
      }

      const maskKey = masked ? this.buffer.subarray(offset, offset + 4) : null;
      offset += maskLen;
      const payload = Buffer.from(this.buffer.subarray(offset, offset + payloadLen));
      this.buffer = this.buffer.subarray(offset + payloadLen);

      if (maskKey) {
        for (let i = 0; i < payload.length; i++) {
          payload[i] ^= maskKey[i & 3];
        }
      }

      if (opcode === 0x08) {
        this.close(1000, 'client_close');
        return;
      }
      if (opcode === 0x09) {
        this._sendRawFrame(0x0A, payload);
        continue;
      }
      if (opcode === 0x01 && this.onMessage) {
        this.onMessage(payload.toString('utf8'));
      }
    }
  }

  _sendRawFrame(opcode, payloadBuf) {
    if (this.closed || this.netSocket.destroyed) {
      return;
    }
    const len = payloadBuf.length;
    let header;
    if (len < 126) {
      header = Buffer.from([0x80 | opcode, len]);
    } else if (len < 65536) {
      header = Buffer.alloc(4);
      header[0] = 0x80 | opcode;
      header[1] = 126;
      header.writeUInt16BE(len, 2);
    } else {
      header = Buffer.alloc(10);
      header[0] = 0x80 | opcode;
      header[1] = 127;
      header.writeBigUInt64BE(BigInt(len), 2);
    }
    try {
      this.netSocket.write(Buffer.concat([header, payloadBuf]));
    } catch (_err) {
      this._handleClosed();
    }
  }

  sendJson(obj) {
    this.sendText(JSON.stringify(obj));
  }

  sendText(text) {
    this._sendRawFrame(0x01, Buffer.from(text, 'utf8'));
  }

  close(code = 1000, reason = '') {
    if (this.closed) {
      return;
    }
    const reasonBuf = Buffer.from(reason, 'utf8');
    const payload = Buffer.alloc(2 + reasonBuf.length);
    payload.writeUInt16BE(code, 0);
    reasonBuf.copy(payload, 2);
    this._sendRawFrame(0x08, payload);
    this.closed = true;
    try {
      this.netSocket.end();
    } catch (_err) {}
    if (this.onClose) {
      this.onClose();
    }
  }
}

export function createAtelierOnlineServer() {
  /** @type {Map<string, { config: any, peers: Array<{ ws: SimpleWsSocket, seat: string, userId: string, name: string, color: string }> }>} */
  const rooms = new Map();
  /** @type {Array<{ ws: SimpleWsSocket, userId: string, name: string, timeControlIdx: number, joinedAtMs: number }>} */
  const matchQueue = [];

  function upgradeToWs(req, netSocket, head) {
    const key = req.headers['sec-websocket-key'];
    if (!key) {
      netSocket.write('HTTP/1.1 400 Bad Request\r\n\r\n');
      netSocket.destroy();
      return null;
    }
    const accept = crypto.createHash('sha1').update(key + WS_GUID).digest('base64');
    netSocket.write(
      'HTTP/1.1 101 Switching Protocols\r\n' +
      'Upgrade: websocket\r\n' +
      'Connection: Upgrade\r\n' +
      `Sec-WebSocket-Accept: ${accept}\r\n\r\n`
    );
    const ws = new SimpleWsSocket(netSocket);
    if (head && head.length > 0) {
      ws._onData(head);
    }
    return ws;
  }

  function handleMatchWs(ws, url) {
    const userId = (url.searchParams.get('userId') ?? '').trim() || `anon_${generateRoomCode()}`;
    const name = sanitizeName(url.searchParams.get('name'), '格弈棋手');
    const timeControlIdx = clampTimeIdx(url.searchParams.get('timeControlIdx'));

    // 清理已断开条目
    for (let i = matchQueue.length - 1; i >= 0; i--) {
      if (matchQueue[i].ws.closed) {
        matchQueue.splice(i, 1);
      }
    }

    const peerIdx = matchQueue.findIndex(
      (item) => item.timeControlIdx === timeControlIdx && item.userId !== userId
    );

    if (peerIdx >= 0) {
      const peer = matchQueue.splice(peerIdx, 1)[0];
      const roomId = generateRoomCode();
      const hostColor = (Date.now() % 2 === 0) ? 'w' : 'b';

      peer.ws.sendJson({
        t: 'matched',
        roomId,
        seat: 'host',
        hostColor,
        timeControlIdx,
        opponentName: name
      });
      ws.sendJson({
        t: 'matched',
        roomId,
        seat: 'guest',
        hostColor,
        timeControlIdx,
        opponentName: peer.name
      });
      peer.ws.close(1000, 'matched');
      ws.close(1000, 'matched');
      return;
    }

    const entry = { ws, userId, name, timeControlIdx, joinedAtMs: Date.now() };
    matchQueue.push(entry);
    const waitingCount = matchQueue.filter((i) => i.timeControlIdx === timeControlIdx).length;
    ws.sendJson({ t: 'match_waiting', timeControlIdx, waitingCount });

    ws.onMessage = (text) => {
      try {
        const msg = JSON.parse(text);
        if (msg.t === 'ping') {
          ws.sendJson({ t: 'pong', ts: typeof msg.ts === 'number' ? msg.ts : Date.now() });
        } else if (msg.t === 'cancel_match') {
          ws.close(1000, 'cancelled');
        }
      } catch (_err) {}
    };

    ws.onClose = () => {
      const idx = matchQueue.indexOf(entry);
      if (idx >= 0) {
        matchQueue.splice(idx, 1);
      }
    };
  }

  function handleRoomWs(ws, url) {
    const action = url.searchParams.get('action') ?? 'create';
    let roomId = (url.searchParams.get('code') ?? '').toUpperCase().replace(/[^A-Z0-9]/g, '');
    if (action === 'create' && roomId.length !== 6) {
      roomId = generateRoomCode();
    }
    if (roomId.length !== 6) {
      ws.sendJson({ t: 'error', reason: '无效的 6 位房间码' });
      ws.close(4000, 'invalid_code');
      return;
    }

    const userId = (url.searchParams.get('userId') ?? '').trim() || `u_${generateRoomCode()}`;
    const name = sanitizeName(url.searchParams.get('name'), '格弈棋手');
    const reqHostColor = url.searchParams.get('hostColor') === 'b' ? 'b' : 'w';
    const reqTimeIdx = clampTimeIdx(url.searchParams.get('timeControlIdx'));
    const reqSeat = url.searchParams.get('seat') === 'guest' ? 'guest' : 'host';

    let room = rooms.get(roomId);
    if (action === 'join' && (!room || room.peers.length === 0)) {
      ws.sendJson({ t: 'error', reason: `房间 #${roomId} 不存在或已关闭` });
      ws.close(4004, 'room_not_found');
      return;
    }
    if (room && room.peers.length >= 2) {
      ws.sendJson({ t: 'error', reason: `房间 #${roomId} 已满，正在对局中` });
      ws.close(4009, 'room_full');
      return;
    }

    if (action === 'create' || (action === 'match_join' && !room)) {
      room = {
        config: {
          roomId,
          hostColor: reqHostColor,
          timeControlIdx: reqTimeIdx,
          mode: action === 'match_join' ? 'match' : 'friend',
          started: false
        },
        peers: []
      };
      rooms.set(roomId, room);
    }

    const seat = action === 'create' ? 'host' : (action === 'join' ? 'guest' : reqSeat);
    const color = seat === 'host'
      ? room.config.hostColor
      : (room.config.hostColor === 'w' ? 'b' : 'w');
    const peerObj = { ws, seat, userId, name, color };
    room.peers.push(peerObj);

    ws.onMessage = (text) => {
      let msg;
      try {
        msg = JSON.parse(text);
      } catch (_err) {
        return;
      }
      if (msg.t === 'ping') {
        ws.sendJson({ t: 'pong', ts: typeof msg.ts === 'number' ? msg.ts : Date.now() });
        return;
      }
      if (msg.t === 'rematch_reply' && msg.accepted === true && (msg.hostColor === 'w' || msg.hostColor === 'b')) {
        room.config.hostColor = msg.hostColor;
      }
      for (const other of room.peers) {
        if (other.ws !== ws) {
          other.ws.sendText(text);
        }
      }
      if (msg.t === 'leave') {
        ws.close(1000, 'leave');
      }
    };

    ws.onClose = () => {
      const idx = room.peers.indexOf(peerObj);
      if (idx >= 0) {
        room.peers.splice(idx, 1);
      }
      for (const other of room.peers) {
        other.ws.sendJson({ t: 'leave', reason: '对手已离开房间' });
      }
      if (room.peers.length === 0) {
        rooms.delete(roomId);
      }
    };

    if (room.peers.length === 1) {
      ws.sendJson({
        t: 'room_created',
        roomId: room.config.roomId,
        hostColor: room.config.hostColor,
        timeControlIdx: room.config.timeControlIdx,
        mode: room.config.mode
      });
    } else if (room.peers.length === 2) {
      room.config.started = true;
      let hostPeer = room.peers[0];
      let guestPeer = room.peers[1];
      if (hostPeer.seat === 'guest' && guestPeer.seat === 'host') {
        hostPeer = room.peers[1];
        guestPeer = room.peers[0];
      }
      const initMs = TIME_CONTROL_INITIAL_SEC[room.config.timeControlIdx] * 1000;
      const startPayload = {
        t: 'start',
        v: 1,
        roomId: room.config.roomId,
        mode: room.config.mode,
        hostName: hostPeer.name,
        guestName: guestPeer.name,
        hostColor: room.config.hostColor,
        timeControlIdx: room.config.timeControlIdx,
        whiteTimeMs: initMs,
        blackTimeMs: initMs
      };
      hostPeer.ws.sendJson(startPayload);
      guestPeer.ws.sendJson(startPayload);
    }
  }

  const server = http.createServer((req, res) => {
    const url = new URL(req.url ?? '/', 'http://localhost');
    const headers = {
      'Content-Type': 'application/json; charset=utf-8',
      'Access-Control-Allow-Origin': '*'
    };
    if (url.pathname === '/' || url.pathname === '/health') {
      res.writeHead(200, headers);
      res.end(JSON.stringify({
        ok: true,
        service: 'atelier-chess-online',
        version: 1,
        runtime: 'node-local',
        activeRooms: rooms.size,
        waitingPlayers: matchQueue.length
      }));
      return;
    }
    res.writeHead(404, headers);
    res.end(JSON.stringify({ ok: false, error: 'Not Found' }));
  });

  server.on('upgrade', (req, netSocket, head) => {
    const url = new URL(req.url ?? '/', 'http://localhost');
    if (url.pathname !== '/ws/room' && url.pathname !== '/ws/match') {
      netSocket.write('HTTP/1.1 404 Not Found\r\n\r\n');
      netSocket.destroy();
      return;
    }
    const ws = upgradeToWs(req, netSocket, head);
    if (!ws) {
      return;
    }
    if (url.pathname === '/ws/match') {
      handleMatchWs(ws, url);
    } else {
      handleRoomWs(ws, url);
    }
  });

  return server;
}

// 直接作为命令行运行入口
const isMain = process.argv[1] && import.meta.url.endsWith(process.argv[1].replace(/\\/g, '/').split('/').pop());
if (isMain) {
  let port = Number(process.env.PORT ?? 8787);
  let host = process.env.HOST ?? '0.0.0.0';
  for (let i = 2; i < process.argv.length; i++) {
    if (process.argv[i] === '--port' && process.argv[i + 1]) {
      port = Number(process.argv[++i]);
    } else if (process.argv[i] === '--host' && process.argv[i + 1]) {
      host = process.argv[++i];
    }
  }
  const server = createAtelierOnlineServer();
  server.listen(port, host, () => {
    console.log(`[Atelier Online Server] Listening on http://${host}:${port} (WS: /ws/room, /ws/match)`);
  });
}
