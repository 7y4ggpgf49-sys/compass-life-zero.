import {createHash} from "node:crypto";
import pg from "pg";
const {Pool}=pg;
const E=process.env;
const error=(message,status=400)=>Object.assign(Error(message),{status});
const flag=k=>E[k]==="true";
export const cloudEnabled=flag("ENABLE_CLOUD_VAULT")&&!!E.DATABASE_URL&&/^[a-zA-Z0-9_-]{20,100}$/.test(E.CLOUD_VAULT_ID||"");
export const calendarEnabled=flag("ENABLE_CALENDAR")&&!!E.GOOGLE_CALENDAR_ID&&!!E.GOOGLE_CLIENT_ID&&!!E.GOOGLE_CLIENT_SECRET&&!!E.GOOGLE_REFRESH_TOKEN;
const pool=cloudEnabled?new Pool({connectionString:E.DATABASE_URL,max:3,connectionTimeoutMillis:5000,statement_timeout:8000,ssl:{rejectUnauthorized:true}}):null;
function b64ok(s,min,max){return typeof s==="string"&&s.length>=min&&s.length<=max&&s.length%4===0&&/^[A-Za-z0-9+/]+={0,2}$/.test(s)}
export function validEnvelope(raw){
 if(typeof raw!=="string"||raw.length>4300000)return false;
 try{const a=JSON.parse(raw);return a.v===1&&Object.keys(a).sort().join(",")==="data,iv,salt,v"&&b64ok(a.salt,24,24)&&Buffer.from(a.salt,"base64").length===16&&b64ok(a.iv,16,16)&&Buffer.from(a.iv,"base64").length===12&&b64ok(a.data,24,4300000)&&Buffer.from(a.data,"base64").length>=16}catch{return false}
}
function needCloud(){if(!pool)throw error("Cloud vault is not configured",503)}
function revision(n){return Number.isSafeInteger(n)&&n>=0}
async function getVault(){needCloud();const {rows}=await pool.query("SELECT revision, encrypted_blob, updated_at FROM compass_private.vault WHERE vault_id=$1",[E.CLOUD_VAULT_ID]);const a=rows[0];return a?{revision:Number(a.revision),blob:a.encrypted_blob,updatedAt:a.updated_at}:{revision:0,blob:null,updatedAt:null}}
async function putVault(b){needCloud();if(!revision(b.expected)||!validEnvelope(b.blob))throw error("Invalid vault snapshot");const p=[E.CLOUD_VAULT_ID,b.blob,b.expected];
 const q=b.expected===0?"INSERT INTO compass_private.vault(vault_id,encrypted_blob,revision) VALUES ($1,$2,1) ON CONFLICT DO NOTHING RETURNING revision,updated_at":"UPDATE compass_private.vault SET encrypted_blob=$2,revision=revision+1,updated_at=now() WHERE vault_id=$1 AND revision=$3 RETURNING revision,updated_at";
 const {rows}=await pool.query(q,b.expected===0?p.slice(0,2):p);if(!rows.length)throw error("Cloud revision changed. Fetch and review before replacing.",409);return {revision:Number(rows[0].revision),updatedAt:rows[0].updated_at}
}
async function deleteVault(b){needCloud();if(!revision(b.expected)||b.expected===0||b.confirm!=="DELETE CLOUD SNAPSHOT")throw error("Deletion confirmation required");const {rowCount}=await pool.query("DELETE FROM compass_private.vault WHERE vault_id=$1 AND revision=$2",[E.CLOUD_VAULT_ID,b.expected]);if(!rowCount)throw error("Cloud revision changed",409);return {deleted:true}}
async function request(url,opts){const r=await fetch(url,{...opts,redirect:"error",signal:AbortSignal.timeout(20000)});if(!r.ok)throw error("Calendar provider rejected request ("+r.status+")",502);return r}
let access=null;
async function googleToken(){if(!calendarEnabled)throw error("Google Calendar is not configured",503);if(access&&access.exp>Date.now()+60000)return access.token;
 const p=new URLSearchParams({client_id:E.GOOGLE_CLIENT_ID,client_secret:E.GOOGLE_CLIENT_SECRET,refresh_token:E.GOOGLE_REFRESH_TOKEN,grant_type:"refresh_token"});const a=await (await request("https://oauth2.googleapis.com/token",{method:"POST",body:p})).json();if(typeof a.access_token!=="string")throw error("Calendar authorization failed",502);access={token:a.access_token,exp:Date.now()+Math.min(Number(a.expires_in)||300,3600)*1000};return access.token
}
const base=()=> "https://www.googleapis.com/calendar/v3/calendars/"+encodeURIComponent(E.GOOGLE_CALENDAR_ID)+"/events";
function iso(t){return typeof t==="string"&&/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:Z|[+-]\d{2}:\d{2})$/.test(t)&&Number.isFinite(Date.parse(t))}
export function calendarRecord(e){if(!e||e.status==="cancelled"||typeof e.id!=="string"||!iso(e.start?.dateTime)||!iso(e.end?.dateTime)||Date.parse(e.end.dateTime)<=Date.parse(e.start.dateTime))return null;return {id:e.id.slice(0,500),title:String(e.summary||"Busy").slice(0,140),start:e.start.dateTime,end:e.end.dateTime,updated:e.updated||null}}
let cache={events:[],last:null},refreshing=null;
async function refreshCalendar(){if(refreshing)return refreshing;refreshing=(async()=>{
 const token=await googleToken(),now=Date.now(),p=new URLSearchParams({timeMin:new Date(now-7*86400000).toISOString(),timeMax:new Date(now+90*86400000).toISOString(),singleEvents:"true",showDeleted:"false",maxResults:"250",fields:"nextPageToken,items(id,summary,start,end,status,updated)"});
 let rows=[],pages=0;do{const a=await (await request(base()+"?"+p,{headers:{Authorization:"Bearer "+token}})).json();rows.push(...(a.items||[]).map(calendarRecord).filter(Boolean));if(!a.nextPageToken)break;if(++pages>=10)throw error("Calendar result limit exceeded",409);p.set("pageToken",a.nextPageToken)}while(true);
 cache={events:rows,last:new Date().toISOString()};return cache
 })();try{return await refreshing}finally{refreshing=null}}
