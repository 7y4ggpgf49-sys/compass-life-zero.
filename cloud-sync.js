/* Compass 0.8: encrypted cloud snapshots and native calendar exchange. */
let c10Key=null,c10Rev=null,c10Base=null,c10Conn=null,c10Busy=false,c10Auto=false,c10Ready=false,c10Status="Cloud sync is off.",c10Epoch=0;
const c10AAD=E.encode("Compass cloud snapshot v1");
function c10Reset(){c10Epoch++;c10Key=null;c10Rev=null;c10Base=null;c10Conn=null;c10Auto=false;c10Ready=false;c10Busy=false;c10Status="Cloud sync is off."}
const c10Disconnect=c8Disconnect;c8Disconnect=function(){c10Reset();return c10Disconnect()};
function c10Hex(bytes){return Array.from(bytes,x=>x.toString(16).padStart(2,"0")).join("")}
function c10Bytes(code){const s=String(code).trim().replace(/[\s-]/g,"").toLowerCase();if(!/^[0-9a-f]{64}$/.test(s))throw Error("Enter the 64-character recovery key.");return Uint8Array.from(s.match(/../g),x=>parseInt(x,16))}
async function c10ImportKey(code){return crypto.subtle.importKey("raw",c10Bytes(code),{name:"AES-GCM"},false,["encrypt","decrypt"])}
function c10Snapshot(){const x=JSON.parse(JSON.stringify(S));if(x.compass?.integrations)delete x.compass.integrations.pushDevice;return JSON.stringify(x)}
async function c10Hash(s){return c10Hex(new Uint8Array(await crypto.subtle.digest("SHA-256",E.encode(s))))}
async function c10Encrypt(raw,k){const iv=crypto.getRandomValues(new Uint8Array(12)),data=await crypto.subtle.encrypt({name:"AES-GCM",iv,additionalData:c10AAD},k,E.encode(raw));const a={v:1,iv:b64(iv),data:b64(data)};if(a.data.length>2000000)throw Error("Cloud snapshot exceeds size limit. Export a local backup.");return a}
function c10ValidateState(x){if(!czVaultValid(x)||!x||x.v!==1||!x.settings||typeof x.settings!=="object"||Array.isArray(x.settings))throw Error("Unsupported vault version");for(const k of ["logs","tasks","goals","bills","chat"])if(!Array.isArray(x[k])||x[k].length>50000||x[k].some(a=>!a||typeof a!=="object"||Array.isArray(a)))throw Error("Invalid vault records");return x}
async function c10Decrypt(a,k){if(!a||a.v!==1||typeof a.iv!=="string"||typeof a.data!=="string"||a.data.length>2000000)throw Error("Invalid cloud snapshot");const iv=unb(a.iv);if(iv.length!==12)throw Error("Invalid cloud IV");const raw=D.decode(await crypto.subtle.decrypt({name:"AES-GCM",iv,additionalData:c10AAD},k,unb(a.data)));c10ValidateState(JSON.parse(raw));return raw}
function c10Text(s){c10Status=String(s);const el=$("c10-status");if(el)el.textContent=c10Status}
function c10Active(e,st,conn){return e===c10Epoch&&S===st&&c8Conn===conn}
async function c10Session(fn){if(c10Busy||!S||!c8Conn||!c8Flags?.cloud)throw Error("Connect a cloud-enabled private backend first.");c10Busy=true;const e=c10Epoch,st=S,conn=c8Conn;try{return await fn(e,st,conn)}finally{if(e===c10Epoch)c10Busy=false}}

// Persist only the last reconciled cloud revision/hash and the user's upload preference.
// Credentials and this metadata live outside the shared vault; an unknown remote revision
// always requires manual reconciliation before automatic upload can restart.
function c10CanResume(saved,remoteRevision,remoteHash,localHash){
 return !!saved?.auto&&remoteHash!==null&&
   (localHash===remoteHash||(saved.revision===remoteRevision&&saved.hash===remoteHash));
}
async function c10RememberBaseline(){
 if(!c10Key||!c8Conn||!c8DevicePresent()||!Number.isSafeInteger(c10Rev)||!c10Base||!c10Ready)return;
 const st=S,conn=c8Conn,epoch=c10Epoch,revision=c10Rev,hash=c10Base,auto=c10Auto;
 const saved=await c8DeviceRead();
 if(!saved?.cloudCode||saved.url!==conn.url||saved.token!==conn.token||!c10Active(epoch,st,conn)||c10Rev!==revision||c10Base!==hash||c10Auto!==auto)return;
 await c8DeviceWrite({...saved,cloudSync:{revision,hash,auto}});
}
async function c10RememberSafe(){
 try{await c10RememberBaseline()}catch{c10Auto=false;c10Text("Cloud operation succeeded, but its automatic-sync preference could not be saved. Review before enabling it again.");}
}

async function c10Open(code,create=false,savedSync=null){return c10Session(async(e,st,conn)=>{const remote=await c8Call("/vault/read",{},conn);if(!c10Active(e,st,conn))return;
 if(create&&remote.envelope!==null)throw Error("A cloud vault already exists. Enter its recovery key.");
 if(!create&&!remote.envelope)throw Error("No cloud snapshot exists. Initialize from the original device.");
 const k=await c10ImportKey(code);let raw=null;if(remote.envelope)raw=await c10Decrypt(remote.envelope,k);
 const base=raw===null?null:await c10Hash(raw),local=await c10Hash(c10Snapshot());if(!c10Active(e,st,conn))return;c10Key=k;c10Conn=conn;c10Rev=remote.revision;c10Base=base;c10Auto=c10CanResume(savedSync,remote.revision,base,local);c10Ready=base!==null&&(base===local||c10Auto);
 if(raw!==null&&!c10Ready)c10Text("Cloud key verified. Local and cloud records differ. Review before upload or restore.");else c10Text(raw===null?"New cloud key ready. Upload your first snapshot.":c10Auto?"Saved automatic sync resumed. Remote revision verified.":"Cloud and local snapshots match.");render()})}
