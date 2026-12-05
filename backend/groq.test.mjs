import test from "node:test";
import assert from "node:assert/strict";
import {groqChat} from "./groq.mjs";
const messages=[{role:"user",content:"Hello"}];
test("Groq sends only explicit messages and returns only answer",async()=>{let seen;const out=await groqChat({apiKey:"test-only",messages,fetcher:async(url,opts)=>{seen={url,opts};return {ok:true,json:async()=>({choices:[{message:{content:"Hello!",reasoning:"not for display"}}]})}}});assert.deepEqual(out,{answer:"Hello!",sources:[]});assert.equal(seen.url,"https://api.groq.com/openai/v1/chat/completions");assert.deepEqual(JSON.parse(seen.opts.body).messages,messages);assert.equal(seen.opts.redirect,"error")});
test("Groq rejects rate limits without provider fallback",async()=>{await assert.rejects(groqChat({apiKey:"test-only",messages,fetcher:async()=>({ok:false,status:429})}),e=>e.status===429)});
test("Groq rejects missing keys and unknown models before network",async()=>{const fetcher=()=>{throw Error("unexpected network")};await assert.rejects(groqChat({messages,fetcher}),e=>e.status===503);await assert.rejects(groqChat({apiKey:"test-only",messages,model:"other",fetcher}),e=>e.status===503)});
test("Groq rejects empty content",async()=>{await assert.rejects(groqChat({apiKey:"test-only",messages,fetcher:async()=>({ok:true,json:async()=>({choices:[]})})}),e=>e.status===502)});
