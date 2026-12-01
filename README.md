# 通用條碼掃描器（PWA + 桌機代理）

- **手機端**：Flutter Web 建置的**通用條碼掃描器 PWA**，支援 iPhone（iOS Safari / 加入主畫面）與 Android，可掃描 QR Code 與各種一維／二維條碼，結果可複製並存於本機紀錄。
- **桌機端**：**條碼代理程式**（Flutter Desktop），手機配對後，掃描結果自動逐字輸入到電腦當前焦點欄位並送出 Enter——等同「硬體掃碼槍」體驗。
- **需求與進度追蹤**：[docs/SPEC.md](docs/SPEC.md)（唯一需求來源，含逐項驗證狀態）／桌機使用與設定：[docs/DESKTOP.md](docs/DESKTOP.md)

## 支援格式（13 種）

| 類型 | 格式 |
|---|---|
| 二維 | QR Code、Data Matrix、PDF417、Aztec |
| 一維 | EAN-13、EAN-8、UPC-A、UPC-E、Code 128、Code 39、Code 93、Codabar、ITF |

## 架構

```
手機 PWA（掃描）──掃描結果──▶ 桌機代理 ──模擬鍵盤（文字+Enter）──▶ 任何軟體的焦點欄位
        ▲                           │
        └── 掃 QR 配對（token）──────┘  配對一次，之後自動重連
```

| 端 | 技術 | 部署 |
|---|---|---|
| 手機端 | Flutter 3.47 Web PWA（Material 3） | GitHub Pages（HTTPS） |
| 桌機端 | Flutter Desktop（Windows + macOS） | 安裝包（.app / .exe） |
| 兩端連線 | WebSocket（JSON）+ Cloudflare Tunnel（wss） | — |
| 共用協定 | `packages/protocol`（純 Dart 套件） | — |

### 手機端技術重點

| 項目 | 選擇 | 說明 |
|---|---|---|
| 掃描引擎 | `mobile_scanner 7.5` | Web 上 Safari 17+ 用原生 BarcodeDetector API，其餘瀏覽器自動 fallback 至 **zxing-wasm** |
| zxing-wasm | **本地打包**（`web/assets/vendor/`） | 同 id script 阻斷 CDN + `setZXingModuleOverrides` 覆寫 wasm 路徑，離線首次掃描可用 |
| 離線快取 | 自訂 `web/sw.js` | Flutter 3.4x 已棄用內建 SW；build 用 `--pwa-strategy=none` |
| 相機控制 | `camera_capability_web.dart` | 自寫 JS interop：補光燈／變焦能力偵測與控制（mobile_scanner Web 未提供） |
| 紀錄儲存 | `shared_preferences` | Web 上存於 localStorage（最新 500 筆） |
| 配對連線 | `device_link.dart` | 掃 QR／手動輸入配對、自動重連、心跳、掃描即時推送 |

### 專案結構

```
lib/                            # 手機端 PWA
├── main.dart                   # App 進入點
├── models/scan_record.dart     # 通用掃描紀錄模型
├── services/
│   ├── barcode_format_util.dart  # 13 格式清單、顯示名稱、一維/二維分類
│   ├── history_store.dart        # 掃描紀錄持久化（500 筆上限）
│   ├── camera_capability*.dart   # Web 相機能力（補光燈/變焦）
│   ├── scan_feedback*.dart       # 震動 + WebAudio 提示音
│   ├── preview_stabilizer*.dart  # 修復 iOS Safari 預覽尺寸錯亂
│   ├── image_qr_scanner*.dart    # 拍照/相簿解碼（zxing-wasm + 原生備援）
│   └── device_link.dart          # 與桌機配對（WebSocket）
├── screens/                    # home / scan / gallery / history / pair
└── widgets/                    # scan_overlay（取景框）、result_dialog
web/                            # PWA 資產（index.html、sw.js、manifest、vendor zxing-wasm）
packages/protocol/              # 兩端共用訊息協定（JSON over WS）
apps/desktop_agent/             # 桌機代理（Flutter Desktop）
├── lib/src/                    # agent_server / pairing / input_scheduler / keyboard FFI
└── lib/ui/                     # 主畫面 + 配對 QR 對話框
docs/
├── SPEC.md                     # 產品規格與需求追蹤（唯一需求來源）
└── DESKTOP.md                  # 桌機安裝、授權、Tunnel、疑難排解
```

## 相機設計約束（重要）

本專案在 iOS 真機踩過三個坑，已列為 **SPEC C 區設計約束**，修改程式碼前必讀：

1. **遮罩禁用 `Path.combine(difference)`** → 一律 `PathFillType.evenOdd`（web 渲染可靠）
2. **controller 只建立一次**：重啟＝`stop()` + `start()`、切鏡頭＝`switchCamera()`；任意重建會在 DOM 殘留多個 `<video>` → 版面錯亂、能力偵測失效
3. **Web 端禁用 `scanWindow`**：mobile_scanner 文件明載不支援，傳像素座標會濾掉所有偵測

