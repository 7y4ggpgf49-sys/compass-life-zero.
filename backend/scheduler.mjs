import {randomUUID,createHash} from "node:crypto";
const fail=(message,status=400)=>Object.assign(Error(message),{status});
const iso=n=>new Date(n).toISOString();
const period={once:0,daily:86400000,weekly:604800000};
// A disconnected client can replay an approved request after it was
// removed elsewhere. Do not retain the job, result, or notification ID.
// Requests allow at most 31 days of lead time plus a minute of grace.
function receipt(scope,id){
 return createHash("sha256").update(scope+":"+id).digest("hex");
}
function pruneReceipts(state,now){
 const entries=state.removedScheduleRequests??[];
 if(!Array.isArray(entries)||entries.some(r=>!r||!Number.isFinite(r.until)||!/^[a-f0-9]{64}$/.test(r.key)))
  throw fail("Schedule history requires recovery",503);
 state.removedScheduleRequests=entries.filter(r=>r.until>now);
 return state.removedScheduleRequests;
}
export function checkScheduleReplay(state,scope,id,now=Date.now()){
 const entries=pruneReceipts(state,now);
 if(typeof id!=="string"||id.length>100)return;
 const key=receipt(scope,id);
 if(entries.some(row=>row.key===key))throw fail("Request removed. Review and create a new request.",409);
}
export function removeSchedule(state,scope,id,now=Date.now()){
 if(!["agent","research"].includes(scope))throw fail("Unknown schedule type");
 const collection=scope+"Jobs";
 const job=state[collection]?.find(item=>item.id===id);
 if(!job)throw fail("Schedule not found",404);
 if(!["complete","cancelled","failed"].includes(job.status))throw fail("Cancel the schedule before removal",409);
 if(typeof job.requestId==="string"){
  pruneReceipts(state,now).push({key:receipt(scope,job.requestId),until:now+32*86400000});
 }
 state[collection]=state[collection].filter(item=>item.id!==id);
 return {removed:true};
}
export function scheduleResearchInState(state,body,now=Date.now()){
 checkScheduleReplay(state,"research",body?.requestId,now);
 return scheduleResearch(state.researchJobs??=[],body,now);
}

