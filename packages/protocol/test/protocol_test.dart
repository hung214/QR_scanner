import 'dart:convert';

import 'package:protocol/protocol.dart';
import 'package:test/test.dart';

void main() {
  group('AgentCodec.encode', () {
    test('PairRequest 編碼含 type 與 token', () {
      final json =
          jsonDecode(AgentCodec.encode(const PairRequest(token: '123456')))
              as Map<String, Object?>;
      expect(json['type'], MessageTypes.pairRequest);
      expect(json['token'], '123456');
      expect(json.containsKey('deviceName'), isFalse);
    });

    test('PairRequest 可附帶 deviceName', () {
      final json = jsonDecode(AgentCodec.encode(
              const PairRequest(token: '123456', deviceName: 'iPhone')))
          as Map<String, Object?>;
      expect(json['deviceName'], 'iPhone');
    });

    test('ScanEvent 編碼四個欄位齊全', () {
      final json = jsonDecode(AgentCodec.encode(const ScanEvent(
        id: 'abc',
        content: 'https://example.com',
        format: 'qrCode',
        timestamp: 1700000000000,
      ))) as Map<String, Object?>;
      expect(json['type'], MessageTypes.scan);
      expect(json['id'], 'abc');
      expect(json['content'], 'https://example.com');
      expect(json['format'], 'qrCode');
      expect(json['timestamp'], 1700000000000);
    });

    test('ErrorFrame 編碼 code 與 message', () {
      final json = jsonDecode(AgentCodec.encode(const ErrorFrame(
        code: ErrorCodes.unauthorized,
        message: 'token 錯誤',
      ))) as Map<String, Object?>;
      expect(json['type'], MessageTypes.error);
      expect(json['code'], 'unauthorized');
      expect(json['message'], 'token 錯誤');
    });
  });

  group('AgentCodec.decode（roundtrip）', () {
    test('PairRequest roundtrip', () {
      const original = PairRequest(token: '654321', deviceName: 'Pixel');
      final request = AgentCodec.decode(AgentCodec.encode(original));
      expect(request, isA<PairRequest>()
          .having((m) => m.token, 'token', '654321')
          .having((m) => m.deviceName, 'deviceName', 'Pixel')
          .having((m) => m.type, 'type', MessageTypes.pairRequest));
    });

    test('PairAck roundtrip', () {
      const original = PairAck(agentName: 'Work PC', agentVersion: '1.2.3');
      final decoded = AgentCodec.decode(AgentCodec.encode(original));
      expect(decoded, isA<PairAck>()
          .having((m) => m.agentName, 'agentName', 'Work PC')
          .having((m) => m.agentVersion, 'agentVersion', '1.2.3'));
    });

    test('ScanEvent roundtrip', () {
      const original = ScanEvent(
        id: 'x1',
        content: '4712345678901',
        format: 'ean13',
        timestamp: 42,
      );
      final decoded = AgentCodec.decode(AgentCodec.encode(original));
      final event = decoded as ScanEvent;
      expect(event.id, 'x1');
      expect(event.content, '4712345678901');
      expect(event.format, 'ean13');
      expect(event.timestamp, 42);
    });

    test('Ping / Pong roundtrip', () {
      final ping = AgentCodec.decode(
          AgentCodec.encode(const Ping(timestamp: 123))) as Ping;
      expect(ping.timestamp, 123);
      final pong = AgentCodec.decode(
          AgentCodec.encode(const Pong(timestamp: 123))) as Pong;
      expect(pong.timestamp, 123);
    });

    test('ErrorFrame roundtrip', () {
      const original = ErrorFrame(
          code: ErrorCodes.alreadyPaired, message: '已有設備配對');
      final decoded = AgentCodec.decode(AgentCodec.encode(original));
      final frame = decoded as ErrorFrame;
      expect(frame.code, ErrorCodes.alreadyPaired);
      expect(frame.message, '已有設備配對');
    });
  });

  group('AgentCodec.decode（錯誤處理）', () {
    test('非 JSON 字串 → badMessage', () {
      expect(
        () => AgentCodec.decode('not-json'),
        throwsA(
          isA<ProtocolException>()
              .having((e) => e.code, 'code', ErrorCodes.badMessage),
        ),
      );
    });

    test('頂層非物件（陣列）→ badMessage', () {
      expect(
        () => AgentCodec.decode('[1,2,3]'),
        throwsA(isA<ProtocolException>()
            .having((e) => e.code, 'code', ErrorCodes.badMessage)),
      );
    });

    test('缺 type 欄位 → badMessage', () {
      expect(
        () => AgentCodec.decode('{"token":"123456"}'),
        throwsA(isA<ProtocolException>()
            .having((e) => e.code, 'code', ErrorCodes.badMessage)),
      );
    });

    test('未知 type → internal', () {
      expect(
        () => AgentCodec.decode('{"type":"hello"}'),
        throwsA(isA<ProtocolException>()
            .having((e) => e.code, 'code', ErrorCodes.internal)),
      );
    });

    test('欄位缺失時使用預設值而不拋錯（寬鬆解析）', () {
      final event = AgentCodec.decode(
        '{"type":"scan"}',
      ) as ScanEvent;
      expect(event.id, '');
      expect(event.content, '');
      expect(event.format, 'unknown');
      expect(event.timestamp, 0);
    });
  });
}
