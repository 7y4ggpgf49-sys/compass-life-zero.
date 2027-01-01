import test from "node:test";
import assert from "node:assert/strict";
import {calendarRecord,configureCalendar,extraRoute} from "./cloud.mjs";

const origin=Math.floor(Date.now()/1000)*1000;
const day=offset=>new Date(origin+offset*3600000).toISOString();
const event={id:"owned1",etag:'"123"',organizer:{self:true},start:{dateTime:day(2)},end:{dateTime:day(3)}};
const move={confirm:"MOVE",id:event.id,tag:event.etag,start:day(4),end:day(5)};
test("move eligibility excludes shared and special calendar events",()=>{
 assert.equal(calendarRecord(event).moveTag,event.etag);
 for(const patch of [{attendees:[{}]},{organizer:{}},{locked:true},{eventType:"birthday"},{recurringEventId:"a"},{attendeesOmitted:true},{transparency:"transparent"}])
   assert.equal(calendarRecord({...event,...patch}).moveTag,undefined);
});
test("calendar move checks ownership, duration, conflicts and entity tag before publishing",async t=>{
 configureCalendar({ENABLE_CALENDAR:"true",ENABLE_CALENDAR_WRITE:"true",GOOGLE_CALENDAR_ID:"primary",GOOGLE_CLIENT_ID:"test",GOOGLE_CLIENT_SECRET:"test",GOOGLE_REFRESH_TOKEN:"test"});
 const saved=global.fetch;
 t.after(()=>{global.fetch=saved;configureCalendar(process.env)});
 let items=[],writes=0,code=200;
 global.fetch=async(url,opts)=>{
   if(url.includes("oauth2."))return Response.json({access_token:"fake"});
   if(opts.method==="PATCH"){
     writes++;
     assert.equal(opts.headers["If-Match"],move.tag);
     return Response.json({...event,...JSON.parse(opts.body)},{status:code});
   }
   return Response.json(url.includes("?")?{items}:event);
 };
 const run=body=>extraRoute("/calendar/move",body);
 for(const patch of [{confirm:null},{id:"../unsafe"},{tag:'"other"'},{end:day(7)}])
    await assert.rejects(run({...move,...patch}));
 items=[{id:"occupied"}];
 await assert.rejects(run(move),{status:409});
 assert.equal(writes,0);
 items=[{id:"free",transparency:"transparent"}];
 code=412;
 await assert.rejects(run(move),{status:409});
 code=200;
 assert.deepEqual(await run(move),{id:event.id,moved:true});
});

test("delete requires exact confirmation, an unchanged owned future event and provider acknowledgement",async t=>{
 configureCalendar({ENABLE_CALENDAR:"true",ENABLE_CALENDAR_WRITE:"true",GOOGLE_CALENDAR_ID:"primary",GOOGLE_CLIENT_ID:"test",GOOGLE_CLIENT_SECRET:"test",GOOGLE_REFRESH_TOKEN:"test"});
 const saved=global.fetch;
 t.after(()=>{global.fetch=saved;configureCalendar(process.env)});
 let current=event,writes=0,code=412;
 global.fetch=async(url,opts)=>{
  if(url.includes("oauth2."))return Response.json({access_token:"fake"});
  if(opts.method==="DELETE"){writes++;assert.equal(opts.headers["If-Match"],event.etag);return new Response(null,{status:code})}
  return Response.json(current);
 };
 const run=patch=>extraRoute("/calendar/delete",{id:event.id,start:event.start.dateTime,end:event.end.dateTime,title:"Busy",tag:event.etag,confirm:"DELETE OWN EVENT",...patch});
 for(const patch of [{confirm:""},{id:"../"},{title:"other"},{tag:"changed"}])await assert.rejects(run(patch));
 current={...event,attendees:[{}]};await assert.rejects(run({}));
 assert.equal(writes,0);current=event;
 await assert.rejects(run({}),{status:409});
 code=204;
 assert.deepEqual(await run({}),{id:event.id,deleted:true});
 assert.equal(writes,2);
});
