import {googleAccess} from "./google-access.mjs";
import {createHash} from "node:crypto";
import pg from "pg";
const {Pool}=pg;
const E=process.env;
const error=(message,status=400)=>Object.assign(Error(message),{status});
const flag=k=>E[k]==="true";
export const cloudEnabled=flag("ENABLE_CLOUD_VAULT")&&!!E.DATABASE_URL&&/^[a-zA-Z0-9_-]{20,100}$/.test(E.CLOUD_VAULT_ID||"");
export let calendarEnabled=false,calendarWritable=false;
let calEnv,epoch=0,access;
export function configureCalendar(env){
 calEnv=env;epoch++;
 access=googleAccess(async()=>{
  const body=new URLSearchParams({client_id:env.GOOGLE_CLIENT_ID,client_secret:env.GOOGLE_CLIENT_SECRET,refresh_token:env.GOOGLE_REFRESH_TOKEN,grant_type:"refresh_token"});
  return (await request("https://oauth2.googleapis.com/token",{method:"POST",body})).json();
 });
 cache={events:[],last:null};refreshing=null;
 calendarEnabled=!!(env.ENABLE_CALENDAR==="true"&&env.GOOGLE_CALENDAR_ID&&env.GOOGLE_CLIENT_ID&&env.GOOGLE_CLIENT_SECRET&&env.GOOGLE_REFRESH_TOKEN);
 calendarWritable=calendarEnabled&&env.ENABLE_CALENDAR_WRITE==="true";
}
function checkEpoch(id){if(id!==epoch)throw error("Calendar account changed. Refresh first.",409)}
const pool=cloudEnabled?new Pool({connectionString:E.DATABASE_URL,max:3,connectionTimeoutMillis:5000,statement_timeout:8000,ssl:{rejectUnauthorized:true}}):null;
export function validEnvelope(e){return !!e&&e.v===1&&typeof e.iv==="string"&&/^[A-Za-z0-9+/]{16}$/.test(e.iv)&&typeof e.data==="string"&&e.data.length>=24&&e.data.length<=2000000&&/^[A-Za-z0-9+/]+={0,2}$/.test(e.data)&&e.data.length%4===0&&Object.keys(e).length===3}
function needCloud(){if(!pool)throw error("Cloud vault is not configured",503)}
function revision(n){return Number.isSafeInteger(n)&&n>=0}
async function getVault(){needCloud();const {rows}=await pool.query("SELECT revision, encrypted_blob, updated_at FROM compass_private.vault WHERE vault_id=$1",[E.CLOUD_VAULT_ID]);const a=rows[0];return a?{revision:Number(a.revision),envelope:a.encrypted_blob===null?null:JSON.parse(a.encrypted_blob),updated:a.updated_at}:{revision:0,envelope:null,updated:null}}
async function putVault(b){needCloud();if(!revision(b.expected)||!validEnvelope(b.envelope))throw error("Invalid encrypted snapshot");const p=[E.CLOUD_VAULT_ID,JSON.stringify(b.envelope),b.expected];
 const q=b.expected===0?"INSERT INTO compass_private.vault(vault_id,encrypted_blob,revision) VALUES ($1,$2,1) ON CONFLICT DO NOTHING RETURNING revision,updated_at":"UPDATE compass_private.vault SET encrypted_blob=$2,revision=revision+1,updated_at=now() WHERE vault_id=$1 AND revision=$3 RETURNING revision,updated_at";
 const {rows}=await pool.query(q,b.expected===0?p.slice(0,2):p);if(!rows.length)throw error("Cloud revision changed. Fetch and review before replacing.",409);return {revision:Number(rows[0].revision),updated:rows[0].updated_at}
}
async function deleteVault(b){needCloud();if(!revision(b.expected)||b.expected===0||b.confirm!=="DELETE CLOUD SNAPSHOT")throw error("Deletion confirmation required");const {rows}=await pool.query("UPDATE compass_private.vault SET encrypted_blob=NULL,revision=revision+1,updated_at=now() WHERE vault_id=$1 AND revision=$2 RETURNING revision",[E.CLOUD_VAULT_ID,b.expected]);if(!rows.length)throw error("Cloud revision changed",409);return {deleted:true,revision:Number(rows[0].revision)}}
export const postgresVault=cloudEnabled?{read:getVault,write:(expected,envelope)=>putVault({expected,envelope}),delete:deleteVault}:null;
async function request(url,opts){const grant=access;const r=await fetch(url,{...opts,redirect:"error",signal:AbortSignal.timeout(20000)});if(!r.ok){if(r.status===401&&opts.headers?.Authorization)grant.invalidate(opts.headers.Authorization.slice(7));throw Object.assign(error("Calendar provider rejected request ("+r.status+")",502),{providerStatus:r.status})}return r}
async function googleToken(){
 const id=epoch;
 if(!calendarEnabled)throw error("Google Calendar is not configured",503);
 const token=await access.token();
 checkEpoch(id);
 return token;
}
// Only safe reads may be repeated. Never replay an event write.
async function calendarRead(url,id){
 for(let attempt=0;attempt<2;attempt++){
  checkEpoch(id);
  const token=await googleToken();
  checkEpoch(id);
  try{
   const result=await (await request(url,{headers:{Authorization:"Bearer "+token}})).json();
   checkEpoch(id);
   return result;
  }catch(e){
   checkEpoch(id);
   if(e.providerStatus===401)access.invalidate(token);
   if(attempt||e.providerStatus!==401)throw e;
  }
 }
}
const base=()=> "https://www.googleapis.com/calendar/v3/calendars/"+encodeURIComponent(calEnv.GOOGLE_CALENDAR_ID)+"/events";
function iso(t){return typeof t==="string"&&/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:Z|[+-]\d{2}:\d{2})$/.test(t)&&Number.isFinite(Date.parse(t))}
function validDay(value) {
 if (typeof value !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(value)) return false;
 const instant = Date.parse(value);
 return Number.isFinite(instant) && new Date(instant).toISOString().slice(0,10) === value;
}
export function calendarRecord(e) {
 if (!e || e.status==="cancelled" || typeof e.id!=="string") return null;
 const allDay=validDay(e.start?.date) && validDay(e.end?.date);
 const start=allDay?e.start.date:e.start?.dateTime, end=allDay?e.end.date:e.end?.dateTime;
 if ((!allDay && (!iso(start)||!iso(end))) || Date.parse(end)<=Date.parse(start)) return null;
 return {id:e.id.slice(0,500),title:String(e.summary||"Busy").slice(0,140),start,end,updated:e.updated||null,
   ...(moveTag(e)?{moveTag:moveTag(e)}:{}),...(allDay?{allDay:true}:{}),...(e.transparency==="transparent"?{free:true}:{})};
}
function viewCalendar(result, options) {
 if (options?.includeAllDay===true) return {...result,includesAllDay:true};
 return {...result,events:result.events.filter(event=>!event.allDay)};
}
let cache={events:[],last:null},refreshing=null;
async function refreshCalendar(){if(refreshing)return refreshing;const id=epoch;refreshing=(async()=>{
 const now=Date.now(),p=new URLSearchParams({timeMin:new Date(now-7*86400000).toISOString(),timeMax:new Date(now+90*86400000).toISOString(),singleEvents:"true",showDeleted:"false",maxResults:"250",fields:"nextPageToken,items(id,summary,start,end,status,updated,transparency,etag,organizer(self),attendees(self),attendeesOmitted,recurringEventId,recurrence,eventType,locked)"});
 let rows=[],pages=0;do{checkEpoch(id);const a=await calendarRead(base()+"?"+p,id);
 if(!Array.isArray(a?.items))throw error("Calendar response missing events. Previous cache preserved.",502);
 rows.push(...a.items.map(calendarRecord).filter(Boolean));if(!a.nextPageToken)break;if(++pages>=10)throw error("Calendar result limit exceeded",409);p.set("pageToken",a.nextPageToken)}while(true);
 checkEpoch(id);cache={events:rows,last:new Date().toISOString()};return cache
 })();try{return await refreshing}finally{if(epoch===id)refreshing=null}}
