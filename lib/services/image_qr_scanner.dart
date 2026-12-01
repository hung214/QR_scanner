/// 從靜態影像（相簿照片／直接拍照）解碼條碼。
///
/// Web 實作：canvas 縮圖 → zxing-wasm（tryHarder/tryRotate）→
/// 原生 BarcodeDetector 備援；**不需要相機權限**。
library;

export 'image_qr_scanner_stub.dart'
    if (dart.library.js_interop) 'image_qr_scanner_web.dart';

/// 影像解碼結果。
class ImageScanResult {
  /// 條碼內容。
  final String content;

  /// 格式代碼（與 `BarcodeFormat.name` 一致，如 `qrCode`）。
  final String formatCode;

  const ImageScanResult({required this.content, required this.formatCode});
}
