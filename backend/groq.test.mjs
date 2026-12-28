import test from "node:test";
import assert from "node:assert/strict";
import {groqChat,normalizeMessages} from "./groq.mjs";
const messages=[{role:"user",content:"Hello"}];
test("Groq sends only explicit messages and returns only answer",async()=>{let seen;const out=await groqChat({apiKey:"test-only",messages,fetcher:async(url,opts)=>{seen={url,opts};return {ok:true,json:async()=>({choices:[{message:{content:"Hello!",reasoning:"not for display"}}]})}}});assert.deepEqual(out,{answer:"Hello!",sources:[]});assert.equal(seen.url,"https://api.groq.com/openai/v1/chat/completions");assert.deepEqual(JSON.parse(seen.opts.body).messages,messages);assert.equal(seen.opts.redirect,"error")});
test("Groq rejects rate limits without provider fallback",async()=>{await assert.rejects(groqChat({apiKey:"test-only",messages,fetcher:async()=>({ok:false,status:429})}),e=>e.status===429)});
test("Groq rejects missing keys and unknown models before network",async()=>{const fetcher=()=>{throw Error("unexpected network")};await assert.rejects(groqChat({messages,fetcher}),e=>e.status===503);await assert.rejects(groqChat({apiKey:"test-only",messages,model:"other",fetcher}),e=>e.status===503)});
test("Groq rejects empty content",async()=>{await assert.rejects(groqChat({apiKey:"test-only",messages,fetcher:async()=>({ok:true,json:async()=>({choices:[]})})}),e=>e.status===502)});

test("transient Groq failure retries once and charges retry quota",async()=>{let attempts=0,retries=0,states=[];const a=await groqChat({apiKey:"test",messages,onRetry:async()=>{retries++},onStatus:x=>states.push(x),fetcher:async()=>++attempts===1?{ok:false,status:503}:{ok:true,json:async()=>({choices:[{message:{content:"OK"}}]})}});assert.equal(a.answer,"OK");assert.equal(attempts,2);assert.equal(retries,1);assert.equal(states.at(-1).state,"ok")});
test("400 with context retries only current question; 429 never retries",async()=>{const seen=[];let count=0;await groqChat({apiKey:"test",messages:[{role:"system",content:"system"},{role:"user",content:"old"},{role:"assistant",content:"reply"},{role:"user",content:"new"}],fetcher:async(u,o)=>{seen.push(JSON.parse(o.body).messages);return ++count===1?{ok:false,status:400}:{ok:true,json:async()=>({choices:[{message:{content:"OK"}}]})}}});assert.equal(seen[1].length,2);assert.equal(seen[1].at(-1).content,"new");let attempts=0;await assert.rejects(groqChat({apiKey:"test",messages,fetcher:async()=>{attempts++;return {ok:false,status:429}}}));assert.equal(attempts,1)});
test("normalization drops leading assistant and combines duplicate roles",()=>{assert.deepEqual(normalizeMessages([{role:"assistant",content:"orphan"},{role:"user",content:"first"},{role:"user",content:"second"}]),[{role:"user",content:"first\nsecond"}])});

test("malformed JSON retries once and consumes the retry allowance",async()=>{let attempts=0,retries=0,states=[];const result=await groqChat({apiKey:"test",messages,onRetry:async()=>{retries++},onStatus:x=>states.push(x),fetcher:async()=>++attempts===1?{ok:true,status:200,json:async()=>{throw Error("invalid JSON")}}:{ok:true,json:async()=>({choices:[{message:{content:"Recovered"}}]})}});assert.equal(result.answer,"Recovered");assert.equal(attempts,2);assert.equal(retries,1);assert.equal(states[0].state,"invalid-response")});
test("null responses fail cleanly and invalid input does not reach the network",async()=>{let calls=0;await assert.rejects(groqChat({apiKey:"test",messages:null,fetcher:async()=>{calls++}}),e=>e.status===400);assert.equal(calls,0);await assert.rejects(groqChat({apiKey:"test",messages,fetcher:async()=>{calls++;return {ok:true,json:async()=>null}}}),e=>e.status===502);assert.equal(calls,2)});

import {groqModels} from "./groq.mjs";
test("Groq discovery filters inactive, duplicate and unsupported models", async () => {
 const result=await groqModels({apiKey:"test",fetcher:async (url,options)=>{
  assert.equal(url,"https://api.groq.com/openai/v1/models");
  assert.equal(options.headers.Authorization,"Bearer test");
  assert.equal(options.redirect,"error");
  return Response.json({data:[{id:"openai/gpt-oss-20b",active:false},{id:"audio"},{id:"openai/gpt-oss-120b"},{id:"openai/gpt-oss-120b"}]});
 }});
 assert.deepEqual(result.models,["openai/gpt-oss-120b"]);
});
test("Groq discovery reports throttling and rejects malformed lists",async()=>{
 for(const [response,status] of [[new Response(null,{status:429}),429],[Response.json({}),502],[new Response("invalid"),502]]){
  await assert.rejects(groqModels({apiKey:"test",fetcher:async()=>response}),error=>error.status===status);
 }
});

test("Groq streams split UTF-8 without exposing reasoning", async () => {
 const frames = 'data: {"choices":[{"delta":{"reasoning":"hidden","content":"Café"}}]}\r\n\r\ndata: [DONE]\n\n';
 const wire = new TextEncoder().encode(frames);
 const chunks = [];
 const result = await groqChat({apiKey:"test", messages, onDelta: text=>chunks.push(text),
  fetcher:async (_,request)=>{
   assert.equal(JSON.parse(request.body).stream,true);
   return new Response(new ReadableStream({start(controller){
    for(const byte of wire) controller.enqueue(Uint8Array.of(byte));
    controller.close();
   }}));
  }});
 assert.deepEqual(chunks,["Café"]);
 assert.equal(result.answer,"Café");
});
test("Groq falls back to JSON only before the first visible token", async () => {
 const modes=[];
 const result=await groqChat({apiKey:"test",messages,onDelta:()=>assert.fail("no partial response expected"),
  fetcher:async (_,request)=>{
   const mode=JSON.parse(request.body).stream;
   modes.push(mode);
   return mode?new Response("data: malformed\n"):Response.json({choices:[{message:{content:"Recovered"}}]});
  }});
 assert.deepEqual(modes,[true,false]);
 assert.equal(result.answer,"Recovered");
 let tries=0;
 await assert.rejects(groqChat({apiKey:"test",messages,onDelta:()=>{},
  fetcher:async()=>{tries++;return new Response('data: {"choices":[{"delta":{"content":"partial"}}]}\n')}}),/interrupted/);
 assert.equal(tries,1);
});
