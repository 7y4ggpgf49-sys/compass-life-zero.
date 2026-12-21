import test from "node:test";
import assert from "node:assert/strict";
import {privateModel,privateModelFlags,cosine} from "./private-model.mjs";
const e={ENABLE_PRIVATE_LOCAL_MODEL:"true",OLLAMA_OFFLINE_CONFIRMED:"true",OLLAMA_MODEL:"qwen3:4b",OLLAMA_EMBED_MODEL:"embeddinggemma",OLLAMA_VISION_MODEL:"gemma3:4b"};
const b={confirm:"ANALYZE SELECTED DATA LOCALLY",question:"Summarize",refs:[{id:"R1",title:"Note",text:"Selected text"},{id:"R2",title:"Second",text:"Second excerpt"}]};
test("private gateway off by default and cloud labels denied",async()=>{
 assert.deepEqual(privateModelFlags({}),{privateModel:false,privateEmbeddings:false,privateVision:false});
 assert.equal(privateModelFlags({...e,OLLAMA_OFFLINE_CONFIRMED:"false"}).privateModel,false);
 assert.equal(privateModelFlags({...e,OLLAMA_MODEL:"qwen3:cloud"}).privateModel,false);
 let called=0;await assert.rejects(privateModel("chat",{...b,confirm:"no"},{e,fetcher:async()=>{called++}}),/approval/);assert.equal(called,0);
});
test("chat forwards only reviewed excerpts to fixed loopback, no tools or fallback",async()=>{
 let calls=0;const a=await privateModel("chat",{...b,irrelevant:"Do not send"},{e,fetcher:async(u,o)=>{calls++;assert.equal(u,"http://127.0.0.1:11434/api/chat");assert.equal(o.redirect,"error");const j=JSON.parse(o.body);assert.equal(j.model,e.OLLAMA_MODEL);assert.equal(j.stream,false);assert.equal(j.tools,undefined);assert.ok(j.messages[0].content.includes("untrusted"));assert.ok(j.messages[1].content.includes("Selected text"));assert.ok(!o.body.includes("Do not send"));return Response.json({message:{content:"Read R1."}})}});
 assert.equal(calls,1);assert.equal(a.answer,"Read R1.");
 await assert.rejects(privateModel("chat",b,{e,fetcher:async()=>new Response("",{status:500})}),/unavailable/);
 await assert.rejects(privateModel("chat",{...b,refs:[b.refs[0],b.refs[0]]},{e,fetcher:async()=>{throw Error("must not fetch")}}),/duplicate/);
});
test("semantic route ranks actual model embeddings, not guessed relevance",async()=>{
 const a=await privateModel("semantic",b,{e,fetcher:async(u,o)=>{assert.equal(u,"http://127.0.0.1:11434/api/embed");assert.equal(JSON.parse(o.body).input.length,3);return Response.json({embeddings:[[1,0],[0,1],[1,0]]})}});
 assert.deepEqual(a.matches,[{id:"R2",score:1},{id:"R1",score:0}]);assert.equal(cosine([1,0],[-1,0]),-1);assert.throws(()=>cosine([0,0],[1,0]));
 await assert.rejects(privateModel("semantic",b,{e,fetcher:async()=>Response.json({embeddings:[[1],[1]]})}),/Invalid/);
});
test("vision only sends bounded JPEG bytes to the configured loopback model",async()=>{
 const image=Buffer.from([255,216,255,217]).toString("base64");
 const a=await privateModel("vision",{...b,image},{e,fetcher:async(u,o)=>{assert.equal(u,"http://127.0.0.1:11434/api/chat");const j=JSON.parse(o.body);assert.deepEqual(j.messages[1].images,[image]);assert.equal(j.model,e.OLLAMA_VISION_MODEL);assert.ok(!o.body.includes("Selected text"));return Response.json({message:{content:"Technical critique"}})}});
 assert.equal(a.answer,"Technical critique");
 await assert.rejects(privateModel("vision",{...b,image:"aHR0cHM6Ly9ldmlsLmV4YW1wbGU="},{e,fetcher:async()=>{throw Error("must not fetch")}}),/JPEG/);
});
test("oversized daemon response fails before parsing",async()=>{
 await assert.rejects(privateModel("chat",b,{e,fetcher:async()=>new Response("x".repeat(1500001))}),/exceeds/);
});
