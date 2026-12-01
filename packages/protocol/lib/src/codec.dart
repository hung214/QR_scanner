import 'dart:convert';

import 'exception.dart';
import 'messages.dart';

/// JSON 文字 ↔ [AgentMessage] 的編解碼器。
abstract final class AgentCodec {
  /// 將訊息編碼為單行 JSON 字串（作為一個 WS text frame 傳送）。
  static String encode(AgentMessage message) => jsonEncode(message.toJson());

  /// 將收到的 JSON 字串解碼為訊息。
  ///
  /// 拋出 [ProtocolException]：
  /// - [ErrorCodes.badMessage]：非合法 JSON、頂層非物件、缺 `type` 或欄位型別錯誤。
  /// - [ErrorCodes.internal]：未知的 `type`（版本不一致）。
  static AgentMessage decode(String raw) {
    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException catch (e) {
      throw ProtocolException(ErrorCodes.badMessage, 'JSON 解析失敗：${e.message}');
    }

    if (decoded is! Map<String, Object?>) {
      // jsonDecode 產生的 Map 是 Map<String, dynamic>，先收斂型別。
      if (decoded is Map) {
        decoded = decoded.cast<String, Object?>();
      } else {
        throw const ProtocolException(
          ErrorCodes.badMessage,
          '訊息頂層必須是 JSON 物件',
        );
      }
    }

    final type = decoded['type'];
    if (type is! String || type.isEmpty) {
      throw const ProtocolException(ErrorCodes.badMessage, '缺少 type 欄位');
    }

    switch (type) {
      case MessageTypes.pairRequest:
        return PairRequest.fromJson(decoded);
      case MessageTypes.pairAck:
        return PairAck.fromJson(decoded);
      case MessageTypes.scan:
        return ScanEvent.fromJson(decoded);
      case MessageTypes.ping:
        return Ping.fromJson(decoded);
      case MessageTypes.pong:
        return Pong.fromJson(decoded);
      case MessageTypes.error:
        return ErrorFrame.fromJson(decoded);
      default:
        throw ProtocolException(
          ErrorCodes.internal,
          '未知的訊息類型：$type',
        );
    }
  }
}
