import test from "node:test";
import assert from "node:assert/strict";
import {publicTopic,publicPageURL,createAgentJob,sameAgentJob,retryAgentJob,publicJobView,readPublicPage} from "./agent-platform.mjs";
import {claimJob,finishJob} from "./scheduler.mjs";
const now=Date.now(),base={confirm:"SCHEDULE PUBLIC AGENT",kind:"search",input:"Solar eclipses",repeat:"daily",due:new Date(now+1000).toISOString(),requestId:"request-1"};
test("rejects private topics, internal addresses, credentials, query strings, disallowed paths and redirect-like targets",()=>{
 for(const v of ["https://127.0.0.1/wiki/Test","https://en.wikipedia.org.evil.test/wiki/Test","http://en.wikipedia.org/wiki/Test","https://en.wikipedia.org/wiki/Test?token=x","https://user:pass@en.wikipedia.org/wiki/Test","https://en.wikipedia.org/wiki/Special:Export","https://en.wikipedia.org/wiki/%53pecial%3AExport","https://en.wikipedia.org/wiki/%5Csecret","https://developer.mozilla.org/other"])assert.throws(()=>publicPageURL(v),/approved|Only/);
 assert.equal(publicPageURL("https://en.wikipedia.org/wiki/Solar_eclipse"),"https://en.wikipedia.org/wiki/Solar_eclipse");
 for(const x of ["my email address","private key","bank account details"])assert.throws(()=>publicTopic(x));
 assert.throws(()=>createAgentJob({...base,confirm:"yes"},now));
});
test("persistent queue idempotence, lease, recurring completion and failed retry",()=>{
 const j=createAgentJob(base,now),same=createAgentJob(base,now),different=createAgentJob({...base,input:"Moon phases"},now);
 assert.equal(sameAgentJob(j,same),true);assert.equal(sameAgentJob(j,different),false);
 assert.equal(claimJob([j],now),null);
 const claim=claimJob([j],now+1000);assert.ok(claim.lease);assert.equal(publicJobView(j).lease,undefined);
 assert.equal(finishJob([j],{...claim,lease:"wrong"},{ok:true},now+2000),false);
 assert.equal(finishJob([j],claim,{ok:true,answer:"Report",sources:[{title:"Source",url:"https://en.wikipedia.org/wiki/Solar_eclipse"}]},now+2000),true);
 assert.equal(j.status,"queued");assert.equal(j.runs[0].answer,"Report");assert.ok(Date.parse(j.due)>now+2000);
 j.status="failed";j.attempts=3;retryAgentJob(j,now+3000);assert.equal(j.attempts,0);assert.equal(j.status,"queued");
});
test("offline browser receives only bounded public HTML; no subresource network or ambient permissions",async()=>{
 const flags={ENABLE_AGENT_BROWSER:"true",AGENT_CHROMIUM_PATH:process.execPath},url="https://en.wikipedia.org/wiki/Solar_eclipse";
 let routed=false,closed=false,options,received="",requests=0;
 const browser={async newContext(o){options=o;return {async route(glob,handler){assert.equal(glob,"**/*");await handler({abort(){routed=true}})},async newPage(){return {async setContent(html){received=html},async title(){return "Solar eclipse"},locator(){return {async innerText(){return "Public article text"}}}}},async close(){}}},async close(){closed=true}};
 const result=await readPublicPage(url,{e:flags,fetcher:async(u,o)=>{requests++;assert.equal(u,url);assert.equal(o.redirect,"error");assert.equal(o.credentials,"omit");return new Response("<html><body>Public article text</body></html>",{headers:{"Content-Type":"text/html"}})},launch:async()=>browser});
 assert.equal(requests,1);assert.ok(routed&&closed);assert.equal(options.javaScriptEnabled,false);assert.equal(options.serviceWorkers,"block");assert.match(received,/Public article/);assert.match(result.answer,/Public article text/);assert.equal(result.sources[0].url,url);
 await assert.rejects(()=>readPublicPage(url,{e:flags,fetcher:async()=>new Response("x".repeat(1048577),{headers:{"Content-Type":"text/html"}}),launch:async()=>{throw Error("must not launch")}}),/limit/);
});
test("public news schedules validate and reject private topics",()=>{
 const j=createAgentJob({...base,kind:"news",input:"Renewable energy"},now);
 assert.equal(j.kind,"news");assert.equal(j.input,"Renewable energy");
 assert.throws(()=>createAgentJob({...base,kind:"news",input:"my bank account"},now));
 assert.throws(()=>createAgentJob({...base,kind:"news",input:"a".repeat(121)},now));
});

