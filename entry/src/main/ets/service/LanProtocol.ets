/**
 * 局域网联机对弈通信协议与编解码器（纯 ArkTS，零外部依赖，可完整 Hypium 单测）
 * - 传输封装：基于 TCP 字节流的换行分隔 UTF-8 JSON（NDJSON），天然防粘包/拆包
 * - 完整支持：握手建局、走法与棋钟同步、提和/应答、认输、超时、再战换边、心跳保活与优雅离场
 * - 提供 IPv4 / 地址输入解析、局域网优选网卡地址筛选及 mDNS 服务名编解码工具
 */
import { PieceColor, TIME_CONTROL_PRESETS } from '../engine/ChessTypes';

export const LAN_PROTOCOL_VERSION: number = 1;
export const LAN_DEFAULT_PORT: number = 29876;
export const LAN_MDNS_SERVICE_TYPE: string = '_atelierchess._tcp';
export const LAN_MAX_LINE_BYTES: number = 65536;

export type LanMessageType =
  | 'hello'
  | 'start'
  | 'move'
  | 'draw_offer'
  | 'draw_reply'
  | 'resign'
  | 'timeout'
  | 'rematch_offer'
  | 'rematch_reply'
  | 'ping'
  | 'pong'
  | 'leave';

export interface LanMessage {
  t: LanMessageType;
  v?: number;
  roomId?: string;
  hostName?: string;
  guestName?: string;
  hostColor?: PieceColor;
  timeControlIdx?: number;
  uci?: string;
  ply?: number;
  fen?: string;
  whiteTimeMs?: number;
  blackTimeMs?: number;
  senderColor?: PieceColor;
  loserColor?: PieceColor;
  accepted?: boolean;
  swapColors?: boolean;
  reason?: string;
  ts?: number;
}

export interface ParsedHostPort {
  host: string;
  port: number;
}

export interface LanDiscoveredRoom {
  serviceName: string;
  roomCode: string;
  hostName: string;
  hostColor: PieceColor;
  timeControlIdx: number;
  host: string;
  port: number;
  discoveredAtMs: number;
}

export interface ParsedMdnsRoomMeta {
  roomCode: string;
  hostName: string;
  hostColor: PieceColor;
  timeControlIdx: number;
}

const VALID_MSG_TYPES: string[] = [
  'hello',
  'start',
  'move',
  'draw_offer',
  'draw_reply',
  'resign',
  'timeout',
  'rematch_offer',
  'rematch_reply',
  'ping',
  'pong',
  'leave'
];

/**
 * 清理玩家昵称：去除换行/制表符与控制字符，限制最大长度 16
 */
export function sanitizeLanNickname(raw: string, fallback: string = '格弈棋手'): string {
  const cleaned = raw.replace(/[\r\n\t|]/g, ' ').trim();
  if (cleaned.length === 0) {
    return fallback;
  }
  return cleaned.length > 16 ? cleaned.slice(0, 16) : cleaned;
}

/**
 * 生成 4 位易读大写字母数字房间短码（去除易混淆的 0/O/1/I）
 */
export function generateRoomCode(seedMs?: number): string {
  const alphabet = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
  let state = seedMs !== undefined ? Math.abs(Math.floor(seedMs)) : Date.now();
  let code = '';
  for (let i = 0; i < 4; i++) {
    const rand = Math.floor(Math.random() * alphabet.length);
    const idx = (rand + (state % alphabet.length)) % alphabet.length;
    code += alphabet.charAt(idx);
    state = Math.floor(state / 7) + 13;
  }
  return code;
}

/**
 * 纯 ArkTS UTF-8 编码（完整支持 ASCII、中文与 Emoji 代理对，不依赖平台 TextEncoder 差异）
 */
