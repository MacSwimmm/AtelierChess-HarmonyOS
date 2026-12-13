import chessEngineTest from './ChessEngine.test';
import lanProtocolTest from './LanProtocol.test';

export default function testsuite() {
  chessEngineTest();
  lanProtocolTest();
}
