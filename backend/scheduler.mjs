import {randomUUID} from "node:crypto";
const fail=(message,status=400)=>Object.assign(Error(message),{status});
const iso=n=>new Date(n).toISOString();
const period={once:0,daily:86400000,weekly:604800000};
export function createResearchJob(b,now=Date.now()){
 const q=typeof b.question==="string"?b.question.trim():"",due=Date.parse(b.due);
 if(b.confirm!=="SCHEDULE PUBLIC TOPIC"||q.length<3||q.length>120||!/^[\p{L}\p{N} .,'’&-]+$/u.test(q)||/\b(password|secret|ssn|token|private key|bank account)\b/i.test(q)||!Object.hasOwn(period,b.repeat)||!Number.isFinite(due)||due<now||due>now+31*86400000)throw fail("Choose an explicitly approved public topic and a future time within 31 days.");
 return {id:randomUUID(),question:q,repeat:b.repeat,due:iso(due),status:"queued",attempts:0,runs:[]};
}
export function nextDue(j,now){const p=period[j.repeat];if(!p)return null;const base=Date.parse(j.anchor||j.originalDue||j.due);return iso(base+Math.max(1,Math.floor((now-base)/p)+1)*p)}
export function claimJob(jobs,now=Date.now()){
 for(const j of jobs)if(j.status==="running"&&Date.parse(j.leaseUntil)<=now&&j.attempts>=3){j.status="failed";j.runs=[...(j.runs||[]),{at:iso(now),ok:false,answer:"Worker lease expired after three attempts",sources:[]}].slice(-10);delete j.lease;delete j.leaseUntil}
 const j=jobs.filter(j=>j.status==="queued"&&Date.parse(j.due)<=now||j.status==="running"&&Date.parse(j.leaseUntil)<=now).sort((a,b)=>a.due.localeCompare(b.due))[0];
 if(!j)return null;
 j.anchor??=j.originalDue||j.due;
 j.status="running";j.attempts=(j.attempts||0)+1;j.lease=randomUUID();j.leaseUntil=iso(now+120000);
 return structuredClone(j);
}
// Compare only successful public results. Missing from a result set does not imply deletion.
export function sourceChanges(previous,current){
 const safe=rows=>new Map((Array.isArray(rows)?rows:[]).filter(s=>s&&typeof s.url==="string"&&typeof s.title==="string").slice(0,10).map(s=>[s.url,s.title]));
 const old=safe(previous),now=safe(current);
 return {baseline:previous===null,added:[...now.keys()].filter(u=>!old.has(u)),absent:[...old.keys()].filter(u=>!now.has(u)),retained:[...now.keys()].filter(u=>old.has(u)).length,changed:[...now.keys()].filter(u=>old.has(u)&&old.get(u)!==now.get(u))};
}
export function finishJob(jobs,claim,result,now=Date.now()){
 const j=jobs.find(j=>j.id===claim.id&&j.lease===claim.lease&&j.status==="running");
 if(!j)return false;
 delete j.lease;delete j.leaseUntil;
 const safe=(result?.sources||[]).filter(s=>{try{const u=new URL(s.url);return u.protocol==="https:"&&!u.username&&!u.password&&u.href.length<=2000&&typeof s.title==="string"}catch{return false}}).slice(0,10).map(s=>({title:s.title.slice(0,200),url:s.url}));
 const reason=["daily quota","rate limited","provider unavailable","lookup failed"].includes(result?.reason)?result.reason:null;
 const ok=result?.ok===true,prior=(j.runs||[]).filter(r=>r.ok).at(-1);
 j.runs=[...(j.runs||[]),{at:iso(now),ok,answer:ok?String(result.answer||"").slice(0,4000):"Public lookup failed",sources:ok?safe:[],...(ok?{changes:sourceChanges(prior?.sources??null,safe)}:{})}].slice(-10);
 if(ok){const next=nextDue(j,now);j.status=next?"queued":"complete";if(next)j.due=next;j.attempts=0}
 else if(reason==="daily quota"){
  j.attempts=Math.max(0,j.attempts-1);
  j.status="queued";
  j.due=iso((Math.floor(now/86400000)+1)*86400000+60000);
 }
 else if(j.attempts>=3){j.status="failed"}
 else{j.status="queued";j.due=iso(now+Math.min(60,5*2**(j.attempts-1))*60000)}
 return true;
}
export function createMetrics(now=Date.now()){
 let total=0,errors=0,samples=[];
 return {record(ms,status){total++;if(status>=500)errors++;samples.push(Math.max(0,Math.round(ms)));if(samples.length>200)samples.shift()},snapshot(at=Date.now()){const a=samples.slice().sort((x,y)=>x-y);return {uptimeSeconds:Math.max(0,Math.floor((at-now)/1000)),requests:total,serverErrors:errors,recentSamples:a.length,p95Ms:a.length?a[Math.ceil(a.length*.95)-1]:null}}};
}

export function adjustSchedule(job, action, request, type, now=Date.now()){
 if(!["pause","resume","reschedule","retry"].includes(action)||request.confirm!==action.toUpperCase()+" PUBLIC "+type)
  throw fail("Explicit schedule approval required",403);
 if(!job)throw fail("Schedule not found",404);
 if(request.expectedStatus!==job.status||request.expectedDue!==job.due)
  throw fail("Schedule changed. Refresh before continuing.",409);
 const allowed={pause:["queued"],resume:["paused"],reschedule:["queued","paused"],retry:["failed"]};
 if(!allowed[action].includes(job.status))throw fail("Action unavailable for current schedule status",409);
 if(action==="pause"){job.status="paused";return}
 if(action==="reschedule"){
  const due=Date.parse(request.due);
  if(!Number.isFinite(due)||due<=now||due>now+31*86400000)throw fail("Choose a future time within 31 days.");
  job.due=iso(due);
  job.anchor=job.due;
  job.attempts=0;
  return;
 }
 job.status="queued";
 if(action==="retry"){job.attempts=0;job.due=iso(now)}
}
export function scheduleFailure(error){
 if(error?.status===429)return {ok:false,reason:error.message==="Daily request limit reached"?"daily quota":"rate limited"};
 return {ok:false,reason:error?.status===503?"provider unavailable":"lookup failed"};
}