export function encodeLanUtf8(text: string): Uint8Array {
  const bytes: number[] = [];
  for (let i = 0; i < text.length; i++) {
    let cp = text.charCodeAt(i);
    if (cp >= 0xD800 && cp <= 0xDBFF && i + 1 < text.length) {
      const low = text.charCodeAt(i + 1);
      if (low >= 0xDC00 && low <= 0xDFFF) {
        cp = ((cp - 0xD800) << 10) + (low - 0xDC00) + 0x10000;
        i++;
      }
    }
    if (cp < 0x80) {
      bytes.push(cp);
    } else if (cp < 0x800) {
      bytes.push(0xC0 | (cp >> 6));
      bytes.push(0x80 | (cp & 0x3F));
    } else if (cp < 0x10000) {
      bytes.push(0xE0 | (cp >> 12));
      bytes.push(0x80 | ((cp >> 6) & 0x3F));
      bytes.push(0x80 | (cp & 0x3F));
    } else {
      bytes.push(0xF0 | (cp >> 18));
      bytes.push(0x80 | ((cp >> 12) & 0x3F));
      bytes.push(0x80 | ((cp >> 6) & 0x3F));
      bytes.push(0x80 | (cp & 0x3F));
    }
  }
  const out = new Uint8Array(bytes.length);
  for (let i = 0; i < bytes.length; i++) {
    out[i] = bytes[i];
  }
  return out;
}

/**
 * 纯 ArkTS UTF-8 解码（完整还原中文与 Emoji，遇到非法字节安全替换为 U+FFFD）
 */
export function decodeLanUtf8(bytes: Uint8Array): string {
  let out = '';
  let i = 0;
  const len = bytes.length;
  while (i < len) {
    const b0 = bytes[i];
    if (b0 < 0x80) {
      out += String.fromCharCode(b0);
      i++;
    } else if ((b0 & 0xE0) === 0xC0 && i + 1 < len) {
      const b1 = bytes[i + 1];
      if ((b1 & 0xC0) === 0x80) {
        const cp = ((b0 & 0x1F) << 6) | (b1 & 0x3F);
        out += String.fromCharCode(cp);
        i += 2;
      } else {
        out += '\uFFFD';
        i++;
      }
    } else if ((b0 & 0xF0) === 0xE0 && i + 2 < len) {
      const b1 = bytes[i + 1];
      const b2 = bytes[i + 2];
      if ((b1 & 0xC0) === 0x80 && (b2 & 0xC0) === 0x80) {
        const cp = ((b0 & 0x0F) << 12) | ((b1 & 0x3F) << 6) | (b2 & 0x3F);
        out += String.fromCharCode(cp);
        i += 3;
      } else {
        out += '\uFFFD';
        i++;
      }
    } else if ((b0 & 0xF8) === 0xF0 && i + 3 < len) {
      const b1 = bytes[i + 1];
      const b2 = bytes[i + 2];
      const b3 = bytes[i + 3];
      if ((b1 & 0xC0) === 0x80 && (b2 & 0xC0) === 0x80 && (b3 & 0xC0) === 0x80) {
        let cp = ((b0 & 0x07) << 18) | ((b1 & 0x3F) << 12) | ((b2 & 0x3F) << 6) | (b3 & 0x3F);
        cp -= 0x10000;
        out += String.fromCharCode(0xD800 + (cp >> 10), 0xDC00 + (cp & 0x3FF));
        i += 4;
      } else {
        out += '\uFFFD';
        i++;
      }
    } else {
      out += '\uFFFD';
      i++;
    }
  }
  return out;
}

/**
 * 将消息对象编码为以 `\n` 结尾的 UTF-8 ArrayBuffer 帧
 */
export function encodeLanFrame(msg: LanMessage): ArrayBuffer {
  const payload = `${JSON.stringify(msg)}\n`;
  const bytes = encodeLanUtf8(payload);
  return bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength);
}

/**
 * 解析单行 JSON 为合法的 LanMessage（字段类型严格校验，拒绝畸形包）
 */
