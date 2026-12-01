import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

import '../models/scan_record.dart';
import '../services/device_link.dart';
import '../services/history_store.dart';
import '../services/image_qr_scanner.dart';
import '../services/scan_feedback.dart';
import '../widgets/result_dialog.dart';

/// 拍照辨識／相簿解碼（A1.6）。
///
/// 走 `<input type="file">`：
/// - 「拍照辨識」：`capture="environment"` 直接開後置鏡頭（可變焦）；
/// - 「從相簿選擇」：開啟相簿。
/// 兩者皆**不需相機權限**（只讀取拍攝／挑選的照片檔案）。
class GalleryScanScreen extends StatefulWidget {
  const GalleryScanScreen({super.key});

  @override
  State<GalleryScanScreen> createState() => _GalleryScanScreenState();
}

class _GalleryScanScreenState extends State<GalleryScanScreen> {
  final HistoryStore _history = HistoryStore();
  bool _decoding = false;
  Uint8List? _previewBytes;

  /// 檔案輸入元素的 id（掛在頁面 DOM，Flutter 之外）。
  static const String _cameraInputId = 'qr-camera-input';
  static const String _galleryInputId = 'qr-gallery-input';

  @override
  void initState() {
    super.initState();
    // 預先注入兩個 file input（拍照 + 相簿），點擊按鈕時觸發。
    // 僅 Web 環境操作 DOM（非 Web 測試／平台安全防護）。
    if (kIsWeb) {
      _ensureInput(_cameraInputId, capture: true);
      _ensureInput(_galleryInputId, capture: false);
    }
  }

  @override
  void dispose() {
    if (kIsWeb) {
      for (final id in [_cameraInputId, _galleryInputId]) {
        final el = web.document.getElementById(id);
        el?.remove();
      }
    }
    super.dispose();
  }

  void _ensureInput(String id, {required bool capture}) {
    if (web.document.getElementById(id) != null) return;
    final input = web.HTMLInputElement()
      ..type = 'file'
      ..accept = 'image/*'
      ..id = id
      ..style.display = 'none';
    if (capture) input.setAttribute('capture', 'environment');
    input.onchange = ((web.Event event) {
      final files = (event.target as web.HTMLInputElement).files;
      if (files == null || files.length == 0) return;
      final file = files.item(0);
      if (file == null) return;
      _decodeFile(file);
    }.toJS);
    web.document.body?.appendChild(input);
  }

  void _triggerInput(String id) {
    if (!kIsWeb) return;
    (web.document.getElementById(id) as web.HTMLInputElement?)?.click();
  }

  Future<void> _decodeFile(web.File file) async {
    setState(() => _decoding = true);
    try {
      final buffer = await file.arrayBuffer().toDart;
      final bytes = buffer.toDart.asUint8List();
      if (!mounted) return;
      setState(() => _previewBytes = bytes);

      final result = await decodeImage(
        bytes,
        mime: file.type.isEmpty ? 'image/png' : file.type,
      );
      if (!mounted) return;
      if (result == null) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(content: Text('照片中找不到條碼，請重試（光線充足、對焦清晰效果較佳）')),
          );
        return;
      }

      await vibrate();
      await beep();
      final record = ScanRecord.create(
        content: result.content,
        format: result.formatCode,
      );
      await _history.add(record);
      DeviceLink.instance.sendScan(record);

      if (!mounted) return;
      await showScanResultDialog(
        context,
        content: result.content,
        formatCode: result.formatCode,
        onResume: () {},
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text('解碼失敗：$e')));
      }
    } finally {
      // 清空 input 讓同一檔案可重複選擇。
      if (kIsWeb) {
        for (final id in [_cameraInputId, _galleryInputId]) {
          (web.document.getElementById(id) as web.HTMLInputElement?)
              ?.value = '';
        }
      }
      if (mounted) setState(() => _decoding = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('拍照辨識')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_previewBytes != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Image.memory(
                    _previewBytes!,
                    width: 260,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(height: 24),
              ] else ...[
                Icon(
                  Icons.photo_camera_rounded,
                  size: 88,
                  color: Theme.of(context).colorScheme.primary.withAlpha(140),
                ),
                const SizedBox(height: 16),
                Text(
                  '拍下或挑選含條碼的照片',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  '不需要相機權限；變焦請用拍照辨識',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: 28),
              FilledButton.icon(
                onPressed: _decoding ? null : () => _triggerInput(_cameraInputId),
                icon: const Icon(Icons.photo_camera_rounded),
                label: const Text('拍照辨識'),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed:
                    _decoding ? null : () => _triggerInput(_galleryInputId),
                icon: const Icon(Icons.photo_library_rounded),
                label: const Text('從相簿選擇'),
              ),
              if (_decoding) ...[
                const SizedBox(height: 20),
                const CircularProgressIndicator(),
                const SizedBox(height: 8),
                const Text('解碼中…'),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
