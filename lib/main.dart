import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'screens/home_screen.dart';

void main() {
  // Release 版也顯示可讀的錯誤畫面（預設 release 只顯示灰色方塊，
  // 真機回報時無法得知錯誤內容；改為顯示例外文字以便診斷）。
  ErrorWidget.builder = (details) {
    FlutterError.reportError(details);
    return _ErrorScreen(details: details);
  };
  runApp(const QrScannerApp());
}

/// 錯誤診斷畫面：顯示例外摘要與堆疊（可複製回報）。
class _ErrorScreen extends StatelessWidget {
  const _ErrorScreen({required this.details});

  final FlutterErrorDetails details;

  @override
  Widget build(BuildContext context) {
    final message = details.exception.toString();
    final short = message.length > 600 ? '${message.substring(0, 600)}…' : message;
    return Material(
      color: const Color(0xFFB00020),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.bug_report_rounded, color: Colors.white),
                    SizedBox(width: 8),
                    Text(
                      '發生錯誤（請截圖回報）',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SelectableText(
                  short,
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
                const SizedBox(height: 16),
                const Text(
                  '請完整截圖此畫面並回報，即可精準定位問題。',
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 通用條碼掃描器 App（Web PWA）。
class QrScannerApp extends StatelessWidget {
  const QrScannerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '通用條碼掃描器',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2E6BE6),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF7CA9FF),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      themeMode: ThemeMode.system,
      // **關鍵修復（真機 zh-Hant 全頁灰屏根因）**：
      // DefaultMaterialLocalizations 僅支援 en（isSupported => languageCode == 'en'），
      // 若 supportedLocales 含 zh 卻只用預設 delegate，zh 裝置上
      // MaterialLocalizations 為 null → 所有含 AppBar 返回鈕的頁面
      // 讀 backButtonTooltip 時 null check 崩潰。
      // 改用 GlobalMaterialLocalizations（官方支援 zh-Hant）。
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('zh', 'Hant'),
        Locale('zh'),
        Locale('en'),
      ],
      home: const HomeScreen(),
    );
  }
}
