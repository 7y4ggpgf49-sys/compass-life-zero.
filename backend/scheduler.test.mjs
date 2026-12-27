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
 finishJob([j],claimJob([j],t),{ok:true},t);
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
