import 'package:protocol/protocol.dart';

/// 代理端掃描紀錄（B3.3 UI 顯示用）。
class ScanLogEntry {
  /// 事件 id。
  final String id;

  /// 掃描內容。
  final String content;

  /// 格式代碼。
  final String format;

  /// 掃描時間（手機端時間戳）。
  final DateTime timestamp;

  /// 代理收到時間。
  final DateTime receivedAt;

  /// 是否成功模擬輸入。
  bool typed;

  ScanLogEntry({
    required this.id,
    required this.content,
    required this.format,
    required this.timestamp,
    required this.receivedAt,
    this.typed = false,
  });

  /// 由 [ScanEvent] 建立。
  factory ScanLogEntry.fromEvent(ScanEvent event) => ScanLogEntry(
        id: event.id,
        content: event.content,
        format: event.format,
        timestamp: DateTime.fromMillisecondsSinceEpoch(event.timestamp),
        receivedAt: DateTime.now(),
      );
}
