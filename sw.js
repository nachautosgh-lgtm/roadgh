// RoadGH minimal safe service worker
// Enables Android/desktop "Install App" prompt without caching stale config.js, index.html, or Supabase data.
self.addEventListener('install', () => {
  self.skipWaiting();
});

self.addEventListener('activate', event => {
  event.waitUntil(
    caches.keys()
      .then(keys => Promise.all(keys.map(k => caches.delete(k))))
      .then(() => self.clients.claim())
  );
});

self.addEventListener('fetch', event => {
  const req = event.request;
  if (req.method !== 'GET') return;

  // Always go straight to the network for config.js, index.html, navigations, and Supabase calls
  const url = req.url || '';
  if (
    req.mode === 'navigate' ||
    url.includes('config.js') ||
    url.includes('index.html') ||
    url.includes('supabase.co')
  ) {
    event.respondWith(fetch(req));
    return;
  }

  event.respondWith(fetch(req));
});
