import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Cloudflare Quick Tunnel 管理器（B2.4）。
///
/// **背景**：HTTPS 頁面（GitHub Pages PWA）被瀏覽器 mixed content
/// 政策禁止開啟 `ws://` 連線 → 區網直連配對必然失敗。
/// 唯一可行路徑是 `wss://`，由 cloudflared quick tunnel 提供。
///
/// **設計**：
/// - Tunnel 生命週期跟著 **App**（不是服務開關）→ 重複啟停服務
///   不會重複建 tunnel，避開 Cloudflare 429 限流。
/// - cloudflared 二進位未安裝時**自動下載**（首次約 25MB），
///   存於 App 支援目錄，使用者零安裝。
class TunnelManager {
  Process? _process;
  Completer<String>? _urlCompleter;
  StreamSubscription<String>? _outSub;
  StreamSubscription<String>? _errSub;
  String? _currentUrl;
  String? _binaryPath;
  bool _downloading = false;

  /// 目前 tunnel 的 wss URL（未啟動為 null）。
  String? get wssUrl => _currentUrl;

  bool get isRunning => _process != null;

  /// 下載進度（0.0 ~ 1.0），供 UI 顯示。
  double get downloadProgress => _downloadProgress;
  double _downloadProgress = 0;

  static const List<String> _candidates = [
    '/opt/homebrew/bin/cloudflared',
    '/usr/local/bin/cloudflared',
    'cloudflared',
  ];

  /// 尋找 cloudflared 執行檔（系統路徑或先前自動下載的副本）。
  Future<String?> findBinary() async {
    if (_binaryPath != null) {
      final f = File(_binaryPath!);
      if (await f.exists()) return _binaryPath;
    }
    for (final candidate in _candidates) {
      try {
        final result = await Process.run(candidate, ['--version']);
        if (result.exitCode == 0) return candidate;
      } catch (_) {
        // 繼續嘗試下一個候選路徑。
      }
    }
    final downloaded = await _downloadedPath();
    if (downloaded != null && await File(downloaded).exists()) {
      _binaryPath = downloaded;
      return downloaded;
    }
    return null;
  }

  /// 確保 cloudflared 可用：找不到就自動從 GitHub 下載。
  ///
  /// 回傳執行檔路徑；下載失敗拋 [TunnelException]。
  Future<String> ensureBinary({void Function(double progress)? onProgress}) async {
    final existing = await findBinary();
    if (existing != null) return existing;

    if (_downloading) {
      throw const TunnelException('cloudflared 正在下載中，請稍候');
    }
    _downloading = true;
    try {
      final dir = await _supportDir();
      final target = File(
        Platform.isWindows
            ? '${dir.path}/cloudflared.exe'
            : '${dir.path}/cloudflared',
      );

      // 依平台與架構選擇發佈檔。
      final arch = Platform.version.contains('arm64') ||
              Platform.operatingSystemVersion.contains('ARM')
          ? 'arm64'
          : 'amd64';
      final Uri assetUri;
      bool isTgz = false;
      if (Platform.isMacOS) {
        isTgz = true;
        assetUri = Uri.parse(
          'https://github.com/cloudflare/cloudflared/releases/latest/download/'
          'cloudflared-darwin-$arch.tgz',
        );
      } else if (Platform.isWindows) {
        assetUri = Uri.parse(
          'https://github.com/cloudflare/cloudflared/releases/latest/download/'
          'cloudflared-windows-amd64.exe',
        );
      } else {
        throw const TunnelException('此平台不支援自動下載 cloudflared');
      }

      onProgress?.call(0);
      final client = HttpClient();
      try {
        final request = await client.getUrl(assetUri);
        final response = await request.close();
        if (response.statusCode != 200) {
          throw TunnelException(
            'cloudflared 下載失敗（HTTP ${response.statusCode}）',
          );
        }
        final total = response.contentLength;
        final sink = target.openWrite();
        var received = 0;
        await for (final chunk in response) {
          received += chunk.length;
          sink.add(chunk);
          if (total > 0) {
            _downloadProgress = received / total;
            onProgress?.call(_downloadProgress);
          }
        }
        await sink.close();
      } finally {
        client.close();
      }

      if (isTgz) {
        // macOS 發佈檔為 tgz：解壓縮取出 binary。
        final extract = await Process.run('tar', [
          '-xzf',
          target.path,
          '-C',
          dir.path,
        ]);
        final extracted = File('${dir.path}/cloudflared');
        if (extract.exitCode != 0 || !await extracted.exists()) {
          throw const TunnelException('cloudflared 解壓縮失敗');
        }
        await extracted.delete(); // tgz 內容已解出，移除壓縮檔本體
        // 重新命名 tgz 內的 binary（tgz 內檔名即 cloudflared）。
      }
      if (!Platform.isWindows) {
        await Process.run('chmod', ['+x', target.path]);
      }

      _binaryPath = target.path;
      onProgress?.call(1);
      return target.path;
    } finally {
      _downloading = false;
    }
  }

