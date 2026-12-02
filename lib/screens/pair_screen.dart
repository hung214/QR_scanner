import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../services/device_link.dart';

/// 裝置配對頁（B2.3）。
///
/// - 掃桌機代理的 QR Code（`ws://…?token=…` 或 `wss://…?token=…`）
/// - 或手動輸入位址 + 6 位配對碼
/// - 顯示連線狀態；已配對時可解除配對
/// - 配對資訊自動保存，開啟 App 自動重連（見 [DeviceLink]）
class PairScreen extends StatefulWidget {
  const PairScreen({super.key});

  @override
  State<PairScreen> createState() => _PairScreenState();
}

class _PairScreenState extends State<PairScreen> {
  final DeviceLink _link = DeviceLink.instance;
  final _addressController = TextEditingController();
  final _codeController = TextEditingController();
  bool _pairing = false;
  LinkStatus _status = LinkStatus.unpaired;

  @override
  void initState() {
    super.initState();
    _status = _link.status;
    _link.statusStream.listen((status) {
      if (mounted) setState(() => _status = status);
    });
  }

  @override
  void dispose() {
    _addressController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  bool _isScanningQr = false;

  /// 掃描代理 QR：內嵌一個 QR-only 掃描器。
  void _openQrScanner() {
    setState(() => _isScanningQr = true);
  }

  Future<void> _onQrDetect(BarcodeCapture capture) async {
    if (!_isScanningQr) return;
    for (final barcode in capture.barcodes) {
      final value = barcode.rawValue;
      if (value == null || !value.startsWith('ws://') && !value.startsWith('wss://')) {
        continue;
      }
      setState(() => _isScanningQr = false);
      await _pairWith(() => _link.pairFromQr(value));
      return;
    }
  }

  Future<void> _pairManually() async {
    final address = _addressController.text.trim();
    final code = _codeController.text.trim();
    if (address.isEmpty || code.length != 6) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('請輸入位址與 6 位配對碼')));
      return;
    }
    await _pairWith(() => _link.pairManually(address, code));
  }

  Future<void> _pairWith(Future<bool> Function() action) async {
    setState(() => _pairing = true);
    final ok = await action();
    if (!mounted) return;
    setState(() => _pairing = false);
    final reason = _link.lastError;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? '配對成功！掃描結果將自動輸入到電腦'
                : reason ?? '配對失敗，請確認代理程式已啟動且配對碼正確',
          ),
          duration: const Duration(seconds: 5),
        ),
      );
  }

  Future<void> _unpair() async {
    await _link.unpair();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final paired = _link.paired;
    return Scaffold(
      appBar: AppBar(title: const Text('連接電腦')),
      body: _isScanningQr
          ? _buildQrScanner()
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                // 連線狀態卡。
                _StatusCard(status: _status, paired: paired),
                const SizedBox(height: 24),
                if (paired != null) ...[
                  FilledButton.tonalIcon(
                    onPressed: _unpair,
                    icon: const Icon(Icons.link_off_rounded),
                    label: const Text('解除配對'),
                  ),
                ] else ...[
                  // 掃 QR 配對。
                  FilledButton.icon(
                    onPressed: _pairing ? null : _openQrScanner,
                    icon: const Icon(Icons.qr_code_scanner_rounded),
                    label: const Text('掃描電腦上的 QR Code'),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      const Expanded(child: Divider()),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Text('或', style: Theme.of(context).textTheme.bodySmall),
                      ),
                      const Expanded(child: Divider()),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Text('手動輸入', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _addressController,
                    decoration: const InputDecoration(
                      labelText: '代理位址',
                      hintText: '192.168.1.10:8787 或 wss://xxx.trycloudflare.com',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _codeController,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    decoration: const InputDecoration(
                      labelText: '6 位配對碼',
                      border: OutlineInputBorder(),
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _pairing ? null : _pairManually,
                    child: Text(_pairing ? '配對中…' : '配對'),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    '提示：先在電腦啟動「條碼代理程式」，它會顯示 QR Code 與配對碼。',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ],
            ),
    );
  }

  Widget _buildQrScanner() => Stack(
        fit: StackFit.expand,
        children: [
          // 掃配對 QR：只認 ws://、wss:// 開頭的內容。
          MobileScanner(
            onDetect: _onQrDetect,
            fit: BoxFit.cover,
          ),
          SafeArea(
            child: Column(
              children: [
                Align(
                  alignment: Alignment.topLeft,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: IconButton.filledTonal(
                      onPressed: () => setState(() => _isScanningQr = false),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.all(12),
                  color: Colors.black54,
                  child: const Text(
                    '對準電腦上顯示的配對 QR Code',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
}

/// 連線狀態卡。
class _StatusCard extends StatelessWidget {
  final LinkStatus status;
  final PairedDevice? paired;

  const _StatusCard({required this.status, required this.paired});

  @override
  Widget build(BuildContext context) {
    final device = paired;
    final (icon, color) = switch (status) {
      LinkStatus.connected => (Icons.computer_rounded, Colors.green),
      LinkStatus.connecting => (Icons.sync_rounded, Colors.orange),
      LinkStatus.disconnected => (Icons.link_off_rounded, Colors.red),
      LinkStatus.unpaired => (Icons.computer_rounded, Colors.grey),
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(icon, color: color, size: 36),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    switch (status) {
                      LinkStatus.connected => '已連線',
                      LinkStatus.connecting => '連線中',
                      LinkStatus.disconnected => '已中斷',
                      LinkStatus.unpaired => '未配對',
                    },
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(color: color, fontWeight: FontWeight.w600),
                  ),
                  if (device != null && status != LinkStatus.unpaired)
                    Text(
                      device.address,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
