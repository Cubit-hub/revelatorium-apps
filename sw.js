const CACHE_NAME = 'revelatorium-suite-pwa-v36';
const CORE_ASSETS = [
  "./",
  "./index.html",
  "./manifest.json",
  "./01_The_Cubit_Theory_App/icon.svg",
  "./02_The_Revelatorium_Reader_App/icon.svg",
  "./01_The_Cubit_Theory_App/apple-touch-icon.png"
];

self.addEventListener('install', event => {
  event.waitUntil(
    caches.open(CACHE_NAME).then(async cache => {
      await cache.addAll(CORE_ASSETS);
    }).then(() => self.skipWaiting())
  );
});

self.addEventListener('activate', event => {
  event.waitUntil(
    caches.keys().then(keys =>
      Promise.all(keys.filter(k => k.startsWith('revelatorium-suite-') && k !== CACHE_NAME).map(k => caches.delete(k)))
    ).then(() => self.clients.claim())
  );
});

self.addEventListener('fetch', event => {
  if (event.request.method !== 'GET') return;
  if (!event.request.url.startsWith('http')) return;

  const url = new URL(event.request.url);
  const isNav = event.request.mode === 'navigate' || url.pathname.endsWith('.html');
  const cacheKey = isNav ? (url.origin + url.pathname) : event.request;

  event.respondWith(
    fetch(event.request)
      .then(res => {
        if (res && res.ok) {
          const copy = res.clone();
          caches.open(CACHE_NAME).then(cache => cache.put(cacheKey, copy));
        }
        return res;
      })
      .catch(() => caches.match(event.request, { ignoreSearch: true }))
  );
});
