import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:protocol/protocol.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web/web.dart' as web;

import '../models/scan_record.dart';

/// 連線狀態。
enum LinkStatus {
  /// 未配對（沒有上次的設備資訊）。
  unpaired,

  /// 已配對，連線中。
  connected,

  /// 連線建立中／重連中。
  connecting,

  /// 已配對但連線斷線（將自動重連）。
  disconnected,
}

/// 手機端 ↔ 桌機代理的 WebSocket 連結（B2.3 / B3.4）。
///
/// - 配對：掃代理 QR（`ws://host:port/?token=…` 或 `wss://…?token=…`）
///   或手動輸入位址 + 6 位配對碼。
/// - token 與位址存於 localStorage，**開啟 App 自動重連上次設備**。
/// - 心跳：每 15 秒送 Ping，40 秒無回應視為死連線並重連。
/// - 指數退避重連（1s → 2s → 4s … 上限 30s）。
class DeviceLink {
  DeviceLink._();

  static final DeviceLink instance = DeviceLink._();

  static const String _storageKey = 'paired_device';
  static const Duration _pingInterval = Duration(seconds: 15);
  static const Duration _pongTimeout = Duration(seconds: 40);
  static const Duration _maxBackoff = Duration(seconds: 30);

  /// 已配對設備資訊。
  PairedDevice? _paired;

  /// 目前連線狀態。
  LinkStatus _status = LinkStatus.unpaired;

  web.WebSocket? _socket;
  Timer? _pingTimer;
  Timer? _reconnectTimer;
  DateTime? _lastPongAt;
  int _backoffSeconds = 1;
  bool _disposed = false;

  /// 狀態串流（UI 監聽用）。
  final _statusController = StreamController<LinkStatus>.broadcast();

  /// 目前狀態。
  LinkStatus get status => _status;

  /// 已配對設備（未配對為 null）。
  PairedDevice? get paired => _paired;

  /// 是否已配對（有上次設備資訊即視為已配對）。
  bool get isPaired => _paired != null;

  /// 最近一次配對／連線失敗的原因（UI 顯示用）。
  String? lastError;

  /// 連線狀態串流。
  Stream<LinkStatus> get statusStream => _statusController.stream;

  /// 啟動：載入上次配對資訊並嘗試重連（App 啟動時呼叫）。
  Future<void> start() async {
    final raw = await SharedPreferencesAsync().getString(_storageKey);
    if (raw == null || raw.isEmpty) {
      _setStatus(LinkStatus.unpaired);
      return;
    }
    try {
      _paired = PairedDevice.fromJson(jsonDecode(raw) as Map<String, Object?>);
    } on FormatException {
      _setStatus(LinkStatus.unpaired);
      return;
    }
    connect();
  }

  /// 以 QR 內容配對（`ws://host:port/?token=…` 或 `wss://…?token=…`）。
  ///
  /// 解析失敗回傳 false。
  Future<bool> pairFromQr(String qrContent) async {
    final uri = Uri.tryParse(qrContent.trim());
    if (uri == null) return false;
    if (uri.scheme != 'ws' && uri.scheme != 'wss') return false;
    if (uri.host.isEmpty) return false;
    final token = uri.queryParameters['token'];
    if (token == null || token.isEmpty) return false;
    final base = Uri(
      scheme: uri.scheme,
      host: uri.host,
      port: uri.port,
    ).toString();
    return _pair(
      PairedDevice(address: base, token: token, pairedAt: DateTime.now()),
    );
  }

  /// 以手動輸入的位址與配對碼配對。
  Future<bool> pairManually(String address, String code) async {
    var trimmed = address.trim();
    if (!trimmed.startsWith('ws://') && !trimmed.startsWith('wss://')) {
      trimmed = 'ws://$trimmed';
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.host.isEmpty) return false;
    final base = Uri(
      scheme: uri.scheme,
      host: uri.host,
      port: uri.hasPort ? uri.port : (uri.scheme == 'wss' ? 443 : 80),
    ).toString();
    return _pair(
      PairedDevice(address: base, token: code.trim(), pairedAt: DateTime.now()),
    );
  }

