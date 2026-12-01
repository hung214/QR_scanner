import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

/// Web 端相機能力偵測與控制。
///
/// mobile_scanner 的 Web 實作未提供補光燈／變焦控制，這裡直接操作
/// `MediaStreamTrack`：
/// - 補光燈：`getCapabilities().torch` 能力偵測 +
///   `applyConstraints({advanced:[{torch}]})`
/// - 變焦：`getCapabilities().zoom` 範圍偵測 + `applyConstraints`，
///   內建追趕模式（連續呼叫只套用最新值，避免 constraint 佇列塞爆）。
///
/// **約束（SPEC C-2）**：video 查找一律遍歷所有 `<video>`、優先選帶有效
/// 串流者，避免 controller 重啟後抓到殘留的死軌跡。

/// 找出頁面上帶有效串流的 `<video>` 元素；找不到回傳 null。
web.HTMLVideoElement? findActiveVideo() {
  final videos = web.document.querySelectorAll('video');
  web.HTMLVideoElement? fallback;
  for (var i = 0; i < videos.length; i++) {
    final video = videos.item(i) as web.HTMLVideoElement?;
    if (video == null) continue;
    final stream = video.srcObject;
    final hasLiveStream =
        stream != null && stream.isA<web.MediaStream>() && (stream as web.MediaStream).active;
    if (video.readyState >= 2 && video.videoWidth > 0 && hasLiveStream) {
      return video;
    }
    fallback ??= video;
  }
  return fallback;
}

/// 取得啟用中串流的 video track；無則回傳 null。
web.MediaStreamTrack? _activeTrack(web.HTMLVideoElement video) {
  final stream = video.srcObject;
  if (stream == null || !stream.isA<web.MediaStream>()) return null;
  final mediaStream = stream as web.MediaStream;
  if (!mediaStream.active) return null;
  final tracks = mediaStream.getVideoTracks();
  if (tracks.isUndefinedOrNull) return null;
  return tracks.length == 0 ? null : tracks[0];
}

/// 是否支援補光燈。
///
/// iOS Safari 的 `MediaStreamTrack` 不提供 torch 能力 → 回傳 false。
Future<bool> isTorchSupported() async {
  final video = findActiveVideo();
  if (video == null) return false;
  final track = _activeTrack(video);
  if (track == null) return false;
  try {
    final caps = track.getCapabilities();
    return !(caps as JSObject).getProperty('torch'.toJS).isUndefinedOrNull;
  } catch (_) {
    return false;
  }
}

/// 開關補光燈。
Future<void> setTorch(bool on) async {
  final video = findActiveVideo();
  if (video == null) return;
  final track = _activeTrack(video);
  if (track == null) return;
  try {
    await track
        .applyConstraints(
          web.MediaTrackConstraints(
            advanced: [web.MediaTrackConstraintSet(torch: on.toJS)].toJS,
          ),
        )
        .toDart;
  } catch (_) {
    // 部分機型 applyConstraints 會拋錯，忽略以維持掃描流程。
  }
}

/// 變焦範圍，不支援時回傳 null（iOS Safari 無 zoom 能力）。
Future<({double min, double max, double step})?> zoomRange() async {
  final video = findActiveVideo();
  if (video == null) return null;
  final track = _activeTrack(video);
  if (track == null) return null;
  try {
    final caps = track.getCapabilities();
    final zoom = (caps as JSObject).getProperty('zoom'.toJS);
    if (zoom.isUndefinedOrNull) return null;
    final range = zoom as web.MediaSettingsRange;
    final min = range.min;
    final max = range.max;
    if (max <= min) return null;
    final step = range.step;
    return (min: min, max: max, step: step > 0 ? step : (max - min) / 100);
  } catch (_) {
    return null;
  }
}

/// 目前的變焦值，不支援時回傳 null。
Future<double?> currentZoom() async {
  final video = findActiveVideo();
  if (video == null) return null;
  final track = _activeTrack(video);
  if (track == null) return null;
  try {
    final settings = track.getSettings();
    final zoom = (settings as JSObject).getProperty('zoom'.toJS);
    if (zoom.isUndefinedOrNull) return null;
    return (zoom as JSNumber).toDartDouble;
  } catch (_) {
    return null;
  }
}

double? _pendingZoom;
bool _applyingZoom = false;

/// 設定變焦（追趕模式：連續呼叫只會套用最新值）。
Future<void> setZoom(double value) async {
  _pendingZoom = value;
  if (_applyingZoom) return;
  _applyingZoom = true;
  try {
    while (true) {
      final pending = _pendingZoom;
      if (pending == null) break;
      _pendingZoom = null;
      final video = findActiveVideo();
      final track = video == null ? null : _activeTrack(video);
      if (track == null) return;
      try {
        await track
            .applyConstraints(
              web.MediaTrackConstraints(
                advanced: [
                  web.MediaTrackConstraintSet(zoom: pending.toJS),
                ].toJS,
              ),
            )
            .toDart;
      } catch (_) {
        return;
      }
    }
  } finally {
    _applyingZoom = false;
  }
}
