import 'package:mobile_scanner/mobile_scanner.dart';

/// 條碼格式工具：支援格式清單、顯示名稱、一維／二維分類。
abstract final class BarcodeFormatUtil {
  /// 本 App 支援的 13 種格式（4 二維 + 9 一維）。
  ///
  /// 順序即 UI 顯示順序。
  static const List<BarcodeFormat> supportedFormats = [
    // 二維
    BarcodeFormat.qrCode,
    BarcodeFormat.dataMatrix,
    BarcodeFormat.pdf417,
    BarcodeFormat.aztec,
    // 一維
    BarcodeFormat.ean13,
    BarcodeFormat.ean8,
    BarcodeFormat.upcA,
    BarcodeFormat.upcE,
    BarcodeFormat.code128,
    BarcodeFormat.code39,
    BarcodeFormat.code93,
    BarcodeFormat.codabar,
    BarcodeFormat.itf2of5,
  ];

  /// 需要傳給 MobileScanner 的 formats（empty = 全部偵測）。
  ///
  /// 這裡刻意回傳**空清單**：偵測所有 mobile_scanner 支援的格式，
  /// 避免廠商實作差異漏掃；格式過濾只影響 UI 顯示與紀錄。
  static const List<BarcodeFormat> scannerFormats = [];

  /// 格式的顯示名稱。
  static String displayName(BarcodeFormat format) => switch (format) {
        BarcodeFormat.qrCode => 'QR Code',
        BarcodeFormat.dataMatrix => 'Data Matrix',
        BarcodeFormat.pdf417 => 'PDF417',
        BarcodeFormat.aztec => 'Aztec',
        BarcodeFormat.ean13 => 'EAN-13',
        BarcodeFormat.ean8 => 'EAN-8',
        BarcodeFormat.upcA => 'UPC-A',
        BarcodeFormat.upcE => 'UPC-E',
        BarcodeFormat.code128 => 'Code 128',
        BarcodeFormat.code39 => 'Code 39',
        BarcodeFormat.code93 => 'Code 93',
        BarcodeFormat.codabar => 'Codabar',
        BarcodeFormat.itf2of5 => 'ITF',
        _ => '未知格式',
      };

  /// 以格式代碼字串（`BarcodeFormat.name`）取得顯示名稱。
  static String displayNameOfCode(String code) {
    for (final format in BarcodeFormat.values) {
      if (format.name == code) return displayName(format);
    }
    return code;
  }

  /// 以格式代碼字串（`BarcodeFormat.name`）還原 [BarcodeFormat]，
  /// 找不到時回傳 [BarcodeFormat.unknown]。
  static BarcodeFormat formatFromCode(String code) {
    for (final format in BarcodeFormat.values) {
      if (format.name == code) return format;
    }
    return BarcodeFormat.unknown;
  }

  /// 是否為一維條碼。
  static bool is1D(BarcodeFormat format) =>
      supportedFormats.contains(format) && !is2D(format);

  /// 是否為二維條碼。
  static bool is2D(BarcodeFormat format) => switch (format) {
        BarcodeFormat.qrCode ||
        BarcodeFormat.dataMatrix ||
        BarcodeFormat.pdf417 ||
        BarcodeFormat.aztec =>
          true,
        _ => false,
      };
}
