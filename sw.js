const PREFIX='compass:'+self.registration.scope+':';
const CACHE=PREFIX+'v94';
const ASSETS=['./','./index.html','./manifest.webmanifest','./icon-192.png','./icon-512.png','./integrations.js','./connectivity.js','./cloud-sync.js','./intelligence.js','./world.js','./compact.js','./core.js','./agent.js','./independence.js','./executive.js','./brain.js','./operations-plus.js','./agent-platform.js','./command-center.js','./command-center.css','./mission-studio.js','./creative-studio.js','./studio.css','./intelligence-center.js','./next-intelligence.js','./release-readiness.js','./update-recovery.js'];
const VOICE_ASSETS=new Set(['engine.mjs','ort-wasm-simd-threaded.jsep.mjs','ort-wasm-simd-threaded.jsep.wasm','ort-wasm-simd-threaded.mjs','ort-wasm-simd-threaded.wasm'].map(file=>new URL('vendor/kokoro/'+file,self.registration.scope).href));
const URLS=new Set(ASSETS.map(x=>new URL(x,self.registration.scope).href));
self.addEventListener('install',e=>e.waitUntil(caches.open(CACHE).then(c=>c.addAll(ASSETS.map(path=>new Request(new URL(path,self.registration.scope),{cache:'reload'})))).then(()=>self.skipWaiting())));
self.addEventListener('activate',e=>e.waitUntil(caches.keys().then(keys=>Promise.all(keys.filter(k=>k.startsWith(PREFIX)&&k!==CACHE).map(k=>caches.delete(k)))).then(()=>self.clients.claim())));
self.addEventListener('fetch',e=>{
 if(e.request.method!=='GET')return;
 // Cache public runtime assets on demand. Never cache a user request or model input.
 const url=new URL(e.request.url);
 const asset=url.origin+url.pathname;
 if(VOICE_ASSETS.has(asset)&&!e.request.headers.has('Range')){
  e.respondWith((async()=>{
   const cache=await caches.open(CACHE).catch(()=>null);
   const hit=await cache?.match(asset).catch(()=>null);
   if(hit)return hit;
   const response=await fetch(e.request);
   if(cache&&response.status===200&&!response.redirected&&/javascript|wasm/i.test(response.headers.get("content-type")||"")){
    await cache.put(asset,response.clone()).catch(()=>{});
   }
   return response;
  })());
  return;
 }
 if(!URLS.has(e.request.url))return;
 // A complete versioned shell is installed as a unit; never mix per-file network refreshes.
 e.respondWith(caches.open(CACHE).then(c=>c.match(e.request)).then(r=>r||fetch(e.request,{cache:'no-cache'})).catch(()=>Response.error()));
});
self.addEventListener('push',e=>{let agent=false;try{agent=e.data?.json()?.kind==='agent'}catch{}e.waitUntil(self.registration.showNotification('Compass',{body:agent?'An agent report is ready to review.':'A scheduled Compass reminder is ready.',icon:'./icon-192.png',tag:agent?'compass-agent':'compass-background',data:{kind:agent?'agent':'reminder'}}))});
self.addEventListener('notificationclick',e=>{e.notification.close();e.waitUntil((async()=>{const scope=self.registration.scope,agent=e.notification.data?.kind==='agent';const all=await self.clients.matchAll({type:'window',includeUncontrolled:true});const existing=all.find(c=>c.url.startsWith(scope));if(existing){if(agent)existing.postMessage({type:'compass-open-agents'});return existing.focus()}return self.clients.openWindow(scope+(agent?'#cloud-agents':''))})())});
