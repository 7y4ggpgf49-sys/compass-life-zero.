// Compass 2.1: local delegated missions, bounded optional cloud workers and review.
// No external action is generated or sent automatically; private data stays in the vault.
const c32Kinds={
 planner:"Secretary: local schedule",finance:"Finance: local records",career:"Career: local goals",projects:"Projects: local milestones",wellness:"Wellness: local logs",chief:"Chief of Staff: local briefing",
 research:"Research: public source lookup",reason:"Reasoning: connected free AI",calendar:"Connected calendar: read only",inbox:"Connected inbox: read only"
};
const c32External=["research","reason","calendar","inbox"],c32Statuses=["queued","paused","failed","complete"];
let c32Busy=false,c32Abort=null,c32StopRequested=false,c32Tab="team",c32Cloud=null,c32CloudBusy=false,c32CloudEpoch=0,c32PendingTab=null;
function c32(){return cx().agentPlatform??={missions:[],audit:[],proactive:{enabled:false,day:"",dismissed:false,items:[]}}}
function c32Topic(v){const s=String(v||"").trim();if(s.length<3||s.length>300||!/^[\p{L}\p{N} .,'’&!?()/-]+$/u.test(s)||cmSensitive(s)||/\b(my|our|your|password|secret|ssn|token|private key|bank account|email address|phone number|credit card)\b/i.test(s))throw Error("Use a non-sensitive public topic.");return s}
function c32URL(v){let u;try{u=new URL(String(v))}catch{throw Error("Enter an approved public HTTPS document URL.")}
 const paths={"en.wikipedia.org":"/wiki/","developer.mozilla.org":"/en-US/docs/","docs.python.org":"/3/"},prefix=paths[u.hostname];let decoded;try{decoded=decodeURIComponent(u.pathname)}catch{throw Error("Invalid page path.")}
 if(!Object.hasOwn(paths,u.hostname)||u.protocol!=="https:"||u.username||u.password||u.port||u.search||u.hash||!u.pathname.startsWith(prefix)||!decoded.startsWith(prefix)||decoded.includes("..")||/[\\\x00-\x1f]/.test(decoded)||(u.hostname==="en.wikipedia.org"&&decoded.slice(prefix.length).includes(":"))||u.href.length>1000)throw Error("Only public Wikipedia, MDN and Python docs pages without query strings are approved.");
 return u.href;
}
function c32Mission(title,kinds,topic,day,time,automatic=false){
 title=String(title||"").trim();
 if(!title||title.length>100||!Array.isArray(kinds)||kinds.length<1||kinds.length>6||new Set(kinds).size!==kinds.length||kinds.some(k=>!Object.hasOwn(c32Kinds,k))||!validDay(day)||!c7Time(time))throw Error("Choose a title, 1–6 different specialists and a valid schedule.");
 if(kinds.some(k=>["research","reason"].includes(k)))topic=c32Topic(topic);else topic="";
 if(automatic&&kinds.some(k=>c32External.includes(k)))throw Error("Automatic missions support local workers only. External steps require a manual approval.");
 return {id:uid(),title,topic,day,time,automatic:!!automatic,status:"queued",created:new Date().toISOString(),steps:kinds.map(kind=>({id:uid(),kind,status:"queued",body:"",at:"",error:""}))};
}
function c32Valid(v){
 const x=v?.compass?.agentPlatform;if(x===undefined)return true;
 const text=(s,max)=>typeof s==="string"&&s.length<=max;
 if(!x||Array.isArray(x)||!Array.isArray(x.missions)||x.missions.length>20||!Array.isArray(x.audit)||x.audit.length>100||!x.proactive||typeof x.proactive.enabled!=="boolean"||!text(x.proactive.day,10)||typeof x.proactive.dismissed!=="boolean"||!Array.isArray(x.proactive.items)||x.proactive.items.length>5||!x.proactive.items.every(s=>text(s,250)))return false;
 const ids=new Set();
 for(const m of x.missions){
  if(!m||!text(m.id,100)||!m.id||ids.has(m.id)||!text(m.title,100)||!m.title||!text(m.topic,300)||!validDay(m.day)||!c7Time(m.time)||typeof m.automatic!=="boolean"||!c32Statuses.includes(m.status)||!text(m.created,40)||!Number.isFinite(Date.parse(m.created))||!Array.isArray(m.steps)||!m.steps.length||m.steps.length>6)return false;
  ids.add(m.id);
  const kinds=new Set();
  for(const s of m.steps){if(!s||!text(s.id,100)||!s.id||!Object.hasOwn(c32Kinds,s.kind)||kinds.has(s.kind)||!["queued","complete","failed"].includes(s.status)||!text(s.body,10000)||!text(s.at,40)||!text(s.error,200)||m.automatic&&c32External.includes(s.kind)||s.status==="complete"&&!s.body)return false;kinds.add(s.kind)}
  if(m.status==="complete"&&m.steps.some(s=>s.status!=="complete"))return false;
 }
 return x.audit.every(a=>a&&text(a.id,100)&&text(a.at,40)&&Number.isFinite(Date.parse(a.at))&&text(a.kind,60)&&text(a.detail,200));
}
const c32ValidBase=czVaultValid;czVaultValid=function(v){return c32ValidBase(v)&&c32Valid(v)};
function c32Audit(x,kind,detail){x.audit.push({id:uid(),at:new Date().toISOString(),kind:String(kind).slice(0,60),detail:String(detail).slice(0,200)});x.audit=x.audit.slice(-100)}
function c32Ready(){return !c32Busy&&!c31Busy&&!c32CloudBusy&&c24Ready()&&!c25Busy&&!c26Busy}
function c32Due(missions,day,clock){return missions.filter(m=>m.automatic&&m.status==="queued"&&(m.day<day||m.day===day&&m.time<=clock)).sort((a,b)=>(a.day+a.time).localeCompare(b.day+b.time))[0]||null}
async function c32Change(fn){
 if(!c32Ready())throw Error("Finish the current agent operation first.");
 const st=S,before=JSON.stringify(c32());c32Busy=true;c22Busy=true;
 try{const value=fn(c32());await persist();if(S===st)render();return value}
 catch(e){if(S===st){cx().agentPlatform=JSON.parse(before);render()}throw e}
 finally{c32Busy=false;c22Busy=false;if(S===st&&page==="agents")render()}
}
// A connected account's records are never passed into the model step.
async function c32Execute(step,mission,signal,conn=c8Conn){
 if(!c32External.includes(step.kind))return c31LocalReport(step.kind,date());
 if(step.kind==="research"){
  if(!c18Allowed("research"))throw Error("Public research is paused.");
  return c31ResearchReport(await c23PublicLookup(c32Topic(mission.topic),{signal}));
 }
 if(!conn)throw Error("Connect the private backend first.");
 if(step.kind==="reason"){
  if(!c8Flags?.agentReasoning||!c18Allowed("agent-reasoning")||!c18Allowed("ai"))throw Error("Free reasoning provider unavailable or paused.");
  const a=await c8Call("/agents/think",{topic:c32Topic(mission.topic),confirm:"ANALYZE PUBLIC TOPIC",allowFallback:c8Flags?.agentFallback===true},conn,signal);
  if(typeof a.answer!=="string"||!a.answer.trim())throw Error("Provider returned no answer.");
  return "Public analysis ("+String(a.provider||"connected provider")+")\n"+a.answer.slice(0,8500)+"\nNo actions were taken; review independently.";
 }
 if(step.kind==="calendar"){
  if(!c8Flags?.calendar||!c18Allowed("calendar"))throw Error("Calendar is not connected or is paused.");
  const a=await c8Call("/calendar/refresh",{},conn,signal);
  if(!Array.isArray(a.events))throw Error("Unexpected calendar response.");
  return "Connected calendar (read only)\n"+(a.events.slice(0,15).map(e=>(e.start&&Number.isFinite(Date.parse(e.start))?new Date(e.start).toLocaleString():String(e.day||e.date||"")+" "+String(e.time||""))+" · "+String(e.title||"Untitled").slice(0,180)).join("\n")||"No timed events returned.")+"\nNo events were changed.";
 }
 if(step.kind==="inbox"){
  if(!c8Flags?.gmail||!c18Allowed("gmail"))throw Error("Gmail is not connected or is paused.");
  const a=await c8Call("/gmail/inbox",{},conn,signal);
  if(!Array.isArray(a.messages))throw Error("Unexpected inbox response.");
  return "Connected inbox (read only)\n"+(a.messages.slice(0,5).map(m=>String(m.subject||"(no subject)").slice(0,180)+" · "+String(m.from||"").slice(0,180)).join("\n")||"No inbox messages returned.")+"\nNo email was sent or uploaded to AI.";
 }
 throw Error("Unknown worker.");
}
function c32Consent(m){
 const external=m.steps.filter(s=>s.status!=="complete"&&c32External.includes(s.kind)).map(s=>c32Kinds[s.kind]);
 if(!external.length)return true;
 return confirm("Approve these read-only external steps for this run?\n"+external.join("\n")+(m.topic?"\nPublic topic: "+m.topic:"")+"\nNo private report is sent to AI. Public reasoning may use explicitly enabled free-first fallback providers. Nothing will be posted, purchased, or sent as email.");
}
async function c32RunMission(id,{automatic=false,executor=c32Execute,approved=false}={}){
 if(!c32Ready()||document.hidden)throw Error("Open and unlock Compass before running the mission.");
 const m=c32().missions.find(r=>r.id===id);if(!m||m.status==="complete")throw Error("No unfinished mission.");
 if(automatic&&(!m.automatic||m.status!=="queued"||m.steps.some(s=>c32External.includes(s.kind))))throw Error("Automatic missions must be local and queued.");
 if(!automatic&&!approved&&!c32Consent(m))return false;
 const st=S,conn=c8Conn;let previous=JSON.stringify(c32()),activeStep=null;
 c32Busy=true;c22Busy=true;c32StopRequested=false;
 if(page==="agents")render();
 try{
  m.status="queued";
  for(const step of m.steps){
   if(step.status==="complete")continue;
   if(S!==st||document.hidden||c32StopRequested)break;
   activeStep=step;
   const controller=new AbortController();c32Abort=controller;
   const timer=setTimeout(()=>controller.abort(),45000);
   let body;
   try{body=await executor(step,m,controller.signal,conn)}
   finally{clearTimeout(timer);if(c32Abort===controller)c32Abort=null}
   if(S!==st||document.hidden||c32StopRequested)break;
   if(controller.signal.aborted)throw Error("Worker timed out.");
   if(c32External.includes(step.kind)&&step.kind!=="research"&&c8Conn!==conn)throw Error("Connection changed.");
   if(typeof body!=="string"||!body.trim())throw Error("Worker did not return a report.");
   step.status="complete";step.body=body.slice(0,10000);step.at=new Date().toISOString();step.error="";
   if(m.steps.every(s=>s.status==="complete"))m.status="complete";
   c32Audit(c32(),"handoff",m.title+" · "+c32Kinds[step.kind]+" complete");
   await persist();previous=JSON.stringify(c32());activeStep=null;
   if(S===st&&page==="agents")render();
  }
  if(S!==st)return false;
  if(m.status!=="complete"&&(c32StopRequested||document.hidden)){
   m.status="paused";c32Audit(c32(),"paused",m.title);await persist();previous=JSON.stringify(c32());
  }
  if(S===st){if(page==="agents")render();toast(m.status==="complete"?"Mission completed. Review the worker reports.":"Mission paused. Completed steps are retained.")}
  return m.status==="complete";
 }catch(err){
  if(S===st){
   cx().agentPlatform=JSON.parse(previous);const saved=c32().missions.find(r=>r.id===id);
   if(saved){const stopped=c32StopRequested||document.hidden;saved.status=stopped?"paused":"failed";const step=saved.steps.find(r=>r.id===activeStep?.id);if(step&&!stopped){step.status="failed";step.error="Worker failed or was unavailable. Retry this step."}
    c32Audit(c32(),stopped?"paused":"failed",saved.title);try{await persist()}catch{cx().agentPlatform=JSON.parse(previous)}if(page==="agents")render();
   }
  }
  if(c32StopRequested||document.hidden)return false;
  throw err;
 }finally{c32Abort=null;c32StopRequested=false;c32Busy=false;c22Busy=false;if(S===st&&page==="agents")render()}
}
function c32Stop(){c32StopRequested=true;c32Abort?.abort();toast("Stopping agent work after the current saved step.")}
async function c32Tick(){
 if(!S||document.hidden||$("modal").open||!c32Ready())return;
 const j=c32Due(c32().missions,date(),c31Clock());if(j){try{await c32RunMission(j.id,{automatic:true})}catch{if(S)toast("A mission needs attention.")}return}
 const v=c32().proactive;
 if(v.enabled&&v.day!==date()){
  try{await c32Change(x=>{x.proactive.day=date();x.proactive.items=c30NextSteps(S,date()).slice(0,5).map(s=>String(s).slice(0,250));x.proactive.dismissed=false;c32Audit(x,"review","Daily local priority review ready")});toast("Compass prepared today's priority review.")}catch{}
 }
}
setInterval(()=>void c32Tick(),30000);
document.addEventListener("visibilitychange",()=>{if(document.hidden){if(c32Busy)c32StopRequested=true;c32Abort?.abort()}else void c32Tick()});
// Pause future external calls by scope. Read/list and cancel remain available.
c18Permissions["agent-cloud"]="Public cloud agent scheduling";
c18Permissions["agent-reasoning"]="Public free AI analysis";
const c32ScopeBase=c18Scope;c18Scope=function(path){if(path==="/agents/think")return "agent-reasoning";if(["/agents/schedule","/agents/retry"].includes(path))return "agent-cloud";return c32ScopeBase(path)};
const c32Disconnect=c8Disconnect;c8Disconnect=function(){if(c32Busy)c32StopRequested=true;c32Abort?.abort();c32CloudEpoch++;c32Cloud=null;c32CloudBusy=false;return c32Disconnect()};
function c32MissionEditor(){
 const st=S;
 const choices=Object.entries(c32Kinds).map(([k,label])=>'<label><input type="checkbox" name="step" value="'+k+'"> '+esc(label)+'</label>').join("");
 form("Delegate a mission",field("Mission name","title","text","","required maxlength='100'")+'<p>Choose up to six workers. Steps run in the order shown, and completed steps are saved before the next starts.</p>'+choices+field("Public topic (research/AI only)","topic","text","","maxlength='300'")+field("Start date","day","date",date(),"required min='"+date()+"'")+field("Time","time","time",c31Clock(),"required")+'<label><input type="checkbox" name="automatic"> Run automatically while Compass is open (local steps only)</label>',async d=>{
  if(S!==st)return;
  const m=c32Mission(d.get("title"),d.getAll("step"),d.get("topic"),String(d.get("day")),String(d.get("time")),d.has("automatic"));
  await c32Change(x=>{if(x.missions.length>=20)throw Error("Mission limit reached.");x.missions.push(m);c32Audit(x,"created",m.title)});toast("Mission delegated.");
 });
}
function c32MissionPanel(){
 const x=c32();
 return '<div class="row"><h1>Missions</h1><button class="primary" data-c32="newMission">New mission</button></div><p class="muted">Delegate an ordered team workflow. Each completed step is encrypted and retained if later work fails.</p>'+(c32Busy?'<button class="primary" data-c32="stop">Stop current work</button>':'')+
 cxList(x.missions.slice().reverse(),m=>'<div class="card"><div class="row"><h2>'+esc(m.title)+'</h2><small>'+esc(m.status)+'</small></div><p>'+m.steps.filter(s=>s.status==="complete").length+' / '+m.steps.length+' steps complete · '+esc(m.automatic?"Auto "+m.day+" "+m.time:"Manual approval")+'</p><div class="bar"><i style="width:'+Math.round(m.steps.filter(s=>s.status==="complete").length/m.steps.length*100)+'%"></i></div>'+m.steps.map(s=>'<div class="list"><strong>'+esc(c32Kinds[s.kind])+'</strong> <small>'+esc(s.status)+'</small>'+(s.body?'<details><summary>Read result</summary><p style="white-space:pre-wrap;overflow-wrap:anywhere">'+esc(s.body)+'</p></details>':'')+(s.error?'<p class="danger">'+esc(s.error)+'</p>':'')+'</div>').join("")+(m.status==="complete"?'<button data-c32="follow" data-id="'+esc(m.id)+'">Create follow-up task</button>':'<button class="primary" data-c32="runMission" data-id="'+esc(m.id)+'" '+(c32Busy?'disabled':'')+'>Run / resume</button> <button data-c32="pause" data-id="'+esc(m.id)+'" '+(c32Busy?'disabled':'')+'>'+esc(m.status==="paused"?"Unpause":"Pause")+'</button>')+' <button class="small" data-c32="removeMission" data-id="'+esc(m.id)+'" '+(c32Busy?'disabled':'')+'>Remove</button></div>',"No missions yet. Create a multi-agent workflow.");
}
async function c32CloudRequest(path,body={}){
 if(!S||!c8Conn||c32CloudBusy||c32Busy||c31Busy)throw Error("Connect the backend and finish other agent work first.");
 if(["/agents/schedule","/agents/retry"].includes(path)&&(!c18Allowed("research")||!c18Allowed("agent-cloud")))throw Error("Public agent scheduling is paused.");
 const st=S,conn=c8Conn,epoch=c32CloudEpoch;c32CloudBusy=true;
 try{const a=await c8Call(path,body,conn);if(S!==st||conn!==c8Conn||epoch!==c32CloudEpoch)return null;return a}
 finally{if(epoch===c32CloudEpoch)c32CloudBusy=false}
}
async function c32CloudRefresh(){const a=await c32CloudRequest("/agents/jobs");if(a&&Array.isArray(a.jobs)){c32Cloud=a;render()}return a}
function c32CloudEditor(){
 const st=S,conn=c8Conn,sub=c8Sub||(c8().pushDevice?.origin===conn?.url?c8().pushDevice.id:null);
 if(!conn||!(c32Cloud?.enabled||c8Flags?.agentJobs))throw Error("Enable the private server agent queue first.");
 const opts=(c32Cloud?.news||c8Flags?.agentNews?'<option value="news">Monitor public news metadata</option>':'')+(c32Cloud?.search||c8Flags?.agentSearch?'<option value="search">Public knowledge search</option>':'')+(c32Cloud?.browser||c8Flags?.agentBrowser?'<option value="browser">Read public page in browser</option>':'');
 if(!opts)throw Error("Enable a public worker on the backend.");
 const requestId=uid();
 form("Schedule server-side public job",'<label>Worker<select name="kind">'+opts+'</select></label>'+field("Public topic or approved HTTPS page","input","text","","required maxlength='1000'")+'<label>Repeat<select name="repeat"><option value="once">One time</option><option value="daily">Daily</option><option value="weekly">Weekly</option></select></label>'+field("Date","day","date",date(),"required min='"+date()+"'")+field("Time","time","time",c31Clock(new Date(Date.now()+5*60000)),"required")+(sub&&c8Flags?.push?'<label><input type="checkbox" name="notify"> Generic phone notification on success</label>':'')+'<p class="muted">Only public input is sent. Jobs run when your private server is awake; no paid fallback or remote login.</p>',async d=>{
  if(S!==st||c8Conn!==conn)return;
  const kind=String(d.get("kind")),input=kind==="browser"?c32URL(d.get("input")):c32Topic(d.get("input"));
  if(kind==="news"&&(input.length>120||!/^[\p{L}\p{N} .,'’&-]+$/u.test(input)))throw Error("Use a public news topic of 3–120 characters.");
  const due=new Date(String(d.get("day"))+"T"+String(d.get("time")));if(!Number.isFinite(+due))throw Error("Invalid time.");
  if(!confirm("Schedule this public job on your private server?\n"+input+"\nNo private records will be sent."))return;
  const a=await c32CloudRequest("/agents/schedule",{kind,input,repeat:String(d.get("repeat")),due:due.toISOString(),requestId,confirm:"SCHEDULE PUBLIC AGENT",notifySub:d.has("notify")?sub:null});
  if(a){await c32CloudRefresh();toast("Server accepted the public job.")}
 });
}
function c32CloudPanel(){
 const r=c32Cloud,flags=c8Flags||{},ready=!!c8Conn&&(r?.enabled||flags.agentJobs);
 return '<div class="row"><h1>Cloud workers</h1><button data-c32="cloudRefresh" '+(!c8Conn?'disabled':'')+'>Refresh</button></div><div class="card"><h2>Private backend</h2><p>'+esc(c8Conn?(ready?"Agent queue enabled":"Agent queue not enabled or backend needs update"):"Not connected")+'</p><p>Server jobs continue after closing Compass only while your configured server is running. Public browser mode reads approved documentation pages offline in a sandboxed browser; no accounts or forms.</p><p>Public search: '+(r?.search||flags.agentSearch?"Available":"Off")+' · News: '+(r?.news||flags.agentNews?"Available":"Off")+' · Browser: '+(r?.browser||flags.agentBrowser?"Available":"Off")+' · Free AI: '+(flags.agentReasoning?"Available":"Off")+'</p><button data-c15-jump="settings" data-c15-section="External integrations">Connections</button> '+(ready?'<button class="primary" data-c32="cloudNew">Schedule public job</button>':'')+'</div><div class="card"><h2>Server jobs</h2>'+cxList(r?.jobs||[],j=>'<div class="list"><strong>'+esc(j.kind+" · "+j.input)+'</strong><p>'+esc(j.status+" · "+j.due)+'</p>'+((j.runs||[]).slice(-3).reverse().map(run=>'<details><summary>'+esc((run.ok?"Report":"Failed attempt")+" · "+run.at)+'</summary><p style="white-space:pre-wrap;overflow-wrap:anywhere">'+esc(run.answer||"")+'</p>'+c11Sources(run.sources).map(s=>'<p class="muted" style="overflow-wrap:anywhere">'+esc(s.title+' · '+s.url)+'</p>').join("")+(run.changes?'<p class="muted">'+esc(run.changes.baseline?"First successful source baseline":(run.changes.added?.length||0)+" new URLs · "+(run.changes.absent?.length||0)+" absent URLs · "+(run.changes.changed?.length||0)+" changed titles. Result-set comparison only.")+'</p>':'')+(run.notification?'<small>'+esc("Notification: "+run.notification)+'</small>':'')+'</details>').join(""))+(["queued","running"].includes(j.status)?'<button class="small" data-c32="cloudCancel" data-id="'+esc(j.id)+'">Cancel</button>':(j.status==="failed"?'<button class="small" data-c32="cloudRetry" data-id="'+esc(j.id)+'">Retry</button> ':'')+'<button class="small" data-c32="cloudRemove" data-id="'+esc(j.id)+'">Remove</button>')+'</div>',r?"No server jobs.":"Refresh after connecting.")+'</div>';
}
function c32ReviewPanel(){
 const x=c32(),v=x.proactive,items=v.day===date()?v.items:c30NextSteps(S,date()).slice(0,5);
 return '<h1>Review &amp; controls</h1><div class="card"><h2>Proactive priorities</h2><p>Local record-based suggestions. No tasks are created automatically.</p><button data-c32="proactive">'+(v.enabled?"Disable":"Enable")+' daily review</button> '+(v.day===date()&&!v.dismissed?'<button data-c32="dismiss">Dismiss today</button>':'')+'<div class="list">'+items.map((s,i)=>'<p>'+esc(s)+' <button class="small" data-c32="priority" data-index="'+i+'">Review task</button></p>').join("")+'</div></div><div class="card"><h2>Permissions</h2><p>External calls require per-run or per-schedule approval. Disabling permissions blocks new calls; cancel existing cloud jobs separately.</p><button data-c15-jump="settings" data-c15-section="Permissions center">Open permissions</button></div><div class="card"><h2>Agent audit log</h2>'+cxList(x.audit.slice(-50).reverse(),a=>'<div class="list"><small>'+esc(a.at.slice(0,16).replace("T"," "))+'</small><p>'+esc(a.kind+" · "+a.detail)+'</p></div>',"No agent events yet.")+'</div>';
}
function c32TaskReview(title){
 const st=S;
 form("Approve a local follow-up task",field("Task title","title","text",String(title).slice(0,140),"required maxlength='140'")+field("Due date","day","date",date(),"required min='"+date()+"'"),async d=>{
  if(S!==st)return;const a=c11Action({type:"task",title:String(d.get("title")),date:String(d.get("day"))},date());c16Preflight([a]);
  if(!confirm("Create this task?\n"+c11Describe(a)))return;
  const oldTasks=S.tasks.slice(),oldApprovals=c11().approvals.slice();
  try{await c32Change(x=>{c11Apply(a);c32Audit(x,"approved action","Local task saved")})}catch(e){if(S===st){S.tasks=oldTasks;c11().approvals=oldApprovals;render()}throw e}
  toast("Approved task saved.");
 });
}
// Keep the existing agent page and add compact navigation for the platform.
const c32OldPanel=c31Panel;c31Panel=function(){
 const buttons=[["team","Agents"],["missions","Missions"],["cloud","Cloud"],["review","Review"]];
 return '<div class="grid" style="grid-template-columns:repeat(4,minmax(0,1fr));gap:5px;margin:0 0 14px">'+buttons.map(([id,title])=>'<button class="small '+(c32Tab===id?"primary":"")+'" data-c32="tab" data-tab="'+id+'" aria-pressed="'+(c32Tab===id)+'">'+title+'</button>').join("")+'</div>'+(c32Tab==="missions"?c32MissionPanel():c32Tab==="cloud"?c32CloudPanel():c32Tab==="review"?c32ReviewPanel():c32OldPanel());
};
const c32Home=home;home=function(){const h=c32Home(),v=c32().proactive;return v.enabled&&v.day===date()&&!v.dismissed?'<div class="card row"><small>Priority review ready</small><button class="small" data-c32="openReview">Review</button></div>'+h:h};
function c32Open(tab){c32Tab=tab;go("agents")}
document.addEventListener("click",async e=>{
 const b=e.target.closest("[data-c32]");if(!S||!b)return;const st=S,id=b.dataset.id;
 try{switch(b.dataset.c32){
 case "tab":if(["team","missions","cloud","review"].includes(b.dataset.tab)){c32Tab=b.dataset.tab;render()}break;
 case "openReview":c32Open("review");break;
 case "newMission":c32MissionEditor();break;
 case "runMission":await c32RunMission(id);break;
 case "stop":c32Stop();break;
 case "pause":await c32Change(x=>{const m=x.missions.find(v=>v.id===id);if(m&&m.status!=="complete"){m.status=m.status==="paused"?"queued":"paused";c32Audit(x,m.status,m.title)}});break;
 case "removeMission":if(confirm("Delete this mission and its reports?"))await c32Change(x=>{x.missions=x.missions.filter(m=>m.id!==id);c32Audit(x,"removed","Mission removed")});break;
 case "follow":{const m=c32().missions.find(x=>x.id===id);if(m)c32TaskReview("Follow up: "+m.title);break}
 case "priority":{const v=c32().proactive,items=v.day===date()?v.items:c30NextSteps(S,date()).slice(0,5),s=items[Number(b.dataset.index)];if(s)c32TaskReview(s);break}
 case "proactive":await c32Change(x=>{x.proactive.enabled=!x.proactive.enabled;if(x.proactive.enabled){x.proactive.day="";x.proactive.dismissed=false}c32Audit(x,"preference","Daily priority review "+(x.proactive.enabled?"enabled":"disabled"))});if(S===st)void c32Tick();break;
 case "dismiss":await c32Change(x=>{x.proactive.dismissed=true});break;
 case "cloudRefresh":await c32CloudRefresh();break;
 case "cloudNew":c32CloudEditor();break;
 case "cloudCancel":case "cloudRetry":case "cloudRemove":{const what={cloudCancel:["cancel","CANCEL PUBLIC AGENT"],cloudRetry:["retry","RETRY PUBLIC AGENT"],cloudRemove:["remove","REMOVE PUBLIC AGENT"]}[b.dataset.c32];if(confirm(what[0]+" this server job?")){await c32CloudRequest("/agents/"+what[0],{id,confirm:what[1]});await c32CloudRefresh()}break}
 }}catch(err){if(S===st)toast(String(err.message||"Agent operation failed.").slice(0,180))}
});
const c32CommandBase=command;command=async function(raw){
 if(!S)return;const t=c14Text(raw);
 if(ci().active||ci().casualPending)return c32CommandBase(raw);
 if(/^(?:open|show)(?: my| the)? (?:missions|cloud workers|cloud agents|agent review|agent controls)$/i.test(t)){c32Open(/mission/i.test(t)?"missions":/cloud/i.test(t)?"cloud":"review");return}
 if(/^(?:agent status|what are my agents doing|show agent status)$/i.test(t)){const x=c32(),m=x.missions,j=c31().jobs;return c23LocalReply(String(raw),m.filter(v=>v.status==="complete").length+" completed missions, "+m.filter(v=>v.status==="failed").length+" failed, "+j.filter(v=>v.enabled).length+" active local jobs. Cloud jobs need a connected backend.")}
 if(/^(?:stop|pause) (?:current )?(?:mission|agent work)$/i.test(t)){const running=c32Busy;if(running)c32Stop();return c23LocalReply(String(raw),running?"Stop requested for the current local mission. Server jobs must be cancelled in Cloud workers.":"No local mission is running. Check Cloud workers for server jobs.")}
 const match=t.match(/^run mission (.+)$/i);if(match){const found=c32().missions.filter(m=>m.status!=="complete"&&cmNorm(m.title)===cmNorm(match[1]));if(found.length!==1)return c23LocalReply(String(raw),"Choose one unfinished mission by its exact name.");c32Open("missions");try{const done=await c32RunMission(found[0].id);if(S)await c23LocalReply(String(raw),done?"Mission completed. Review results in Missions.":"Mission not completed; review status.")}catch(e){if(S)toast(String(e.message||"Mission failed."));}return}
 return c32CommandBase(raw);
};
// Deep links only select a known screen after vault unlock. They contain no private data.
function c32DeepLink(){
 if(!S)return;const h=String(location.hash||"");
 if(c32PendingTab){const t=c32PendingTab;c32PendingTab=null;c32Open(t);return}
 if(h==="#agents"||h==="#missions"||h==="#agent-review"||h==="#cloud-agents"){c32Open(h==="#missions"?"missions":h==="#agent-review"?"review":h==="#cloud-agents"?"cloud":"team");try{history.replaceState(null,"",location.pathname+location.search)}catch{}}
}
const c32OpenBase=c27OpenVault;c27OpenVault=function(){c32OpenBase();c32DeepLink()};
window.addEventListener("hashchange",c32DeepLink);
if(navigator.serviceWorker?.addEventListener)navigator.serviceWorker.addEventListener("message",e=>{if(e.data?.type==="compass-open-agents"){if(S)c32Open("cloud");else c32PendingTab="cloud"}});
