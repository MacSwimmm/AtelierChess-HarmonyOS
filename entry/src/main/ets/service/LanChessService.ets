/**
 * Atelier Chess 局域网联机传输服务（HarmonyOS NEXT @kit.NetworkKit 原生实现）
 * - 零服务器 / 零登录 / 零账号门槛：同一 Wi-Fi 或手机热点下直连对弈
 * - 房主端：TCPSocketServer 监听 + mDNS 自动局域网广播（若系统或路由器禁用多播，TCP 直连仍 100% 可用）
 * - 客机端：mDNS 自动发现附近房间 + 支持手动输入 IP(:端口) 直连
 * - 通信可靠性：字节流拆粘包缓冲（LanLineBuffer）+ 5 秒心跳保活 + 15 秒断线超时检测 + 代次令牌隔离旧会话回调
 */
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { connection, mdns, socket } from '@kit.NetworkKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { PieceColor, TIME_CONTROL_PRESETS } from '../engine/ChessTypes';
import {
  buildMdnsServiceName,
  decodeLanUtf8,
  encodeLanFrame,
  encodeLanUtf8,
  generateRoomCode,
  LAN_DEFAULT_PORT,
  LAN_MDNS_SERVICE_TYPE,
  LAN_PROTOCOL_VERSION,
  LanDiscoveredRoom,
  LanLineBuffer,
  LanMessage,
  parseLanMessage,
  parseMdnsRoomMeta,
  pickPreferredLanIpv4,
  sanitizeLanNickname
} from './LanProtocol';

const LOG_DOMAIN = 0x3208;
const LOG_TAG = 'AtelierLan';
const HEARTBEAT_INTERVAL_MS: number = 5000;
const HEARTBEAT_TIMEOUT_MS: number = 15000;
const CONNECT_TIMEOUT_MS: number = 6000;

export type LanConnectionRole = 'none' | 'host' | 'guest';
export type LanPhase = 'idle' | 'hosting' | 'connecting' | 'playing';

export interface LanMatchStartInfo {
  role: LanConnectionRole;
  roomId: string;
  localColor: PieceColor;
  localName: string;
  opponentName: string;
  timeControlIdx: number;
  whiteTimeMs: number;
  blackTimeMs: number;
  peerAddress: string;
}

export interface LanHostStatus {
  roomCode: string;
  localIp: string;
  port: number;
  mdnsPublished: boolean;
  hostColor: PieceColor;
  timeControlIdx: number;
}

export interface LanServiceCallbacks {
  onRoomsUpdated?: (rooms: LanDiscoveredRoom[]) => void;
  onHostReady?: (status: LanHostStatus) => void;
  onMatchStarted?: (info: LanMatchStartInfo) => void;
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

function bytesToNumberArray(bytes: Uint8Array): number[] {
  const arr: number[] = [];
  for (let i = 0; i < bytes.length; i++) {
    arr.push(bytes[i]);
  }
  return arr;
}

function numberArrayToString(arr: number[]): string {
  const bytes = new Uint8Array(arr.length);
  for (let i = 0; i < arr.length; i++) {
    bytes[i] = arr[i] & 0xFF;
  }
  return decodeLanUtf8(bytes);
}

class LanChessService {
  private role: LanConnectionRole = 'none';
  private phase: LanPhase = 'idle';
  private sessionGen: number = 0;

  private tcpServer: socket.TCPSocketServer | undefined = undefined;
  private hostClientConn: socket.TCPSocketConnection | undefined = undefined;
  private guestClientSock: socket.TCPSocket | undefined = undefined;

  private mdnsContext: common.UIAbilityContext | undefined = undefined;
  private publishedService: mdns.LocalServiceInfo | undefined = undefined;
  private discoveryService: mdns.DiscoveryService | undefined = undefined;
  private discoveredRoomsMap: Map<string, LanDiscoveredRoom> = new Map<string, LanDiscoveredRoom>();

  private lineBuffer: LanLineBuffer = new LanLineBuffer();
  private callbacks: LanServiceCallbacks = {};

  private localNickname: string = '格弈棋手';
  private opponentNickname: string = '局域网棋友';
  private hostColor: PieceColor = 'w';
  private localColor: PieceColor = 'w';
  private timeControlIdx: number = 0;
  private roomCode: string = '';
  private listeningPort: number = LAN_DEFAULT_PORT;
  private localIp: string = '';
  private peerAddress: string = '';
  private handshakeCompleted: boolean = false;

