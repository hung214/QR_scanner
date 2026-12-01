#!/usr/bin/env bash
#
# 本機區網開發伺服器（HTTP）。
#
# 注意：相機 API 需要 HTTPS（localhost 除外），
# 區網 HTTP 僅能測試 UI 與非相機功能。
# 要測相機請用 `flutter run -d chrome`（localhost 視為安全環境）。
set -euo pipefail

cd "$(dirname "$0")/.."

HOST="${1:-0.0.0.0}"
PORT="${2:-8080}"

echo "==> flutter run -d web-server --web-hostname $HOST --web-port $PORT"
echo "    區網內其他裝置可用 http://$(ipconfig getifaddr en0 2>/dev/null || echo '<本機IP>'):$PORT 連線"
echo "    （HTTP 環境相機不可用，僅供 UI 測試）"
flutter run -d web-server --web-hostname "$HOST" --web-port "$PORT"
