import 'package:flutter/material.dart';

/// 掃描取景框遮罩。
///
/// **約束（SPEC C-1）**：暗色遮罩一律使用 `Path()..fillType =
/// PathFillType.evenOdd`（addRect + addRRect 鏤空），
/// **禁用** `Path.combine(PathOperation.difference)`——部分 web 渲染
/// 路徑上結果不可靠（原發票掃描器實機驗證 evenOdd 正常）。
///
/// 視覺元素：暗色遮罩 + 圓角括號 + 掃描線動畫 + 成功脈衝（綠色閃爍）。
class ScanOverlay extends StatefulWidget {
  /// 取景框佔畫面寬度比例。
  final double windowWidthRatio;

  /// 取景框寬高比（寬 / 高）。
  final double aspectRatio;

  /// 掃描成功脈衝觸發器（遞增即觸發一次綠色脈衝）。
  final int pulseCounter;

  const ScanOverlay({
    super.key,
    this.windowWidthRatio = 0.78,
    this.aspectRatio = 1.0,
    this.pulseCounter = 0,
  });

  @override
  State<ScanOverlay> createState() => _ScanOverlayState();
}

class _ScanOverlayState extends State<ScanOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _scanController;
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    // 掃描線：上下往返，2 秒一輪。
    _scanController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat(reverse: true);
    // 成功脈衝：0.6 秒淡出。
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
  }

  @override
  void didUpdateWidget(covariant ScanOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pulseCounter > oldWidget.pulseCounter &&
        widget.pulseCounter > 0) {
      _pulseController.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _scanController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([_scanController, _pulseController]),
      builder: (context, _) => CustomPaint(
        painter: _ScanOverlayPainter(
          scanT: _scanController.value,
          pulseT: Curves.easeOut.transform(_pulseController.value),
          windowWidthRatio: widget.windowWidthRatio,
          aspectRatio: widget.aspectRatio,
        ),
        size: Size.infinite,
      ),
    );
  }
}

class _ScanOverlayPainter extends CustomPainter {
  final double scanT;
  final double pulseT;
  final double windowWidthRatio;
  final double aspectRatio;

  _ScanOverlayPainter({
    required this.scanT,
    required this.pulseT,
    required this.windowWidthRatio,
    required this.aspectRatio,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final window = _windowRect(size);

    // 1. 暗色遮罩（C-1：evenOdd 鏤空，禁用 Path.combine）。
    final mask = Path()..fillType = PathFillType.evenOdd;
    mask.addRect(Offset.zero & size);
    mask.addRRect(
      RRect.fromRectAndRadius(window, const Radius.circular(16)),
    );
    canvas.drawPath(mask, Paint()..color = const Color(0x99000000));

    // 2. 成功脈衝：綠色光暈（淡出）。
    if (pulseT > 0) {
      final pulsePaint = Paint()
        ..color = Color.lerp(
          const Color(0x0034C759),
          const Color(0x6634C759),
          pulseT,
        )!
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6;
      canvas.drawRRect(
        RRect.fromRectAndRadius(window.deflate(4), const Radius.circular(14)),
        pulsePaint,
      );
    }

    // 3. 圓角括號（四角）。
    final bracketPaint = Paint()
      ..color = pulseT > 0.3
          ? const Color(0xFF34C759)
          : Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    _paintBrackets(canvas, window, bracketPaint);

    // 4. 掃描線（上下往返）。
    final lineY = window.top + window.height * scanT;
    final lineRect = Rect.fromLTRB(
      window.left + 12,
      lineY - 1.5,
      window.right - 12,
      lineY + 1.5,
    );
    final linePaint = Paint()
      ..shader = LinearGradient(
        colors: [
          Colors.white.withAlpha(0),
          Colors.white.withAlpha(230),
          Colors.white.withAlpha(0),
        ],
      ).createShader(lineRect);
    canvas.drawRRect(
      RRect.fromRectAndRadius(lineRect, const Radius.circular(1.5)),
      linePaint,
    );
  }

  Rect _windowRect(Size size) {
    final width = size.width * windowWidthRatio;
    final height = width / aspectRatio;
    final left = (size.width - width) / 2;
    final top = (size.height - height) / 2;
    return Rect.fromLTWH(left, top, width, height);
  }

  /// 繪製四個圓角括號。
  void _paintBrackets(Canvas canvas, Rect window, Paint paint) {
    const length = 28.0;
    const radius = 12.0;
    final path = Path();

    // 左上
    path
      ..moveTo(window.left, window.top + radius + length)
      ..lineTo(window.left, window.top + radius)
      ..quadraticBezierTo(
        window.left,
        window.top,
        window.left + radius,
        window.top,
      )
      ..lineTo(window.left + radius + length, window.top);
    // 右上
    path
      ..moveTo(window.right - radius - length, window.top)
      ..lineTo(window.right - radius, window.top)
      ..quadraticBezierTo(
        window.right,
        window.top,
        window.right,
        window.top + radius,
      )
      ..lineTo(window.right, window.top + radius + length);
    // 右下
    path
      ..moveTo(window.right, window.bottom - radius - length)
      ..lineTo(window.right, window.bottom - radius)
      ..quadraticBezierTo(
        window.right,
        window.bottom,
        window.right - radius,
        window.bottom,
      )
      ..lineTo(window.right - radius - length, window.bottom);
    // 左下
    path
      ..moveTo(window.left + radius + length, window.bottom)
      ..lineTo(window.left + radius, window.bottom)
      ..quadraticBezierTo(
        window.left,
        window.bottom,
        window.left,
        window.bottom - radius,
      )
      ..lineTo(window.left, window.bottom - radius - length);

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _ScanOverlayPainter oldDelegate) =>
      oldDelegate.scanT != scanT ||
      oldDelegate.pulseT != pulseT ||
      oldDelegate.windowWidthRatio != windowWidthRatio ||
      oldDelegate.aspectRatio != aspectRatio;
}
