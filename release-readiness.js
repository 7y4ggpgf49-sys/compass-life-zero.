/* Compass release readiness: local, privacy-preserving checks across the 15 workstreams. */
(function(){
 "use strict";
 const c40Areas=[
  ["AI intelligence",e=>e.ai?"Connected model available":"Local assistant ready, provider connection pending"],
  ["Voice",e=>e.voice?"Neural voice configured":"Voice foundation present, microphone/device test pending"],
  ["Memory",e=>e.memory?"Encrypted local memory available":"Unlock the encrypted vault to verify memory"],
  ["Background automation",e=>e.background?"Browser notifications and service worker available":"Foreground scheduling available, background permission/setup pending"],
  ["Productivity",e=>e.productivity?"Tasks and planner available":"Create a task to verify the planner"],
  ["Money and finances",e=>e.finance?"Read-only bank integration configured":"Manual ledger ready, bank authorization pending"],
  ["Wellness",e=>e.wellness?"Native health bridge detected":"Local wellness logs ready, HealthKit device entitlement/test pending"],
  ["Coaching",e=>e.coaching?"Goals and progress data available":"Add a goal to activate progress review"],
  ["Communications",e=>e.communication?"Calendar provider configured":"Local calendar tools ready, OAuth/round-trip test pending"],
  ["Creative studio",e=>e.creative?"Creative workspace loaded":"Creative workspace needs initialization"],
  ["Coding intelligence",e=>e.coding?"Repository agent connection configured":"Project tools available, GitHub write approval/sandbox pending"],
  ["Cloud infrastructure",e=>e.cloud?"Private backend connected":"Encrypted local mode active, private backend setup pending"],
  ["iPhone application",e=>e.ios?"iPhone runtime detected":"Native companion build/install/device verification pending"],
  ["Visual interface",e=>e.ui?"Reduced-motion and responsive browser APIs available":"Basic responsive interface available, accessibility audit pending"],
  ["Security and reliability",e=>e.security?"Secure context and Web Crypto available":"Use HTTPS with Web Crypto; independent audit/device tests remain pending"]
 ];
 function c40Environment(){
  const ua=String(navigator.userAgent||"");
  const native=!!(window.webkit?.messageHandlers);
  const sw=!!navigator.serviceWorker;
  const cryptoReady=!!globalThis.crypto?.subtle;
  return {
   ai:!!c8Flags?.chat,
   voice:!!c8Flags?.voice&&!!navigator.mediaDevices?.getUserMedia,
   memory:!!S&&!!key&&cryptoReady,
   background:sw&&("Notification" in window),
   productivity:!!S&&Array.isArray(S.tasks)&&Array.isArray(cx().events),
   finance:!!c8Flags?.bank,
   wellness:native&&!!window.webkit?.messageHandlers?.health,
   coaching:!!S&&Array.isArray(S.goals),
   communication:!!c8Flags?.calendar,
   creative:typeof c34Panel==="function",
   coding:!!c8Flags?.github||!!c8Flags?.agentJobs,
   cloud:!!c8Conn&&!!(c8Flags?.cloud||c8Flags?.cloudVault),
   ios:/iPhone|iPad|iPod/i.test(ua)||native,
   ui:typeof matchMedia==="function",
   security:!!globalThis.isSecureContext&&cryptoReady
  };
 }
 function c40Assess(env){
  return c40Areas.map(([name,describe])=>({name,status:describe(env)}));
 }
 function c40Panel(){
  const rows=c40Assess(c40Environment());
  return '<section class="card c40-readiness" aria-labelledby="c40-title"><div class="row"><div><p class="eyebrow">DEVELOPMENT STATUS</p><h2 id="c40-title">Compass readiness, 15 workstreams</h2></div><button class="small" data-c40="refresh">Refresh</button></div><p class="muted">Local checks only. This report never sends vault contents, account tokens, transcripts, health records or financial records.</p><div class="c40-list">'+rows.map((r,i)=>'<div class="list"><div class="row"><strong>'+String(i+1).padStart(2,"0")+'. '+esc(r.name)+'</strong><span class="chip">'+(r.status.includes("pending")||r.status.includes("pending")?"Pending":"Available")+'</span></div><small>'+esc(r.status)+'</small></div>').join("")+'</div><button class="small" data-c40="export">Export technical readiness report</button><p id="c40-status" class="muted" role="status"></p></section>';
 }
 const c40BaseSettings=settings;
 settings=function(){return c40BaseSettings()+c40Panel()};
 document.addEventListener("click",e=>{
  const b=e.target.closest?.("[data-c40]");
  if(!b)return;
  const status=document.getElementById("c40-status");
  if(b.dataset.c40==="refresh"){render();return}
  if(b.dataset.c40==="export"){
   const report={generatedAt:new Date().toISOString(),scope:"local capability checks only",workstreams:c40Assess(c40Environment())};
   const blob=new Blob([JSON.stringify(report,null,2)],{type:"application/json"});
   const url=URL.createObjectURL(blob),a=document.createElement("a");
   a.href=url;a.download="compass-readiness-report.json";a.click();
   setTimeout(()=>URL.revokeObjectURL(url),1000);
   if(status)status.textContent="Technical report exported. No personal records or credentials were included.";
  }
 });
 window.c40Assess=c40Assess;
})();
