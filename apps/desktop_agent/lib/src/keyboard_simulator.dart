import 'dart:io';

import 'keyboard_macos.dart' as macos;
import 'keyboard_stub.dart' as stub;
import 'keyboard_windows.dart' as windows;

/// 鍵盤模擬統一入口（B3.1）。
///
/// - macOS：CoreGraphics `CGEventPost`（需「輔助使用」授權）。
/// - Windows：user32 `SendInput`。
/// - 其他：no-op。
class KeyboardSimulator {
  KeyboardSimulator._();

  /// 目前平台是否支援鍵盤模擬。
  static bool get isSupported =>
      Platform.isMacOS || Platform.isWindows || stub.isSupported();

  /// macOS 是否已取得「輔助使用」授權（非 macOS 回傳 true）。
  static bool get accessibilityGranted {
    if (Platform.isMacOS) return macos.isAccessibilityTrusted();
    return true;
  }

  /// 逐碼點輸入文字。
  static Future<void> typeText(
    String text, {
    required Duration delayBetween,
  }) async {
    if (Platform.isMacOS) {
      return macos.typeText(text, delayBetween: delayBetween);
    }
    if (Platform.isWindows) {
      return windows.typeText(text, delayBetween: delayBetween);
    }
    return stub.typeText(text, delayBetween: delayBetween);
  }

  /// 按特殊鍵（`enter` / `tab`）。
  static Future<void> pressSpecialKey(String key) async {
    if (Platform.isMacOS) return macos.pressSpecialKey(key);
    if (Platform.isWindows) return windows.pressSpecialKey(key);
    return stub.pressSpecialKey(key);
  }
}