export function createResearchJob(b,now=Date.now()){
 return validatedResearchJob(b,now,false);
}
function validatedResearchJob(b,now,replay){
 const q=typeof b.question==="string"?b.question.trim():"",due=Date.parse(b.due);
 if(b.confirm!=="SCHEDULE PUBLIC TOPIC"||q.length<3||q.length>120||!/^[\p{L}\p{N} .,'’&-]+$/u.test(q)||/\b(password|secret|ssn|token|private key|bank account)\b/i.test(q)||typeof b.repeat!=="string"||!Object.hasOwn(period,b.repeat)||!Number.isFinite(due)||!replay&&(due<now||due>now+31*86400000))throw fail("Choose an explicitly approved public topic and a future time within 31 days.");
 return {id:randomUUID(),question:q,repeat:b.repeat,due:iso(due),status:"queued",attempts:0,runs:[]};
}
// A client may replay its original request after a timeout. Return the same
// receipt even after the due time, without changing the saved execution state.
export function scheduleResearch(jobs,body,now=Date.now()){
 const requestId=body.requestId;
 if(requestId!==undefined&&(typeof requestId!=="string"||!/^[a-zA-Z0-9-]{1,100}$/.test(requestId)))
  throw fail("Invalid research request identifier");
 const prior=requestId?jobs.find(j=>j.requestId===requestId):null;
 const job=validatedResearchJob(body,now,!!prior);
 if(prior){
  if(prior.originalDue!==job.due||prior.repeat!==job.repeat||prior.question!==job.question)
   throw fail("Request ID reused with different content",409);
  return {id:prior.id,due:prior.due,status:prior.status};
 }
 if(jobs.length>=20)throw fail("Research queue limit reached",409);
 if(requestId){job.requestId=requestId;job.originalDue=job.due}
 assertUniqueSchedule(jobs,job);
 jobs.push(job);
 return {id:job.id,due:job.due};
}

// Check the proposed state, including approved schedule edits and retries,
// before the enclosing encrypted transaction is committed.
export function assertUniqueSchedule(jobs,job){
 const conflict=jobs.some(other=>{
  if(other.id===job.id||!["queued","paused","running"].includes(other.status)||other.repeat!==job.repeat)return false;
  if(!job.kind)return other.question.toLowerCase()===job.question.toLowerCase();
  return other.kind===job.kind && other.input===job.input &&
    (other.due===job.due || (job.originalDue && other.originalDue===job.originalDue) ||
     (other.anchor??other.originalDue??other.due)===(job.anchor??job.originalDue??job.due));
 });
 if(conflict)throw fail(job.kind?"Matching agent already scheduled":"Duplicate public schedule",409);
}
export function nextDue(j,now){const p=period[j.repeat];if(!p)return null;const base=Date.parse(j.anchor||j.originalDue||j.due);return iso(base+Math.max(1,Math.floor((now-base)/p)+1)*p)}
export function jobReady(job,now=Date.now()){
 if(job.status==="queued")return Date.parse(job.due)<=now;
 // An interrupted legacy checkpoint may have no valid lease to expire.
 return job.status==="running"&&(!job.lease||!(Date.parse(job.leaseUntil)>now));
}

// Only read-only public research jobs use this lease. Leave time for the
// encrypted checkpoint even when a browser or provider stops responding.
export function createWorkers(){
 const active=new Map();
 return {
  cancel(id){active.get(id)?.abort()},
  async run(claim,work){
   const budget=Date.parse(claim.leaseUntil)-Date.now()-5000;
   if(!claim.lease||!(budget>0)||active.has(claim.id))throw fail("Worker lease unavailable",503);
   const controller=new AbortController(),{signal}=controller;
   active.set(claim.id,controller);
   const timer=setTimeout(()=>controller.abort(fail("Worker deadline reached",503)),budget);
   const stopped=new Promise((_,reject)=>signal.addEventListener("abort",()=>reject(signal.reason),{once:true}));
   const fetcher=(url,opts={})=>{
    signal.throwIfAborted();
    return fetch(url,{...opts,signal:opts.signal?AbortSignal.any([signal,opts.signal]):signal});
   };
   try{return await Promise.race([work(signal,fetcher),stopped])}
   finally{clearTimeout(timer);active.delete(claim.id)}
  }
 };
}
export function claimJob(jobs,now=Date.now()){
 for(const j of jobs)if(j.status==="running"&&jobReady(j,now)&&j.attempts>=3){j.status="failed";j.runs=[...(j.runs||[]),{at:iso(now),ok:false,answer:"Worker lease expired after three attempts",sources:[]}].slice(-10);delete j.lease;delete j.leaseUntil}
 const j=jobs.filter(j=>jobReady(j,now)).sort((a,b)=>a.due.localeCompare(b.due))[0];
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
 if(!j||jobReady(j,now))return false;
 const safe=(Array.isArray(result?.sources)?result.sources:[]).filter(s=>{try{const u=new URL(s.url);return u.protocol==="https:"&&!u.username&&!u.password&&u.href.length<=2000&&typeof s.title==="string"}catch{return false}}).slice(0,10).map(s=>({title:s.title.slice(0,200),url:s.url}));
 const reason=["daily quota","rate limited","provider unavailable","lookup failed","authorization required","billing review","request declined"].includes(result?.reason)?result.reason:null;
 const answer=typeof result?.answer==="string"?result.answer.trim().slice(0,4000):"";
 const ok=result?.ok===true&&Boolean(answer||safe.length),prior=(j.runs||[]).filter(r=>r.ok).at(-1);
 delete j.lease;delete j.leaseUntil;
 j.runs=[...(j.runs||[]),{at:iso(now),ok,answer:ok?answer:reason?"Public lookup failed • "+reason:"Public lookup failed",sources:ok?safe:[],...(ok?{changes:sourceChanges(prior?.sources??null,safe)}:{})}].slice(-10);
 if(ok){
  const run=j.runs.at(-1);
  run.runID=randomUUID();
  run.matched=matchMonitor(j.rule,run,prior);
  run.matchMode=j.rule?.mode??"always";
  const exhausted=j.rule?.remaining>0&&--j.rule.remaining===0;
  const next=exhausted?null:nextDue(j,now);
  j.status=!next?"complete":run.matched&&j.rule?.pauseOnMatch?"paused":"queued";
  if(next)j.due=next;
  j.attempts=0;
 }
 else if(reason==="daily quota"){
  j.attempts=Math.max(0,j.attempts-1);
  j.status="queued";
  j.due=iso((Math.floor(now/86400000)+1)*86400000+60000);
 }
 else if(j.attempts>=3||["authorization required","billing review","request declined"].includes(reason)){j.status="failed"}
 else{
  const retry=Number.isFinite(result?.retryAfterMs)?Math.min(86400000,result.retryAfterMs):0;
  j.status="queued";
  j.due=iso(now+Math.max(retry,Math.min(60,5*2**(j.attempts-1))*60000));
 }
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
 const status=error?.providerStatus??error?.status;
 if([401,403].includes(status))return {ok:false,reason:"authorization required"};
 if(status===402||error?.stopFallback)return {ok:false,reason:"billing review"};
 if([400,422,451].includes(status)||error?.declined)return {ok:false,reason:"request declined"};
 if(status===429){
  if(error.message==="Daily request limit reached")return {ok:false,reason:"daily quota"};
  const result={ok:false,reason:"rate limited"};
  if(Number.isFinite(error.retryAfterMs)&&error.retryAfterMs>0)result.retryAfterMs=Math.min(86400000,error.retryAfterMs);
  return result;
 }
 return {ok:false,reason:error?.status===503?"provider unavailable":"lookup failed"};
}

const phrases=["contains","appears","disappears"];
const modes=["always","changes","added","absent","retitled",...phrases];
export function editMonitor(job,request,type){
 if(request.confirm!=="UPDATE PUBLIC "+type)throw fail("Explicit monitor approval required",403);
 if(!job)throw fail("Unknown schedule",404);
 if(!["queued","paused"].includes(job.status)||request.expectedStatus!==job.status||
    request.expectedDue!==job.due||request.revision!==(job.ruleRevision??0))
  throw fail("Schedule changed. Refresh first.",409);
 const {mode,pauseOnMatch,remaining}=request;
 const phrase=phrases.includes(mode)&&typeof request.phrase==="string"?request.phrase.trim():"";
 if(!modes.includes(mode)||typeof pauseOnMatch!=="boolean"||!Number.isInteger(remaining)||remaining<0||remaining>90||
    phrases.includes(mode)&&(!/^[\p{L}\p{N} .,'’&-]{2,80}$/u.test(phrase)||/\b(password|secret|ssn|token|private key|bank account)\b/i.test(phrase)))
  throw fail("Choose a safe public phrase and valid monitor settings.");
 job.rule={mode,phrase,pauseOnMatch,remaining};
 job.ruleRevision=(job.ruleRevision??0)+1;
 return {id:job.id,revision:job.ruleRevision};
}
export function matchMonitor(rule,current,prior){
 const mode=rule?.mode??"always";
 if(!current?.ok)return false;
 if(mode==="always")return true;
 const changes=current.changes;
 if(phrases.includes(mode)){
  const phrase=rule.phrase.toLowerCase();
  const contains=run=>[run.answer,...run.sources.map(s=>s.title)].some(s=>s.toLowerCase().includes(phrase));
  if(mode==="contains")return contains(current);
  if(!prior)return false;
  return mode==="appears"?!contains(prior)&&contains(current):contains(prior)&&!contains(current);
 }
 if(!changes||changes.baseline)return false;
 if(mode==="changes")return !!(changes.added.length||changes.absent.length||changes.changed.length);
 return !!changes[mode==="retitled"?"changed":mode]?.length;
}
export function acknowledgeRun(job,body){
 if(body.confirm!=="MARK REPORT REVIEWED")throw fail("Review confirmation required",403);
 const run=job?.runs?.find(item=>item.runID===body.runID&&typeof body.runID==="string");
 if(!run?.matched)throw fail("Matching report no longer available",404);
 run.reviewedAt??=iso(Date.now());
 return {id:job.id,reviewedAt:run.reviewedAt};
}
