import 'dart:async';
import 'dart:io';

import 'package:protocol/protocol.dart';
import 'package:shelf/shelf.dart' as shelf;
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_web_socket/shelf_web_socket.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'pairing_service.dart';

/// 連線事件（UI 顯示用）。
sealed class LinkEvent {
  const LinkEvent();
}

/// 已有手機完成配對。
class PairedEvent extends LinkEvent {
  /// 手機端顯示名稱。
  final String deviceName;

  const PairedEvent(this.deviceName);
}

/// 配對連線斷開。
class DisconnectedEvent extends LinkEvent {
  const DisconnectedEvent();
}

/// 收到掃描事件。
class ScanReceivedEvent extends LinkEvent {
  /// 掃描事件。
  final ScanEvent event;

  const ScanReceivedEvent(this.event);
}

/// 桌機代理 WebSocket 伺服器（B2.1 / B2.2 / B4.2）。
///
/// 安全模型：
/// - 所有連線必須在**任何訊息前**先送 `PairRequest`（含正確 token）；
/// - token 錯誤 → `ErrorFrame(unauthorized)` + 關閉；
/// - 已有配對設備時拒絕第二條連線 → `ErrorFrame(alreadyPaired)`；
/// - 未配對前送出的任何其他訊息 → `ErrorFrame(unauthorized)` + 關閉；
/// - 握手逾時（10 秒）未配對 → 關閉。
class AgentServer {
  /// 建構。
  AgentServer({
    required this.pairing,
    this.maxPairWait = const Duration(seconds: 10),
  });

  /// 配對服務（token 產生與驗證）。
  PairingService pairing;

  /// 配對握手逾時。
  final Duration maxPairWait;

  HttpServer? _httpServer;
  WebSocketChannel? _client;
  Timer? _pingTimer;
  String? _clientName;

  /// 目前是否有配對設備連線。
  bool get hasClient => _client != null;

  /// 配對設備名稱。
  String? get clientName => _clientName;

  /// 事件串流（UI 監聽）。
  final _events = StreamController<LinkEvent>.broadcast();

  /// 收到掃描事件的回呼（由 UI/輸入流程註冊）。
  void Function(ScanEvent event)? onScan;

  /// 事件串流。
  Stream<LinkEvent> get events => _events.stream;

  /// 啟動伺服器。
  ///
  /// [listenLan] = true 監聽 0.0.0.0（區網直連），否則 127.0.0.1（供 Tunnel）。
  Future<void> start({
    required int port,
    required bool listenLan,
  }) async {
    if (_httpServer != null) return;
    final address = listenLan ? InternetAddress.anyIPv4 : InternetAddress.loopbackIPv4;
    final server = await shelf_io.serve(
      const shelf.Pipeline()
          .addMiddleware(shelf.logRequests(logger: (message, isError) {}))
          .addHandler(_handler()),
      address,
      port,
    );
    _httpServer = server;
  }

  /// 停止伺服器並斷開所有連線。
  Future<void> stop() async {
    _stopPing();
    _disconnectClient();
    final server = _httpServer;
    _httpServer = null;
    await server?.close(force: true);
  }

  /// WebSocket handler：管理連線生命週期。
  shelf.Handler _handler() => webSocketHandler((webSocket, protocol) {
        _handleConnection(webSocket);
      });

  Future<void> _handleConnection(WebSocketChannel webSocket) async {
    // 已有配對設備：拒絕第二條連線（B4.2）。
    if (_client != null) {
      webSocket.sink.add(
        AgentCodec.encode(
          const ErrorFrame(
            code: ErrorCodes.alreadyPaired,
            message: '已有設備配對，請先在原設備解除配對',
          ),
        ),
      );
      await webSocket.sink.close();
      return;
    }

    // B4.2：握手逾時計時（未配對即關閉）。
    var paired = false;
    final pairTimeout = Timer(maxPairWait, () {
      if (!paired) {
        webSocket.sink.close();
      }
    });

    try {
      await for (final raw in webSocket.stream) {
        if (raw is! String) continue;
        AgentMessage message;
        try {
          message = AgentCodec.decode(raw);
        } on ProtocolException catch (e) {
          webSocket.sink.add(
            AgentCodec.encode(ErrorFrame(code: ErrorCodes.badMessage, message: e.message)),
          );
          continue;
        }

        // 未配對前只接受 PairRequest。
        if (!paired) {
          if (message is! PairRequest) {
            webSocket.sink.add(
              AgentCodec.encode(
                const ErrorFrame(
                  code: ErrorCodes.unauthorized,
                  message: '未配對：請先送出 PairRequest',
                ),
              ),
            );
            await webSocket.sink.close();
            break;
          }
          if (!pairing.validate(message.token)) {
            webSocket.sink.add(
              AgentCodec.encode(
                const ErrorFrame(
                  code: ErrorCodes.unauthorized,
                  message: '配對碼錯誤',
                ),
              ),
            );
            await webSocket.sink.close();
            break;
          }
          paired = true;
          pairTimeout.cancel();
          _client = webSocket;
          _clientName = message.deviceName ?? '手機';
          webSocket.sink.add(
            AgentCodec.encode(
              const PairAck(agentName: '條碼代理程式', agentVersion: '1.0.0'),
            ),
          );
          _startPing();
          _events.add(PairedEvent(_clientName!));
          continue;
        }

        switch (message) {
          case ScanEvent():
            _events.add(ScanReceivedEvent(message));
            onScan?.call(message);
          case Ping():
            webSocket.sink.add(AgentCodec.encode(Pong(timestamp: message.timestamp)));
          case Pong():
            break;
          case PairRequest():
            // 重複配對請求：忽略。
            break;
          case PairAck():
          case ErrorFrame():
            // 手機端不應送出這兩種訊息。
            break;
        }
      }
    } finally {
      pairTimeout.cancel();
      if (identical(_client, webSocket)) {
        _stopPing();
        _client = null;
        _clientName = null;
        _events.add(const DisconnectedEvent());
      }
    }
  }

  /// 心跳：定時送 Ping（手機端回 Pong）。
  void _startPing() {
    _stopPing();
    _pingTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      final socket = _client;
      if (socket == null) return;
      try {
        socket.sink.add(
          AgentCodec.encode(
            Ping(timestamp: DateTime.now().millisecondsSinceEpoch),
          ),
        );
      } catch (_) {
        _stopPing();
      }
    });
  }

  void _stopPing() {
    _pingTimer?.cancel();
    _pingTimer = null;
  }

  void _disconnectClient() {
    final socket = _client;
    _client = null;
    _clientName = null;
    if (socket != null) {
      try {
        socket.sink.close();
      } catch (_) {}
    }
  }

  /// 伺服器實際監聽的位址（UI 顯示）。
  String? get boundAddress {
    final server = _httpServer;
    if (server == null) return null;
    return '${server.address.address}:${server.port}';
  }
}
