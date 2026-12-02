import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../src/pairing_service.dart';

/// 配對對話框（B2.2）。
///
/// 顯示：配對 QR Code（含 token）+ 6 位配對碼 + 位址資訊。
/// QR 為 `wss://` 時顯示 Tunnel 標記；為 `ws://` 時警告 HTTPS 頁無法直連。
class PairingDialog extends StatelessWidget {
  /// 建構。
  const PairingDialog({
    super.key,
    required this.pairingUrl,
    required this.token,
    required this.localAddress,
    required this.tunnelHost,
  });

  /// 配對 URL（ws:// 或 wss://，含 token）。
  final String pairingUrl;

  /// 6 位配對碼。
  final String token;

  /// 區網位址顯示。
  final String localAddress;

  /// Tunnel 主機名（空 = 未設定）。
  final String tunnelHost;

  @override
  Widget build(BuildContext context) {
    final isWss = pairingUrl.startsWith('wss://');
    return AlertDialog(
      title: const Text('配對手機'),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              child: QrImageView(
                data: pairingUrl,
                size: 220,
                backgroundColor: Colors.white,
              ),
            ),
            const SizedBox(height: 16),
            Text('配對碼', style: Theme.of(context).textTheme.bodySmall),
            Text(
              token,
              style: Theme.of(context).textTheme.displaySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: 8,
                  ),
            ),
            const SizedBox(height: 12),
            Text(
              '手機 App →「連接電腦」→ 掃描此 QR Code',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            SelectableText(
              pairingUrl,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (!isWss) ...[
              const SizedBox(height: 8),
              Text(
                '⚠️ 此 QR 是 ws:// — HTTPS 手機頁面無法直連，'
                '請確認 Tunnel 已啟動（QR 應為 wss://）。',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: Colors.red),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('完成'),
        ),
      ],
    );
  }
}

/// 配對服務 + 位址工具（供 UI 組合 QR 內容）。
///
/// 優先順序：
/// 1. 自動 quick tunnel（`autoTunnelUrl`，wss）
/// 2. 手動設定的具名 tunnel（`tunnelHost`，wss）
/// 3. 區網 ws（僅本機 HTTP 頁可用；HTTPS PWA 會被 mixed content 封鎖）
Uri buildPairingUri({
  required PairingService pairing,
  required bool useTunnel,
  required String tunnelHost,
  required String lanAddress,
  required int port,
  String? autoTunnelUrl,
}) {
  final token = pairing.token ?? '';
  if (autoTunnelUrl != null && autoTunnelUrl.isNotEmpty) {
    return Uri.parse('$autoTunnelUrl?token=$token');
  }
  if (useTunnel && tunnelHost.isNotEmpty) {
    return Uri(
      scheme: 'wss',
      host: tunnelHost,
      port: 443,
      queryParameters: {'token': token},
    );
  }
  final host = lanAddress.split(':').first;
  return Uri(
    scheme: 'ws',
    host: host,
    port: port,
    queryParameters: {'token': token},
  );
}
