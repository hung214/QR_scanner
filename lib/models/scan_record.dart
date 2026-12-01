/// 通用掃描紀錄模型。
///
/// 同時用於本機歷史紀錄（localStorage）與推送到桌機代理的
/// `ScanEvent`（見 `packages/protocol`）。
class ScanRecord {
  /// 唯一 id（時間戳 + 隨機後綴）。
  final String id;

  /// 掃描內容（條碼文字）。
  final String content;

  /// 條碼格式代碼（`BarcodeFormat.name`，如 `qrCode`、`ean13`）。
  final String format;

  /// 掃描時間。
  final DateTime timestamp;

  const ScanRecord({
    required this.id,
    required this.content,
    required this.format,
    required this.timestamp,
  });

  /// 以目前時間與隨機後綴建立新紀錄。
  factory ScanRecord.create({
    required String content,
    required String format,
    DateTime? timestamp,
  }) {
    final now = timestamp ?? DateTime.now();
    final suffix =
        (now.microsecondsSinceEpoch % 100000).toRadixString(36).padLeft(3, '0');
    return ScanRecord(
      id: '${now.millisecondsSinceEpoch}-$suffix',
      content: content,
      format: format,
      timestamp: now,
    );
  }

  /// 由持久化 JSON 還原。
  factory ScanRecord.fromJson(Map<String, Object?> json) => ScanRecord(
        id: json['id'] as String? ?? '',
        content: json['content'] as String? ?? '',
        format: json['format'] as String? ?? 'unknown',
        timestamp: DateTime.fromMillisecondsSinceEpoch(
          json['timestamp'] as int? ?? 0,
        ),
      );

  /// 序列化為持久化 JSON。
  Map<String, Object?> toJson() => {
        'id': id,
        'content': content,
        'format': format,
        'timestamp': timestamp.millisecondsSinceEpoch,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ScanRecord &&
          other.id == id &&
          other.content == content &&
          other.format == format &&
          other.timestamp == timestamp;

  @override
  int get hashCode => Object.hash(id, content, format, timestamp);

  @override
  String toString() =>
      'ScanRecord($id, $format, $content, ${timestamp.toIso8601String()})';
}