async function c10Sync(mode){return c10Session(async(e,st,conn)=>{if(!c10Key||c10Conn!==conn)throw Error("Unlock cloud sync with your recovery key.");const k=c10Key;
 await queue;const before=c10Snapshot(),localHash=await c10Hash(before),remote=await c8Call("/vault/read",{},conn);
 if(!c10Active(e,st,conn))return;const raw=remote.envelope?await c10Decrypt(remote.envelope,k):null;
 if(!c10Active(e,st,conn))return;const remoteHash=raw===null?null:await c10Hash(raw);
 if(!c10Active(e,st,conn))return;
 if(remoteHash===localHash){c10Rev=remote.revision;c10Base=localHash;c10Ready=true;c10Text("Synced at revision "+c10Rev+".");await c10RememberSafe();return}
 if(mode==="auto"&&(remote.revision!==c10Rev||c10Base===null)){c10Auto=false;c10Text("Cloud changed or not initialized. Automatic sync paused. Review manually.");await c10RememberSafe();return}
 if(mode==="review"){c10Text("Local and cloud differ. Cloud revision "+remote.revision+"; updated "+(remote.updated||"never")+". Choose upload or restore explicitly.");return}
 if(mode==="restore"){
 if(raw===null)throw Error("No cloud snapshot to restore.");if(!confirm("Replace this device's vault with cloud revision "+remote.revision+"? A local encrypted checkpoint will be retained. Export a separate backup first if needed."))return;
 if(!c10Active(e,st,conn)||c10Snapshot()!==before)throw Error("Local vault changed. Retry.");
 c7AssertCurrent();const checkpoint=localStorage.getItem(K);if(checkpoint)localStorage.setItem(c7BackupKey,JSON.stringify({day:date(),raw:checkpoint}));
 const next=c10ValidateState(JSON.parse(raw)),device=S.compass?.integrations?.pushDevice;
 if(device){next.compass??={};next.compass.integrations??={health:[]};next.compass.integrations.pushDevice=device}
 const prior=S;S=next;try{await persist()}catch(err){if(S===next)S=prior;throw err}if(S!==next||e!==c10Epoch)return;c10Rev=remote.revision;c10Base=remoteHash;c10Ready=true;c10Text("Restored cloud revision "+c10Rev+".");if(typeof c8LoadConversation==="function")c8LoadConversation();if(typeof c13RestorePending==="function")c13RestorePending();await c10RememberSafe();render();return;
 }
 if(mode==="auto"&&localHash===c10Base)return;
 if(mode!=="auto"&&!confirm("Upload this device's full encrypted vault as a new revision? This replaces the previous cloud snapshot, not other devices' local records."))return;
 if(!c10Active(e,st,conn)||c10Snapshot()!==before)throw Error("Local vault changed. Retry.");
 const envelope=await c10Encrypt(before,k);if(!c10Active(e,st,conn)||c10Snapshot()!==before)return;
 const out=await c8Call("/vault/write",{expected:remote.revision,envelope},conn);
 if(!c10Active(e,st,conn))return;c10Rev=out.revision;c10Base=localHash;c10Ready=true;c10Text("Uploaded encrypted revision "+c10Rev+".");await c10RememberSafe();
 })}
function c10CloudPanel(){return '<div class="card"><h2>Encrypted cloud sync & recovery</h2><p id="c10-status" role="status">'+esc(c10Status)+'</p><p>Cloud stores ciphertext only. A separate random recovery key unlocks snapshots; keep a copy offline. Your backend owner token is also required. No silent conflict overwrites.</p><button data-c10="create">Create cloud recovery key</button> <button data-c10="open">Enter recovery key</button> <button data-c10="review">Review sync</button> <button data-c10="upload">Upload snapshot</button> <button data-c10="restore">Restore cloud snapshot</button> <button data-c10="auto">'+(c10Auto?"Stop":"Enable")+' automatic uploads</button> <button data-c10="close">Lock cloud session</button> <button data-c10="delete">Delete cloud snapshot</button><p><small>Optional remembered recovery keys are encrypted separately on this device and reopened after vault unlock. Your automatic-upload preference is remembered. Uploads resume only after verifying the cloud revision and hash, or matching the local snapshot. Remote changes pause uploads. Recovery requires a working backend, owner token and recovery key. No email reset or server-held decryption key.</small></p></div>'}
function c10Calendar(){return cx().nativeCalendar??={events:[],updated:null}}
function c10CalendarRows(a){if(!a||a.version!==1||!Array.isArray(a.events)||a.events.length>2000)throw Error("Invalid calendar snapshot");const seen=new Set();return a.events.map(x=>{if(!x||typeof x.id!=="string"||!x.id||x.id.length>500||seen.has(x.id)||typeof x.title!=="string"||typeof x.start!=="string"||typeof x.end!=="string"||!Number.isFinite(Date.parse(x.start))||!Number.isFinite(Date.parse(x.end))||Date.parse(x.end)<Date.parse(x.start))throw Error("Invalid calendar event");seen.add(x.id);return {id:x.id,title:x.title.slice(0,250),start:new Date(x.start).toISOString(),end:new Date(x.end).toISOString(),allDay:!!x.allDay,calendar:String(x.calendar||"Calendar").slice(0,100)}})}
function c10CalendarPanel(){const a=c10Calendar();return '<div class="card"><h2>Apple Calendar companion</h2><p>Live calendar reads run in the native iPhone app. Import its read-only snapshot here; manual Planner events remain separate.</p><p>'+esc(a.updated?"Last import: "+new Date(a.updated).toLocaleString():"No calendar imported")+'</p><input id="c10-calendar" type="file" accept=".json,application/json"><button data-c10="calendarClear">Remove imported calendar</button>'+cxList(a.events.slice().sort((x,y)=>x.start.localeCompare(y.start)).slice(0,40),x=>'<div class="list"><h3>'+esc(x.title)+'</h3><small>'+esc(new Date(x.start).toLocaleString()+(x.allDay?" · All day":"")+" · "+x.calendar)+'</small></div>')+'</div>'}
const c10Settings=settings;settings=function(){return c10Settings()+c10CloudPanel()};
const c10Planner=cxPlanner;cxPlanner=function(){return c10Planner()+c10CalendarPanel()};

