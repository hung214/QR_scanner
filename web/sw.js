/**
 * 自訂 Service Worker（A4.2 離線可用）。
 *
 * 快取策略：
 * - 導航請求（HTML）：network-first（確保新版可達），失敗退回快取。
 * - 同源靜態資源（dart/js/css/圖示/manifest）：network-first，失敗退快取。
 *   （main.dart.js 更新頻繁，network-first 可避免更新卡住）
 * - vendor（zxing-wasm）：cache-first（大檔且極少變動，離線關鍵）。
 * - 圖示：cache-first。
 * - 跨網域資源（如 fonts.gstatic）：stale-while-revalidate。
 *
 * 版本更新：遞增 VERSION → 舊快取全數清除。
 * 注意：每次部署新版本都必須遞增此常數。
 */
const VERSION = 'v4';
const CACHE_NAME = `qr-scanner-${VERSION}`;

const PRECACHE_URLS = [
  './',
  'index.html',
  'manifest.json',
  'favicon.png',
  'icons/Icon-192.png',
  'icons/Icon-512.png',
  'icons/Icon-maskable-192.png',
  'icons/Icon-maskable-512.png',
  'assets/vendor/zxing-wasm/index.js',
  'assets/vendor/zxing-wasm/zxing_reader.wasm',
];

self.addEventListener('install', (event) => {
  event.waitUntil(
    caches
      .open(CACHE_NAME)
      .then((cache) => cache.addAll(PRECACHE_URLS))
      .then(() => self.skipWaiting()),
  );
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches
      .keys()
      .then((keys) =>
        Promise.all(
          keys
            .filter((key) => key.startsWith('qr-scanner-') && key !== CACHE_NAME)
            .map((key) => caches.delete(key)),
        ),
      )
      .then(() => self.clients.claim()),
  );
});

self.addEventListener('fetch', (event) => {
  const request = event.request;
  if (request.method !== 'GET') return;

  const url = new URL(request.url);
  const sameOrigin = url.origin === self.location.origin;

  // 1. 導航請求：network-first，離線退回 index.html 快取。
  if (request.mode === 'navigate') {
    event.respondWith(
      fetch(request)
        .then((response) => {
          const copy = response.clone();
          caches.open(CACHE_NAME).then((cache) => cache.put('./', copy));
          return response;
        })
        .catch(() =>
          caches
            .match('./')
            .then((cached) => cached || caches.match('index.html')),
        ),
    );
    return;
  }

  // 2. vendor 與圖示：cache-first（離線關鍵資源）。
  const isVendor = sameOrigin && url.pathname.includes('/assets/vendor/');
  const isIcon =
    sameOrigin &&
    (url.pathname.includes('/icons/') || url.pathname.endsWith('/favicon.png'));
  if (isVendor || isIcon) {
    event.respondWith(
      caches.match(request).then(
        (cached) =>
          cached ||
          fetch(request).then((response) => {
            if (response.ok) {
              const copy = response.clone();
              caches.open(CACHE_NAME).then((cache) => cache.put(request, copy));
            }
            return response;
          }),
      ),
    );
    return;
  }

  // 3. 其他同源資源：network-first，失敗退快取。
  if (sameOrigin) {
    event.respondWith(
      fetch(request)
        .then((response) => {
          if (response.ok) {
            const copy = response.clone();
            caches.open(CACHE_NAME).then((cache) => cache.put(request, copy));
          }
          return response;
        })
        .catch(() => caches.match(request)),
    );
    return;
  }

  // 4. 跨網域資源：stale-while-revalidate。
  event.respondWith(
    caches.match(request).then((cached) => {
      const networkFetch = fetch(request)
        .then((response) => {
          if (response.ok) {
            const copy = response.clone();
            caches.open(CACHE_NAME).then((cache) => cache.put(request, copy));
          }
          return response;
        })
        .catch(() => cached);
      return cached || networkFetch;
    }),
  );
});
