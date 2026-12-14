/**
 * Atelier Chess 公网在线联机协议与地址/房间码工具（纯 ArkTS，完整支持 Hypium 单测）
 * - 支持 Cloudflare Workers (https/wss) 与本地/自建 Node.js (http/ws) 双环境无缝切换
 * - 支持 6 位好友房间码标准化，且可从微信/QQ 粘贴的整段邀请口令中自动提取 6 位房间码
 */
import { PieceColor, TIME_CONTROL_PRESETS } from '../engine/ChessTypes';

export const ONLINE_PROTOCOL_VERSION: number = 1;
export const ONLINE_ROOM_CODE_LEN: number = 6;

export type OnlineMessageType =
  | 'room_created'
  | 'match_waiting'
  | 'matched'
  | 'start'
  | 'move'
  | 'draw_offer'
  | 'draw_reply'
  | 'resign'
  | 'timeout'
  | 'rematch_offer'
  | 'rematch_reply'
  | 'peer_offline'
  | 'peer_reconnected'
  | 'resync'
  | 'ping'
  | 'pong'
  | 'cancel_match'
  | 'leave'
  | 'error';

export interface OnlineMessage {
  t: OnlineMessageType;
  v?: number;
  roomId?: string;
  mode?: string;
  seat?: string;
  hostName?: string;
  guestName?: string;
  opponentName?: string;
  hostColor?: PieceColor;
  timeControlIdx?: number;
  waitingCount?: number;
  uci?: string;
  uciHistory?: string[];
  ply?: number;
  fen?: string;
  whiteTimeMs?: number;
  blackTimeMs?: number;
  senderColor?: PieceColor;
  loserColor?: PieceColor;
  accepted?: boolean;
  swapColors?: boolean;
  graceSec?: number;
  reason?: string;
  ts?: number;
}

export interface NormalizedServerEndpoints {
  httpBase: string;
  wsBase: string;
  displayHost: string;
}

const VALID_ONLINE_TYPES: string[] = [
  'room_created',
  'match_waiting',
  'matched',
  'start',
  'move',
  'draw_offer',
  'draw_reply',
  'resign',
  'timeout',
  'rematch_offer',
  'rematch_reply',
  'peer_offline',
  'peer_reconnected',
  'resync',
  'ping',
  'pong',
  'cancel_match',
  'leave',
  'error'
];

/**
 * 规范化用户输入的公网/本地服务器地址
 * 支持：
 * - "https://atelier-chess.xxx.workers.dev"
 * - "wss://atelier-chess.xxx.workers.dev"
 * - "http://192.168.1.8:8787"
 * - "127.0.0.1:8787"（自动补 ws:// / http://）
 * - "atelier-chess.xxx.workers.dev"（自动补 wss:// / https://）
 */
export function normalizeOnlineServerUrl(raw: string): NormalizedServerEndpoints | undefined {
  let trimmed = raw.trim().replace(/：/g, ':').replace(/。/g, '.').replace(/\/+$/, '');
  if (trimmed.length === 0) {
    return undefined;
  }

  let isSecure = true;
  let hostPart = trimmed;

  if (/^https:\/\//i.test(trimmed)) {
    isSecure = true;
    hostPart = trimmed.slice(8);
  } else if (/^wss:\/\//i.test(trimmed)) {
    isSecure = true;
    hostPart = trimmed.slice(6);
  } else if (/^http:\/\//i.test(trimmed)) {
    isSecure = false;
    hostPart = trimmed.slice(7);
  } else if (/^ws:\/\//i.test(trimmed)) {
    isSecure = false;
    hostPart = trimmed.slice(5);
  } else {
    // 未显式指定协议：纯 IPv4 或 localhost 默认明文 http/ws，公网域名默认 https/wss
    const hostOnly = trimmed.split('/')[0].split(':')[0].toLowerCase();
    const isLocalOrIp = hostOnly === 'localhost' || /^\d{1,3}(\.\d{1,3}){3}$/.test(hostOnly);
    isSecure = !isLocalOrIp;
    hostPart = trimmed;
  }

  // 去掉误粘贴的路径后缀（如 /health 或 /ws/room）
  const slashIdx = hostPart.indexOf('/');
  if (slashIdx >= 0) {
    hostPart = hostPart.slice(0, slashIdx);
  }
  hostPart = hostPart.trim();
  if (hostPart.length === 0 || /\s/.test(hostPart)) {
    return undefined;
  }

  // 基础合法性校验
  const colonIdx = hostPart.lastIndexOf(':');
  let pureHost = hostPart;
  if (colonIdx >= 0) {
    pureHost = hostPart.slice(0, colonIdx);
    const portStr = hostPart.slice(colonIdx + 1);
    if (!/^\d+$/.test(portStr)) {
      return undefined;
    }
    const portNum = Number(portStr);
    if (!Number.isInteger(portNum) || portNum < 1 || portNum > 65535) {
      return undefined;
    }
  }
  if (!/^[a-zA-Z0-9.-]+$/.test(pureHost) || (pureHost.toLowerCase() !== 'localhost' && pureHost.indexOf('.') <= 0)) {
    return undefined;
  }

  const httpProto = isSecure ? 'https' : 'http';
  const wsProto = isSecure ? 'wss' : 'ws';
  return {
    httpBase: `${httpProto}://${hostPart}`,
    wsBase: `${wsProto}://${hostPart}`,
    displayHost: hostPart
  };
}

