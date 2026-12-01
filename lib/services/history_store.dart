import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/scan_record.dart';

/// 掃描紀錄持久化：存於 localStorage（Web）／SharedPreferences（其他平台）。
///
/// - 上限 [maxRecords] 筆，超過時淘汰最舊的。
/// - 一律以「新 → 舊」排序儲存與回傳。
class HistoryStore {
  /// 儲存用的 SharedPreferences key。
  static const String storageKey = 'scan_history';

  /// 紀錄上限。
  static const int maxRecords = 500;

  final SharedPreferencesAsync _prefs;

  HistoryStore({SharedPreferencesAsync? prefs})
      : _prefs = prefs ?? SharedPreferencesAsync();

  /// 讀取全部紀錄（新 → 舊）。
  Future<List<ScanRecord>> load() async {
    final raw = await _prefs.getString(storageKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<Object?>;
      final records = [
        for (final item in list)
          if (item is Map) ScanRecord.fromJson(item.cast<String, Object?>()),
      ];
      return _sortAndCap(records);
    } on FormatException {
      return [];
    }
  }

  /// 新增一筆紀錄（排在最前面），回傳儲存後的清單。
  Future<List<ScanRecord>> add(ScanRecord record) async {
    final records = await load();
    // 同內容且 60 秒內的重複項先移除，避免快速連掃產生多筆。
    records.removeWhere((r) =>
        r.content == record.content &&
        record.timestamp.difference(r.timestamp).inSeconds.abs() < 60);
    records.insert(0, record);
    return _save(_sortAndCap(records));
  }

  /// 刪除指定 id 的紀錄。
  Future<List<ScanRecord>> remove(String id) async {
    final records = await load();
    records.removeWhere((r) => r.id == id);
    return _save(records);
  }

  /// 清空全部紀錄。
  Future<List<ScanRecord>> clear() async {
    await _prefs.remove(storageKey);
    return [];
  }

  /// 依內容或格式關鍵字過濾（不分大小寫）。
  static List<ScanRecord> search(List<ScanRecord> records, String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return records;
    return [
      for (final r in records)
        if (r.content.toLowerCase().contains(q) ||
            r.format.toLowerCase().contains(q))
          r,
    ];
  }

  Future<List<ScanRecord>> _save(List<ScanRecord> records) async {
    await _prefs.setString(
      storageKey,
      jsonEncode([for (final r in records) r.toJson()]),
    );
    return records;
  }

  /// 排序（新 → 舊）並裁切到上限。
  static List<ScanRecord> _sortAndCap(List<ScanRecord> records) {
    final sorted = [...records]
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return sorted.length > maxRecords ? sorted.sublist(0, maxRecords) : sorted;
  }
}
