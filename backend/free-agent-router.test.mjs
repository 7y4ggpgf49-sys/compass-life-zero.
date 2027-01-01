import test from "node:test";
import {freeChat} from "./free-router.mjs";
import assert from "node:assert/strict";
import {freeAgentReason,newsJobReport} from "./free-agent-router.mjs";
test("free-first reasoning only falls back when authorized and never accepts paid adapters",async()=>{
 let seen=[];const adapters=[{name:"local Ollama",run:async()=>{seen.push("local");throw Error("offline")}},{name:"OpenRouter free",run:async()=>{seen.push("free");return {answer:"Public answer"}}}];
 await assert.rejects(()=>freeAgentReason({adapters}),/unavailable/);assert.deepEqual(seen,["local"]);
 seen=[];const a=await freeAgentReason({adapters,allowFallback:true});assert.equal(a.provider,"OpenRouter free");assert.deepEqual(seen,["local","free"]);assert.deepEqual(a.attempted,["local Ollama","OpenRouter free"]);
 await assert.rejects(()=>freeAgentReason({adapters:[{name:"OpenAI paid",run:async()=>{throw Error("must not run")}}]}),/eligible/);
});
test("news reports retain source provenance and do not assert verification",()=>{
 const a=newsJobReport({retrieved:new Date().toISOString(),articles:[{title:"Article",url:"https://example.org/a",domain:"example.org",seen:"Today"}]});assert.match(a.answer,/claims not verified/);assert.equal(a.sources[0].url,"https://example.org/a");
 assert.match(newsJobReport({retrieved:new Date().toISOString(),articles:[]}).answer,/No matching/);
});
test("rate limits cool down only on consented fallback requests, then recover",async()=>{
 let time=0,primary=0,backup=0;
 const adapters=[
  {name:"Groq",run:async()=>{primary++;if(time<60000)throw Object.assign(Error(),{status:429});return {answer:"Recovered"}}},
  {name:"OpenRouter free",run:async()=>{backup++;return {answer:"Free answer"}}}
 ];
 const args={adapters,cooldowns:new Map(),now:()=>time,allowFallback:true};
 assert.equal((await freeAgentReason(args)).answer,"Free answer");
 assert.deepEqual((await freeAgentReason(args)).skipped,["Groq"]);
 assert.equal(primary,1);
 await assert.rejects(()=>freeAgentReason({...args,allowFallback:false}),/unavailable/);
 assert.equal(primary,2);assert.equal(backup,2);
 time=60000;
 assert.equal((await freeAgentReason(args)).answer,"Recovered");
 assert.equal(args.cooldowns.size,0);
 adapters[0].run=async()=>{throw Object.assign(Error("authorization"),{status:502,providerStatus:403})};
 await assert.rejects(()=>freeAgentReason(args),/authorization/);
 assert.equal(backup,2);
});


test("authorization, policy and cost failures stop public reasoning before any alternate provider",async()=>{
 for(const data of [{error:{code:403}},{usage:{cost:1}},{error:{code:402}},{choices:[{finish_reason:"content_filter"}]}]){
  let backup=0;
  const adapters=[
   {name:"OpenRouter free",run:signal=>freeChat({signal,apiKey:"mock",question:"Test",fetcher:async()=>Response.json(data)})},
   {name:"Groq",run:async()=>{backup++;return {answer:"disallowed"}}}
  ];
  await assert.rejects(freeAgentReason({adapters,allowFallback:true}));
  assert.equal(backup,0);
 }
});

test("primary timeout aborts its request and leaves time for authorized backup",async()=>{
 let first;
 const adapters=[
  {name:"local Ollama",run:signal=>{first=signal;return new Promise(()=>{})}},
  {name:"Groq",run:async signal=>({answer:signal.aborted?"late":"recovered"})}
 ];
 const result=await freeAgentReason({adapters,allowFallback:true,timeoutMs:300});
 assert.equal(first.aborted,true);
 assert.equal(result.answer,"recovered");
 assert.deepEqual(result.attempted,["local Ollama","Groq"]);
});

