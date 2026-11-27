'use strict';

const scope = self.registration.scope;
const cachePrefix = `remember-you-preview:${scope}:`;
const cacheName = cachePrefix + buildVersion;
const indexUrl = new URL('index.html', scope).href;
const buildUrls = new Set(buildFiles.map((path) => new URL(path, scope).href));

self.addEventListener('install', (event) => {
  event.waitUntil((async () => {
    const cache = await caches.open(cacheName);
    try {
      await cache.addAll([...buildUrls].map((url) => new Request(url, {cache: 'reload'})));
    } catch (error) {
      await caches.delete(cacheName);
      throw error;
    }
    await self.skipWaiting();
  })());
});

self.addEventListener('activate', (event) => {
  event.waitUntil((async () => {
    for (const name of await caches.keys()) {
      if (name.startsWith(cachePrefix) && name !== cacheName) await caches.delete(name);
    }
    await self.clients.claim();
  })());
});

self.addEventListener('fetch', (event) => {
  if (event.request.method !== 'GET') return;
  const url = new URL(event.request.url);
  url.search = '';
  const appUrl = url.href === scope ? indexUrl : url.href;
  if (!buildUrls.has(appUrl)) return;

  event.respondWith((async () => {
    let response;
    try {
      response = await fetch(event.request);
      if (response.ok) return response;
    } catch {
      // Use the last fully cached preview when the server is offline.
    }
    return (await (await caches.open(cacheName)).match(appUrl)) ?? response ?? Response.error();
  })());
});
