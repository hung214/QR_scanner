/// 非 Web 平台的相機能力 stub：一切能力皆不可用。
Object? findActiveVideo() => null;

/// 是否支援補光燈。
Future<bool> isTorchSupported() async => false;

/// 開關補光燈（no-op）。
Future<void> setTorch(bool on) async {}

/// 變焦範圍，不支援時回傳 null。
Future<({double min, double max, double step})?> zoomRange() async => null;

/// 目前的變焦值，不支援時回傳 null。
Future<double?> currentZoom() async => null;

/// 設定變焦（no-op）。
Future<void> setZoom(double value) async {}
