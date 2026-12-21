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
