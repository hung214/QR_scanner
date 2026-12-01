@JS()
library;

import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'image_qr_scanner.dart';

/// Web 端影像解碼。
///
/// 流程（SPEC A1.6）：
/// 1. 圖片載入後縮圖繪製到 canvas（最長邊 1800px，降低記憶體與延遲）；
/// 2. 優先使用本地打包的 zxing-wasm（`tryHarder`/`tryRotate`）；
/// 3. 失敗或不可用時，備援原生 `BarcodeDetector`（Safari 17+/Chrome）。
/// 4. **不需要相機權限**——只處理已拍攝／挑選的照片。
///
/// zxing-wasm 由 `web/index.html` 於頁面載入時同步載入本地 vendor 版本
/// （同時阻斷 mobile_scanner 的 CDN 載入），因此 `window.ZXingWASM`
/// 在此恆可用（離線亦然）。
@JS()
extension type _ZXingResult._(JSObject _) implements JSObject {
  external String get text;
  external String get format;
}

@JS()
extension type _ZXingWasmModule._(JSObject _) implements JSObject {
  external JSPromise<JSArray<_ZXingResult>> readBarcodesFromImageData(
    web.ImageData imageData,
    JSObject options,
  );
}

@JS()
extension type _NativeDetection._(JSObject _) implements JSObject {
  external String get rawValue;
  external String get format;
}

@JS()
extension type _BarcodeDetectorOptions._(JSObject _) implements JSObject {
  external factory _BarcodeDetectorOptions({JSArray<JSString> formats});
}

@JS()
extension type _BarcodeDetector._(JSObject _) implements JSObject {
  external JSPromise<JSArray<_NativeDetection>> detect(JSAny source);
}

@JS('BarcodeDetector')
external _BarcodeDetector _newBarcodeDetector(
  _BarcodeDetectorOptions options,
);

/// 從影像 bytes 解碼單一條碼；找不到回傳 null。
Future<ImageScanResult?> decodeImage(
  List<int> bytes, {
  String mime = 'image/png',
}) async {
  final img = await _loadImage(bytes, mime);

  // 1. 縮圖（最長邊 1800px）。
  final scale = img.naturalWidth == 0 || img.naturalHeight == 0
      ? 1.0
      : 1800 /
          (img.naturalWidth > img.naturalHeight
              ? img.naturalWidth
              : img.naturalHeight);
  final scaleClamped = scale > 1 ? 1.0 : scale;
  final width = (img.naturalWidth * scaleClamped).round();
  final height = (img.naturalHeight * scaleClamped).round();
  if (width <= 0 || height <= 0) return null;

  final canvas = web.HTMLCanvasElement()
    ..width = width
    ..height = height;
  final ctx = canvas.getContext('2d') as web.CanvasRenderingContext2D?;
  if (ctx == null) return null;
  ctx.drawImage(img, 0, 0, width, height);

  // 2. zxing-wasm（主要引擎）。
  final zxing = await _decodeWithZXing(ctx, width, height);
  if (zxing != null) return zxing;

  // 3. 原生 BarcodeDetector（備援）。
  return _decodeWithNativeDetector(canvas);
}

/// zxing-wasm 解碼；模組不存在或失敗時回傳 null。
Future<ImageScanResult?> _decodeWithZXing(
  web.CanvasRenderingContext2D ctx,
  int width,
  int height,
) async {
  try {
    final module =
        web.window.getProperty('ZXingWASM'.toJS) as _ZXingWasmModule?;
    if (module == null) return null;
    final options = JSObject()
      ..setProperty('tryHarder'.toJS, true.toJS)
      ..setProperty('tryRotate'.toJS, true.toJS)
      ..setProperty('tryInvert'.toJS, true.toJS);
    final imageData = ctx.getImageData(0, 0, width, height);
    final results = await module.readBarcodesFromImageData(imageData, options)
        .toDart;
    for (final result in results.toDart) {
      final text = result.text;
      if (text.isNotEmpty) {
        return ImageScanResult(
          content: text,
          formatCode: _zxingFormatToCode(result.format),
        );
      }
    }
  } catch (_) {
    return null;
  }
  return null;
}

