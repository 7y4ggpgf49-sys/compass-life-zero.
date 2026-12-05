/* Compass 0.8: encrypted cloud snapshots and native calendar exchange. */
let c9Key=null,c9Rev=null,c9Base=null,c9Conn=null,c9Busy=false,c9Auto=false,c9Ready=false,c9Status="Cloud sync is off.",c9Epoch=0;
const c9AAD=E.encode("Compass cloud snapshot v1");
function c9Reset(){c9Epoch++;c9Key=null;c9Rev=null;c9Base=null;c9Conn=null;c9Auto=false;c9Ready=false;c9Busy=false;c9Status="Cloud sync is off."}
const c9Disconnect=c8Disconnect;c8Disconnect=function(){c9Reset();return c9Disconnect()};
function c9Hex(bytes){return Array.from(bytes,x=>x.toString(16).padStart(2,"0")).join("")}
function c9Bytes(code){const s=String(code).trim().replace(/[\s-]/g,"").toLowerCase();if(!/^[0-9a-f]{64}$/.test(s))throw Error("Enter the 64-character recovery key.");return Uint8Array.from(s.match(/../g),x=>parseInt(x,16))}
async function c9ImportKey(code){return crypto.subtle.importKey("raw",c9Bytes(code),{name:"AES-GCM"},false,["encrypt","decrypt"])}
function c9Snapshot(){const x=JSON.parse(JSON.stringify(S));if(x.compass?.integrations)delete x.compass.integrations.pushDevice;return JSON.stringify(x)}
async function c9Hash(s){return c9Hex(new Uint8Array(await crypto.subtle.digest("SHA-256",E.encode(s))))}
async function c9Encrypt(raw,k){const iv=crypto.getRandomValues(new Uint8Array(12)),data=await crypto.subtle.encrypt({name:"AES-GCM",iv,additionalData:c9AAD},k,E.encode(raw));const a={v:1,iv:b64(iv),data:b64(data)};if(a.data.length>2000000)throw Error("Cloud snapshot exceeds size limit. Export a local backup.");return a}
function c9ValidateState(x){if(!x||x.v!==1||!x.settings||typeof x.settings!=="object"||Array.isArray(x.settings))throw Error("Unsupported vault version");for(const k of ["logs","tasks","goals","bills","chat"])if(!Array.isArray(x[k])||x[k].length>50000||x[k].some(a=>!a||typeof a!=="object"||Array.isArray(a)))throw Error("Invalid vault records");return x}
async function c9Decrypt(a,k){if(!a||a.v!==1||typeof a.iv!=="string"||typeof a.data!=="string"||a.data.length>2000000)throw Error("Invalid cloud snapshot");const iv=unb(a.iv);if(iv.length!==12)throw Error("Invalid cloud IV");const raw=D.decode(await crypto.subtle.decrypt({name:"AES-GCM",iv,additionalData:c9AAD},k,unb(a.data)));c9ValidateState(JSON.parse(raw));return raw}
function c9Text(s){c9Status=String(s);const el=$("c9-status");if(el)el.textContent=c9Status}
function c9Active(e,st,conn){return e===c9Epoch&&S===st&&c8Conn===conn}
async function c9Session(fn){if(c9Busy||!S||!c8Conn||!c8Flags?.cloud)throw Error("Connect a cloud-enabled private backend first.");c9Busy=true;const e=c9Epoch,st=S,conn=c8Conn;try{return await fn(e,st,conn)}finally{if(e===c9Epoch)c9Busy=false}}
async function c9Open(code,create=false){return c9Session(async(e,st,conn)=>{const remote=await c8Call("/vault/read",{},conn);if(!c9Active(e,st,conn))return;
 if(create&&remote.revision!==0)throw Error("A cloud vault already exists. Enter its recovery key.");
 if(!create&&remote.revision===0)throw Error("No cloud snapshot exists. Initialize from the original device.");
 const k=await c9ImportKey(code);let raw=null;if(remote.envelope)raw=await c9Decrypt(remote.envelope,k);
 const base=raw===null?null:await c9Hash(raw),local=await c9Hash(c9Snapshot());if(!c9Active(e,st,conn))return;c9Key=k;c9Conn=conn;c9Rev=remote.revision;c9Base=base;c9Auto=false;c9Ready=base!==null&&base===local;
 if(raw!==null&&!c9Ready)c9Text("Cloud key verified. Local and cloud records differ. Review before upload or restore.");else c9Text(raw===null?"New cloud key ready. Upload your first snapshot.":"Cloud and local snapshots match.");render()})}
