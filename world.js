/* Compass world tools. External operations require explicit user action. */
let c13Mail=[],c13Message=null,c13Balances=null,c13Busy=false,c13Epoch=0;
const c13Disconnect=c8Disconnect;c8Disconnect=function(){c13Epoch++;c13Mail=[];c13Message=null;c13Balances=null;c13Busy=false;return c13Disconnect()};
function c13(){return cx().world??={drafts:[],runs:[],memoryContext:false}}
function c13Phone(raw){const n=String(raw).trim().replace(/[(). -]/g,"");if(!/^\+?[0-9]{7,15}$/.test(n))throw Error("Enter a phone number with 7–15 digits.");return n}
function c13Email(b){const to=String(b.to||"").trim(),subject=String(b.subject||"").trim(),body=String(b.body||"");if(to.length>254||!/^[^\s@,;<>]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,63}$/.test(to)||!subject||subject.length>180||/[\r\n\0]/.test(subject)||!body.trim()||body.length>12000||body.includes("\0"))throw Error("Enter a recipient, subject and message.");return {to,subject,body}}
function c13MailPanel(){const x=c13();return '<div class="card"><h2>Email workspace</h2><p>Gmail read: '+(c8Flags?.gmail?"Configured":"Off")+' · Send: '+(c8Flags?.gmailSend?"Configured":"Off")+'. Mail is never sent to the AI automatically.</p><button data-c13="inbox">Load five inbox messages</button> <button data-c13="draft">New local email draft</button>'+cxList(c13Mail,m=>'<div class="list"><h3>'+esc(m.subject)+'</h3><small>'+esc(m.from+" · "+m.date)+'</small><p>'+esc(m.snippet)+'</p><button data-c13="read" data-id="'+esc(m.id)+'">Read plain text</button></div>','Inbox not loaded.')+(c13Message?'<div class="list"><h3>'+esc(c13Message.subject)+'</h3><p style="white-space:pre-wrap">'+esc(c13Message.body)+'</p><button data-c13="closeMail">Close message</button></div>':'')+'<h3>Encrypted local drafts</h3>'+cxList(x.drafts.slice().reverse(),d=>'<div class="list"><h3>'+esc(d.subject)+'</h3><small>'+esc(d.to+" · "+d.status)+'</small><p style="white-space:pre-wrap">'+esc(d.body)+'</p>'+(d.status==="Draft"?'<button data-c13="send" data-id="'+esc(d.id)+'">Review & send via Gmail</button> <button data-c13="mailApp" data-id="'+esc(d.id)+'">Open Mail composer</button> ':'')+(d.status==="Sending"||d.status==="Unknown"?'<p>Delivery uncertain. Check Gmail Sent before creating a new draft. No automatic retry.</p>':'')+'<button data-c13="removeDraft" data-id="'+esc(d.id)+'">Remove local draft</button></div>','No drafts saved.')+'</div>'}
function c13DevicePanel(){return '<div class="card"><h2>iPhone actions</h2><p>Open the system Phone, Messages or a Shortcut you already created. iOS controls confirmation and execution. Compass never dials or sends in the background.</p><button data-c13="call">Prepare phone call</button> <button data-c13="sms">Open Messages</button> <button data-c13="shortcut">Run saved Shortcut</button><p id="c13-device-link"></p></div>'}
function c13MemoryPanel(){return '<div class="card"><h2>Long-term AI context</h2><p>Memory vault facts stay local. Optional non-sensitive context notes in Action Studio can be selected for each approved external AI request. No automatic full-vault upload.</p><button data-c13="memory">'+(c13().memoryContext?"Disable":"Enable")+' optional context suggestions</button><button data-c11="note">Add a context note</button><p>Saved external conversation already retains up to 40 messages, with eight recent messages used per approved request.</p></div>'}
function c13WorkflowPanel(){return '<div class="card"><h2>Workflow execution</h2><p>Generate a multi-step action plan from chat. Review its exact records before applying all steps. External sends, purchases, payments and bookings never run as part of these workflows.</p><button data-c11="plan">Generate plan</button> '+(c11Draft?.actions?.length?'<button data-c13="runPlan">Review & apply all '+c11Draft.actions.length+' steps</button>':'<p>No pending action plan.</p>')+'<h3>Completed workflow runs</h3>'+cxList(c13().runs.slice().reverse().slice(0,10),r=>'<div class="list">'+esc(r.day+" · "+r.count+" approved records")+'</div>','None yet.')+'</div>'}
function c13PushPanel(){const now=Date.now(),upcoming=cz().reminders.filter(r=>r.enabled!==false&&r.repeat==="once"&&Date.parse(r.day+"T"+r.time)>now&&Date.parse(r.day+"T"+r.time)<=now+31*86400000);return '<div class="card"><h2>Background reminder bridge</h2><p>Requires a subscribed Home Screen app and enabled, awake backend. Schedule a generic notification from an existing one-time reminder. Reminder titles stay local.</p>'+cxList(upcoming.slice(0,15),r=>'<div class="list"><span>'+esc(r.title+" · "+r.day+" "+r.time)+'</span><button data-c13="push" data-id="'+esc(r.id)+'">Schedule background alert</button></div>','No eligible upcoming one-time reminders.')+'</div>'}
function c13BankPanel(){return '<div class="card"><h2>Connected account balances</h2><p>Read-only cached provider balances, not guaranteed real-time. No transfers. Sandbox figures are fake.</p><button data-c13="balances">Fetch account balances</button>'+(c13Balances?'<small>'+esc(c13Balances.readAt||"")+'</small>'+cxList(c13Balances.accounts||[],a=>'<div class="list"><h3>'+esc(a.name+" · "+a.mask)+'</h3><p>Current: '+esc(a.current===null?"Unavailable":String(a.current)+" "+(a.currency||""))+' · Available: '+esc(a.available===null?"Unavailable":String(a.available)+" "+(a.currency||""))+'</p></div>'):'')+'</div>'}
function c13HealthPanel(){const days=c8().health||[],recent=days.filter(a=>a.date>=c7DayOffset(date(),-6)&&a.date<=date());const sum=k=>recent.filter(a=>Number.isFinite(a[k])).reduce((n,a)=>n+a[k],0),count=k=>recent.filter(a=>Number.isFinite(a[k])).length;return '<div class="card"><h2>Imported Apple Health · seven days</h2><div class="grid">'+metric("Steps",Math.round(sum("steps")),count("steps")+" reported days")+metric("Active energy",Math.round(sum("activeEnergyKcal"))+" kcal",count("activeEnergyKcal")+" reported days")+metric("Exercise",Math.round(sum("exerciseMinutes"))+" min",count("exerciseMinutes")+" reported days")+'</div><p>Read-only HealthKit export via the native companion. Missing days are not zero activity. Automatic background HealthKit sync requires a signed native app.</p></div>'}
function c13CleanReply(s){return String(s).replace(/\*\*([^*]+)\*\*/g,"$1").replace(/^#{1,6}\s+/gm,"").replace(/^\s*[-*]\s+/gm,"• ").trim()}
const c13Ask=c8Ask;c8Ask=async function(question,web=false){const r=await c13Ask(question,web);if(r===null)return null;if(!web)c8Result=c13CleanReply(r);return web?r:c13CleanReply(r)};
const c13Assistant=assistant;assistant=function(){return c13Assistant()+c13WorkflowPanel()+c13MailPanel()+c13DevicePanel()+c13MemoryPanel()};
const c13Planner=cxPlanner;cxPlanner=function(){return c13Planner()+'<div class="card"><h2>Publish to connected calendar</h2><p>Local entries stay local unless you explicitly publish one. Google Calendar authorization and write permission required.</p><button data-c9="calPublish">Publish selected event</button><button data-c9="calRefresh">Refresh connected calendar</button></div>'};
const c13Auto=czAutomation;czAutomation=function(){return c13Auto()+c13WorkflowPanel()+c13PushPanel()};
const c13Cash=cash;cash=function(){return c13Cash()+c13BankPanel()};
const c13Health=czHealth;czHealth=function(){return c13Health()+c13HealthPanel()};
const c13Memory=cxMemory;cxMemory=function(){return c13Memory()+c13MemoryPanel()};
const c13Settings=settings;settings=function(){return c13Settings()+'<div class="card"><h2>World integrations · build 14</h2><p>Public search: '+(c8Flags?.webSearch?"Brave web":c8Flags?.publicResearch?"Wikipedia knowledge":c8Flags?.research?"Configured":"Off")+' · Gmail: '+(c8Flags?.gmail?"Configured":"Off")+' · Calendar: '+(c8Flags?.calendar?"Configured":"Off")+' · Push: '+(c8Flags?.push?"Configured":"Off")+' · Bank: '+(c8Flags?.bank?"Configured":"Off")+'</p><p>Provider accounts and permissions must be configured separately. No new paid provider is automatically enabled.</p><button data-page="assistant">Open world tools</button></div>'};
function c13DeviceLink(kind,value){if(kind==="shortcut"&&typeof c18Allowed==="function"&&!c18Allowed("shortcuts"))throw Error("iPhone Shortcuts paused in Permissions center.");const el=$("c13-device-link");if(!el)return;const url=kind==="shortcut"?"shortcuts://run-shortcut?name="+encodeURIComponent(value):(kind==="call"?"tel:":"sms:")+c13Phone(value);const a=document.createElement("a");a.href=url;if(kind==="shortcut")a.dataset.c18Shortcut="direct";a.textContent=kind==="shortcut"?"Open selected Shortcut":kind==="call"?"Open Phone confirmation":"Open Messages composer";el.replaceChildren(a)}
async function c13RunPlan(){
 const st=S,actions=c11Draft?.actions?.map(a=>c11Action(a,date()));if(!actions?.length)throw Error("Generate a plan first.");
 if(!confirm("Apply all of these local actions?\n\n"+actions.map(c11Describe).join("\n")+"\n\nNo external services will be changed."))return;
 const x=cx(),z=cz(),intel=c11(),w=c13(),before={tasks:S.tasks.slice(),events:x.events.slice(),memories:x.memories.slice(),reminders:z.reminders.slice(),approvals:intel.approvals.slice(),runs:w.runs.slice()};
 const draft=c11Draft;
 try{for(const a of actions)c11Apply(a);w.runs.push({id:uid(),day:date(),count:actions.length});w.runs=w.runs.slice(-100);c11Draft=null;delete intel.pending;await persist();if(S===st){render();toast("Approved workflow saved.")}}
 catch(e){if(S===st){S.tasks=before.tasks;x.events=before.events;x.memories=before.memories;z.reminders=before.reminders;intel.approvals=before.approvals;w.runs=before.runs;c11Draft=draft;intel.pending=draft?.actions||[];render()}throw e}
}
document.addEventListener("click",async e=>{
 const b=e.target.closest("[data-c13]");if(!b||!S)return;const st=S,conn=c8Conn,epoch=c13Epoch,x=c13(),id=b.dataset.id;
 if(c13Busy)return;
 try{switch(b.dataset.c13){
 case "inbox":if(!c8Flags?.gmail)throw Error("Gmail authorization required");if(!confirm("Load five inbox messages from your connected Gmail account?"))return;c13Busy=true;{const a=await c8Call("/gmail/inbox");if(S===st&&conn===c8Conn){c13Mail=a.messages||[];render()}}break;
 case "read":if(!c8Flags?.gmail)throw Error("Gmail authorization required");c13Busy=true;{const a=await c8Call("/gmail/read",{id});if(S===st&&conn===c8Conn){c13Message=a;render()}}break;
 case "closeMail":c13Message=null;render();break;
 case "draft":form("Local email draft",field("To","to","email","","required maxlength='254'")+field("Subject","subject","text","","required maxlength='180'")+'<label>Message<textarea name="body" required maxlength="12000"></textarea></label><p>Stored in your encrypted vault. Nothing is sent.</p>',async d=>{if(S!==st)return;if(x.drafts.length>=40)throw Error("Draft limit reached");x.drafts.push({id:uid(),...c13Email(Object.fromEntries(d)),status:"Draft"});await save()});break;
 case "removeDraft":if(confirm("Remove this local draft? This will not delete anything in Gmail.")){x.drafts=x.drafts.filter(a=>a.id!==id);await save()}break;
 case "mailApp":{const d=x.drafts.find(a=>a.id===id);if(!d)return;const v=c13Email(d);if(confirm("Open your Mail app with this draft? You will send it there."))location.href="mailto:"+encodeURIComponent(v.to)+"?subject="+encodeURIComponent(v.subject)+"&body="+encodeURIComponent(v.body);break}
 case "send":{if(!c8Flags?.gmailSend)throw Error("Gmail send permission not enabled");const d=x.drafts.find(a=>a.id===id&&a.status==="Draft");if(!d)return;const v=c13Email(d);if(!confirm("Send this exact email via Gmail?\nTo: "+v.to+"\nSubject: "+v.subject+"\n\n"+v.body))return;c13Busy=true;d.requestId=crypto.randomUUID();d.status="Sending";await persist();if(S!==st||conn!==c8Conn)return;try{const a=await c8Call("/gmail/send",{...v,requestId:d.requestId,confirm:"SEND EXACT EMAIL"},conn);if(S!==st||conn!==c8Conn)return;d.status=a.sent?"Sent":"Unknown";d.sentId=a.id||null;await save()}catch{if(S===st){d.status="Unknown";await save()}throw Error("Delivery uncertain. Check Gmail Sent before trying again.")}break}
 case "call":case "sms":{const kind=b.dataset.c13;form("Prepare device action",field("Phone number","number","tel","","required"),async d=>{if(S!==st)return;c13DeviceLink(kind,String(d.get("number")))});break}
 case "shortcut":form("Run an existing iPhone Shortcut",field("Exact Shortcut name","name","text","","required maxlength='100'"),async d=>{if(S===st){const name=String(d.get("name")).trim();if(!name||name.length>100)throw Error("Enter an existing Shortcut name");c13DeviceLink("shortcut",name)}});break;
 case "memory":x.memoryContext=!x.memoryContext;await save();break;
 case "runPlan":c13Busy=true;await c13RunPlan();break;
 case "push":{if(!c8Flags?.push)throw Error("Background push is not enabled");const r=cz().reminders.find(a=>a.id===id&&a.repeat==="once"),sub=c8().pushDevice?.origin===conn?.url?c8().pushDevice.id:null;if(!r||!sub)throw Error("Subscribe this device first");const due=new Date(r.day+"T"+r.time).toISOString();if(r.pushJob)throw Error("A background alert has already been scheduled for this reminder");if(!confirm("Schedule a generic background alert at "+r.day+" "+r.time+"?"))return;c13Busy=true;const a=await c8Call("/push/schedule",{sub,due,requestId:r.id},conn);if(S===st&&conn===c8Conn){r.pushJob=a.id;await save()}break}
 case "balances":if(!c8Flags?.bank)throw Error("Read-only bank provider not configured");if(!confirm("Fetch cached balances from the connected bank provider? Provider fees may apply."))return;c13Busy=true;{const a=await c8Call("/bank/balances");if(S===st&&conn===c8Conn){c13Balances=a;render()}}break;
 }}catch(err){if(S===st)toast(String(err.message||"Operation failed").slice(0,180))}finally{if(epoch===c13Epoch)c13Busy=false}
});


/* Reliable local command router: app records are the source of truth. */
function c14Text(raw){return String(raw).trim().replace(/^(?:(?:hey|yo|okay|ok)\s+)?compass[,: ]+/i,"").replace(/^(?:please\s+|can you\s+|could you\s+|would you\s+)/i,"").trim().replace(/[.!?]+$/,"").trim()}
function c14Number(v){if(/^\d+$/.test(v))return Number(v);const n={one:1,two:2,three:3,four:4,five:5,six:6,seven:7,eight:8,nine:9,ten:10,eleven:11,twelve:12,fifteen:15,twenty:20,thirty:30,forty:40,fortyfive:45,sixty:60};return n[v.toLowerCase().replace(/[- ]/g,"")]??NaN}
function c14Time(v){const m=String(v).trim().match(/^(\d{1,2})(?::(\d{2}))?\s*(a\.?m\.?|p\.?m\.?)?$/i);if(!m)return null;let h=Number(m[1]),min=Number(m[2]||0);if(min>59)return null;if(m[3]){if(h<1||h>12)return null;h=h%12+(/^p/i.test(m[3])?12:0)}else if(h>23||(!m[2]&&h<=12))return null;return String(h).padStart(2,"0")+":"+String(min).padStart(2,"0")}
function c14Day(now,offset){return date(new Date(now.getFullYear(),now.getMonth(),now.getDate()+offset,12))}
function c14Parse(raw,now=new Date()){
 const t=c14Text(raw),today=c14Day(now,0),tomorrow=c14Day(now,1);let m;
 if((m=t.match(/^(?:remember|save (?:this|a memory)|don't forget)\s*[:,]?\s+(?:that\s+)?(.+)$/i)))return {kind:"memory",text:m[1].trim()};
 if(/^(?:what do you remember about me|what do you remember|show my memories|list my memories)$/i.test(t))return {kind:"recallAll"};
 if((m=t.match(/^(?:what(?:'s| is| are) my|what do you (?:know|remember) about|what did i tell you about|recall|find memory)\s+(.+)$/i)))return {kind:"recall",query:m[1].trim()};
 if(/^(?:add|create|make|set)\s+(?:me\s+)?(?:a\s+)?(?:new\s+)?(?:task|to-do|todo|priority)$/i.test(t))return {kind:"taskForm"};
 if((m=t.match(/^(?:add|create|make|set)\s+(?:me\s+)?(?:a\s+)?(?:task|to-do|todo|priority)\s*[: ,]+\s*(?:to\s+)?(.+)$/i))){
  let title=m[1],day=today;const d=title.match(/\s+(?:due\s+|on\s+)?(today|tomorrow|\d{4}-\d{2}-\d{2})$/i);
  if(d){day=d[1].toLowerCase()==="tomorrow"?tomorrow:d[1].toLowerCase()==="today"?today:d[1];title=title.slice(0,d.index).trim()}
  if(/\b(?:every|next\s+\w+|in\s+\d+\s+days?|at\s+\d)\b/i.test(title)||!validDay(day)||day<today)return {kind:"complex"};
  return {kind:"task",title,date:day};
 }
 if(/^(?:list|show)(?: me)?(?: all)?(?: my)? (?:tasks|to-dos|priorities)(?: (today|tomorrow))?$/i.test(t))return {kind:"tasks",date:/tomorrow$/i.test(t)?tomorrow:/today$/i.test(t)?today:null};
 if(/^(?:show|list)(?: me)?(?: my)? reminders$/i.test(t))return {kind:"reminders"};
 if((m=t.match(/^(?:remind me(?:\s+to)?|(?:set|create|add) (?:me )?(?:a )?reminder(?:\s+to|\s+for)?)\s*[: ,]+\s*(.+)$/i))){
  let rest=m[1],title,day,time,repeat="once",v;
  if((v=rest.match(/^(?:in\s+)?(\d+|[a-z]+(?:-[a-z]+)?)\s+(minutes?|hours?)(?:\s+from now)?$/i)))rest="Check Compass in "+v[1]+" "+v[2];
  if((v=rest.match(/^(.+?)\s+in\s+(\d+|[a-z]+(?:-[a-z]+)?)\s+(minutes?|hours?)$/i))||(v=rest.match(/^in\s+(\d+|[a-z]+(?:-[a-z]+)?)\s+(minutes?|hours?)\s+(?:to\s+)?(.+)$/i))&& (v=[v[0],v[3],v[1],v[2]])){
   const n=c14Number(v[2]),ms=n*(/^hour/i.test(v[3])?3600000:60000);if(!Number.isFinite(ms)||ms<60000||ms>31*86400000)return {kind:"complex"};
   const when=new Date(Math.ceil((+now+ms)/60000)*60000);return {kind:"reminder",title:v[1].trim(),date:date(when),time:c7Clock(when.getHours()*60+when.getMinutes()),repeat:"once"};
  }
  const relative=rest.match(/\b(today|tomorrow|every day|daily|every week|weekly)\b/i);
  if(relative){const k=relative[1].toLowerCase();day=k==="tomorrow"?tomorrow:today;repeat=/day|daily/.test(k)&&k!=="today"&&k!=="tomorrow"?"daily":/week/.test(k)?"weekly":"once";rest=(rest.slice(0,relative.index)+" "+rest.slice(relative.index+relative[0].length)).replace(/\s+/g," ").trim()}
  const at=rest.match(/^(.+?)\s+at\s+(\d{1,2}(?::\d{2})?\s*(?:a\.?m\.?|p\.?m\.?)?)$/i);
  if(at){title=at[1].trim();time=c14Time(at[2]);if(!time)return {kind:"needTime"};day??=today;const target=new Date(day+"T"+time+":00");if(+target<=+now){if(day===today&&(!relative||repeat!=="once"))day=tomorrow;else return {kind:"needFuture"}}return {kind:"reminder",title,date:day,time,repeat}}
  return {kind:"needTime"};
 }
 if((m=t.match(/^(?:(?:plan|organize|build|create|make)\s+(?:me\s+)?(?:a\s+)?(?:my\s+)?(?:day|schedule|daily schedule)(?:\s+for)?(?:\s+(today|tomorrow))?|plan\s+(today|tomorrow))$/i)))return {kind:"plan",date:(m[1]||m[2])?.toLowerCase()==="tomorrow"?tomorrow:today};
 return null;
}
function c14MemoryKey(text){const m=String(text).trim().match(/^my\s+(.{1,100}?)\s+(?:is|are)\s+(.+)$/i);return m?cmNorm(m[1]):null}
function c14Recall(query,rows){
 const key=cmNorm(query).replace(/^(?:my|the)\s+/,"").trim();
 const exact=rows.filter(r=>c14MemoryKey(r.text)===key);
 if(exact.length)return exact.slice(-1);
 const terms=key.split(" ").filter(t=>t.length>2&&!["about","remember","know","tell","what","you","me","was","were"].includes(t));
 if(!terms.length)return [];
 return rows.filter(r=>terms.every(t=>cmNorm(r.title+" "+r.text).split(" ").includes(t))).slice(-5);
}
function c14DayPlan(day,now=new Date()){
 const events=cx().events,eligible=S.tasks.filter(t=>!t.done&&t.date<=day).sort((a,b)=>a.date.localeCompare(b.date)).slice(0,3);
 const start=day===date(now)?Math.max(7*60,Math.ceil((now.getHours()*60+now.getMinutes()+5)/30)*30):8*60,end=21*60;
 if(start+30>end)return [];
 const slots=c7Slots(events,day,c7Clock(start),c7Clock(end),30,4);
 const names=eligible.length?eligible.map(t=>t.title):["Review priorities and plan the day","Focused work on a chosen priority","Review progress and prepare next steps"];
 return names.slice(0,slots.length).map((title,i)=>({type:"event",title:String(title).slice(0,140),date:day,time:slots[i],minutes:30}));
}
const c14AutomationView=czAutomation;czAutomation=function(){return c14AutomationView()+'<div class="card"><h2>Timed reminder delivery</h2><p>Saved reminders alert while Compass is visible and unlocked, even when automatic briefings are disabled or quiet hours are active. Quiet hours still apply to automatic briefings. Background alerts require separate push setup.</p></div>'};
function c14Due(rows,day,time,seen,snooze,now=Date.now()){
 return c7Due(rows,day,time,seen,snooze,now).filter(r=>r.repeat!=="once"||!Object.keys(seen).some(k=>k.startsWith(r.id+"|")&&seen[k]));
}
let c14Notified=new Set();
const c14OriginalTick=czTick;
czTick=async function(){
 if(!S||document.hidden||czTickBusy)return;
 const day=date(),time=new Date().toTimeString().slice(0,5),z=cz(),fresh=c14Due(z.reminders,day,time,z.seen,c7().snooze).filter(r=>!c14Notified.has(r.id+"|"+day)&&!czNotified.has(r.id+"|"+day));
 if(fresh.length){
 for(const r of fresh){c14Notified.add(r.id+"|"+day);czNotified.add(r.id+"|"+day)}
 if(c14Notified.size>500)c14Notified=new Set(fresh.map(r=>r.id+"|"+day));
 toast("Reminder due: "+fresh[0].title+(fresh.length>1?" ("+fresh.length+" due)":""));void c7Notify(fresh.length);
 if(cvActive&&!cvBusy&&!cvSpeaking&&!cvRecognition)cvSpeak("Reminder due. "+fresh[0].title,cvGeneration);
 return;
 }
 return c14OriginalTick();
};
const c14Original=command;
let c14Busy=false;
command=async function(input){
 if(!S)return;
 const raw=String(input).trim(),st=S;
 if(!raw)return;
 if(cmSensitive(raw)){S.chat.push({role:"compass",text:"I did not process this potentially sensitive command. Use the private form instead."});await save();return}
 let a=c14Parse(raw);
 // Speech recognition often substitutes "test" for "task". Ask before correcting.
 const misheard=c14Text(raw).match(/^(add|create|make|set)\s+(?:me\s+)?(?:a\s+)?test\s+(?:to\s+)(.+)$/i);
 if(!a&&misheard){
  const corrected="Create a task to "+misheard[2],candidate=c14Parse(corrected);
  if(candidate?.kind==="task"){
   if(!confirm("Did you mean a task?\n"+candidate.title+" · "+candidate.date))return;
   a=candidate;
  }
 }
 if((!a||a.kind==="complex")&&/^(?:add|create|make|set)\s+(?:me\s+)?(?:a\s+)?(?:new\s+)?(?:task|to-do|todo|priority)\b/i.test(c14Text(raw)))a={kind:"taskForm"};
 if(!a||a.kind==="complex")return c14Original(raw.replace(/^(?:(?:hey|yo|okay|ok)\s+)?compass[,: ]+/i,"").trim()||raw);
 // An explicit app command takes precedence over an onboarding question.
 if(a.kind==="recall"&&!c14Recall(a.query,cx().memories).length&&!/^(?:what(?:'s| is| are) my favorite|what do you (?:know|remember) about|what did i tell you about|recall|find memory)/i.test(c14Text(raw)))return c14Original(raw.replace(/^(?:(?:hey|yo|okay|ok)\s+)?compass[,: ]+/i,"").trim()||raw);
 if(c14Busy){toast("Finish the current local command first.");return}c14Busy=true;
 const x=cx(),z=cz(),before={memories:x.memories.slice(),tasks:S.tasks.slice(),reminders:z.reminders.slice(),chat:S.chat.slice(),draft:c11Draft,pending:c11().pending,page};
 let reply="";
 try{
 switch(a.kind){
 case "memory":{
  const fact=c11Title(a.text,500),k=c14MemoryKey(fact),prior=k?x.memories.filter(m=>c14MemoryKey(m.text)===k):[];
  if(prior.length&&cmNorm(prior.at(-1).text)!==cmNorm(fact)){
   if(!confirm("Update your saved memory?\nPrevious: "+prior.at(-1).text+"\nNew: "+fact))return;
   x.memories=x.memories.filter(m=>!prior.includes(m))
  }
  if(!x.memories.some(m=>cmNorm(m.text)===cmNorm(fact)))x.memories.push({id:uid(),title:k||"Saved memory",text:fact,day:date(),source:"explicit"});
  reply="Saved in your encrypted Memory vault: "+fact;break}
 case "recall":{const matches=c14Recall(a.query,x.memories);reply=matches.length?"From your saved memory: "+matches.map(m=>m.text).join(". "):"I don't have a saved memory for that yet.";break}
 case "recallAll":reply=x.memories.length?"Your saved memories include: "+x.memories.slice(-5).map(m=>m.text).join(". "):"Your Memory vault is empty.";break;
 case "taskForm":{
  reply="Tell me the task name and due date in the form. No AI connection is needed.";
  form("Create a task",field("Task","title","text","","required maxlength='140'")+field("Due date","day","date",date(),"required min='"+date()+"'"),async d=>{
   if(S!==st)return;
   const v=c11Action({type:"task",title:String(d.get("title")||""),date:String(d.get("day")||"")},date());
   if(c11Conflict(v,S.tasks,cx().events,cx().memories,cz().reminders)){toast("This task already exists.");return}
   const item={id:uid(),title:v.title,date:v.date,done:false};S.tasks.push(item);
   try{await persist()}catch(e){if(S===st)S.tasks=S.tasks.filter(t=>t!==item);throw e}
   if(S===st){page="goals";render();toast("Task saved.")}
  });
  break}
 case "task":{const v=c11Action({type:"task",title:a.title,date:a.date},date());if(c11Conflict(v,S.tasks,x.events,x.memories,z.reminders))reply="That task already exists for "+v.date+".";else{S.tasks.push({id:uid(),title:v.title,date:v.date,done:false});reply="Task saved: "+v.title+". Due "+v.date+". Open Goals to see it."}break}
 case "tasks":{const rows=S.tasks.filter(t=>!t.done&&(!a.date||t.date===a.date));reply=rows.length?"Your open tasks: "+rows.slice(0,10).map(t=>t.title+" ("+t.date+")").join(". "):"No matching open tasks.";break}
 case "reminder":{const v=c11Action({type:"reminder",title:a.title,date:a.date,time:a.time,repeat:a.repeat},date());if(c11Conflict(v,S.tasks,x.events,x.memories,z.reminders))reply="That reminder already exists.";else{z.reminders.push({id:uid(),title:v.title,day:v.date,time:v.time,repeat:v.repeat,enabled:true});reply="Reminder saved: "+v.title+" at "+v.time+" on "+v.date+" ("+v.repeat+"). Keep Compass open and unlocked for the in-app alert. Background delivery requires push setup."}break}
 case "reminders":{const rows=z.reminders.filter(r=>r.enabled!==false);reply=rows.length?"Saved reminders: "+rows.slice(0,10).map(r=>r.title+" at "+r.day+" "+r.time+" ("+r.repeat+")").join(". "):"No enabled reminders.";break}
 case "needTime":reply="What time? Try: Remind me to stretch in five minutes, or remind me to stretch tomorrow at 6 PM.";break;
 case "needFuture":reply="That reminder time has already passed. Choose a future time.";break;
 case "plan":{const actions=c14DayPlan(a.date).map(v=>c11Action(v,date()));if(!actions.length){reply="No remaining half-hour slots in the default planning window. Try plan tomorrow.";break}if(c11Draft?.actions?.length&&!confirm("Replace the existing unapproved plan with a new draft?"))return;c11Draft={actions};c11().pending=actions;page="assistant";reply="I prepared "+actions.length+" suggested time blocks for "+a.date+". Nothing has been scheduled yet. Review the plan and choose Review & apply all steps.";break}
 }
 S.chat.push({role:"you",text:raw},{role:"compass",text:reply});await persist();if(S===st){render();if(a.kind==="reminder")void czTick()}
 }catch(err){if(S===st){x.memories=before.memories;S.tasks=before.tasks;z.reminders=before.reminders;S.chat=before.chat;c11Draft=before.draft;c11().pending=before.pending;page=before.page;render();toast("Command not saved: "+String(err.message||"Try again").slice(0,140))}}
 finally{c14Busy=false}
};
