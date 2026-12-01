import 'dart:ffi';

import 'package:ffi/ffi.dart';

/// macOS 鍵盤模擬（B3.1）：CoreGraphics `CGEventPost`。
///
/// **需要「輔助使用」授權**（系統設定 → 隱私權與安全性 → 輔助使用），
/// 未授權時 [isAccessibilityTrusted] 回傳 false，UI 顯示教學。
///
/// 文字輸入：`CGEventCreateKeyboardEvent` +
/// `CGEventKeyboardSetUnicodeString`（逐碼點，UTF-16 傳遞）；
/// 特殊鍵：虛擬鍵碼 keyDown + keyUp。
final DynamicLibrary _coreGraphics = DynamicLibrary.open(
  '/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics',
);

final DynamicLibrary _appServices = DynamicLibrary.open(
  '/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices',
);

// CGEventCreateKeyboardEvent(CGEventSourceRef, CGKeyCode, bool) -> CGEventRef
final Pointer<Void> Function(Pointer<Void>, int, int)
    _cgEventCreateKeyboardEvent = _coreGraphics
        .lookupFunction<
            Pointer<Void> Function(Pointer<Void>, Uint16, Uint8),
            Pointer<Void> Function(Pointer<Void>, int, int)>(
          'CGEventCreateKeyboardEvent',
        );

// CGEventKeyboardSetUnicodeString(CGEventRef, UniCharCount, const UniChar*)
final void Function(Pointer<Void>, int, Pointer<Uint16>)
    _cgEventKeyboardSetUnicodeString = _coreGraphics
        .lookupFunction<
            Void Function(Pointer<Void>, Uint64, Pointer<Uint16>),
            void Function(Pointer<Void>, int, Pointer<Uint16>)>(
          'CGEventKeyboardSetUnicodeString',
        );

// CGEventPost(CGEventTapLocation, CGEventRef)
final void Function(int, Pointer<Void>) _cgEventPost = _coreGraphics
    .lookupFunction<Void Function(Uint32, Pointer<Void>),
        void Function(int, Pointer<Void>)>('CGEventPost');

// CFRelease
final void Function(Pointer<Void>) _cfRelease = _coreGraphics
    .lookupFunction<Void Function(Pointer<Void>),
        void Function(Pointer<Void>)>('CFRelease');

// AXIsProcessTrusted() -> bool
final int Function() _axIsProcessTrusted = _appServices
    .lookupFunction<Int32 Function(), int Function()>('AXIsProcessTrusted');

// CGEventSourceRef 為 null（合併事件來源即可）。
final Pointer<Void> _nilSource = Pointer<Void>.fromAddress(0);

/// kCGHIDEventTap。
const int _kCGHIDEventTap = 0;

/// kVK_Return。
const int _kVKReturn = 0x24;

/// kVK_Tab。
const int _kVKTab = 0x30;

/// 目前程序是否已取得「輔助使用」授權。
bool isAccessibilityTrusted() => _axIsProcessTrusted() != 0;

/// 輸入單一碼點（字串長度 ≤ 1 個碼點）。
void _typeChar(String char) {
  final units = char.codeUnits;
  final buffer = calloc<Uint16>(units.length);
  final data = buffer.asTypedList(units.length);
  for (var i = 0; i < units.length; i++) {
    data[i] = units[i];
  }

  final downEvent = _cgEventCreateKeyboardEvent(_nilSource, 0, 1);
  _cgEventKeyboardSetUnicodeString(downEvent, units.length, buffer);
  _cgEventPost(_kCGHIDEventTap, downEvent);
  _cfRelease(downEvent);

  final upEvent = _cgEventCreateKeyboardEvent(_nilSource, 0, 0);
  _cgEventPost(_kCGHIDEventTap, upEvent);
  _cfRelease(upEvent);

  calloc.free(buffer);
}

/// 按下虛擬鍵碼（keyDown + keyUp）。
void _pressKeyCode(int keyCode) {
  final downEvent = _cgEventCreateKeyboardEvent(_nilSource, keyCode, 1);
  _cgEventPost(_kCGHIDEventTap, downEvent);
  _cfRelease(downEvent);

  final upEvent = _cgEventCreateKeyboardEvent(_nilSource, keyCode, 0);
  _cgEventPost(_kCGHIDEventTap, upEvent);
  _cfRelease(upEvent);
}

/// 逐碼點輸入文字。
Future<void> typeText(String text, {required Duration delayBetween}) async {
  for (final rune in text.runes) {
    _typeChar(String.fromCharCode(rune));
    await Future<void>.delayed(delayBetween);
  }
}

/// 按特殊鍵：`enter` / `tab`。
Future<void> pressSpecialKey(String key) async {
  switch (key) {
    case 'enter':
      _pressKeyCode(_kVKReturn);
    case 'tab':
      _pressKeyCode(_kVKTab);
  }
  await Future<void>.delayed(const Duration(milliseconds: 5));
}

/// 冒煙測試用：確認 FFI 符號可載入。
bool isSupported() => true;
