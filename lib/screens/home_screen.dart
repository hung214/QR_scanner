import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

import '../services/device_link.dart';
import 'gallery_scan_screen.dart';
import 'history_screen.dart';
import 'pair_screen.dart';
import 'scan_screen.dart';

/// 主畫面：功能入口 + HTTPS 環境檢查 + 連線狀態。
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  LinkStatus _linkStatus = LinkStatus.unpaired;

  @override
  void initState() {
    super.initState();
    // B2.3：啟動時載入配對資訊並自動重連上次設備。
    DeviceLink.instance.start();
    DeviceLink.instance.statusStream.listen((status) {
      if (mounted) setState(() => _linkStatus = status);
    });
  }

  bool get _isSecureContext {
    if (kIsWeb) {
      return web.window.isSecureContext ||
          web.window.location.hostname == 'localhost' ||
          web.window.location.hostname == '127.0.0.1';
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('通用條碼掃描器'),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          // HTTPS 環境檢查提示。
          if (!_isSecureContext) ...[
            Card(
              color: Theme.of(context).colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      color: Theme.of(context).colorScheme.onErrorContainer,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        '目前不是 HTTPS 環境，瀏覽器會封鎖相機。請以 https:// 開啟本頁。',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onErrorContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
          const SizedBox(height: 8),
          // 掃描。
          _BigButton(
            icon: Icons.qr_code_scanner_rounded,
            title: '掃描條碼',
            subtitle: '開啟相機即時掃描 QR Code 與一維條碼',
            color: Theme.of(context).colorScheme.primary,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const ScanScreen(),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _BigButton(
            icon: Icons.photo_camera_rounded,
            title: '拍照辨識',
            subtitle: '拍照或從相簿選照片解碼（不需相機權限）',
            color: Theme.of(context).colorScheme.tertiary,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const GalleryScanScreen(),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _BigButton(
            icon: Icons.history_rounded,
            title: '掃描紀錄',
            subtitle: '搜尋、複製、刪除本機保存的紀錄（最新 500 筆）',
            color: Theme.of(context).colorScheme.secondary,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const HistoryScreen(),
              ),
            ),
          ),
          const SizedBox(height: 12),
          // B2.3 連接電腦入口（含連線狀態）。
          _BigButton(
            icon: Icons.computer_rounded,
            title: '連接電腦',
            subtitle: _linkSubtitle(),
            color: Colors.green.shade700,
            badge: _linkStatus == LinkStatus.connected,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const PairScreen(),
              ),
            ),
          ),
          const SizedBox(height: 24),
          Center(
            child: Text(
              '支援 13 種格式：QR Code、Data Matrix、PDF417、Aztec、'
              'EAN-13、EAN-8、UPC-A、UPC-E、Code 128、Code 39、Code 93、'
              'Codabar、ITF',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }

  String _linkSubtitle() => switch (_linkStatus) {
        LinkStatus.connected => '已連線，掃描結果將自動輸入',
        LinkStatus.connecting => '連線中…',
        LinkStatus.disconnected => '已中斷，自動重連中…',
        LinkStatus.unpaired => '配對電腦後可自動輸入掃描結果',
      };
}

class _BigButton extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;
  final bool badge;

  const _BigButton({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
    this.badge = false,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 1,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Icon(icon, size: 40, color: color),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          title,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        if (badge) ...[
                          const SizedBox(width: 8),
                          Container(
                            width: 10,
                            height: 10,
                            decoration: const BoxDecoration(
                              color: Colors.green,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
      ),
    );
  }
}
