import 'dart:math';

/// 配對服務（B2.2 / B4.2）。
///
/// - token 為 6 位數字配對碼（同時顯示於 QR Code 與畫面）。
/// - **未攜帶正確 token 的連線一律拒絕**。
/// - 失敗限速：短時間內多次失敗 → 暫時鎖定，防止暴力嘗試。
class PairingService {
  /// 新 token 產生間隔（每次代理啟動或手動重新產生時更新）。
  static const int tokenLength = 6;

  /// 連續失敗達 [maxAttempts] 次 → 鎖定 [lockoutDuration]。
  static const int maxAttempts = 5;
  static const Duration lockoutDuration = Duration(minutes: 1);

  final Random _random;
  String? _token;
  DateTime? _lockoutUntil;
  int _failedCount = 0;

  PairingService({Random? random}) : _random = random ?? Random.secure();

  /// 產生新配對碼（舊碼立即失效）。
  String regenerateToken() {
    _failedCount = 0;
    _lockoutUntil = null;
    _token = (100000 + _random.nextInt(900000)).toString();
    return _token!;
  }

  /// 目前配對碼（未產生時為 null）。
  String? get token => _token;

  /// 是否處於鎖定期。
  bool get isLockedOut {
    final until = _lockoutUntil;
    if (until == null) return false;
    if (DateTime.now().isAfter(until)) {
      _lockoutUntil = null;
      _failedCount = 0;
      return false;
    }
    return true;
  }

  /// 驗證配對碼。
  ///
  /// 回傳 `true` 表示驗證通過；失敗會累計次數並可能觸發鎖定。
  bool validate(String input) {
    if (isLockedOut) return false;
    final expected = _token;
    if (expected == null || input.trim() != expected) {
      _failedCount++;
      if (_failedCount >= maxAttempts) {
        _lockoutUntil = DateTime.now().add(lockoutDuration);
      }
      return false;
    }
    // 驗證成功：重置失敗計數。
    _failedCount = 0;
    return true;
  }

  /// 依 token 建構配對 URL（區網 ws 或 Tunnel wss）。
  Uri buildPairingUrl({
    required String scheme,
    required String host,
    required int port,
  }) =>
      Uri(
        scheme: scheme,
        host: host,
        port: port,
        queryParameters: {'token': _token},
      );
}