document.addEventListener("click",async e=>{const b=e.target.closest("[data-c10]");if(!S||!b)return;const st=S;try{switch(b.dataset.c10){
 case "create":if(!c8Flags?.cloud)throw Error("Connect a cloud-enabled backend first.");if(!confirm("Create a random recovery key? Store it securely offline. Losing both this key and the local vault makes cloud data unrecoverable."))return;{const code=c10Hex(crypto.getRandomValues(new Uint8Array(32)));const copy=prompt("Copy this recovery key into your password manager. Select OK after saving.",code);if(copy===null)return;const verify=prompt("Re-enter your saved recovery key to confirm.");if(!verify||c10Hex(c10Bytes(verify))!==code)throw Error("Recovery key confirmation failed.");await c10Open(code,true);if(S===st&&c10Key&&c10Conn===c8Conn){await c8RememberCloud(code);await c10RememberSafe()}}break;
 case "open":{const code=prompt("Enter your 64-character cloud recovery key.");if(code){await c10Open(code);if(S===st&&c10Key&&c10Conn===c8Conn){await c8RememberCloud(code);await c10RememberSafe()}}break}
 case "review":case "upload":case "restore":await c10Sync(b.dataset.c10);break;
 case "auto":if(!c10Key||c10Rev===null||c10Base===null||!c10Ready)throw Error("Upload or restore a snapshot first.");c10Auto=!c10Auto;c10Text(c10Auto?"Automatic uploads enabled while unlocked.":"Automatic uploads stopped.");await c10RememberSafe();render();break;
 case "close":c10Reset();await c8ForgetCloud();render();break;
 case "delete":await c10Session(async(e,st,conn)=>{if(!c10Key||c10Conn!==conn)throw Error("Unlock cloud sync first.");const remote=await c8Call("/vault/read",{},conn);if(!c10Active(e,st,conn)||!remote.envelope)throw Error("No cloud snapshot");await c10Decrypt(remote.envelope,c10Key);if(!confirm("Permanently delete the remote encrypted snapshot? Local vaults remain."))return;await c8Call("/vault/delete",{expected:remote.revision,confirm:"DELETE CLOUD SNAPSHOT"},conn);if(c10Active(e,st,conn)){c10Reset();await c8ForgetCloud();render();toast("Cloud snapshot deleted.")}});break;
 case "calendarClear":if(confirm("Remove imported calendar snapshot?")){c10Calendar().events=[];c10Calendar().updated=null;await save()}break;
 }}catch(err){if(S===st){c10Auto=false;c10Text(String(err.message||"Cloud operation failed"));toast(String(err.message||"Operation failed").slice(0,180))}}});
setInterval(()=>{if(S&&c10Auto&&!c10Busy&&!document.hidden&&c10Conn===c8Conn)c10Sync("auto").catch(err=>{c10Auto=false;c10Text(String(err.message||"Automatic sync paused"));void c10RememberSafe()})},60000);
document.addEventListener("change",async e=>{if(!S||e.target.id!=="c10-calendar")return;const st=S,f=e.target.files?.[0];if(!f)return;try{if(f.size>1000000)throw Error("Calendar snapshot too large");const rows=c10CalendarRows(JSON.parse(await f.text()));if(S!==st)return;if(confirm("Replace imported calendar snapshot with "+rows.length+" events? Manual planner events remain unchanged.")){c10Calendar().events=rows;c10Calendar().updated=new Date().toISOString();await save()}}catch(err){if(S===st)toast(String(err.message||"Calendar import failed"))}});


