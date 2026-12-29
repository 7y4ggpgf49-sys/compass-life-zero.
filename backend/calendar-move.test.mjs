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
