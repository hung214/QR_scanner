/// 掃描成功回饋：震動（全平台）+ WebAudio 提示音（Web）。
library;

export 'scan_feedback_stub.dart'
    if (dart.library.js_interop) 'scan_feedback_web.dart';
