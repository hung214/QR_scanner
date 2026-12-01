import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../models/scan_record.dart';
import '../services/barcode_format_util.dart';
import '../services/camera_capability.dart';
import '../services/device_link.dart';
import '../services/history_store.dart';
import '../services/preview_stabilizer.dart';
import '../services/scan_feedback.dart';
import '../widgets/result_dialog.dart';
import '../widgets/scan_overlay.dart';

/// 掃描頁（A1 + A2）。
///
/// **硬約束（重建時必須遵守）**：
///
/// **C-2 controller 生命週期**：controller **只建立一次**（首次啟動時）；
/// - 重啟 ＝ 同一 controller `stop()` + `start()`；
/// - 切鏡頭 ＝ `switchCamera()`（失敗退回整組重啟）；
/// - `dispose()` 只在「啟動失敗」與「畫面卸載」時呼叫。
/// web 端任意重建會在 DOM 殘留多個 `<video>` → 版面錯亂、能力偵測失效。
///
/// **C-3 禁用 scanWindow**：mobile_scanner 文件明載 web 不支援該參數，
/// 且內部以正規化座標比較，傳像素座標會濾掉所有偵測。
/// → MobileScanner widget **不傳 scanWindow**，全畫面偵測，
/// 取景框（[ScanOverlay]）僅為視覺引導。
class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  /// C-2：唯一的 controller 實例；null = 尚未啟動。
  MobileScannerController? _controller;

  /// 偵測是否進行中（結果 Dialog 開啟期間為 false，但相機不停止）。
  bool _isScanning = false;

  /// 相機串流是否存活（stop 後為 false；與 _isScanning 分開追蹤，
  /// 因為結果 Dialog 期間偵測暫停但相機仍運作）。
  bool _cameraActive = false;

  /// 啟動流程進行中（防止重複點擊）。
  bool _isStarting = false;

  /// 結果 Dialog 是否開啟（開啟期間不處理新的偵測）。
  bool _dialogOpen = false;

  /// A1.3 去重：上次成功偵測。
  String? _lastContent;
  DateTime? _lastDetectAt;

  /// A1.3 去重視窗。
  static const Duration _dedupWindow = Duration(seconds: 2);

  /// A2.3/A2.4 能力狀態。
  bool _torchSupported = false;
  bool _torchOn = false;
  ({double min, double max, double step})? _zoomRange;
  double _zoomValue = 1.0;

  /// A2.2 目前鏡頭方向。
  CameraFacing _facing = CameraFacing.back;

  /// A2.6 背景前景生命週期。
  late final AppLifecycleListener _lifecycleListener;
  bool _needsRestartOnResume = false;

  final HistoryStore _history = HistoryStore();

  /// 成功脈衝計數器（傳給 ScanOverlay）。
  int _pulseCounter = 0;

  @override
  void initState() {
    super.initState();
    // A2.6：進背景釋放串流、回前景自動重啟並重新綁定預覽。
    // 以 `_needsRestartOnResume` 旗標記錄「曾經在掃描」，
    // 確保任何狀態序列（inactive→paused、hidden→detached 等）回前景都會重啟。
    _lifecycleListener = AppLifecycleListener(
      onStateChange: _onLifecycleStateChanged,
    );
  }

  void _onLifecycleStateChanged(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.inactive ||
            AppLifecycleState.hidden ||
            AppLifecycleState.paused ||
            AppLifecycleState.detached:
        if (_cameraActive) {
          _needsRestartOnResume = true;
          _stopCamera();
        }
      case AppLifecycleState.resumed:
        if (_needsRestartOnResume && !_dialogOpen) {
          _needsRestartOnResume = false;
          _startCamera();
        }
    }
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    // C-2：dispose 只在畫面卸載時呼叫。
    _controller?.dispose();
    _controller = null;
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // 相機啟停（C-2：controller 只建立一次）
  // ---------------------------------------------------------------------------

  /// 啟動相機（首次點擊建立 controller，之後重用）。
  Future<void> _startCamera() async {
    if (_isScanning || _isStarting || _dialogOpen) return;
    setState(() => _isStarting = true);

    try {
      // C-2：controller 只在首次啟動時建立一次。
      _controller ??= MobileScannerController(
        autoStart: false,
        facing: _facing,
        formats: BarcodeFormatUtil.scannerFormats,
      );
      await _controller!.start();
      if (!mounted) return;
      setState(() {
        _isScanning = true;
        _isStarting = false;
        _cameraActive = true;
      });
      // A2.7：iOS Safari 啟動後穩定預覽。
      await stabilizePreview();
      // A2.3/A2.4：能力偵測（支援才顯示按鈕）。
      await _detectCapabilities();
    } on MobileScannerException catch (e) {
      // C-2：啟動失敗 → 允許 dispose 重來。
      await _controller?.dispose();
      _controller = null;
      if (!mounted) return;
      setState(() {
        _isScanning = false;
        _isStarting = false;
        _cameraActive = false;
        _torchSupported = false;
        _zoomRange = null;
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(_errorMessage(e)), duration: const Duration(seconds: 4)),
        );
    } catch (_) {
      await _controller?.dispose();
      _controller = null;
      if (!mounted) return;
      setState(() {
        _isScanning = false;
        _isStarting = false;
        _cameraActive = false;
      });
    }
  }

  /// 停止相機（同一 controller stop，不 dispose；釋放串流）。
  Future<void> _stopCamera() async {
    try {
      // 停止前先關閉補光燈，避免殘留。
      if (_torchOn) {
        _torchOn = false;
        await setTorch(false);
      }
      await _controller?.stop();
    } catch (_) {
      // 已停止或未初始化，忽略。
    }
    if (mounted) {
      setState(() {
        _isScanning = false;
        _cameraActive = false;
      });
    }
  }

  /// A2.3/A2.4：偵測補光燈與變焦能力（不支援則不顯示按鈕）。
  Future<void> _detectCapabilities() async {
    final torchSupported = _facing == CameraFacing.back && await isTorchSupported();
    final zoom = _facing == CameraFacing.back ? await zoomRange() : null;
    if (!mounted) return;
    setState(() {
      _torchSupported = torchSupported;
      _torchOn = false;
      _zoomRange = zoom;
      _zoomValue = zoom?.min ?? 1.0;
    });
  }

  /// A2.5：錯誤分類與恢復指引。
  String _errorMessage(MobileScannerException e) {
    if (e.errorCode == MobileScannerErrorCode.permissionDenied) {
      return '相機權限被拒絕。請點網址列左側「鎖頭/相機」圖示 → 將相機設為「允許」，'
          '然後按「重新啟動相機」。';
    }
    final message = e.errorDetails?.message ?? '';
    if (message.contains('NotReadableError') ||
        message.contains('TrackStartError')) {
      return '相機被其他應用程式占用。請關閉其他使用相機的分頁／App 後重試。';
    }
    if (message.contains('NotFoundError') ||
        message.contains('DevicesNotFoundError') ||
        message.contains('OverconstrainedError')) {
      return '找不到可用的相機。請確認裝置有可用的鏡頭。';
    }
    return '相機啟動失敗：${message.isEmpty ? e.errorCode.name : message}';
  }

  // ---------------------------------------------------------------------------
  // 偵測（A1.2 / A1.3 / B3.4）
  // ---------------------------------------------------------------------------

  void _onDetect(BarcodeCapture capture) {
    if (!_isScanning || _dialogOpen) return;
    for (final barcode in capture.barcodes) {
      final content = barcode.rawValue;
      if (content == null || content.isEmpty) continue;

      // A1.3 去重：相同內容 2 秒內不重複觸發。
      final now = DateTime.now();
      if (content == _lastContent &&
          _lastDetectAt != null &&
          now.difference(_lastDetectAt!) < _dedupWindow) {
        return;
      }
      _lastContent = content;
      _lastDetectAt = now;

      _handleResult(content, barcode.format.name);
      return;
    }
  }

  Future<void> _handleResult(String content, String formatCode) async {
    _pulseCounter++;
    if (mounted) setState(() {});

    // A1.5 成功回饋（震動 + WebAudio）。
    await vibrate();
    await beep();

    // A3.1 存入紀錄。
    final record = ScanRecord.create(content: content, format: formatCode);
    await _history.add(record);

    // B3.4 已配對則推送到桌機代理。
    DeviceLink.instance.sendScan(record);

    // A1.2 暫停「偵測」→ 全螢幕結果 Dialog。
    // **不停相機**：mobile_scanner Web 的 stop() 會釋放串流並清空
    // `<video>.srcObject` → 預覽黑掉（「畫面不見了」bug）；
    // 維持串流存活，僅以 _isScanning/_dialogOpen 閘門停止辨識，
    // 預覽凍結在 Dialog 後方，關閉後無需重建（更徹底符合 C-2）。
    _dialogOpen = true;
    if (!mounted) return;
    setState(() => _isScanning = false);
    await showScanResultDialog(
      context,
      content: content,
      formatCode: formatCode,
      onResume: _resumeDetection,
      onExit: () {
        _dialogOpen = false;
        // 退出掃描：關閉掃描頁回主畫面（controller 於 dispose 釋放）。
        if (mounted && Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        }
      },
    );
  }

  /// 恢復偵測（結果 Dialog 的「繼續掃描」）。
  ///
  /// 相機串流仍在（_cameraActive）→ 只恢復偵測旗標；
  /// 若串流已被釋放（如 Dialog 期間曾進背景）→ 走完整啟動流程。
  void _resumeDetection() {
    _dialogOpen = false;
    if (_cameraActive) {
      if (mounted) setState(() => _isScanning = true);
    } else {
      _startCamera();
    }
  }

  // ---------------------------------------------------------------------------
  // A2.2 切鏡頭
  // ---------------------------------------------------------------------------

  Future<void> _switchCamera() async {
    final controller = _controller;
    if (controller == null || !_isScanning) return;
    final target =
        _facing == CameraFacing.back ? CameraFacing.front : CameraFacing.back;
    try {
      // C-2：切鏡頭＝switchCamera()（內部即 stop → start(direction)）。
      await controller.switchCamera();
      if (!mounted) return;
      setState(() {
        _facing = target;
        _torchSupported = false;
        _torchOn = false;
        _zoomRange = null;
      });
      // A2.7：切鏡頭後穩定預覽 + 重新偵測能力。
      await stabilizePreview();
      await _detectCapabilities();
    } on MobileScannerException {
      // 失敗退回整組重啟（同一 controller stop → start）。
      try {
        await controller.stop();
        await controller.start();
      } catch (_) {
        // 仍失敗：嘗試重新啟動流程。
        if (mounted) {
          setState(() => _isScanning = false);
          await _startCamera();
        }
      }
      if (mounted) setState(() => _facing = target);
    }
  }

  // ---------------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('掃描條碼'),
        leading: IconButton(
          icon: const Icon(Icons.home_outlined),
          tooltip: '回主畫面',
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        actions: [
          if (_controller != null)
            TextButton(
              onPressed: _cameraActive
                  ? () => _stopCamera()
                  : _startCamera,
              child: Text(_cameraActive ? '停止' : '啟動'),
            ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 相機預覽（C-3：不傳 scanWindow，全畫面偵測）。
          if (_controller != null)
            MobileScanner(
              controller: _controller,
              onDetect: _onDetect,
              errorBuilder: _errorBuilder,
              fit: BoxFit.cover,
            )
          else
            _placeholder(),
          // A1.4 取景框（視覺引導）。
          if (_controller != null && !_dialogOpen)
            IgnorePointer(
              child: ScanOverlay(
                pulseCounter: _pulseCounter,
                aspectRatio: _facing == CameraFacing.front ? 1.3 : 1.0,
              ),
            ),
          // 控制列。
          SafeArea(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (_zoomRange != null) _buildZoomSlider(),
                _buildControlRow(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _placeholder() => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.qr_code_scanner_rounded,
              size: 96,
              color: Theme.of(context).colorScheme.primary.withAlpha(140),
            ),
            const SizedBox(height: 16),
            Text(
              _isStarting ? '正在啟動相機…' : '對準條碼即可掃描',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (!_isStarting) ...[
              const SizedBox(height: 20),
              // A2.1：iOS 相機必須由使用者手勢啟動。
              FilledButton.icon(
                onPressed: _startCamera,
                icon: const Icon(Icons.videocam_rounded),
                label: const Text('啟動相機'),
              ),
            ],
          ],
        ),
      );

  /// A2.5 錯誤畫面：分類說明 + 重新啟動相機。
  Widget _errorBuilder(
    BuildContext context,
    MobileScannerException error,
  ) =>
      Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline_rounded, size: 64, color: Colors.red),
              const SizedBox(height: 16),
              Text(
                _errorMessage(error),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: () async {
                  // C-2：從失敗狀態重建（dispose 已在 start 失敗處理）。
                  _controller?.dispose();
                  _controller = null;
                  await _startCamera();
                },
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('重新啟動相機'),
              ),
            ],
          ),
        ),
      );

  /// A2.4 變焦滑桿（支援的機型才顯示，追趕模式套用最新值）。
  Widget _buildZoomSlider() {
    final range = _zoomRange!;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 4),
      child: Row(
        children: [
          const Icon(Icons.zoom_in_rounded, size: 18),
          Expanded(
            child: Slider(
              value: _zoomValue.clamp(range.min, range.max),
              min: range.min,
              max: range.max,
              onChanged: (value) {
                setState(() => _zoomValue = value);
                // 追趕模式：setZoom 內部只套用最新值。
                setZoom(value);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildControlRow() => Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            // A2.3 補光燈（能力偵測，支援才顯示）。
            if (_torchSupported)
              _controlButton(
                icon: _torchOn
                    ? Icons.flash_on_rounded
                    : Icons.flash_off_rounded,
                label: _torchOn ? '關燈' : '補光',
                onTap: _isScanning
                    ? () async {
                        final next = !_torchOn;
                        await setTorch(next);
                        if (mounted) setState(() => _torchOn = next);
                      }
                    : null,
              )
            else
              const SizedBox(width: 56),
            // A2.2 切換鏡頭（相機未啟動時停用）。
            _controlButton(
              icon: Icons.cameraswitch_rounded,
              label: '切換',
              onTap: _isScanning ? _switchCamera : null,
            ),
            const SizedBox(width: 56),
          ],
        ),
      );

  Widget _controlButton({
    required IconData icon,
    required String label,
    required VoidCallback? onTap,
  }) =>
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton.filledTonal(
            onPressed: onTap,
            icon: Icon(icon, size: 24),
          ),
          const SizedBox(height: 4),
          Text(label, style: Theme.of(context).textTheme.labelSmall),
        ],
      );
}
