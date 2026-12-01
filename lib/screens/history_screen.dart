import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/scan_record.dart';
import '../services/barcode_format_util.dart';
import '../services/history_store.dart';

/// 掃描紀錄頁（A3）。
///
/// - A3.1 本機保存（最新 500 筆，新 → 舊）
/// - A3.2 搜尋（依內容或格式過濾）
/// - A3.3 單筆複製（含成功回饋）
/// - A3.4 滑動刪除；清空需確認對話框
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final HistoryStore _store = HistoryStore();
  final TextEditingController _searchController = TextEditingController();
  List<ScanRecord> _records = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    final records = await _store.load();
    if (!mounted) return;
    setState(() {
      _records = records;
      _loading = false;
    });
  }

  List<ScanRecord> get _filtered =>
      HistoryStore.search(_records, _searchController.text);

  Future<void> _copy(ScanRecord record) async {
    await Clipboard.setData(ClipboardData(text: record.content));
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('已複製到剪貼簿')));
    }
  }

  Future<void> _delete(ScanRecord record) async {
    final records = await _store.remove(record.id);
    if (mounted) setState(() => _records = records);
  }

  Future<void> _clearAll() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('清空所有紀錄？'),
        content: Text('將刪除全部 ${_records.length} 筆掃描紀錄，此操作無法復原。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      final records = await _store.clear();
      if (mounted) setState(() => _records = records);
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filtered;
    return Scaffold(
      appBar: AppBar(
        title: const Text('掃描紀錄'),
        actions: [
          if (_records.isNotEmpty)
            IconButton(
              tooltip: '清空所有紀錄',
              onPressed: _clearAll,
              icon: const Icon(Icons.delete_sweep_rounded),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: TextField(
                    controller: _searchController,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: '搜尋內容或格式（如 ean、QR）',
                      prefixIcon: const Icon(Icons.search_rounded),
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      suffixIcon: _searchController.text.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.close_rounded),
                              onPressed: () {
                                _searchController.clear();
                                setState(() {});
                              },
                            ),
                    ),
                  ),
                ),
                Expanded(
                  child: filtered.isEmpty
                      ? Center(
                          child: Text(
                            _records.isEmpty ? '尚無掃描紀錄' : '找不到符合的紀錄',
                            style: Theme.of(context).textTheme.bodyLarge,
                          ),
                        )
                      : ListView.separated(
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (context, index) {
                            final record = filtered[index];
                            return Dismissible(
                              key: ValueKey(record.id),
                              direction: DismissDirection.endToStart,
                              background: Container(
                                color: Theme.of(context).colorScheme.error,
                                alignment: Alignment.centerRight,
                                padding: const EdgeInsets.only(right: 24),
                                child: const Icon(
                                  Icons.delete_rounded,
                                  color: Colors.white,
                                ),
                              ),
                              onDismissed: (_) => _delete(record),
                              child: ListTile(
                                title: Text(
                                  record.content,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: Text(
                                  '${BarcodeFormatUtil.displayNameOfCode(record.format)}'
                                  '・${_formatTime(record.timestamp)}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                leading: Icon(
                                  BarcodeFormatUtil.is2D(
                                    BarcodeFormatUtil.formatFromCode(
                                      record.format,
                                    ),
                                  )
                                      ? Icons.grid_on_rounded
                                      : Icons.barcode_reader,
                                ),
                                trailing: IconButton(
                                  icon: const Icon(Icons.copy_rounded),
                                  tooltip: '複製',
                                  onPressed: () => _copy(record),
                                ),
                                onTap: () => _copy(record),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }

  String _formatTime(DateTime time) {
    final now = DateTime.now();
    final diff = now.difference(time);
    if (diff.inSeconds < 60) return '剛剛';
    if (diff.inMinutes < 60) return '${diff.inMinutes} 分鐘前';
    if (diff.inDays < 1 && now.day == time.day) {
      return '${time.hour.toString().padLeft(2, '0')}:'
          '${time.minute.toString().padLeft(2, '0')}';
    }
    return '${time.year}/${time.month}/${time.day} '
        '${time.hour.toString().padLeft(2, '0')}:'
        '${time.minute.toString().padLeft(2, '0')}';
  }
}
