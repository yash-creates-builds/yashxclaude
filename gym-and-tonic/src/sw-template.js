/* Gym and Tonic service worker, filled in at build time. */
const CACHE = 'gym-and-tonic-__VERSION__';
const FILES = __PRECACHE__;

self.addEventListener('install', (e) => e.waitUntil(caches.open(CACHE).then((c) => c.addAll(FILES)).then(() => self.skipWaiting())));
self.addEventListener('activate', (e) => e.waitUntil(
  caches.keys().then((ks) => Promise.all(ks.filter((k) => k.startsWith('gym-and-tonic-') && k !== CACHE).map((k) => caches.delete(k)))).then(() => self.clients.claim()),
));
self.addEventListener('fetch', (e) => {
  const req = e.request;
  if (req.method !== 'GET' || new URL(req.url).origin !== self.location.origin) return;
  if (req.mode === 'navigate') e.respondWith(fetch(req).catch(() => caches.match('/', { ignoreVary: true })));
  else e.respondWith(caches.match(req, { ignoreVary: true }).then((hit) => hit || fetch(req)));
});
