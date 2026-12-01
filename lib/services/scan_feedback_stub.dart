import 'package:flutter/services.dart';

/// 非 Web 平台的掃描回饋：使用觸覺回饋（震動）。
Future<void> vibrate() async {
  await HapticFeedback.mediumImpact();
}

/// 非 Web 平台無 WebAudio，為 no-op。
Future<void> beep() async {}
