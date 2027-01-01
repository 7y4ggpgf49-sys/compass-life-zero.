import test from "node:test";
import assert from "node:assert/strict";
import {createResearchJob,claimJob,finishJob,createMetrics} from "./scheduler.mjs";
const now=Date.parse("2027-01-01T00:00:00Z"),b={question:"solar eclipses",due:new Date(now).toISOString(),repeat:"daily",confirm:"SCHEDULE PUBLIC TOPIC"};
test("explicit public schedule, lease, duplicate and stale completion protection",()=>{
 assert.throws(()=>createResearchJob({...b,confirm:"no"},now));assert.throws(()=>createResearchJob({...b,question:"my password"},now));
 const jobs=[createResearchJob(b,now)],claim=claimJob(jobs,now);assert.ok(claim);assert.equal(claimJob(jobs,now),null);
 const recovered=claimJob(jobs,now+120001);assert.ok(recovered);assert.equal(finishJob(jobs,claim,{ok:true},now+120002),false);
 assert.ok(finishJob(jobs,recovered,{ok:true,answer:"Example",sources:[{title:"safe",url:"https://example.org"},{title:"bad",url:"javascript:alert(1)"}]},now+120003));
 assert.equal(jobs[0].runs[0].sources.length,1);assert.equal(jobs[0].status,"queued");assert.equal(jobs[0].due,"2027-01-02T00:00:00.000Z");
});
test("failed job retries are bounded",()=>{const jobs=[createResearchJob(b,now)];let t=now;for(let i=0;i<3;i++){const j=claimJob(jobs,t);assert.ok(j);finishJob(jobs,j,{ok:false},t);t=Date.parse(jobs[0].due)}assert.equal(jobs[0].status,"failed");assert.equal(claimJob(jobs,t),null)});
test("metrics bounded and do not retain URLs or user payloads",()=>{const m=createMetrics(now);for(let i=0;i<250;i++)m.record(i,i===0?500:200);const a=m.snapshot(now+1000);assert.equal(a.requests,250);assert.equal(a.recentSamples,200);assert.equal(a.serverErrors,1);assert.equal(a.uptimeSeconds,1);assert.equal(a.p95Ms,239)});
test("successful public snapshots compare with last success; failed lookup is not a change",()=>{
 const jobs=[createResearchJob(b,now)],j=jobs[0];
 const a=claimJob(jobs,now);
 finishJob(jobs,a,{ok:true,sources:[{title:"First",url:"https://example.org/a"},{title:"Old",url:"https://example.org/b"}]},now+50);
 assert.equal(j.runs.at(-1).changes.baseline,true);
 const t=Date.parse(j.due),failed=claimJob(jobs,t);finishJob(jobs,failed,{ok:false},t);
 assert.equal(j.runs.at(-1).changes,undefined);
 const later=Date.parse(j.due),recovered=claimJob(jobs,later);finishJob(jobs,recovered,{ok:true,sources:[{title:"First revised",url:"https://example.org/a"},{title:"New",url:"https://example.org/c"}]},later);
 assert.deepEqual(j.runs.at(-1).changes,{baseline:false,added:["https://example.org/c"],absent:["https://example.org/b"],retained:1,changed:["https://example.org/a"]});
});

import {adjustSchedule,scheduleFailure} from "./scheduler.mjs";
test("paused schedules cannot run and stale edits cannot reschedule them",()=>{
 const j=createResearchJob(b,now);
 const input={expectedStatus:j.status,expectedDue:j.due,confirm:"PAUSE PUBLIC SCHEDULE"};
 assert.throws(()=>adjustSchedule(j,"pause",input,"AGENT",now),{status:403});
 adjustSchedule(j,"pause",input,"SCHEDULE",now);
 assert.equal(claimJob([j],now),null);
 assert.throws(()=>adjustSchedule(j,"pause",input,"SCHEDULE",now),{status:409});
 const due=new Date(now+60000).toISOString();
 adjustSchedule(j,"reschedule",{...input,expectedStatus:"paused",confirm:"RESCHEDULE PUBLIC SCHEDULE",due},"SCHEDULE",now);
 assert.equal(j.status,"paused");
 adjustSchedule(j,"resume",{expectedStatus:"paused",expectedDue:due,confirm:"RESUME PUBLIC SCHEDULE"},"SCHEDULE",now);
 assert.equal(claimJob([j],now),null);
 assert.ok(claimJob([j],now+60000));
});
test("quota exhaustion defers to next UTC day and preserves original schedule time",()=>{
 const j=createResearchJob(b,now);
 const failure=scheduleFailure({status:429,message:"Daily request limit reached"});
 finishJob([j],claimJob([j],now),failure,now);
 assert.equal(j.due,"2027-01-02T00:01:00.000Z");
 assert.equal(j.attempts,0);
 const t=Date.parse(j.due);
 finishJob([j],claimJob([j],t),{ok:true,answer:"Retrieved a public report"},t);
 assert.equal(j.due,"2027-01-03T00:00:00.000Z");
 assert.deepEqual(scheduleFailure({message:"secret details"}),{ok:false,reason:"lookup failed"});
});
test("last expired lease leaves a failure record and a reviewed retry can recover",()=>{
 const j=createResearchJob(b,now);
 j.attempts=2;
 const stale=claimJob([j],now);
 assert.equal(claimJob([j],now+130000),null);
 assert.equal(j.status,"failed");
 assert.equal(j.runs.at(-1).ok,false);
 adjustSchedule(j,"retry",{expectedStatus:"failed",expectedDue:j.due,confirm:"RETRY PUBLIC SCHEDULE"},"SCHEDULE",now+131000);
 assert.equal(j.attempts,0);
 assert.equal(finishJob([j],stale,{ok:true},now+132000),false);
});

