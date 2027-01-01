import test from "node:test";
import assert from "node:assert/strict";
import {freeAgentReason} from "./free-agent-router.mjs";
import {freeChat} from "./free-router.mjs";
import {groqChat,groqModels} from "./groq.mjs";
import {cosine,localRequest,privateModel} from "./private-model.mjs";

const messages=[{role:"user",content:"Public topic"}];
const ok={choices:[{finish_reason:"stop",message:{content:"Answer"}}]};
const e={ENABLE_PRIVATE_LOCAL_MODEL:"true",OLLAMA_OFFLINE_CONFIRMED:"true",OLLAMA_MODEL:"test"};
const request={question:"Selected note",refs:[],confirm:"ANALYZE SELECTED DATA LOCALLY"};
const stream=packet=>new Response("data: "+JSON.stringify(packet)+"\n\ndata: [DONE]\n\n");

test("embedded Groq denials and reported charges do not retry, emit content or reach another provider", async()=>{
 for(const packet of [
  {...ok,error:{code:402,message:"sensitive"}},
  {...ok,error:{code:"policy",message:"sensitive"}},
  {...ok,usage:{cost:"0.01"}},
  {choices:[{finish_reason:"content_filter",message:{content:"redacted"}}]},
  {choices:[{message:{content:"redacted",refusal:"sensitive"}}]}
 ]){
  let calls=0,fallback=0,retries=0;
  const adapters=[{name:"Groq",run:signal=>groqChat({apiKey:"fixture",signal,messages,
    fetcher:async()=>{calls++;return Response.json(packet)},onRetry:async()=>{retries++}})},
    {name:"OpenRouter free",run:async()=>{fallback++;return {answer:"unexpected"}}}];
  await assert.rejects(freeAgentReason({adapters,allowFallback:true}),error=>!error.message.includes("sensitive"));
  assert.deepEqual([calls,fallback,retries],[1,0,0]);
  const deltas=[];
  await assert.rejects(groqChat({apiKey:"fixture",messages,onDelta:text=>deltas.push(text),
    fetcher:async()=>{calls++;return stream(packet)},onRetry:async()=>{retries++}}));
  assert.equal(calls,2);
  assert.equal(retries,0);
  assert.deepEqual(deltas,[]);
 }
});

test("rate-limit cooldown honors Groq Retry-After, including in-band failures",async()=>{
 for(const status of [200,429]){
  const cooldowns=new Map();
  const adapters=[{name:"Groq",run:signal=>groqChat({apiKey:"fixture",messages,signal,
    fetcher:async()=>Response.json({error:{code:"429"}},{status,headers:{"Retry-After":"120"}})})}];
  await assert.rejects(freeAgentReason({adapters,allowFallback:true,cooldowns,now:()=>500}),{status:429,retryAfterMs:120000});
  assert.equal(cooldowns.get("Groq"),120500);
 }
});

test("unusable or incomplete model outputs never return successful text",async()=>{
 for(const finish_reason of ["length","tool_calls","error"]){
  const fetcher=async()=>Response.json({choices:[{finish_reason,message:{content:"partial text"}}]});
  await assert.rejects(freeChat({apiKey:"fixture",question:"test",fetcher}),{status:502});
  await assert.rejects(groqChat({apiKey:"fixture",messages,fetcher}),{status:502});
 }
 for(const info of [{done:false},{done_reason:"length"},{error:"sensitive upstream text"},{usage:{cost:1}}]){
  await assert.rejects(privateModel("chat",request,{e,fetcher:async()=>Response.json({
     ...info,message:{content:"partial text"}})}),err=>err.status===502&&!err.message.includes("sensitive"));
 }
});

test("private and general loopback requests share bounded transport, reject cloud-labeled models and preserve auth denials",async()=>{
 let calls=0;
 const fetcher=async()=>{calls++;return Response.json({error:"sensitive upstream text"},{status:401})};
 await assert.rejects(localRequest("/api/chat",{model:"model:cloud"},fetcher),{status:400});
 await assert.rejects(localRequest("/api/unknown",{model:"test"},fetcher),{status:400});
 assert.equal(calls,0);
 await assert.rejects(localRequest("/api/chat",{model:"test"},fetcher),{providerStatus:401,status:502});
 await assert.rejects(localRequest("/api/chat",{model:"test"},async()=>new Response("x".repeat(1500001))),/exceeds/);
 await assert.rejects(groqChat({apiKey:"fixture",messages,fetcher:async()=>Response.json({...ok,padding:"x".repeat(1000001)})}),{status:502});
});

test("client cancellation suppresses late results, retries and additional private model traffic",async()=>{
 for (const run of [
   options=>privateModel("chat",request,{...options,e}),
   options=>groqModels({apiKey:"fixture",...options}),
   options=>groqChat({apiKey:"fixture",messages,...options})
 ]){
  const controller=new AbortController();
  let calls=0,retries=0;
  const fetcher=async(_,opts)=>{
   calls++;
   controller.abort(Error("sensitive detail"));
   assert.ok(opts.signal.aborted);
   return Response.json({...ok,message:{content:"late"},data:[]});
  };
  for(let i=0;i<2;i++)await assert.rejects(run({fetcher,signal:controller.signal,onRetry:async()=>{retries++}}),
    error=>error.status===499&&!error.message.includes("sensitive"));
  assert.deepEqual([calls,retries],[1,0]);
 }
});

test("embedding ranking remains finite and accurate when the product of squared norms would overflow",()=>{
 assert.equal(cosine([1e100,0],[1e100,0]),1);
 assert.equal(cosine([1e-100,0],[1e-100,0]),1);
});

test("unsupported tool requests and oversized text are never silently discarded or truncated",async()=>{
 for(const message of [{content:"Incomplete",tool_calls:[{id:"tool"}]},{content:"a".repeat(12001)}]){
  const fetcher=async()=>Response.json({choices:[{message,finish_reason:"stop"}]});
  await assert.rejects(groqChat({apiKey:"fixture",messages,fetcher}),{status:502});
  await assert.rejects(freeChat({apiKey:"fixture",question:"test",fetcher}),{status:502});
  await assert.rejects(localRequest("/api/chat",{model:"local"},async()=>Response.json({message})),{status:502});
 }
});