export function calendarInsert(b) {
 if (!b || typeof b.id!=="string" || b.id.length>160 || !b.id || typeof b.title!=="string" ||
     !b.title.trim() || b.title.length>140) throw error("Invalid calendar event");
 const allDay=b.allDay===true;
 const valid=allDay?validDay:iso;
 if (!valid(b.start)||!valid(b.end)) throw error("Invalid calendar dates");
 const length=Date.parse(b.end)-Date.parse(b.start);
 if (length<=0 || length>(allDay?31:1)*86400000) throw error("Invalid calendar duration");
 const kind=allDay?"date":"dateTime";
 return {id:createHash("sha256").update("compass:"+b.id).digest("hex"),summary:b.title.trim(),
   start:{[kind]:b.start},end:{[kind]:b.end},extendedProperties:{private:{compassId:b.id}}};
}
async function publishCalendar(b){if(!calendarWritable)throw error("Calendar write access is disabled",503);const id=epoch,event=calendarInsert(b),token=await googleToken();checkEpoch(id);const url=base()+"?sendUpdates=none";
 const r=await fetch(url,{method:"POST",headers:{Authorization:"Bearer "+token,"Content-Type":"application/json"},body:JSON.stringify(event),redirect:"error",signal:AbortSignal.timeout(20000)});
 if(r.status===409)throw error("An event with this Compass ID already exists. No overwrite performed.",409);if(!r.ok)throw error("Calendar write failed ("+r.status+")",502);
 const a=await r.json();checkEpoch(id);
 if(a?.id!==event.id||a.status==="cancelled")throw error("Calendar creation unconfirmed. Refresh before retrying.",502);
 return {id:a.id,created:true}
}
function moveTag(event) {
 // Never move guest invitations, recurring occurrences, all-day or special events.
 if (event?.organizer?.self !== true || event?.attendees?.length || event?.attendeesOmitted ||
     event.recurringEventId || event.recurrence || event.locked || event.status==="cancelled" ||
     event.transparency==="transparent" || (event.eventType && event.eventType!=="default") ||
     !iso(event.start?.dateTime) || !iso(event.end?.dateTime) ||
     typeof event.etag!=="string" || !/^"[A-Za-z0-9_-]{1,120}"$/.test(event.etag)) return null;
 return event.etag;
}