import {explorePublicPages,relatedPages} from "./agent-platform.mjs";
test("related-page research requires separate approval and limits scope to two same-origin links",async()=>{
 const input="https://en.wikipedia.org/wiki/Eclipse",job={...base,input,kind:"explore"};
 assert.throws(()=>createAgentJob(job,now),/approval/);
 const approved=createAgentJob({...job,scope:"FOLLOW TWO SAME SITE LINKS"},now);
 assert.equal(claimJob([approved],now+1000).kind,"explore");
 const anchors=[["#home","Home"],["https://docs.python.org/3/page","Eclipse"],["/wiki/Foo?state=abc","Eclipse"],["/wiki/Special:Export","Export"],["http://127.0.0.1/wiki/Secret","Eclipse"],["/wiki/Shadow","Shadow"],["/wiki/Moon","Moon"],["./Lunar_eclipse","Lunar eclipse"],["./Lunar_eclipse","Lunar eclipse"]];
 const urls=["https://en.wikipedia.org/wiki/Lunar_eclipse","https://en.wikipedia.org/wiki/Shadow"];
 assert.deepEqual(relatedPages(input,"Eclipse",anchors),urls);
 const seen=[];
 let charged=0,scans=0;
 const result=await explorePublicPages(input,{
  e:{ENABLE_AGENT_BROWSER:"true",AGENT_CHROMIUM_PATH:process.execPath},
  charge:async()=>{charged++},
  fetcher:async(url,opts)=>{
   seen.push(url);assert.equal(opts.redirect,"error");
   return new Response("<p>article</p>",{status:url===urls[1]?404:200,headers:{"Content-Type":"text/html"}});
  },
  launch:async()=>({async newContext(){
   return {async route(){},async newPage(){return {
    async setContent(){},async title(){return "Eclipse"},
    locator(){return {async innerText(){return "Article body"},async evaluateAll(){scans++;return anchors}}}
   }},async close(){}}
  },async close(){}})
 });
 assert.deepEqual(seen,[input,...urls]);
 assert.equal(scans,1);assert.equal(charged,3);
 assert.deepEqual(result.sources.map(s=>s.url),[input,urls[0]]);
 assert.match(result.answer,/1 related page\(s\) unavailable/);
});

test("interrupted browser exploration cannot follow links or consume more quota",async()=>{
 const c=new AbortController(),input="https://en.wikipedia.org/wiki/Eclipse";
 let charged=0,closed=0;
 const opts={
  signal:c.signal,
  e:{ENABLE_AGENT_BROWSER:"true",AGENT_CHROMIUM_PATH:process.execPath},
  charge:async()=>{charged++},
  fetcher:async()=>new Response("<p>article</p>",{headers:{"Content-Type":"text/html"}}),
  launch:async()=>({async newContext(){
   return {async route(){},async newPage(){return {
    async setContent(){},async title(){return "Eclipse"},
    locator(){return {async innerText(){return "Article body"},async evaluateAll(){c.abort();return [["/wiki/Moon","Moon"]]}}}
   }},async close(){}}
  },async close(){closed++}})
 };
 await assert.rejects(explorePublicPages(input,opts),{name:"AbortError"});
 await assert.rejects(explorePublicPages(input,opts),{name:"AbortError"});
 assert.equal(closed,1);
 assert.equal(charged,1);
});

import {scheduleAgent} from "./agent-platform.mjs";
test("offline retry after original due returns exactly the same checkpoint and never revives cancelled jobs",()=>{
 const queue=[];
 const first=scheduleAgent(queue,base,()=>false,now);
 const later=now+10*86400000;
 const recovered=JSON.parse(JSON.stringify(queue));
 recovered[0].status="cancelled";
 const replay=scheduleAgent(recovered,base,()=>false,later);
 assert.equal(replay.id,first.id);
 assert.equal(replay.status,"cancelled");
 for(const change of [{input:"Changed objective"},{confirm:""},{requestId:"different-id"},{due:new Date(later).toISOString()}]){
  assert.throws(()=>scheduleAgent(recovered,{...base,...change},()=>false,later));
 }
 assert.equal(recovered.length,1);
 assert.equal(recovered[0].status,"cancelled");
});
test("independent submissions within clock skew cannot double-schedule, subscribe without permission or leak subscription",()=>{
 const queue=[],request={...base,notifySub:"a".repeat(36)};
 assert.throws(()=>scheduleAgent(queue,request,()=>false,now));
 assert.equal(queue.length,0);
 const result=scheduleAgent(queue,request,id=>id===request.notifySub,now+3000);
 assert.equal(result.notifySub,undefined);
 assert.equal(result.requestId,undefined);
 assert.throws(()=>scheduleAgent(queue,{...request,requestId:"another-id"},()=>true,now+5000),/already scheduled/);
 assert.equal(queue.length,1);
});

import {scheduleInState,removeAgent} from "./agent-platform.mjs";
test("deleted schedules reject offline replay across restart without retaining their contents",()=>{
 const state={};
 const job=scheduleInState(state,base,()=>false,now);
 assert.throws(()=>removeAgent(state,job.id,now),{status:409});
 assert.equal(state.agentJobs.length,1);
 state.agentJobs[0].status="cancelled";
 removeAgent(state,job.id,now);
 const stored=JSON.stringify(state);
 assert.ok(!stored.includes(base.requestId)&&!stored.includes(base.input));
 const restored=JSON.parse(stored);
 for(const input of [base.input,"Another topic"]){
  assert.throws(()=>scheduleInState(restored,{...base,input},()=>false,now+1),{status:409});
 }
 assert.equal(restored.agentJobs.length,0);
 const fresh=scheduleInState(restored,{...base,requestId:"fresh"},()=>false,now+2);
 assert.notEqual(fresh.id,job.id);
 const later=now+33*86400000;
 assert.throws(()=>scheduleInState(restored,base,()=>false,later));
 assert.equal(restored.removedScheduleRequests.length,0);
});