export function parseLanMessage(line: string): LanMessage | undefined {
  const trimmed = line.trim();
  if (trimmed.length === 0 || trimmed.length > LAN_MAX_LINE_BYTES) {
    return undefined;
  }
  try {
    const parsed = JSON.parse(trimmed) as LanMessage;
    if (!parsed || typeof parsed !== 'object') {
      return undefined;
    }
    if (typeof parsed.t !== 'string' || !VALID_MSG_TYPES.includes(parsed.t)) {
      return undefined;
    }
    if (parsed.hostColor !== undefined && parsed.hostColor !== 'w' && parsed.hostColor !== 'b') {
      return undefined;
    }
    if (parsed.senderColor !== undefined && parsed.senderColor !== 'w' && parsed.senderColor !== 'b') {
      return undefined;
    }
    if (parsed.loserColor !== undefined && parsed.loserColor !== 'w' && parsed.loserColor !== 'b') {
      return undefined;
    }
    if (parsed.timeControlIdx !== undefined) {
      if (
        typeof parsed.timeControlIdx !== 'number' ||
        !Number.isFinite(parsed.timeControlIdx) ||
        parsed.timeControlIdx < 0 ||
        parsed.timeControlIdx >= TIME_CONTROL_PRESETS.length
      ) {
        parsed.timeControlIdx = 0;
      } else {
        parsed.timeControlIdx = Math.floor(parsed.timeControlIdx);
      }
    }
    return parsed;
  } catch (_err) {
    return undefined;
  }
}

/**
 * 基于字节缓冲的 TCP 拆包 / 粘包行解码器
 * 在字节层按 0x0A ('\n') 切分后再做 UTF-8 解码，彻底避免多字节中文字符在 TCP 分片边界被撕裂！
 */
export class LanLineBuffer {
  private pending: number[] = [];

  pushChunk(buffer: ArrayBuffer): string[] {
    const view = new Uint8Array(buffer);
    const lines: string[] = [];
    for (let i = 0; i < view.length; i++) {
      const b = view[i];
      if (b === 0x0A) {
        if (this.pending.length > 0 && this.pending[this.pending.length - 1] === 0x0D) {
          this.pending.pop();
        }
        if (this.pending.length > 0) {
          const lineBytes = new Uint8Array(this.pending.length);
          for (let j = 0; j < this.pending.length; j++) {
            lineBytes[j] = this.pending[j];
          }
          lines.push(decodeLanUtf8(lineBytes));
          this.pending = [];
        }
      } else {
        if (this.pending.length < LAN_MAX_LINE_BYTES) {
          this.pending.push(b);
        } else {
          // 超过单行上限，清空异常缓冲防内存泄漏
          this.pending = [];
        }
      }
    }
    return lines;
  }

  reset(): void {
    this.pending = [];
  }

  getPendingByteCount(): number {
    return this.pending.length;
  }
}

/**
 * 校验是否为合法 IPv4 地址
 */
export function isValidIpv4(ip: string): boolean {
  const parts = ip.split('.');
  if (parts.length !== 4) {
    return false;
  }
  for (let i = 0; i < 4; i++) {
    const seg = parts[i];
    if (seg.length === 0 || seg.length > 3 || !/^\d+$/.test(seg)) {
      return false;
    }
    const val = Number(seg);
    if (!Number.isInteger(val) || val < 0 || val > 255) {
      return false;
    }
  }
  return true;
}

/**
 * 判断 IPv4 是否为 RFC1918 局域网私有地址（192.168.x.x / 10.x.x.x / 172.16-31.x.x）
 */
export function isPrivateLanIpv4(ip: string): boolean {
  if (!isValidIpv4(ip)) {
    return false;
  }
  const parts = ip.split('.').map((s: string) => Number(s));
  if (parts[0] === 192 && parts[1] === 168) {
    return true;
  }
  if (parts[0] === 10) {
    return true;
  }
  if (parts[0] === 172 && parts[1] >= 16 && parts[1] <= 31) {
    return true;
  }
  return false;
}

/**
 * 从设备多个网卡地址中挑选最适合局域网直连的 IPv4
 * 优先级：192.168.x.x > 10.x.x.x > 172.16-31.x.x > 其他非回环/非链路本地 IPv4
 */
