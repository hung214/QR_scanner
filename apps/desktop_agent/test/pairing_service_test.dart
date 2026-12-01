import 'package:flutter_test/flutter_test.dart';
import 'package:desktop_agent/src/pairing_service.dart';

void main() {
  group('PairingService', () {
    test('regenerateToken 產生 6 位數字配對碼', () {
      final service = PairingService();
      final token = service.regenerateToken();
      expect(token.length, 6);
      expect(int.tryParse(token), isNotNull);
      expect(int.parse(token), greaterThanOrEqualTo(100000));
      expect(int.parse(token), lessThanOrEqualTo(999999));
    });

    test('每次 regenerate 舊碼失效', () {
      final service = PairingService();
      final old = service.regenerateToken();
      final newToken = service.regenerateToken();
      expect(service.validate(old), isFalse);
      expect(service.validate(newToken), isTrue);
    });

    test('validate 正確碼通過、錯誤碼失敗', () {
      final service = PairingService();
      final token = service.regenerateToken();
      expect(service.validate(token), isTrue);
      expect(service.validate('000000' == token ? '111111' : '000000'), isFalse);
    });

    test('validate 忽略前後空白', () {
      final service = PairingService();
      final token = service.regenerateToken();
      expect(service.validate(' $token '), isTrue);
    });

    test('未產生 token 前一律拒絕', () {
      final service = PairingService();
      expect(service.validate('123456'), isFalse);
      expect(service.token, isNull);
    });

    test('連續失敗 ${PairingService.maxAttempts} 次後鎖定', () {
      final service = PairingService();
      service.regenerateToken();
      for (var i = 0; i < PairingService.maxAttempts; i++) {
        expect(service.validate('000000'), isFalse);
      }
      expect(service.isLockedOut, isTrue);
      // 鎖定期間即使送對 token 也拒絕。
      final token = service.token!;
      expect(service.validate(token), isFalse);
    });

    test('鎖定後 regenerate 解除鎖定', () {
      final service = PairingService();
      service.regenerateToken();
      for (var i = 0; i < PairingService.maxAttempts; i++) {
        service.validate('000000');
      }
      expect(service.isLockedOut, isTrue);
      final token = service.regenerateToken();
      expect(service.isLockedOut, isFalse);
      expect(service.validate(token), isTrue);
    });

    test('buildPairingUri 產生含 token 的 URL', () {
      final service = PairingService();
      final token = service.regenerateToken();
      final wsUri = service.buildPairingUrl(
        scheme: 'ws',
        host: '192.168.1.10',
        port: 8787,
      );
      expect(wsUri.scheme, 'ws');
      expect(wsUri.host, '192.168.1.10');
      expect(wsUri.port, 8787);
      expect(wsUri.queryParameters['token'], token);

      final wssUri = service.buildPairingUrl(
        scheme: 'wss',
        host: 'example.trycloudflare.com',
        port: 443,
      );
      expect(wssUri.scheme, 'wss');
      expect(wssUri.queryParameters['token'], token);
    });
  });
}
