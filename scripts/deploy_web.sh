#!/usr/bin/env bash
#
# 部署 PWA 到 GitHub Pages（A4.4）。
#
# 流程：
#   1. flutter build web（base-href=/QR_scanner/，--pwa-strategy=none 保留自訂 SW）
#   2. 驗證關鍵產物存在（index.html / main.dart.js / manifest.json / sw.js / vendor）
#   3. 以 orphan commit 強推到 gh-pages 分支（單 commit 歷史，乾淨且可重複）
#
# 用法：./scripts/deploy_web.sh [--no-build]（--no-build 跳過建置，直接部署既有產物）
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
REMOTE="${REMOTE:-origin}"
BRANCH="gh-pages"
BUILD_DIR="$REPO_ROOT/build/web"

cd "$REPO_ROOT"

if [[ "${1:-}" != "--no-build" ]]; then
  echo "==> flutter build web --release --base-href /QR_scanner/ --pwa-strategy=none"
  flutter build web --release --base-href "/QR_scanner/" --pwa-strategy=none
fi

echo "==> 驗證建置產物"
for f in index.html main.dart.js manifest.json sw.js \
         assets/vendor/zxing-wasm/index.js \
         assets/vendor/zxing-wasm/zxing_reader.wasm \
         icons/Icon-192.png icons/Icon-512.png \
         icons/Icon-maskable-192.png icons/Icon-maskable-512.png; do
  [[ -f "$BUILD_DIR/$f" ]] || { echo "缺少產物：$f"; exit 1; }
done
echo "    所有關鍵產物齊全 ✓"

echo "==> 準備 gh-pages 部署目錄"
DEPLOY_DIR="$(mktemp -d)"
trap 'rm -rf "$DEPLOY_DIR"' EXIT
git init -q -b "$BRANCH" "$DEPLOY_DIR"
cp -R "$BUILD_DIR"/. "$DEPLOY_DIR/"
# nojekyll：GitHub Pages 跳過 Jekyll 處理（保留 _ 前置目錄，如 assets/）
touch "$DEPLOY_DIR/.nojekyll"

cd "$DEPLOY_DIR"
git add -A
git commit -q -m "deploy: $(date '+%Y-%m-%d %H:%M:%S') $(git -C "$REPO_ROOT" rev-parse --short HEAD 2>/dev/null || echo '')"
echo "==> 強推到 $REMOTE/$BRANCH"
git push --force "git@github.com:hung214/QR_scanner.git" "HEAD:$BRANCH"

echo "==> 部署完成：https://hung214.github.io/QR_scanner/"
echo "    （GitHub Pages 生效需 1~2 分鐘；PWA 用戶需殺掉 App 重開才會抓到新版）"
