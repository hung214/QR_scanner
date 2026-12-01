/// 訊息類型常數（JSON `type` 欄位的取值）。
abstract final class MessageTypes {
  /// 手機 → 代理：配對請求（攜帶 token）。
  static const String pairRequest = 'pairRequest';

  /// 代理 → 手機：配對成功回應。
  static const String pairAck = 'pairAck';

  /// 手機 → 代理：掃描結果推送。
  static const String scan = 'scan';

  /// 雙向：心跳請求。
  static const String ping = 'ping';

  /// 雙向：心跳回應。
  static const String pong = 'pong';

  /// 代理 → 手機：錯誤幀（配對失敗、未授權等）。
  static const String error = 'error';
}

/// 所有 WS 訊息的基底類別。
sealed class AgentMessage {
  const AgentMessage();

  /// 訊息類型（JSON `type` 欄位）。
  String get type;

  /// 子類別要寫入 JSON 的欄位（不含 `type`）。
  Map<String, Object?> toPayloadJson();

  /// 序列化為完整 JSON 物件。
  Map<String, Object?> toJson() => {'type': type, ...toPayloadJson()};
}

/// 手機 → 代理：配對請求。
///
/// token 由代理端產生並顯示於 QR Code 與 6 位配對碼；
/// 未攜帶正確 token 的連線會被代理拒絕。
class PairRequest extends AgentMessage {
  /// 配對令牌（6 位數字，與代理端顯示的配對碼相同）。
  final String token;

  /// 手機端顯示名稱（可選，用於代理端顯示已配對設備）。
  final String? deviceName;

  const PairRequest({required this.token, this.deviceName});

  factory PairRequest.fromJson(Map<String, Object?> json) => PairRequest(
        token: json['token'] as String? ?? '',
        deviceName: json['deviceName'] as String?,
      );

  @override
  String get type => MessageTypes.pairRequest;

  @override
  Map<String, Object?> toPayloadJson() => {
        'token': token,
        if (deviceName != null) 'deviceName': deviceName,
      };
}

/// 代理 → 手機：配對成功。
class PairAck extends AgentMessage {
  /// 代理端顯示名稱。
  final String agentName;

  /// 代理端軟體版本。
  final String agentVersion;

  const PairAck({required this.agentName, this.agentVersion = '1.0.0'});

  factory PairAck.fromJson(Map<String, Object?> json) => PairAck(
        agentName: json['agentName'] as String? ?? 'Desktop Agent',
        agentVersion: json['agentVersion'] as String? ?? '1.0.0',
      );

  @override
  String get type => MessageTypes.pairAck;

  @override
  Map<String, Object?> toPayloadJson() =>
      {'agentName': agentName, 'agentVersion': agentVersion};
}

/// 手機 → 代理：掃描結果。
class ScanEvent extends AgentMessage {
  /// 事件唯一 id（手機端 UUID）。
  final String id;

  /// 掃描內容。
  final String content;

  /// 條碼格式（如 `qrCode`、`ean13`，見手機端 `BarcodeFormat` 名稱）。
  final String format;

  /// 掃描時間（Unix 毫秒）。
  final int timestamp;

  const ScanEvent({
    required this.id,
    required this.content,
    required this.format,
    required this.timestamp,
  });

  factory ScanEvent.fromJson(Map<String, Object?> json) => ScanEvent(
        id: json['id'] as String? ?? '',
        content: json['content'] as String? ?? '',
        format: json['format'] as String? ?? 'unknown',
        timestamp: json['timestamp'] as int? ?? 0,
      );

  @override
  String get type => MessageTypes.scan;

  @override
  Map<String, Object?> toPayloadJson() => {
        'id': id,
        'content': content,
        'format': format,
        'timestamp': timestamp,
      };
}

/// 雙向：心跳請求（帶時間戳，用於 RTT 觀測）。
class Ping extends AgentMessage {
  /// 送出時間（Unix 毫秒）。
  final int timestamp;

  const Ping({required this.timestamp});

  factory Ping.fromJson(Map<String, Object?> json) =>
      Ping(timestamp: json['timestamp'] as int? ?? 0);

  @override
  String get type => MessageTypes.ping;

  @override
  Map<String, Object?> toPayloadJson() => {'timestamp': timestamp};
}

/// 雙向：心跳回應（原樣回傳時間戳）。
class Pong extends AgentMessage {
  /// 對應 [Ping.timestamp] 的原值。
  final int timestamp;

  const Pong({required this.timestamp});

  factory Pong.fromJson(Map<String, Object?> json) =>
      Pong(timestamp: json['timestamp'] as int? ?? 0);

  @override
  String get type => MessageTypes.pong;

  @override
  Map<String, Object?> toPayloadJson() => {'timestamp': timestamp};
}

/// 代理 → 手機：錯誤幀。
class ErrorFrame extends AgentMessage {
  /// 錯誤代碼，見 [ErrorCodes]。
  final String code;

  /// 人類可讀的錯誤說明。
  final String message;

  const ErrorFrame({required this.code, required this.message});

  factory ErrorFrame.fromJson(Map<String, Object?> json) => ErrorFrame(
        code: json['code'] as String? ?? ErrorCodes.internal,
        message: json['message'] as String? ?? '',
      );

  @override
  String get type => MessageTypes.error;

  @override
  Map<String, Object?> toPayloadJson() => {'code': code, 'message': message};
}

/// [ErrorFrame.code] 的標準取值。
abstract final class ErrorCodes {
  /// token 缺失或錯誤。
  static const String unauthorized = 'unauthorized';

  /// 已有設備配對中，拒絕第二條連線。
  static const String alreadyPaired = 'alreadyPaired';

  /// JSON 無法解析或訊息格式錯誤。
  static const String badMessage = 'badMessage';

  /// 其他內部錯誤。
  static const String internal = 'internal';
}
