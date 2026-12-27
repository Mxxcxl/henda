// Service Worker: hält die App-Dateien offline bereit. Daten liegen nicht hier,
// sondern im localStorage. Bei neuer Version VERSION erhöhen.
const VERSION = 'henda-web-1.11.1';
const FILES = [
  './',
  './index.html',
  './styles.css',
  './manifest.webmanifest',
  './js/app.js',
  './js/ui.js',
  './js/nativeui.js',
  './js/week-meals.js',
  './js/beschwerden.js',
  './js/beschwerden-daten.js',
  './js/beschwerdenview.js',
  './js/core.js',
  './js/store.js',
  './js/ble.js',
  './js/pulsoid.js',
  './js/health.js',
  './js/unzip.js',
  './js/koerper.js',
  './js/insights.js',
  './js/laufband.js',
  './js/heute.js',
  './js/google.js',
  './js/coach.js',
  './js/apple.js',
  './js/config.js',
  './js/plus.js',
  './js/plusview.js',
  './js/sync.js',
  './js/drive.js',
  './js/native-health.js',
  './js/syncui.js',
  './js/profiles.js',
  './js/profile-days.js',
  './js/profile-scope.js',
  './js/profilview.js',
  './js/labs.js',
  './js/chart.js',
  './js/hendaage.js',
  './js/sleep05.js',
  './js/meals.js',
  './js/meal-photos.js',
  './photos/catalog.json',
  './js/ki.js',
  './js/v05.js',
  './js/herkunft.js',
  './js/koerperkarte.js',
  './js/koerper3d.js',
  './js/koerper3d-daten.js',
  './js/weltkarte.js',
  './icons/icon.svg',
  './icons/icon-180.png',
  './icons/icon-192.png',
  './icons/icon-512.png',
];

self.addEventListener('install', (event) => {
  event.waitUntil((async () => {
    const response = await fetch('./photos/catalog.json');
    if (!response.ok) throw new Error('Fotokatalog nicht verfügbar');
    const photos = await response.json();
    const images = [...new Set(Object.values(photos).flat().map((photo) => `./photos/${photo.file}`))];
    const cache = await caches.open(VERSION);
    await cache.addAll([...FILES, ...images]);
    await self.skipWaiting();
  })());
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches
      .keys()
      .then((keys) => Promise.all(keys.filter((k) => k !== VERSION).map((k) => caches.delete(k))))
      .then(() => self.clients.claim()),
  );
});

// Eigene Dateien: erst Netz (damit Updates ankommen), sonst Cache.
// Fremde Adressen (Google, Anthropic) gehen ungecacht durch.
self.addEventListener('fetch', (event) => {
  const url = new URL(event.request.url);
  if (event.request.method !== 'GET' || url.origin !== self.location.origin) return;
  event.respondWith(
    fetch(event.request)
      .then((response) => {
        if (response.ok) {
          const copy = response.clone();
          caches.open(VERSION).then((cache) => cache.put(event.request, copy));
        }
        return response;
      })
      .catch(() => caches.match(event.request, { ignoreSearch: true }).then((hit) => hit || caches.match('./index.html'))),
  );
});