  Future<Directory> _supportDir() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/bin');
    await dir.create(recursive: true);
    return dir;
  }

  Future<String?> _downloadedPath() async {
    try {
      final dir = await _supportDir();
      final name = Platform.isWindows ? 'cloudflared.exe' : 'cloudflared';
      final file = File('${dir.path}/$name');
      if (await file.exists()) return file.path;
    } catch (_) {}
    return null;
  }

  /// 啟動 quick tunnel；成功回傳 wss URL（逾時回傳 null）。
  ///
  /// 拋出 [TunnelException]：cloudflared 不可用、429 限流等。
  Future<String?> start(
    int port, {
    Duration timeout = const Duration(seconds: 40),
  }) async {
    await stop();
    final binary = await ensureBinary();

    _urlCompleter = Completer<String>();
    var rateLimited = false;
    final pattern = RegExp(r'https://[a-zA-Z0-9-]+\.trycloudflare\.com');

    try {
      _process = await Process.start(binary, [
        'tunnel',
        '--no-autoupdate',
        '--url',
        'ws://localhost:$port',
      ]);
    } catch (e) {
      throw TunnelException('無法啟動 cloudflared：$e');
    }

    void handleLine(String line) {
      if (line.contains('429') || line.contains('provisioning failed')) {
        rateLimited = true;
        if (_urlCompleter != null && !_urlCompleter!.isCompleted) {
          _urlCompleter!.completeError(const TunnelException(
            'Cloudflare 限流中（429）。請等 1–2 分鐘後重新啟動服務，'
            '或於設定填入具名 Tunnel 主機。',
          ));
        }
        return;
      }
      final match = pattern.firstMatch(line);
      if (match != null && _urlCompleter != null && !_urlCompleter!.isCompleted) {
        _currentUrl = match.group(0)!.replaceFirst('https://', 'wss://');
        _urlCompleter!.complete(_currentUrl);
      }
    }

    _outSub = _process!.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(handleLine);
    _errSub = _process!.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(handleLine);

    _process!.exitCode.then((code) {
      if (_urlCompleter != null && !_urlCompleter!.isCompleted) {
        _urlCompleter!.completeError(
          rateLimited
              ? const TunnelException('cloudflared 提前結束（限流）')
              : TunnelException('cloudflared 提前結束（exit $code）'),
        );
      }
    });

    try {
      final url = await _urlCompleter!.future.timeout(timeout);
      // trycloudflare 的 DNS 紀錄需要數秒傳播。**不要立刻查詢**——
      // 立即查會得到 NXDOMAIN，被系統解析器負向快取約 30 秒，
      // 之後的重試全部撞快取（實測教訓）。先等 10 秒再開始輪詢。
      final host = Uri.parse(url).host;
      await Future<void>.delayed(const Duration(seconds: 10));
      final dnsDeadline = DateTime.now().add(const Duration(seconds: 90));
      while (DateTime.now().isBefore(dnsDeadline)) {
        try {
          final addresses = await InternetAddress.lookup(host);
          if (addresses.isNotEmpty) return url;
        } on SocketException {
          // DNS 尚未傳播（實測最長可超過 60 秒），稍後再試。
        }
        await Future<void>.delayed(const Duration(seconds: 5));
      }
      return url;
    } on TimeoutException {
      return null;
    } on TunnelException {
      await stop();
      rethrow;
    }
  }

  /// 停止 tunnel。
  Future<void> stop() async {
    _outSub?.cancel();
    _errSub?.cancel();
    _outSub = null;
    _errSub = null;
    _urlCompleter = null;
    _currentUrl = null;
    final process = _process;
    _process = null;
    if (process != null) {
      process.kill();
      try {
        await process.exitCode.timeout(const Duration(seconds: 3));
      } on TimeoutException {
        process.kill(ProcessSignal.sigkill);
      }
    }
  }
}

/// Tunnel 操作錯誤。
class TunnelException implements Exception {
  final String message;
  const TunnelException(this.message);

  @override
  String toString() => message;
}
