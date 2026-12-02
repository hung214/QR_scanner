# 通用條碼掃描器 — 產品規格與需求追蹤（SPEC）

> 本檔案為唯一需求來源。所有實作、修改、驗收都必須對照本清單逐項檢查。
>
> **標記約定**：
> - `[x]` 已完成且**通過自動化驗證**（analyze / test / build / 檔案存在性檢查），並註明證據
> - `[~]` 已實作（程式碼存在且編譯通過），**待真機驗證**——A5.3 對應項通過後才能升 `[x]`
> - `[ ]` 未實作
>
> **重置聲明**：2026-12-01 應用戶要求，專案內容全數刪除、GitHub repo 清空重建；
> 所有項目一律重置為 `[ ]`，前一版的所有「證據」作廢，需以重建後的全新產出重新驗證。
> 每次交付需更新本檔的勾選狀態與證據。

---

## 0. 專案架構總覽

| 端 | 技術 | 部署 | 階段 |
|---|---|---|---|
| 手機端（掃描） | Flutter Web PWA | GitHub Pages（HTTPS） | Phase 1 |
| 桌機端（接收 + 模擬鍵盤） | Flutter Desktop（Windows + macOS） | 安裝包（.app / .exe） | Phase 2 |
| 兩端連線 | WebSocket + Cloudflare Tunnel（wss） | — | Phase 2 |
| 共用協定 | `packages/protocol`（Dart 套件，JSON over WS） | — | Phase 2 |

```
手機 PWA（掃描）──掃描結果──▶ 桌機代理 ──模擬鍵盤（文字+Enter）──▶ 任何軟體的焦點欄位
        ▲                           │
        └── 掃 QR 配對（token）──────┘  配對一次，之後自動重連
```

### 決策紀錄

| 日期 | 決策 |
|---|---|
| 2026-12-01 | 專案內容全數刪除、GitHub repo 清空，Phase 1 + Phase 2 全部重建，所有 todolist 重置為未完成 |
| 2026-12-01 | **移除手動輸入功能**（用戶不需要） |

---

## A. 手機端需求（Phase 1 — PWA）

### A1. 掃描功能

- [~] **A1.1 支援 13 種格式**：QR Code、Data Matrix、PDF417、Aztec + EAN-13、EAN-8、UPC-A、UPC-E、Code 128、Code 39、Code 93、Codabar、ITF
  - 證據（2026-12-01）：`lib/services/barcode_format_util.dart` `supportedFormats` 13 項；單元測試 7 案例（含數量／內容／顯示名稱）
- [~] **A1.2 單條碼模式**：掃到即暫停 → 全螢幕結果 Dialog（格式標籤 + 內容可選取 + 複製 + 繼續掃描 + 退出掃描）→ 關閉恢復掃描
  - 證據（2026-12-01）：`lib/screens/scan_screen.dart` `_handleResult`、`lib/widgets/result_dialog.dart`；真機回報「掃描後畫面消失」已修（改為**不停相機**：僅以偵測閘門暫停，避免 Web stop() 清空 `<video>.srcObject` 導致預覽黑屏），sw v2 已部署待複驗
- [~] **A1.3 去重視窗**：相同內容 2 秒內不重複觸發
  - 證據（2026-12-01）：`scan_screen.dart` `_dedupWindow = 2s`
- [~] **A1.4 置中取景框（視覺）**：暗色遮罩（evenOdd 鏤空）+ 圓角括號 + 掃描線 + 成功脈衝
  - 約束：遮罩使用 `PathFillType.evenOdd`，禁用 `Path.combine(difference)`（web 渲染不可靠，見 C-1）
  - 證據（2026-12-01）：`lib/widgets/scan_overlay.dart` `fillType = PathFillType.evenOdd`；待真機驗證
- [~] **A1.5 掃描成功回饋**：震動（全平台）+ WebAudio 提示音（Web）
  - 證據（2026-12-01）：`lib/services/scan_feedback_web.dart`（navigator.vibrate + WebAudio 雙音）；待真機驗證