import {editMonitor, matchMonitor, acknowledgeRun} from "./scheduler.mjs";
test("monitor revisions, baseline, pauses, acknowledgements and finite runs",()=>{
 const j=createResearchJob(b,now), jobs=[j];
 const body={confirm:"UPDATE PUBLIC SCHEDULE",expectedDue:j.due,expectedStatus:"queued",revision:0,mode:"appears",phrase:"sunrise",pauseOnMatch:true,remaining:3};
 for(const patch of [{confirm:""},{remaining:91},{phrase:"private key"},{expectedDue:"stale"},{mode:"unknown"}])
   assert.throws(()=>editMonitor(j,{...body,...patch},"SCHEDULE"));
 assert.equal(editMonitor(j,body,"SCHEDULE").revision,1);
 assert.throws(()=>editMonitor(j,body,"SCHEDULE"));
 function run(answer){
   const t=Date.parse(j.due);
   assert.ok(finishJob(jobs,claimJob(jobs,t),{ok:true,answer,sources:[]},t));
   return j.runs.at(-1);
 }
 const first=run("evening");
 assert.equal(first.matched,false);
 const second=run("Sunrise");
 assert.equal(second.matched,true);
 assert.equal(j.status,"paused");
 assert.equal(claimJob(jobs,Date.parse(j.due)),null);
 const ack={confirm:"MARK REPORT REVIEWED",runID:second.runID};
 assert.throws(()=>acknowledgeRun(j,{...ack,confirm:""}));
 assert.throws(()=>acknowledgeRun(j,{...ack,runID:first.runID}));
 assert.deepEqual(acknowledgeRun(j,ack),acknowledgeRun(j,ack));
 j.status="queued";
 run("night");
 assert.equal(j.status,"complete");
 assert.equal(j.rule.remaining,0);
});
test("monitor reacts to retitled sources and lost phrases",()=>{
 const previous={ok:true,sources:[{title:"sunrise"}],answer:""};
 const current={ok:true,sources:[],answer:"night",changes:{changed:["a"],added:[],absent:[]}};
 assert.ok(matchMonitor({mode:"retitled"},current,previous));
 assert.ok(matchMonitor({mode:"disappears",phrase:"sunrise"},current,previous));
 assert.equal(matchMonitor({mode:"added"},current,previous),false);
});

