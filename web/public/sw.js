// Bantay Pamilya service worker.
// Safety rule: medicine status, alerts and everything else under /api always come from the server.
// They are never cached, so an offline phone can't show an old "nainom na" or miss a new alert.
// Only the app shell (page, scripts, styles, icons, stickers) is cached, so the app still opens
// with bad signal and can say clearly that it is offline.

const VERSION = "bp-v2"; // change on every deploy that edits this file
const SHELL = ["/", "/offline.html", "/icons/icon-192.png", "/stickers/pahinga.png"];

/** Save the scripts and styles the page needs, so the saved page still runs offline. */
async function saveAssets(cache, html) {
  const urls = [...new Set(html.match(/\/_next\/static\/[^"'\s)]+\.(?:js|css)/g) ?? [])];
  await Promise.all(urls.map((u) => cache.match(u).then((hit) => hit || cache.add(u).catch(() => {}))));
}

self.addEventListener("install", (event) => {
  event.waitUntil((async () => {
    const cache = await caches.open(VERSION);
    await cache.addAll(SHELL);
    await saveAssets(cache, await (await cache.match("/")).text());
    await self.skipWaiting();
  })());
});

self.addEventListener("activate", (event) => {
  event.waitUntil(
    caches.keys().then((keys) => Promise.all(keys.filter((k) => k !== VERSION).map((k) => caches.delete(k)))).then(() => self.clients.claim()),
  );
});

self.addEventListener("fetch", (event) => {
  const req = event.request;
  const url = new URL(req.url);
  if (req.method !== "GET" || url.origin !== self.location.origin) return;
  if (url.pathname.startsWith("/api/")) return; // live only, never from cache

  // Pages: the network first, so a new version shows at once; the saved copy when offline.
  if (req.mode === "navigate") {
    event.respondWith(
      fetch(req)
        .then((res) => {
          if (res.ok && url.pathname === "/") {
            const copy = res.clone();
            caches.open(VERSION).then(async (c) => { await c.put("/", copy.clone()); await saveAssets(c, await copy.text()); });
          }
          return res;
        })
        .catch(async () => (await caches.match("/")) || caches.match("/offline.html")),
    );
    return;
  }

  // Built files, icons and stickers never change under the same name: cache first.
  if (/^\/(_next\/static|stickers|icons)\//.test(url.pathname) || /\.(png|svg|woff2?)$/.test(url.pathname)) {
    event.respondWith(
      caches.match(req).then(
        (hit) => hit || fetch(req).then((res) => {
          if (res.ok) caches.open(VERSION).then((c) => c.put(req, res.clone()));
          return res;
        }),
      ),
    );
  }
});
