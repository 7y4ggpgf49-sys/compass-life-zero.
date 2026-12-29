import test from "node:test";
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
