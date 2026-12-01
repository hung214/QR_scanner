import 'package:flutter_test/flutter_test.dart';
import 'package:qr_scanner/models/scan_record.dart';
import 'package:qr_scanner/services/history_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// 建立以 in-memory 後端支撐的 [HistoryStore]（測試用）。
HistoryStore makeStore() {
  SharedPreferencesAsyncPlatform.instance =
      InMemorySharedPreferencesAsync.empty();
  return HistoryStore(prefs: SharedPreferencesAsync());
}

void main() {

  group('HistoryStore', () {
    test('空儲存：load 回傳空清單', () async {
      final store = makeStore();
      expect(await store.load(), isEmpty);
    });

    test('add 新紀錄排在最前（新 → 舊排序）', () async {
      final store = makeStore();
      final r1 = ScanRecord.create(
        content: 'first',
        format: 'qrCode',
        timestamp: DateTime.fromMillisecondsSinceEpoch(1000),
      );
      final r2 = ScanRecord.create(
        content: 'second',
        format: 'ean13',
        timestamp: DateTime.fromMillisecondsSinceEpoch(2000),
      );
      await store.add(r1);
      final records = await store.add(r2);
      expect(records.first.content, 'second');
      expect(records.last.content, 'first');
      expect((await store.load()).length, 2);
    });

    test('add 淘汰最舊紀錄（上限 500 筆）', () async {
      final store = makeStore();
      for (var i = 0; i < HistoryStore.maxRecords + 10; i++) {
        await store.add(
          ScanRecord.create(
            content: 'item-$i',
            format: 'qrCode',
            timestamp: DateTime.fromMillisecondsSinceEpoch(i * 1000),
          ),
        );
      }
      final records = await store.load();
      expect(records.length, HistoryStore.maxRecords);
      // 最新的在最前、最舊的被淘汰。
      expect(records.first.content, 'item-${HistoryStore.maxRecords + 9}');
      expect(records.any((r) => r.content == 'item-0'), isFalse);
    });

    test('add 對 60 秒內的同內容去重（覆蓋而非新增）', () async {
      final store = makeStore();
      final base = DateTime.fromMillisecondsSinceEpoch(100000);
      await store.add(
        ScanRecord.create(
          content: 'same-content',
          format: 'qrCode',
          timestamp: base,
        ),
      );
      final records = await store.add(
        ScanRecord.create(
          content: 'same-content',
          format: 'qrCode',
          timestamp: base.add(const Duration(seconds: 30)),
        ),
      );
      expect(records.length, 1);
      expect(
        records.first.timestamp,
        base.add(const Duration(seconds: 30)),
      );
    });

    test('remove 刪除指定 id', () async {
      final store = makeStore();
      final r1 = ScanRecord.create(content: 'a', format: 'qrCode');
      final r2 = ScanRecord.create(content: 'b', format: 'ean13');
      await store.add(r1);
      await store.add(r2);
      final records = await store.remove(r1.id);
      expect(records.length, 1);
      expect(records.first.content, 'b');
      expect(records.any((r) => r.id == r1.id), isFalse);
    });

    test('clear 清空全部', () async {
      final store = makeStore();
      await store.add(ScanRecord.create(content: 'a', format: 'qrCode'));
      await store.add(ScanRecord.create(content: 'b', format: 'qrCode'));
      final records = await store.clear();
      expect(records, isEmpty);
      expect(await store.load(), isEmpty);
    });

    test('search 依內容或格式過濾（不分大小寫）', () {
      final records = [
        ScanRecord.create(content: 'https://example.com', format: 'qrCode'),
        ScanRecord.create(content: '4712345678901', format: 'ean13'),
        ScanRecord.create(content: 'HELLO-123', format: 'code128'),
      ];
      expect(HistoryStore.search(records, 'example').length, 1);
      expect(HistoryStore.search(records, 'EAN').length, 1);
      expect(HistoryStore.search(records, 'hello').length, 1);
      expect(HistoryStore.search(records, '').length, 3);
      expect(HistoryStore.search(records, 'zzz'), isEmpty);
    });

    test('load 容錯：儲存內容損毀（非 JSON）時回傳空清單不拋錯', () async {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.withData({
        'scan_history': 'not-a-json',
      });
      final store = HistoryStore(prefs: SharedPreferencesAsync());
      expect(await store.load(), isEmpty);
    });
  });
}
