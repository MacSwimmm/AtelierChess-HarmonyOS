import chessEngineTest from './ChessEngine.test';
import handwritingPathsTest from './HandwritingPaths.test';
import lanProtocolTest from './LanProtocol.test';
import onlineProtocolTest from './OnlineProtocol.test';

export default function testsuite() {
  chessEngineTest();
  handwritingPathsTest();
  lanProtocolTest();
  onlineProtocolTest();
}
