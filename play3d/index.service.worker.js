"use strict";

const prefix = "jaladurga-web-";
const cacheName = prefix + "2026-12-07-v2";
const assets = [
  "index.html", "index.js", "index.wasm", "index.pck", "index.png",
  "index.audio.worklet.js", "index.audio.position.worklet.js", "index.manifest.json",
  "index.icon.png", "index.apple-touch-icon.png", "index.144x144.png",
  "index.180x180.png", "index.512x512.png",
];

self.addEventListener("install", (event) => {
  event.waitUntil(caches.open(cacheName).then((cache) => cache.addAll(assets)).then(() => self.skipWaiting()));
});

self.addEventListener("activate", (event) => {
  event.waitUntil(caches.keys().then((keys) => Promise.all(
    keys.filter((key) => key.startsWith(prefix) && key !== cacheName).map((key) => caches.delete(key))
  )).then(() => self.clients.claim()));
});

self.addEventListener("fetch", (event) => {
  const request = event.request;
  if (request.method !== "GET") return;
  const scope = self.registration.scope;
  if (!request.url.startsWith(scope)) return;
  const path = new URL(request.url).pathname.slice(new URL(scope).pathname.length);
  const local = request.mode === "navigate" && (path === "" || path === "index.html")
    ? "index.html" : path;
  if (!assets.includes(local)) return;
  event.respondWith(caches.open(cacheName).then((cache) => cache.match(local))
    .then((response) => response || fetch(request)));
});