  /// 配對共用流程：建立連線 → 送 PairRequest → 等 PairAck。
  Future<bool> _pair(PairedDevice device) async {
    _paired = device;
    _setStatus(LinkStatus.connecting);
    final ok = await _openSocket().timeout(
      const Duration(seconds: 8),
      onTimeout: () => false,
    );
    if (ok) {
      _backoffSeconds = 1;
      await _persist();
    } else {
      _paired = null;
      _setStatus(LinkStatus.unpaired);
    }
    return ok;
  }

  /// 斷線並解除配對。
  Future<void> unpair() async {
    _disposed = true;
    _teardownSocket();
    _paired = null;
    await SharedPreferencesAsync().remove(_storageKey);
    _disposed = false;
    _setStatus(LinkStatus.unpaired);
  }

  /// 連線到已配對設備（重連時使用）。
  void connect() {
    if (_paired == null) return;
    _setStatus(LinkStatus.connecting);
    _openSocket();
  }

  /// 推送掃描結果到代理（B3.4）。未連線時不動作。
  void sendScan(ScanRecord record) {
    final socket = _socket;
    if (_status != LinkStatus.connected || socket == null) return;
    try {
      socket.send(
        AgentCodec.encode(
          ScanEvent(
            id: record.id,
            content: record.content,
            format: record.format,
            timestamp: record.timestamp.millisecondsSinceEpoch,
          ),
        ).toJS,
      );
    } catch (_) {
      // 推送失敗不影響掃描流程。
    }
  }

  /// 建立連線與訊息處理；成功配對（收到 PairAck）回傳 true。
  Future<bool> _openSocket() async {
    final device = _paired;
    if (device == null) return false;
    _teardownSocket();

    final wsUrl = device.token.isEmpty
        ? device.address
        : '${device.address}?token=${Uri.encodeComponent(device.token)}';

    // **Mixed content 政策**：HTTPS 頁面（GitHub Pages PWA）被瀏覽器
    // 禁止開啟 ws:// 連線，只有 wss:// 可行。提前攔截並給出明確原因，
    // 避免只看到泛用的「配對失敗」。
    if (kIsWeb &&
        web.window.location.protocol == 'https:' &&
        wsUrl.startsWith('ws://')) {
      lastError =
          'HTTPS 頁面無法連線 ws://（瀏覽器安全政策）。'
          '請在電腦端啟用 Cloudflare Tunnel（wss）後重新配對。';
      _setStatus(LinkStatus.unpaired);
      return false;
    }

    final completer = Completer<bool>();

    final web.WebSocket socket;
    try {
      socket = web.WebSocket(wsUrl);
    } catch (_) {
      _scheduleReconnect();
      return false;
    }
    _socket = socket;

    socket.onopen = (() {
      socket.send(
        AgentCodec.encode(
          PairRequest(
            token: device.token,
            deviceName: _defaultDeviceName(),
          ),
        ).toJS,
      );
      // PairAck 逾時（8 秒）視為配對失敗。
      Future<void>.delayed(const Duration(seconds: 8), () {
        if (!completer.isCompleted && _status != LinkStatus.connected) {
          completer.complete(false);
        }
      });
    }.toJS);

    socket.onmessage = ((web.Event event) {
      final data = (event as web.MessageEvent).data;
      if (data.isUndefinedOrNull || !data.isA<JSString>()) return;
      AgentMessage message;
      try {
        message = AgentCodec.decode((data as JSString).toDart);
      } on ProtocolException {
        return;
      }
      switch (message) {
        case PairAck():
          _lastPongAt = DateTime.now();
          _setStatus(LinkStatus.connected);
          _startHeartbeat();
          if (!completer.isCompleted) completer.complete(true);
        case ErrorFrame():
          if (!completer.isCompleted) completer.complete(false);
          // 配對被拒：解除配對（token 錯誤或已被佔用）。
          if (message.code == ErrorCodes.unauthorized ||
              message.code == ErrorCodes.alreadyPaired) {
            unpair();
          }
        case Ping():
          try {
            _socket?.send(
              AgentCodec.encode(Pong(timestamp: message.timestamp)).toJS,
            );
          } catch (_) {}
        case Pong():
          _lastPongAt = DateTime.now();
        case PairRequest() || ScanEvent():
          // 手機端不處理這兩種訊息。
          break;
      }
    }.toJS);

    socket.onclose = ((web.Event _) {
      _socket = null;
      _stopHeartbeat();
      if (!completer.isCompleted) completer.complete(false);
      if (_paired != null && !_disposed) {
        _setStatus(LinkStatus.disconnected);
        _scheduleReconnect();
      } else {
        _setStatus(LinkStatus.unpaired);
      }
    }.toJS);

    socket.onerror = ((web.Event _) {
      if (!completer.isCompleted) completer.complete(false);
    }.toJS);

    return completer.future;
  }