async function moveCalendar(b) {
 if (!calendarWritable) throw error("Calendar write access is disabled",503);
 const now=Date.now(), account=epoch;
 if (b?.confirm!=="MOVE" || typeof b.id!=="string" || !/^[a-zA-Z0-9_-]{1,500}$/.test(b.id) ||
     !iso(b.start) || !iso(b.end) || typeof b.tag!=="string" || Date.parse(b.start)<=now ||
     Date.parse(b.end)>now+89*86400000 || Date.parse(b.end)<=Date.parse(b.start)) throw error("Review the new time before moving.");
 const token=await googleToken();
 checkEpoch(account);
 const headers={Authorization:"Bearer "+token};
 const target=base()+"/"+encodeURIComponent(b.id);
 const current=await (await request(target,{headers})).json();
 checkEpoch(account);
 const original=calendarRecord(current);
 if (!original || original.id!==b.id || moveTag(current)!==b.tag || Date.parse(original.start)<=Date.now() ||
     Date.parse(original.end)-Date.parse(original.start)!==Date.parse(b.end)-Date.parse(b.start)) {
   throw error("The event changed or is ineligible. Refresh before moving.",409);
 }
 // Google applies calendar-local all-day boundaries when filtering the interval.
 const params=new URLSearchParams({timeMin:b.start,timeMax:b.end,singleEvents:"true",showDeleted:"false",maxResults:"250",fields:"nextPageToken,items(id,status,transparency)"});
 const busy=await (await request(base()+"?"+params,{headers})).json();
 checkEpoch(account);
 if (busy.nextPageToken || !Array.isArray(busy.items) ||
     busy.items.some(x=>x.id!==b.id && x.status!=="cancelled" && x.transparency!=="transparent")) throw error("That time is no longer free.",409);
 const response=await fetch(target+"?sendUpdates=none",{
   method:"PATCH",headers:{...headers,"If-Match":current.etag,"Content-Type":"application/json"},
   body:JSON.stringify({start:{dateTime:b.start},end:{dateTime:b.end}}),redirect:"error",signal:AbortSignal.timeout(20000)
 });
 checkEpoch(account);
 if (response.status===412 || response.status===409) throw error("Event changed. Review again.",409);
 if (!response.ok) throw error("Calendar move could not be confirmed. Refresh before retrying.",502);
 const moved=calendarRecord(await response.json());
 checkEpoch(account);
 if (moved?.id!==b.id || Date.parse(moved.start)!==Date.parse(b.start) || Date.parse(moved.end)!==Date.parse(b.end))
   throw error("Check the updated event in Google Calendar.",502);
 cache={events:cache.events.map(event=>event.id===moved.id?moved:event),last:null};
 return {id:moved.id,moved:true};
}

