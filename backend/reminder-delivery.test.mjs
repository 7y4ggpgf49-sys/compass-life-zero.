import test from "node:test";
import assert from "node:assert/strict";
import {beginDelivery,dispatchReminders,finishDelivery,pendingCount,recoverDeliveries} from "./reminder-delivery.mjs";

const now=Date.parse("2027-01-01T00:00:00Z");
const at=ms=>new Date(now+ms).toISOString();
const fixture=()=>({
  jobs:[{id:"one",sub:"device",due:at(0),status:"queued",attempts:0}],
  subs:[{id:"device",value:{endpoint:"https://example.invalid",keys:{p256dh:"old",auth:"fixture"}}}]
});
const enabled=()=>true;
const roundtrip=state=>JSON.parse(JSON.stringify(state));

test("slow gateway does not hold the transaction queue and cannot duplicate another worker's claim",async()=>{
 let saved=fixture(),queue=Promise.resolve(),sends=0;
 const mutate=fn=>{
  queue=queue.then(async()=>{
   const staged=roundtrip(saved);
   const result=await fn(staged);
   saved=roundtrip(staged);
   return result;
  });
  return queue;
 };
 let release,started;
 const ready=new Promise(r=>started=r);
 const transport=new Promise(r=>release=r);
 const deps={state:()=>saved,mutate,enabled,now:()=>now,send:async()=>{
  sends++;
  assert.equal(saved.jobs[0].status,"sending");
  started();
  return transport;
 }};
 const work=dispatchReminders(deps);
 await ready;
 assert.equal(pendingCount(saved),1);
 await dispatchReminders(deps);
 await mutate(s=>s.unrelated="stored");
 assert.equal(saved.unrelated,"stored");
 release(201);
 await work;
 assert.equal(sends,1);
 assert.equal(saved.jobs[0].status,"sent");
 assert.equal(saved.jobs[0].delivery,undefined);
 assert.equal(saved.unrelated,"stored");
});

test("only durable claims are sent and restart never replays an ambiguous handoff",async()=>{
 const initial=fixture();
 let sends=0;
 const send=async()=>{sends++;return 201};
 await assert.rejects(dispatchReminders({state:()=>initial,enabled,send,now:()=>now,
  mutate:async fn=>{fn(roundtrip(initial));throw Error("failed write")}}),/failed write/);
 assert.equal(sends,0);
 const claim=beginDelivery(initial,"one",enabled,now);
 const recovered=roundtrip(initial);
 assert.equal(recoverDeliveries(recovered),true);
 assert.equal(recoverDeliveries(recovered),false);
 assert.equal(recovered.jobs[0].status,"unconfirmed");
 assert.equal(finishDelivery(recovered,claim,200,now),false);
 await dispatchReminders({state:()=>recovered,mutate:fn=>fn(recovered),enabled,send,now:()=>now+3600000});
 assert.equal(sends,0);
});

test("network ambiguity and invalid receipts cannot claim success or schedule replay",async()=>{
 for(const err of [Error("timeout"),{statusCode:504,indeterminate:true},null]){
  const saved=fixture();
  let sends=0;
  for (const instant of [now,now+3600000]) await dispatchReminders({
   state:()=>saved,mutate:fn=>fn(saved),enabled,now:()=>instant,
   send:async()=>{sends++;if(err)throw err}
  });
  assert.equal(sends,1);
  assert.equal(saved.jobs[0].status,"unconfirmed");
 }
});

test("confirmed transient rejections back off twice then stop, access failures are terminal",()=>{
 const saved=fixture();
 let time=now;
 for(const [i,code] of [429,503,500].entries()){
  const claim=beginDelivery(saved,"one",enabled,time);
  assert.equal(finishDelivery(saved,claim,code,time),true);
  assert.equal(finishDelivery(saved,claim,200,time),false);
  if(i<2){
    time+=(i+1)*60000;
    assert.equal(Date.parse(saved.jobs[0].due),time);
    assert.equal(beginDelivery(saved,"one",enabled,time-1),null);
  }
 }
 assert.equal(saved.jobs[0].status,"failed");
 assert.equal(beginDelivery(saved,"one",enabled,time+3600000),null);
 const revoked=fixture();
 finishDelivery(revoked,beginDelivery(revoked,"one",enabled,now),403,now);
 assert.equal(revoked.jobs[0].status,"failed");
});

test("only the claimed registration can expire, and revocation stops pending work",()=>{
 for(const replaced of [true,false]){
  const saved=fixture();
  saved.jobs.push({...saved.jobs[0],id:"two"});
  const claim=beginDelivery(saved,"one",enabled,now);
  if(replaced)saved.subs[0].value.keys.p256dh="replacement";
  finishDelivery(saved,claim,410,now);
  assert.equal(saved.subs.length,replaced?1:0);
  assert.equal(saved.jobs[0].status,replaced?"cancelled":"expired");
  assert.equal(saved.jobs[1].status,replaced?"queued":"cancelled");
 }
});

test("history bounds preserve future, unavailable and unconfirmed reminders",async()=>{
 const saved=fixture();
 saved.jobs.unshift({...saved.jobs[0],id:"future",due:at(86400000)},
                    {...saved.jobs[0],id:"unknown",status:"unconfirmed"});
 for(let i=0;i<240;i++)saved.jobs.push({...saved.jobs[0],id:"history"+i,due:at(-60000),status:"sent"});
 const claim=beginDelivery(saved,"one",enabled,now);
 finishDelivery(saved,claim,202,now);
 assert.equal(saved.jobs.length,202);
 assert.equal(saved.jobs.find(j=>j.id==="one").status,"sent");
 assert.equal(saved.jobs[0].id,"future");
 assert.equal(saved.jobs[1].id,"unknown");
 await dispatchReminders({state:()=>saved,mutate:fn=>fn(saved),enabled:()=>false,
   now:()=>now+86400000,send:()=>assert.fail("provider disabled")});
 assert.equal(saved.jobs[0].status,"queued");
});

test("unsubscribing during a batch stops all later sends and prevents retry against the removed device",async()=>{
 const saved=fixture();
 saved.jobs.push({...saved.jobs[0],id:"two"});
 let sends=0;
 await dispatchReminders({state:()=>saved,enabled,mutate:fn=>fn(saved),now:()=>now,
  send:async()=>{sends++;saved.subs=[];throw {statusCode:503}}});
 assert.equal(sends,1);
 assert.deepEqual(saved.jobs.map(j=>j.status),["cancelled","cancelled"]);
});

test("stalled gateway does not strand later reminders or retry a late acknowledgement",async()=>{
 const state=fixture();
 state.jobs.push({...state.jobs[0],id:"two"});
 let release;
 const late=new Promise(resolve=>{release=resolve});
 let calls=0;
 const dispatch=()=>dispatchReminders({
  state:()=>state,mutate:fn=>fn(state),now:()=>now,enabled,
  send:()=>++calls===1?late:201,timeoutMs:5
 });
 await dispatch();
 assert.deepEqual(state.jobs.map(j=>j.status),["unconfirmed","sent"]);
 release(201);
 await dispatch();
 assert.equal(calls,2);
 assert.equal(state.jobs[0].status,"unconfirmed");
});
