import test from 'node:test';
import assert from 'node:assert/strict';
import {calendarRecord,calendarInsert} from './cloud.mjs';

const day={id:'one',title:'Travel',start:'2028-02-29',end:'2028-03-02',allDay:true};
test('all-day writes and reads preserve local dates and exclusive end',()=>{
 const event=calendarInsert(day);
 assert.deepEqual(event.start,{date:day.start});
 assert.deepEqual(event.end,{date:day.end});
 const row=calendarRecord({...event,transparency:'transparent'});
 assert.equal(row.free,true);
 assert.equal(row.allDay,true);
 assert.equal(row.start,day.start);
 assert.equal(row.end,day.end);
 assert.equal(calendarRecord({...event,status:'cancelled'}),null);
});
test('reject invalid calendar boundaries and mismatched types',()=>{
 for (const patch of [{start:'2027-02-29'},{start:day.end},{end:'2028-05-01'},{allDay:false},{end:'2028-03-02T00:00:00Z'}])
   assert.throws(()=>calendarInsert({...day,...patch}));
 assert.equal(calendarRecord({id:'a',start:{date:'2027-02-29'},end:{date:'2027-03-02'}}),null);
});
test('timed events preserve the supplied time zone offset',()=>{
 const timed={...day,allDay:false,start:'2028-03-12T01:30:00-08:00',end:'2028-03-12T03:30:00-07:00'};
 const row=calendarRecord(calendarInsert(timed));
 assert.equal(row.start,timed.start);
 assert.equal(Date.parse(row.end)-Date.parse(row.start),3600000);
});