/// 原生 BarcodeDetector 備援；不支援或失敗時回傳 null。
Future<ImageScanResult?> _decodeWithNativeDetector(
  web.HTMLCanvasElement canvas,
) async {
  try {
    if (web.window
        .getProperty('BarcodeDetector'.toJS)
        .isUndefinedOrNull) {
      return null;
    }
    final detector = _newBarcodeDetector(_BarcodeDetectorOptions(
      formats: ['qr_code'.toJS, 'data_matrix'.toJS, 'pdf417'.toJS,
        'aztec'.toJS, 'ean_13'.toJS, 'ean_8'.toJS, 'upc_a'.toJS, 'upc_e'.toJS,
        'code_128'.toJS, 'code_39'.toJS, 'code_93'.toJS, 'codabar'.toJS,
        'itf'.toJS].toJS,
    ));
    final detections = await detector.detect(canvas).toDart;
    for (final detection in detections.toDart) {
      final value = detection.rawValue;
      if (value.isNotEmpty) {
        return ImageScanResult(
          content: value,
          formatCode: _nativeFormatToCode(detection.format),
        );
      }
    }
  } catch (_) {
    return null;
  }
  return null;
}

/// 載入圖片元素。
Future<web.HTMLImageElement> _loadImage(List<int> bytes, String mime) async {
  final data = Uint8List.fromList(bytes);
  final blob = web.Blob(
    [data.toJS].toJS,
    web.BlobPropertyBag(type: mime),
  );
  final url = web.URL.createObjectURL(blob);
  final img = web.HTMLImageElement();
  final completer = Completer<web.HTMLImageElement>();
  img.onload = (() {
    if (!completer.isCompleted) completer.complete(img);
  }.toJS);
  img.onerror = ((web.Event _) {
    if (!completer.isCompleted) {
      completer.completeError(Exception('圖片載入失敗'));
    }
  }.toJS);
  img.src = url;
  try {
    return await completer.future;
  } finally {
    // 給解碼一點緩衝後再釋放 object URL。
    Future<void>.delayed(const Duration(seconds: 5), () {
      try {
        web.URL.revokeObjectURL(url);
      } catch (_) {}
    });
  }
}

/// zxing-wasm 3.x 格式名 → 本專案格式代碼（BarcodeFormat.name）。
String _zxingFormatToCode(String format) => switch (format) {
      'QRCode' || 'QRCodeModel1' || 'QRCodeModel2' || 'MicroQRCode' => 'qrCode',
      'DataMatrix' => 'dataMatrix',
      'PDF417' || 'CompactPDF417' || 'MicroPDF417' => 'pdf417',
      'Aztec' || 'AztecCode' || 'AztecRune' => 'aztec',
      'EAN13' || 'ISBN' || 'EAN-13' => 'ean13',
      'EAN8' || 'EAN-8' => 'ean8',
      'UPCA' || 'UPC-A' => 'upcA',
      'UPCE' || 'UPC-E' => 'upcE',
      'Code128' => 'code128',
      'Code39' || 'Code39Std' || 'Code39Ext' || 'Code32' || 'PZN' => 'code39',
      'Code93' => 'code93',
      'Codabar' => 'codabar',
      'ITF' || 'ITF14' => 'itf2of5',
      _ => 'unknown',
    };

/// 原生 BarcodeDetector 格式名 → 本專案格式代碼。
String _nativeFormatToCode(String format) => switch (format) {
      'qr_code' => 'qrCode',
      'data_matrix' => 'dataMatrix',
      'pdf417' => 'pdf417',
      'aztec' => 'aztec',
      'ean_13' => 'ean13',
      'ean_8' => 'ean8',
      'upc_a' => 'upcA',
      'upc_e' => 'upcE',
      'code_128' => 'code128',
      'code_39' => 'code39',
      'code_93' => 'code93',
      'codabar' => 'codabar',
      'itf' => 'itf2of5',
      _ => 'unknown',
    };