async function deleteOwned(b) {
 if(!calendarWritable)throw error("Calendar write access is disabled",503);
 if(b?.confirm!=="DELETE OWN EVENT" || typeof b.id!=="string" || !/^[a-zA-Z0-9_-]{1,500}$/.test(b.id) ||
    !iso(b.start) || !iso(b.end) || typeof b.tag!=="string")throw error("Review the event before deleting.");
 const account=epoch,token=await googleToken();
 checkEpoch(account);
 const target=base()+"/"+encodeURIComponent(b.id);
 const headers={Authorization:"Bearer "+token};
 const current=await (await request(target,{headers})).json();
 checkEpoch(account);
 const original=calendarRecord(current);
 if(!original || original.id!==b.id || moveTag(current)!==b.tag ||
    Date.parse(original.start)<=Date.now() || original.start!==b.start || original.end!==b.end ||
    original.title!==b.title)throw error("Event changed or is ineligible. Refresh and review again.",409);
 const response=await fetch(target+"?sendUpdates=none",{method:"DELETE",headers:{...headers,"If-Match":current.etag},redirect:"error",signal:AbortSignal.timeout(20000)});
 checkEpoch(account);
 if(response.status!==204)throw error("Deletion unconfirmed. Refresh Google Calendar before retrying.",response.status===412?409:502);
 cache={events:cache.events.filter(event=>event.id!==b.id),last:null};
 return {id:b.id,deleted:true};
}

export async function extraRoute(path,b){
 switch(path){
 case "/calendar/records":if(!calendarEnabled)throw error("Calendar disabled",503);return viewCalendar(cache,b);
 case "/calendar/check":{
  if(!calendarEnabled)throw error("Google Calendar is not configured",503);
  const id=epoch;
  const data=await calendarRead(base()+"?maxResults=1&fields=kind",id);
  checkEpoch(id);
  if(data?.kind!=="calendar#events")throw error("Invalid calendar provider response",502);
  return {authorized:true,writeConfigured:calendarWritable}
 }
 case "/calendar/refresh":return viewCalendar(await refreshCalendar(),b);
 case "/calendar/publish":return publishCalendar(b);
 case "/calendar/move":return moveCalendar(b);
 case "/calendar/delete":return deleteOwned(b);
 default:throw error("Not found",404)}
}
configureCalendar(E);
if(flag("ENABLE_CALENDAR_AUTO_SYNC")){setInterval(()=>calendarEnabled&&refreshCalendar().catch(()=>console.warn("Calendar refresh failed")),300000)}
