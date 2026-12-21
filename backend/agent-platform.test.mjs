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
