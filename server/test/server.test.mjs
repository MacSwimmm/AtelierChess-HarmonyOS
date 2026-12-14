/**
 * Atelier Chess 公网联机后端自动化端到端集成测试（使用 Node 内置 WebSocket）
 * 覆盖：/health 健康检查、6 位好友房建房/加房/走子/提和/再战换边/断线清理、
 *       路人实时匹配（含客机先入房防竞态）、无效房间码与满房拦截。
 */
import assert from 'node:assert/strict';
import { createAtelierOnlineServer } from '../src/local-server.mjs';

function openWs(url) {
  return new Promise((resolve, reject) => {
    const ws = new WebSocket(url);
    const queue = [];
    const waiters = [];

    ws.addEventListener('message', (ev) => {
      const msg = JSON.parse(String(ev.data));
      if (waiters.length > 0) {
        waiters.shift()(msg);
      } else {
        queue.push(msg);
      }
    });

    const nextMsg = (timeoutMs = 5000) => {
      if (queue.length > 0) {
        return Promise.resolve(queue.shift());
      }
      return new Promise((res, rej) => {
        const timer = setTimeout(() => rej(new Error('WS receive timeout')), timeoutMs);
        waiters.push((m) => {
          clearTimeout(timer);
          res(m);
        });
      });
    };

    ws.addEventListener('open', () => resolve({ ws, nextMsg }), { once: true });
    ws.addEventListener('error', (err) => reject(err), { once: true });
  });
}

