/// 協定解析錯誤：收到無法解析或未知的訊息時拋出。
class ProtocolException implements Exception {
  /// 錯誤代碼，對應 [ErrorFrame.code] 的取值。
  final String code;

  /// 人類可讀的錯誤說明。
  final String message;

  const ProtocolException(this.code, this.message);

  @override
  String toString() => 'ProtocolException($code): $message';
}