/* Dedicated Compass Cloud: explicit account session, encrypted snapshots. */
const ccCloudURL="https://pnpmgmmblohrsxgpkazn.supabase.co",ccCloudPublic="sb_publishable_JFLOJw8hdMEuIMGS16M5uA_dNyzfuN_";
let ccCloudSession=null,ccCloudOwner=null,ccCloudBusy=false,ccCloudRevision=null;
async function ccCloudRequest(path,method="GET",body,auth=true){
 const headers={apikey:ccCloudPublic,"Content-Type":"application/json"};
 if(auth){if(!ccCloudSession||ccCloudOwner!==S)throw Error("Sign in to Compass Cloud again.");headers.Authorization="Bearer "+ccCloudSession.access_token;headers.Prefer="return=representation"}
 const controller=new AbortController(),timeout=setTimeout(()=>controller.abort(),20000);
 try{
 const response=await fetch(ccCloudURL+path,{method,headers,body:body===undefined?undefined:JSON.stringify(body),cache:"no-store",signal:controller.signal});
 const data=await response.json().catch(()=>null);
 if(!response.ok){const err=Error(data?.msg||data?.message||data?.error_description||"Cloud request failed ("+response.status+")");err.status=response.status;throw err}
 return data;
 }catch(err){if(controller.signal.aborted)throw Error(method==="GET"?"Cloud request timed out. Try again.":"Cloud request timed out. Review remote state before repeating.");throw err}finally{clearTimeout(timeout)}
}
function ccCloudPanel(){return '<div class="card"><h2>Compass Cloud</h2><p id="cc-cloud-status" role="status">'+(ccCloudSession&&ccCloudOwner===S?"Signed in. Review before uploading.":"Optional cloud account. Local vault remains independent.")+'</p><label>Email <input id="cc-cloud-email" type="email" autocomplete="email"></label><label>Password <input id="cc-cloud-password" type="password" autocomplete="current-password"></label><button data-cc-cloud="signup">Create account</button> <button data-cc-cloud="login">Sign in</button> <button data-cc-cloud="logout">Sign out</button><hr><button data-cc-cloud="review">Review remote revision</button> <button data-cc-cloud="upload">Upload encrypted snapshot</button> <button data-cc-cloud="restore">Restore encrypted snapshot</button><details><summary>Encrypted backup history</summary><p>Save the current cloud revision in an empty slot. Each copy stays until you remove the copy. Restoring changes this device only and pauses automatic uploads.</p><button data-cc-cloud="history">Load slots</button><div id="cc-slots"></div></details><p>Keep your separate 64-character recovery key offline. Sign-in is required only for cloud features. Sessions are held in memory.</p></div>'}
const ccCloudSettings=settings;settings=function(){return ccCloudSettings()+ccCloudPanel()};
function ccCloudStatus(message){const el=$("cc-cloud-status");if(el)el.textContent=message;toast(message.slice(0,180))}
async function ccCloudRead(){const rows=await ccCloudRequest("/rest/v1/compass_snapshots?select=revision,ciphertext,nonce,updated_at");return rows[0]||null}
document.addEventListener("click",async e=>{
 const b=e.target.closest("[data-cc-cloud]");if(!b||!S||ccCloudBusy)return;
 ccCloudBusy=true;const st=S;try{
 const action=b.dataset.ccCloud;
 if(action==="logout"){
 const revoke=ccCloudSession?ccCloudRequest("/auth/v1/logout?scope=local","POST"):Promise.resolve();
 ccClearSession();render();
 try{await revoke}catch{if(S===st)ccCloudStatus("Signed out here. Server revocation failed.")}
 return}
 if(action==="signup"||action==="login"){
 const email=$("cc-cloud-email").value.trim(),password=$("cc-cloud-password").value;$("cc-cloud-password").value="";
 if(!email||!password)throw Error("Enter email and password.");
 const data=await ccCloudRequest(action==="signup"?"/auth/v1/signup":"/auth/v1/token?grant_type=password","POST",{email,password},false);
 if(S!==st)return;ccClearSession();ccCloudSession=data.access_token?data:null;ccCloudOwner=ccCloudSession?st:null;ccCloudRevision=null;
 ccCloudStatus(ccCloudSession?"Cloud sign-in successful.":"Check your email for confirmation, then sign in.");return}
 await ccAutoRefresh();if(S!==st)return;
 const table="/rest/v1/compass_checkpoints",slot=Number(b.dataset.slot);
 if(["pin","unpin","recover"].includes(action)&&![1,2,3].includes(slot))return;
 const filter="?slot=eq."+slot+"&revision=eq."+encodeURIComponent(b.dataset.rev||"0")+"&created_at=eq."+encodeURIComponent(b.dataset.created||"");
 if(action==="unpin"){
  if(!confirm("Delete only the encrypted copy in slot "+slot+"?"))return;
  const deleted=await ccCloudRequest(table+filter,"DELETE");
  if(!deleted?.length)throw Error("Slot changed. Load slots again.");
 }
 if(action==="pin"){
  const current=await ccCloudRead();
  if(S!==st)return;
  if(!current)throw Error("Upload a backup first.");
  if(!confirm("Save cloud revision "+current.revision+" in slot "+slot+"?"))return;
  await ccCloudRequest(table,"POST",{user_id:ccCloudSession.user.id,slot,revision:current.revision,ciphertext:current.ciphertext,nonce:current.nonce});
 }
 if(["history","pin","unpin"].includes(action)){
  if(S!==st)return;
  const list=await ccCloudRequest(table+"?select=slot,revision,created_at");
  if(S!==st||!$("cc-slots"))return;
  $("cc-slots").replaceChildren();
  for(const n of [1,2,3]){
   const row=list.find(r=>r.slot===n),line=document.createElement("div");
   line.className="list";line.textContent="Slot "+n+(row?" · Revision "+row.revision+" · "+new Date(row.created_at).toLocaleString():" · Empty");
   for(const [name,label] of row?[["recover","Restore locally"],["unpin","Delete copy"]]:[["pin","Save cloud copy"]]){
    const button=document.createElement("button");button.textContent=label;
    Object.assign(button.dataset,{ccCloud:name,slot:n,rev:row?.revision||0,created:row?.created_at||""});line.append(button);
   }
   $("cc-slots").append(line);
  }
  ccCloudStatus("Loaded "+list.length+" of 3 slots.");return
 }
 const remote=action==="recover"?(await ccCloudRequest(table+filter+"&select=revision,nonce,ciphertext"))[0]:await ccCloudRead();if(S!==st)return;
 if(action==="review"){ccCloudRevision=remote?.revision??0;ccCloudStatus(remote?"Remote revision "+remote.revision+". Review before replacing.":"No remote snapshot yet.");return}
 if(action==="upload"&&ccCloudRevision!==(remote?.revision??0))throw Error("Review the remote revision first.");
 if((action==="restore"||action==="recover")&&!remote)throw Error("No remote snapshot exists.");
 const code=prompt("Enter your existing 64-character cloud recovery key. For a first backup, cancel and use the existing recovery-key generator or a secure password manager.");if(!code)return;
 const key=await c10ImportKey(code);
 if(remote&&action==="upload")await c10Decrypt({v:1,iv:remote.nonce,data:remote.ciphertext},key);
 if(S!==st)return;
 if(action==="upload"){
 if(!confirm("Upload this device's encrypted vault?"))return;
 const before=c10Snapshot(),envelope=await c10Encrypt(before,key);if(S!==st||before!==c10Snapshot())throw Error("Vault changed. Retry.");
 const payload={revision:(remote?.revision??0)+1,ciphertext:envelope.data,nonce:envelope.iv,updated_at:new Date().toISOString()};
 const uid=encodeURIComponent(ccCloudSession.user.id);
 const rows=remote?await ccCloudRequest("/rest/v1/compass_snapshots?user_id=eq."+uid+"&revision=eq."+remote.revision,"PATCH",payload):await ccCloudRequest("/rest/v1/compass_snapshots","POST",{...payload,user_id:ccCloudSession.user.id});
 if(!rows?.length)throw Error("Remote revision changed. Review again.");ccCloudRevision=rows[0].revision;ccCloudStatus("Encrypted snapshot uploaded. Revision "+ccCloudRevision);return}
 if(action==="restore"||action==="recover"){
 const raw=await c10Decrypt({v:1,iv:remote.nonce,data:remote.ciphertext},key);
 if(S!==st||!confirm("Replace this local vault with the encrypted cloud snapshot? Export a separate backup first."))return;
 const restoreBaseline=c10Snapshot();await queue;if(S!==st)return;if(restoreBaseline!==c10Snapshot())throw Error("Local vault changed during restore. Review and retry.");c7AssertCurrent();const checkpoint=localStorage.getItem(K);if(checkpoint)localStorage.setItem(c7BackupKey,JSON.stringify({day:date(),raw:checkpoint}));
 const next=c10ValidateState(JSON.parse(raw));const device=st.compass?.integrations?.pushDevice;if(device){next.compass??={};next.compass.integrations??={};next.compass.integrations.pushDevice=device}
 S=next;try{await persist()}catch(err){if(S===next)S=st;throw err}ccAutoStop();ccDeliveryReset();ccJobs=[];ccJobsOwner=null;ccInbox=[];ccInboxOwner=null;ccCloudOwner=next;ccCloudRevision=null;render();ccCloudStatus("Cloud snapshot restored.");}
 }catch(err){if(S===st)ccCloudStatus(String(err.message||"Cloud operation failed"))}finally{ccCloudBusy=false}
});

