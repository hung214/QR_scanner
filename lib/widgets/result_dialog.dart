import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/barcode_format_util.dart';

/// 掃描結果全螢幕 Dialog（A1.2）。
///
/// 內容：格式標籤 + 可選取內容 + 複製 + 「繼續掃描」。
/// 關閉時回呼 [onResume]（由呼叫端恢復相機）。
Future<void> showScanResultDialog(
  BuildContext context, {
  required String content,
  required String formatCode,
  required VoidCallback onResume,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.black87,
    builder: (context) => PopScope(
      canPop: false,
      child: Dialog(
        backgroundColor: Colors.transparent,
        child: _ResultCard(
          content: content,
          formatCode: formatCode,
          onResume: onResume,
        ),
      ),
    ),
  );
}

class _ResultCard extends StatelessWidget {
  final String content;
  final String formatCode;
  final VoidCallback onResume;

  const _ResultCard({
    required this.content,
    required this.formatCode,
    required this.onResume,
  });

  @override
  Widget build(BuildContext context) {
    final formatName = BarcodeFormatUtil.displayNameOfCode(formatCode);
    return Card(
      color: Theme.of(context).colorScheme.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 格式標籤
            Align(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: Theme.of(context)
                      .colorScheme
                      .primaryContainer
                      .withAlpha(120),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  formatName,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: Theme.of(context).colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            // 內容（可選取）
            Container(
              constraints: const BoxConstraints(maxHeight: 220),
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Theme.of(context)
                    .colorScheme
                    .surfaceContainerHighest
                    .withAlpha(90),
                borderRadius: BorderRadius.circular(12),
              ),
              child: SingleChildScrollView(
                child: SelectableText(
                  content,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ),
            const SizedBox(height: 24),
            // 複製
            FilledButton.tonalIcon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: content));
                if (context.mounted) {
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      const SnackBar(content: Text('已複製到剪貼簿')),
                    );
                }
              },
              icon: const Icon(Icons.copy_rounded),
              label: const Text('複製內容'),
            ),
            const SizedBox(height: 12),
            // 繼續掃描
            FilledButton.icon(
              onPressed: () {
                Navigator.of(context).pop();
                onResume();
              },
              icon: const Icon(Icons.qr_code_scanner_rounded),
              label: const Text('繼續掃描'),
            ),
          ],
        ),
      ),
    );
  }
}