  private heartbeatTimer: number = -1;
  private lastRecvMs: number = 0;

  setCallbacks(callbacks: LanServiceCallbacks): void {
    this.callbacks = callbacks;
  }

  getPhase(): LanPhase {
    return this.phase;
  }

  getRole(): LanConnectionRole {
    return this.role;
  }

  getLocalColor(): PieceColor {
    return this.localColor;
  }

  isActiveSession(): boolean {
    return this.phase !== 'idle';
  }

  /**
   * 检测当前设备在局域网中的首选 IPv4 地址（优先 192.168.x.x / 10.x.x.x / 172.16-31.x.x）
   */
  detectLocalIpv4(): string {
    const candidates: string[] = [];
    try {
      const allNets = connection.getAllNetsSync();
      for (let i = 0; i < allNets.length; i++) {
        this.collectNetIpv4(allNets[i], candidates);
      }
    } catch (_err) {
      // 回退到默认网络探测
    }
    if (candidates.length === 0) {
      try {
        const defNet = connection.getDefaultNetSync();
        if (defNet && defNet.netId > 0) {
          this.collectNetIpv4(defNet, candidates);
        }
      } catch (_err) {
        // 无可用网络或无权限
      }
    }
    const picked = pickPreferredLanIpv4(candidates);
    this.localIp = picked;
    return picked;
  }

  private collectNetIpv4(netHandle: connection.NetHandle, out: string[]): void {
    try {
      const props = connection.getConnectionPropertiesSync(netHandle);
      if (!props || !props.linkAddresses) {
        return;
      }
      for (let i = 0; i < props.linkAddresses.length; i++) {
        const linkAddr = props.linkAddresses[i];
        if (linkAddr && linkAddr.address && linkAddr.address.address) {
          out.push(linkAddr.address.address);
        }
      }
    } catch (_err) {
      // 忽略单个网卡查询异常
    }
  }

  /**
   * 房主建房：绑定 TCP 端口 + 发布 mDNS 局域网广播
   */
  async startHosting(
    context: common.UIAbilityContext,
    nickname: string,
    hostColor: PieceColor,
    timeControlIdx: number
  ): Promise<LanHostStatus | undefined> {
    await this.disconnectAll(false);
    const gen = ++this.sessionGen;

    this.mdnsContext = context;
    this.role = 'host';
    this.phase = 'hosting';
    this.localNickname = sanitizeLanNickname(nickname);
    this.hostColor = hostColor;
    this.localColor = hostColor;
    this.timeControlIdx = Math.max(0, Math.min(TIME_CONTROL_PRESETS.length - 1, Math.floor(timeControlIdx)));
    this.roomCode = generateRoomCode();
    this.handshakeCompleted = false;
    this.lineBuffer.reset();

    const detectedIp = this.detectLocalIpv4();
    const server = socket.constructTCPSocketServerInstance();
    this.tcpServer = server;

    let boundPort = LAN_DEFAULT_PORT;
    try {
      await server.listen({ address: '0.0.0.0', port: LAN_DEFAULT_PORT, family: 1 });
    } catch (primaryErr) {
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'primary port %{public}d busy, fallback to ephemeral: %{public}s',
        LAN_DEFAULT_PORT, JSON.stringify(primaryErr));
      try {
        await server.listen({ address: '0.0.0.0', port: 0, family: 1 });
      } catch (fallbackErr) {
        if (gen === this.sessionGen) {
          this.phase = 'idle';
          this.role = 'none';
          this.tcpServer = undefined;
          const errMsg = this.formatError('无法开启局域网监听端口，请检查网络状态', fallbackErr as BusinessError);
          if (this.callbacks.onError) {
            this.callbacks.onError(errMsg);
          }
        }
        return undefined;
      }
    }

    if (gen !== this.sessionGen) {
      server.close().catch(() => {});
      return undefined;
    }

    try {
      const localAddr = await server.getLocalAddress();
      if (localAddr && localAddr.port && localAddr.port > 0) {
        boundPort = localAddr.port;
      }
    } catch (_err) {
      // 沿用 boundPort
    }
    this.listeningPort = boundPort;

