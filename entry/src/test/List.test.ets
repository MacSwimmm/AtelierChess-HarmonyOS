import chessEngineTest from './ChessEngine.test';
import lanProtocolTest from './LanProtocol.test';
import onlineProtocolTest from './OnlineProtocol.test';

export default function testsuite() {
  chessEngineTest();
  lanProtocolTest();
  onlineProtocolTest();
}
