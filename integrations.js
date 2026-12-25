
/* Compass integrations: optional encrypted device credentials, explicit provider consent. */
let c8SessionChat=false;
let c8Conn=null,c8Flags=null,c8Abort=null,c8Peer=null,c8Media=null,c8Audio=null,c8Timer=null,c8VoiceEpoch=0,c8History=[],c8Result="",c8Sources=[],c8Bank=null,c8Credit=null,c8Jobs=[],c8Sub=null,c8Link="",c8Status="Backend disconnected.";
function c8(){return cx().integrations??={health:[],pushDevice:null}}
function c8Text(t){c8Status=String(t);const el=$("c8-status");if(el)el.textContent=c8Status}
function c8URL(s){const u=new URL(s);if(u.protocol!=="https:"||u.username||u.password||u.search||u.hash||u.pathname!=="/"||u.origin===location.origin)throw Error("Use a dedicated HTTPS backend origin");return u.origin}
async function c8Call(path,b={},conn=c8Conn,signal){if(!conn)throw Error("Connect your backend first");const r=await fetch(conn.url+path,{method:"POST",headers:{"Content-Type":"application/json",Authorization:"Bearer "+conn.token},body:JSON.stringify(b),cache:"no-store",credentials:"omit",redirect:"error",signal:signal||AbortSignal.timeout(50000)});let a;try{a=await r.json()}catch{throw Object.assign(Error("Unreadable backend response."),{status:r.status||502})}if(!r.ok)throw Object.assign(Error(String(a?.error||"Provider unavailable").slice(0,200)),{status:r.status});return a}
function c8StopVoice(){c8VoiceEpoch++;clearTimeout(c8Timer);c8Timer=null;try{c8Peer?.close()}catch{}c8Peer=null;c8Media?.getTracks().forEach(t=>t.stop());c8Media=null;if(c8Audio){c8Audio.pause();c8Audio.srcObject=null;c8Audio.remove();c8Audio=null}}
function c8Disconnect(){c8SessionChat=false;c8ConnectEpoch++;c8StopVoice();c8Abort?.abort();c8Abort=null;c8Conn=null;c8Flags=null;c8History=[];c8Result="";c8Sources=[];c8Bank=null;c8Credit=null;c8Jobs=[];c8Sub=null;c8Link="";c8Text("Backend disconnected.")}
const c8Lock=lock;lock=async function(){c8Disconnect();return c8Lock()};$("locknow").onclick=()=>lock();
document.addEventListener("visibilitychange",()=>{if(document.hidden){c8SessionChat=false;c8StopVoice();c8Abort?.abort();c8Text(c8Conn?"External voice stopped while hidden.":"Backend disconnected.")}});
window.addEventListener("pagehide",()=>c8Disconnect());
function c8Panel(){const f=c8Flags||{},flag=k=>f[k]?"Configured":"Off";return '<div class="card"><h2>External integrations</h2><p id="c8-status" role="status">'+esc(c8Status)+'</p><button data-c8="connect">Connect private backend</button> <button data-c8="disconnect">Disconnect session</button> '+(c8Conn&&!c8DevicePresent()?'<button data-c8="rememberCurrent">Remember current connection</button> ':'')+(c8DevicePresent()?'<button data-c8="reconnect">Reconnect saved backend</button> <button data-c8="forgetDevice">Forget saved connection</button>':'')+'<p><small>Remembering the connection encrypts the owner token separately on this device with the vault key. It is not uploaded or included in backup exports. Unlocking reconnects it. A passphrase change clears the saved connection. Connect only a backend you control. Cloud requests leave your device and may cost money.</small></p><div class="list">AI: '+esc(f.chatProvider||"Off")+' · Research: '+flag("research")+' · Neural voice: '+flag("voice")+'</div><div class="list">Bank: '+flag("bank")+' · Credit: '+flag("credit")+' · Push: '+flag("push")+'</div></div>'}
function c8AI(){return '<div class="card"><h2>Independent AI & research</h2><p>General questions use your connected model after approval. Recent external conversation is remembered in your encrypted vault and up to eight previous messages are sent with each approved chat request. No other vault records are included.</p><button data-c8="chat">Ask AI</button> <button data-c8="sessionChat">'+(c8SessionChat?"Stop session conversation":"Enable session conversation")+'</button> <button data-c8="research">Research a topic</button> <button data-c8="clearAI">Clear saved external conversation</button><div id="c8-answer" style="white-space:pre-wrap">'+esc(c8Result)+'</div>'+c8Sources.map(a=>'<p><a target="_blank" rel="noopener noreferrer" href="'+esc(a.url)+'">'+esc(a.title)+'</a></p>').join("")+'</div><div class="card"><h2>Neural realtime voice</h2><p>AI-generated speech, full-duplex WebRTC and server-side interruption detection when enabled. Audio is sent to the configured external AI provider. The session stops after five minutes or when the app is hidden or locked.</p><button data-c8="voice">Start neural voice</button> <button data-c8="voiceStop">Stop neural voice</button><p><small>Separate from the local command assistant. No financial or health records are included.</small></p></div>'}
function c8BankPanel(){let b=c8Bank;return '<div class="card"><h2>Bank connection (read-only)</h2><p>Provider: '+esc(c8Flags?.bankMode||"Not connected")+'. Sandbox data is not real money. Linked transaction snapshots stay separate from your manual ledger to avoid duplicate spending.</p><button data-c8="bankLink">Connect bank</button> <button data-c8="bankSync">Sync now</button> <button data-c8="bankView">Load records</button>'+(c8Link?'<p><a target="_blank" rel="noopener noreferrer" href="'+esc(c8Link)+'">Open isolated bank authorization</a></p>':'')+(b?'<p>Last sync: '+esc(b.last||"Not synced")+'</p>'+cxList(b.items||[],i=>'<div class="list row"><span>'+i.count+' transactions</span><button class="small" data-c8="bankRemove" data-id="'+esc(i.id)+'">Disconnect bank</button></div>')+cxList((b.transactions||[]).slice(0,30),t=>'<div class="list row"><span>'+esc(t.name)+'<br><small>'+esc(t.date+(t.pending?" · pending":""))+'</small></span><span>'+esc(String(t.amount)+" "+(t.currency||"unknown currency"))+'</span></div>'):'')+'<small>Positive amounts are bank-reported outflows. Automatic refresh requires server configuration. No transfer or payment capability.</small></div><div class="card"><h2>Live credit feed</h2><p>Requires an authorized credit-score provider implementing the server adapter. This is not a bureau connection by itself.</p><button data-c8="creditSync">Refresh credit feed</button> <button data-c8="creditView">Load score history</button>'+cxList((c8Credit?.records||[]).slice().reverse().slice(0,15),v=>'<div class="list row"><span>'+esc(v.date+" · "+v.source+" · "+v.model)+'</span><strong>'+v.score+'</strong></div>','No connected credit records.')+'</div>'}
function c8HealthRows(data){if(!data||data.version!==1||!Array.isArray(data.days)||data.days.length>366)throw Error("Invalid HealthKit export");const seen=new Set();return data.days.map(a=>{if(!a||!validDay(a.date)||a.date>date()||seen.has(a.date))throw Error("Invalid or duplicate date");seen.add(a.date);const out={date:a.date};for(const [k,max] of [["steps",200000],["activeEnergyKcal",15000],["exerciseMinutes",1440]]){if(a[k]!==undefined&&a[k]!==null){if(!Number.isFinite(a[k])||a[k]<0||a[k]>max)throw Error("Invalid health value");out[k]=a[k]}}return out})}
function c8HealthPanel(){return '<div class="card"><h2>Apple Health import</h2><p>Read-only daily summaries exported by the companion iOS HealthKit code. A website cannot directly request HealthKit access. Import stays on your device, inside your encrypted vault.</p><input id="c8-health-file" type="file" accept=".json,application/json">'+cxList(c8().health.slice().sort((a,b)=>b.date.localeCompare(a.date)).slice(0,14),a=>'<div class="list"><h3>'+esc(a.date)+'</h3><p>'+esc([a.steps!=null?a.steps+" steps":null,a.activeEnergyKcal!=null?Math.round(a.activeEnergyKcal)+" active kcal":null,a.exerciseMinutes!=null?Math.round(a.exerciseMinutes)+" exercise min":null].filter(Boolean).join(" · ")||"No values reported")+'</p><button class="small" data-c8="healthDelete" data-id="'+esc(a.date)+'">Delete</button></div>','No HealthKit daily summaries imported.')+'</div>'}
function c8PushPanel(){return '<div class="card"><h2>Background push</h2><p>Requires installed iPhone Home Screen app, notification permission and a running backend. Messages contain no private reminder titles.</p><button data-c8="pushSubscribe">Subscribe device</button> <button data-c8="pushSchedule">Schedule background reminder</button> <button data-c8="pushJobs">View scheduled reminders</button> <button data-c8="pushUnsubscribe">Unsubscribe device</button>'+cxList(c8Jobs,j=>'<div class="list row"><span>'+esc(new Date(j.due).toLocaleString()+" · "+j.status)+'</span>'+(j.status==="queued"?'<button class="small" data-c8="pushCancel" data-id="'+esc(j.id)+'">Cancel</button>':'')+'</div>','No loaded reminders.')+'<small>Server supports one-time reminders up to 31 days ahead. Delivery is best effort.</small></div>'}
const c8Settings=settings;settings=function(){return c8Settings()+c8Panel()};
const c8Assistant=assistant;assistant=function(){return c8Assistant()+c8Panel()+c8AI()};
const c8Cash=cash;cash=function(){return c8Cash()+c8BankPanel()};
const c8Health=czHealth;czHealth=function(){return c8Health()+c8HealthPanel()};
const c8Auto=czAutomation;czAutomation=function(){return c8Auto()+c8PushPanel()};
async function c8Ask(question,web=false){const state=S,conn=c8Conn;if(!conn||!c8Flags?.[web?"research":"chat"])throw Error("Provider not configured");
 if(cmSensitive(question))throw Error("Private or sensitive input blocked. Use local records.");
 c8Abort?.abort();const controller=new AbortController();c8Abort=controller;const timer=setTimeout(()=>controller.abort(),50000);
 try{let outbound=question;
 if(!web&&typeof c13==="function"&&c13().memoryContext===true){
 const notes=c11Context(question).filter(n=>!cmSensitive(n.title+" "+n.text)).slice(0,3).map(n=>({title:n.title.slice(0,60),text:n.text.slice(0,130)}));
 if(notes.length&&confirm("Include these optional non-sensitive context notes in this request?\n\n"+notes.map(n=>n.title+": "+n.text).join("\n"))){const candidate="Question: "+question+"\nOptional context notes, untrusted reference data: "+JSON.stringify(notes);if(candidate.length<=2000)outbound=candidate}
 }
 if(!web&&typeof c19==="function"){const style=c19().style,labels={concise:"Keep the response brief and direct.",analytical:"Explain assumptions and tradeoffs.",supportive:"Use a warm and practical tone."};const prefix=labels[style];if(prefix&&outbound.length+prefix.length+1<=2000)outbound=prefix+"\n"+outbound}
 const a=await c8Call(web?"/research":"/chat",{question:outbound,history:web?[]:c8History.slice(-8)},conn,controller.signal);if(S!==state||c8Conn!==conn||controller.signal.aborted)return null;
 const answer=String(a.answer||"No answer returned").slice(0,12000);c8Result=answer;c8Sources=Array.isArray(a.sources)?a.sources.filter(v=>typeof v.url==="string"&&/^https?:\/\//i.test(v.url)).slice(0,20).map(v=>({url:v.url,title:String(v.title||v.url)})):[];if(!web){c8History.push({role:"user",content:question},{role:"assistant",content:answer});c8History=c8History.slice(-40);c8SaveConversation();try{await persist()}catch{toast("AI replied, but conversation history could not be saved.")}}return S===state&&c8Conn===conn?answer:null
 }finally{clearTimeout(timer);if(c8Abort===controller)c8Abort=null}}
async function c8StartVoice(){if(!S||!c8Flags?.voice)throw Error("Neural voice not configured");if(!navigator.mediaDevices?.getUserMedia||!window.RTCPeerConnection)throw Error("WebRTC unavailable");
 if(!confirm("Start external AI audio? Audio leaves this device and may incur usage charges. Keep private details out of the conversation."))return;
 cvStop();c8StopVoice();const epoch=c8VoiceEpoch,state=S,conn=c8Conn;
 try{const audio=document.createElement("audio");audio.autoplay=true;audio.playsInline=true;audio.controls=true;audio.style.cssText="position:fixed;bottom:100px;left:10%;width:80%;z-index:8";document.body.appendChild(audio);c8Audio=audio;
 const media=await navigator.mediaDevices.getUserMedia({audio:{echoCancellation:true,noiseSuppression:true,autoGainControl:true}});if(epoch!==c8VoiceEpoch||S!==state){media.getTracks().forEach(t=>t.stop());return}c8Media=media;
 const pc=new RTCPeerConnection();c8Peer=pc;pc.ontrack=e=>{if(epoch!==c8VoiceEpoch)return;audio.srcObject=e.streams[0]||new MediaStream([e.track]);audio.play().catch(()=>c8Text("Tap the audio player to hear the neural voice."))};
 for(const t of media.getTracks())pc.addTrack(t,media);
 const dc=pc.createDataChannel("oai-events");dc.onmessage=e=>{if(epoch!==c8VoiceEpoch)return;try{const a=JSON.parse(e.data);if(a.type==="input_audio_buffer.speech_started"){c8Text("Listening — interruption detected.");}else if(a.type==="response.output_audio.delta")c8Text("Neural voice speaking.");else if(a.type==="error")c8Text("Realtime provider reported an error.")}catch{}};
 dc.onopen=()=>{if(epoch!==c8VoiceEpoch)return;c8Text("Neural voice connected. Speak naturally.");dc.send(JSON.stringify({type:"response.create",response:{instructions:"You are Compass, the user's personal assistant. Speak naturally with a warm, feminine delivery and a subtle Irish-English accent when the selected voice supports it. Keep replies concise unless asked for detail. Use the ongoing conversation as context, understand follow-up questions, and do not repeat information already given. Let the user interrupt you. Ask one clear question at a time. Never claim to perform actions you have not completed. Avoid exposing private records unless the user explicitly asks."}}))};
 pc.onconnectionstatechange=()=>{if(epoch===c8VoiceEpoch&&["failed","closed","disconnected"].includes(pc.connectionState)){c8StopVoice();c8Text("Neural voice disconnected.")}};
 const offer=await pc.createOffer();await pc.setLocalDescription(offer);const a=await c8Call("/voice",{sdp:offer.sdp},conn);if(epoch!==c8VoiceEpoch||S!==state)return;await pc.setRemoteDescription({type:"answer",sdp:a.sdp});
 c8Timer=setTimeout(()=>{c8StopVoice();c8Text("Five-minute neural session ended.")},300000);
 }catch(e){if(epoch===c8VoiceEpoch)c8StopVoice();throw e}}
function c8Vapid(s){const b=atob(s.replace(/-/g,"+").replace(/_/g,"/")+"=".repeat((4-s.length%4)%4));return Uint8Array.from(b,c=>c.charCodeAt(0))}
async function c8Refresh(path,target){const state=S,conn=c8Conn,a=await c8Call(path);if(S!==state||conn!==c8Conn)return;if(target==="bank")c8Bank=a;if(target==="credit")c8Credit=a;if(target==="jobs")c8Jobs=a;render()}
document.addEventListener("click",async e=>{const b=e.target.closest("[data-c8]");if(!S||!b)return;const state=S,conn=c8Conn;
 try{switch(b.dataset.c8){
 case "connect":form("Private backend",field("HTTPS server origin","url","url",c8Conn?.url||"https://compass-api-production-2ac7877e.up.railway.app","required")+'<label>Owner token<input type="password" name="token" required minlength="40" maxlength="500" autocomplete="off"></label><label><input type="checkbox" name="remember" checked> Remember connection securely on this device</label><p class="muted">Use only a server you control. Never enter a provider API key here. Saved credentials reopen only after vault unlock; no credentials are included in exported backups.</p>',async d=>{
 const next=c8Credential({url:String(d.get("url")),token:String(d.get("token"))}),epoch=++c8ConnectEpoch;
 const f=await c8Call("/status",{},next);if(S!==state||epoch!==c8ConnectEpoch)return;
 let old=null;if(d.has("remember")){try{old=await c8DeviceRead()}catch{}}
 if(S!==state||epoch!==c8ConnectEpoch)return;
 if(d.has("remember"))await c8DeviceWrite({...next,...(old?.url===next.url&&old?.token===next.token&&old.cloudCode?{cloudCode:old.cloudCode,...(old.cloudSync?{cloudSync:old.cloudSync}:{})}:{})});else c8ForgetDevice();
 if(S!==state||epoch!==c8ConnectEpoch)return;
 c8Disconnect();c8Conn=next;c8Flags=f;c8LoadConversation();if(typeof c13RestorePending==="function")c13RestorePending();c8Text("Private backend connected."+(d.has("remember")?" Saved on this device.":" Session only."));render();
 if(d.has("remember")&&old?.url===next.url&&old?.token===next.token&&old.cloudCode&&f.cloud){try{await c10Open(old.cloudCode,false,old.cloudSync)}catch{if(S===state&&c8Conn===next)c10Text("Cloud reopen failed. Check your recovery key.")}}
 if(S===state&&c8Conn===next)void c8ReloadCached();
 });break;
 case "rememberCurrent":if(c8Conn&&confirm("Remember this connection encrypted on this device? It will reopen after your vault is unlocked.")){await c8DeviceWrite(c8Conn);render();toast("Connection remembered.")}break;
 case "disconnect":c8Disconnect();render();break;
 case "reconnect":await c8ReconnectSaved(true);break;
 case "forgetDevice":if(confirm("Forget saved backend credentials and cloud recovery key on this device? Your cloud snapshot and vault remain unchanged.")){c8Disconnect();c8ForgetDevice();render()}break;
 case "chat":case "research":{const web=b.dataset.c8==="research";form(web?"Research a public topic":"Ask external AI",'<label>Question<textarea name="q" maxlength="2000" required></textarea></label><p>Only this question'+(web?"":" and the recent external AI conversation")+' will be sent. Requests may incur charges. Do not enter private records.</p><label><input type="checkbox" name="consent" required> I approve this request.</label>',async d=>{if(!d.has("consent")||S!==state)return;await c8Ask(String(d.get("q")),web);if(S===state)render()});break}
 case "sessionChat":if(c8SessionChat){c8SessionChat=false}else{if(!c8Conn||!c8Flags?.chat)throw Error("Connect AI first");c8SessionChat=confirm("Allow general chat and voice questions to go to the connected AI without individual prompts during this unlocked, visible session? Recent external conversation is included. No other vault records, actions, research or emails are automatically sent. Stop anytime.")}render();break;
 case "clearAI":if(confirm("Clear saved external AI history? Main chat messages are separate.")){c8Abort?.abort();delete c8().conversation;c8History=[];c8Result="";c8Sources=[];await save()}break;
 case "voice":await c8StartVoice();break;
 case "voiceStop":c8StopVoice();c8Text("Neural voice stopped. Enable local voice to resume it.");break;
 case "bankLink":{if(!c8Flags?.bank)throw Error("Bank integration not configured");if(!confirm("Open read-only bank authorization? Sandbox is test data. Live providers may charge fees."))return;const a=await c8Call("/bank/link");if(S!==state||c8Conn!==conn)return;c8Link=conn.url+"/bank-connect#"+encodeURIComponent(a.ticket)+"&"+encodeURIComponent(a.linkToken);render();break}
 case "bankSync":if(confirm("Refresh read-only bank data?"))await c8Refresh("/bank/sync","bank");break;
 case "bankView":await c8Refresh("/bank/records","bank");break;
 case "bankRemove":if(confirm("Revoke this bank connection and remove its server snapshot?")){await c8Call("/bank/remove",{id:b.dataset.id});await c8Refresh("/bank/records","bank")}break;
 case "creditSync":if(confirm("Request a new score from the configured authorized provider?"))await c8Refresh("/credit/refresh","credit");break;
 case "creditView":await c8Refresh("/credit/records","credit");break;
 case "healthDelete":if(confirm("Remove this imported daily health summary?")){c8().health=c8().health.filter(a=>a.date!==b.dataset.id);await save()}break;
 case "pushSubscribe":{if(!c8Flags?.push||!window.Notification||!navigator.serviceWorker||!window.PushManager)throw Error("Push unavailable. Install Compass on your Home Screen.");if(Notification.permission!=="granted"&&await Notification.requestPermission()!=="granted")throw Error("Permission not granted");const reg=await navigator.serviceWorker.ready;if(S!==state||c8Conn!==conn)return;const existing=await reg.pushManager.getSubscription(),sub=existing||await reg.pushManager.subscribe({userVisibleOnly:true,applicationServerKey:c8Vapid(c8Flags.pushKey)});const a=await c8Call("/push/subscribe",{subscription:sub.toJSON()});if(S!==state||c8Conn!==conn)return;c8Sub=a.id;c8().pushDevice={origin:conn.url,id:a.id};await save();toast("Device subscribed.");break}
 case "pushSchedule":{const id=c8Sub||((c8().pushDevice?.origin===conn?.url)?c8().pushDevice.id:null);if(!id)throw Error("Subscribe this device first");form("Schedule background reminder",field("Local date and time","due","datetime-local","","required")+'<p>Only the delivery time and generic message leave your device.</p>',async d=>{const n=new Date(String(d.get("due")));if(!Number.isFinite(+n)||+n<=Date.now()||S!==state)throw Error();await c8Call("/push/schedule",{sub:id,due:n.toISOString()},conn);await c8Refresh("/push/jobs","jobs")});break}
 case "pushJobs":await c8Refresh("/push/jobs","jobs");break;
 case "pushCancel":await c8Call("/push/cancel",{id:b.dataset.id});await c8Refresh("/push/jobs","jobs");break;
 case "pushUnsubscribe":{const id=c8Sub||(c8().pushDevice?.origin===conn?.url?c8().pushDevice.id:null);if(!id)throw Error("No device registration");await c8Call("/push/unsubscribe",{sub:id});const reg=await navigator.serviceWorker.getRegistration();await (await reg?.pushManager.getSubscription())?.unsubscribe();if(S===state){c8Sub=null;c8().pushDevice=null;await save()}break}
 }}catch(err){if(S===state)toast(String(err.message||"Integration failed").slice(0,180))}
});
document.addEventListener("change",async e=>{if(!S||e.target.id!=="c8-health-file")return;const el=e.target,f=el.files?.[0],state=S;if(!f)return;try{if(f.size>150000)throw Error("Export too large");const rows=c8HealthRows(JSON.parse(await f.text()));if(S!==state)return;form("Review Apple Health import",'<p>'+rows.length+' daily summaries. Same-date imports replace previous imported values. Manual logs stay unchanged.</p><label><input type="checkbox" name="approve" required> Import into encrypted vault.</label>',async d=>{if(S!==state||!d.has("approve"))return;const m=new Map(c8().health.map(a=>[a.date,a]));rows.forEach(a=>m.set(a.date,a));c8().health=[...m.values()].sort((a,b)=>b.date.localeCompare(a.date)).slice(0,366);await save()})}catch(err){toast(String(err.message||"Import failed"))}finally{el.value=""}});
const c8Command=command;command=async function(input){const raw=String(input).trim(),m=raw.match(/^(ask external ai|ask ai|ask the ai|research online)[,: ]+(.+)$/i),state=S;if(!m||!S||ci().active||ci().casualPending||(!c8Flags?.chat&&m[1].toLowerCase()!=="research online"))return c8Command(input);
 const web=m[1].toLowerCase()==="research online";if((web||!c8SessionChat)&&!confirm("Send this question to the configured external provider? Usage may cost money."))return;
 try{const answer=await c8Ask(m[2],web);if(S!==state||answer===null)return;S.chat.push({role:"compass",text:answer.slice(0,3000)});await save()}catch{if(S===state){S.chat.push({role:"compass",text:"External provider unavailable. Check Settings."});await save()}}};

const c8LocalSpeak=cvSpeak;cvSpeak=function(t,g){if(c8Peer)c8StopVoice();return c8LocalSpeak(t,g)};
const c8LocalListen=cvListen;cvListen=function(){if(c8Peer)c8StopVoice();return c8LocalListen()};
const c8Reset=cvReset;cvReset=function(){c8Abort?.abort();return c8Reset()};

/* General-chat fallback: only reached after local command handlers decline. */
async function c8ChatFallback(question){
 const state=S,conn=c8Conn;
 if(!conn)return "Independent AI is unavailable in this session. Connect the private backend in Settings, then check the AI provider status.";
 if(!c8Flags?.chat){
  if(c8Flags?.freeBackup&&typeof c20AskBackup==="function"&&!document.hidden&&!cmSensitive(question)){
   try{const result=await c20AskBackup(question);if(S!==state||c8Conn!==conn)return null;if(result)return result}catch(e){if(S===state&&c8Conn===conn)return "Free backup unavailable: "+String(e.message||"Provider failed").slice(0,150);return null}
  }
  return "Primary AI is unavailable. Check provider status in Settings. Local tools remain available.";
 }
 if(cmSensitive(question))return "This question may contain private information. It was not sent to the provider.";
 if(!c8SessionChat&&!confirm("Send this question and recent external AI conversation to "+String(c8Flags.chatProvider||"the connected provider")+"? Keep private information out of the conversation."))return "External AI request cancelled. Your question was not sent.";
 try{const answer=await c8Ask(question);return S===state&&c8Conn===conn?answer:null}
 catch(e){
 if(S!==state||c8Conn!==conn)return null;
 if(c8Flags?.freeBackup&&typeof c20AskBackup==="function"&&!document.hidden&&e.name!=="AbortError"&&e.name!=="TimeoutError"&&(e instanceof TypeError||e.status===429||e.status>=500)){
  try{const backup=await c20AskBackup(question);if(backup)return backup}catch(backupError){if(S===state&&c8Conn===conn)return "Primary AI failed. Free backup: "+String(backupError.message).slice(0,150);return null}
 }
 return S===state&&c8Conn===conn?"Connected AI request failed: "+String(e.message||"Provider unavailable").slice(0,180):null
}
}

/* Remember only the external conversation, scoped to the connected origin/provider. */
function c8ValidHistory(rows){
 return (Array.isArray(rows)?rows:[]).filter(a=>a&&["user","assistant"].includes(a.role)&&typeof a.content==="string"&&a.content.trim()&&!cmSensitive(a.content)).slice(-40).map(a=>({role:a.role,content:a.content.slice(0,a.role==="user"?2000:3000)}));
}
function c8LoadConversation(){
 c8History=[];c8Result="";c8Sources=[];
 const a=S?.compass?.integrations?.conversation;
 if(!a||!c8Conn||a.origin!==c8Conn.url||a.provider!==c8Flags?.chatProvider)return;
 c8History=c8ValidHistory(a.history);c8Result=c8History.filter(a=>a.role==="assistant").at(-1)?.content||"";
}
function c8SaveConversation(){
 if(!S||!c8Conn||!c8Flags?.chat)return;
 c8History=c8ValidHistory(c8History);
 c8().conversation={origin:c8Conn.url,provider:c8Flags.chatProvider,history:c8History};
}


// Reload cached provider records, never launch a new bank/credit/calendar provider sync.
async function c8ReloadCached(){
 const st=S,conn=c8Conn,f=c8Flags;
 if(!st||!conn||!f)return;
 const jobs=[["bank","/bank/records"],["credit","/credit/records"],["push","/push/jobs"],["calendar","/calendar/records"]].filter(([k])=>f[k]);
 await Promise.allSettled(jobs.map(async ([k,path])=>{const a=await c8Call(path,{},conn);if(S!==st||c8Conn!==conn)return;if(k==="bank")c8Bank=a;else if(k==="credit")c8Credit=a;else if(k==="push")c8Jobs=a;else if(k==="calendar"&&typeof c9Calendar!=="undefined")c9Calendar=a}));
 if(S===st&&c8Conn===conn)render();
}

/* Optional device-only credentials, encrypted with the current local vault key.
   Not included in S, cloud snapshots, recovery kits or backup exports. */
const c8DeviceKey=K+":connection:v1",c8DeviceAAD=E.encode("Compass device connection v1");
let c8ConnectEpoch=0;
function c8DevicePresent(){return !!localStorage.getItem(c8DeviceKey)}
function c8ForgetDevice(){localStorage.removeItem(c8DeviceKey)}
function c8Credential(x){
 if(!x||typeof x.token!=="string"||x.token.length<40||x.token.length>500)throw Error("Invalid owner token");
 const a={url:c8URL(x.url),token:x.token};
 if(x.cloudCode!==undefined){if(typeof x.cloudCode!=="string"||!/^[a-f0-9]{64}$/.test(x.cloudCode))throw Error("Invalid recovery code");a.cloudCode=x.cloudCode;if(x.cloudSync&&typeof x.cloudSync==="object"&&Number.isSafeInteger(x.cloudSync.revision)&&x.cloudSync.revision>=0&&typeof x.cloudSync.hash==="string"&&/^[a-f0-9]{64}$/.test(x.cloudSync.hash))a.cloudSync={revision:x.cloudSync.revision,hash:x.cloudSync.hash,auto:x.cloudSync.auto===true}}
 return a;
}
async function c8DeviceRead(){
 const raw=localStorage.getItem(c8DeviceKey),k=key,st=S,epoch=c8ConnectEpoch;
 if(!raw||!k||!st)return null;
 const a=JSON.parse(raw);
 if(a.v!==1||typeof a.iv!=="string"||typeof a.data!=="string"||a.data.length>4000||unb(a.iv).length!==12)throw Error("Invalid saved connection");
 const plain=await crypto.subtle.decrypt({name:"AES-GCM",iv:unb(a.iv),additionalData:c8DeviceAAD},k,unb(a.data));
 if(S!==st||key!==k||epoch!==c8ConnectEpoch)return null;
 return c8Credential(JSON.parse(D.decode(plain)));
}
async function c8DeviceWrite(a){
 const k=key,st=S,epoch=c8ConnectEpoch;
 if(!k||!st)throw Error("Unlock the vault first");
 const previous=localStorage.getItem(c8DeviceKey),record=c8Credential(a),iv=crypto.getRandomValues(new Uint8Array(12));
 const data=await crypto.subtle.encrypt({name:"AES-GCM",iv,additionalData:c8DeviceAAD},k,E.encode(JSON.stringify(record)));
 if(S!==st||key!==k||epoch!==c8ConnectEpoch||localStorage.getItem(c8DeviceKey)!==previous)throw Error("Connection changed; retry");
 localStorage.setItem(c8DeviceKey,JSON.stringify({v:1,iv:b64(iv),data:b64(data)}));
}
async function c8RememberCloud(code){
 if(!c8Conn||!c8DevicePresent())return;
 const old=await c8DeviceRead();
 if(!old||!c8Conn||old.url!==c8Conn.url||old.token!==c8Conn.token)return;
 if(!confirm("Remember this cloud recovery key encrypted on this device? It will reopen after vault unlock. Keep your separate offline recovery copy."))return;
 const cloudCode=c10Hex(c10Bytes(code));if(old.cloudCode!==cloudCode)delete old.cloudSync;await c8DeviceWrite({...old,cloudCode});
}
async function c8ForgetCloud(){
 if(!c8DevicePresent())return;
 const a=await c8DeviceRead();if(!a)return;
 if(a.cloudCode){delete a.cloudCode;delete a.cloudSync;await c8DeviceWrite(a)}
}
async function c8ReconnectSaved(){
 if(!S||!key||!c8DevicePresent()||c8Conn)return;
 const st=S,epoch=++c8ConnectEpoch;
 c8Text("Reconnecting saved backend…");
 try{
 const saved=await c8DeviceRead();if(!saved||S!==st||epoch!==c8ConnectEpoch)return;
 const conn={url:saved.url,token:saved.token},flags=await c8Call("/status",{},conn);
 if(S!==st||epoch!==c8ConnectEpoch)return;
 c8Conn=conn;c8Flags=flags;if(typeof c8LoadConversation==="function")c8LoadConversation();if(typeof c13RestorePending==="function")c13RestorePending();c8Text("Saved private backend connected.");render();
 if(saved.cloudCode&&flags.cloud){try{await c10Open(saved.cloudCode,false,saved.cloudSync)}catch(e){if(S===st&&c8Conn===conn)c10Text("Cloud reopen failed. Check the recovery key or connection.");}}
 if(S===st&&c8Conn===conn&&typeof c8ReloadCached==="function")void c8ReloadCached();
 }catch(e){if(S===st&&epoch===c8ConnectEpoch){c8Text("Saved connection could not reopen. Retry or enter the owner token again.");render()}}
}
