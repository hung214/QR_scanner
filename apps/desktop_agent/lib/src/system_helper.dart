import 'dart:io';

/// 開啟系統設定面板（供 UI 一鍵導向）。
class SystemHelper {
  SystemHelper._();

  /// 開啟 macOS「輔助使用」授權面板。
  static Future<bool> openAccessibilitySettings() async {
    if (!Platform.isMacOS) return false;
    try {
      final result = await Process.run('open', [
        'x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility',
      ]);
      return result.exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  /// 開啟 macOS「登入項目」面板（自動啟動手動設定用）。
  static Future<bool> openLoginItemsSettings() async {
    if (!Platform.isMacOS) return false;
    try {
      final result = await Process.run('open', [
        'x-apple.systempreferences:com.apple.LoginItems-Settings.extension',
      ]);
      return result.exitCode == 0;
    } catch (_) {
      return false;
    }
  }
}