import {createWorkers,jobReady} from "./scheduler.mjs";
test("expired, absent and damaged leases cannot commit even before the next worker claims",()=>{
 const j=createResearchJob(b,now), first=claimJob([j],now);
 assert.equal(finishJob([j],first,{ok:true,answer:"Stale"},now+120000),false);
 const restored=JSON.parse(JSON.stringify(j));
 restored.leaseUntil="invalid";
 assert.equal(jobReady(restored,now+1),true);
 assert.equal(finishJob([restored],first,{ok:true,answer:"Stale"},now+1),false);
 const second=claimJob([restored],now+1);
 assert.notEqual(second.lease,first.lease);
 delete restored.lease;
 assert.equal(finishJob([restored],restored,{ok:true,answer:"Missing"},now+2),false);
 assert.equal(claimJob([restored],now+2).attempts,3);
 delete restored.leaseUntil;
 assert.equal(claimJob([restored],now+3),null);
 assert.equal(restored.status,"failed");
 assert.deepEqual(restored.runs.map(r=>r.ok),[false]);
});
test("empty and malformed reports are failures and do not advance the recurrence",()=>{
 assert.throws(()=>createResearchJob({...b,repeat:["daily"]},now));
 for(const bad of [{},{sources:{}},{answer:{},sources:[{}]},{answer:"  "}]){
  const j=createResearchJob(b,now);
  assert.ok(finishJob([j],claimJob([j],now),{ok:true,...bad},now));
  assert.equal(j.runs[0].ok,false);
  assert.equal(j.attempts,1);
  assert.equal(Date.parse(j.due),now+300000);
 }
});
test("cancellation releases a stalled read, rejects duplicate dispatch and prevents subsequent fetches",async()=>{
 const workers=createWorkers(),claim={id:"job",lease:"A",leaseUntil:new Date(Date.now()+60000).toISOString()};
 let signal,fetcher;
 const pending=workers.run(claim,(s,f)=>{signal=s;fetcher=f;return new Promise(()=>{})});
 await assert.rejects(workers.run(claim,()=>assert.fail()),/unavailable/);
 workers.cancel("other");
 assert.equal(signal.aborted,false);
 workers.cancel(claim.id);
 await assert.rejects(pending,{name:"AbortError"});
 assert.throws(()=>fetcher("https://example.invalid"),{name:"AbortError"});
 assert.equal(await workers.run({...claim,lease:"B"},()=>42),42);
});
test("worker deadlines abort provider reads and reserve time for checkpointing",async()=>{
 const workers=createWorkers(),claim={id:"job",lease:"A",leaseUntil:new Date(Date.now()+5100).toISOString()};
 let signal;
 await assert.rejects(workers.run(claim,s=>{signal=s;return new Promise(()=>{})}),/deadline/);
 assert.ok(signal.aborted);
 await assert.rejects(workers.run({...claim,leaseUntil:new Date().toISOString()},()=>assert.fail()),/unavailable/);
});

import {scheduleResearch,assertUniqueSchedule} from "./scheduler.mjs";
test("request id binds an approved research schedule and never reactivates cancelled work",()=>{
 const jobs=[],request={...b,requestId:"initial-1"};
 const first=scheduleResearch(jobs,request,now);
 jobs[0].status="cancelled";
 assert.deepEqual(scheduleResearch(jobs,request,now+10000),{...first,status:"cancelled"});
 assert.throws(()=>scheduleResearch(jobs,{...request,question:"Solar wind"},now),{status:409});
 assert.throws(()=>scheduleResearch(jobs,{...request,confirm:""},now),{status:400});
 scheduleResearch(jobs,b,now);
 assert.throws(()=>assertUniqueSchedule(jobs,jobs[0]),{status:409});
 assert.equal(jobs.length,2);
});
test("scheduled reads stop at authorization and billing refusals and respect bounded backoff",()=>{
 for(const providerStatus of [400,401,402,403,422,451,429]){
  const jobs=[createResearchJob(b,now)],claim=claimJob(jobs,now);
  const failure=scheduleFailure({status:502,providerStatus,retryAfterMs:2*86400000});
  assert.ok(finishJob(jobs,claim,failure,now));
  assert.equal(jobs[0].status,providerStatus===429?"queued":"failed");
  assert.equal(claimJob(jobs,now+86399999),null);
  if(providerStatus===429)assert.ok(claimJob(jobs,now+86400000));
 }
});

import {scheduleResearchInState,removeSchedule,checkScheduleReplay} from "./scheduler.mjs";
test("research removal is durable, isolated from agents and compatible with legacy records",()=>{
 const state={}, body={...b,requestId:"client-id",due:new Date(now+90000).toISOString()};
 const job=scheduleResearchInState(state,body,now);
 state.researchJobs[0].status="complete";
 removeSchedule(state,"research",job.id,now);
 const restored=structuredClone(state);
 assert.throws(()=>scheduleResearchInState(restored,body,now+1000),{status:409});
 checkScheduleReplay(restored,"agent",body.requestId,now+1000);
 const legacy=scheduleResearchInState(restored,b,now);
 restored.researchJobs[0].status="failed";
 removeSchedule(restored,"research",legacy.id,now);
 assert.equal(restored.removedScheduleRequests.length,1);
 assert.equal(restored.researchJobs.length,0);
 restored.removedScheduleRequests=[null];
 assert.throws(()=>scheduleResearchInState(restored,body,now+2000),{status:503});
});
