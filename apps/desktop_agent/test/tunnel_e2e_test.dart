import 'package:desktop_agent/src/agent_server.dart';
import 'package:desktop_agent/src/pairing_service.dart';
import 'package:desktop_agent/src/tunnel_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:protocol/protocol.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// 端到端測試（B2.4 / 手機配對的完整路徑）：
///
/// AgentServer（隨機埠）→ TunnelManager 啟動**真實 cloudflared quick
/// tunnel** → WS 客戶端經 **wss://xxx.trycloudflare.com**（與手機 PWA
/// 完全相同的路徑：TLS + Cloudflare）→ PairRequest → PairAck →
/// ScanEvent → 代理 onScan 收到。
///
/// 需要外網與 cloudflared；未安裝時跳過（`brew install cloudflared`）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('wss Tunnel 端到端配對：PairRequest → PairAck → ScanEvent', () async {
    final tunnel = TunnelManager();
    final binary = await tunnel.findBinary();
    if (binary == null) {
      // ignore: avoid_print
      print('SKIP：未安裝 cloudflared，略過 tunnel E2E（brew install cloudflared）');
      return;
    }

    final pairing = PairingService()..regenerateToken();
    final server = AgentServer(pairing: pairing);
    final received = <ScanEvent>[];
    server.onScan = received.add;
    await server.start(port: 0, listenLan: false);
    addTearDown(() async {
      await tunnel.stop();
      await server.stop();
    });

    final port = int.parse(server.boundAddress!.split(':').last);

    // 啟動真實 quick tunnel（最長等 45 秒）。
    String? wss;
    try {
      wss = await tunnel.start(port);
    } on TunnelException catch (e) {
      if (e.message.contains('429') || e.message.contains('限流')) {
        // Cloudflare 對 quick tunnel 建立頻率有限流，屬外部狀態而非程式缺陷。
        // ignore: avoid_print
        print('SKIP：Cloudflare 限流（429），稍後再測：$e');
        return;
      }
      rethrow;
    }
    // ignore: avoid_print
    print('TUNNEL URL: $wss');
    expect(wss, isNotNull, reason: 'cloudflared 應輸出 trycloudflare.com URL');
    expect(wss!.startsWith('wss://'), isTrue);

    // —— 以下即手機 PWA 的行為 ——
    // （連線加入重試：模擬手機端指數退避，吸收 DNS/網路抖動）
    WebSocketChannel connectSocket() => WebSocketChannel.connect(
          Uri.parse('$wss?token=${pairing.token}'),
        );

    WebSocketChannel socket = connectSocket();
    for (var attempt = 1; attempt <= 10; attempt++) {
      try {
        await socket.ready;
        break;
      } catch (e) {
        if (attempt == 10) rethrow;
        // ignore: avoid_print
        print('連線重試 $attempt/10：$e');
        await Future<void>.delayed(const Duration(seconds: 10));
        socket = connectSocket();
      }
    }

    // 1. 配對請求。
    socket.sink.add(
      AgentCodec.encode(
        PairRequest(token: pairing.token!, deviceName: 'E2E-測試手機'),
      ),
    );
    final ack = AgentCodec.decode(await socket.stream.first as String);
    expect(ack, isA<PairAck>(), reason: '應收到配對成功回應');
    expect(server.clientName, 'E2E-測試手機');

    // 2. 推送掃描事件（手機掃到條碼）。
    socket.sink.add(
      AgentCodec.encode(
        const ScanEvent(
          id: 'e2e-1',
          content: 'https://example.com/tunnel-ok',
          format: 'qrCode',
          timestamp: 1700000000000,
        ),
      ),
    );

    final deadline = DateTime.now().add(const Duration(seconds: 10));
    while (received.isEmpty && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(received, hasLength(1), reason: '代理應透過 wss 收到掃描事件');
    expect(received.first.content, 'https://example.com/tunnel-ok');

    await socket.sink.close();
  }, timeout: const Timeout(Duration(minutes: 3)));
}