async function c9Sync(mode){return c9Session(async(e,st,conn)=>{if(!c9Key||c9Conn!==conn)throw Error("Unlock cloud sync with your recovery key.");const k=c9Key;
 await queue;const before=c9Snapshot(),localHash=await c9Hash(before),remote=await c8Call("/vault/read",{},conn);
 if(!c9Active(e,st,conn))return;const raw=remote.envelope?await c9Decrypt(remote.envelope,k):null;
 if(!c9Active(e,st,conn))return;const remoteHash=raw===null?null:await c9Hash(raw);
 if(!c9Active(e,st,conn))return;
 if(remoteHash===localHash){c9Rev=remote.revision;c9Base=localHash;c9Ready=true;c9Text("Synced at revision "+c9Rev+".");return}
 if(mode==="auto"&&(remote.revision!==c9Rev||c9Base===null)){c9Auto=false;c9Text("Cloud changed or not initialized. Automatic sync paused. Review manually.");return}
 if(mode==="review"){c9Text("Local and cloud differ. Cloud revision "+remote.revision+"; updated "+(remote.updated||"never")+". Choose upload or restore explicitly.");return}
 if(mode==="restore"){
 if(raw===null)throw Error("No cloud snapshot to restore.");if(!confirm("Replace this device's vault with cloud revision "+remote.revision+"? A local encrypted checkpoint will be retained. Export a separate backup first if needed."))return;
 if(!c9Active(e,st,conn)||c9Snapshot()!==before)throw Error("Local vault changed. Retry.");
 c7AssertCurrent();const checkpoint=localStorage.getItem(K);if(checkpoint)localStorage.setItem(c7BackupKey,JSON.stringify({day:date(),raw:checkpoint}));
 const next=c9ValidateState(JSON.parse(raw)),device=S.compass?.integrations?.pushDevice;
 if(device){next.compass??={};next.compass.integrations??={health:[]};next.compass.integrations.pushDevice=device}
 const prior=S;S=next;try{await persist()}catch(err){if(S===next)S=prior;throw err}if(S!==next||e!==c9Epoch)return;c9Rev=remote.revision;c9Base=remoteHash;c9Ready=true;c9Text("Restored cloud revision "+c9Rev+".");render();return;
 }
 if(mode==="auto"&&localHash===c9Base)return;
 if(mode!=="auto"&&!confirm("Upload this device's full encrypted vault as a new revision? This replaces the previous cloud snapshot, not other devices' local records."))return;
 if(!c9Active(e,st,conn)||c9Snapshot()!==before)throw Error("Local vault changed. Retry.");
 const envelope=await c9Encrypt(before,k);if(!c9Active(e,st,conn)||c9Snapshot()!==before)return;
 const out=await c8Call("/vault/write",{expected:remote.revision,envelope},conn);
 if(!c9Active(e,st,conn))return;c9Rev=out.revision;c9Base=localHash;c9Ready=true;c9Text("Uploaded encrypted revision "+c9Rev+".");
 })}
