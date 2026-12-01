import 'package:flutter_test/flutter_test.dart';
import 'package:qr_scanner/models/scan_record.dart';

void main() {
  group('ScanRecord', () {
    test('create 產生唯一 id 與完整欄位', () {
      final a = ScanRecord.create(content: 'hello', format: 'qrCode');
      final b = ScanRecord.create(content: 'hello', format: 'qrCode');
      expect(a.id, isNotEmpty);
      expect(b.id, isNotEmpty);
      expect(a.id, isNot(b.id));
      expect(a.content, 'hello');
      expect(a.format, 'qrCode');
      expect(a.timestamp, isA<DateTime>());
    });

    test('toJson / fromJson roundtrip', () {
      final original = ScanRecord.create(
        content: 'https://example.com/path?q=1',
        format: 'qrCode',
        timestamp: DateTime.fromMillisecondsSinceEpoch(1700000000000),
      );
      final restored = ScanRecord.fromJson(original.toJson());
      expect(restored, equals(original));
      expect(restored.timestamp, original.timestamp);
    });

    test('fromJson 容錯：缺欄位時使用預設值不拋錯', () {
      final record = ScanRecord.fromJson({});
      expect(record.id, '');
      expect(record.content, '');
      expect(record.format, 'unknown');
      expect(
        record.timestamp,
        DateTime.fromMillisecondsSinceEpoch(0),
      );
    });

    test('toString 包含內容與格式', () {
      final record = ScanRecord.create(content: 'ABC', format: 'code128');
      expect(record.toString(), contains('ABC'));
      expect(record.toString(), contains('code128'));
    });
  });
}
