import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'camera_capability_web.dart';

/// 等待下一個動畫幀的 JS callback 型別（時間戳參數可忽略）。
typedef _FrameCallback = void Function(JSNumber time);

/// iOS Safari 預覽尺寸穩定器。
///
/// **背景**：iOS Safari／PWA 上，相機串流重啟（前景恢復、切鏡頭）後，
/// `<video>` 常出現「尺寸未重算 → 預覽錯位或黑畫面」。
///
/// **做法**：
/// 1. 找帶有效串流的 video（見 C-2：遍歷所有 `<video>`，不靠單一選擇器）；
/// 2. 等待 `videoWidth/videoHeight` 就緒（最長約 2 秒）；
/// 3. 確保 `.play()`；
/// 4. 寬度微調（+1px 再還原）強制 WebKit 重算版面。
Future<void> stabilizePreview() async {
  final video = findActiveVideo();
  if (video == null) return;

  // 1. 等待尺寸就緒。
  final ready = await _waitForDimensions(video);
  if (!ready) return;

  // 2. 確保播放中。
  if (video.paused) {
    try {
      await video.play().toDart;
    } catch (_) {
      return;
    }
  }

  // 3. 寬度微調強制重算版面。
  final width = video.clientWidth;
  if (width > 0) {
    video.style.width = '${width + 1}px';
    await _nextFrame();
    video.style.width = '${width}px';
    await _nextFrame();
  }
}

/// 等待 video 尺寸就緒（videoWidth > 0 且 readyState >= 2），最長 2 秒。
Future<bool> _waitForDimensions(web.HTMLVideoElement video) async {
  final deadline = DateTime.now().add(const Duration(seconds: 2));
  while (DateTime.now().isBefore(deadline)) {
    if (video.videoWidth > 0 && video.videoHeight > 0) return true;
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
  return video.videoWidth > 0 && video.videoHeight > 0;
}

/// 等待下一個動畫幀。
Future<void> _nextFrame() {
  final completer = Completer<void>();
  final callback = ((JSNumber _) {
    if (!completer.isCompleted) completer.complete();
  }) as _FrameCallback;
  web.window.requestAnimationFrame(callback.toJS);
  return completer.future;
}