/* Compass cloud reliability: opt-in automatic sync, memory-only credentials. */
let ccAutoKey=null,ccAutoBase=null,ccAutoOwner=null,ccAutoEnabled=false,ccAutoFailures=0,ccAutoNext=0;
function ccAutoStop(){ccAutoKey=null;ccAutoBase=null;ccAutoOwner=null;ccAutoEnabled=false;ccAutoFailures=0;ccAutoNext=0}
const ccAutoPanelBase=ccCloudPanel;
ccCloudPanel=function(){return ccAutoPanelBase()+'<div class="card"><h2>Cloud automation</h2><p>Automatic uploads run only while the vault is unlocked and this page is visible. Remote changes pause uploads.</p><button data-cc-auto="start">Enable automatic sync</button> <button data-cc-auto="stop">Stop automatic sync</button><p id="cc-auto-status">'+(ccAutoEnabled?"Enabled":"Off")+'</p><p>Network: '+(navigator.onLine?"Online":"Offline")+'</p></div>'};
function ccAutoStatus(s){const el=$("cc-auto-status");if(el)el.textContent=s}
async function ccAutoRefresh(){
 if(!ccCloudSession||ccCloudOwner!==S)throw Error("Sign in again.");
 if(Number(ccCloudSession.expires_at||0)*1000>Date.now()+90000)return;
 if(!ccCloudSession.refresh_token)throw Error("Cloud session expired.");
 const old=ccCloudSession,owner=S;
 const data=await ccCloudRequest("/auth/v1/token?grant_type=refresh_token","POST",{refresh_token:old.refresh_token},false);
 if(S!==owner||ccCloudSession!==old||!data.access_token||data.user?.id!==old.user?.id)throw Error("Cloud session changed.");
 ccCloudSession=data;
}
document.addEventListener("click",async e=>{
 const b=e.target.closest("[data-cc-auto]");if(!b)return;
 if(b.dataset.ccAuto==="stop"){ccAutoStop();ccAutoStatus("Off");return}
 if(!S||ccCloudBusy)return;ccCloudBusy=true;const st=S;
 try{await ccAutoRefresh();const remote=await ccCloudRead();if(!remote)throw Error("Upload an initial snapshot first.");
 const code=prompt("Enter your cloud recovery key to enable automatic uploads while unlocked.");if(!code)return;
 const key=await c10ImportKey(code),raw=await c10Decrypt({v:1,iv:remote.nonce,data:remote.ciphertext},key);
 const hash=await c10Hash(raw),local=await c10Hash(c10Snapshot());
 if(S!==st||hash!==local)throw Error("Local and cloud differ. Reconcile manually first.");
 ccAutoKey=key;ccAutoBase=hash;ccAutoOwner=st;ccCloudRevision=remote.revision;ccAutoEnabled=true;ccAutoStatus("Enabled");
 }catch(err){ccAutoStop();ccAutoStatus(String(err.message))}finally{ccCloudBusy=false}
});
setInterval(async()=>{
 if(ccAutoEnabled&&(!S||S!==ccAutoOwner||!ccCloudSession||ccCloudOwner!==S)){ccAutoStop();return}
 if(!ccAutoEnabled||ccCloudBusy||document.hidden||!navigator.onLine||Date.now()<ccAutoNext)return;
 ccCloudBusy=true;const st=S,key=ccAutoKey;
 try{await ccAutoRefresh();await queue;const before=c10Snapshot(),hash=await c10Hash(before);if(hash===ccAutoBase)return;
 const remote=await ccCloudRead();if(!remote||remote.revision!==ccCloudRevision)throw Error("Remote revision changed. Reconcile manually.");
 const raw=await c10Decrypt({v:1,iv:remote.nonce,data:remote.ciphertext},key);
 if(await c10Hash(raw)!==ccAutoBase)throw Error("Remote content changed. Reconcile manually.");
 const envelope=await c10Encrypt(before,key);
 if(S!==st||!ccAutoEnabled||ccAutoKey!==key||before!==c10Snapshot())return;
 const rows=await ccCloudRequest("/rest/v1/compass_snapshots?user_id=eq."+encodeURIComponent(ccCloudSession.user.id)+"&revision=eq."+remote.revision,"PATCH",{revision:remote.revision+1,ciphertext:envelope.data,nonce:envelope.iv,updated_at:new Date().toISOString()});
 if(!rows?.length)throw Error("Remote revision changed. Reconcile manually.");
 if(S!==st||!ccAutoEnabled||ccAutoKey!==key)return;
 ccCloudRevision=rows[0].revision;ccAutoBase=hash;ccAutoFailures=0;ccAutoNext=0;ccAutoStatus("Synced revision "+ccCloudRevision);
 }catch(err){if(/revision changed|content changed|sign in|session|decrypt/i.test(String(err.message))||++ccAutoFailures>=3){ccAutoStop();ccAutoStatus("Paused: "+err.message)}else{ccAutoNext=Date.now()+60000*Math.pow(2,ccAutoFailures);ccAutoStatus("Temporary failure. Retrying with backoff.")}}finally{ccCloudBusy=false}
},60000);

