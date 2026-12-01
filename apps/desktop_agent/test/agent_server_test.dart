import 'package:async/async.dart';
import 'package:desktop_agent/src/agent_server.dart';
import 'package:desktop_agent/src/pairing_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:protocol/protocol.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// AgentServer 端到端（真實 socket）測試：配對、拒絕、推送。
void main() {
  late AgentServer server;
  late PairingService pairing;
  late int port;

  setUp(() async {
    pairing = PairingService();
    server = AgentServer(pairing: pairing);
    pairing.regenerateToken();
    // 埠 0 = 隨機可用埠。
    await server.start(port: 0, listenLan: false);
    port = int.parse(server.boundAddress!.split(':').last);
  });

  tearDown(() async {
    await server.stop();
  });

  /// 建立到代理的 socket 連線。
  WebSocketChannel connect() => WebSocketChannel.connect(
        Uri.parse('ws://127.0.0.1:$port'),
      );

  test('錯誤 token → ErrorFrame(unauthorized) 且連線被關閉', () async {
    final socket = connect();
    await socket.ready;
    socket.sink.add(AgentCodec.encode(const PairRequest(token: '000000')));

    final messages = <String>[];
    await for (final msg in socket.stream) {
      messages.add(msg as String);
      break; // 收到第一個訊息（應為錯誤幀）即可。
    }
    final frame = AgentCodec.decode(messages.first) as ErrorFrame;
    expect(frame.code, ErrorCodes.unauthorized);
    await socket.sink.close();
  });

  test('正確 token → PairAck，且伺服器回報已配對', () async {
    final socket = connect();
    await socket.ready;
    socket.sink.add(
      AgentCodec.encode(
        const PairRequest(token: '000000', deviceName: '測試機'),
      ).replaceFirst('000000', pairing.token!),
    );

    final ack = AgentCodec.decode(await socket.stream.first as String);
    expect(ack, isA<PairAck>());
    expect((ack as PairAck).agentName, '條碼代理程式');
    expect(server.hasClient, isTrue);
    expect(server.clientName, '測試機');
    await socket.sink.close();
  });

  test('已配對時第二條連線 → ErrorFrame(alreadyPaired)', () async {
    // 第一條：配對成功。
    final first = connect();
    await first.ready;
    first.sink.add(
      AgentCodec.encode(PairRequest(token: pairing.token!, deviceName: 'A')),
    );
    expect(AgentCodec.decode(await first.stream.first as String), isA<PairAck>());

    // 第二條：立即被拒。
    final second = connect();
    await second.ready;
    second.sink.add(
      AgentCodec.encode(PairRequest(token: pairing.token!, deviceName: 'B')),
    );
    final frame = AgentCodec.decode(await second.stream.first as String);
    expect(frame, isA<ErrorFrame>());
    expect((frame as ErrorFrame).code, ErrorCodes.alreadyPaired);

    await second.sink.close();
    await first.sink.close();
  });

  test('未配對先送 ScanEvent → ErrorFrame(unauthorized)（B4.2）', () async {
    final socket = connect();
    await socket.ready;
    socket.sink.add(
      AgentCodec.encode(
        ScanEvent(
          id: 'x',
          content: 'should-be-rejected',
          format: 'qrCode',
          timestamp: 1,
        ),
      ),
    );
    final frame = AgentCodec.decode(await socket.stream.first as String);
    expect(frame, isA<ErrorFrame>());
    expect((frame as ErrorFrame).code, ErrorCodes.unauthorized);
    await socket.sink.close();
  });

  test('配對後 ScanEvent 觸發 onScan（B3.4 → B3.2 串接入口）', () async {
    final received = <ScanEvent>[];
    server.onScan = received.add;

    final socket = connect();
    await socket.ready;
    socket.sink.add(
      AgentCodec.encode(PairRequest(token: pairing.token!, deviceName: 'A')),
    );
    await socket.stream.first; // PairAck

    socket.sink.add(
      AgentCodec.encode(
        const ScanEvent(
          id: 'evt-1',
          content: 'https://example.com',
          format: 'qrCode',
          timestamp: 1234567890,
        ),
      ),
    );

    // 最多等 3 秒。
    final deadline = DateTime.now().add(const Duration(seconds: 3));
    while (received.isEmpty && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(received, hasLength(1));
    expect(received.first.content, 'https://example.com');
    expect(received.first.id, 'evt-1');

    await socket.sink.close();
  });

  test('Ping → Pong（心跳）', () async {
    final socket = connect();
    await socket.ready;
    // stream 為單訂閱，用 StreamQueue 依序讀取多筆訊息。
    final queue = StreamQueue(socket.stream);
    socket.sink.add(AgentCodec.encode(PairRequest(token: pairing.token!)));
    await queue.next; // PairAck

    socket.sink.add(AgentCodec.encode(const Ping(timestamp: 777)));
    final pong = AgentCodec.decode(await queue.next as String);
    expect(pong, isA<Pong>());
    expect((pong as Pong).timestamp, 777);
    await socket.sink.close();
  });

  test('斷線後伺服器狀態清空、可接受新連線', () async {
    final first = connect();
    await first.ready;
    first.sink.add(AgentCodec.encode(PairRequest(token: pairing.token!)));
    await first.stream.first;
    await first.sink.close();

    // 等 server 清理。
    final deadline = DateTime.now().add(const Duration(seconds: 3));
    while (server.hasClient && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(server.hasClient, isFalse);

    final second = connect();
    await second.ready;
    second.sink.add(AgentCodec.encode(PairRequest(token: pairing.token!)));
    expect(AgentCodec.decode(await second.stream.first as String), isA<PairAck>());
    await second.sink.close();
  });
}
