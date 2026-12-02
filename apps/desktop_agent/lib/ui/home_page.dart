import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:protocol/protocol.dart';

import '../src/agent_server.dart';
import '../src/auto_start.dart';
import '../src/input_scheduler.dart';
import '../src/keyboard_simulator.dart';
import '../src/pairing_service.dart';
import '../src/scan_log.dart';
import '../src/settings_store.dart';
import '../src/system_helper.dart';
import '../src/tunnel_manager.dart';
import 'pairing_dialog.dart';

/// Tunnel 狀態（UI 顯示）。
sealed class TunnelStatusState {
  const TunnelStatusState();
}

class TunnelStarting extends TunnelStatusState {
  const TunnelStarting();
}

class TunnelRunning extends TunnelStatusState {
  const TunnelRunning();
}

class TunnelFailed extends TunnelStatusState {
  const TunnelFailed(this.reason);
  final String reason;
}

/// 代理主畫面（B3.3）。
///
/// 區塊：服務控制（啟動/停止/配對 QR）、連線狀態、即時掃描紀錄、設定。
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final PairingService _pairing = PairingService();
  final AgentServer _server = AgentServer(pairing: PairingService());
  final TunnelManager _tunnel = TunnelManager();
  final SettingsStore _settings = SettingsStore();

  // 注意：AgentServer 需要與 _pairing 同一實例，改在建構後注入。
  bool _running = false;
  bool _loading = true;
  String? _clientName;
  String _lanAddress = '';
  String? _tunnelUrl;
  TunnelStatusState _tunnelStatus = const TunnelStarting();
  final List<ScanLogEntry> _log = [];
  StreamSubscription<LinkEvent>? _eventsSub;
  bool _accessibilityOk = true;

  /// 取得本機區網 IPv4（僅查詢一次，失敗回退 127.0.0.1）。
  static Future<String> _resolveLanIp() async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      for (final interface in interfaces) {
        for (final addr in interface.addresses) {
          if (!addr.isLoopback) return addr.address;
        }
      }
    } catch (_) {}
    return '127.0.0.1';
  }

  @override
  void initState() {
    super.initState();
    // 同一配對服務實例。
    _server.pairing = _pairing;
    _server.onScan = _onScan;
    _eventsSub = _server.events.listen(_onLinkEvent);
    _bootstrap().then((_) => _initTunnel());
    // Tunnel 跟著 App 生命週期（不隨服務啟停重建，避開 Cloudflare 429）。
  }

  /// 啟動 Cloudflare Quick Tunnel（B2.4）。
  ///
  /// HTTPS PWA 無法連 ws://（mixed content 政策），手機唯一可行通道
  /// 是 wss://。首次會自動下載 cloudflared；429 限流時顯示明確訊息。
  Future<void> _initTunnel() async {
    if (_settings.tunnelHostname.isNotEmpty) {
      // 具名 tunnel：使用者已設定固定主機，不需 quick tunnel。
      return;
    }
    setState(() => _tunnelStatus = const TunnelStarting());
    try {
      final url = await _tunnel.start(_settings.port);
      if (!mounted) return;
      setState(() {
        _tunnelUrl = url;
        _tunnelStatus =
            url == null ? const TunnelFailed('啟動逾時') : const TunnelRunning();
      });
    } on TunnelException catch (e) {
      if (mounted) setState(() => _tunnelStatus = TunnelFailed(e.message));
    }
  }

  Future<void> _bootstrap() async {
    await _settings.load();
    _lanAddress = await _resolveLanIp();
    if (mounted) {
      setState(() {
        _loading = false;
        _accessibilityOk = KeyboardSimulator.accessibilityGranted;
      });
    }
  }

  @override
  void dispose() {
    _eventsSub?.cancel();
    _server.stop();
    super.dispose();
  }

  void _onLinkEvent(LinkEvent event) {
    if (!mounted) return;
    switch (event) {
      case PairedEvent():
        setState(() => _clientName = event.deviceName);
        _showSnack('手機「${event.deviceName}」已配對連線');
      case DisconnectedEvent():
        setState(() => _clientName = null);
      case ScanReceivedEvent():
        // 由 onScan 統一處理紀錄。
        break;
    }
  }

  void _onScan(ScanEvent event) {
    final entry = ScanLogEntry.fromEvent(event);
    if (mounted) {
      setState(() {
        _log.insert(0, entry);
        if (_log.length > 200) _log.removeLast();
      });
    }
    _simulateTyping(entry);
  }

  /// B3.2：逐字輸入 + 後綴鍵。
  Future<void> _simulateTyping(ScanLogEntry entry) async {
    if (!_accessibilityOk) return;
    final inputs = InputScheduler.schedule(
      entry.content,
      suffix: _settings.suffixKey,
      charDelayMs: _settings.charDelayMs,
    );
    for (final input in inputs) {
      if (input.delayBefore > Duration.zero) {
        await Future<void>.delayed(input.delayBefore);
      }
      switch (input) {
        case CharInput(:final char):
          await KeyboardSimulator.typeText(char, delayBetween: Duration.zero);
        case KeyInput(:final key):
          await KeyboardSimulator.pressSpecialKey(key);
      }
    }
    if (mounted) setState(() => entry.typed = true);
  }

  Future<void> _startServer() async {
    // macOS 未授權輔助使用 → 提示但仍可啟動（只接收不輸入）。
    if (Platform.isMacOS) {
      _accessibilityOk = KeyboardSimulator.accessibilityGranted;
    }
    // 產生新配對碼。
    _pairing.regenerateToken();
    try {
      await _server.start(
        port: _settings.port,
        listenLan: _settings.listenLan,
      );
      if (mounted) setState(() => _running = true);
    } catch (e) {
      // 啟動失敗必須明確顯示原因（如 Sandbox 未授網路權限、埠被占用）。
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('服務啟動失敗'),
          content: SelectableText('$e'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('確定'),
            ),
          ],
        ),
      );
    }
  }

  Future<void> _stopServer() async {
    await _server.stop();
    if (mounted) {
      setState(() {
        _running = false;
        _clientName = null;
      });
    }
  }

  Future<void> _toggleServer() async =>
      _running ? _stopServer() : _startServer();

  void _showPairingDialog() {
    if (!_running) {
      _showSnack('請先啟動服務');
      return;
    }
    final uri = buildPairingUri(
      pairing: _pairing,
      useTunnel: _settings.tunnelHostname.isNotEmpty,
      tunnelHost: _settings.tunnelHostname,
      lanAddress: '$_lanAddress:${_settings.port}',
      port: _settings.port,
      autoTunnelUrl: _tunnelUrl,
    );
    showDialog<void>(
      context: context,
      builder: (context) => PairingDialog(
        pairingUrl: uri.toString(),
        token: _pairing.token ?? '',
        localAddress: '$_lanAddress:${_settings.port}',
        tunnelHost: _settings.tunnelHostname,
      ),
    );
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('條碼代理程式'),
        actions: [
          IconButton(
            tooltip: '配對手機',
            onPressed: _showPairingDialog,
            icon: const Icon(Icons.qr_code_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildServiceCard(),
          const SizedBox(height: 16),
          if (!_accessibilityOk && Platform.isMacOS) _buildAccessibilityWarning(),
          _buildConnectionCard(),
          const SizedBox(height: 16),
          _buildSettingsCard(),
          const SizedBox(height: 16),
          _buildLogCard(),
        ],
      ),
    );
  }

  Widget _buildServiceCard() => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    _running ? Icons.sensors_rounded : Icons.sensors_off_rounded,
                    color: _running ? Colors.green : Colors.grey,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _running
                        ? '服務運行中（${_server.boundAddress ?? ''}）'
                        : '服務已停止',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: _toggleServer,
                    child: Text(_running ? '停止' : '啟動服務'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                _running
                    ? '手機掃描配對 QR 後，掃描結果會自動輸入到目前聚焦的欄位。'
                    : '啟動後可配對手機；配對碼每次啟動重新產生。',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      );

  Widget _buildAccessibilityWarning() => Card(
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
                  'macOS 需授權「輔助使用」才能模擬鍵盤：系統設定 → 隱私權與安全性 → 輔助使用 → 勾選本程式。'
                  '（詳見 docs/DESKTOP.md）',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onErrorContainer,
                  ),
                ),
              ),
            ],
          ),
        ),
      );

  Widget _buildConnectionCard() => Card(
        child: ListTile(
          leading: Icon(
            _clientName != null ? Icons.smartphone_rounded : Icons.smartphone_outlined,
            color: _clientName != null ? Colors.green : Colors.grey,
            size: 36,
          ),
          title: Text(
            _clientName != null ? '已連線：$_clientName' : '尚未配對手機',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          subtitle: Text(
            _clientName != null
                ? '掃描結果將自動輸入'
                : '啟動服務後，點右上角 QR 圖示顯示配對碼',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      );

  Widget _buildSettingsCard() => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('設定', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 12),
              // 鍵盤模擬授權狀態（macOS 需「輔助使用」權限）。
              if (Platform.isMacOS)
                Row(
                  children: [
                    Icon(
                      _accessibilityOk
                          ? Icons.verified_rounded
                          : Icons.gpp_bad_rounded,
                      color: _accessibilityOk ? Colors.green : Colors.red,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _accessibilityOk ? '鍵盤模擬授權：已授權' : '鍵盤模擬授權：未授權（無法自動打字）',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                    if (!_accessibilityOk)
                      TextButton(
                        onPressed: () async {
                          final ok = await SystemHelper.openAccessibilitySettings();
                          if (ok) {
                            _showSnack('已開啟系統設定：請在「輔助使用」加入並勾選本程式，'
                                '完成後回到這裡按「重新檢查」');
                          }
                          await Future<void>.delayed(const Duration(seconds: 2));
                          if (mounted) {
                            setState(() {
                              _accessibilityOk =
                                  KeyboardSimulator.accessibilityGranted;
                            });
                          }
                        },
                        child: const Text('開啟系統設定'),
                      ),
                  ],
                ),
              if (Platform.isMacOS) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '（授權後按「重新檢查」更新狀態；未授權時僅顯示紀錄、不自動打字）',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        setState(() {
                          _accessibilityOk =
                              KeyboardSimulator.accessibilityGranted;
                        });
                      },
                      child: const Text('重新檢查'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
              // 後綴鍵。
              Row(
                children: [
                  const SizedBox(
                    width: 110,
                    child: Text('送出後綴鍵'),
                  ),
                  Expanded(
                    child: DropdownButtonFormField<SuffixKey>(
                      initialValue: _settings.suffixKey,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        for (final s in SuffixKey.values)
                          DropdownMenuItem(value: s, child: Text(s.label)),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          _settings.setSuffixKey(value);
                          setState(() {});
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // 逐字延遲。
              Row(
                children: [
                  const SizedBox(
                    width: 110,
                    child: Text('逐字延遲'),
                  ),
                  Expanded(
                    child: Slider(
                      value: _settings.charDelayMs.clamp(0, 100).toDouble(),
                      min: 0,
                      max: 100,
                      divisions: 20,
                      label: '${_settings.charDelayMs} ms',
                      onChanged: (value) {
                        _settings.setCharDelayMs(value.round());
                        setState(() {});
                      },
                    ),
                  ),
                  SizedBox(
                    width: 64,
                    child: Text('${_settings.charDelayMs} ms'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // 監聽範圍。
              Row(
                children: [
                  const SizedBox(
                    width: 110,
                    child: Text('監聽範圍'),
                  ),
                  Expanded(
                    child: SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(
                          value: true,
                          label: Text('區網'),
                          icon: Icon(Icons.lan_rounded),
                        ),
                        ButtonSegment(
                          value: false,
                          label: Text('僅本機'),
                          icon: Icon(Icons.computer_rounded),
                        ),
                      ],
                      selected: {_settings.listenLan},
                      onSelectionChanged: (selection) {
                        _settings.setListenLan(selection.first);
                        setState(() {});
                        if (_running) {
                          _showSnack('監聽範圍變更將在重新啟動服務後生效');
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // 自動啟動。
              Row(
                children: [
                  const SizedBox(
                    width: 110,
                    child: Text('開機自動啟動'),
                  ),
                  Expanded(
                    child: CheckboxListTile(
                      value: _settings.autoStart,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(
                        AutoStart.isSupported
                            ? '登入後自動執行代理程式'
                            : '此平台請手動設定（見 docs/DESKTOP.md）',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      onChanged: AutoStart.isSupported
                          ? (value) {
                              final enabled = value ?? false;
                              final ok = AutoStart.setEnabled(enabled);
                              _settings.setAutoStart(enabled);
                              _showSnack(ok ? '已更新自動啟動設定' : '設定失敗');
                              setState(() {});
                            }
                          : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // Tunnel 狀態（手機配對的 wss 通道）。
              Row(
                children: [
                  const SizedBox(
                    width: 110,
                    child: Text('Tunnel 狀態'),
                  ),
                  Expanded(
                    child: Text(
                      switch (_tunnelStatus) {
                        TunnelRunning() =>
                          '✅ 運行中（wss，手機可配對）',
                        TunnelStarting() =>
                          _tunnel.downloadProgress > 0
                              ? '下載 cloudflared ${(_tunnel.downloadProgress * 100).toStringAsFixed(0)}%'
                              : '啟動中…',
                        TunnelFailed(:final reason) => '❌ $reason',
                      },
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                  TextButton(
                    onPressed: _initTunnel,
                    child: const Text('重新啟動'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // Tunnel 主機名（具名 tunnel）。
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(
                    width: 110,
                    child: Text('Tunnel 主機'),
                  ),
                  Expanded(
                    child: TextFormField(
                      initialValue: _settings.tunnelHostname,
                      decoration: const InputDecoration(
                        hintText: 'xxx.trycloudflare.com（留空 = 僅區網）',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      onFieldSubmitted: (value) {
                        _settings.setTunnelHostname(value);
                        _showSnack('Tunnel 主機已更新，QR 將使用 wss://');
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );

  Widget _buildLogCard() => Card(
        child: SizedBox(
          height: 280,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Row(
                  children: [
                    Text('掃描紀錄', style: Theme.of(context).textTheme.titleMedium),
                    const Spacer(),
                    if (_log.isNotEmpty)
                      TextButton(
                        onPressed: () => setState(() => _log.clear()),
                        child: const Text('清除'),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: _log.isEmpty
                    ? Center(
                        child: Text(
                          '尚無掃描紀錄',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(8),
                        itemCount: _log.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final entry = _log[index];
                          return ListTile(
                            dense: true,
                            leading: Icon(
                              entry.typed
                                  ? Icons.check_circle_rounded
                                  : Icons.schedule_rounded,
                              color: entry.typed ? Colors.green : Colors.orange,
                              size: 20,
                            ),
                            title: Text(
                              entry.content,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              '${entry.timestamp.hour.toString().padLeft(2, '0')}:'
                              '${entry.timestamp.minute.toString().padLeft(2, '0')}:'
                              '${entry.timestamp.second.toString().padLeft(2, '0')}'
                              '・${entry.format}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      );
}
