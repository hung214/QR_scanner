# 條碼代理程式（桌機端）安裝與使用說明

> 對應 SPEC B 區需求。手機端 App 掃描後，本程式會把結果**逐字輸入**到電腦目前聚焦的欄位，並自動送出後綴鍵（預設 Enter）。

---

## 1. 安裝

### 取得程式（兩種方式）

**方式 A — GitHub Releases 下載（推薦，安裝檔）**

1. 到 <https://github.com/hung214/QR_scanner/releases>，下載**含版本號**的安裝檔：
   - macOS：`BarcodeAgent-0.1.1-macos.dmg`（拖放安裝）
   - Windows：`BarcodeAgent-0.1.1-windows-setup.exe`（安裝精靈，含開始選單／桌面捷徑與解除安裝）
2. 依下方平台步驟完成安裝與授權。

> **macOS 未簽署提示**：app 未經 Apple 公證，第一次開啟若被 Gatekeeper 擋下，
> 在 app 上**按右鍵 → 打開**（不要直接雙擊），或終端機執行
> `xattr -cr /Applications/desktop_agent.app` 後再開。
>
> **Windows 未簽署提示**：SmartScreen 提示時點「更多資訊 → 仍要執行」。

**方式 B — 從原始碼建置**

```bash
git clone git@github.com:hung214/QR_scanner.git
cd QR_scanner/apps/desktop_agent
flutter pub get
flutter build macos --release    # macOS（產物：build/macos/Build/Products/Release/desktop_agent.app）
# Windows 上：flutter build windows --release
```

### macOS

1. 取得 `desktop_agent.app`（Releases 下載或本機建置）。
2. 將 `.app` 拖入「應用程式」資料夾。
3. 第一次開啟若顯示「無法驗證開發者」：系統設定 → 隱私權與安全性 → 點「仍要開啟」。

### Windows

1. 取得 `desktop_agent.exe` 安裝包／資料夾（由 GitHub Actions windows runner 建置，見 `.github/workflows/windows.yml`；本機建置需在 Windows 上執行 `flutter build windows --release`）。
2. 解壓縮後執行 `desktop_agent.exe`。
3. Windows Defender SmartScreen 提示時，點「更多資訊 → 仍要執行」。

---

## 2. macOS「輔助使用」授權（B3.1 必要步驟）

模擬鍵盤（CGEventPost）必須授權，否則代理程式**只會顯示掃描紀錄，不會輸入文字**：

1. 開啟 **系統設定 → 隱私權與安全性 → 輔助使用**。
2. 點左下角 **＋**，加入 `desktop_agent.app`。
3. 打開開關。若清單中已有舊項目（重裝後失效），先 **－** 移除再重新加入。
4. 回到代理程式，重新啟動服務即可（App 內也會顯示未授權警告）。

> 授權檢查由程式內建（`AXIsProcessTrusted`），未授權時主畫面會出現紅色提醒卡。

---

## 3. 使用流程

1. 電腦：啟動代理程式 → 按 **啟動服務**（每次啟動會重新產生配對碼）。
2. 點右上角 **QR 圖示** → 顯示配對 QR Code 與 6 位配對碼。
3. 手機：開啟 PWA → **連接電腦** → **掃描電腦上的 QR Code**（或手動輸入位址＋配對碼）。
4. 配對成功後，手機上**每次掃描的結果會自動輸入**到電腦當前焦點欄位，並送出後綴鍵。
5. 關閉視窗＝隱藏到系統匣（tray）常駐；從 tray 選單可顯示主視窗或結束程式。

### 設定說明（B3.3）

| 設定 | 說明 | 預設 |
|---|---|---|
| 送出後綴鍵 | 每筆掃描輸入完成後追加 Enter／Tab／無 | Enter |
| 逐字延遲 | 每個字元間隔 0–100ms | 10ms |
| 監聽範圍 | 區網（0.0.0.0，手機可直連）／僅本機（127.0.0.1，配 Tunnel 用） | 區網 |
| 開機自動啟動 | Windows：登錄 Run key；macOS：請手動設定（見下方） | 關 |
| Tunnel 主機 | 填入 Cloudflare Tunnel 主機名後，配對 QR 改用 `wss://` | 空 |

