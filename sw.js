const PREFIX='compass:'+self.registration.scope+':';
const CACHE=PREFIX+'v64';
const ASSETS=['./','./index.html','./manifest.webmanifest','./icon-192.png','./icon-512.png','./integrations.js','./connectivity.js','./cloud-sync.js','./intelligence.js','./world.js','./compact.js','./core.js','./agent.js','./independence.js','./executive.js','./brain.js','./operations-plus.js','./agent-platform.js','./command-center.js','./command-center.css','./mission-studio.js','./creative-studio.js','./studio.css','./intelligence-center.js','./next-intelligence.js','./update-recovery.js'];
const URLS=new Set(ASSETS.map(x=>new URL(x,self.registration.scope).href));
self.addEventListener('install',e=>e.waitUntil(caches.open(CACHE).then(c=>c.addAll(ASSETS.map(path=>new Request(new URL(path,self.registration.scope),{cache:'reload'})))).then(()=>self.skipWaiting())));
self.addEventListener('activate',e=>e.waitUntil(caches.keys().then(keys=>Promise.all(keys.filter(k=>k.startsWith(PREFIX)&&k!==CACHE).map(k=>caches.delete(k)))).then(()=>self.clients.claim())));
self.addEventListener('fetch',e=>{
 if(e.request.method!=='GET'||!URLS.has(e.request.url))return;
 // A complete versioned shell is installed as a unit; never mix per-file network refreshes.
 e.respondWith(caches.open(CACHE).then(c=>c.match(e.request)).then(r=>r||fetch(e.request,{cache:'no-cache'})).catch(()=>Response.error()));
});
self.addEventListener('push',e=>{let agent=false;try{agent=e.data?.json()?.kind==='agent'}catch{}e.waitUntil(self.registration.showNotification('Compass',{body:agent?'An agent report is ready to review.':'A scheduled Compass reminder is ready.',icon:'./icon-192.png',tag:agent?'compass-agent':'compass-background',data:{kind:agent?'agent':'reminder'}}))});
self.addEventListener('notificationclick',e=>{e.notification.close();e.waitUntil((async()=>{const scope=self.registration.scope,agent=e.notification.data?.kind==='agent';const all=await self.clients.matchAll({type:'window',includeUncontrolled:true});const existing=all.find(c=>c.url.startsWith(scope));if(existing){if(agent)existing.postMessage({type:'compass-open-agents'});return existing.focus()}return self.clients.openWindow(scope+(agent?'#cloud-agents':''))})())});
