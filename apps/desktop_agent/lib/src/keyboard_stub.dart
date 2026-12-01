/// 未支援平台的 no-op 鍵盤模擬。
Future<void> typeText(String text, {required Duration delayBetween}) async {}

/// no-op。
Future<void> pressSpecialKey(String key) async {}

/// 不支援。
bool isSupported() => false;

/// 不支援（macOS）。
bool isAccessibilityTrusted() => false;