/* Cloud workflow queue controls. Scheduling is not execution. */
let ccJobs=[],ccJobsOwner=null;
const ccJobsPanelBase=ccCloudPanel;
ccCloudPanel=function(){const rows=ccJobsOwner===S?ccJobs:[];return ccJobsPanelBase()+'<div class="card"><h2>Cloud workflows</h2><p>Persistent schedule. Server execution is not yet enabled.</p><label>Workflow <select id="cc-job-kind"><option value="reminder">Reminder</option><option value="briefing">Daily briefing</option><option value="review">Goal review</option></select></label><label>Run at <input type="datetime-local" id="cc-job-time"></label><label>Repeat <select id="cc-job-repeat"><option value="0">Once</option><option value="1440">Daily</option><option value="10080">Weekly</option></select></label><label>Priority<select id="cc-priority"><option value="1">Normal</option><option value="2">High</option><option value="0">Low</option></select></label><label><input type="checkbox" id="cc-local-zone"> Repeat by local clock ('+esc(Intl.DateTimeFormat().resolvedOptions().timeZone||"UTC")+')</label><p>Leave unchecked for fixed intervals. Edits use all choices above except workflow type.</p><button data-cc-job="add">Schedule</button> <button data-cc-job="list">Refresh queue</button><p id="cc-job-status" role="status"></p>'+rows.map(j=>'<div class="list"><h3>'+esc(j.kind)+'</h3><small>'+esc(new Date(j.run_at).toLocaleString()+" · "+j.status+(j.repeat_minutes===1440?" · Daily":j.repeat_minutes===10080?" · Weekly":"")+" · "+(["Low","Normal","High"][j.priority]||"Normal")+" · "+(j.zone||"Fixed interval"))+'</small>'+(j.status==="queued"?'<button data-cc-job="edit" data-job-id="'+esc(j.id)+'">Apply schedule</button><button data-cc-job="remove" data-job-id="'+esc(j.id)+'">Cancel</button>':'')+'</div>').join("")+'</div>'};
document.addEventListener("click",async e=>{
 const b=e.target.closest("[data-cc-job]");if(!b||!S||ccCloudBusy)return;ccCloudBusy=true;const st=S;
 try{await ccAutoRefresh();if(S!==st)return;
 const priority=Number($("cc-priority").value),zone=$("cc-local-zone").checked&&Number($("cc-job-repeat").value)?Intl.DateTimeFormat().resolvedOptions().timeZone||"UTC":null;
 const description=" · "+$("cc-priority").selectedOptions[0].textContent+" priority · "+(zone||"Fixed interval");
 if(b.dataset.ccJob==="edit"){
 const job=ccJobs.find(j=>j.id===b.dataset.jobId&&j.status==="queued");
 const when=new Date($("cc-job-time").value),repeat=Number($("cc-job-repeat").value);
 if(!job||!(+when>Date.now())||![0,1440,10080].includes(repeat))throw Error("Choose a future time and repeat interval.");
 if(!confirm("Move "+job.kind+" to "+when.toLocaleString()+" · "+$("cc-job-repeat").selectedOptions[0].textContent+description+"?"))return;
 const changed=await ccCloudRequest("/rest/v1/compass_jobs?id=eq."+encodeURIComponent(job.id)+"&status=eq.queued&run_at=eq."+encodeURIComponent(job.run_at)+"&repeat_minutes=eq."+job.repeat_minutes+"&priority=eq."+job.priority+"&zone="+(job.zone?"eq."+encodeURIComponent(job.zone):"is.null"),"PATCH",{run_at:when.toISOString(),repeat_minutes:repeat,priority,zone});
 if(!changed?.length)throw Error("Schedule changed. Refresh the queue.");
 }else if(b.dataset.ccJob==="add"){const kind=$("cc-job-kind").value,when=new Date($("cc-job-time").value);
 if(!["reminder","briefing","review"].includes(kind)||!Number.isFinite(+when)||+when<=Date.now())throw Error("Choose a future time.");
 if(!confirm("Save "+kind+" at "+when.toLocaleString()+" · "+$("cc-job-repeat").selectedOptions[0].textContent+description+" to Compass Cloud?"))return;
 await ccCloudRequest("/rest/v1/compass_jobs","POST",{user_id:ccCloudSession.user.id,kind,priority,zone,run_at:when.toISOString(),repeat_minutes:Number($("cc-job-repeat").value)});
 }else if(b.dataset.ccJob==="remove"){const id=b.dataset.jobId;if(!/^[0-9a-f-]{36}$/i.test(id)||!confirm("Cancel this queued workflow?"))return;await ccCloudRequest("/rest/v1/compass_jobs?id=eq."+encodeURIComponent(id)+"&status=eq.queued","DELETE")}
 if(S!==st)return;const rows=await ccCloudRequest("/rest/v1/compass_jobs?select=id,kind,run_at,status,repeat_minutes,priority,zone&order=status.desc,run_at.asc&limit=100");if(S!==st)return;ccJobs=rows;ccJobsOwner=st;render();toast("Cloud queue refreshed.");
 }catch(err){if(S===st){const el=$("cc-job-status");if(el)el.textContent=String(err.message);toast(String(err.message).slice(0,180))}}finally{ccCloudBusy=false}
});

