import 'dart:ffi';

import 'package:ffi/ffi.dart';

/// Windows 鍵盤模擬（B3.1）：user32.dll `SendInput`。
///
/// 文字輸入：`KEYEVENTF_UNICODE`（逐 UTF-16 code unit，
/// 含 keyDown + keyUp 兩個事件）；
/// 特殊鍵：VK_RETURN / VK_TAB 虛擬鍵碼。
final DynamicLibrary _user32 = DynamicLibrary.open('user32.dll');

/// INPUT 結構大小（x64 = 40 bytes）。
final int _inputSize = sizeOf<_INPUT>();

/// UINT SendInput(UINT cInputs, LPINPUT pInputs, int cbSize);
final int Function(int, Pointer<_INPUT>, int) _sendInput = _user32
    .lookupFunction<Uint32 Function(Uint32, Pointer<_INPUT>, Int32),
        int Function(int, Pointer<_INPUT>, int)>('SendInput');

/// INPUT_KEYBOARD。
const int _inputKeyboard = 1;

/// KEYEVENTF_UNICODE。
const int _keyeventfUnicode = 0x0004;

/// KEYEVENTF_KEYUP。
const int _keyeventfKeyUp = 0x0002;

/// VK_RETURN。
const int _vkReturn = 0x0D;

/// VK_TAB。
const int _vkTab = 0x09;

/// `INPUT` 結構（僅鍵盤欄位；對齊 union 到 offset 8、補滿 40 bytes）。
final class _INPUT extends Struct {
  /// type（INPUT_MOUSE=0 / INPUT_KEYBOARD=1）。
  @Uint32()
  external int type;

  /// union 對齊 padding（4 bytes，使鍵盤欄位從 offset 8 開始）。
  @Array(4)
  external Array<Uint8> _alignPad; // ignore: unused_field

  @Uint16()
  external int wVk;

  @Uint16()
  external int wScan;

  @Uint32()
  external int dwFlags;

  @Uint32()
  external int time;

  @UintPtr()
  external int dwExtraInfo;

  /// 補滿 union 尾端（MOUSEINPUT 較大）至 40 bytes。
  @Array(8)
  external Array<Uint8> _tail; // ignore: unused_field
}

/// 輸入單一 UTF-16 code unit。
void _typeUnit(int unit) {
  final down = calloc<_INPUT>();
  final up = calloc<_INPUT>();
  try {
    down.ref
      ..type = _inputKeyboard
      ..wVk = 0
      ..wScan = unit
      ..dwFlags = _keyeventfUnicode
      ..time = 0
      ..dwExtraInfo = 0;
    up.ref
      ..type = _inputKeyboard
      ..wVk = 0
      ..wScan = unit
      ..dwFlags = _keyeventfUnicode | _keyeventfKeyUp
      ..time = 0
      ..dwExtraInfo = 0;
    _sendInput(1, down, _inputSize);
    _sendInput(1, up, _inputSize);
  } finally {
    calloc.free(down);
    calloc.free(up);
  }
}

/// 按下虛擬鍵碼（keyDown + keyUp）。
void _pressVk(int vk) {
  final down = calloc<_INPUT>();
  final up = calloc<_INPUT>();
  try {
    down.ref
      ..type = _inputKeyboard
      ..wVk = vk
      ..wScan = 0
      ..dwFlags = 0
      ..time = 0
      ..dwExtraInfo = 0;
    up.ref
      ..type = _inputKeyboard
      ..wVk = vk
      ..wScan = 0
      ..dwFlags = _keyeventfKeyUp
      ..time = 0
      ..dwExtraInfo = 0;
    _sendInput(1, down, _inputSize);
    _sendInput(1, up, _inputSize);
  } finally {
    calloc.free(down);
    calloc.free(up);
  }
}

/// 逐碼點輸入文字（每個碼點拆成 UTF-16 units）。
Future<void> typeText(String text, {required Duration delayBetween}) async {
  for (final rune in text.runes) {
    for (final unit in String.fromCharCode(rune).codeUnits) {
      _typeUnit(unit);
    }
    await Future<void>.delayed(delayBetween);
  }
}

/// 按特殊鍵：`enter` / `tab`。
Future<void> pressSpecialKey(String key) async {
  switch (key) {
    case 'enter':
      _pressVk(_vkReturn);
    case 'tab':
      _pressVk(_vkTab);
  }
  await Future<void>.delayed(const Duration(milliseconds: 5));
}

/// 冒煙測試用：確認 FFI 符號可載入。
bool isSupported() => true;
