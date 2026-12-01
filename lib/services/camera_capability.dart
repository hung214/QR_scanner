/// 相機能力偵測與控制（補光燈／變焦）。
///
/// Web 實作走 JS interop（`MediaStreamTrack`）；
/// 其他平台為 no-op stub。
library;

export 'camera_capability_stub.dart'
    if (dart.library.js_interop) 'camera_capability_web.dart';
