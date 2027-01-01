import test from "node:test";
import assert from "node:assert/strict";
import {freeChat} from "./free-router.mjs";
test("fixed free model, zero price, no history, no provider training",async()=>{const result=await freeChat({apiKey:"mock",question:"Hello",history:[{role:"user",content:"private"}],model:"paid-model",fetcher:async(url,o)=>{assert.equal(url,"https://openrouter.ai/api/v1/chat/completions");const b=JSON.parse(o.body);assert.equal(b.model,"openrouter/free");assert.deepEqual(b.provider.max_price,{prompt:0,completion:0,request:0});assert.equal(b.provider.data_collection,"deny");assert.equal(b.messages.length,2);assert.equal(b.messages[1].content,"Hello");assert.equal(o.redirect,"error");return {ok:true,json:async()=>({choices:[{message:{content:"OK"}}],usage:{cost:0}})}}});assert.equal(result.answer,"OK")});
test("rate limit does not retry and nonzero cost response rejected",async()=>{let calls=0;await assert.rejects(freeChat({apiKey:"mock",question:"Test",fetcher:async()=>{calls++;return {ok:false,status:429}}}),/rate limit/);assert.equal(calls,1);await assert.rejects(freeChat({apiKey:"mock",question:"Test",fetcher:async()=>({ok:true,json:async()=>({usage:{cost:1},choices:[{message:{content:"OK"}}]})})}),/nonzero/)});
test("rate-limit metadata survives HTTP and in-band errors without leaking error text",async()=>{
 for(const status of [200,429]){
  let calls=0;
  const fetcher=async()=>{
   calls++;
   return Response.json({error:{code:"429",message:"private upstream body"}},{status,headers:{"retry-after":"124"}});
  };
  await assert.rejects(freeChat({apiKey:"mock",question:"Test",fetcher}),error=>{
   assert.equal(error.status,429);
   assert.equal(error.providerStatus,429);
   assert.equal(error.retryAfterMs,124000);
   assert.doesNotMatch(error.message,/private/);
   return true;
  });
  assert.equal(calls,1);
 }
});

test("authorization and billing denials preserve classification without raw provider diagnostics",async()=>{
 for(const status of [401,402,403]){
  const fetcher=async()=>Response.json({error:{message:"sensitive credentials"}},{status});
  await assert.rejects(freeChat({apiKey:"mock",question:"Test",fetcher}),error=>{
   assert.equal(error.status,502);
   assert.equal(error.providerStatus,status);
   assert.doesNotMatch(error.message,/sensitive/);
   return true;
  });
 }
});

test("responses reject oversized streams, malformed data and failed partial output",async()=>{
 const examples=[new Response("X".repeat(512*1024+1)),new Response("null"),new Response("broken"),
  Response.json({choices:[{finish_reason:"error",message:{content:"incomplete"}}]}),
  Response.json({choices:[{message:{content:"untrusted"}}],usage:{cost:false}})];
 for(const response of examples){
  await assert.rejects(freeChat({apiKey:"mock",question:"Test",fetcher:async()=>response}),{status:502});
 }
});

test("pre-cancelled requests never send a question, late cancellation suppresses answers",async()=>{
 const c=new AbortController();
 let calls=0;
 const fetcher=async(_url,opts)=>{
  calls++;
  c.abort(new Error("personal detail"));
  assert.equal(opts.signal.aborted,true);
  return Response.json({choices:[{message:{content:"late"}}]});
 };
 for(let i=0;i<2;i++)await assert.rejects(freeChat({apiKey:"mock",question:"Test",fetcher,signal:c.signal}),{status:499,message:"Free backup cancelled."});
 assert.equal(calls,1);
});

test("real streamed JSON response accepts a zero-cost answer and sanitized model name",async()=>{
 const fetcher=async()=>Response.json({model:"example.org/regular:free",usage:{cost:"0.000"},choices:[{message:{content:"answer"}}]});
 const result=await freeChat({apiKey:"mock",question:"Test",fetcher});
 assert.equal(result.answer,"answer");
 assert.equal(result.model,"example.org/regular:free");
});
