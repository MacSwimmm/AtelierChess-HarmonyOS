/**
 * Atelier Chess 局域网联机协议（LanProtocol）单元测试套（HarmonyOS Hypium）
 * 覆盖：UTF-8 中文/Emoji 编解码、NDJSON 帧封装与校验、TCP 粘包与多字节跨片拆包重组、
 * 异常畸形帧拒绝、IPv4 私有网段优选、用户输入 IP(:端口) 解析及 mDNS 服务名编解码。
 */
import { describe, it, expect } from '@ohos/hypium';
import {
  buildMdnsServiceName,
  decodeLanUtf8,
  encodeLanFrame,
  encodeLanUtf8,
  generateRoomCode,
  isPrivateLanIpv4,
  isValidIpv4,
  LAN_DEFAULT_PORT,
  LAN_PROTOCOL_VERSION,
  LanLineBuffer,
  parseHostPortInput,
  parseLanMessage,
  parseMdnsRoomMeta,
  pickPreferredLanIpv4,
  sanitizeLanNickname
} from '../main/ets/service/LanProtocol';

export default function lanProtocolTest() {
  describe('LanProtocol_TestSuite', () => {
    it('utf8_roundtrip_ascii_chinese_and_emoji', 0, () => {
      const sample = '格弈棋手 · Atelier ♔♛🔥 123';
      const encoded = encodeLanUtf8(sample);
      const decoded = decodeLanUtf8(encoded);
      expect(decoded).assertEqual(sample);
    });

    it('line_buffer_handles_sticky_and_multibyte_split_chunks', 0, () => {
      const frame1 = new Uint8Array(encodeLanFrame({
        t: 'hello',
        v: LAN_PROTOCOL_VERSION,
        guestName: '江南棋圣'
      }));
      const frame2 = new Uint8Array(encodeLanFrame({
        t: 'move',
        uci: 'e2e4',
        ply: 1,
        whiteTimeMs: 300000,
        blackTimeMs: 300000
      }));
      // 将两帧拼成粘包后再故意按奇数步长（切开中文 UTF-8 多字节序列）拆片喂给解码器
      const merged = new Uint8Array(frame1.length + frame2.length);
      merged.set(frame1, 0);
      merged.set(frame2, frame1.length);

      const lineBuf = new LanLineBuffer();
      const collected: string[] = [];
      let offset = 0;
      while (offset < merged.length) {
        const end = Math.min(merged.length, offset + 5);
        const chunkBuf = new ArrayBuffer(end - offset);
        const chunkView = new Uint8Array(chunkBuf);
        for (let k = offset; k < end; k++) {
          chunkView[k - offset] = merged[k];
        }
        const lines = lineBuf.pushChunk(chunkBuf);
        for (let i = 0; i < lines.length; i++) {
          collected.push(lines[i]);
        }
        offset = end;
      }

      expect(collected.length).assertEqual(2);
      expect(lineBuf.getPendingByteCount()).assertEqual(0);

      const msg1 = parseLanMessage(collected[0]);
      const msg2 = parseLanMessage(collected[1]);
      expect(msg1 !== undefined).assertTrue();
      expect(msg1!.t).assertEqual('hello');
      expect(msg1!.guestName).assertEqual('江南棋圣');

      expect(msg2 !== undefined).assertTrue();
      expect(msg2!.t).assertEqual('move');
      expect(msg2!.uci).assertEqual('e2e4');
      expect(msg2!.ply).assertEqual(1);
    });

    it('parse_lan_message_rejects_malformed_or_unknown_types', 0, () => {
      expect(parseLanMessage('') === undefined).assertTrue();
      expect(parseLanMessage('{not-json') === undefined).assertTrue();
      expect(parseLanMessage('{"t":"hack_cmd"}') === undefined).assertTrue();
      expect(parseLanMessage('{"t":"start","hostColor":"red"}') === undefined).assertTrue();
      expect(parseLanMessage('{"t":"resign","senderColor":"x"}') === undefined).assertTrue();

      // 非法 timeControlIdx 应安全回退为 0 而非崩溃
      const clamped = parseLanMessage('{"t":"start","hostColor":"b","timeControlIdx":99}');
      expect(clamped !== undefined).assertTrue();
      expect(clamped!.hostColor).assertEqual('b');
      expect(clamped!.timeControlIdx).assertEqual(0);
    });

    it('ipv4_validation_and_preferred_lan_selection', 0, () => {
      expect(isValidIpv4('192.168.1.105')).assertTrue();
      expect(isValidIpv4('10.0.2.15')).assertTrue();
      expect(isValidIpv4('256.1.1.1')).assertFalse();
      expect(isValidIpv4('192.168.1')).assertFalse();
      expect(isValidIpv4('fe80::1')).assertFalse();

      expect(isPrivateLanIpv4('192.168.31.12')).assertTrue();
      expect(isPrivateLanIpv4('10.0.2.15')).assertTrue();
      expect(isPrivateLanIpv4('172.20.10.2')).assertTrue();
      expect(isPrivateLanIpv4('172.32.0.1')).assertFalse();
      expect(isPrivateLanIpv4('8.8.8.8')).assertFalse();

      expect(
        pickPreferredLanIpv4(['127.0.0.1', '169.254.1.9', '10.0.2.15', '192.168.1.42'])
      ).assertEqual('192.168.1.42');
      expect(
        pickPreferredLanIpv4(['127.0.0.1', '172.20.10.4', '10.0.2.15'])
      ).assertEqual('10.0.2.15');
      expect(
        pickPreferredLanIpv4(['127.0.0.1', '0.0.0.0', 'fe80::1'])
      ).assertEqual('');
    });

    it('parse_host_port_input_handles_default_custom_fullwidth_and_invalid', 0, () => {
      const p1 = parseHostPortInput('192.168.1.8');
      expect(p1 !== undefined).assertTrue();
      expect(p1!.host).assertEqual('192.168.1.8');
      expect(p1!.port).assertEqual(LAN_DEFAULT_PORT);

      const p2 = parseHostPortInput('  192.168.1.8：31000  ');
      expect(p2 !== undefined).assertTrue();
      expect(p2!.host).assertEqual('192.168.1.8');
      expect(p2!.port).assertEqual(31000);

      const p3 = parseHostPortInput('localhost:29877');
      expect(p3 !== undefined).assertTrue();
      expect(p3!.host).assertEqual('127.0.0.1');
      expect(p3!.port).assertEqual(29877);

      expect(parseHostPortInput('') === undefined).assertTrue();
      expect(parseHostPortInput('192.168.1.8:0') === undefined).assertTrue();
      expect(parseHostPortInput('192.168.1.8:70000') === undefined).assertTrue();
      expect(parseHostPortInput('bad host') === undefined).assertTrue();
    });

    it('mdns_service_name_and_nickname_helpers', 0, () => {
      const code = generateRoomCode(1734000000);
      expect(code.length).assertEqual(4);

      const svcName = buildMdnsServiceName('AB7K', 'b', 2);
      expect(svcName).assertEqual('AC-AB7K-b-2');

      const meta = parseMdnsRoomMeta(svcName, '棋友小张');
      expect(meta.roomCode).assertEqual('AB7K');
      expect(meta.hostColor).assertEqual('b');
      expect(meta.timeControlIdx).assertEqual(2);
      expect(meta.hostName).assertEqual('棋友小张');

      expect(sanitizeLanNickname('  \n\t ')).assertEqual('格弈棋手');
      expect(sanitizeLanNickname('超级无敌国际象棋特级大师冠军奖杯一号').length).assertEqual(16);
    });
  });
}