- [~] **A1.6 拍照辨識 / 相簿解碼**：`capture="environment"` 直接開後置鏡頭、相簿選取；canvas 縮圖（最長邊 1800px）→ zxing-wasm（tryHarder/tryRotate）→ 原生 BarcodeDetector 備援；不需相機權限
  - 證據（2026-12-01）：`lib/services/image_qr_scanner_web.dart` + `lib/screens/gallery_scan_screen.dart`；待真機驗證
- [~] **A1.7 偵測範圍處置**：Web 端**不傳 `scanWindow`**（全畫面偵測）——mobile_scanner 文件明載 web 不支援該參數，且以正規化座標比較，傳像素座標會濾掉所有偵測（見 C-3）
  - 證據（2026-12-01）：`scan_screen.dart` MobileScanner widget 無 scanWindow 參數

### A2. 相機控制（iPhone + Android 相容）

- [~] **A2.1 啟動／停止**：iOS 必須由使用者手勢啟動；掃描頁可停止相機
  - 證據（2026-12-01）：`scan_screen.dart`「啟動相機」按鈕（手勢觸發）+ AppBar 啟動/停止；待真機驗證
- [~] **A2.2 前後鏡頭切換**：`controller.switchCamera()`（內部＝同一 controller stop → start(cameraDirection)，web 走 facingMode）；失敗退回整組重啟；**相機未啟動時按鈕停用**
  - 證據（2026-12-01）：`scan_screen.dart` `_switchCamera`（onTap: `_isScanning ? _switchCamera : null`）；待真機驗證
- [~] **A2.3 補光燈**：`track.applyConstraints({advanced:[{torch}]})`；能力偵測，支援才顯示（Android Chrome ✅；iOS 網頁平台不支援 → 自動隱藏）
  - 證據（2026-12-01）：`lib/services/camera_capability_web.dart` `isTorchSupported`/`setTorch`；待真機驗證
- [~] **A2.4 變焦滑桿**：`getCapabilities().zoom` 能力偵測；支援的 Android 機型顯示，追趕模式套用最新值（iOS 不支援 → 隱藏，備援：拍照辨識走系統相機變焦）
  - 證據（2026-12-01）：`camera_capability_web.dart` `zoomRange`/`setZoom`（追趕：`_pendingZoom` 只套最新值）；待真機驗證
- [~] **A2.5 錯誤分類與恢復指引**：權限被拒（含網址列相機圖示／網站設定路徑）／相機被占用（NotReadableError）／無相機（NotFoundError）／其他，皆附「重新啟動相機」
  - 證據（2026-12-01）：`scan_screen.dart` `_errorMessage` + `errorBuilder`；待真機驗證
- [~] **A2.6 背景前景生命週期**：進背景（inactive/hidden/paused/detached）釋放串流、回前景（resumed）自動重啟並重新綁定預覽（`_needsRestartOnResume` 旗標，確保任何狀態序列都會重啟）
  - 證據（2026-12-01）：`scan_screen.dart` `AppLifecycleListener` `_onLifecycleStateChanged`；待真機驗證
- [~] **A2.7 iOS Safari 預覽尺寸穩定**：`preview_stabilizer`（找帶有效串流的 video → 等尺寸 → 恢復播放 → 寬度微調強制重算版面）；結果以 Dialog 呈現避免 platform view 轉場
  - 證據（2026-12-01）：`lib/services/preview_stabilizer_web.dart` `stabilizePreview`（啟動/切鏡頭/回前景後呼叫）；待真機驗證
- [~] **A2.8 controller 生命週期正確性**：**controller 只建立一次**；重啟＝同一 controller `stop()` + `start()`；切鏡頭＝`switchCamera()`；`dispose()` 僅在啟動失敗與畫面卸載時呼叫 → 見 C-2
  - 證據（2026-12-01）：`scan_screen.dart` `_controller ??= ...`（唯一建立點）、`_startCamera`/`_stopCamera`、dispose 僅兩處

### A3. 掃描紀錄

- [~] **A3.1 本機保存**：localStorage（shared_preferences），上限 500 筆，新→舊排序
  - 證據（2026-12-01）：`lib/services/history_store.dart` + 單元測試（上限淘汰／排序／去重）