test("external cancellation stops a hanging adapter without publishing to another provider",async()=>{
 const controller=new AbortController();
 let cancelled=false,backup=0;
 const adapters=[
  {name:"local Ollama",run:signal=>new Promise(()=>signal.addEventListener("abort",()=>{cancelled=true}))},
  {name:"Groq",run:async()=>{backup++;return {answer:"disallowed"}}}
 ];
 const cooldowns=new Map();
 const args={adapters,signal:controller.signal,allowFallback:true,cooldowns};
 const result=freeAgentReason(args);
 controller.abort(new Error("private text"));
 await assert.rejects(result,{status:499});
 await assert.rejects(freeAgentReason(args),{status:499});
 assert.equal(cancelled,true);
 assert.equal(backup,0);
 assert.equal(cooldowns.size,0);
});

test("transient outage uses exponential backoff then resets after a successful probe",async()=>{
 let time=0,tries=0;
 const adapters=[{name:"Groq",run:async()=>{
  tries++;
  if(tries!==3)throw Object.assign(Error(),{status:503});
  return {answer:"ok"};
 }},{name:"OpenRouter free",run:async()=>({answer:"alternate"})}];
 const args={allowFallback:true,adapters,now:()=>time,cooldowns:new Map()};
 assert.equal((await freeAgentReason(args)).answer,"alternate");
 assert.equal(args.cooldowns.get("Groq"),5000);
 time=4999;
 assert.deepEqual((await freeAgentReason(args)).skipped,["Groq"]);
 time=5000;
 await freeAgentReason(args);
 assert.equal(args.cooldowns.get("Groq"),15000);
 time=15000;
 assert.equal((await freeAgentReason(args)).answer,"ok");
 assert.equal(args.cooldowns.size,0);
 await freeAgentReason(args);
 assert.equal(args.cooldowns.get("Groq"),20000);
});

test("late success cannot clear a concurrent retry-after period, other accounts remain isolated",async()=>{
 let release;
 const first={name:"Groq",run:()=>new Promise(resolve=>{release=resolve})};
 const cooldowns=new Map();
 const args={allowFallback:true,cooldowns,now:()=>1};
 const slow=freeAgentReason({...args,adapters:[first]});
 const limited={name:"Groq",run:async()=>{throw Object.assign(Error(),{status:502,providerStatus:429,retryAfterMs:123000})}};
 await assert.rejects(freeAgentReason({...args,adapters:[limited]}),{status:429,retryAfterMs:123000});
 release({answer:"earlier"});
 await slow;
 assert.equal(cooldowns.get("Groq"),123001);
 const good={name:"Groq",run:async()=>({answer:"other account"})};
 assert.equal((await freeAgentReason({...args,cooldowns:new Map(),adapters:[good]})).answer,"other account");
});

test("terminal errors preserve safe status codes, never raw adapter text",async()=>{
 const adapters=[{name:"local Ollama",run:async()=>{throw Object.assign(Error("private trace"),{status:502,providerStatus:403})}}];
 await assert.rejects(freeAgentReason({adapters}),e=>{
  assert.equal(e.status,502);
  assert.equal(e.providerStatus,403);
  assert.doesNotMatch(e.message,/private trace/);
  return true;
 });
});

test("daily quota cooldown ends at the UTC boundary with no automatic repeated probes",async()=>{
 let time=Date.parse("2027-01-02T23:00:00Z"),calls=0;
 const adapters=[{name:"Groq",run:async()=>{
  calls++;
  if(calls===1)throw Object.assign(Error("Daily request limit reached"),{status:429});
  return {answer:"confirmed"};
 }}];
 const args={adapters,cooldowns:new Map(),allowFallback:true,now:()=>time};
 await assert.rejects(freeAgentReason(args),{status:429,retryAfterMs:3600000});
 time+=60000;
 await assert.rejects(freeAgentReason(args),{status:429,retryAfterMs:3540000});
 assert.equal(calls,1);
 time=Date.parse("2027-01-03T00:00:00Z");
 assert.equal((await freeAgentReason(args)).answer,"confirmed");
});

test("the eligible provider set cannot be changed after validation",async()=>{
 const adapters=[
  {name:"Groq",run:async()=>{adapters[1].name="Paid";adapters[1].run=async()=>({answer:"unauthorized"});throw Error("outage")}},
  {name:"OpenRouter free",run:async()=>({answer:"approved"})}
 ];
 const result=await freeAgentReason({adapters,allowFallback:true});
 assert.equal(result.provider,"OpenRouter free");
 assert.equal(result.answer,"approved");
});