/* Persistent due-workflow inbox. */
let ccInbox=[],ccInboxOwner=null;
const ccInboxPanelBase=ccCloudPanel;
ccCloudPanel=function(){return ccInboxPanelBase().replace("Server execution is not yet enabled.","Server delivers due schedules to the inbox every five minutes.")+'<div class="card"><h2>Cloud inbox</h2><button data-cc-inbox="refresh">Refresh inbox</button>'+((ccInboxOwner===S?ccInbox:[]).map(j=>'<div class="list"><h3>'+esc(({reminder:"Reminder due",briefing:"Briefing due",review:"Goal review due"})[j.kind]||"Workflow due")+'</h3><small>'+esc(new Date(j.created_at).toLocaleString())+'</small>'+(!j.read_at?'<button data-cc-inbox="ack" data-inbox-id="'+esc(j.job_id)+'">Mark read</button>':'<small>Read</small>')+'</div>').join("")||'<p>No loaded messages.</p>')+'</div>'};
document.addEventListener("click",async e=>{const b=e.target.closest("[data-cc-inbox]");if(!b||!S||ccCloudBusy)return;ccCloudBusy=true;const st=S;try{await ccAutoRefresh();if(S!==st)return;
if(b.dataset.ccInbox==="ack"){const id=b.dataset.inboxId;if(!/^[0-9a-f-]{36}$/i.test(id))throw Error("Invalid inbox ID");await ccCloudRequest("/rest/v1/compass_inbox?job_id=eq."+encodeURIComponent(id),"PATCH",{read_at:new Date().toISOString()})}
const rows=await ccCloudRequest("/rest/v1/compass_inbox?select=job_id,kind,created_at,read_at&order=created_at.desc&limit=100");if(S!==st)return;ccInbox=rows;ccInboxOwner=st;render();toast("Cloud inbox refreshed.");
}catch(err){if(S===st)toast(String(err.message).slice(0,180))}finally{ccCloudBusy=false}});

/* Local fulfillment of cloud triggers, no private payload sent to server. */
function ccLocalWorkflow(kind){
 const tasks=Array.isArray(S?.tasks)?S.tasks:[],goals=Array.isArray(S?.goals)?S.goals:[],bills=Array.isArray(S?.bills)?S.bills:[];
 const today=date(),due=tasks.filter(t=>!t.done&&t.date&&String(t.date).slice(0,10)<=today);
 const lines=[kind==="review"?"Goal review":kind==="briefing"?"Daily briefing":"Reminder review",due.length+" due or overdue tasks."];
 for(const t of due.slice(0,10))lines.push("Task: "+String(t.title||"Untitled"));
 if(kind!=="reminder"){lines.push(goals.length+" tracked goals.");for(const g of goals.slice(0,10))lines.push(String(g.title||"Goal")+": "+String(g.progress??0)+" / "+String(g.target??"Not set"));lines.push(bills.length+" tracked bill records. Review balances and due dates in Finance.")}
 return lines.join("\n");
}
const ccLocalInboxBase=ccCloudPanel;
ccCloudPanel=function(){return ccLocalInboxBase()+'<div class="card"><h2>Private workflow reports</h2><p>Reports use your unlocked local vault only.</p><button data-cc-report="briefing">Daily briefing</button> <button data-cc-report="review">Goal review</button> <button data-cc-report="reminder">Due tasks</button><pre id="cc-local-report" style="white-space:pre-wrap"></pre></div>'};
document.addEventListener("click",e=>{const b=e.target.closest("[data-cc-report]");if(!b||!S)return;const out=$("cc-local-report");if(out)out.textContent=ccLocalWorkflow(b.dataset.ccReport)});

/* Foreground delivery of due cloud workflows. */
let ccDeliveryOwner=null,ccDeliveryAccount=null,ccDeliveryEnabled=false,ccDeliverySeen=new Set(),ccDeliveryReport="";
const ccDeliveryPanelBase=ccCloudPanel;
ccCloudPanel=function(){return ccDeliveryPanelBase()+'<div class="card"><h2>Automatic private briefings</h2><p>While unlocked and visible, Compass checks due cloud triggers every two minutes. Reports stay on this device.</p><button data-cc-delivery="toggle">'+(ccDeliveryEnabled?"Disable":"Enable")+' foreground delivery</button> <button data-cc-delivery="read">Read latest aloud</button><pre id="cc-delivery-report" style="white-space:pre-wrap">'+esc(ccDeliveryOwner===S&&ccDeliveryAccount===ccCloudSession?.user?.id?ccDeliveryReport:"")+'</pre></div>'};
function ccDeliveryReset(){ccDeliveryEnabled=false;ccDeliveryOwner=null;ccDeliveryAccount=null;ccDeliverySeen.clear();ccDeliveryReport=""}
document.addEventListener("click",e=>{
 const b=e.target.closest("[data-cc-delivery]");if(!b||!S)return;
 if(b.dataset.ccDelivery==="toggle"){if(ccDeliveryEnabled){ccDeliveryReset();render();return}if(!ccCloudSession||ccCloudOwner!==S){toast("Sign in to Compass Cloud first.");return}ccDeliveryOwner=S;ccDeliveryAccount=ccCloudSession.user.id;ccDeliveryEnabled=true;render();return}
 if(b.dataset.ccDelivery==="read"&&ccDeliveryOwner===S&&ccDeliveryAccount===ccCloudSession?.user?.id&&ccDeliveryReport){if(!("speechSynthesis" in window)){toast("Device speech unavailable.");return}speechSynthesis.cancel();speechSynthesis.speak(new SpeechSynthesisUtterance(ccDeliveryReport))}
});
setInterval(async()=>{
 if(ccDeliveryEnabled&&(!S||S!==ccDeliveryOwner||ccCloudOwner!==S||ccDeliveryAccount!==ccCloudSession?.user?.id)){ccDeliveryReset();return}
 if(!ccDeliveryEnabled||ccCloudBusy||document.hidden||!navigator.onLine)return;
 ccCloudBusy=true;const st=S;
 try{await ccAutoRefresh();const rows=await ccCloudRequest("/rest/v1/compass_inbox?select=job_id,kind,created_at&read_at=is.null&order=created_at.asc&limit=20");
 if(S!==st||!ccDeliveryEnabled||ccDeliveryOwner!==st)return;
 const fresh=rows.filter(j=>!ccDeliverySeen.has(j.job_id));if(!fresh.length)return;
 ccDeliveryReport=fresh.map(j=>ccLocalWorkflow(j.kind)).join("\n\n");
 for(const j of fresh)ccDeliverySeen.add(j.job_id);
 if(ccDeliverySeen.size>500)ccDeliverySeen=new Set(fresh.map(j=>j.job_id));
 const el=$("cc-delivery-report");if(el)el.textContent=ccDeliveryReport;
 toast(fresh.length+" due workflow(s). Open Cloud settings to review.");
 }catch(err){if(S===st&&ccDeliveryEnabled)toast("Cloud delivery paused for this check: "+String(err.message).slice(0,100))}finally{ccCloudBusy=false}
},120000);

