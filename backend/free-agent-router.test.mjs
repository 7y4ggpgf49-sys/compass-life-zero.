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
