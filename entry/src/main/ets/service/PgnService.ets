/**
 * 国际象棋标准 PGN（Portable Game Notation）棋谱生成、剪贴板复制、文件保存与系统分享服务
 */
import { common } from '@kit.AbilityKit';
import { uniformTypeDescriptor } from '@kit.ArkData';
import { pasteboard } from '@kit.BasicServicesKit';
import { fileIo as fs, picker } from '@kit.CoreFileKit';
import { systemShare } from '@kit.ShareKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { MoveRecord } from '../engine/ChessTypes';

const LOG_DOMAIN = 0x3205;
const LOG_TAG = 'AtelierPgn';

export const STANDARD_INITIAL_FEN = 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1';

export interface PgnExportMeta {
  event: string;
  whiteName: string;
  blackName: string;
  result: string; // '1-0' | '0-1' | '1/2-1/2' | '*'
  timeControl: string;
  eco?: string;
  openingName?: string;
  initialFen?: string;
  termination?: string;
  dateStr?: string;
}

function pad2(n: number): string {
  return n < 10 ? `0${n}` : `${n}`;
}

export function formatPgnDate(nowMs?: number): string {
  const d = nowMs !== undefined ? new Date(nowMs) : new Date();
  return `${d.getFullYear()}.${pad2(d.getMonth() + 1)}.${pad2(d.getDate())}`;
}

export type PgnSaveOutcome = 'saved' | 'cancelled' | 'failed';

function sanitizePgnTag(raw: string): string {
  return raw.replace(/[\r\n]+/g, ' ').replace(/\\/g, '\\\\').replace(/"/g, '\\"').trim();
}

function normalizePgnResult(raw: string): string {
  const trimmed = raw.trim();
  if (trimmed === '1-0' || trimmed === '0-1' || trimmed === '1/2-1/2' || trimmed === '*') {
    return trimmed;
  }
  return '*';
}

/**
 * 生成符合 FIDE / Lichess 标准的 PGN 字符串（纯函数，可直接单元测试）
 */
export function buildPgnString(history: MoveRecord[], meta: PgnExportMeta): string {
  const dateText = sanitizePgnTag(meta.dateStr ?? formatPgnDate());
  const safeResult = normalizePgnResult(meta.result);
  const headers: string[] = [
    `[Event "${sanitizePgnTag(meta.event)}"]`,
    '[Site "Atelier Chess · HarmonyOS"]',
    `[Date "${dateText}"]`,
    '[Round "-"]',
    `[White "${sanitizePgnTag(meta.whiteName)}"]`,
    `[Black "${sanitizePgnTag(meta.blackName)}"]`,
    `[Result "${safeResult}"]`
  ];

  const safeTc = sanitizePgnTag(meta.timeControl);
  if (safeTc.length > 0) {
    headers.push(`[TimeControl "${safeTc}"]`);
  }
  if (meta.eco && sanitizePgnTag(meta.eco).length > 0) {
    headers.push(`[ECO "${sanitizePgnTag(meta.eco)}"]`);
  }
  if (meta.openingName && sanitizePgnTag(meta.openingName).length > 0) {
    headers.push(`[Opening "${sanitizePgnTag(meta.openingName)}"]`);
  }
  if (meta.termination && sanitizePgnTag(meta.termination).length > 0) {
    headers.push(`[Termination "${sanitizePgnTag(meta.termination)}"]`);
  }
  const trimmedFen = meta.initialFen ? sanitizePgnTag(meta.initialFen) : '';
  if (trimmedFen.length > 0 && trimmedFen !== STANDARD_INITIAL_FEN) {
    headers.push('[SetUp "1"]');
    headers.push(`[FEN "${trimmedFen}"]`);
  }

  const tokens: string[] = [];
  for (let i = 0; i < history.length; i++) {
    const rec = history[i];
    if (rec.color === 'w') {
      tokens.push(`${rec.moveNumber}.`);
      tokens.push(rec.san);
    } else {
      if (i === 0) {
        tokens.push(`${rec.moveNumber}...`);
      }
      tokens.push(rec.san);
    }
  }
  tokens.push(safeResult);

  // 按 78 字符优雅换行，符合 PGN 标准阅读体验
  const lines: string[] = [];
  let currentLine = '';
  for (const tok of tokens) {
    if (currentLine.length === 0) {
      currentLine = tok;
    } else if (currentLine.length + 1 + tok.length <= 78) {
      currentLine = `${currentLine} ${tok}`;
    } else {
      lines.push(currentLine);
      currentLine = tok;
    }
  }
  if (currentLine.length > 0) {
    lines.push(currentLine);
  }

  return `${headers.join('\n')}\n\n${lines.join('\n')}`;
}

/**
 * 复制 PGN 棋谱文本到系统剪贴板
 */
export async function copyPgnToClipboard(pgnText: string): Promise<boolean> {
  try {
    const pasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, pgnText);
    const sysBoard = pasteboard.getSystemPasteboard();
    await sysBoard.setData(pasteData);
    return true;
  } catch (err) {
    hilog.warn(LOG_DOMAIN, LOG_TAG, 'copy pgn failed: %{public}s', JSON.stringify(err));
    return false;
  }
}

/**
 * 通过系统文档选择器将棋谱导出为 .pgn 文件
 */
export async function savePgnToFile(context: common.UIAbilityContext, pgnText: string): Promise<PgnSaveOutcome> {
  try {
    const docPicker = new picker.DocumentViewPicker(context);
    const saveOpts = new picker.DocumentSaveOptions();
    const now = new Date();
    const stamp = `${now.getFullYear()}${pad2(now.getMonth() + 1)}${pad2(now.getDate())}_${pad2(now.getHours())}${pad2(now.getMinutes())}`;
    saveOpts.newFileNames = [`AtelierChess_${stamp}.pgn`];
    saveOpts.fileSuffixChoices = ['.pgn'];

    const uris = await docPicker.save(saveOpts);
    if (!uris || uris.length === 0) {
      return 'cancelled';
    }
    const file = fs.openSync(uris[0], fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
    try {
      fs.writeSync(file.fd, pgnText);
    } finally {
      fs.closeSync(file.fd);
    }
    return 'saved';
  } catch (err) {
    hilog.warn(LOG_DOMAIN, LOG_TAG, 'save pgn file failed: %{public}s', JSON.stringify(err));
    return 'failed';
  }
}

/**
 * 调用鸿蒙原生 ShareKit 分享 PGN 棋谱（不可用时自动降级为复制剪贴板）
 */
export async function sharePgnText(context: common.UIAbilityContext, pgnText: string, title: string): Promise<string> {
  if (!canIUse('SystemCapability.Collaboration.SystemShare')) {
    const copied = await copyPgnToClipboard(pgnText);
    return copied ? 'copied' : 'failed';
  }
  try {
    const sharedData = new systemShare.SharedData({
      utd: uniformTypeDescriptor.UniformDataType.PLAIN_TEXT,
      content: pgnText,
      title: title
    });
    const controller = new systemShare.ShareController(sharedData);
    await controller.show(context, {
      previewMode: systemShare.SharePreviewMode.DEFAULT,
      selectionMode: systemShare.SelectionMode.SINGLE
    });
    return 'shared';
  } catch (err) {
    hilog.warn(LOG_DOMAIN, LOG_TAG, 'systemShare failed, fallback to clipboard: %{public}s', JSON.stringify(err));
    const copied = await copyPgnToClipboard(pgnText);
    return copied ? 'copied' : 'failed';
  }
}