- [~] **A3.2 搜尋**：依內容或格式過濾
  - 證據（2026-12-01）：`HistoryStore.search` + `history_screen.dart` 搜尋框；單元測試 5 案例
- [~] **A3.3 複製**：單筆複製（含成功回饋）
  - 證據（2026-12-01）：`history_screen.dart` `_copy`（Clipboard + SnackBar）；待真機驗證
- [~] **A3.4 刪除／清空**：滑動刪除；清空需確認對話框
  - 證據（2026-12-01）：`history_screen.dart` Dismissible + `_clearAll` 確認對話框

### A4. PWA 與部署

- [x] **A4.1 manifest**：zh-Hant、standalone、全套圖示（192/512/maskable/apple-touch）
  - 證據（2026-12-01）：`flutter build web` 產物含 `manifest.json`（lang=zh-Hant、display=standalone、icons 4 件）、`icons/`（Icon-192/512、maskable-192/512）、`favicon.png`、apple-touch-icon 於 index.html
- [~] **A4.2 離線可用**：自訂 `web/sw.js`（導航與同源資源 network-first、vendor/圖示 cache-first、跨網域 runtime cache-first）；版本遞增 `VERSION` 清舊快取
  - 證據（2026-12-01）：`web/sw.js`（VERSION v1）+ build 產物含 sw.js + index.html 註冊；線上 sw.js HTTP 200；**離線行為待 A5.3 飛航模式驗證**
- [~] **A4.3 zxing-wasm 本地打包**：`web/assets/vendor/zxing-wasm/`（index.js + zxing_reader.wasm，v3.1.6）；index.html 以同 id script 阻斷 CDN 載入 + `setZXingModuleOverrides` 覆寫 wasm 路徑
  - 證據（2026-12-01）：mobile_scanner 7.5.0 源碼確認 scriptId=`mobile-scanner-zxing-wasm`、版本 3.1.6；build 產物含兩檔（37,951 / 946,860 bytes）且線上 HTTP 200；**實際 wasm 載入待 A5.3 驗證**
- [x] **A4.4 部署**：`./scripts/deploy_web.sh`（base-href `/QR_scanner/`，`--pwa-strategy=none`，gh-pages 分支）
  - 證據（2026-12-01）：`./scripts/deploy_web.sh` 一次成功；線上 title「通用條碼掃描器」；`main.dart.js`／`manifest.json`／`sw.js`／`assets/vendor/zxing-wasm/*`／`icons/*`／`favicon.png` 全部 HTTP 200（https://hung214.github.io/QR_scanner/）

### A5. 品質驗證

- [x] **A5.1** `flutter analyze` 0 錯誤
  - 證據（2026-12-02）：`No issues found!`（根專案 / packages/protocol / apps/desktop_agent 三處皆 0）
- [x] **A5.2** `flutter test` 全綠
  - 證據（2026-12-02）：根專案 VM 19（資料層）+ **真實 Chrome 10（頁面層，`--platform chrome`，含 zh-Hant 迴歸測試）**；protocol 14；desktop_agent 24（含 7 個真實 socket 整合測試）
  - **真機根因修復紀錄（2026-12-02）**：zh-Hant 裝置全頁面灰屏 →
    `DefaultMaterialLocalizations` 僅支援 en，改用 `flutter_localizations`
    （GlobalMaterialLocalizations）；新增 zh-Hant 迴歸測試防再犯
- [ ] **A5.3 真機驗證清單**（每次部署後執行並記錄結果）：
  - [ ] iPhone Safari：掃描 QR／一維、結果 Dialog、複製（測試日期／裝置：____）
  - [ ] iPhone PWA（加入主畫面）：相機權限、背景前景恢復、預覽尺寸正常（____）
  - [ ] iPhone：切換鏡頭正常（____）
  - [ ] Android Chrome：掃描、補光燈、變焦滑桿、切換鏡頭（____）
  - [ ] 兩平台：權限被拒 → 依指引恢復（____）
  - [ ] 飛航模式：離線開啟 App → 介面可用、zxing-wasm 可載入（____）

---

## B. 桌機端需求（Phase 2 — Flutter Desktop 代理程式）

