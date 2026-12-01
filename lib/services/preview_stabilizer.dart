/// iOS Safari 預覽尺寸穩定器。
///
/// Web 實作修復「相機啟動後預覽畫面尺寸錯亂／黑畫面」；
/// 其他平台為 no-op。
library;

export 'preview_stabilizer_stub.dart'
    if (dart.library.js_interop) 'preview_stabilizer_web.dart';