export function pickPreferredLanIpv4(candidates: string[]): string {
  let bestIp = '';
  let bestScore = -1;
  for (let i = 0; i < candidates.length; i++) {
    const ip = candidates[i].trim();
    if (!isValidIpv4(ip)) {
      continue;
    }
    if (ip === '0.0.0.0' || ip.startsWith('127.') || ip.startsWith('169.254.')) {
      continue;
    }
    let score = 1;
    if (ip.startsWith('192.168.')) {
      score = 4;
    } else if (ip.startsWith('10.')) {
      score = 3;
    } else if (isPrivateLanIpv4(ip)) {
      score = 2;
    }
    if (score > bestScore) {
      bestScore = score;
      bestIp = ip;
    }
  }
  return bestIp;
}

/**
 * 解析用户输入的地址字符串：支持 "192.168.1.8"、"192.168.1.8:29876"、"127.0.0.1:29877" 或 "localhost:29876"
 * 同时自动兼容中文全角冒号 "：" 与前后空格
 */
export function parseHostPortInput(raw: string, defaultPort: number = LAN_DEFAULT_PORT): ParsedHostPort | undefined {
  const normalized = raw.trim().replace(/：/g, ':').replace(/^tcp:\/\//i, '');
  if (normalized.length === 0) {
    return undefined;
  }
  let host = normalized;
  let port = defaultPort;
  const colonIdx = normalized.lastIndexOf(':');
  if (colonIdx >= 0) {
    host = normalized.slice(0, colonIdx).trim();
    const portStr = normalized.slice(colonIdx + 1).trim();
    if (!/^\d+$/.test(portStr)) {
      return undefined;
    }
    const parsedPort = Number(portStr);
    if (!Number.isInteger(parsedPort) || parsedPort < 1 || parsedPort > 65535) {
      return undefined;
    }
    port = parsedPort;
  }
  if (host.length === 0) {
    return undefined;
  }
  const isLocalhost = host.toLowerCase() === 'localhost';
  const isHostname = /^[a-zA-Z0-9.-]+$/.test(host) && host.indexOf('.') > 0;
  if (!isValidIpv4(host) && !isLocalhost && !isHostname) {
    return undefined;
  }
  return {
    host: isLocalhost ? '127.0.0.1' : host,
    port: port
  };
}

/**
 * 构造 mDNS 广播服务名（ASCII 兼容编码，避免部分路由器对中文 TXT/SRV 记录截断）
 * 格式：AC-<ROOMCODE>-<w|b>-<timeIdx>
 */
export function buildMdnsServiceName(roomCode: string, hostColor: PieceColor, timeControlIdx: number): string {
  const safeCode = roomCode.replace(/[^A-Za-z0-9]/g, '').slice(0, 6) || 'ROOM';
  const safeTime = Math.max(0, Math.min(TIME_CONTROL_PRESETS.length - 1, Math.floor(timeControlIdx)));
  return `AC-${safeCode}-${hostColor}-${safeTime}`;
}

/**
 * 从 mDNS 服务名及可选属性中解析房间元信息
 */
export function parseMdnsRoomMeta(serviceName: string, hostNameAttr?: string): ParsedMdnsRoomMeta {
  const m = /^AC-([A-Za-z0-9]{2,8})-([wb])-(\d+)$/.exec(serviceName.trim());
  const roomCode = m ? m[1] : serviceName.slice(0, 8);
  const hostColor: PieceColor = (m && m[2] === 'b') ? 'b' : 'w';
  let timeControlIdx = m ? Number(m[3]) : 0;
  if (!Number.isInteger(timeControlIdx) || timeControlIdx < 0 || timeControlIdx >= TIME_CONTROL_PRESETS.length) {
    timeControlIdx = 0;
  }
  const fallbackName = `房主 ${roomCode}`;
  const hostName = hostNameAttr && hostNameAttr.trim().length > 0
    ? sanitizeLanNickname(hostNameAttr, fallbackName)
    : fallbackName;
  return {
    roomCode: roomCode,
    hostName: hostName,
    hostColor: hostColor,
    timeControlIdx: timeControlIdx
  };
}