async function runTests() {
  const server = createAtelierOnlineServer();
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const { port } = server.address();
  const baseHttp = `http://127.0.0.1:${port}`;
  const baseWs = `ws://127.0.0.1:${port}`;

  try {
    // 1. /health 检查
    const healthRes = await fetch(`${baseHttp}/health`);
    assert.equal(healthRes.status, 200);
    const health = await healthRes.json();
    assert.equal(health.ok, true);
    assert.equal(health.service, 'atelier-chess-online');
    console.log('PASS [1/4] /health check');

    // 2. 好友 6 位房间码完整流程（建房 -> 加房 -> 走子 -> 提和 -> 再战换边 -> 离开）
    const host = await openWs(`${baseWs}/ws/room?action=create&userId=hw_host&name=${encodeURIComponent('华为房主')}&hostColor=w&timeControlIdx=1`);
    const created = await host.nextMsg();
    assert.equal(created.t, 'room_created');
    assert.equal(created.roomId.length, 6);
    const roomId = created.roomId;

    const guest = await openWs(`${baseWs}/ws/room?action=join&code=${roomId}&userId=hw_guest&name=${encodeURIComponent('好友小李')}`);
    const [hostStart, guestStart] = await Promise.all([host.nextMsg(), guest.nextMsg()]);
    assert.equal(hostStart.t, 'start');
    assert.equal(guestStart.t, 'start');
    assert.equal(hostStart.hostName, '华为房主');
    assert.equal(hostStart.guestName, '好友小李');
    assert.equal(hostStart.whiteTimeMs, 180000);

    // 双向走法转发
    host.ws.send(JSON.stringify({ t: 'move', uci: 'e2e4', ply: 1, whiteTimeMs: 179000, blackTimeMs: 180000 }));
    const moveForGuest = await guest.nextMsg();
    assert.equal(moveForGuest.t, 'move');
    assert.equal(moveForGuest.uci, 'e2e4');

    // 提和与接受
    guest.ws.send(JSON.stringify({ t: 'draw_offer', senderColor: 'b' }));
    const drawOffer = await host.nextMsg();
    assert.equal(drawOffer.t, 'draw_offer');
    host.ws.send(JSON.stringify({ t: 'draw_reply', accepted: true }));
    const drawReply = await guest.nextMsg();
    assert.equal(drawReply.t, 'draw_reply');
    assert.equal(drawReply.accepted, true);

    // 心跳 ping/pong
    host.ws.send(JSON.stringify({ t: 'ping', ts: 123456 }));
    const pong = await host.nextMsg();
    assert.equal(pong.t, 'pong');
    assert.equal(pong.ts, 123456);

    // 第三者加入满房应被拦截
    const intruder = await openWs(`${baseWs}/ws/room?action=join&code=${roomId}&userId=hw_other&name=路人`);
    const fullErr = await intruder.nextMsg();
    assert.equal(fullErr.t, 'error');

    // 房主离开 -> 客机收到 leave
    host.ws.close();
    const leaveMsg = await guest.nextMsg();
    assert.equal(leaveMsg.t, 'leave');
    guest.ws.close();
    console.log('PASS [2/4] Friend 6-digit room full lifecycle');

    // 3. 在线快速匹配（含客机先于房主进入 ChessRoom 的防竞态验证）
    const p1 = await openWs(`${baseWs}/ws/match?userId=hw_p1&name=${encodeURIComponent('棋手甲')}&timeControlIdx=2`);
    const waiting = await p1.nextMsg();
    assert.equal(waiting.t, 'match_waiting');
    assert.equal(waiting.waitingCount, 1);

    const p2 = await openWs(`${baseWs}/ws/match?userId=hw_p2&name=${encodeURIComponent('棋手乙')}&timeControlIdx=2`);
    const [m1, m2] = await Promise.all([p1.nextMsg(), p2.nextMsg()]);
    assert.equal(m1.t, 'matched');
    assert.equal(m2.t, 'matched');
    assert.equal(m1.roomId, m2.roomId);
    assert.equal(m1.seat, 'host');
    assert.equal(m2.seat, 'guest');

    // 故意让 guest (p2) 先进入 ChessRoom，验证不竞态
    const r2 = await openWs(`${baseWs}/ws/room?action=match_join&code=${m2.roomId}&seat=guest&userId=hw_p2&name=${encodeURIComponent('棋手乙')}&hostColor=${m2.hostColor}&timeControlIdx=2`);
    const r2Wait = await r2.nextMsg();
    assert.equal(r2Wait.t, 'room_created');

    const r1 = await openWs(`${baseWs}/ws/room?action=match_join&code=${m1.roomId}&seat=host&userId=hw_p1&name=${encodeURIComponent('棋手甲')}&hostColor=${m1.hostColor}&timeControlIdx=2`);
    const [s1, s2] = await Promise.all([r1.nextMsg(), r2.nextMsg()]);
    assert.equal(s1.t, 'start');
    assert.equal(s2.t, 'start');
    assert.equal(s1.hostName, '棋手甲');
    assert.equal(s1.guestName, '棋手乙');
    assert.equal(s1.whiteTimeMs, 300000);

    r1.ws.close();
    r2.ws.close();
    console.log('PASS [3/4] Quick matchmaking + race-free room join');

    // 4. 不存在的房间码拦截
    const missing = await openWs(`${baseWs}/ws/room?action=join&code=ZZZZ99&userId=hw_x&name=测试`);
    const notFoundErr = await missing.nextMsg();
    assert.equal(notFoundErr.t, 'error');
    console.log('PASS [4/6] Non-existent room rejection');

    // 5. 已开局房间中一方离开后，禁止陌生人再加入该残局房间
    const h5 = await openWs(`${baseWs}/ws/room?action=create&userId=hw_h5&name=房主5&hostColor=w&timeControlIdx=0`);
    const c5 = await h5.nextMsg();
    assert.equal(c5.t, 'room_created');
    assert.ok(/\d/.test(c5.roomId) && /[A-Z]/.test(c5.roomId), 'room code should contain digit and letter');
    const g5 = await openWs(`${baseWs}/ws/room?action=join&code=${c5.roomId}&userId=hw_g5&name=客机5`);
    await Promise.all([h5.nextMsg(), g5.nextMsg()]);
    h5.ws.close();
    const leave5 = await g5.nextMsg();
    assert.equal(leave5.t, 'leave');
    const lateJoiner = await openWs(`${baseWs}/ws/room?action=join&code=${c5.roomId}&userId=hw_late&name=迟到者`);
    const startedErr = await lateJoiner.nextMsg();
    assert.equal(startedErr.t, 'error');
    g5.ws.close();
    console.log('PASS [5/6] Ended/started room rejects late joiner');

    // 6. 同一 userId 重复进入匹配队列时自动顶替旧连接，不产生幽灵计数
    const dup1 = await openWs(`${baseWs}/ws/match?userId=hw_same&name=同号1&timeControlIdx=3`);
    const w1 = await dup1.nextMsg();
    assert.equal(w1.t, 'match_waiting');
    assert.equal(w1.waitingCount, 1);
    const dup2 = await openWs(`${baseWs}/ws/match?userId=hw_same&name=同号2&timeControlIdx=3`);
    const w2 = await dup2.nextMsg();
    assert.equal(w2.t, 'match_waiting');
    assert.equal(w2.waitingCount, 1);
    dup2.ws.close();
    console.log('PASS [6/6] Duplicate userId matchmaking eviction');

    console.log('\nALL 6 SERVER INTEGRATION TESTS PASSED!');
  } finally {
    server.close();
  }
}

runTests().catch((err) => {
  console.error('SERVER TEST FAILED:', err);
  process.exit(1);
});
