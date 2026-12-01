import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_scanner/services/barcode_format_util.dart';

void main() {
  group('BarcodeFormatUtil', () {
    test('supportedFormats 共 13 種（4 二維 + 9 一維）', () {
      expect(BarcodeFormatUtil.supportedFormats.length, 13);
      final count2D =
          BarcodeFormatUtil.supportedFormats.where(BarcodeFormatUtil.is2D).length;
      final count1D =
          BarcodeFormatUtil.supportedFormats.where(BarcodeFormatUtil.is1D).length;
      expect(count2D, 4);
      expect(count1D, 9);
    });

    test('supportedFormats 內容正確且無重複', () {
      final names = BarcodeFormatUtil.supportedFormats.map((f) => f.name).toSet();
      expect(names.length, 13);
      expect(
        names,
        containsAll([
          'qrCode',
          'dataMatrix',
          'pdf417',
          'aztec',
          'ean13',
          'ean8',
          'upcA',
          'upcE',
          'code128',
          'code39',
          'code93',
          'codabar',
          'itf2of5',
        ]),
      );
    });

    test('displayName 涵蓋全部支援格式且名稱正確', () {
      final expectations = {
        BarcodeFormat.qrCode: 'QR Code',
        BarcodeFormat.dataMatrix: 'Data Matrix',
        BarcodeFormat.pdf417: 'PDF417',
        BarcodeFormat.aztec: 'Aztec',
        BarcodeFormat.ean13: 'EAN-13',
        BarcodeFormat.ean8: 'EAN-8',
        BarcodeFormat.upcA: 'UPC-A',
        BarcodeFormat.upcE: 'UPC-E',
        BarcodeFormat.code128: 'Code 128',
        BarcodeFormat.code39: 'Code 39',
        BarcodeFormat.code93: 'Code 93',
        BarcodeFormat.codabar: 'Codabar',
        BarcodeFormat.itf2of5: 'ITF',
      };
      for (final entry in expectations.entries) {
        expect(
          BarcodeFormatUtil.displayName(entry.key),
          entry.value,
          reason: '${entry.key.name} 的顯示名稱應為 ${entry.value}',
        );
      }
    });

    test('displayNameOfCode 以代碼字串取名；未知代碼原樣回傳', () {
      expect(BarcodeFormatUtil.displayNameOfCode('qrCode'), 'QR Code');
      expect(BarcodeFormatUtil.displayNameOfCode('upcA'), 'UPC-A');
      expect(BarcodeFormatUtil.displayNameOfCode('itf2of5'), 'ITF');
      expect(BarcodeFormatUtil.displayNameOfCode('nonsense'), 'nonsense');
    });

    test('formatFromCode 還原 enum；未知回傳 unknown', () {
      expect(BarcodeFormatUtil.formatFromCode('ean13'), BarcodeFormat.ean13);
      expect(
        BarcodeFormatUtil.formatFromCode('nonsense'),
        BarcodeFormat.unknown,
      );
    });

    test('is2D / is1D 分類正確', () {
      expect(BarcodeFormatUtil.is2D(BarcodeFormat.qrCode), isTrue);
      expect(BarcodeFormatUtil.is2D(BarcodeFormat.dataMatrix), isTrue);
      expect(BarcodeFormatUtil.is2D(BarcodeFormat.pdf417), isTrue);
      expect(BarcodeFormatUtil.is2D(BarcodeFormat.aztec), isTrue);
      expect(BarcodeFormatUtil.is2D(BarcodeFormat.ean13), isFalse);
      expect(BarcodeFormatUtil.is2D(BarcodeFormat.code128), isFalse);
      expect(BarcodeFormatUtil.is1D(BarcodeFormat.ean13), isTrue);
      expect(BarcodeFormatUtil.is1D(BarcodeFormat.itf2of5), isTrue);
      expect(BarcodeFormatUtil.is1D(BarcodeFormat.qrCode), isFalse);
    });

    test('scannerFormats 為空清單（偵測全部格式）', () {
      expect(BarcodeFormatUtil.scannerFormats, isEmpty);
    });
  });
}
