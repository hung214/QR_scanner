import 'package:shared_preferences/shared_preferences.dart';

import 'input_scheduler.dart';

/// 代理程式設定（B3.3）。
///
/// - [suffixKey]：送出後綴鍵（Enter／Tab／無）。
/// - [charDelayMs]：逐字輸入間隔（預設 10ms）。
/// - [autoStart]：開機自動啟動（Windows 登錄 Run key；macOS 請見文件手動設定）。
/// - [listenLan]：監聽區網（0.0.0.0）或僅本機（127.0.0.1，供 Tunnel 使用）。
/// - [port]：WebSocket 監聽埠。
/// - [tunnelHostname]：Cloudflare Tunnel 主機名（設定後 QR 使用 wss URL）。
class SettingsStore {
  /// 建構（可注入 [SharedPreferencesAsync] 供測試）。
  SettingsStore({SharedPreferencesAsync? prefs})
      : _prefs = prefs ?? SharedPreferencesAsync();

  static const String _keySuffix = 'settings.suffix';
  static const String _keyDelay = 'settings.charDelayMs';
  static const String _keyAutoStart = 'settings.autoStart';
  static const String _keyListenLan = 'settings.listenLan';
  static const String _keyPort = 'settings.port';
  static const String _keyTunnel = 'settings.tunnelHostname';

  final SharedPreferencesAsync _prefs;

  SuffixKey _suffixKey = SuffixKey.enter;
  int _charDelayMs = 10;
  bool _autoStart = false;
  bool _listenLan = true;
  int _port = 8787;
  String _tunnelHostname = '';

  /// 後綴鍵。
  SuffixKey get suffixKey => _suffixKey;

  /// 逐字延遲（毫秒）。
  int get charDelayMs => _charDelayMs;

  /// 開機自動啟動。
  bool get autoStart => _autoStart;

  /// 是否監聽區網。
  bool get listenLan => _listenLan;

  /// 監聽埠。
  int get port => _port;

  /// Tunnel 主機名（空字串 = 未設定）。
  String get tunnelHostname => _tunnelHostname;

  /// 讀取設定。
  Future<void> load() async {
    _suffixKey = SuffixKey.fromName(await _prefs.getString(_keySuffix));
    _charDelayMs =
        (await _prefs.getInt(_keyDelay))?.clamp(0, 500) ?? 10;
    _autoStart = await _prefs.getBool(_keyAutoStart) ?? false;
    _listenLan = await _prefs.getBool(_keyListenLan) ?? true;
    _port = (await _prefs.getInt(_keyPort))?.clamp(1024, 65535) ?? 8787;
    _tunnelHostname = await _prefs.getString(_keyTunnel) ?? '';
  }

  /// 設定後綴鍵。
  Future<void> setSuffixKey(SuffixKey value) async {
    _suffixKey = value;
    await _prefs.setString(_keySuffix, value.name);
  }

  /// 設定逐字延遲。
  Future<void> setCharDelayMs(int value) async {
    _charDelayMs = value.clamp(0, 500);
    await _prefs.setInt(_keyDelay, _charDelayMs);
  }

  /// 設定自動啟動。
  Future<void> setAutoStart(bool value) async {
    _autoStart = value;
    await _prefs.setBool(_keyAutoStart, value);
  }

  /// 設定監聽範圍。
  Future<void> setListenLan(bool value) async {
    _listenLan = value;
    await _prefs.setBool(_keyListenLan, value);
  }

  /// 設定埠。
  Future<void> setPort(int value) async {
    _port = value.clamp(1024, 65535);
    await _prefs.setInt(_keyPort, _port);
  }

  /// 設定 Tunnel 主機名。
  Future<void> setTunnelHostname(String value) async {
    _tunnelHostname = value.trim();
    await _prefs.setString(_keyTunnel, _tunnelHostname);
  }
}
