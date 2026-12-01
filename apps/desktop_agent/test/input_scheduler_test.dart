import 'package:flutter_test/flutter_test.dart';
import 'package:desktop_agent/src/input_scheduler.dart';

void main() {
  group('InputScheduler', () {
    test('schedule 逐碼點展開 + 每字元帶延遲', () {
      final inputs = InputScheduler.schedule(
        'AB',
        suffix: SuffixKey.none,
        charDelayMs: 10,
      );
      expect(inputs.length, 2);
      expect(inputs.every((i) => i is CharInput), isTrue);
      final chars = inputs.cast<CharInput>();
      expect(chars[0].char, 'A');
      expect(chars[1].char, 'B');
      expect(chars[0].delayBefore, const Duration(milliseconds: 10));
    });

    test('suffix=enter 附加 Enter 鍵事件', () {
      final inputs = InputScheduler.schedule(
        'hi',
        suffix: SuffixKey.enter,
        charDelayMs: 10,
      );
      expect(inputs.length, 3);
      expect(inputs.last, isA<KeyInput>());
      expect((inputs.last as KeyInput).key, 'enter');
    });

    test('suffix=tab 附加 Tab 鍵事件', () {
      final inputs = InputScheduler.schedule(
        'hi',
        suffix: SuffixKey.tab,
        charDelayMs: 10,
      );
      expect((inputs.last as KeyInput).key, 'tab');
    });

    test('suffix=none 不附加後綴', () {
      final inputs = InputScheduler.schedule(
        'hi',
        suffix: SuffixKey.none,
        charDelayMs: 10,
      );
      expect(inputs.length, 2);
    });

    test('空字串只回傳後綴鍵', () {
      final inputs = InputScheduler.schedule(
        '',
        suffix: SuffixKey.enter,
        charDelayMs: 10,
      );
      expect(inputs.length, 1);
      expect(inputs.first, isA<KeyInput>());
    });

    test('空字串 + 無後綴 = 空序列', () {
      expect(
        InputScheduler.schedule('', suffix: SuffixKey.none, charDelayMs: 10),
        isEmpty,
      );
    });

    test('Unicode（中文／emoji）逐碼點展開', () {
      final inputs = InputScheduler.schedule(
        '訂單😀',
        suffix: SuffixKey.none,
        charDelayMs: 5,
      );
      final chars = inputs.cast<CharInput>().map((c) => c.char).toList();
      expect(chars.join(), '訂單😀');
      expect(inputs.length, 3); // 碼點數（emoji 為單一碼點、兩個 UTF-16 unit）
      expect((inputs.first as CharInput).delayBefore,
          const Duration(milliseconds: 5));
    });

    test('charDelayMs 超範圍時夾限 0~500', () {
      final tooBig = InputScheduler.schedule(
        'x',
        suffix: SuffixKey.none,
        charDelayMs: 9999,
      );
      expect((tooBig.first as CharInput).delayBefore,
          const Duration(milliseconds: 500));
      final negative = InputScheduler.schedule(
        'x',
        suffix: SuffixKey.none,
        charDelayMs: -10,
      );
      expect((negative.first as CharInput).delayBefore, Duration.zero);
    });

    test('SuffixKey.fromName 解析與預設值', () {
      expect(SuffixKey.fromName('enter'), SuffixKey.enter);
      expect(SuffixKey.fromName('tab'), SuffixKey.tab);
      expect(SuffixKey.fromName('none'), SuffixKey.none);
      expect(SuffixKey.fromName(null), SuffixKey.enter);
      expect(SuffixKey.fromName('bogus'), SuffixKey.enter);
    });
  });
}
