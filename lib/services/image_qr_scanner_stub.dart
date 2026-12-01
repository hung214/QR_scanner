import 'image_qr_scanner.dart';

/// 非 Web 平台 no-op（本 App 僅部署為 Web PWA）。
Future<ImageScanResult?> decodeImage(
  List<int> bytes, {
  String mime = 'image/png',
}) async =>
    null;