export function calendarInsert(b){if(!b||typeof b.id!=="string"||b.id.length>160||!b.id||typeof b.title!=="string"||!b.title.trim()||b.title.length>140||!iso(b.start)||!iso(b.end)||Date.parse(b.end)<=Date.parse(b.start)||Date.parse(b.end)-Date.parse(b.start)>86400000)throw error("Invalid calendar event");return {id:createHash("sha256").update("compass:"+b.id).digest("hex"),summary:b.title.trim(),start:{dateTime:b.start},end:{dateTime:b.end},extendedProperties:{private:{compassId:b.id}}}}
async function publishCalendar(b){if(!flag("ENABLE_CALENDAR_WRITE"))throw error("Calendar write access is disabled",503);const event=calendarInsert(b),token=await googleToken(),url=base()+"?sendUpdates=none";
 const r=await fetch(url,{method:"POST",headers:{Authorization:"Bearer "+token,"Content-Type":"application/json"},body:JSON.stringify(event),redirect:"error",signal:AbortSignal.timeout(20000)});
 if(r.status===409)throw error("An event with this Compass ID already exists. No overwrite performed.",409);if(!r.ok)throw error("Calendar write failed ("+r.status+")",502);
 const a=await r.json();return {id:a.id,created:true}
}
export async function extraRoute(path,b){
 switch(path){case "/cloud/get":return getVault();case "/cloud/put":return putVault(b);case "/cloud/delete":return deleteVault(b);
 case "/calendar/records":if(!calendarEnabled)throw error("Calendar disabled",503);return cache;
 case "/calendar/refresh":return refreshCalendar();
 case "/calendar/publish":return publishCalendar(b);
 default:throw error("Not found",404)}
}
if(calendarEnabled&&flag("ENABLE_CALENDAR_AUTO_SYNC")){setInterval(()=>refreshCalendar().catch(()=>console.warn("Calendar refresh failed")),300000)}