function c9CloudPanel(){return '<div class="card"><h2>Encrypted cloud sync & recovery</h2><p id="c9-status" role="status">'+esc(c9Status)+'</p><p>Cloud stores ciphertext only. A separate random recovery key unlocks snapshots; keep a copy offline. Your backend owner token is also required. No silent conflict overwrites.</p><button data-c9="create">Create cloud recovery key</button> <button data-c9="open">Enter recovery key</button> <button data-c9="review">Review sync</button> <button data-c9="upload">Upload snapshot</button> <button data-c9="restore">Restore cloud snapshot</button> <button data-c9="auto">'+(c9Auto?"Stop":"Enable")+' automatic uploads</button> <button data-c9="close">Lock cloud session</button><p><small>Automatic uploads run only while this app is unlocked and visible. Remote changes pause uploads. Recovery requires a working backend, owner token and recovery key. No email reset or server-held decryption key.</small></p></div>'}
function c9Calendar(){return cx().nativeCalendar??={events:[],updated:null}}
function c9CalendarRows(a){if(!a||a.version!==1||!Array.isArray(a.events)||a.events.length>2000)throw Error("Invalid calendar snapshot");const seen=new Set();return a.events.map(x=>{if(!x||typeof x.id!=="string"||!x.id||x.id.length>500||seen.has(x.id)||typeof x.title!=="string"||typeof x.start!=="string"||typeof x.end!=="string"||!Number.isFinite(Date.parse(x.start))||!Number.isFinite(Date.parse(x.end))||Date.parse(x.end)<Date.parse(x.start))throw Error("Invalid calendar event");seen.add(x.id);return {id:x.id,title:x.title.slice(0,250),start:new Date(x.start).toISOString(),end:new Date(x.end).toISOString(),allDay:!!x.allDay,calendar:String(x.calendar||"Calendar").slice(0,100)}})}
function c9CalendarPanel(){const a=c9Calendar();return '<div class="card"><h2>Apple Calendar companion</h2><p>Live calendar reads run in the native iPhone app. Import its read-only snapshot here; manual Planner events remain separate.</p><p>'+esc(a.updated?"Last import: "+new Date(a.updated).toLocaleString():"No calendar imported")+'</p><input id="c9-calendar" type="file" accept=".json,application/json"><button data-c9="calendarClear">Remove imported calendar</button>'+cxList(a.events.slice().sort((x,y)=>x.start.localeCompare(y.start)).slice(0,40),x=>'<div class="list"><h3>'+esc(x.title)+'</h3><small>'+esc(new Date(x.start).toLocaleString()+(x.allDay?" · All day":"")+" · "+x.calendar)+'</small></div>')+'</div>'}
const c9Settings=settings;settings=function(){return c9Settings()+c9CloudPanel()};
const c9Planner=cxPlanner;cxPlanner=function(){return c9Planner()+c9CalendarPanel()};
const c9Automation=czAutomation;czAutomation=function(){return c9Automation()+'<div class="card"><h2>Location reminders</h2><p>Native iPhone companion supports arrival and departure regions with explicit location and notification permissions. No location is uploaded. The browser does not monitor location in the background.</p></div>'};
document.addEventListener("click",async e=>{const b=e.target.closest("[data-c9]");if(!S||!b)return;const st=S;try{switch(b.dataset.c9){
 case "create":if(!c8Flags?.cloud)throw Error("Connect a cloud-enabled backend first.");if(!confirm("Create a random recovery key? Store it securely offline. Losing both this key and the local vault makes cloud data unrecoverable."))return;{const code=c9Hex(crypto.getRandomValues(new Uint8Array(32)));const copy=prompt("Copy this recovery key into your password manager. Re-enter it to confirm.",code);if(copy!==code)return;await c9Open(code,true)}break;
 case "open":{const code=prompt("Enter your 64-character cloud recovery key.");if(code)await c9Open(code);break}
 case "review":case "upload":case "restore":await c9Sync(b.dataset.c9);break;
 case "auto":if(!c9Key||c9Rev===null||c9Base===null||!c9Ready)throw Error("Upload or restore a snapshot first.");c9Auto=!c9Auto;c9Text(c9Auto?"Automatic uploads enabled while unlocked.":"Automatic uploads stopped.");render();break;
 case "close":c9Reset();render();break;
 case "calendarClear":if(confirm("Remove imported calendar snapshot?")){c9Calendar().events=[];c9Calendar().updated=null;await save()}break;
 }}catch(err){if(S===st){c9Auto=false;c9Text(String(err.message||"Cloud operation failed"));toast(String(err.message||"Operation failed").slice(0,180))}}});
setInterval(()=>{if(S&&c9Auto&&!c9Busy&&!document.hidden&&c9Conn===c8Conn)c9Sync("auto").catch(err=>{c9Auto=false;c9Text(String(err.message||"Automatic sync paused"))})},60000);
document.addEventListener("change",async e=>{if(!S||e.target.id!=="c9-calendar")return;const st=S,f=e.target.files?.[0];if(!f)return;try{if(f.size>1000000)throw Error("Calendar snapshot too large");const rows=c9CalendarRows(JSON.parse(await f.text()));if(S!==st)return;if(confirm("Replace imported calendar snapshot with "+rows.length+" events? Manual planner events remain unchanged.")){c9Calendar().events=rows;c9Calendar().updated=new Date().toISOString();await save()}}catch(err){if(S===st)toast(String(err.message||"Calendar import failed"))}});
