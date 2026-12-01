/// 手機掃描器與桌機代理共用的訊息協定（JSON over WebSocket）。
///
/// 所有訊息都是單一 JSON 物件：`{"type": "<訊息類型>", ...欄位}`。
/// 訊息流程：
///
/// ```
/// 手機                                          桌機代理
///  │── PairRequest{token} ────────────────────────▶│ 驗證 token
///  │◀──────────────────────── PairAck{agentName} ──│
///  │── ScanEvent{id, content, format, ts} ────────▶│ 模擬鍵盤輸入
///  │── Ping{ts} ──────────────────────────────────▶│
///  │◀──────────────────────────────────── Pong{ts} ─│
///  │◀──────────────────── ErrorFrame{code, msg} ───│ 任何錯誤
/// ```
library;

export 'src/codec.dart';
export 'src/exception.dart';
export 'src/messages.dart';