/**
 * 标准化 6 位好友房间码；同时支持从微信/QQ 粘贴的完整邀请文本中智能提取 6 位房间码
 * 例："来格弈跟我下一局！房间码：#K7M9P2" -> "K7M9P2"
 */
export function extractOnlineRoomCode(raw: string): string {
  const upper = raw.toUpperCase();
  // 先匹配带 # 或“房间码”后的 6 位码（兼容 "房间码：#K7M9P2"、"房间码：# K7M9P2"、"房间码：K7M-9P2"）
  const labeled = /(?:房间码|ROOM|CODE|#)\s*[:：#\s]*([A-Z0-9]{3}[\s\-_]?[A-Z0-9]{3})/.exec(upper);
  if (labeled && labeled[1]) {
    const cleaned = labeled[1].replace(/[\s\-_]/g, '');
    if (/^[A-Z0-9]{6}$/.test(cleaned)) {
      return cleaned;
    }
  }
  // 去掉空格、横线与 # 后若恰好 6 位直接返回
  const compact = upper.replace(/[\s\-_#]/g, '');
  if (/^[A-Z0-9]{6}$/.test(compact)) {
    return compact;
  }
  // 兜底：在文本中查找独立的 6 位字母数字组合（至少包含 1 个数字，避免误命中英文单词如 CHESSX）
  const regex = /\b([A-Z0-9]{6})\b/g;
  let m: RegExpExecArray | null = regex.exec(upper);
  while (m !== null) {
    if (/\d/.test(m[1])) {
      return m[1];
    }
    m = regex.exec(upper);
  }
  return '';
}

/**
 * 生成一键复制给微信/QQ 好友的邀请口令文本
 */
export function buildFriendInviteText(roomCode: string, hostName: string, timeControlIdx: number): string {
  const safeIdx = Math.max(0, Math.min(TIME_CONTROL_PRESETS.length - 1, Math.floor(timeControlIdx)));
  const tcLabel = TIME_CONTROL_PRESETS[safeIdx].label;
  return `【Atelier Chess · 格弈】${hostName} 邀请你来一局国际象棋（${tcLabel}），房间码：#${roomCode}（复制整段即可在「在线联机 → 输码加入」自动识别）`;
}

/**
 * 构造房间与匹配 WebSocket URL
 */
export function buildRoomWsUrl(
  wsBase: string,
  action: 'create' | 'join' | 'match_join' | 'reconnect',
  userId: string,
  nickname: string,
  roomCode: string,
  hostColor: PieceColor,
  timeControlIdx: number,
  seat: 'host' | 'guest' = 'host'
): string {
  const params: string[] = [
    `action=${encodeURIComponent(action)}`,
    `userId=${encodeURIComponent(userId)}`,
    `name=${encodeURIComponent(nickname)}`,
    `hostColor=${hostColor}`,
    `timeControlIdx=${Math.max(0, Math.min(TIME_CONTROL_PRESETS.length - 1, Math.floor(timeControlIdx)))}`,
    `seat=${seat}`
  ];
  if (roomCode.length > 0) {
    params.push(`code=${encodeURIComponent(roomCode)}`);
  }
  return `${wsBase}/ws/room?${params.join('&')}`;
}

export function buildMatchWsUrl(
  wsBase: string,
  userId: string,
  nickname: string,
  timeControlIdx: number
): string {
  const safeIdx = Math.max(0, Math.min(TIME_CONTROL_PRESETS.length - 1, Math.floor(timeControlIdx)));
  return `${wsBase}/ws/match?userId=${encodeURIComponent(userId)}&name=${encodeURIComponent(nickname)}&timeControlIdx=${safeIdx}`;
}

/**
 * 解析服务端推送的 WebSocket JSON 消息（严格字段校验）
 */
export function parseOnlineMessage(rawText: string): OnlineMessage | undefined {
  const trimmed = rawText.trim();
  if (trimmed.length === 0 || trimmed.length > 65536) {
    return undefined;
  }
  try {
    const parsed = JSON.parse(trimmed) as OnlineMessage;
    if (!parsed || typeof parsed !== 'object') {
      return undefined;
    }
    if (typeof parsed.t !== 'string' || !VALID_ONLINE_TYPES.includes(parsed.t)) {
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
