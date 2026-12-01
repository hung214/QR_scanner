import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

/// 開機自動啟動（B3.3）。
///
/// - Windows：寫入登錄 `HKCU\Software\Microsoft\Windows\CurrentVersion\Run`。
/// - macOS：API 不提供程式化設定，請引導使用者手動加入「登入項目」
///   （見 docs/DESKTOP.md），UI 端此設定標記為不支援。
class AutoStart {
  AutoStart._();

  static const String _valueName = 'BarcodeAgent';

  /// 目前平台是否支援程式化設定自動啟動。
  static bool get isSupported => Platform.isWindows;

  /// 設定或取消自動啟動（同步登錄操作）。
  static bool setEnabled(bool enabled) {
    if (!Platform.isWindows) return false;
    return _windowsSetEnabled(enabled);
  }

  // ---------------------------------------------------------------------------
  // Windows 登錄（advapi32.dll）
  // ---------------------------------------------------------------------------

  static final DynamicLibrary _advapi32 = DynamicLibrary.open('advapi32.dll');

  /// HKEY_CURRENT_USER。
  static final Pointer<Void> _hkeyCurrentUser =
      Pointer<Void>.fromAddress(0x80000001);

  /// KEY_READ | KEY_WRITE。
  static const int _keyReadWrite = 0x000F003F;

  /// REG_SZ。
  static const int _regSz = 1;

  /// LSTATUS RegOpenKeyExW(HKEY, LPCWSTR, DWORD, REGSAM, PHKEY);
  static final int Function(Pointer<Void>, Pointer<Uint16>, int, int,
          Pointer<Pointer<Void>>) _regOpenKeyExW =
      _advapi32.lookupFunction<
          Int32 Function(Pointer<Void>, Pointer<Uint16>, Uint32, Uint32,
              Pointer<Pointer<Void>>),
          int Function(Pointer<Void>, Pointer<Uint16>, int, int,
              Pointer<Pointer<Void>>)>('RegOpenKeyExW');

  /// LSTATUS RegSetValueExW(HKEY, LPCWSTR, DWORD, DWORD, const BYTE*, DWORD);
  static final int Function(Pointer<Void>, Pointer<Uint16>, int, int,
          Pointer<Uint16>, int) _regSetValueExW =
      _advapi32.lookupFunction<
          Int32 Function(Pointer<Void>, Pointer<Uint16>, Uint32, Uint32,
              Pointer<Uint16>, Uint32),
          int Function(Pointer<Void>, Pointer<Uint16>, int, int,
              Pointer<Uint16>, int)>('RegSetValueExW');

  /// LSTATUS RegDeleteValueW(HKEY, LPCWSTR);
  static final int Function(Pointer<Void>, Pointer<Uint16>) _regDeleteValueW =
      _advapi32.lookupFunction<
          Int32 Function(Pointer<Void>, Pointer<Uint16>),
          int Function(Pointer<Void>, Pointer<Uint16>)>('RegDeleteValueW');

  /// LSTATUS RegCloseKey(HKEY);
  static final int Function(Pointer<Void>) _regCloseKey = _advapi32
      .lookupFunction<Int32 Function(Pointer<Void>),
          int Function(Pointer<Void>)>('RegCloseKey');

  static const String _runKeyPath =
      r'Software\Microsoft\Windows\CurrentVersion\Run';

  static bool _windowsSetEnabled(bool enabled) {
    final keyPath = _runKeyPath.toNativeUtf16().cast<Uint16>();
    final valueName = _valueName.toNativeUtf16().cast<Uint16>();
    Pointer<Void> key = Pointer<Void>.fromAddress(0);
    var ok = false;
    try {
      final keyPtr = calloc<Pointer<Void>>();
      final rc = _regOpenKeyExW(
        _hkeyCurrentUser,
        keyPath,
        0,
        _keyReadWrite,
        keyPtr,
      );
      if (rc != 0) return false;
      key = keyPtr.value;
      calloc.free(keyPtr);

      if (enabled) {
        final exePath =
            '"${Platform.resolvedExecutable}"'.toNativeUtf16().cast<Uint16>();
        try {
          final rcSet = _regSetValueExW(
            key,
            valueName,
            0,
            _regSz,
            exePath,
            (Platform.resolvedExecutable.length + 3) * 2,
          );
          ok = rcSet == 0;
        } finally {
          calloc.free(exePath);
        }
      } else {
        final rcDel = _regDeleteValueW(key, valueName);
        // 值不存在（ERROR_FILE_NOT_FOUND = 2）也算成功。
        ok = rcDel == 0 || rcDel == 2;
      }
      return ok;
    } finally {
      if (key.address != 0) _regCloseKey(key);
      calloc.free(keyPath);
      calloc.free(valueName);
    }
  }
}