    server.on('connect', (conn: socket.TCPSocketConnection) => {
      if (gen !== this.sessionGen) {
        conn.close().catch(() => {});
        return;
      }
      if (this.hostClientConn !== undefined) {
        // 房间已满，婉拒多余连接
        const rejectFrame = encodeLanFrame({ t: 'leave', reason: '房间已满，对局进行中' });
        conn.send({ data: rejectFrame }).then(() => {
          conn.close().catch(() => {});
        }).catch(() => {
          conn.close().catch(() => {});
        });
        return;
      }
      this.attachHostClient(conn, gen);
    });

    server.on('error', (err: BusinessError) => {
      if (gen !== this.sessionGen) {
        return;
      }
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'tcpServer error: %{public}s', JSON.stringify(err));
      if (this.phase === 'hosting') {
        this.handleUnexpectedDisconnect('局域网监听连接中断');
      }
    });

    // 尝试发布 mDNS 自动发现服务（非致命：即使模拟器/路由器屏蔽多播，直连 IP 仍正常工作）
    let mdnsPublished = false;
    try {
      const svcName = buildMdnsServiceName(this.roomCode, this.hostColor, this.timeControlIdx);
      const nickBytes = bytesToNumberArray(encodeLanUtf8(this.localNickname));
      const serviceInfo: mdns.LocalServiceInfo = {
        serviceType: LAN_MDNS_SERVICE_TYPE,
        serviceName: svcName,
        port: boundPort,
        serviceAttribute: [
          { key: 'name', value: nickBytes },
          { key: 'ver', value: [LAN_PROTOCOL_VERSION] }
        ]
      };
      await mdns.addLocalService(context, serviceInfo);
      if (gen === this.sessionGen) {
        this.publishedService = serviceInfo;
        mdnsPublished = true;
      } else {
        mdns.removeLocalService(context, serviceInfo).catch(() => {});
      }
    } catch (mdnsErr) {
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'mDNS publish skipped: %{public}s', JSON.stringify(mdnsErr));
    }

    const hostStatus: LanHostStatus = {
      roomCode: this.roomCode,
      localIp: detectedIp,
      port: boundPort,
      mdnsPublished: mdnsPublished,
      hostColor: this.hostColor,
      timeControlIdx: this.timeControlIdx
    };
    if (this.callbacks.onHostReady) {
      this.callbacks.onHostReady(hostStatus);
    }
    hilog.info(LOG_DOMAIN, LOG_TAG, 'LAN host ready ip=%{public}s port=%{public}d room=%{public}s mdns=%{public}s',
      detectedIp, boundPort, this.roomCode, mdnsPublished ? 'on' : 'off');
    return hostStatus;
  }

  private attachHostClient(conn: socket.TCPSocketConnection, gen: number): void {
    this.hostClientConn = conn;
    this.lineBuffer.reset();
    this.lastRecvMs = Date.now();
    this.peerAddress = '局域网对手';

    conn.getRemoteAddress().then((addr: socket.NetAddress) => {
      if (gen === this.sessionGen && addr && addr.address) {
        this.peerAddress = addr.address;
      }
    }).catch(() => {});

    conn.on('message', (info: socket.SocketMessageInfo) => {
      if (gen !== this.sessionGen) {
        return;
      }
      this.handleIncomingBuffer(info.message, gen);
    });

    conn.on('close', () => {
      if (gen !== this.sessionGen) {
        return;
      }
      this.handleUnexpectedDisconnect('对手已断开连接');
    });

    conn.on('error', (err: BusinessError) => {
      if (gen !== this.sessionGen) {
        return;
      }
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'host client socket error: %{public}s', JSON.stringify(err));
      this.handleUnexpectedDisconnect('局域网连接异常中断');
    });
  }

  /**
   * 客机开启 mDNS 自动扫描附近局域网房间
   */
  startDiscovery(context: common.UIAbilityContext): boolean {
    this.stopDiscovery();
    this.mdnsContext = context;
    this.discoveredRoomsMap.clear();
    this.emitRoomsUpdated();
    try {
      const discovery = mdns.createDiscoveryService(context, LAN_MDNS_SERVICE_TYPE);
      this.discoveryService = discovery;

      discovery.on('serviceFound', (info: mdns.LocalServiceInfo) => {
        if (this.discoveryService !== discovery) {
          return;
        }
        mdns.resolveLocalService(context, info).then((resolved: mdns.LocalServiceInfo) => {
          if (this.discoveryService !== discovery) {
            return;
          }
          const hostAddr = resolved.host?.address ?? '';
          const port = resolved.port ?? LAN_DEFAULT_PORT;
          if (!hostAddr || port <= 0) {
            return;
          }
          // 跳过自己正在发布的同名房间
          if (this.publishedService && resolved.serviceName === this.publishedService.serviceName) {
            return;
          }
          let nickAttr = '';
          if (resolved.serviceAttribute) {
            for (let i = 0; i < resolved.serviceAttribute.length; i++) {
              const attr = resolved.serviceAttribute[i];
              if (attr.key === 'name' && attr.value && attr.value.length > 0) {
                nickAttr = numberArrayToString(attr.value);
                break;
              }
            }
          }
          const meta = parseMdnsRoomMeta(resolved.serviceName, nickAttr);
          const room: LanDiscoveredRoom = {
            serviceName: resolved.serviceName,
            roomCode: meta.roomCode,
            hostName: meta.hostName,
            hostColor: meta.hostColor,
            timeControlIdx: meta.timeControlIdx,
            host: hostAddr,
            port: port,
            discoveredAtMs: Date.now()
          };
          this.discoveredRoomsMap.set(resolved.serviceName, room);
          this.emitRoomsUpdated();
        }).catch((err: BusinessError) => {
          hilog.warn(LOG_DOMAIN, LOG_TAG, 'resolve mDNS service failed: %{public}s', JSON.stringify(err));
        });
      });

      discovery.on('serviceLost', (info: mdns.LocalServiceInfo) => {
        if (this.discoveryService !== discovery) {
          return;
        }
        if (this.discoveredRoomsMap.delete(info.serviceName)) {
          this.emitRoomsUpdated();
        }
      });

      discovery.startSearchingMDNS();
      return true;
    } catch (err) {
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'start mDNS discovery failed: %{public}s', JSON.stringify(err));
      this.discoveryService = undefined;
      return false;
    }
  }

  stopDiscovery(): void {
    const discovery = this.discoveryService;
    this.discoveryService = undefined;
    if (discovery) {
      try {
        discovery.off('serviceFound');
        discovery.off('serviceLost');
        discovery.stopSearchingMDNS();
      } catch (_err) {
        // 忽略停止扫描异常
      }
    }
  }

  private emitRoomsUpdated(): void {
    if (!this.callbacks.onRoomsUpdated) {
      return;
    }
    const list: LanDiscoveredRoom[] = [];
    this.discoveredRoomsMap.forEach((room: LanDiscoveredRoom) => {
      list.push(room);
    });
    list.sort((a: LanDiscoveredRoom, b: LanDiscoveredRoom) => b.discoveredAtMs - a.discoveredAtMs);
    this.callbacks.onRoomsUpdated(list);
  }

  /**
   * 客机直连指定房主 IP 与端口并完成握手开局
   */
  async joinHost(host: string, port: number, nickname: string): Promise<boolean> {
    await this.disconnectAll(false);
    const gen = ++this.sessionGen;

    this.role = 'guest';
    this.phase = 'connecting';
    this.localNickname = sanitizeLanNickname(nickname);
    this.peerAddress = `${host}:${port}`;
    this.handshakeCompleted = false;
    this.lineBuffer.reset();

    const client = socket.constructTCPSocketInstance();
    this.guestClientSock = client;

    client.on('message', (info: socket.SocketMessageInfo) => {
      if (gen !== this.sessionGen) {
        return;
      }
      this.handleIncomingBuffer(info.message, gen);
    });

    client.on('close', () => {
      if (gen !== this.sessionGen) {
        return;
      }
      this.handleUnexpectedDisconnect('房主已关闭房间或连接断开');
    });

    client.on('error', (err: BusinessError) => {
      if (gen !== this.sessionGen) {
        return;
      }
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'guest socket error: %{public}s', JSON.stringify(err));
      this.handleUnexpectedDisconnect('局域网连接中断，请确认双方在同一 Wi-Fi');
    });

    try {
      await client.connect({
        address: { address: host, port: port, family: 1 },
        timeout: CONNECT_TIMEOUT_MS
      });
    } catch (connErr) {
      if (gen === this.sessionGen) {
        this.phase = 'idle';
        this.role = 'none';
        this.guestClientSock = undefined;
        client.close().catch(() => {});
        const errMsg = this.formatError(`无法连接到 ${host}:${port}，请确认房间已开启且处于同一局域网`,
          connErr as BusinessError);
        if (this.callbacks.onError) {
          this.callbacks.onError(errMsg);
        }
      }
      return false;
    }

    if (gen !== this.sessionGen) {
      client.close().catch(() => {});
      return false;
    }

    this.lastRecvMs = Date.now();
    this.sendMessage({
      t: 'hello',
      v: LAN_PROTOCOL_VERSION,
      guestName: this.localNickname
    });
    hilog.info(LOG_DOMAIN, LOG_TAG, 'LAN guest connected to %{public}s:%{public}d, hello sent', host, port);
    return true;
  }

  private handleIncomingBuffer(buffer: ArrayBuffer, gen: number): void {
    this.lastRecvMs = Date.now();
    const lines = this.lineBuffer.pushChunk(buffer);
    for (let i = 0; i < lines.length; i++) {
      if (gen !== this.sessionGen) {
        return;
      }
      const msg = parseLanMessage(lines[i]);
      if (!msg) {
        hilog.warn(LOG_DOMAIN, LOG_TAG, 'ignored malformed LAN frame');
        continue;
      }
      this.dispatchMessage(msg, gen);
    }
  }

  private dispatchMessage(msg: LanMessage, gen: number): void {
    if (msg.t === 'ping') {
      this.sendMessage({ t: 'pong', ts: msg.ts ?? Date.now() });
      return;
    }
    if (msg.t === 'pong') {
      if (msg.ts !== undefined && typeof msg.ts === 'number') {
        const rtt = Math.max(1, Date.now() - msg.ts);
        if (this.callbacks.onLatencyUpdated) {
          this.callbacks.onLatencyUpdated(rtt);
        }
      }
      return;
    }

    if (msg.t === 'hello' && this.role === 'host' && !this.handshakeCompleted) {
      this.handshakeCompleted = true;
      this.phase = 'playing';
      this.opponentNickname = sanitizeLanNickname(msg.guestName ?? '', '局域网棋友');
      const initMs = TIME_CONTROL_PRESETS[this.timeControlIdx].initialSeconds * 1000;

      // 停止 mDNS 广播与多余监听（已成局）
      this.unpublishMdnsService();

      this.sendMessage({
        t: 'start',
        v: LAN_PROTOCOL_VERSION,
        roomId: this.roomCode,
        hostName: this.localNickname,
        guestName: this.opponentNickname,
        hostColor: this.hostColor,
        timeControlIdx: this.timeControlIdx,
        whiteTimeMs: initMs,
        blackTimeMs: initMs
      });

      this.startHeartbeat(gen);
      if (this.callbacks.onMatchStarted) {
        this.callbacks.onMatchStarted({
          role: 'host',
          roomId: this.roomCode,
          localColor: this.hostColor,
          localName: this.localNickname,
          opponentName: this.opponentNickname,
          timeControlIdx: this.timeControlIdx,
          whiteTimeMs: initMs,
          blackTimeMs: initMs,
          peerAddress: this.peerAddress
        });
      }
      return;
    }

    if (msg.t === 'start' && this.role === 'guest' && !this.handshakeCompleted) {
      this.handshakeCompleted = true;
      this.phase = 'playing';
      const hc: PieceColor = msg.hostColor === 'b' ? 'b' : 'w';
      this.hostColor = hc;
      this.localColor = hc === 'w' ? 'b' : 'w';
      this.timeControlIdx = msg.timeControlIdx ?? 0;
      this.roomCode = msg.roomId ?? 'LAN';
      this.opponentNickname = sanitizeLanNickname(msg.hostName ?? '', '房主棋友');
      const initMs = TIME_CONTROL_PRESETS[this.timeControlIdx].initialSeconds * 1000;
      const whiteMs = msg.whiteTimeMs ?? initMs;
      const blackMs = msg.blackTimeMs ?? initMs;

      this.stopDiscovery();
      this.startHeartbeat(gen);
      if (this.callbacks.onMatchStarted) {
        this.callbacks.onMatchStarted({
          role: 'guest',
          roomId: this.roomCode,
          localColor: this.localColor,
          localName: this.localNickname,
          opponentName: this.opponentNickname,
          timeControlIdx: this.timeControlIdx,
          whiteTimeMs: whiteMs,
          blackTimeMs: blackMs,
          peerAddress: this.peerAddress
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
      this.handleUnexpectedDisconnect(reason);
    }
  }

  private startHeartbeat(gen: number): void {
    this.stopHeartbeat();
    this.lastRecvMs = Date.now();
    this.heartbeatTimer = setInterval(() => {
      if (gen !== this.sessionGen || this.phase !== 'playing') {
        this.stopHeartbeat();
        return;
      }
      if (Date.now() - this.lastRecvMs > HEARTBEAT_TIMEOUT_MS) {
        this.handleUnexpectedDisconnect('网络心跳超时，已与对手断开连接');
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
    this.cleanupTransportOnly();
    this.phase = 'idle';
    this.role = 'none';
    this.handshakeCompleted = false;
    if (wasActive && this.callbacks.onDisconnected) {
      this.callbacks.onDisconnected(reason);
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

  sendRematchReply(accepted: boolean, swapColors: boolean = true): LanMatchStartInfo | undefined {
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
      roomId: this.roomCode,
      localColor: this.localColor,
      localName: this.localNickname,
      opponentName: this.opponentNickname,
      timeControlIdx: this.timeControlIdx,
      whiteTimeMs: initMs,
      blackTimeMs: initMs,
      peerAddress: this.peerAddress
    };
  }

  private sendMessage(msg: LanMessage): void {
    const frame = encodeLanFrame(msg);
    if (this.hostClientConn) {
      this.hostClientConn.send({ data: frame }).catch((err: BusinessError) => {
        hilog.warn(LOG_DOMAIN, LOG_TAG, 'host send failed: %{public}s', JSON.stringify(err));
      });
      return;
    }
    if (this.guestClientSock) {
      this.guestClientSock.send({ data: frame }).catch((err: BusinessError) => {
        hilog.warn(LOG_DOMAIN, LOG_TAG, 'guest send failed: %{public}s', JSON.stringify(err));
      });
    }
  }

  private unpublishMdnsService(): void {
    const svc = this.publishedService;
    const ctx = this.mdnsContext;
    this.publishedService = undefined;
    if (svc && ctx) {
      mdns.removeLocalService(ctx, svc).catch(() => {});
    }
  }

  private cleanupTransportOnly(): void {
    this.stopHeartbeat();
    this.stopDiscovery();
    this.unpublishMdnsService();
    this.lineBuffer.reset();

    const hostConn = this.hostClientConn;
    this.hostClientConn = undefined;
    if (hostConn) {
      try {
        hostConn.off('message');
        hostConn.off('close');
        hostConn.off('error');
      } catch (_err) {}
      hostConn.close().catch(() => {});
    }

    const guestSock = this.guestClientSock;
    this.guestClientSock = undefined;
    if (guestSock) {
      try {
        guestSock.off('message');
        guestSock.off('close');
        guestSock.off('error');
      } catch (_err) {}
      guestSock.close().catch(() => {});
    }

    const server = this.tcpServer;
    this.tcpServer = undefined;
    if (server) {
      try {
        server.off('connect');
        server.off('error');
      } catch (_err) {}
      server.close().catch(() => {});
    }
  }

  /**
   * 主动断开所有局域网连接并清理全部系统资源
   */
  async disconnectAll(notifyPeer: boolean = true): Promise<void> {
    this.sessionGen++;
    if (notifyPeer && (this.hostClientConn || this.guestClientSock)) {
      const frame = encodeLanFrame({ t: 'leave', reason: '对手已离开房间' });
      try {
        if (this.hostClientConn) {
          await this.hostClientConn.send({ data: frame });
        } else if (this.guestClientSock) {
          await this.guestClientSock.send({ data: frame });
        }
      } catch (_err) {
        // 忽略关闭前的发送失败
      }
    }
    this.cleanupTransportOnly();
    this.phase = 'idle';
    this.role = 'none';
    this.handshakeCompleted = false;
  }

  private formatError(prefix: string, err?: BusinessError): string {
    if (err && err.code !== undefined) {
      return `${prefix} (错误码 ${err.code})`;
    }
    return prefix;
  }
}

export const lanChessService: LanChessService = new LanChessService();
