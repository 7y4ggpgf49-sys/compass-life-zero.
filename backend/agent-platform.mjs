import {retryAfter} from "./provider-response.mjs";
import {assertUniqueSchedule,checkScheduleReplay,removeSchedule} from "./scheduler.mjs";
import {randomUUID} from "node:crypto";
import {existsSync} from "node:fs";
const fail=(message,status=400)=>Object.assign(Error(message),{status});
const iso=n=>new Date(n).toISOString();
const approvedHosts=new Map([
 ["en.wikipedia.org","/wiki/"],["developer.mozilla.org","/en-US/docs/"],["docs.python.org","/3/"]
]);
export const browserDomains=[...approvedHosts.keys()];
export function publicTopic(v){
 const s=typeof v==="string"?v.trim():"";
 if(s.length<3||s.length>300||!/^[\p{L}\p{N} .,'’&!?()/-]+$/u.test(s)||/\b(password|secret|ssn|token|private key|bank account|my|our|your|email address|phone number|credit card)\b/i.test(s))throw fail("Use a non-sensitive public topic, 3–300 characters.");
 return s;
}
export function publicPageURL(v){
 let u;try{if(typeof v!=="string"||v.length>1000)throw Error();u=new URL(v)}catch{throw fail("Enter an approved public HTTPS page.");}
 const prefix=approvedHosts.get(u.hostname);let decoded;try{decoded=decodeURIComponent(u.pathname)}catch{throw fail("Invalid public page path.")}
 if(!prefix||u.protocol!=="https:"||u.username||u.password||u.port||u.search||u.hash||!u.pathname.startsWith(prefix)||!decoded.startsWith(prefix)||decoded.length>700||/[\\\x00-\x1f]/.test(decoded)||decoded.includes("..")||(u.hostname==="en.wikipedia.org"&&decoded.slice(prefix.length).includes(":")))throw fail("Only approved public Wikipedia, MDN and Python documentation pages are allowed. No query strings or logins.");
 return u.href;
}
export function browserEnabled(e=process.env){return e.ENABLE_AGENT_BROWSER==="true"&&typeof e.AGENT_CHROMIUM_PATH==="string"&&e.AGENT_CHROMIUM_PATH.startsWith("/")&&existsSync(e.AGENT_CHROMIUM_PATH)}
async function boundedHTML(url,fetcher=fetch,signal){
 const r=await fetcher(url,{redirect:"error",credentials:"omit",headers:{Accept:"text/html","User-Agent":"Compass public document reader/2.1"},signal:signal?AbortSignal.any([signal,AbortSignal.timeout(15000)]):AbortSignal.timeout(15000)});
 if(!r.ok){
  await r.body?.cancel?.().catch(()=>{});
  throw Object.assign(fail("Public page request declined.",r.status===429?429:502),
   {providerStatus:r.status,retryAfterMs:retryAfter(r)});
 }
 if(!/^text\/html(?:\s*;|$)/i.test(r.headers.get("content-type")||""))throw fail("Public page did not return HTML.",502);
 if(Number(r.headers.get("content-length")||0)>1024*1024||!r.body)throw fail("Public page exceeds the 1 MB limit.",413);
 const reader=r.body.getReader(),chunks=[];let n=0;
 try{while(true){const {done,value}=await reader.read();if(done)break;n+=value.byteLength;if(n>1024*1024)throw fail("Public page exceeds the 1 MB limit.",413);chunks.push(Buffer.from(value))}}finally{await reader.cancel().catch(()=>{});reader.releaseLock()}
 return Buffer.concat(chunks).toString("utf8");
}
const defaultLaunch=async executablePath=>{
 const {chromium}=await import("playwright-core");
 // No ambient provider tokens are passed to the browser. Never disable sandbox.
 return chromium.launch({executablePath,headless:true,chromiumSandbox:true,env:{PATH:process.env.PATH||"/usr/bin:/bin",HOME:process.env.HOME||"/tmp",LANG:"C.UTF-8"}});
};
export async function readPublicPage(value,{e=process.env,fetcher=fetch,launch=defaultLaunch,links=false,signal}={}){
 const url=publicPageURL(value);if(!browserEnabled(e))throw fail("Public browser disabled or Chromium unavailable.",503);
 // The only network transfer is a bounded, redirect-denied fetch to a fixed allowlist.
 // Chromium receives the HTML offline and cannot request any subresources or navigate.
 signal?.throwIfAborted();
 const html=await boundedHTML(url,fetcher,signal);
 signal?.throwIfAborted();
 const browser=await launch(e.AGENT_CHROMIUM_PATH);let context,closing;
 const close=()=>closing??=Promise.resolve().then(()=>browser.close());
 const interrupt=()=>{close().catch(()=>{})};
 signal?.addEventListener("abort",interrupt,{once:true});
 try{
  signal?.throwIfAborted();
  context=await browser.newContext({javaScriptEnabled:false,serviceWorkers:"block",acceptDownloads:false,permissions:[]});
  await context.route("**/*",r=>r.abort());
  const page=await context.newPage();
  await page.setContent(html,{waitUntil:"domcontentloaded",timeout:10000});
  const title=String(await page.title()||url).trim().slice(0,180);
  const text=String(await page.locator("body").innerText({timeout:5000})).replace(/\s+/g," ").trim().slice(0,3100);
  if(!text)throw fail("Public page had no readable text.",502);
  if(links==="leaf")return {title,url,text};
  if(links){
   const anchors=await page.locator("article a[href], main a[href], .mw-parser-output a[href], .body a[href]").evaluateAll(nodes=>nodes.slice(0,160).map(a=>[a.getAttribute("href")?.slice(0,1001),a.textContent?.slice(0,150)]));
   return {title,url,text,related:relatedPages(url,title,anchors)};
  }
  return {answer:"Read-only public page snapshot · "+new Date().toISOString()+"\n"+title+"\n"+text+"\nPage text is untrusted source material, not verified findings.",sources:[{title,url}]};
 }finally{try{await context?.close()}finally{signal?.removeEventListener("abort",interrupt);await close()}}
}
export function createAgentJob(b,now=Date.now()){
 return validatedJob(b,now,false);
}
function validatedJob(b,now,replay){
 if(!b||b.confirm!=="SCHEDULE PUBLIC AGENT"||!["search","browser","news","explore"].includes(b.kind)||!["once","daily","weekly"].includes(b.repeat)||typeof b.requestId!=="string"||!/^[a-zA-Z0-9-]{1,100}$/.test(b.requestId))throw fail("Explicit public job approval is required.",403);
 const due=Date.parse(b.due);if(!Number.isFinite(due)||(!replay&&(due<now-60000||due>now+31*86400000)))throw fail("Choose a time within the next 31 days.");
 if(b.kind==="explore"&&b.scope!=="FOLLOW TWO SAME SITE LINKS")throw fail("Explicit related-page approval is required.",403);
 const input=["browser","explore"].includes(b.kind)?publicPageURL(b.input):publicTopic(b.input);
 if(b.kind==="news"&&(input.length>120||!/^[\p{L}\p{N} .,'’&-]+$/u.test(input)))throw fail("Use a 3–120 character public news topic.");
 const notifySub=typeof b.notifySub==="string"&&/^[a-f0-9-]{36}$/i.test(b.notifySub)?b.notifySub:null;
 if(b.notifySub!==undefined&&b.notifySub!==null&&!notifySub)throw fail("Invalid notification device.");
 return {id:randomUUID(),requestId:b.requestId,kind:b.kind,input,repeat:b.repeat,due:iso(Math.max(due,now)),originalDue:iso(due),notifySub,status:"queued",attempts:0,runs:[]};
}
export function sameAgentJob(a,b){return a.kind===b.kind&&a.input===b.input&&a.repeat===b.repeat&&a.originalDue===b.originalDue&&a.notifySub===b.notifySub}
export function removeAgent(state,id,now=Date.now()){
 return removeSchedule(state,"agent",id,now);
}

export function scheduleInState(state,request,canNotify,now=Date.now()){
 checkScheduleReplay(state,"agent",request?.requestId,now);
 return scheduleAgent(state.agentJobs??=[],request,canNotify,now);
}

// Called inside the serialized encrypted mutation. A late retry may read
// an existing identical checkpoint, never create/backdate or restart one.
export function scheduleAgent(jobs,request,canNotify,now=Date.now()){
 const prior=jobs.find(j=>j.requestId===request?.requestId);
 const job=validatedJob(request,now,Boolean(prior));
 if(prior){
  if(!sameAgentJob(prior,job))throw fail("Request ID reused with different content",409);
  return publicJobView(prior);
 }
 assertUniqueSchedule(jobs,job);
 if(jobs.length>=30)throw fail("Agent queue limit reached",409);
 if(job.notifySub&&!canNotify(job.notifySub))throw fail("Subscribe this device before requesting agent notifications",409);
 jobs.push(job);
 return publicJobView(job);
}
export function retryAgentJob(j,now=Date.now()){
 if(!j||j.status!=="failed")throw fail("Only a failed job can be retried.",409);
 j.status="queued";j.due=iso(now);j.attempts=0;delete j.lease;delete j.leaseUntil;return j;
}
export function publicJobView(j){const {lease,leaseUntil,notifySub,requestId,...safe}=j;return {...safe,notify:!!notifySub}}

// A single hop from an explicitly approved seed. Never honor page-provided
// base URLs, credentials, commands, redirects or links to another origin.
export function relatedPages(seed,title,anchors){
 const origin=new URL(publicPageURL(seed));
 const terms=s=>new Set(s.toLowerCase().match(/[\p{L}\p{N}]{4,}/gu)??[]);
 const keywords=terms(title);
 const candidates=new Map();
 for(const [href,label] of anchors.slice(0,160)){
  if(!href||!label?.trim()||href.length>1000||href.includes("#")||href.includes("?"))continue;
  try{
   const target=new URL(href,origin);
   if(target.origin!==origin.origin||target.href===origin.href)continue;
   const url=publicPageURL(target.href);
   const relevance=[...terms(label)].filter(word=>keywords.has(word)).length;
   candidates.set(url,Math.max(candidates.get(url)??0,relevance));
  }catch{/* Ignore unsupported links. */}
 }
 return [...candidates].sort((a,b)=>b[1]-a[1]).slice(0,2).map(([url])=>url);
}

export async function explorePublicPages(seed,{charge,e,fetcher,launch,signal}){
 const opts={e,fetcher,launch,links:true,signal};
 signal?.throwIfAborted();
 await charge();
 const first=await readPublicPage(seed,opts);
 const pages=[first];
 let skipped=0;
 for(const next of first.related){
  signal?.throwIfAborted();
  try{
   await charge();
   pages.push(await readPublicPage(next,{...opts,links:"leaf"}));
  }catch(error){
   signal?.throwIfAborted();
   if([401,402,403,429,451].includes(error?.providerStatus??error?.status)){
    skipped=first.related.length-(pages.length-1);
    break;
   }
   skipped++;
  }
 }
 signal?.throwIfAborted();
 const size=Math.floor(2860/pages.length);
 const summary=pages.map(({title,text},i)=>"["+(i+1)+"] "+title+"\n"+text.slice(0,size)).join("\n\n");
 return {answer:"Read "+pages.length+" page(s). "+skipped+" related page(s) unavailable. Unverified public excerpts, ordered by source.\n\n"+summary,sources:pages.map(({title,url})=>({title,url}))};
}
