@TestOn('browser')
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_scanner/main.dart';
import 'package:qr_scanner/models/scan_record.dart';
import 'package:qr_scanner/services/history_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:web/web.dart' as web;

/// 頁面級 widget 測試：五個頁面都要能完整建構並可互動。
///
/// - VM 執行：不可行（頁面傳遞依賴 package:web，僅能在瀏覽器編譯）
/// - Chrome 執行：`flutter test test/pages_test.dart --platform chrome`
///   （真實 DOM / localStorage / JS interop）
///
/// **注意**：Web 測試不可用 `pumpAndSettle`（瀏覽器持續排幀會導致
/// 10 分鐘逾時），一律以固定幫數的 [pump] 推進。

HistoryStore makeStore() {
  SharedPreferencesAsyncPlatform.instance =
      InMemorySharedPreferencesAsync.empty();
  return HistoryStore(prefs: SharedPreferencesAsync());
}

/// 以固定幫數推進畫面與微任務（取代 pumpAndSettle）。
Future<void> settle(
  WidgetTester tester, {
  int frames = 8,
  Duration step = const Duration(milliseconds: 100),
}) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(step);
  }
}

/// 建構測試用 App（含 MaterialApp 導航環境）。
Widget makeApp() => const QrScannerApp();

/// 返回主畫面：掃描頁用「回主畫面」tooltip，其餘頁用系統返回鈕。
///
/// 注意：不可用 `tester.pageBack()`——它找硬編碼的 'Back' tooltip，
/// 而 zh 本地化下返回鈕 tooltip 是「返回」，會找不到而拋錯。
Future<void> goBack(WidgetTester tester) async {
  final homeBtn = find.byTooltip('回主畫面');
  if (tester.any(homeBtn)) {
    await tester.tap(homeBtn);
    return;
  }
  final backButton = find.byType(BackButton);
  if (tester.any(backButton)) {
    await tester.tap(backButton);
    return;
  }
  await tester.pageBack();
}

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  tearDown(() {
    // 還原 locale，避免影響其他測試。
    TestWidgetsFlutterBinding.instance.platformDispatcher.localeTestValue =
        const Locale('en', 'US');
  });

  testWidgets('【迴歸】zh-Hant 裝置：所有頁面 AppBar 正常（MaterialLocalizations 可用）',
      (tester) async {
    // 重現真機根因：zh-Hant locale + 只用 DefaultMaterialLocalizations 時，
    // AppBar 返回鈕讀 backButtonTooltip 會 null check 崩潰。
    tester.platformDispatcher.localeTestValue = const Locale('zh', 'Hant');
    tester.platformDispatcher.localesTestValue = const [
      Locale('zh', 'Hant'),
    ];

    await tester.pumpWidget(makeApp());
    await settle(tester);

    // 主畫面。
    expect(find.text('掃描條碼'), findsOneWidget);

    // 逐頁進出（每頁都有 AppBar／返回鈕／本地化依賴）。
    for (final entry in ['掃描條碼', '拍照辨識', '掃描紀錄', '連接電腦']) {
      await tester.tap(find.text(entry));
      await settle(tester);
      await goBack(tester);
      await settle(tester);
      expect(find.text(entry), findsOneWidget, reason: '返回主畫面後應可再次進入 $entry');
    }
  });

  testWidgets('主畫面：四個功能入口完整建構', (tester) async {
    await tester.pumpWidget(makeApp());
    await settle(tester);
    expect(find.text('通用條碼掃描器'), findsOneWidget);
    expect(find.text('掃描條碼'), findsOneWidget);
    expect(find.text('拍照辨識'), findsOneWidget);
    expect(find.text('掃描紀錄'), findsOneWidget);
    expect(find.text('連接電腦'), findsOneWidget);
  });

  testWidgets('主畫面 → 掃描紀錄頁：可導航且列出已存紀錄', (tester) async {
    // 先塞兩筆紀錄。
    final store = makeStore();
    await store.add(ScanRecord.create(
      content: 'https://example.com/a',
      format: 'qrCode',
    ));
    await store.add(ScanRecord.create(
      content: '4712345678901',
      format: 'ean13',
    ));

    await tester.pumpWidget(makeApp());
    await settle(tester);

    await tester.tap(find.text('掃描紀錄'));
    await settle(tester, frames: 12);

    expect(find.text('https://example.com/a'), findsOneWidget);
    expect(find.text('4712345678901'), findsOneWidget);
    // subtitle 為合併字串（格式・時間），以包含比對。
    expect(find.textContaining('QR Code'), findsOneWidget);
    expect(find.textContaining('EAN-13'), findsOneWidget);
  });

  testWidgets('掃描紀錄頁：搜尋過濾正常', (tester) async {
    final store = makeStore();
    await store.add(ScanRecord.create(content: 'https://aaa.com', format: 'qrCode'));
    await store.add(ScanRecord.create(content: '4712345678901', format: 'ean13'));

    await tester.pumpWidget(makeApp());
    await settle(tester);
    await tester.tap(find.text('掃描紀錄'));
    await settle(tester, frames: 12);

    await tester.enterText(find.byType(TextField), 'ean');
    await settle(tester);

    expect(find.text('4712345678901'), findsOneWidget);
    expect(find.text('https://aaa.com'), findsNothing);
  });

  testWidgets('掃描紀錄頁：清空需確認對話框', (tester) async {
    final store = makeStore();
    await store.add(ScanRecord.create(content: 'x', format: 'qrCode'));

    await tester.pumpWidget(makeApp());
    await settle(tester);
    await tester.tap(find.text('掃描紀錄'));
    await settle(tester, frames: 12);

    await tester.tap(find.byTooltip('清空所有紀錄'));
    await settle(tester);
    expect(find.text('清空所有紀錄？'), findsOneWidget);

    // 取消 → 紀錄還在。
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await settle(tester);
    expect(find.text('x'), findsOneWidget);
  });

  testWidgets('拍照辨識頁：完整建構（Web 環境注入 file input）', (tester) async {
    await tester.pumpWidget(makeApp());
    await settle(tester);
    await tester.tap(find.text('拍照辨識'));
    await settle(tester);

    expect(find.text('從相簿選擇'), findsOneWidget);
    expect(find.text('不需要相機權限；變焦請用拍照辨識'), findsOneWidget);
    // Web 環境：兩個 file input 已注入 DOM。
    if (kIsWeb) {
      expect(
        web.document.getElementById('qr-camera-input'),
        isNotNull,
        reason: '拍照 input 應已注入 DOM',
      );
      expect(
        web.document.getElementById('qr-gallery-input'),
        isNotNull,
        reason: '相簿 input 應已注入 DOM',
      );
    }
  });

  testWidgets('連接電腦頁：手動輸入表單 + 狀態卡完整建構', (tester) async {
    await tester.pumpWidget(makeApp());
    await settle(tester);
    await tester.tap(find.text('連接電腦'));
    await settle(tester);

    expect(find.text('未配對'), findsOneWidget);
    expect(find.text('掃描電腦上的 QR Code'), findsOneWidget);
    expect(find.text('手動輸入'), findsOneWidget);
    expect(find.text('6 位配對碼'), findsOneWidget);
  });

  testWidgets('連接電腦頁：空欄位按配對 → 提示而不崩潰', (tester) async {
    await tester.pumpWidget(makeApp());
    await settle(tester);
    await tester.tap(find.text('連接電腦'));
    await settle(tester);

    await tester.tap(find.text('配對'));
    await settle(tester);
    expect(find.text('請輸入位址與 6 位配對碼'), findsOneWidget);
  });

  testWidgets('掃描頁：未啟動相機時顯示啟動按鈕與回主畫面鈕', (tester) async {
    await tester.pumpWidget(makeApp());
    await settle(tester);
    await tester.tap(find.text('掃描條碼'));
    await settle(tester);

    expect(find.text('啟動相機'), findsOneWidget);
    expect(find.byTooltip('回主畫面'), findsOneWidget);
  });

  testWidgets('逐頁導航零例外：主畫面 ↔ 拍照辨識 ↔ 紀錄', (tester) async {
    // 註：widget 測試中任何建構例外會由框架自動使測試失敗，
    // 不需（也不應）覆寫 FlutterError.onError（會破壞 binding 的
    // 例外處理狀態機）。
    // ignore: avoid_print
    print('MARKER-1 start');
    await tester.pumpWidget(makeApp());
    await settle(tester);
    // ignore: avoid_print
    print('MARKER-2 home ok, ex=${tester.takeException()}');

    for (final entry in ['拍照辨識', '掃描紀錄']) {
      await tester.tap(find.text(entry));
      await settle(tester);
      // ignore: avoid_print
      print('MARKER-3 $entry, ex=${tester.takeException()}');
      await goBack(tester);
      await settle(tester);
      // ignore: avoid_print
      print('MARKER-4 back from $entry, ex=${tester.takeException()}');
    }
    expect(find.text('掃描條碼'), findsOneWidget);
  });
}
