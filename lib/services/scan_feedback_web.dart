@JS()
library;

import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Web 端掃描成功回饋。
///
/// - 震動：`navigator.vibrate(200)`（Android Chrome 支援；iOS 網頁平台
///   不支援，呼叫為 no-op，不影響流程）。
/// - 提示音：WebAudio 短促雙音（880Hz → 1320Hz），AudioContext 於首次
///   呼叫時建立，並在使用者手勢啟動相機後可正常發聲。
@JS('navigator.vibrate')
external JSBoolean _vibrate(JSNumber durationMs);

web.AudioContext? _audioContext;

/// 震動 200ms。
Future<void> vibrate() async {
  try {
    _vibrate(200.toJS);
  } catch (_) {
    // 平台不支援震動時忽略。
  }
}

/// 播放掃描成功提示音。
Future<void> beep() async {
  try {
    final ctx = _audioContext ??= web.AudioContext();
    // 自動播放政策：需要 resume() 才能在非手勢觸發時發聲。
    await ctx.resume().toDart;

    final now = ctx.currentTime;
    void tone(double frequency, double start, double duration) {
      final oscillator = ctx.createOscillator();
      final gain = ctx.createGain();
      oscillator
        ..type = 'sine'
        ..frequency.value = frequency;
      gain.gain.setValueAtTime(0.0001, now + start);
      gain.gain.exponentialRampToValueAtTime(0.18, now + start + 0.01);
      gain.gain.exponentialRampToValueAtTime(0.0001, now + start + duration);
      oscillator.connect(gain);
      gain.connect(ctx.destination);
      oscillator.start(now + start);
      oscillator.stop(now + start + duration + 0.02);
    }

    tone(880, 0, 0.09);
    tone(1320, 0.1, 0.12);
  } catch (_) {
    // WebAudio 不可用時忽略，不影響掃描流程。
  }
}