  /// 心跳：定時 Ping，逾時未收到任何回應則主動斷線觸發重連。
  void _startHeartbeat() {
    _stopHeartbeat();
    _lastPongAt = DateTime.now();
    _pingTimer = Timer.periodic(_pingInterval, (_) {
      final socket = _socket;
      if (socket == null) return;
      try {
        socket.send(
          AgentCodec.encode(
            Ping(timestamp: DateTime.now().millisecondsSinceEpoch),
          ).toJS,
        );
      } catch (_) {}
      final last = _lastPongAt;
      if (last != null && DateTime.now().difference(last) > _pongTimeout) {
        // 視為死連線：關閉後由 onclose 排程重連。
        try {
          socket.close();
        } catch (_) {}
      }
    });
  }

  void _stopHeartbeat() {
    _pingTimer?.cancel();
    _pingTimer = null;
  }

  /// 指數退避重連。
  void _scheduleReconnect() {
    _reconnectTimer?.cancel();
    final delay = _backoffSeconds;
    _backoffSeconds = (_backoffSeconds * 2).clamp(1, _maxBackoff.inSeconds);
    _reconnectTimer = Timer(Duration(seconds: delay), () {
      if (_paired != null && !_disposed) connect();
    });
  }

  void _teardownSocket() {
    _reconnectTimer?.cancel();
    _stopHeartbeat();
    final socket = _socket;
    _socket = null;
    if (socket != null) {
      try {
        socket.close();
      } catch (_) {}
    }
  }

  Future<void> _persist() async {
    final device = _paired;
    if (device == null) return;
    await SharedPreferencesAsync().setString(
      _storageKey,
      jsonEncode(device.toJson()),
    );
  }

  void _setStatus(LinkStatus status) {
    if (_status == status) return;
    _status = status;
    if (!_statusController.isClosed) _statusController.add(status);
  }

  String _defaultDeviceName() {
    if (!kIsWeb) return '手機';
    try {
      final ua = web.window.navigator.userAgent;
      if (ua.contains('iPhone')) return 'iPhone';
      if (ua.contains('iPad')) return 'iPad';
      if (ua.contains('Android')) return 'Android';
      return '手機';
    } catch (_) {
      return '手機';
    }
  }
}

/// 已配對設備資訊（持久化於 localStorage）。
class PairedDevice {
  /// 代理位址（如 `ws://192.168.1.10:8787` 或 `wss://xxx.trycloudflare.com`）。
  final String address;

  /// 配對 token（6 位配對碼）。
  final String token;

  /// 配對時間。
  final DateTime pairedAt;

  const PairedDevice({
    required this.address,
    required this.token,
    required this.pairedAt,
  });

  factory PairedDevice.fromJson(Map<String, Object?> json) => PairedDevice(
        address: json['address'] as String? ?? '',
        token: json['token'] as String? ?? '',
        pairedAt: DateTime.fromMillisecondsSinceEpoch(
          json['pairedAt'] as int? ?? 0,
        ),
      );

  Map<String, Object?> toJson() => {
        'address': address,
        'token': token,
        'pairedAt': pairedAt.millisecondsSinceEpoch,
      };
}
