import test from "node:test";
import assert from "node:assert/strict";
import {connectionHints} from "./connection-check.mjs";
import {groqModels} from "./groq.mjs";
import {createGmail} from "./world.mjs";
test("configuration hints expose only codes",()=>{
 const env={ENABLE_GMAIL:"true",GMAIL_CLIENT_ID:"private",GMAIL_CLIENT_SECRET:"private",ENABLE_BANK:"true",ENABLE_CREDIT:"true"};
 assert.deepEqual(connectionHints(env),{gmail:"redirect",bank:"credentials",groq:"disabled",calendar:"disabled",credit:"credentials"});
 assert.equal(connectionHints({...env,ENABLE_GOOGLE_CONSENT:"true",BACKEND_ORIGIN:"https://example.org"}).gmail,"consent");
});
test("discovery retries a transient provider once and does not retry bad keys",async()=>{
 let n=0;
 const result=await groqModels({apiKey:"test",fetcher:async()=>++n===1?new Response(null,{status:503}):Response.json({data:[{id:"openai/gpt-oss-20b"}]})});
 assert.equal(n,2);assert.equal(result.models.length,1);
 await assert.rejects(groqModels({apiKey:"test",fetcher:async()=>{n++;return new Response(null,{status:401})}}),e=>e.providerStatus===401);
 assert.equal(n,3);
});
test("Gmail refreshes a rejected read once",async()=>{
 let tokens=0;
 const mail=createGmail({ENABLE_GMAIL:"true",GMAIL_CLIENT_ID:"id",GMAIL_CLIENT_SECRET:"sec",GMAIL_REFRESH_TOKEN:"ref"},async url=>url.includes("oauth2")?Response.json({access_token:String(++tokens)}):tokens===1?new Response(null,{status:401}):Response.json({messagesTotal:0}));
 assert.equal((await mail.check()).authorized,true);assert.equal(tokens,2);
});