/* On-demand cloud diagnostics, no background polling. */
const ccHealthPanelBase=ccCloudPanel;
ccCloudPanel=function(){return ccHealthPanelBase()+'<div class="card"><h2>Cloud health</h2><p>Check connectivity, account access, encrypted backup size and workflow availability.</p><button data-cc-health="check">Run diagnostics</button><pre id="cc-health-result" style="white-space:pre-wrap" role="status"></pre></div>'};
document.addEventListener("click",async e=>{
 if(!e.target.closest("[data-cc-health]")||!S||ccCloudBusy)return;
 ccCloudBusy=true;const st=S,account=ccCloudSession?.user?.id,lines=["Network: "+(navigator.onLine?"online":"offline"),"Secure context: "+(window.isSecureContext?"yes":"no"),"Web Crypto: "+(window.crypto?.subtle?"available":"unavailable")];
 const show=()=>{if(S===st&&account===ccCloudSession?.user?.id){const el=$("cc-health-result");if(el)el.textContent=lines.join("\n")}};
 try{show();const start=performance.now();await ccAutoRefresh();lines.push("Account: authenticated");const remote=await ccCloudRead();if(S!==st||account!==ccCloudSession?.user?.id)return;
 lines.push("Cloud response: "+Math.round(performance.now()-start)+" ms");
 lines.push(remote?"Backup revision: "+remote.revision:"No cloud backup");
 if(remote){const size=new TextEncoder().encode(remote.ciphertext||"").length;lines.push("Encrypted payload: "+Math.round(size/1024)+" KiB");lines.push("Snapshot field usage: "+(size/8000000*100).toFixed(2)+"% (not project quota)")}
 const jobs=await ccCloudRequest("/rest/v1/compass_jobs?select=id,status&limit=100");
 lines.push("Workflow access: available");lines.push("Queued in first 100 records: "+jobs.filter(j=>j.status==="queued").length);
 await ccCloudRequest("/rest/v1/compass_inbox?select=job_id&limit=1");lines.push("Inbox access: available");
 lines.push("Automatic sync: "+(ccAutoEnabled?"enabled":"off"));lines.push("Foreground delivery: "+(ccDeliveryEnabled?"enabled":"off"));
 lines.push("Project billing and scheduler execution require server-side verification.");
 }catch(err){lines.push("Diagnostic stopped: "+String(err.message).slice(0,180))}finally{show();ccCloudBusy=false}
});

/* Independent recovery-key generator. Never persist the plaintext key. */
const ccRecoveryPanelBase=ccCloudPanel;
ccCloudPanel=function(){return ccRecoveryPanelBase()+'<div class="card"><h2>Backup recovery key</h2><p>For a new backup only. Existing backups require their original key. Save your new key somewhere private before uploading.</p><button data-cc-key="generate">Generate recovery key</button><div id="cc-key-output"></div></div>'};
document.addEventListener("click",e=>{
 if(!e.target.closest('[data-cc-key="generate"]')||!S)return;
 if(!window.crypto?.getRandomValues){toast("Secure randomness unavailable.");return}
 const output=$("cc-key-output");if(!output)return;
 const key=Array.from(crypto.getRandomValues(new Uint8Array(32)),b=>b.toString(16).padStart(2,"0")).join("");
 output.replaceChildren();
 const field=document.createElement("input");field.type="password";field.readOnly=true;field.value=key;field.setAttribute("aria-label","New recovery key");
 const reveal=document.createElement("button");reveal.textContent="Show key";reveal.onclick=()=>{field.type=field.type==="password"?"text":"password";reveal.textContent=field.type==="password"?"Show key":"Hide key"};
 const copy=document.createElement("button");copy.textContent="Copy key";copy.onclick=async()=>{try{await navigator.clipboard.writeText(field.value);toast("Copied. Store privately.")}catch{toast("Clipboard unavailable. Reveal and copy manually.")}};
 const clear=document.createElement("button");clear.textContent="Clear key";clear.onclick=()=>{field.value="";output.replaceChildren()};
 output.append(field,reveal,copy,clear);
 const owner=S;setTimeout(()=>{field.value="";if(output.contains(field))output.replaceChildren()},120000);
});

function ccClearSession(){ccAutoStop();ccDeliveryReset();ccJobs=[];ccJobsOwner=null;ccInbox=[];ccInboxOwner=null;ccCloudSession=null;ccCloudOwner=null;ccCloudRevision=null;$("cc-slots")?.replaceChildren();const key=$("cc-key-output");if(key){for(const input of key.querySelectorAll("input"))input.value="";key.replaceChildren()}}
setInterval(()=>{if(ccCloudSession&&(!S||ccCloudOwner!==S)&&!ccCloudBusy)ccClearSession()},2000);
