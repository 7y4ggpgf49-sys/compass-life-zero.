import test from "node:test";
import assert from "node:assert/strict";
import {publicNews} from "./news.mjs";
test("public news uses fixed GDELT endpoint, bounds results and filters unsafe links",async()=>{
 const a=await publicNews("sample public topic",async(url,opts)=>{const u=new URL(url);assert.equal(u.origin,"https://api.gdeltproject.org");assert.equal(u.searchParams.get("query"),'"sample public topic"');assert.equal(opts.redirect,"error");return new Response(JSON.stringify({articles:[{url:"https://example.com/story",title:"Example",seendate:"20261206T160000Z"},{url:"javascript:alert(1)",title:"bad"},{url:"https://name:password@example.com",title:"bad"},{url:"https://example.com/story",title:"Duplicate"}]}))});
 assert.equal(a.articles.length,1);assert.equal(a.articles[0].domain,"example.com");assert.equal(a.source,"GDELT");
});
test("reject unsupported query and rate limit without retry",async()=>{let calls=0;await assert.rejects(publicNews("domain:example.com",async()=>{calls++}));assert.equal(calls,0);await assert.rejects(publicNews("sample",async()=>{calls++;return new Response("",{status:429})}),/429/);assert.equal(calls,1)});
test("bound response size and reject invalid JSON",async()=>{await assert.rejects(publicNews("sample",async()=>new Response("a".repeat(500001))),/size limit/);await assert.rejects(publicNews("sample",async()=>new Response("not json")),/valid JSON/)});
