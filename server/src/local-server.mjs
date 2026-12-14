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
const ROOM_DIGITS = '23456789';
const ROOM_LETTERS = 'ABCDEFGHJKLMNPQRSTUVWXYZ';
const MATCH_STALE_MS = 25000;
const DEFAULT_RECONNECT_GRACE_MS = 25000;
const MAX_WS_PAYLOAD_BYTES = 8192;
const RATE_LIMIT_WINDOW_MS = 5000;
const RATE_LIMIT_MAX_MSGS = 60;
const ALLOWED_RELAY_TYPES = new Set([
  'move',
  'draw_offer',
  'draw_reply',
  'resign',
  'timeout',
  'rematch_offer',
  'rematch_reply',
  'leave'
]);

function generateRoomCode() {
  const bytes = crypto.randomBytes(8);
  const chars = [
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

function randomHostColor() {
  return (crypto.randomBytes(1)[0] & 1) === 0 ? 'w' : 'b';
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
 * 极简 RFC6455 服务端 WebSocket 连接封装（支持完整帧掩码解包、分片帧重组、16/64 位长度、Ping/Pong 与优雅关闭）
 */
class SimpleWsSocket {
  constructor(netSocket) {
    this.netSocket = netSocket;
    this.buffer = Buffer.alloc(0);
    this.fragChunks = [];
    this.fragTotalBytes = 0;
    this.fragOpcode = 0;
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
    this.fragChunks = [];
    this.fragTotalBytes = 0;
    if (this.onClose) {
      this.onClose();
    }
  }

  _onData(chunk) {
    this.buffer = Buffer.concat([this.buffer, chunk]);
    while (this.buffer.length >= 2) {
      const b0 = this.buffer[0];
      const b1 = this.buffer[1];
      const fin = (b0 & 0x80) !== 0;
      const opcode = b0 & 0x0F;
      const masked = (b1 & 0x80) !== 0;
      let payloadLen = b1 & 0x7F;
      let offset = 2;

      if (payloadLen === 126) {
        if (this.buffer.length < 4) return;
        payloadLen = this.buffer.readUInt16BE(2);
        if (payloadLen > MAX_WS_PAYLOAD_BYTES) {
          this.close(1009, 'message_too_large');
          return;
        }
        offset = 4;
      } else if (payloadLen === 127) {
        if (this.buffer.length < 10) return;
        const bigLen = this.buffer.readBigUInt64BE(2);
        if (bigLen > BigInt(MAX_WS_PAYLOAD_BYTES)) {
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
      if (opcode === 0x0A) {
        continue;
      }

      if (opcode === 0x01 || opcode === 0x02) {
        if (fin) {
          this.fragChunks = [];
          this.fragTotalBytes = 0;
          this.fragOpcode = 0;
          if (opcode === 0x01 && this.onMessage) {
            this.onMessage(payload.toString('utf8'));
          }
        } else {
          this.fragOpcode = opcode;
          this.fragChunks = [payload];
          this.fragTotalBytes = payload.length;
        }
      } else if (opcode === 0x00 && this.fragOpcode !== 0) {
        this.fragTotalBytes += payload.length;
        if (this.fragTotalBytes > MAX_WS_PAYLOAD_BYTES) {
          this.close(1009, 'message_too_large');
          return;
        }
        this.fragChunks.push(payload);
        if (fin) {
          const full = Buffer.concat(this.fragChunks);
          const origOpcode = this.fragOpcode;
          this.fragChunks = [];
          this.fragTotalBytes = 0;
          this.fragOpcode = 0;
          if (origOpcode === 0x01 && this.onMessage) {
            this.onMessage(full.toString('utf8'));
          }
        }
      }
    }
  }

  _sendRawFrame(opcode, payloadBuf) {
    if (this.closed || this.netSocket.destroyed) {
      return false;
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
      return true;
    } catch (_err) {
      this._handleClosed();
      return false;
    }
  }

  sendJson(obj) {
    return this.sendText(JSON.stringify(obj));
  }

  sendText(text) {
    return this._sendRawFrame(0x01, Buffer.from(text, 'utf8'));
  }

  close(code = 1000, reason = '') {
    if (this.closed) {
      return;
    }
    let reasonBuf = Buffer.from(String(reason ?? ''), 'utf8');
    if (reasonBuf.length > 123) {
      reasonBuf = reasonBuf.subarray(0, 123);
    }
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

  closeAfterFlush(code = 1000, reason = '', delayMs = 120) {
    setTimeout(() => {
      this.close(code, reason);
    }, delayMs);
  }
}

export function createAtelierOnlineServer(options = {}) {
  const reconnectGraceMs = typeof options.reconnectGraceMs === 'number' && options.reconnectGraceMs > 0
    ? options.reconnectGraceMs
    : DEFAULT_RECONNECT_GRACE_MS;
  /** @type {Map<string, { config: any, peers: Array<{ ws: SimpleWsSocket, seat: string, userId: string, name: string, color: string, leaveNotified: boolean, replaced: boolean, rateWindowStartMs: number, rateCount: number }>, graceTimer: any }>} */
  const rooms = new Map();
  /** @type {Array<{ ws: SimpleWsSocket, userId: string, name: string, timeControlIdx: number, joinedAtMs: number, lastSeenMs: number }>} */
  const matchQueue = [];

  function clearRoomGraceTimer(room) {
    if (room && room.graceTimer) {
      clearTimeout(room.graceTimer);
      room.graceTimer = null;
    }
  }

  function generateUniqueRoomCode() {
    for (let i = 0; i < 16; i++) {
      const candidate = generateRoomCode();
      if (!rooms.has(candidate)) {
        return candidate;
      }
    }
    return generateRoomCode();
  }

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
    const now = Date.now();

    // 清理已断开、超时无心跳或同 userId 重复排队的陈旧条目
    for (let i = matchQueue.length - 1; i >= 0; i--) {
      const item = matchQueue[i];
      if (item.ws.closed || (now - item.lastSeenMs > MATCH_STALE_MS) || item.userId === userId) {
        matchQueue.splice(i, 1);
        if (!item.ws.closed) {
          item.ws.close(1000, item.userId === userId ? 'replaced' : 'stale_timeout');
        }
      }
    }

    // 逐一寻找健康可写的同档位对手，避免把活人匹配给死连接
    while (true) {
      const peerIdx = matchQueue.findIndex(
        (item) => item.timeControlIdx === timeControlIdx && item.userId !== userId
      );
      if (peerIdx < 0) {
        break;
      }
      const peer = matchQueue.splice(peerIdx, 1)[0];
      const roomId = generateUniqueRoomCode();
      const hostColor = randomHostColor();

      const peerSent = peer.ws.sendJson({
        t: 'matched',
        roomId,
        seat: 'host',
        hostColor,
        timeControlIdx,
        opponentName: name
      });
      if (!peerSent) {
        peer.ws.close(1011, 'peer_send_failed');
        continue;
      }

      ws.sendJson({
        t: 'matched',
        roomId,
        seat: 'guest',
        hostColor,
        timeControlIdx,
        opponentName: peer.name
      });
      peer.ws.closeAfterFlush(1000, 'matched');
      ws.closeAfterFlush(1000, 'matched');
      return;
    }

    const entry = { ws, userId, name, timeControlIdx, joinedAtMs: now, lastSeenMs: now };
    matchQueue.push(entry);
    const waitingCount = matchQueue.filter((i) => i.timeControlIdx === timeControlIdx).length;
    ws.sendJson({ t: 'match_waiting', timeControlIdx, waitingCount });

    ws.onMessage = (text) => {
      entry.lastSeenMs = Date.now();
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
      roomId = generateUniqueRoomCode();
    }
    if (roomId.length !== 6) {
      ws.sendJson({ t: 'error', reason: '无效的 6 位房间码' });
      ws.closeAfterFlush(4000, 'invalid_code');
      return;
    }

    const userId = (url.searchParams.get('userId') ?? '').trim() || `u_${generateRoomCode()}`;
    const name = sanitizeName(url.searchParams.get('name'), '格弈棋手');
    const reqHostColor = url.searchParams.get('hostColor') === 'b' ? 'b' : 'w';
    const reqTimeIdx = clampTimeIdx(url.searchParams.get('timeControlIdx'));
    const reqSeat = url.searchParams.get('seat') === 'guest' ? 'guest' : 'host';

    let room = rooms.get(roomId);

    const attachPeerHandlers = (targetRoom, peerObj) => {
      peerObj.ws.onMessage = (text) => {
        if (text.length > MAX_WS_PAYLOAD_BYTES) {
          peerObj.ws.close(1009, 'message_too_large');
          return;
        }
        const now = Date.now();
        if (now - peerObj.rateWindowStartMs > RATE_LIMIT_WINDOW_MS) {
          peerObj.rateWindowStartMs = now;
          peerObj.rateCount = 1;
        } else {
          peerObj.rateCount++;
        }
        if (peerObj.rateCount > RATE_LIMIT_MAX_MSGS) {
          peerObj.ws.sendJson({ t: 'error', reason: '操作过于频繁，请稍后重试' });
          peerObj.ws.closeAfterFlush(1008, 'rate_limited');
          return;
        }

        let msg;
        try {
          msg = JSON.parse(text);
        } catch (_err) {
          return;
        }
        if (!msg || typeof msg !== 'object' || typeof msg.t !== 'string') {
          return;
        }
        if (msg.t === 'ping') {
          peerObj.ws.sendJson({ t: 'pong', ts: typeof msg.ts === 'number' ? msg.ts : Date.now() });
          return;
        }
        if (!ALLOWED_RELAY_TYPES.has(msg.t)) {
          return;
        }
        if (msg.t === 'move') {
          const uci = typeof msg.uci === 'string' ? msg.uci.trim() : '';
          if (uci.length < 4 || uci.length > 5) {
            return;
          }
          if (targetRoom.config.started && !targetRoom.config.closed) {
            const ply = typeof msg.ply === 'number' ? msg.ply : targetRoom.config.uciHistory.length + 1;
            if (ply === targetRoom.config.uciHistory.length + 1 && targetRoom.config.uciHistory.length < 1000) {
              targetRoom.config.uciHistory.push(uci);
            }
            if (typeof msg.whiteTimeMs === 'number' && Number.isFinite(msg.whiteTimeMs) && msg.whiteTimeMs >= 0) {
              targetRoom.config.whiteTimeMs = Math.floor(msg.whiteTimeMs);
            }
            if (typeof msg.blackTimeMs === 'number' && Number.isFinite(msg.blackTimeMs) && msg.blackTimeMs >= 0) {
              targetRoom.config.blackTimeMs = Math.floor(msg.blackTimeMs);
            }
          }
        }
        if (msg.t === 'rematch_reply' && msg.accepted === true) {
          if (msg.hostColor === 'w' || msg.hostColor === 'b') {
            targetRoom.config.hostColor = msg.hostColor;
          }
          const initMs = TIME_CONTROL_INITIAL_SEC[targetRoom.config.timeControlIdx] * 1000;
          targetRoom.config.uciHistory = [];
          targetRoom.config.whiteTimeMs = typeof msg.whiteTimeMs === 'number' && msg.whiteTimeMs >= 0
            ? Math.floor(msg.whiteTimeMs) : initMs;
          targetRoom.config.blackTimeMs = typeof msg.blackTimeMs === 'number' && msg.blackTimeMs >= 0
            ? Math.floor(msg.blackTimeMs) : initMs;
          targetRoom.config.disconnectedSeat = undefined;
          targetRoom.config.disconnectDeadlineMs = undefined;
        }
        if (msg.t === 'leave') {
          peerObj.leaveNotified = true;
          targetRoom.config.started = true;
          targetRoom.config.closed = true;
          clearRoomGraceTimer(targetRoom);
        }
        for (const other of targetRoom.peers) {
          if (other.ws !== peerObj.ws) {
            other.ws.sendText(text);
          }
        }
        if (msg.t === 'leave') {
          peerObj.ws.close(1000, 'leave');
        }
      };

      peerObj.ws.onClose = () => {
        if (peerObj.replaced) {
          return;
        }
        const idx = targetRoom.peers.indexOf(peerObj);
        if (idx >= 0) {
          targetRoom.peers.splice(idx, 1);
        }
        // 对局中非主动离开：开启重连宽限期，通知对手等待重连
        if (!peerObj.leaveNotified && targetRoom.config.started && !targetRoom.config.closed) {
          clearRoomGraceTimer(targetRoom);
          targetRoom.config.disconnectedSeat = peerObj.seat;
          targetRoom.config.disconnectDeadlineMs = Date.now() + reconnectGraceMs;
          const graceSec = Math.max(1, Math.ceil(reconnectGraceMs / 1000));
          for (const other of targetRoom.peers) {
            other.ws.sendJson({
              t: 'peer_offline',
              reason: `对手网络波动，正在等待重连（${graceSec} 秒）…`,
              graceSec
            });
          }
          targetRoom.graceTimer = setTimeout(() => {
            targetRoom.graceTimer = null;
            if (targetRoom.config.closed || targetRoom.peers.length >= 2) {
              return;
            }
            targetRoom.config.closed = true;
            for (const other of targetRoom.peers) {
              other.ws.sendJson({ t: 'leave', reason: '对手断线超时，对局已中断' });
            }
            if (targetRoom.peers.length === 0) {
              rooms.delete(targetRoom.config.roomId);
            }
          }, reconnectGraceMs);
          return;
        }

        if (!peerObj.leaveNotified) {
          for (const other of targetRoom.peers) {
            other.ws.sendJson({ t: 'leave', reason: '对手已离开房间' });
          }
        }
        if (targetRoom.peers.length === 0) {
          clearRoomGraceTimer(targetRoom);
          rooms.delete(targetRoom.config.roomId);
        } else {
          targetRoom.config.started = true;
          targetRoom.config.closed = true;
        }
      };
    };

    // 断线自动重连通道（严格校验原玩家 userId 与席位）
    if (action === 'reconnect') {
      if (!room || !room.config.started || room.config.closed) {
        ws.sendJson({ t: 'error', reason: `对局房间 #${roomId} 已结束，无法重连` });
        ws.closeAfterFlush(4004, 'room_not_found');
        return;
      }
      if (room.config.disconnectDeadlineMs && Date.now() > room.config.disconnectDeadlineMs) {
        room.config.closed = true;
        ws.sendJson({ t: 'error', reason: '断线重连已超时，对局已结束' });
        ws.closeAfterFlush(4004, 'reconnect_expired');
        return;
      }
      const expectedUserId = reqSeat === 'host' ? room.config.hostUserId : room.config.guestUserId;
      if (!expectedUserId || expectedUserId !== userId) {
        ws.sendJson({ t: 'error', reason: '重连身份校验失败，无法恢复该席位' });
        ws.closeAfterFlush(4011, 'duplicate_seat');
        return;
      }

      for (let i = room.peers.length - 1; i >= 0; i--) {
        if (room.peers[i].seat === reqSeat) {
          const oldPeer = room.peers.splice(i, 1)[0];
          oldPeer.replaced = true;
          oldPeer.ws.close(1000, 'reconnected_replaced');
        }
      }

      clearRoomGraceTimer(room);
      room.config.disconnectedSeat = undefined;
      room.config.disconnectDeadlineMs = undefined;

      const seatColor = reqSeat === 'host'
        ? room.config.hostColor
        : (room.config.hostColor === 'w' ? 'b' : 'w');
      const seatName = reqSeat === 'host' ? room.config.hostName : room.config.guestName;
      const peerObj = {
        ws,
        seat: reqSeat,
        userId,
        name: seatName || name,
        color: seatColor,
        leaveNotified: false,
        replaced: false,
        rateWindowStartMs: Date.now(),
        rateCount: 0
      };
      room.peers.push(peerObj);
      attachPeerHandlers(room, peerObj);

      ws.sendJson({
        t: 'resync',
        v: 1,
        roomId: room.config.roomId,
        mode: room.config.mode,
        hostName: room.config.hostName,
        guestName: room.config.guestName,
        hostColor: room.config.hostColor,
        timeControlIdx: room.config.timeControlIdx,
        whiteTimeMs: room.config.whiteTimeMs,
        blackTimeMs: room.config.blackTimeMs,
        uciHistory: room.config.uciHistory
      });
      for (const other of room.peers) {
        if (other.ws !== ws) {
          other.ws.sendJson({ t: 'peer_reconnected', roomId: room.config.roomId });
        }
      }
      return;
    }

    if (action === 'create' && room && room.peers.length > 0) {
      ws.sendJson({ t: 'error', reason: '房间号已被占用，请重试创建' });
      ws.closeAfterFlush(4010, 'room_conflict');
      return;
    }
    if (action === 'join') {
      if (!room || room.peers.length === 0 || room.config.closed) {
        ws.sendJson({ t: 'error', reason: `房间 #${roomId} 不存在或已关闭` });
        ws.closeAfterFlush(4004, 'room_not_found');
        return;
      }
      if (room.config.started) {
        ws.sendJson({ t: 'error', reason: `房间 #${roomId} 已开始对局或已结束` });
        ws.closeAfterFlush(4009, 'room_started');
        return;
      }
    }
    if (room && room.peers.length >= 2) {
      ws.sendJson({ t: 'error', reason: `房间 #${roomId} 已满，正在对局中` });
      ws.closeAfterFlush(4009, 'room_full');
      return;
    }
    if (action === 'match_join' && room && (room.config.started || room.config.closed)) {
      ws.sendJson({ t: 'error', reason: `对局房间 #${roomId} 已失效，请重新匹配` });
      ws.closeAfterFlush(4009, 'room_started');
      return;
    }

    if (action === 'create' || (action === 'match_join' && (!room || room.peers.length === 0))) {
      const initMs = TIME_CONTROL_INITIAL_SEC[reqTimeIdx] * 1000;
      room = {
        config: {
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
        },
        peers: [],
        graceTimer: null
      };
      rooms.set(roomId, room);
    }

    const seat = action === 'create' ? 'host' : (action === 'join' ? 'guest' : reqSeat);
    if (room.peers.length === 1) {
      const existingPeer = room.peers[0];
      if (existingPeer.seat === seat || existingPeer.userId === userId) {
        ws.sendJson({ t: 'error', reason: '不能重复加入同一对局房间' });
        ws.closeAfterFlush(4011, 'duplicate_seat');
        return;
      }
    }

    const color = seat === 'host'
      ? room.config.hostColor
      : (room.config.hostColor === 'w' ? 'b' : 'w');
    const peerObj = {
      ws,
      seat,
      userId,
      name,
      color,
      leaveNotified: false,
      replaced: false,
      rateWindowStartMs: Date.now(),
      rateCount: 0
    };
    room.peers.push(peerObj);
    attachPeerHandlers(room, peerObj);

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
      room.config.closed = false;
      let hostPeer = room.peers[0];
      let guestPeer = room.peers[1];
      if (hostPeer.seat === 'guest' && guestPeer.seat === 'host') {
        hostPeer = room.peers[1];
        guestPeer = room.peers[0];
      }
      const initMs = TIME_CONTROL_INITIAL_SEC[room.config.timeControlIdx] * 1000;
      room.config.hostUserId = hostPeer.userId;
      room.config.guestUserId = guestPeer.userId;
      room.config.hostName = hostPeer.name;
      room.config.guestName = guestPeer.name;
      room.config.uciHistory = [];
      room.config.whiteTimeMs = initMs;
      room.config.blackTimeMs = initMs;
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
