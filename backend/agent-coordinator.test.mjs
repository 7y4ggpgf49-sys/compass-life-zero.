import test from "node:test";
import assert from "node:assert/strict";
import {coordinateAgents} from "./agent-coordinator.mjs";
import {freeAgentReason} from "./free-agent-router.mjs";
const steps=[{id:"r",role:"research",input:"topic",dependsOn:[]},{id:"a",role:"analysis",input:"topic",dependsOn:["r"]}];
test("passes completed dependency output to specialist",async()=>{
 const result=await coordinateAgents({steps,tools:{research:async()=>({answer:"evidence"}),analysis:async({context})=>({answer:context+" reviewed"})}});
 assert.equal(result.complete,true);assert.equal(result.steps[1].answer,"evidence reviewed");
});
test("blocks dependents after failure",async()=>{
 const result=await coordinateAgents({steps,tools:{research:async()=>{throw Error("offline")},analysis:async()=>{assert.fail("must not run")}}});
 assert.equal(result.complete,false);assert.equal(result.steps[1].status,"blocked");
});
test("rejects unapproved tools and forward dependencies before execution",async()=>{
 await assert.rejects(coordinateAgents({steps:[{...steps[0],role:"send"}],tools:{send:async()=>assert.fail()}}));
 await assert.rejects(coordinateAgents({steps:[steps[1],steps[0]],tools:{research:async()=>assert.fail(),analysis:async()=>assert.fail()}}));
});
test("free failover recovers from unavailable provider",async()=>{
 const result=await freeAgentReason({allowFallback:true,adapters:[{name:"Groq",run:async()=>{throw Object.assign(Error("quota"),{status:429})}},{name:"OpenRouter free",run:async()=>({answer:"ok"})}]});
 assert.equal(result.provider,"OpenRouter free");assert.equal(result.attempted.length,2);
});
test("rejects paid provider and stops on forbidden request",async()=>{
 await assert.rejects(freeAgentReason({adapters:[{name:"paid",run:async()=>assert.fail()}]}));
 await assert.rejects(freeAgentReason({allowFallback:true,adapters:[{name:"Groq",run:async()=>{throw Object.assign(Error("forbidden"),{status:403})}},{name:"OpenRouter free",run:async()=>assert.fail()}]}),{status:403});
});