### B1. 專案基礎

- [~] **B1.1** `apps/desktop_agent`：Flutter Desktop，目標 Windows + macOS（tray 常駐）
  - 證據（2026-12-01）：macos/ + windows/ 平台目錄；tray（tray_manager）+ 關窗隱藏常駐（`lib/main.dart` TrayShell）
- [x] **B1.2** `packages/protocol`：手機／桌機共用的訊息模型與 JSON codec（`ScanEvent`、`PairRequest`、`PairAck`、`Ping/Pong`、錯誤幀）
  - 證據（2026-12-01）：`packages/protocol`（sealed AgentMessage + AgentCodec），14 個單元測試全綠（roundtrip + 容錯）

### B2. 連線與配對

- [~] **B2.1 WebSocket 伺服器**：桌機代理監聽（區網 + Tunnel），連線管理
  - 證據（2026-12-01）：`apps/desktop_agent/lib/src/agent_server.dart`（shelf + shelf_web_socket，隨機埠/固定埠、區網/僅本機切換）；7 個真實 socket 整合測試全綠
- [~] **B2.2 配對流程**：代理顯示 QR Code（含 `wss://…?token=…`）+ 6 位配對碼；token 驗證，拒絕未配對連線
  - 證據（2026-12-01）：`ui/pairing_dialog.dart`（qr_flutter）+ `pairing_service.dart`（6 位碼、失敗限速）+ 整合測試（錯 token→unauthorized、未配對先送訊息→拒絕）
- [~] **B2.3 手機端配對模式**：掃代理 QR／手動輸入位址；token 存本機；**開啟 App 自動重連上次設備**；連線狀態顯示
  - 證據（2026-12-01）：`lib/screens/pair_screen.dart` + `lib/services/device_link.dart`（localStorage 持久化、指數退避重連、心跳）；待真機驗證
- [~] **B2.4 Cloudflare Tunnel**：整合文件（quick tunnel：網址會變需重掃；named tunnel：固定網址完全自動），wss 加密
  - 證據（2026-12-02）：**自動化** — `tunnel_manager.dart` 隨 App 啟動自動建立 quick tunnel
    （cloudflared 未安裝時自動從 GitHub 下載）、QR 自動轉 wss://、429 限流顯示友善訊息；
    `docs/DESKTOP.md` 含 quick/named tunnel 完整說明。
    實測：TunnelManager 成功取得 trycloudflare URL 並解析 DNS（注意事項：
    URL 傳播可長達 1–2 分鐘，手機端自動重連吸收；quick tunnel 建立有頻率限流）。
    完整 wss 配對 E2E 測試已寫妥（`test/tunnel_e2e_test.dart`），限流冷卻後驗證全流程。

### B3. 核心功能

- [~] **B3.1 鍵盤模擬 FFI**：Windows `SendInput`（user32.dll）；macOS `CGEventPost`（需「輔助使用」授權，附教學）
  - 證據（2026-12-01）：`keyboard_macos.dart`（CGEventPost + AXIsProcessTrusted）、`keyboard_windows.dart`（SendInput + KEYEVENTF_UNICODE，INPUT 40 bytes 對齊）；**實機輸入待真機驗證**
- [~] **B3.2 自動輸入行為**：收到掃描結果 → 逐字輸入到當前焦點欄位 → 送出後綴鍵（Enter／Tab／無，可設定）；逐字延遲可設定（預設 10ms）
  - 證據（2026-12-01）：`input_scheduler.dart`（9 個單元測試：逐碼點/Unicode/夾限）+ `home_page.dart` `_simulateTyping`
- [~] **B3.3 代理主 UI**：連線狀態、即時掃描紀錄（時間/內容/格式）、設定（後綴鍵、延遲、自動啟動）
  - 證據（2026-12-01）：`ui/home_page.dart`（狀態卡/紀錄列表/設定區塊）+ `settings_store.dart`；待實機驗證
- [~] **B3.4 手機端掃描推送**：配對後掃描結果即時推送至代理（協定見 B1.2）
  - 證據（2026-12-01）：`device_link.dart` `sendScan`（掃描後自動推送）+ 整合測試「配對後 ScanEvent 觸發 onScan」；待真機驗證