## 相機能力矩陣

| 能力 | iOS Safari / PWA | Android Chrome | 說明 |
|---|---|---|---|
| 即時掃描（全格式） | ✅ | ✅ | Safari 17+ 原生 API；其餘 zxing-wasm |
| 前後鏡頭切換 | ✅ | ✅ | `controller.switchCamera()`，相機啟動後可用 |
| 補光燈 | ❌ 平台不支援 | ✅（支援的機型） | 能力自動偵測，不支援時按鈕不顯示 |
| 變焦 | ❌ 平台不支援 | ⭕（部分機型） | 滑桿；iPhone 可用「拍照辨識」走系統相機變焦 |
| 對焦 | ✅ 自動 | ✅ 自動 | 對焦慢的機型建議距離 10~15 公分 |
| 背景前景恢復 | ✅ | ✅ | 進背景釋放串流、回前景自動重啟 |

> 上表為設計行為；真機驗證進度見 `docs/SPEC.md` A5.3。

## 測試與部署

### 1️⃣ 部署手機端到 GitHub Pages（HTTPS，兩台手機都能開相機）

```bash
./scripts/deploy_web.sh
```

- 部署後網址：`https://hung214.github.io/QR_scanner/`
- **第一次部署**需到 GitHub 倉庫 → `Settings → Pages → Build and deployment`：
  Source 選 **Deploy from a branch**，Branch 選 **gh-pages / (root)**，儲存後等 1~2 分鐘生效。
- 部署前必驗證：`flutter analyze` 0 錯誤、`flutter test` 全綠、`flutter build web` 成功（腳本會檢查關鍵產物）。

### 2️⃣ iPhone（iOS Safari / PWA）

1. 用 Safari 開啟上面的網址（**必須 HTTPS**，相機權限要求）。
2. 點「分享 → 加入主畫面」→ 從主畫面圖示開啟即是 PWA（獨立視窗模式）。
3. 點「掃描條碼」→「啟動相機」→ 允許相機權限。
4. 把條碼對準取景框，讀到後自動跳出結果並存入紀錄。

> iOS PWA 相機黑畫面防護已內建：切到背景或鎖屏時自動釋放相機串流，回到前景自動重新啟動並重新綁定預覽。
>
> 💡 部署新版本後，已加入主畫面的 PWA 需**殺掉 App 重開**（或 Safari 先重新整理一次）才會抓到新版。

### 3️⃣ 桌機代理程式（自動輸入）

安裝、macOS 輔助使用授權、Cloudflare Tunnel 設定與疑難排解，完整說明見 **[docs/DESKTOP.md](docs/DESKTOP.md)**。快速開始：

```bash
cd apps/desktop_agent
flutter pub get
flutter run -d macos        # 或在 Windows 上 flutter run -d windows
```

1. 啟動服務 → 點 QR 圖示顯示配對碼。
2. 手機 PWA →「連接電腦」→ 掃描配對 QR。
3. 電腦開啟記事本（或任何輸入框）→ 手機掃碼 → 內容自動輸入 + Enter。

### 4️⃣ 本機開發與測試

```bash
flutter pub get
flutter run -d chrome         # 本機 Chrome（localhost 可測相機）
flutter analyze               # 靜態檢查（三處：根專案 / packages/protocol / apps/desktop_agent）
flutter test                  # 單元測試（模型 / 格式 / 紀錄儲存）
./scripts/run_dev.sh          # 區網 HTTP（僅能測 UI，相機不可用）

# 桌機端測試
cd apps/desktop_agent && flutter test   # 含真實 WebSocket 整合測試
```

> ⚠️ **任何部署前都必須通過**：`flutter analyze`（手機端與桌機端）0 錯誤 + `flutter test` 全綠 + `flutter build web` / `flutter build macos` 成功。

## 已知限制

- **iOS（Safari / PWA）網頁平台不支援補光燈與變焦**（MediaStreamTrack 不提供 torch/zoom），Android Chrome 多數支援，皆以能力偵測自動顯示。
- 部分機型對焦較慢，建議距離 10~15 公分、光線充足；光線不足時 Android 可開補光燈。
- EAN 等一維條碼建議讓條碼充滿取景框寬度的 60% 以上，掃描成功率較高。
- Service Worker 為自訂實作（Flutter 已棄用內建 SW），更新版本時需遞增 `web/sw.js` 的 `VERSION`。
- macOS 模擬鍵盤需「輔助使用」授權；Windows 自動啟動寫登錄 Run key，macOS 需手動加入登入項目（見 docs/DESKTOP.md）。
