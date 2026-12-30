import test from "node:test";
import assert from "node:assert/strict";
import {googleAccess} from "./google-access.mjs";
import {createGmail} from "./world.mjs";
import {configureCalendar,extraRoute} from "./cloud.mjs";
import {syncItem,assertUnchanged,validBankMode} from "./bank-sync.mjs";

test("one exchange per grant; expiry, stale invalidation and malformed tokens",async()=>{
 let n=0,now=0;
 const session=googleAccess(async()=>({access_token:"fixture"+ ++n,expires_in:120}),()=>now);
 assert.deepEqual(await Promise.all([session.token(),session.token()]),["fixture1","fixture1"]);
 now=65000;
 assert.equal(await session.token(),"fixture2");
 session.invalidate("fixture1");
 assert.equal(await session.token(),"fixture2");
 for(const value of [{},{access_token:" "},{access_token:"test",expires_in:-1}])
  await assert.rejects(googleAccess(async()=>value).token(),{status:502});
});

const mail={ENABLE_GMAIL:"true",GMAIL_CLIENT_ID:"fixture",GMAIL_CLIENT_SECRET:"fixture",GMAIL_REFRESH_TOKEN:"fixture"};
test("concurrent Gmail readers recover once after a 401 and verify profile shape",async()=>{
 let n=0,invalid=false;
 const gmail=createGmail(mail,async(url,opts)=>{
  if(url.includes("oauth2."))return Response.json({access_token:"fixture"+ ++n});
  assert.equal(opts.method,"GET");
  if(opts.headers.Authorization==="Bearer fixture1")return new Response(null,{status:401});
  return Response.json(invalid?{}:{messagesTotal:0});
 });
 for(const result of await Promise.all([gmail.check(),gmail.check()]))assert.equal(result.authorized,true);
 assert.equal(n,2);
 invalid=true;
 await assert.rejects(gmail.check(),{status:502});
});
test("a rejected refresh or a 429 never causes an unbounded provider retry",async()=>{
 for(const code of [401,429]){
  let calls=0;
  const gmail=createGmail(mail,async()=>{calls++;return new Response(null,{status:code})});
  await assert.rejects(gmail.check(),{providerStatus:code});
  assert.equal(calls,1);
 }
});

test("Calendar retries a safe read once, does not replace cached events on malformed refresh",async t=>{
 const previous=global.fetch;
 t.after(()=>{global.fetch=previous;configureCalendar({})});
 configureCalendar({ENABLE_CALENDAR:"true",GOOGLE_CALENDAR_ID:"primary",GOOGLE_CLIENT_ID:"fixture",GOOGLE_CLIENT_SECRET:"fixture",GOOGLE_REFRESH_TOKEN:"fixture"});
 let n=0,invalid=false;
 global.fetch=async(url,opts)=>{
  if(url.includes("oauth2."))return Response.json({access_token:"fixture"+ ++n});
  if(opts.headers.Authorization==="Bearer fixture1")return new Response(null,{status:401});
  return Response.json(invalid?{}:{items:[{id:"fixture",start:{date:"2026-12-01"},end:{date:"2026-12-02"}}]});
 };
 const options={includeAllDay:true};
 const snapshot=await extraRoute("/calendar/refresh",options);
 assert.equal(snapshot.events.length,1);
 assert.equal(n,2);
 invalid=true;
 await assert.rejects(extraRoute("/calendar/check",{}),{status:502});
 await assert.rejects(extraRoute("/calendar/refresh",options),{status:502});
 assert.deepEqual(await extraRoute("/calendar/records",options),snapshot);
});

const item={id:"item",token:"access-sandbox-fixture",cursor:"start",transactions:[{id:"p",pending:true}]};
const row={transaction_id:"f",pending_transaction_id:"p",date:"2026-12-01",pending:false,amount:12};
const page={added:[row],modified:[],removed:[],next_cursor:"next",has_more:false};
test("staged, idempotent pending to posted reconciliation preserves input",async()=>{
 const updated=await syncItem(item,async()=>page);
 assert.deepEqual(updated.transactions.map(t=>t.id),["f"]);
 assert.equal(updated.cursor,"next");
 assert.deepEqual(await syncItem(updated,async()=>page),updated);
 assert.deepEqual(item.transactions,[{id:"p",pending:true}]);
});
test("invalid or cycling transaction pages cannot advance the stored checkpoint",async()=>{
 for(const invalid of [{}, {...page,added:[{...row,amount:null}]},{...page,removed:[{}]},
   {...page,has_more:true,next_cursor:"start"},{...page,added:[{...row,date:"2026-02-31"}]}]){
  await assert.rejects(syncItem(item,async()=>invalid),{status:502});
  assert.equal(item.cursor,"start");
 }
});
test("a pagination mutation discards staged changes before one restart",async()=>{
 const cursors=[];
 const updated=await syncItem(item,async({cursor})=>{
  cursors.push(cursor);
  if(cursors.length===1)return {...page,has_more:true};
  if(cursors.length===2)throw Object.assign(Error(),{providerCode:"TRANSACTIONS_SYNC_MUTATION_DURING_PAGINATION"});
  return {...page,added:[],next_cursor:"recovered"};
 });
 assert.deepEqual(cursors,["start","next","start"]);
 assert.deepEqual(updated.transactions,item.transactions);
 assert.equal(updated.cursor,"recovered");
});
test("legacy environment detection and concurrent account revision protection",()=>{
 assert.ok(validBankMode(item,"sandbox"));
 assert.ok(!validBankMode({...item,mode:"production"},"production"));
 assert.ok(!validBankMode({...item,token:"unknown"},"production"));
 for(const change of [[],[{...item,token:"changed"}],[{...item,cursor:"changed"}]])
  assert.throws(()=>assertUnchanged([item],change),{status:409});
});
