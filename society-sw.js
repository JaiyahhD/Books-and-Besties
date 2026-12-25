// Cache only versioned public branding. Never intercept auth, database, or member pages.
const CACHE='bb-society-brand-v1';
const STATIC=['/assets/society-crest.webp','/assets/society-banner.webp','/assets/society-icon-192.png','/assets/society-icon-512.png'];
self.addEventListener('install',event=>event.waitUntil(caches.open(CACHE).then(c=>c.addAll(STATIC))));
self.addEventListener('activate',event=>event.waitUntil(caches.keys().then(keys=>Promise.all(keys.filter(k=>k.startsWith('bb-society-brand-')&&k!==CACHE).map(k=>caches.delete(k))))));
self.addEventListener('fetch',event=>{const url=new URL(event.request.url);if(event.request.method!=='GET'||url.origin!==self.location.origin||!STATIC.includes(url.pathname))return;event.respondWith(caches.match(event.request).then(hit=>hit||fetch(event.request)));});
