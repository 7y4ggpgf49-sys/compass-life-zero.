// Compass 3.0: integrated local operations studio. All persistent records use the existing encrypted vault.
const c34Version="4.0",c34Tabs=[["intelligence","Intelligence"],["brain","Brain"],["agents","Missions"],["research","Research"],["personal","Life"],["money","Money"],["creative","Creative"],["voice","Voice"],["system","System"]];
const c34Templates=Object.freeze({
 morning:{title:"Coordinated morning briefing",roles:["planner","finance","wellness","coordinator"]},
 weekly:{title:"Coordinated weekly review",roles:["finance","career","projects","wellness","coordinator"]},
 project:{title:"Coordinated project plan",roles:["career","projects","planner","coordinator"]}
});
c32Kinds.coordinator="Coordinator: synthesize completed reports";
let c34Tab="intelligence",c34Busy=false,c34Focus=false,c34WakeUntil=0,c34Days=7,c34Metrics=null,c34MemoryQuery="",c34DraftId=null,c34ImageInfo=null,c34Graphic=null;
function c34(){return cx().studio??={prefs:{tone:"adaptive",wake:false,dashboard:"balanced",accent:"gold"},facts:[],corrections:[],rules:[],drafts:[]}}
function c34Text(v,max){const t=String(v??"").trim();if(!t||t.length>max||/[\x00-\x08\x0b\x0c\x0e-\x1f]/.test(t))throw Error("Enter valid text.");return t}
function c34Valid(v){
 if(v?.compass?.agentPlatform?.missions?.some(m=>m.steps.some((s,i)=>s.kind==="coordinator"&&i!==m.steps.length-1)))return false;
 const x=v?.compass?.studio;if(x===undefined)return true;const str=(s,n)=>typeof s==="string"&&s.length<=n;
 if(!x||Array.isArray(x)||!x.prefs||!["adaptive","warm","calm","crisp"].includes(x.prefs.tone)||typeof x.prefs.wake!=="boolean"||!["balanced","focus","metrics"].includes(x.prefs.dashboard)||!["gold","mono"].includes(x.prefs.accent))return false;
 if(!Array.isArray(x.facts)||x.facts.length>80||!Array.isArray(x.corrections)||x.corrections.length>80||!Array.isArray(x.rules)||x.rules.length>12||!Array.isArray(x.drafts)||x.drafts.length>20)return false;
 const unique=(a,k)=>new Set(a.map(v=>v[k])).size===a.length;
 if(!x.facts.every(f=>f&&str(f.id,100)&&f.id&&str(f.key,80)&&f.key&&str(f.value,400)&&f.value&&str(f.memoryId,100)&&f.memoryId&&validDay(f.day))||!unique(x.facts,"id")||!unique(x.facts,"key")||!unique(x.facts,"memoryId"))return false;
 if(!x.corrections.every(f=>f&&str(f.key,80)&&str(f.old,400)&&str(f.value,400)&&validDay(f.day)))return false;
 if(!x.rules.every(r=>r&&str(r.id,100)&&r.id&&Object.hasOwn(c34Templates,r.template)&&["daily","weekly"].includes(r.repeat)&&validDay(r.next)&&c7Time(r.time)&&typeof r.enabled==="boolean"&&typeof r.retry==="boolean"&&Number.isInteger(r.attempts)&&r.attempts>=0&&r.attempts<=2&&str(r.lastMission,100)&&str(r.lastAt,40)&&(!r.lastAt||Number.isFinite(Date.parse(r.lastAt))))||!unique(x.rules,"id"))return false;
 if(!x.drafts.every(d=>d&&str(d.id,100)&&d.id&&str(d.kind,40)&&str(d.title,120)&&d.title&&str(d.body,10000)&&d.body&&validDay(d.day))||!unique(x.drafts,"id"))return false;
 return true;
}
const c34ValidBase=czVaultValid;czVaultValid=function(v){return c34ValidBase(v)&&c34Valid(v)};
async function c34Change(fn){
 if(!S||c34Busy||!c32Ready())throw Error("Finish the current local operation first.");
 const st=S,saved=JSON.stringify(c34()),mem=JSON.stringify(cx().memories),missions=JSON.stringify(c32());
 c34Busy=true;c22Busy=true;
 try{const v=fn(c34());await persist();return v}
 catch(e){if(S===st){cx().studio=JSON.parse(saved);cx().memories=JSON.parse(mem);cx().agentPlatform=JSON.parse(missions)}throw e}
 finally{c34Busy=false;c22Busy=false;if(S===st)render()}
}
function c34FactKey(key){const k=cmNorm(c34Text(key,80)).replace(/^my\s+/,"");if(!k||cmSensitive(k)||!/^\p{L}[\p{L}\p{N} '-]{0,78}$/u.test(k))throw Error("Use a simple personal fact label.");return k}
function c34PutFact(x,key,value){
 const k=c34FactKey(key),v=c34Text(value,400);if(cmSensitive(v))throw Error("Do not store credentials or secrets.");
 let f=x.facts.find(a=>a.key===k);const day=date();
 if(!f){if(x.facts.length>=80)throw Error("Fact limit reached.");f={id:uid(),key:k,value:v,memoryId:uid(),day};x.facts.push(f)}
 else if(f.value!==v){x.corrections.push({key:k,old:f.value,value:v,day});x.corrections=x.corrections.slice(-80);f.value=v;f.day=day}
 const record={id:f.memoryId,title:"Personal fact: "+k,text:"My "+k+" is "+v,day};
 const i=cx().memories.findIndex(m=>m.id===f.memoryId);if(i<0){if(cx().memories.length>=500)throw Error("Memory limit reached.");cx().memories.push(record)}else cx().memories[i]=record;
 return f;
}
function c34CurrentFacts(x=c34()){return x.facts.filter(f=>cx().memories.some(m=>m.id===f.memoryId&&m.text==="My "+f.key+" is "+f.value))}
function c34FactEditor(id){const f=c34().facts.find(v=>v.id===id),st=S;form(f?"Correct saved fact":"Save a personal fact",field("Fact label","key","text",f?.key||"","required maxlength='80'")+'<label>Value<textarea name="value" required maxlength="400">'+esc(f?.value||"")+'</textarea></label><p class="muted">Local encrypted memory. Corrections replace the matching fact and keep a local history. Never enter credentials.</p>',async d=>{if(S!==st)return;const k=c34FactKey(d.get("key"));if(f&&k!==f.key)throw Error("Save a new fact for another label.");await c34Change(x=>c34PutFact(x,k,d.get("value")));toast("Personal fact saved.")})}
function c34Recall(q){try{const k=c34FactKey(q);return c34CurrentFacts().find(f=>f.key===k)||null}catch{return null}}
function c34NextQuestion(){const t=c28Priority(S.tasks,date());if(t.length)return "Your next recorded priority is "+t[0].title+". Would you like to review the schedule?";if(!S.goals.length)return "No goals are recorded. What goal should we track first?";if(!c34CurrentFacts().length)return "What preference should Compass remember for future conversations?";return "Would you like a review of your saved goals or upcoming events?"}
const c34PriorCommand=command;command=async function(raw){
 if(!S)return;const t=String(raw).trim();let m;
 if(/^(?:open|show)(?: my| the)? (?:compass studio|studio|mission studio)$/i.test(t)){c34Tab="intelligence";go("studio");return}
 if(/^(?:open|show)(?: my| the)? (?:voice mode|voice console)$/i.test(t)){c34Tab="voice";go("studio");return}
 if((m=t.match(/^(?:remember(?: that)? my|correct my)\s+([\p{L}\p{N} '\-]{1,80}?)\s+(?:is|to)\s+(.{1,400})$/iu))&&!cmSensitive(t)&&!t.includes("?")){
  try{const f=await c34Change(x=>c34PutFact(x,m[1],m[2]));if(S)await c23LocalReply(t,"I'll remember your "+f.key+" is "+f.value+". This fact is saved locally.")}catch{if(S)await c23LocalReply(t,"I couldn't save that fact. Use the Brain fact editor to review it.")}return;
 }
 if((m=t.match(/^(?:what is|what's|recall) my\s+(.+?)\??$/i))){const f=c34Recall(m[1]);if(f) return c23LocalReply(t,"Your "+f.key+" is "+f.value+". Saved "+f.day+".")}
 if(/^what should i do next\??$/i.test(t))return c23LocalReply(t,c34NextQuestion());
 return c34PriorCommand(raw);
};
// Coordinator consumes actual completed preceding reports. No private handoff leaves the vault.
const c34MissionBase=c32Mission;c32Mission=function(title,kinds,...rest){
 if(kinds?.includes("coordinator")&&(kinds.at(-1)!=="coordinator"||kinds.length<2))throw Error("Coordinator must be the final step after at least one worker.");
 return c34MissionBase(title,kinds,...rest)
};
function c34JointDigest(m,state=S){
 const previous=m.steps.slice(0,-1).filter(s=>s.status==="complete"&&s.body);
 if(!previous.length||m.steps.slice(0,-1).some(s=>s.status!=="complete"))throw Error("Coordinator needs completed worker reports.");
 const lines=["Coordinated mission review: "+m.title,previous.length+" completed worker handoffs."];
 for(const step of previous)lines.push("\n"+c32Kinds[step.kind]+":",...String(step.body).split(/\n/).map(s=>s.trim()).filter(Boolean).slice(0,4).map(s=>s.slice(0,300)));
 const tasks=c28Priority(state.tasks,date()).slice(0,3);lines.push("\nSuggested next local priorities:",...(tasks.length?tasks.map(t=>t.title+" (due "+t.day+")"):["No pending tasks in your recorded list. Review the worker reports before adding anything."]),"Read-only synthesis of saved reports. Source excerpts are unverified, and no task, account or external action was changed.");
 return lines.join("\n").slice(0,9500);
}
const c34ExecuteBase=c32Execute;c32Execute=async function(step,mission,signal,conn){if(step.kind==="coordinator")return c34JointDigest(mission);return c34ExecuteBase(step,mission,signal,conn)};
function c34Rule(template,repeat,next,time,retry){if(!Object.hasOwn(c34Templates,template)||!["daily","weekly"].includes(repeat)||!validDay(next)||!c7Time(time)||next<date())throw Error("Invalid mission schedule.");return {id:uid(),template,repeat,next,time,enabled:true,retry:!!retry,attempts:0,lastMission:"",lastAt:""}}
function c34ScheduleAction(rule,missions,day,clock,now){
 if(!rule.enabled)return null;const last=missions.find(m=>m.id===rule.lastMission);
 if(last&&last.status!=="complete"){
  if(last.status==="failed"&&rule.retry&&rule.attempts<2&&now-Date.parse(rule.lastAt)>=120000&&last.automatic&&!last.steps.some(s=>c32External.includes(s.kind)))return {kind:"retry",id:last.id};
  return null;
 }
 if(rule.next<day||rule.next===day&&rule.time<=clock)return {kind:"create"};
 return null;
}
function c34ApplySchedule(x,platform,ruleId,day,clock,now){
 const rule=x.rules.find(r=>r.id===ruleId);if(!rule)return null;
 const action=c34ScheduleAction(rule,platform.missions,day,clock,now);if(!action)return null;
 if(action.kind==="retry"){
  const m=platform.missions.find(m=>m.id===action.id);m.status="queued";rule.attempts++;rule.lastAt=new Date(now).toISOString();c32Audit(platform,"retry",m.title+" · automatic retry "+rule.attempts);return m;
 }
 if(platform.missions.length>=20)throw Error("Mission queue full. Review completed reports.");
 const t=c34Templates[rule.template],m=c32Mission(t.title+" · "+day,t.roles,"",day,rule.time,true);
 platform.missions.push(m);rule.lastMission=m.id;rule.lastAt=new Date(now).toISOString();rule.attempts=0;rule.next=c7DayOffset(day,rule.repeat==="daily"?1:7);c32Audit(platform,"scheduled",m.title);return m;
}
async function c34Tick(){
 if(!S||document.hidden||$("modal").open||c34Busy||!c32Ready())return;
 const now=new Date(),day=date(now),clock=c31Clock(now);
 const rule=c34().rules.find(r=>c34ScheduleAction(r,c32().missions,day,clock,+now));if(!rule)return;
 if(c32().missions.length>=20&&c34ScheduleAction(rule,c32().missions,day,clock,+now)?.kind==="create")return;
 try{await c34Change(x=>c34ApplySchedule(x,c32(),rule.id,day,clock,+now))}catch{}
}
setInterval(()=>void c34Tick(),30000);
function c34RuleEditor(){const st=S;form("Recurring coordinated mission",'<label>Template<select name="template">'+Object.entries(c34Templates).map(([id,t])=>'<option value="'+id+'">'+esc(t.title)+'</option>').join("")+'</select></label><label>Repeat<select name="repeat"><option value="daily">Daily</option><option value="weekly">Weekly</option></select></label>'+field("Start date","day","date",date(),"required min='"+date()+"'")+field("Time","time","time",c31Clock(),"required")+'<label><input type="checkbox" name="retry"> Retry a failed local step up to twice</label><p class="muted">Runs only while visible and unlocked. No external actions or paid providers. A paused or unresolved previous mission blocks the next occurrence.</p>',async d=>{if(S!==st)return;const rule=c34Rule(String(d.get("template")),String(d.get("repeat")),String(d.get("day")),String(d.get("time")),d.has("retry"));await c34Change(x=>{if(x.rules.length>=12||x.rules.some(r=>r.template===rule.template&&r.repeat===rule.repeat&&r.time===rule.time&&r.enabled))throw Error("Duplicate or full schedule.");x.rules.push(rule)});toast("Recurring local mission saved.")})}
function c34Delegate(id){const t=c34Templates[id];if(!t)return;const st=S;form("Delegate coordinated mission",field("Title","title","text",t.title,"required maxlength='100'")+'<p>'+t.roles.map(r=>esc(c32Kinds[r])).join(" → ")+'</p><p class="muted">Each preceding report is saved; the final coordinator reads them locally.</p>',async d=>{if(S!==st)return;const m=c32Mission(d.get("title"),t.roles,"",date(),c31Clock(),false);await c34Change(()=>{if(c32().missions.length>=20)throw Error("Mission queue full");c32().missions.push(m);c32Audit(c32(),"created",m.title)});if(S===st){c32Tab="missions";go("agents")}})}
// Wake-word filtering applies only to finalized foreground recognition, not typed messages.
function c34WakeText(raw,enabled,until,now=Date.now()){
 const t=String(raw).trim();if(!enabled)return {value:t,until:0};
 const match=t.match(/^(?:hey\s+)?compass\b[\s,.:!-]*(.*)$/i);
 if(match)return {value:match[1].trim(),until:now+20000};
 if(now<until)return {value:t,until:now+20000};
 return {value:null,until:0};
}
function c34VoiceGate(input){const r=c34WakeText(input,!!S&&c34().prefs.wake,c34WakeUntil);c34WakeUntil=r.until;return r.value}
const c34Prosody=cvProsody;cvProsody=function(style){return c34Prosody(S&&c34().prefs.tone!=="adaptive"?c34().prefs.tone:style)};
function c34VoiceState(){return cvSpeaking?"speaking":cvBusy?"processing":cvActive?"listening":"idle"}
const c34VoiceStatus=cvStatus;cvStatus=function(t){c34VoiceStatus(t);const orb=$("c34-orb");if(orb?.dataset)orb.dataset.voice=c34VoiceState();const status=$("c34-voice-state");if(status)status.textContent=t};
function c34VoicePanel(){return '<section class="card c34-voice-console"><div id="c34-orb" class="c34-orb" data-voice="'+c34VoiceState()+'" aria-hidden="true"><i></i><i></i><i></i><span>✧</span></div><h2>Talk to Compass</h2><p id="c34-voice-state" role="status">'+esc(cvMessage)+'</p>'+c15VoiceBar()+'<div class="c34-actions"><button data-c34="focus">'+(c34Focus?"Exit focus mode":"Fullscreen focus mode")+'</button><button data-c34="wake">'+(c34().prefs.wake?"Wake word on":"Enable wake word")+'</button><button data-c34="prefs">Voice &amp; appearance</button></div><small>Wake word requires an active foreground microphone session. Say “Hey Compass,” then a command. Browser speech availability varies. Stop voice any time.</small></section>'}
function c34CashRows(logs,days,day){const rows=c23Cashflow(logs,czDays(days,day));return {rows,income:rows.reduce((n,r)=>n+r.income,0),outflow:rows.reduce((n,r)=>n+r.outflow,0),daysRecorded:rows.filter(r=>r.income||r.outflow).length}}
function c34CashPanel(){
 const p=c34CashRows(S.logs,c34Days,date()),max=Math.max(1,...p.rows.flatMap(r=>[r.income,r.outflow]));
 return '<section class="card"><div class="row"><h2>Recorded cash flow</h2><div class="c34-switch"><button class="'+(c34Days===7?"primary":"")+'" data-c34="days" data-days="7">7D</button><button class="'+(c34Days===30?"primary":"")+'" data-c34="days" data-days="30">30D</button></div></div><div class="c34-stat-grid">'+metric("Income",money(p.income),"Recorded")+metric("Outflow",money(p.outflow),"Recorded")+metric("Net",money(p.income-p.outflow),p.daysRecorded+" days with cash movement")+'</div><div class="c34-chart" aria-label="Recorded cash movement">'+p.rows.map(r=>'<div class="c34-chart-line"><span>'+esc(r.day.slice(5))+'</span><div><i class="c34-income" style="width:'+r.income/max*100+'%"></i><i class="c34-outflow" style="width:'+r.outflow/max*100+'%"></i></div><small>'+esc(money(r.income)+" / "+money(r.outflow))+'</small></div>').join("")+'</div><small>Gold: income. Grey: outflow. No entry is not a verified zero balance. No bank access or transactions occur here.</small></section><section class="card"><h2>Models and obligations</h2>'+c30BudgetRisk(finance(),S.settings).map(s=>'<p>'+esc(s)+'</p>').join("")+'<div class="c34-actions"><button data-page="money">Financial workspace</button><button data-c15-jump="money" data-c15-section="Savings and recurring costs">Savings &amp; subscriptions</button><button data-c15-jump="money" data-c15-section="Bill reminder generator">Due bills</button><button data-c15-jump="settings" data-c15-section="External integrations">Bank connection</button></div></section>';
}
function c34Sources(r){
 const evidence=c28Evidence(r);return {sources:evidence.sources,domains:evidence.domains,assessment:evidence.assessment};
}
function c34ResearchPanel(){const records=c11().research.filter(r=>r.status==="Complete").slice(-5).reverse();return '<section class="card"><h2>Public research</h2><p>Search Wikipedia and Crossref for public starting points, or schedule an approved server job. Saved source URLs and provider labels remain reviewable.</p><div class="c34-actions"><button class="primary" data-c34="search">Public lookup</button><button data-c22="news">Public news lookup</button><button data-c34="cloud">Schedule cloud news or browser</button><button data-c30="digest">Export research digest</button></div></section>'+cxList(records,r=>{const a=c34Sources(r);return '<section class="card"><h2>'+esc(r.question)+'</h2><p>'+a.sources.length+' source records · '+a.domains.length+' domains</p><small>'+esc(a.assessment)+'</small>'+a.sources.map(s=>'<div class="list"><a target="_blank" rel="noopener noreferrer" href="'+esc(s.url)+'">'+esc(s.title)+'</a><small class="c34-block">'+esc(new URL(s.url).hostname+" · "+(s.provider||"source link"))+'</small><p>'+esc(s.snippet||"Open the source to inspect its claims.")+'</p></div>').join("")+'<button data-c24="review" data-id="'+esc(r.id)+'">Record evidence review</button></section>'},"No saved public research yet.") }
function c34BrainPanel(){const x=c34(),facts=c34CurrentFacts(x),hits=c34MemoryQuery?c30MemorySearch(cx().memories,c34MemoryQuery):[];return '<section class="card"><h2>Personal reasoning</h2><p>'+esc(c34NextQuestion())+'</p><div class="c34-actions"><button class="primary" data-c34="fact">Save fact</button><button data-c34="compare">Compare decisions</button><button data-page="memory">Memory library</button><button data-c34="memorySearch">Search memory</button></div>'+(c34MemoryQuery?'<h3>Matching saved notes</h3>'+cxList(hits,r=>'<div class="list"><strong>'+esc(r.r.title)+'</strong><p>'+esc(r.r.text)+'</p></div>',"No matching notes."):"")+'</section><section class="card"><div class="row"><h2>Learned facts</h2><small>'+facts.length+' saved</small></div>'+cxList(facts,f=>'<div class="list row"><div><strong>'+esc(f.key)+'</strong><p>'+esc(f.value)+'</p></div><button class="small" data-c34="fact" data-id="'+esc(f.id)+'">Correct</button> <button class="small" data-c34="factRemove" data-id="'+esc(f.id)+'">Forget</button></div>',"Try “Remember my favorite color is gold.”")+'<details><summary>Correction history ('+x.corrections.length+')</summary>'+cxList(x.corrections.slice(-8).reverse(),f=>'<p>'+esc(f.day+" · "+f.key+": "+f.old+" → "+f.value)+'</p>',"No corrections yet.")+'</details><p class="muted">Explicit facts only. No training of a model or automatic storage of unrelated conversations.</p></section>'}
function c34AgentPanel(){
 const rules=c34().rules,missions=c32().missions;
 return '<section class="card"><h2>Coordinated missions</h2><p>Specialists produce reports, then the coordinator synthesizes the completed handoffs locally.</p><div class="c34-template-grid">'+Object.entries(c34Templates).map(([id,t])=>'<button class="c34-template" data-c34="delegate" data-id="'+id+'"><strong>'+esc(t.title)+'</strong><small>'+t.roles.length+' ordered workers</small><span>Delegate ›</span></button>').join("")+'</div></section><section class="card"><div class="row"><h2>Recurring missions</h2><button class="primary" data-c34="rule">New schedule</button></div><p>Local scheduler runs while Compass is open and visible. Previous incomplete work blocks duplicate runs.</p>'+cxList(rules,r=>{const m=missions.find(v=>v.id===r.lastMission);return '<div class="list"><strong>'+esc(c34Templates[r.template].title)+'</strong><p>'+esc(r.repeat+" · next "+r.next+" "+r.time+" · "+(r.enabled?"Enabled":"Paused"))+'</p><small>'+esc(m?"Last mission: "+m.status+" · "+r.attempts+"/2 retries":"No runs yet")+'</small><div class="c34-actions"><button class="small" data-c34="ruleToggle" data-id="'+esc(r.id)+'">'+(r.enabled?"Pause schedule":"Resume schedule")+'</button><button class="small" data-c34="ruleRemove" data-id="'+esc(r.id)+'">Remove schedule</button></div></div>'},"No recurring coordinated missions scheduled.")+'</section><section class="card"><div class="row"><h2>Activity</h2><button data-page="agents">Agent workspace</button></div>'+cxList(missions.slice(-8).reverse(),m=>'<div class="list"><strong>'+esc(m.title)+'</strong><div class="c34-steps">'+m.steps.map(s=>'<span class="c34-step '+esc(s.status)+'" title="'+esc(c32Kinds[s.kind]+": "+s.status)+'">'+esc(s.status==="complete"?"✓":s.status==="failed"?"!":"○")+'</span>').join("")+'</div><small>'+esc(m.status+" · "+m.steps.filter(s=>s.status==="complete").length+"/"+m.steps.length+" complete")+'</small></div>',"No missions recorded.")+'</section>';
}
function c34PersonalPanel(){return '<section class="card"><h2>Today’s plan</h2>'+c30NextSteps(S,date()).map(t=>'<div class="list">'+esc(t)+'</div>').join("")+'<div class="c34-actions"><button data-page="planner" class="primary">Planner</button><button data-page="goals">Tasks &amp; goals</button><button data-page="automation">Reminders</button><button data-c15-jump="automation" data-c15-section="Location reminders">Location reminders</button><button data-c15-jump="assistant" data-c15-section="Email workspace">Email workspace</button></div></section><section class="card"><h2>Goals and habits</h2>'+cxList(S.goals.slice(0,8),g=>{const r=c30GoalPace(g,date());return '<div class="list"><strong>'+esc(g.title)+'</strong><p>'+esc(r?r.remaining+" remaining":g.progress+" / "+g.target)+'</p></div>'},"No goals logged.")+c30HabitReview(cx().routines,date()).slice(0,8).map(r=>'<div class="list">'+esc(r.title+" · "+r.previous+" → "+r.current+" logged completions")+'</div>').join("")+'<button data-page="progression">View progress</button></section>'}
function c34SystemPanel(){const cp=c7BackupRead(),flags=c8Flags||{};return '<section class="card"><h2>Runtime status</h2><div class="c34-runtime"><span>Local vault</span><strong>Unlocked</strong><span>Private backend</span><strong>'+esc(c8Conn?"Connected session":"Not connected")+'</strong><span>Server jobs</span><strong>'+esc(c8Conn&&flags.agentJobs?"Reported configured":"Not available")+'</strong><span>Free-first fallback</span><strong>'+esc(flags.agentFallback?"Reported configured":"Off or older server")+'</strong><span>iPhone companion</span><strong>Source code only</strong></div>'+(c34Metrics?'<p>'+esc("Server uptime "+c34Metrics.uptimeSeconds+" s · "+c34Metrics.requests+" requests · "+c34Metrics.serverErrors+" server errors · p95 "+(c34Metrics.p95Ms??"unavailable")+" ms")+'</p>':"")+'<div class="c34-actions"><button data-c34="health" '+(!c8Conn?"disabled":"")+'>Refresh server metrics</button><button data-page="settings">Connections &amp; permissions</button></div></section><section class="card"><h2>Recovery and synchronization</h2><p>Encrypted local checkpoint: '+(c7().checkpoints?"Enabled":"Off")+' · '+esc(cp?cp.day:"No checkpoint")+'</p><div class="c34-actions"><button data-c7="checkpointToggle">Toggle checkpoint</button><button data-c7="checkpointNow">Save checkpoint</button><button data-c7="checkpointExport">Export encrypted copy</button><button data-c24="backupCheck">Validate vault</button><button data-c15-jump="settings" data-c15-section="Encrypted cloud sync &amp; recovery">Cloud sync</button></div><p class="muted">A local checkpoint is not independent backup. Cross-device sync and background work require a connected private server. No paid service is enabled by this release.</p></section>'}
function c34Panel(){const views={intelligence:typeof c36Panel==="function"?c36Panel:c34BrainPanel,brain:c34BrainPanel,agents:c34AgentPanel,research:c34ResearchPanel,personal:c34PersonalPanel,money:c34CashPanel,creative:typeof c35CreativePanel==="function"?c35CreativePanel:()=>"",voice:c34VoicePanel,system:c34SystemPanel};
 return '<div class="row c34-title"><div><h1>Compass Studio</h1><p class="muted">Your work, records and agents in one place.</p></div><small>4.0</small></div><div class="c34-tabs" aria-label="Studio sections">'+c34Tabs.map(([id,n])=>'<button class="'+(c34Tab===id?"primary":"")+'" data-c34="tab" data-tab="'+id+'" aria-pressed="'+(c34Tab===id)+'">'+n+'</button>').join("")+'</div>'+views[c34Tab]();
}
function c34PrefsEditor(){const st=S,p=c34().prefs;form("Voice and dashboard preferences",'<label>Voice tone<select name="tone">'+["adaptive","warm","calm","crisp"].map(v=>'<option '+(v===p.tone?"selected":"")+'>'+v+'</option>').join("")+'</select></label><label>Dashboard layout<select name="dashboard">'+["balanced","focus","metrics"].map(v=>'<option '+(v===p.dashboard?"selected":"")+'>'+v+'</option>').join("")+'</select></label><label>Color accent<select name="accent">'+["gold","mono"].map(v=>'<option '+(v===p.accent?"selected":"")+'>'+v+'</option>').join("")+'</select></label>',async d=>{if(S!==st)return;const tone=String(d.get("tone")),dashboard=String(d.get("dashboard")),accent=String(d.get("accent"));if(!["adaptive","warm","calm","crisp"].includes(tone)||!["balanced","focus","metrics"].includes(dashboard)||!["gold","mono"].includes(accent))throw Error("Invalid preferences");await c34Change(x=>Object.assign(x.prefs,{tone,dashboard,accent}));toast("Preferences saved.")})}
c33NavDesktop.splice(0,0,["studio","✧","Studio"]);
c15Routes.unshift(["studio","Compass Studio","brain memory voice creative research system agent schedules","✧"]);
const c34Home=home;home=function(){const h=c34Home();return '<div class="c34-launch row"><div><strong>Compass Studio</strong><small class="c34-block">Intelligence, missions, creative tools and voice</small></div><button data-page="studio" class="small">Open ›</button></div>'+h};
const c34RenderBase=render;render=function(){c34RenderBase();if(!S)return;const root=$("app"),main=$("main");if(root?.dataset){root.dataset.accent=c34().prefs.accent;root.dataset.c34Focus=String(page==="studio"&&c34Tab==="voice"&&c34Focus)}if(main?.dataset){main.dataset.layout=c34().prefs.dashboard}if(page==="studio"){const nav=$("nav");if(nav?.querySelector){const b=nav.querySelector('[data-page="more"]');if(b){b.classList.add("active");b.setAttribute("aria-current","page")}}}};
const c34Disconnect=c8Disconnect;c8Disconnect=function(){c34WakeUntil=0;c34Focus=false;c34Metrics=null;c34ImageInfo=null;c34Graphic=null;c34MemoryQuery="";c34DraftId=null;c34Tab="intelligence";return c34Disconnect()};
document.addEventListener("click",async e=>{const b=e.target.closest("[data-c34]");if(!S||!b)return;const st=S;try{switch(b.dataset.c34){
 case "tab":if(c34Tabs.some(t=>t[0]===b.dataset.tab)){c34Tab=b.dataset.tab;c34Focus=false;render()}break;
 case "fact":c34FactEditor(b.dataset.id);break;
 case "factRemove":{const f=c34().facts.find(v=>v.id===b.dataset.id);if(f&&confirm("Forget this saved fact and its correction history?"))await c34Change(x=>{x.facts=x.facts.filter(v=>v.id!==f.id);x.corrections=x.corrections.filter(v=>v.key!==f.key);cx().memories=cx().memories.filter(v=>v.id!==f.memoryId)});break}
 case "compare":c18DecisionForm();break;
 case "memorySearch":form("Find matching memory",field("Keywords","q","text","","required maxlength='300'"),async d=>{if(S===st){c34MemoryQuery=c34Text(d.get("q"),300);render()}});break;
 case "delegate":c34Delegate(b.dataset.id);break;
 case "rule":c34RuleEditor();break;
 case "ruleToggle":await c34Change(x=>{const r=x.rules.find(v=>v.id===b.dataset.id);if(r)r.enabled=!r.enabled});break;
 case "ruleRemove":if(confirm("Remove the recurring schedule? Existing missions remain."))await c34Change(x=>{x.rules=x.rules.filter(r=>r.id!==b.dataset.id)});break;
 case "search":form("Public source lookup",field("Public topic","topic","text","","required maxlength='300'"),async d=>{if(S===st)await c23Research(c32Topic(d.get("topic")))});break;
 case "cloud":c32Open("cloud");break;
 case "days":if([7,30].includes(Number(b.dataset.days))){c34Days=Number(b.dataset.days);render()}break;
 case "prefs":c34PrefsEditor();break;
 case "focus":c34Focus=!c34Focus;render();break;
 case "wake":if(c34().prefs.wake||confirm("Use wake-word filtering while the active browser microphone is listening? Your device speech service may process speech before the wake word. This is not an always-on or background microphone.")){await c34Change(x=>{x.prefs.wake=!x.prefs.wake});c34WakeUntil=0}break;
 case "health":{const c=c8Conn;if(!c)throw Error();const a=await c8Call("/diagnostics/health",{},c);if(S===st&&c8Conn===c){c34Metrics={uptimeSeconds:Number(a.uptimeSeconds),requests:Number(a.requests),serverErrors:Number(a.serverErrors),p95Ms:a.p95Ms===null?null:Number(a.p95Ms)};render()}break}
 }}catch{if(S===st)toast("Studio could not complete that operation. Review your input or connection.")}});

function c34DeepLink(){if(!S||location.hash!=="#studio")return;c34Tab="intelligence";go("studio");try{history.replaceState(null,"",location.pathname+location.search)}catch{}}
const c34OpenVaultBase=c27OpenVault;c27OpenVault=function(){c34OpenVaultBase();c34DeepLink()};
window.addEventListener("hashchange",c34DeepLink);
