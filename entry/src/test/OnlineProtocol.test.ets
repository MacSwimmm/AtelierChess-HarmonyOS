/**
 * Atelier Chess 公网在线联机协议与华为账号工具单元测试套（HarmonyOS Hypium）
 * 覆盖：服务器地址规范化（Cloudflare https/wss、本地 http/ws、裸域名与非法地址拦截）、
 * 6 位房间码提取与微信邀请口令智能识别、WebSocket URL 构造、消息校验与华为账号短码/错误码映射。
 */
import { describe, it, expect } from '@ohos/hypium';
import { derivePlayerShortTag, formatAccountKitError } from '../main/ets/service/AccountService';
import {
  buildFriendInviteText,
  buildMatchWsUrl,
  buildRoomWsUrl,
  extractOnlineRoomCode,
  normalizeOnlineServerUrl,
  parseOnlineMessage
} from '../main/ets/service/OnlineProtocol';

export default function onlineProtocolTest() {
  describe('OnlineProtocol_And_Account_TestSuite', () => {
    it('normalize_online_server_url_supports_cf_local_and_rejects_invalid', 0, () => {
      const cf = normalizeOnlineServerUrl('https://atelier-chess.demo.workers.dev/');
      expect(cf !== undefined).assertTrue();
      expect(cf!.httpBase).assertEqual('https://atelier-chess.demo.workers.dev');
      expect(cf!.wsBase).assertEqual('wss://atelier-chess.demo.workers.dev');

      const bareDomain = normalizeOnlineServerUrl('atelier-chess.demo.workers.dev/health');
      expect(bareDomain !== undefined).assertTrue();
      expect(bareDomain!.httpBase).assertEqual('https://atelier-chess.demo.workers.dev');
      expect(bareDomain!.wsBase).assertEqual('wss://atelier-chess.demo.workers.dev');

      const localIp = normalizeOnlineServerUrl('  192.168.1.8：8787 ');
      expect(localIp !== undefined).assertTrue();
      expect(localIp!.httpBase).assertEqual('http://192.168.1.8:8787');
      expect(localIp!.wsBase).assertEqual('ws://192.168.1.8:8787');

      const wss = normalizeOnlineServerUrl('wss://chess.example.com:8443');
      expect(wss !== undefined).assertTrue();
      expect(wss!.httpBase).assertEqual('https://chess.example.com:8443');
      expect(wss!.wsBase).assertEqual('wss://chess.example.com:8443');

      expect(normalizeOnlineServerUrl('') === undefined).assertTrue();
      expect(normalizeOnlineServerUrl('not a url') === undefined).assertTrue();
      expect(normalizeOnlineServerUrl('192.168.1.8:99999') === undefined).assertTrue();
    });

    it('extract_room_code_from_raw_and_wechat_invite_text', 0, () => {
      expect(extractOnlineRoomCode('k7m9p2')).assertEqual('K7M9P2');
      expect(extractOnlineRoomCode('  #K7M-9P2  ')).assertEqual('K7M9P2');

      const invite = buildFriendInviteText('K7M9P2', '格弈棋手', 1);
      expect(extractOnlineRoomCode(invite)).assertEqual('K7M9P2');

      expect(extractOnlineRoomCode('快来下棋 房间码：ab34cd')).assertEqual('AB34CD');
      expect(extractOnlineRoomCode('快来下棋 房间码：# K7M-9P2')).assertEqual('K7M9P2');
      expect(extractOnlineRoomCode('房间码：KMNPQR')).assertEqual('KMNPQR');
      expect(extractOnlineRoomCode('没有房间码')).assertEqual('');
      expect(extractOnlineRoomCode('12345')).assertEqual('');
    });

    it('build_room_and_match_ws_urls_and_parse_messages', 0, () => {
      const roomUrl = buildRoomWsUrl(
        'wss://chess.workers.dev',
        'join',
        'hw_ABC123',
        '小明',
        'K7M9P2',
        'w',
        1,
        'guest'
      );
      expect(roomUrl.indexOf('wss://chess.workers.dev/ws/room?') === 0).assertTrue();
      expect(roomUrl.indexOf('action=join') > 0).assertTrue();
      expect(roomUrl.indexOf('code=K7M9P2') > 0).assertTrue();

      const matchUrl = buildMatchWsUrl('ws://127.0.0.1:8787', 'hw_ABC123', '小明', 2);
      expect(matchUrl.indexOf('ws://127.0.0.1:8787/ws/match?') === 0).assertTrue();
      expect(matchUrl.indexOf('timeControlIdx=2') > 0).assertTrue();

      const recUrl = buildRoomWsUrl('wss://chess.example.com', 'reconnect', 'hw_ABC123', '小明', 'K7M9P2', 'w', 1, 'guest');
      expect(recUrl.indexOf('action=reconnect') > 0).assertTrue();
      expect(recUrl.indexOf('seat=guest') > 0).assertTrue();

      const valid = parseOnlineMessage('{"t":"matched","roomId":"K7M9P2","seat":"host","hostColor":"b","timeControlIdx":1}');
      expect(valid !== undefined).assertTrue();
      expect(valid!.t).assertEqual('matched');
      expect(valid!.roomId).assertEqual('K7M9P2');
      expect(valid!.hostColor).assertEqual('b');

      const resyncMsg = parseOnlineMessage('{"t":"resync","roomId":"K7M9P2","hostColor":"w","uciHistory":["e2e4","e7e5"],"whiteTimeMs":178000,"blackTimeMs":179000}');
      expect(resyncMsg !== undefined).assertTrue();
      expect(resyncMsg!.t).assertEqual('resync');
      expect(resyncMsg!.uciHistory !== undefined && resyncMsg!.uciHistory.length === 2).assertTrue();

      const peerOff = parseOnlineMessage('{"t":"peer_offline","reason":"对手网络波动","graceSec":25}');
      expect(peerOff !== undefined).assertTrue();
      expect(peerOff!.graceSec).assertEqual(25);
      expect(parseOnlineMessage('{"t":"peer_reconnected","roomId":"K7M9P2"}') !== undefined).assertTrue();

      expect(parseOnlineMessage('') === undefined).assertTrue();
      expect(parseOnlineMessage('{"t":"unknown_type"}') === undefined).assertTrue();
      expect(parseOnlineMessage('{"t":"start","hostColor":"blue"}') === undefined).assertTrue();
    });

    it('account_short_tag_and_error_formatting', 0, () => {
      const tag1 = derivePlayerShortTag('MDF1234567890_UNION_ID');
      const tag2 = derivePlayerShortTag('MDF1234567890_UNION_ID');
      const tag3 = derivePlayerShortTag('ANOTHER_UNION_ID_999');
      expect(tag1.length).assertEqual(6);
      expect(tag1).assertEqual(tag2);
      expect(tag1 !== tag3).assertTrue();

      expect(formatAccountKitError(1001502012).indexOf('取消') >= 0).assertTrue();
      expect(formatAccountKitError(1001502001).indexOf('系统') >= 0).assertTrue();
      expect(formatAccountKitError(1001500001).indexOf('签名') >= 0).assertTrue();
      expect(formatAccountKitError(1001502003).indexOf('暂未就绪') >= 0).assertTrue();
      expect(formatAccountKitError(1001502009).indexOf('繁忙') >= 0).assertTrue();
    });
  });
}
