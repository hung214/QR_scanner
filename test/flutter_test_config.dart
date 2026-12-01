import 'dart:async';

import 'package:flutter/foundation.dart';

/// Chrome 平台測試的例外輸出：web 測試報告器會吞掉例外內容，
/// 在這裡把每個框架錯誤完整打印到 runner log（再鏈接原 handler）。
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final original = FlutterError.onError;
  FlutterError.onError = (details) {
    // ignore: avoid_print
    print('【FLUTTER-ERROR】${details.exception}');
    if (details.stack != null) {
      // ignore: avoid_print
      print('【STACK】${details.stack}');
    }
    original?.call(details);
  };
  await testMain();
}
