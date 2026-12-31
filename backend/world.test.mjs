import test from "node:test";
import assert from "node:assert/strict";
import {providerFlags,publicSearch,scholarlySearch,mailFields,mailRaw,mailFingerprint,plainPart,createGmail} from "./world.mjs";
const json=a=>({ok:true,json:async()=>a});
const fixture={to:"recipient@example.com",subject:"Test message",body:"Hello from Compass."};
test("external providers off by default",()=>{assert.deepEqual(providerFlags({}),{publicResearch:false,webSearch:false,gmail:false,gmailSend:false});assert.equal(providerFlags({ENABLE_GMAIL_SEND:"true"}).gmailSend,false)});
test("Wikipedia search uses fixed host, bounded results and source URLs",async()=>{let seen;const a=await publicSearch("a public topic",{e:{ENABLE_PUBLIC_RESEARCH:"true"},fetcher:async(u,o)=>{seen={u,o};return json({pages:[{key:"A_topic",title:"A topic",excerpt:"<b>Excerpt</b>"}]})}});assert.match(seen.u,/^https:\/\/en\.wikipedia\.org\/w\/rest\.php\/v1\/search\/page\?/);assert.equal(seen.o.redirect,"error");assert.match(a.answer,/Excerpt/);assert.deepEqual(a.sources,[{title:"A topic",url:"https://en.wikipedia.org/wiki/A_topic"}]);await assert.rejects(publicSearch("x",{e:{}}),e=>e.status===503)});
test("optional Brave results discard unsafe links and never fall back to paid automatically",async()=>{const a=await publicSearch("topic",{e:{ENABLE_BRAVE_SEARCH:"true",BRAVE_SEARCH_API_KEY:"test"},fetcher:async(u,o)=>{assert.match(u,/^https:\/\/api\.search\.brave\.com\//);assert.equal(o.headers["X-Subscription-Token"],"test");return json({web:{results:[{title:"Safe",url:"https://example.com",description:"Snippet"},{title:"Unsafe",url:"javascript:alert(1)"}]}})}});assert.equal(a.sources.length,1);assert.equal(a.sources[0].title,"Safe")});
test("email MIME encoding and header injection prevention",()=>{const raw=Buffer.from(mailRaw(fixture),"base64url").toString();assert.match(raw,/To: recipient@example\.com\r\nSubject: =\?UTF-8\?B\?/);assert.ok(raw.includes(Buffer.from(fixture.body).toString("base64")));assert.equal(mailFingerprint(fixture),mailFingerprint({...fixture,confirm:true}));assert.throws(()=>mailFields({...fixture,to:"a@example.com\r\nBcc: b@example.com"}));assert.throws(()=>mailFields({...fixture,subject:"a\r\nBcc: b@example.com"}))});
test("Gmail text extraction does not execute HTML or load attachments",()=>{assert.equal(plainPart({parts:[{mimeType:"text/html",body:{data:Buffer.from("<script>evil</script>").toString("base64url")}},{mimeType:"text/plain",body:{data:Buffer.from("Plain message").toString("base64url")}}]}),"Plain message");assert.equal(plainPart({mimeType:"text/html",body:{data:"bad"}}),"")});
test("Gmail read and exact send require separate config flags",async()=>{const e={ENABLE_GMAIL:"true",GMAIL_CLIENT_ID:"test",GMAIL_CLIENT_SECRET:"test",GMAIL_REFRESH_TOKEN:"test"};const calls=[];const fetcher=async(u,o)=>{calls.push(u);if(u==="https://oauth2.googleapis.com/token")return json({access_token:"test-access",expires_in:3600});if(u.includes("messages?"))return json({messages:[{id:"abc"}]});if(u.includes("messages/abc"))return json({id:"abc",payload:{headers:[{name:"Subject",value:"Test"}]},snippet:"Hi"});if(u.endsWith("messages/send"))return json({id:"sent"});throw Error("Unexpected URL")};const g=createGmail(e,fetcher);assert.equal((await g.inbox())[0].subject,"Test");await assert.rejects(g.send(fixture),e=>e.status===503);assert.ok(!calls.some(u=>u.endsWith("/send")));assert.deepEqual(await createGmail({...e,ENABLE_GMAIL_SEND:"true"},fetcher).send(fixture),{id:"sent",sent:true})});

test("Crossref research returns DOI links and labels metadata limitations",async()=>{const a=await scholarlySearch("boxing",{fetcher:async(u,o)=>{assert.match(u,/^https:\/\/api\.crossref\.org\/works\?/);assert.equal(o.redirect,"error");return json({message:{items:[{DOI:"10.1234/test",title:["Test article"],"container-title":["Journal"],published:{"date-parts":[[2024]]}}]}})}});assert.equal(a.sources[0].url,"https://doi.org/10.1234/test");assert.match(a.answer,/not full-text/)});
test("Gmail authorization check only requests metadata",async()=>{const g=createGmail({ENABLE_GMAIL:"true",GMAIL_CLIENT_ID:"x",GMAIL_CLIENT_SECRET:"x",GMAIL_REFRESH_TOKEN:"x"},async(u,o)=>{if(u.includes("oauth2.googleapis.com"))return json({access_token:"x"});assert.ok(u.endsWith("profile?fields=messagesTotal"));return json({messagesTotal:2})});assert.deepEqual(await g.check(),{authorized:true,sendConfigured:false})});

test("public research falls back only to explicitly enabled free knowledge provider",async()=>{
 const e={ENABLE_BRAVE_SEARCH:"true",BRAVE_SEARCH_API_KEY:"test",ENABLE_PUBLIC_RESEARCH:"true"},calls=[];
 const a=await publicSearch("topic",{e,fetcher:async u=>{calls.push(u);if(u.includes("brave.com"))return {ok:false,status:429};return json({pages:[{key:"Topic",title:"Topic",excerpt:"Sample"}]})}});
 assert.equal(calls.length,2);assert.equal(a.fallback,true);assert.equal(a.provider,"Wikipedia knowledge search");assert.match(a.answer,/not independently verified/);
 await assert.rejects(publicSearch("topic",{e:{...e,ENABLE_PUBLIC_RESEARCH:"false"},fetcher:async()=>({ok:false,status:429})}),e=>e.status===429);
});
test("public research deduplicates sources and rejects credential-bearing URLs",async()=>{
 const a=await publicSearch("topic",{e:{ENABLE_BRAVE_SEARCH:"true",BRAVE_SEARCH_API_KEY:"test"},fetcher:async()=>json({web:{results:[{title:"Safe",url:"https://example.com/"},{title:"Repeat",url:"https://example.com/"},{title:"Credentials",url:"https://name:secret@example.com/"}]}})});
 assert.equal(a.sources.length,1);assert.equal(a.sources[0].title,"Safe");assert.equal(a.fallback,false);
});
test("Gmail reply tracking limits metadata lookups and preserves order",async()=>{
 const env={ENABLE_GMAIL:"true",GMAIL_CLIENT_ID:"test",GMAIL_CLIENT_SECRET:"test",GMAIL_REFRESH_TOKEN:"test"};
 const g=createGmail(env,async u=>{
  if(u.includes("oauth2.googleapis.com"))return json({access_token:"test",expires_in:3600});
  if(u.includes("messages?")){assert.ok(u.endsWith("maxResults=10"));return json({messages:Array.from({length:15},(_,i)=>({id:String(i)}))})}
  assert.ok(u.includes("format=metadata"));
  return json({id:u.match(/messages\/(\d+)/)[1]});
 });
 await assert.rejects(g.inbox(99));
 assert.deepEqual((await g.inbox(10)).map(x=>x.id),Array.from({length:10},(_,i)=>String(i)));
});

test("explicit external refusals never pass the topic on to another search provider",async()=>{
 const e={ENABLE_BRAVE_SEARCH:"true",ENABLE_PUBLIC_RESEARCH:"true",BRAVE_SEARCH_API_KEY:"fixture"};
 for(const response of [{ok:false,status:403},json({error:{code:"402"}}),json({error:"refusal"})]){
  let calls=0;
  await assert.rejects(publicSearch("public topic",{e,fetcher:async()=>{calls++;return response}}));
  assert.equal(calls,1);
 }
});
test("corrupt source lists cannot become false knowledge monitor changes",async()=>{
 const e={ENABLE_PUBLIC_RESEARCH:"true"};
 for(const malformed of [{},{pages:[null]},{pages:[{title:"Title"}]},{pages:[{key:"Key",title:" "}]}])
  await assert.rejects(publicSearch("public topic",{e,fetcher:async()=>json(malformed)}),{status:502});
});