### B4. 打包、安全與文件

- [x] **B4.1 打包**：macOS `.app`（本機建置驗證）；Windows `.exe`（GitHub Actions windows runner 驗證）
  - 證據（2026-12-02）：CI `.github/workflows/desktop.yml` 於 `desktop-v0.1.0` tag 全綠（build-windows ✓、build-macos ✓、release ✓），GitHub Release <https://github.com/hung214/QR_scanner/releases/tag/desktop-v0.1.0> 附 `desktop_agent-macos.zip`（17MB）與 `desktop_agent-windows.zip`（11MB）；本機 macOS Release build 亦驗證通過（43MB .app）
- [~] **B4.2 安全**：配對 token 必填、未驗證連線不推送、僅監聽必要介面
  - 證據（2026-12-01）：整合測試（錯 token 拒絕、未配對訊息拒絕、單設備限制、5 次鎖定）+ 監聽位址可設 127.0.0.1
- [~] **B4.3 文件**：安裝步驟、macOS 輔助使用授權教學、Cloudflare Tunnel 設定、疑難排解
  - 證據（2026-12-01）：`docs/DESKTOP.md`（六節：安裝/輔助使用/流程/Tunnel/安全/疑難排解）

---

## C. 設計約束（來自實測問題的教訓，重建時必須內建）

> 前一版在 iOS 真機發現「取景框版面錯亂」「切換鏡頭錯誤」，根因調查如下。
> 這些是**寫進程式碼的硬約束**，任何修改都不得違反。
> 重建後以下「狀態」需重新驗證才能標 ✅。

### C-1. 遮罩繪製禁用 `Path.combine(difference)`

- 部分 web 渲染路徑上結果不可靠。
- **約束**：遮罩一律用 `Path()..fillType = PathFillType.evenOdd`（addRect + addRRect），原發票掃描器實機驗證正常。
- **狀態**：✅ 已內建（`lib/widgets/scan_overlay.dart` 遮罩使用 evenOdd；待 A5.3 真機複驗）

### C-2. controller 生命週期：只建立一次，不任意重建

- 根因：web 端每次 `controller.start()` 都會建立新的 `<video>` 元素（textureId 遞增）；重建 controller 而未 dispose → 舊影片層殘留 DOM → **版面錯亂**，且 `querySelector('video')` 抓到死軌跡 → torch/zoom/穩定器全部失效。
- **約束**：controller 在首次啟動時建立一次；重啟＝同一 controller `stop()`+`start()`；切鏡頭＝`switchCamera()`；`dispose()` 只在啟動失敗與畫面卸載。
- **輔助**：video 查找一律遍歷所有 `<video>`、優先選帶有效串流者（`camera_capability_web` / `preview_stabilizer_web`）。
- **狀態**：✅ 已內建（`lib/screens/scan_screen.dart` 唯一建立點 `_controller ??=`；`findActiveVideo()` 遍歷選擇；待 A5.3 真機複驗）

### C-3. Web 端禁用 `scanWindow`

- 根因：mobile_scanner 文件明載 **scanWindow 在 Web 不支援**；web 端 `updateScanWindow` 不做座標轉換，`isInsideScanWindow` 以正規化座標（0~1）比較——傳入像素座標會**濾掉所有偵測**（完全掃不到）。
- **約束**：MobileScanner widget 不傳 `scanWindow`，全畫面偵測；取景框僅為視覺引導。
- **狀態**：✅ 已內建（`lib/screens/scan_screen.dart` MobileScanner 無 scanWindow 參數；待 A5.3 真機複驗）

---

## D. 驗收標準（Definition of Done）

1. 本檔 A 區全部 `[x]`（即 A5.3 真機清單全數勾選並註明測試日期與裝置）。
2. B 區（桌機端）全部 `[x]`，Windows/macOS 實機各完成一次「掃描 → 自動輸入 + Enter」端到端演示。
3. `flutter analyze`（手機端與桌機端）皆 0 錯誤；單元測試全綠。
4. 部署流程一次成功（`deploy_web.sh`），線上版本與 main 一致。
