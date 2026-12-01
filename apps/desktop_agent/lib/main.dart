import 'dart:io';

import 'package:flutter/material.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import 'ui/home_page.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await windowManager.ensureInitialized();

  const windowOptions = WindowOptions(
    title: '條碼代理程式',
    size: Size(560, 780),
    minimumSize: Size(480, 620),
    center: true,
    titleBarStyle: TitleBarStyle.normal,
  );
  await windowManager.waitUntilReadyToShow(windowOptions, () async {
    await windowManager.show();
    await windowManager.focus();
  });

  runApp(const AgentApp());
}

/// 條碼代理程式 App（Phase 2 桌機端）。
class AgentApp extends StatelessWidget {
  const AgentApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '條碼代理程式',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2E6BE6),
        ),
        useMaterial3: true,
      ),
      home: const TrayShell(child: HomePage()),
    );
  }
}

/// Tray 常駐外殼（B1.1）。
///
/// - tray 選單：顯示主視窗 / 結束程式。
/// - 關閉視窗 → 隱藏到 tray（常駐），從 tray 選單真正結束。
class TrayShell extends StatefulWidget {
  const TrayShell({super.key, required this.child});

  final Widget child;

  @override
  State<TrayShell> createState() => _TrayShellState();
}

class _TrayShellState extends State<TrayShell>
    with WindowListener, TrayListener {
  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    trayManager.addListener(this);
    _setupTray();
    // 關閉視窗 = 隱藏到 tray。
    windowManager.setPreventClose(true);
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    trayManager.removeListener(this);
    super.dispose();
  }

  Future<void> _setupTray() async {
    try {
      final iconPath = Platform.isMacOS
          ? 'assets/tray_icon.png'
          : 'assets/tray_icon.ico';
      await trayManager.setIcon(iconPath);
      await trayManager.setToolTip('條碼代理程式');
      await trayManager.setContextMenu(
        Menu(
          items: [
            MenuItem(label: '顯示主視窗', onClick: (_) => _showWindow()),
            MenuItem.separator(),
            MenuItem(label: '結束程式', onClick: (_) => _quit()),
          ],
        ),
      );
    } catch (_) {
      // tray 不可用時（如無圖示檔），不影響主視窗功能。
    }
  }

  Future<void> _showWindow() async {
    await windowManager.show();
    await windowManager.focus();
  }

  Future<void> _quit() async {
    await windowManager.setPreventClose(false);
    await windowManager.close();
    exit(0);
  }

  @override
  void onWindowClose() async {
    // 關閉視窗 → 隱藏到系統匣（常駐）。
    await windowManager.hide();
  }

  @override
  void onTrayIconMouseDown() {
    _showWindow();
  }

  @override
  void onTrayIconRightMouseDown() {
    trayManager.popUpContextMenu();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
