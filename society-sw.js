// Cache only public branding, never member documents, credentials, or API responses.
const CACHE='bb-society-brand-v2';
const base=new URL(self.registration.scope);
const STATIC=['assets/society-crest.webp','assets/society-banner.webp','assets/society-icon-192.png','assets/society-icon-512.png'].map(p=>new URL(p,base).href);
const PAGE_PATHS=new Set(['','index.html','activities.html','activity-bingo.html','activity-alphabet.html','activity-side-quest.html','monthly-crown.html','crown-society.html','team-chambers.html','society-bookshelf.html','shelves.html','library.html','journal.html','society-dossier.html','bestie-registry.html','hall-of-distinction.html','gilded-vault.html','high-council.html','profile.html','library-card.html'].map(p=>new URL(p,base).pathname));
const offline=()=>new Response('<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta name="theme-color" content="#391329"><title>The Bestie Society — Offline</title><body style="margin:0;background:#fff9ef;color:#391329;font:16px system-ui;display:grid;place-items:center;min-height:100vh"><main style="max-width:360px;padding:24px;text-align:center"><img width="108" height="108" src="assets/society-icon-192.png" alt="Books and Besties"><h1 style="font-family:Georgia">The gates are temporarily closed</h1><p>You’re offline, Bestie. Reconnect to open your Society. No reading logs, purchases, or other changes have been saved offline.</p><a style="display:inline-block;background:#7f174c;color:white;padding:12px 22px;border-radius:99px;font-weight:bold;text-decoration:none" href="index.html">Return to Society Hall</a></main></body></html>',{status:503,headers:{'Content-Type':'text/html; charset=utf-8','Cache-Control':'no-store'}});
self.addEventListener('install',event=>event.waitUntil(caches.open(CACHE).then(c=>c.addAll(STATIC))));
self.addEventListener('activate',event=>event.waitUntil(caches.keys().then(keys=>Promise.all(keys.filter(k=>k.startsWith('bb-society-brand-')&&k!==CACHE).map(k=>caches.delete(k))))));
self.addEventListener('fetch',event=>{
  const request=event.request,url=new URL(request.url);
  if(request.method!=='GET'||url.origin!==self.location.origin)return;
  if(STATIC.includes(url.href)){
    event.respondWith(caches.open(CACHE).then(c=>c.match(request)).then(hit=>hit||fetch(request)));
    return;
  }
  // Network-first navigation only; auth callbacks, query URLs, APIs and form posts are untouched.
  if(request.mode==='navigate'&&!url.search&&PAGE_PATHS.has(url.pathname)){
    event.respondWith(fetch(request).catch(offline));
  }
});