> **macOS 開機自動啟動（手動設定）**：系統設定 → 一般 → 登入項目與延伸功能 → 登入項目 → ＋ 加入 `desktop_agent.app`。

---

## 4. 連線方式與 Cloudflare Tunnel（B2.4）

**重要**：手機 PWA 是 HTTPS 頁面，瀏覽器禁止其開啟 `ws://` 連線（mixed content 政策），
因此配對必須走 `wss://` — 由代理程式內建的 Cloudflare Tunnel 提供。

### 預設：自動 Quick Tunnel（零設定）

- 啟動代理程式時**自動**建立 quick tunnel（App 生命週期內保持同一網址）。
- 首次使用若偵測不到 cloudflared，會**自動下載**（約 25MB，存於 App 支援目錄），不需手動安裝。
- 配對 QR 自動為 `wss://xxxx.trycloudflare.com?token=…`，手機掃碼即配對（同 WiFi 或外地皆可）。
- 設定卡的「Tunnel 狀態」顯示運行狀態，失敗時可按「重新啟動」。
- **注意**：quick tunnel 的網址每次重啟 App 會變（手機需重掃）；短時間反覆建立可能
  觸發 Cloudflare 429 限流（App 會顯示提示，等 1–2 分鐘即可）。

### 進階：具名 tunnel（固定網址、永不重掃）

需要 Cloudflare 帳號（免費）+ 一個託管於 Cloudflare 的域名：

```bash
# 1. 登入
cloudflared tunnel login

# 2. 建立固定通道
cloudflared tunnel create barcode-agent

# 3. 設定路由（example.com 需託管於 Cloudflare）
cloudflared tunnel route dns barcode-agent scan.example.com

# 4. 設定檔 ~/.cloudflared/config.yml：
# tunnel: barcode-agent
# credentials-file: /Users/<you>/.cloudflared/<tunnel-id>.json
# ingress:
#   - hostname: scan.example.com
#     service: ws://localhost:8787
#   - service: http_status:404

# 5. 啟動（可開機自啟：cloudflared service install）
cloudflared tunnel run barcode-agent
```

- 代理程式「Tunnel 主機」填 `scan.example.com` → QR 恆為 `wss://scan.example.com?token=…`，重開不必重掃。

### 為什麼不能純區網直連？

同 WiFi 時網路層是通的，但 iOS Safari / Chrome 對「HTTPS 頁面開啟 ws://」一律攔截
（mixed content 硬規則，無使用者設定可繞過）。純區網方案需在 iPhone 安裝本地 CA
描述檔（mkcert）並由代理程式提供 HTTPS，維運成本高，暫不提供。

---

## 5. 安全模型（B4.2）

- 配對碼為 **6 位數字 token**，顯示於電腦畫面（QR 內亦含此 token）。
- 所有 WebSocket 連線必須先送出正確 token，否則送 `unauthorized` 錯誤幀並斷線。
- **同一時間僅允許一隻手機配對**，第二條連線送 `alreadyPaired` 並拒絕。
- 連續輸錯 5 次鎖定 1 分鐘（防暴力嘗試）。
- 監聽範圍可設「僅本機」＋ Tunnel（公網流量經 Cloudflare wss 加密）。
- 每次重啟服務配對碼重新產生。

---

## 6. 疑難排解

| 症狀 | 原因／解法 |
|---|---|
| 手機掃了 QR 連不上 | 電腦與手機不同網段？改用 Tunnel。防火牆擋 8787？允許該埠入站。 |
| 配對碼一直錯誤 | 服務重啟會換碼；以代理程式畫面顯示的最新 6 位碼為準。 |
| macOS 有連線但不打字 | 輔助使用未授權（見第 2 節）；授權後**重啟服務**。 |
| Windows 打字有亂碼 | 一般為輸入法攔截；把系統輸入法切到英文（ABC）模式。 |
| 打字太快被吃字 | 把「逐字延遲」調高（20–50ms）。 |
| 手機端顯示「已中斷，自動重連中」 | 電腦端服務沒開或網址變了（quick tunnel 重啟會換網址）。 |
| gh-pages 手機端更新沒生效 | PWA 需殺掉 App 重開；Service Worker 版本需遞增（`web/sw.js` VERSION）。 |
| 連線逾時 | 確認手機端位址含埠號（區網）；Tunnel 主機名不要帶 `https://`。 |
