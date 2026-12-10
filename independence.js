/* Phase 3: capability router, local agent queue and permission controls. */
const c18Version="1.2";
let c18Running=false,c18ReconnectBusy=false,c18ReconnectPaused=false,c18ReconnectAt=0,c18Failures=0,c18ModelBusy=false,c18Epoch=0,c18DecisionResult="";
function c18(){const x=cx().independence??={};x.permissions??={};x.queue??=[];x.receipts??=[];x.archive??=[];x.context??={};x.shortcuts??=[];x.rules??=[];x.durations??={};x.briefings??={enabled:false,morning:"07:00",evening:"20:00",seen:{}};return x}
const c18Permissions={ai:"External AI chat",research:"Public research",gmail:"Gmail read and send",calendar:"Connected Google Calendar",bank:"Read-only financial providers",push:"Background notification requests",cloud:"Encrypted cloud sync",neural:"External neural voice",shortcuts:"Saved iPhone Shortcuts"};
function c18Allowed(k){return !!S&&c18().permissions[k]!==false}
function c18Scope(path){if(path==="/chat"||path==="/chat/backup")return "ai";if(path.startsWith("/research"))return "research";if(path.startsWith("/gmail/"))return "gmail";if(path.startsWith("/calendar/"))return "calendar";if(path.startsWith("/bank/")||path.startsWith("/credit/"))return "bank";if(path.startsWith("/push/"))return "push";if(path.startsWith("/vault/"))return "cloud";if(path==="/voice")return "neural";return null}
const c18CallBase=c8Call;c8Call=async function(path,b={},conn=c8Conn,signal){const scope=c18Scope(path);if(scope&&!c18Allowed(scope))throw Error(c18Permissions[scope]+" paused in Permissions center.");return c18CallBase(path,b,conn,signal)};
const c18DisconnectBase=c8Disconnect;c8Disconnect=function(){c18Epoch++;c18ModelBusy=false;c18DecisionResult="";return c18DisconnectBase()};
const c18ReconnectBase=c8ReconnectSaved;
let c18ReconnectTask=null;
function c18ReconnectEligible(manual=false){return !!S&&!!key&&!document.hidden&&c8DevicePresent()&&!c8Conn&&(manual||(!c18ReconnectPaused&&c18().autoReconnect!==false&&c18Failures<3))}
c8ReconnectSaved=async function(manual=false){
 if(!c18ReconnectEligible(manual))return;
 if(c18ReconnectTask)return c18ReconnectTask;
 if(manual){c18ReconnectPaused=false;c18Failures=0}
 const st=S,epoch=c18Epoch;
 c18ReconnectBusy=true;c18ReconnectAt=Date.now();
 c18ReconnectTask=(async()=>{try{await c18ReconnectBase();if(S===st&&epoch===c18Epoch){if(c8Conn)c18Failures=0;else c18Failures++}}finally{c18ReconnectBusy=false;c18ReconnectTask=null}})();
 return c18ReconnectTask;
};
function c18MaybeReconnect(){if(!S||!key||document.hidden||c18ReconnectPaused||c18ReconnectBusy||c8Conn||!c8DevicePresent()||c18().autoReconnect===false||c18Failures>=3||Date.now()-c18ReconnectAt<90000)return;void c8ReconnectSaved()}
document.addEventListener("click",e=>{const b=e.target.closest("[data-c8]");if(!b)return;if(["disconnect","forgetDevice"].includes(b.dataset.c8))c18ReconnectPaused=true;else if(["connect","reconnect"].includes(b.dataset.c8)){c18ReconnectPaused=false;c18Failures=0}});
document.addEventListener("visibilitychange",()=>{if(!document.hidden)c18MaybeReconnect()});
window.addEventListener("online",()=>{c18Failures=0;c18MaybeReconnect()});
setInterval(c18MaybeReconnect,90000);
const c18ChatBase=c8ChatFallback;c8ChatFallback=async function(q){
 if(!c18Allowed("ai"))return "External AI is paused. Your local tools still work.";
 const st=S,epoch=c18Epoch;
 if(!c8Conn&&c18ReconnectEligible())await c8ReconnectSaved();
 if(S!==st||epoch!==c18Epoch)return null;
 const answer=await c18ChatBase(q);
 if(typeof answer==="string"&&/^(?:Connected AI request failed|Independent AI is unavailable)/i.test(answer))return answer+" Local tasks, memory, reminders and planning still work. Use Tools > Diagnostics to check the provider.";
 return answer;
};
function c18Text(raw){return c16Normalize(String(raw)).replace(/[.!?]+$/,"").trim()}
function c18Date(v,now=new Date()){if(v==="today")return date(now);if(v==="tomorrow")return c7DayOffset(date(now),1);if(validDay(v)&&v>=date(now)&&v<=c7DayOffset(date(now),365))return v;return null}
function c18Tool(raw,now=new Date()){
 const t=c18Text(raw),low=t.toLowerCase();let m;
 if(!t||/\b(?:don't|do not|never|cancel|delete|remove|instead of)\b/i.test(t))return null;
 const day=c17PlanningIntent(raw)||c17PlanningIntent(t);
 if(day)return {tool:"plan",day:c18Date(day,now)};
 if((m=low.match(/^(?:plan|organize|organise|prepare)(?: my (?:day|schedule))?(?: for)? (today|tomorrow|\d{4}-\d{2}-\d{2})$/))&&c18Date(m[1],now))return {tool:"plan",day:c18Date(m[1],now)};
 if((m=low.match(/^(?:queue|prepare later|add to (?:my )?queue) (?:a )?(?:day plan|plan|schedule)(?: for)? (today|tomorrow|\d{4}-\d{2}-\d{2})$/))&&c18Date(m[1],now))return {tool:"queuePlan",day:c18Date(m[1],now)};
 if(/^(?:show|open|list)(?: me)?(?: my| the)? (?:agent queue|task queue|job queue|work queue|queued work)$/.test(low))return {tool:"navigate",page:"automation",section:"Agent task queue"};
 if(/^(?:show|open)(?: me)?(?: my| the)? (?:permissions|permission center|permissions center)$/.test(low))return {tool:"navigate",page:"settings",section:"Permissions center"};
 if(/^(?:morning briefing|give me (?:my |a )?morning briefing|what's on today)$/.test(low))return {tool:"briefing",period:"morning"};
 if(/^(?:evening briefing|evening review|give me (?:my |an? )?evening review|review my day)$/.test(low))return {tool:"briefing",period:"evening"};
 if(/^(?:what (?:did|were) we (?:just )?(?:discuss|discussing|talk about|talking about)|what was (?:my|our) last (?:request|conversation)|what did i ask you last)$/.test(low))return {tool:"context"};
 if((m=low.match(/^(?:what (?:about|if)|how about|and) (today|tomorrow)$/)))return {tool:"followup",day:c18Date(m[1],now)};
 // Use the existing validated deterministic parsers rather than duplicate their write logic.
 const p=c14Parse(t,now);if(p&&p.kind!=="complex")return {tool:"local",text:t};
 if(cvIntent(t)||c5Intent(t))return {tool:"local",text:t};
 return null;
}
function c18Candidate(raw){const t=c18Text(raw);return !cmSensitive(t)&&t.length<=700&&/^(?:(?:please|help me)\s+)?(?:schedule|plan|organize|organise|create|add|set|remind|remember|block|make|build|prepare|put|draft)\b/i.test(t)&&!/\b(?:delete|remove|cancel|send|purchase|buy|transfer|pay|book|call|text|password|don't|do not|never)\b/i.test(t)}
function c18ValidateProposal(raw,day){
 const a=JSON.parse(String(raw).trim().replace(/^\x60\x60\x60(?:json)?\s*/i,"").replace(/\s*\x60\x60\x60$/,""));
 if(!a||Array.isArray(a)||typeof a!=="object")throw Error("Invalid proposal");
 if(a.tool==="plan"){if(!c18Date(a.date)||a.date!==day&&a.date<day)throw Error("Invalid planning date");return {tool:"plan",day:a.date}}
 if(a.tool==="actions"&&Array.isArray(a.actions)&&a.actions.length>=1&&a.actions.length<=5)return {tool:"actions",actions:a.actions.map(v=>c11Action(v,day))};
 if(a.tool==="clarify"&&typeof a.question==="string"&&!cmSensitive(a.question))return {tool:"clarify",question:a.question.slice(0,250)};
 throw Error("Unsupported tool proposal");
}
function c18RememberContext(tool,day=null){const x=c18();x.context={tool,day,at:new Date().toISOString()}}
async function c18Reply(raw,reply,tool,day=null){const st=S;if(!st)return;const x=c18(),previous=x.context,rows=S.chat.slice();c18RememberContext(tool,day);S.chat.push({role:"you",text:String(raw).slice(0,1000)},{role:"compass",text:reply});try{await persist()}catch(err){if(S===st){x.context=previous;S.chat=rows}throw err}if(S===st)render()}
async function c18Prepare(raw,day){
 const st=S,a=c16Plan(day);if(!a.length){await c18Reply(raw,"No free slots on "+day+". Adjust your planning hours or review existing appointments.","plan",day);return}
 if(c11Draft?.actions?.length&&!confirm("Replace the current unapproved draft?"))return;
 const actions=a.map(v=>c11Action(v,date()));c16Preflight(actions);
 const before={draft:c11Draft,pending:c11().pending,page,mode:c15AssistantMode};
 c11Draft={actions};c11().pending=actions;page="assistant";c15AssistantMode="chat";
 try{await c18Reply(raw,"Prepared "+actions.length+" local time blocks for "+day+". Review and approve them. Nothing is scheduled yet.","plan",day)}catch(err){if(S===st){c11Draft=before.draft;c11().pending=before.pending;page=before.page;c15AssistantMode=before.mode;render()}throw err}
}
async function c18Propose(raw){
 if(c18ModelBusy||!c8Conn||!c8Flags?.chat||!c18Allowed("ai"))return false;
 if(!confirm("Use the connected AI to interpret this one request? Only the request and local date are sent. The result will be reviewed before any action."))return true;
 const st=S,conn=c8Conn,epoch=c18Epoch;c18ModelBusy=true;
 try{
 const question='Select only an allowed tool. Return JSON, no Markdown. {"tool":"plan","date":"YYYY-MM-DD"} for a day plan; {"tool":"actions","actions":[...]} for up to five local records: task {type,title,date}, event {type,title,date,time,minutes}, reminder {type,title,date,time,repeat} (once/daily/weekly), remember {type,title,text}. Otherwise {"tool":"clarify","question":"short question"}. No other tools, external actions or deletions. Dates relative to '+date()+', time '+new Date().toTimeString().slice(0,5)+'. Request: '+raw;
 const a=await c8Call("/chat",{question,history:[]},conn);
 if(S!==st||conn!==c8Conn||epoch!==c18Epoch)return true;
 const p=c18ValidateProposal(a.answer,date());
 if(p.tool==="clarify"){await c18Reply(raw,p.question,"clarify");return true}
 if(p.tool==="plan"){if(!confirm("Prepare a local plan for "+p.day+"?"))return true;await c18Prepare(raw,p.day);return true}
 c16Preflight(p.actions);if(c11Draft?.actions?.length&&!confirm("Replace existing unapproved proposal?"))return true;
 c11Draft={actions:p.actions};c11().pending=p.actions;page="assistant";c15AssistantMode="chat";await c18Reply(raw,"Prepared "+p.actions.length+" validated action proposals. Review before saving.","proposal");return true;
 }catch{if(S===st&&epoch===c18Epoch)await c18Reply(raw,"The AI could not prepare a valid action. Nothing was saved as an action. Try the local planner, tasks or reminder form.","clarify");return true}
 finally{if(epoch===c18Epoch)c18ModelBusy=false}
}
// Independent local draft queue. No model calls, purchases, sends or background execution.
function c18QueueAdd(day,runDay=date()){const x=c18();if(!c18Date(day)||!c18Date(runDay)||runDay>day)throw Error("Invalid queue dates");if(x.queue.length>=50)throw Error("Queue limit reached");if(x.queue.some(j=>j.day===day&&["queued","ready"].includes(j.status)))throw Error("A plan for this date is already queued");const j={id:uid(),kind:"plan",day,runDay,status:"queued",actions:[],created:new Date().toISOString()};x.queue.push(j);return j}
function c18QueuePrepare(j){if(j.kind!=="plan"||j.status!=="queued")throw Error("Job is not queued");if(j.day<date()){j.status="expired";j.error="Planning date passed";return}try{const a=c16Plan(j.day).map(v=>c11Action(v,date()));if(!a.length)throw Error("No available planning slots");c16Preflight(a);j.actions=a;j.status="ready";j.prepared=new Date().toISOString();delete j.error}catch(e){j.status="blocked";j.error=String(e.message||"Planning unavailable").slice(0,160)}}
async function c18QueueTick(){
 if(!S||document.hidden||c18Running||c14Busy||c16AutoBusy||c13Busy||c11Sending||c18ModelBusy||$("modal").open)return;
 const x=c18();if(x.autoQueue!==true)return;
 const j=x.queue.find(j=>j.status==="queued"&&j.runDay<=date());if(!j)return;
 const st=S,old={...j};c18Running=true;try{c18QueuePrepare(j);await persist();if(S===st){render();toast(j.status==="ready"?"A queued plan is ready for approval.":"A queued plan needs attention.")}}catch{if(S===st)Object.assign(j,old)}finally{c18Running=false}
}
async function c18ApplyJob(j){
 if(!S||j.status!=="ready"||c18Running)throw Error("Job is not ready");
 const a=j.actions.map(v=>c11Action(v,date()));if(!a.length||a.length>5)throw Error("Invalid job");c16Preflight(a);
 if(!confirm("Save these "+a.length+" local actions?\n\n"+a.map(c11Describe).join("\n")))return;
 const st=S,x=c18(),z=cz(),c=cx(),i=c11(),old={tasks:S.tasks.slice(),events:c.events.slice(),memories:c.memories.slice(),reminders:z.reminders.slice(),approvals:i.approvals.slice(),receipts:x.receipts.slice(),job:{...j}};
 c18Running=true;
 try{for(const v of a)c11Apply(v);j.status="complete";j.completed=new Date().toISOString();j.progress=a.length;x.receipts.push({id:uid(),jobId:j.id,day:date(),count:a.length,kind:"local queue"});x.receipts=x.receipts.slice(-100);await persist();if(S===st){render();toast("Workflow complete: "+a.length+" saved records.")}}
 catch(e){if(S===st){S.tasks=old.tasks;c.events=old.events;c.memories=old.memories;z.reminders=old.reminders;i.approvals=old.approvals;x.receipts=old.receipts;Object.assign(j,old.job);render()}throw e}
 finally{c18Running=false}
}
setInterval(()=>void c18QueueTick(),30000);
document.addEventListener("visibilitychange",()=>{if(!document.hidden)void c18QueueTick()});
// Exact duplicates only, reversible archive; no inferred facts or automatic deletion.
function c18DuplicateGroups(rows){const m=new Map();for(const r of rows){const k=cmNorm(r.text);if(k.length<5)continue;if(!m.has(k))m.set(k,[]);m.get(k).push(r)}return [...m.values()].filter(a=>a.length>1)}
function c18Consolidate(){const x=c18(),m=cx().memories,groups=c18DuplicateGroups(m),duplicates=groups.flatMap(g=>g.slice(0,-1));if(!duplicates.length)return 0;if(x.archive.length+duplicates.length>500)throw Error("Archive limit reached; export backup first");x.archive.push(...duplicates);const ids=new Set(duplicates.map(r=>r.id));cx().memories=m.filter(r=>!ids.has(r.id));return duplicates.length}
// Adaptive schedule: explicit weekly unavailable times and optional task-specific durations.
const c18PlanBase=c16Plan;
function c18ExtraBusy(day,rules){const weekday=new Date(day+"T12:00:00").getDay();return rules.filter(r=>r.weekday===weekday&&c7Time(r.start)&&c7Time(r.end)&&r.start<r.end).map(r=>({day,time:r.start,minutes:c7Minutes(r.end)-c7Minutes(r.start),title:"Reserved time"}))}
function c18AdaptivePlan(day,now=new Date(),opts=c16()){
 if(!validDay(day)||day<date(now)||!c7Time(opts.planStart)||!c7Time(opts.planEnd)||opts.planStart>=opts.planEnd)return [];
 const x=c18(),duration=[15,30,45,60].includes(opts.block)?opts.block:30,lo=Math.max(c7Minutes(opts.planStart),day===date(now)?Math.ceil((now.getHours()*60+now.getMinutes()+5)/15)*15:0),hi=c7Minutes(opts.planEnd);
 if(lo>=hi)return [];
 const busy=[...c16BusyEvents(cx().events,c9Calendar?.events,day),...c18ExtraBusy(day,x.rules)];
 for(const r of cx().routines)if(c7Time(r.time)&&!r.days.includes(day))busy.push({day,time:r.time,minutes:duration});
 const tasks=S.tasks.filter(t=>!t.done&&t.date<=day&&!cmSensitive(t.title)&&!cx().events.some(e=>e.day===day&&cmNorm(e.title)===cmNorm(t.title))).sort((a,b)=>a.date.localeCompare(b.date)).slice(0,5);
 if(!tasks.length)return c7Slots(busy,day,c7Clock(lo),c7Clock(hi),duration,3).map((time,i)=>({type:"event",title:["Review priorities","Focused work on a chosen priority","Review progress and prepare next steps"][i],date:day,time,minutes:duration}));
 const out=[];for(const t of tasks){const n=[15,30,45,60,90,120].includes(x.durations[t.id])?x.durations[t.id]:duration;const time=c7Slots(busy,day,c7Clock(lo),c7Clock(hi),n,1)[0];if(!time)continue;const a={type:"event",title:t.title.slice(0,140),date:day,time,minutes:n};out.push(a);busy.push({day,time,minutes:n})}return out;
}
c16Plan=c18AdaptivePlan;c14DayPlan=c18AdaptivePlan;
const c18PreflightBase=c16Preflight;c16Preflight=function(actions){c18PreflightBase(actions);for(const a of actions.filter(a=>a.type==="event")){if(c11Conflict(a,[],c18ExtraBusy(a.date,c18().rules),[],[]))throw Error("Overlaps your reserved weekly time: "+a.title)}return true};
function c18Brief(period){const today=date(),tasks=S.tasks.filter(t=>t.date<=today),events=cx().events.filter(e=>e.day===today),done=tasks.filter(t=>t.done).length,open=tasks.length-done,due=cz().reminders.filter(r=>r.enabled!==false&&r.day<=today).length;
 if(period==="evening")return "Evening review: "+done+" completed priorities, "+open+" still open. Recorded water: "+total("water")+" oz. Recorded protein: "+total("meal")+" g. Tomorrow has "+cx().events.filter(e=>e.day===c7DayOffset(today,1)).length+" local events. Review unfinished tasks and prepare tomorrow.";
 return "Morning briefing: "+open+" open priorities, "+events.length+" local calendar events, "+due+" enabled reminders with a start date today or earlier. "+(events.length?"First local event: "+events.slice().sort((a,b)=>a.time.localeCompare(b.time))[0].time+". ":"")+"Review your schedule and choose your next priority.";
}
function c18BriefTick(){if(!S||document.hidden)return;const b=c18().briefings,now=new Date(),t=now.toTimeString().slice(0,5),day=date();if(!b.enabled||c7Quiet(t,c7().quietStart,c7().quietEnd))return;const p=t>=b.evening?"evening":t>=b.morning?"morning":null;if(!p)return;const k=p+"|"+day;if(b.seen[k])return;b.seen=Object.fromEntries(Object.entries(b.seen).filter(([id])=>id.endsWith(day)));b.seen[k]=true;persist().then(()=>{if(S&&!document.hidden)toast("Your "+p+" briefing is ready.")}).catch(()=>{delete b.seen[k]})}
setInterval(c18BriefTick,60000);
function c18Decision(options,criteria){const opts=options.map(x=>x.trim()).filter(Boolean);if(opts.length<2||opts.length>4)throw Error("Enter two to four options");if(criteria.length!==3||criteria.some(c=>!c.name||!Number.isFinite(c.weight)||c.weight<0||c.weight>10)||criteria.every(c=>c.weight===0))throw Error("Enter three weighted criteria");return {options:opts,criteria}}
function c18RankDecision(options,criteria,scores){const sum=criteria.reduce((a,b)=>a+b.weight,0);return options.map((name,i)=>({name,score:criteria.reduce((n,c,j)=>n+c.weight*scores[i][j],0)/sum})).sort((a,b)=>b.score-a.score)}
function c18DecisionForm(){const st=S;form("Compare options locally",'<label>Options, one per line (2–4)<textarea name="options" required maxlength="500"></textarea></label>'+[1,2,3].map((n,i)=>field("Criterion "+n,"c"+n,"text",["Cost","Time","Goal alignment"][i],"required maxlength='80'")+field("Importance 0–10","w"+n,"number",[8,6,10][i],"required min='0' max='10'")).join(""),async d=>{if(S!==st)return;const a=c18Decision(String(d.get("options")).split(/\n/),[1,2,3].map(n=>({name:String(d.get("c"+n)).trim(),weight:Number(d.get("w"+n))})));setTimeout(()=>{if(S!==st)return;form("Rate each option, 0–10 (higher is better)",a.options.map((name,i)=>'<h3>'+esc(name)+'</h3>'+a.criteria.map((c,j)=>field(c.name,"s"+i+j,"number",5,"required min='0' max='10' step='1'")).join("")).join(""),async d2=>{if(S!==st)return;const scores=a.options.map((_,i)=>a.criteria.map((_,j)=>Number(d2.get("s"+i+j))));if(scores.flat().some(n=>!Number.isFinite(n)||n<0||n>10))throw Error("Invalid rating");const ranked=c18RankDecision(a.options,a.criteria,scores);c18DecisionResult=ranked.map(r=>r.name+": "+r.score.toFixed(2)+"/10").join("\n");const rec={id:uid(),title:"Decision comparison",text:c18DecisionResult,day:date()};cx().memories.push(rec);await save()})},0)})}
function c18QueuePanel(){const x=c18();return '<div class="card"><h2>Agent task queue</h2><p>Prepare local day plans independently of Groq. Auto preparation runs only while the vault is visible and unlocked. Approval is required to save actions.</p><button data-c18="queueAdd">Queue a day plan</button> <button data-c18="autoQueue">'+(x.autoQueue?"Disable":"Enable")+' auto preparation</button>'+cxList(x.queue.slice().reverse(),j=>'<div class="list"><h3>'+esc(j.day+" plan")+'</h3><p>'+esc(j.status+" · "+(j.progress||0)+"/"+j.actions.length+" saved")+'</p>'+(j.error?'<p class="danger">'+esc(j.error)+'</p>':'')+(j.status==="queued"?'<button data-c18="queuePrepare" data-id="'+esc(j.id)+'">Prepare now</button> ':'')+(j.status==="ready"?'<details><summary>Review '+j.actions.length+' steps</summary>'+j.actions.map(a=>'<p>'+esc(c11Describe(a))+'</p>').join("")+'</details><button class="primary" data-c18="queueApply" data-id="'+esc(j.id)+'">Approve & save</button> ':'')+(j.status==="blocked"?'<button data-c18="queueRetry" data-id="'+esc(j.id)+'">Retry draft</button> ':'')+'<button data-c18="queueRemove" data-id="'+esc(j.id)+'">Remove from queue</button></div>','No queued work.')+'<small>Completed receipts: '+x.receipts.length+'. Removing a completed queue entry never deletes saved records.</small></div>'}
function c18PermissionPanel(){const x=c18();return '<div class="card"><h2>Permissions center</h2><p>Pause requests from this app without deleting saved connections. Server authorization is still configured separately; these are local controls, not an independent security audit.</p>'+Object.entries(c18Permissions).map(([k,v])=>'<div class="list row"><span>'+esc(v)+'</span><button data-c18="permission" data-id="'+k+'">'+(c18Allowed(k)?"Allowed · pause":"Paused · allow")+'</button></div>').join("")+'<div class="list"><button data-c18="modelRouter">'+(x.modelRouter?"Disable":"Enable")+' optional AI tool proposals</button><p>Every ambiguous AI tool request needs explicit consent. Local records are never included.</p><button data-c18="reconnect">'+(x.autoReconnect===false?"Enable":"Disable")+' saved auto reconnect</button></div><button data-c8="disconnect">Disconnect session</button> <button data-c8="forgetDevice">Forget saved credentials</button><p><small>Paid services remain separately disabled. Browser storage on a shared origin is not suitable for sensitive real data until reviewed.</small></p></div>'}
function c18MemoryPanel(){const x=c18(),g=c18DuplicateGroups(cx().memories);return '<div class="card"><h2>Memory consolidation</h2><p>'+g.length+' groups of exact normalized duplicate facts. Consolidation keeps the latest entry and archives copies, without inventing or combining facts.</p><button data-c18="consolidate">Review duplicate archive</button><p>'+x.archive.length+' archived copies</p><button data-c18="restoreArchive">Restore archived copies</button><p><small>Conversation references remain local; no memory is automatically shared with the provider.</small></p></div>'}
function c18PlanningPanel(){const x=c18();return '<div class="card"><h2>Adaptive scheduling</h2><p>Reserve recurring work or unavailable hours. Assign task durations to improve local planning.</p><button data-c18="rule">Add weekly reserved time</button> <button data-c18="duration">Set task duration</button>'+cxList(x.rules,r=>'<div class="list">'+esc(czWeekdays[r.weekday]+" "+r.start+"–"+r.end)+' <button data-c18="removeRule" data-id="'+esc(r.id)+'">Remove</button></div>','No weekly reserved times.')+'</div>'}
function c18BriefPanel(){const x=c18().briefings;return '<div class="card"><h2>Morning &amp; evening briefings</h2><button data-c18="morning">Morning briefing</button> <button data-c18="evening">Evening review</button><p>Automatic foreground prompts: '+(x.enabled?"On":"Off")+'</p><button data-c18="briefSettings">Configure briefing times</button><p><small>Respects quiet hours. No background delivery unless separately configured.</small></p></div>'}
function c18ShortcutsPanel(){const x=c18();return '<div class="card"><h2>Saved iPhone Shortcuts</h2><p>Add the exact name of a Shortcut already installed on your iPhone. Tap Run to hand off to iOS; Compass cannot verify what happens in Shortcuts.</p><button data-c18="shortcutAdd">Add shortcut</button>'+cxList(x.shortcuts,r=>'<div class="list"><strong>'+esc(r.name)+'</strong><p>'+esc(r.purpose)+'</p><a href="shortcuts://run-shortcut?name='+encodeURIComponent(r.name)+'" data-c18-shortcut="'+esc(r.id)+'">Run in Shortcuts</a> <button data-c18="shortcutRemove" data-id="'+esc(r.id)+'">Remove</button></div>','No saved shortcuts.')+'</div>'}
function c18GoogleSetup(){return '<div class="card"><h2>Google activation guide</h2><p>Gmail and Calendar require separate OAuth consent and a Google Cloud project you control. No accounts are authorized by this release.</p><p>Enable Gmail API and Calendar API, create OAuth credentials, obtain offline refresh tokens with least-privilege scopes, then set the existing GMAIL_* and GOOGLE_* variables privately in Railway. Enable read access first. Write and send flags remain off until approved.</p><p><a href="https://console.cloud.google.com/" target="_blank" rel="noopener noreferrer">Open Google Cloud</a> · <a href="https://developers.google.com/identity/protocols/oauth2/web-server" target="_blank" rel="noopener noreferrer">OAuth guide</a></p><button data-c16="gmailCheck">Verify Gmail read access</button> <button data-c16="calendarCheck">Verify calendar read access</button><p><small>Do not paste secrets into Compass chat. No Google sign-in flow is provisioned; setup still requires your authorization.</small></p></div>'}
const c18Settings=settings;settings=function(){return c18Settings()+c18PermissionPanel()+c18GoogleSetup()+c18BriefPanel()};
const c18Memory=cxMemory;cxMemory=function(){return c18Memory()+c18MemoryPanel()};
const c18Automation=czAutomation;czAutomation=function(){return c18Automation()+c18QueuePanel()+c18BriefPanel()};
const c18Planner=cxPlanner;cxPlanner=function(){return c18Planner()+c18PlanningPanel()};
const c18AssistantTools=c15AssistantTools;c15AssistantTools=function(){return c18AssistantTools()+c18QueuePanel()+c18ShortcutsPanel()+'<div class="card"><h2>Decision assistant</h2><p>Compare your options using weighted criteria and your own ratings. Not a prediction or financial recommendation.</p><button data-c18="decision">Compare options</button>'+(c18DecisionResult?'<p style="white-space:pre-wrap">'+esc(c18DecisionResult)+'</p>':'')+'</div>'};
const c18Home=home;home=function(){const ready=c18().queue.filter(j=>j.status==="ready").length;return (ready?'<div class="card row"><span>'+ready+' queued plan'+(ready===1?"":"s")+' ready</span><button data-c15-jump="automation" data-c15-section="Agent task queue">Review</button></div>':'')+c18Home()};
c15Direct.push(["automation","Agent queue","queued tasks draft workflow progress","▣","Agent task queue"],["settings","Permissions center","privacy approval controls","⚙","Permissions center"],["planner","Adaptive schedule","work hours reserved time task durations","◷","Adaptive scheduling"],["memory","Consolidate memory","duplicates archive restore","▤","Memory consolidation"],["settings","Google activation","OAuth Gmail calendar","○","Google activation guide"],["assistant","Saved shortcuts","iPhone automation","↗","Saved iPhone Shortcuts"],["assistant","Decision assistant","weighted compare choices","◇","Decision assistant"],["automation","Briefings","morning evening review","✧","Morning & evening briefings"]);
const c18CommandBase=command;command=async function(input){
 if(!S)return;const raw=String(input).trim();if(!raw||cmSensitive(raw))return c18CommandBase(raw);
 const a=c18Tool(raw);
 if(!a){if(c18().modelRouter===true&&c18Candidate(raw)&&!ci().active&&!ci().casualPending&&await c18Propose(raw))return;return c18CommandBase(raw)}
 try{switch(a.tool){
 case "plan":return await c18Prepare(raw,a.day);
 case "queuePlan":{const st=S,j=c18QueueAdd(a.day);try{return await c18Reply(raw,"Queued a local plan for "+j.day+". Open Agent queue to prepare and approve it.","queue",j.day)}catch(err){if(S===st)c18().queue=c18().queue.filter(v=>v!==j);throw err}}
 case "navigate":return c15OpenSection(a.page,a.section);
 case "briefing":return await c18Reply(raw,c18Brief(a.period),"briefing");
 case "context":{const p=S.chat.filter(c=>c.role==="you").at(-1);return await c18Reply(raw,p?"Your previous saved request was: "+p.text.slice(0,350):"No previous saved request.","context")}
 case "followup":{const ctx=c18().context;if(ctx.tool==="plan"&&Date.now()-Date.parse(ctx.at)<86400000){if(confirm("Prepare a plan for "+a.day+"?"))return await c18Prepare(raw,a.day);return}return c18CommandBase(raw)}
 default:return c18CommandBase(a.text)
 }}catch(e){if(S)toast(String(e.message||"Local action failed").slice(0,180))}
};
document.addEventListener("click",async e=>{
 const a=e.target.closest("[data-c18-shortcut]");if(a&&S){if(!c18Allowed("shortcuts")||!confirm("Open this saved shortcut in iOS? Review its actions in Shortcuts before running."))e.preventDefault();return}
 const b=e.target.closest("[data-c18]");if(!b||!S||c18Running)return;const st=S,x=c18(),id=b.dataset.id,j=x.queue.find(q=>q.id===id);
 try{switch(b.dataset.c18){
 case "permission":if(!Object.hasOwn(c18Permissions,id))return;x.permissions[id]=!c18Allowed(id);if(x.permissions[id]===false){c8Abort?.abort();if(id==="ai")c8SessionChat=false;if(id==="neural")c8StopVoice();if(id==="cloud")c10Auto=false}await save();break;
 case "modelRouter":x.modelRouter=!x.modelRouter;await save();break;
 case "reconnect":x.autoReconnect=x.autoReconnect===false;await save();break;
 case "queueAdd":form("Queue a local day plan",field("Plan date","day","date",c7DayOffset(date(),1),"required min='"+date()+"'")+field("Prepare on or after","run","date",date(),"required min='"+date()+"'"),async d=>{if(S!==st)return;c18QueueAdd(String(d.get("day")),String(d.get("run")));await save()});break;
 case "autoQueue":if(!x.autoQueue&&!confirm("Automatically prepare queued local drafts while the vault is open? No actions saved until approval."))return;x.autoQueue=!x.autoQueue;await save();if(x.autoQueue)void c18QueueTick();break;
 case "queuePrepare":if(j){c18QueuePrepare(j);await save()}break;
 case "queueRetry":if(j&&j.status==="blocked"){if(c18Running)throw Error("Queue busy");const before=JSON.parse(JSON.stringify(j));c18Running=true;try{j.status="queued";c18QueuePrepare(j);await persist();if(S===st){render();toast("Draft retry saved.")}}catch(err){if(S===st){for(const k of Object.keys(j))delete j[k];Object.assign(j,before);render()}throw err}finally{c18Running=false}}break;
 case "queueApply":if(j)await c18ApplyJob(j);break;
 case "queueRemove":if(j&&confirm("Remove this queue entry? Existing saved records remain.")){x.queue=x.queue.filter(q=>q!==j);await save()}break;
 case "consolidate":{const g=c18DuplicateGroups(cx().memories);if(!g.length){toast("No exact duplicate facts.");return}if(!confirm("Archive duplicate copies of these facts, retaining the latest entry?\n"+g.map(r=>r[0].text.slice(0,120)+" ("+r.length+" copies)").slice(0,15).join("\n")))return;const n=c18Consolidate();await save();toast(n+" copies archived.");break}
 case "restoreArchive":if(confirm("Restore all archived copies?")){const ids=new Set(cx().memories.map(m=>m.id));cx().memories.push(...x.archive.filter(r=>!ids.has(r.id)));x.archive=[];await save()}break;
 case "rule":form("Reserve weekly time",'<label>Weekday<select name="weekday">'+czWeekdays.map((n,i)=>'<option value="'+i+'">'+n+'</option>').join("")+'</select></label>'+field("Start","start","time","09:00","required")+field("End","end","time","17:00","required"),async d=>{if(S!==st)return;const weekday=Number(d.get("weekday")),start=String(d.get("start")),end=String(d.get("end"));if(!Number.isInteger(weekday)||weekday<0||weekday>6||!c7Time(start)||!c7Time(end)||start>=end||x.rules.length>=50)throw Error("Invalid reserved time");x.rules.push({id:uid(),weekday,start,end});await save()});break;
 case "removeRule":if(confirm("Remove this reserved time?")){x.rules=x.rules.filter(r=>r.id!==id);await save()}break;
 case "duration":{const tasks=S.tasks.filter(t=>!t.done);if(!tasks.length)throw Error("Add a task first");form("Set task duration",'<label>Task<select name="id">'+tasks.map(t=>'<option value="'+esc(t.id)+'">'+esc(t.title)+'</option>').join("")+'</select></label><label>Minutes<select name="duration">'+[15,30,45,60,90,120].map(n=>'<option>'+n+'</option>').join("")+'</select></label>',async d=>{if(S!==st)return;const k=String(d.get("id")),n=Number(d.get("duration"));if(!tasks.some(t=>t.id===k)||![15,30,45,60,90,120].includes(n))throw Error("Invalid duration");x.durations[k]=n;await save()});break}
 case "morning":case "evening":await c18Reply("Show "+b.dataset.c18+" briefing",c18Brief(b.dataset.c18),"briefing");go("assistant");break;
 case "briefSettings":form("Briefing preferences",field("Morning","morning","time",x.briefings.morning,"required")+field("Evening","evening","time",x.briefings.evening,"required")+'<label><input type="checkbox" name="enabled" '+(x.briefings.enabled?"checked":"")+'> Enable foreground prompts</label>',async d=>{if(S!==st)return;const morning=String(d.get("morning")),evening=String(d.get("evening"));if(!c7Time(morning)||!c7Time(evening)||morning>=evening)throw Error("Invalid times");Object.assign(x.briefings,{morning,evening,enabled:d.has("enabled")});await save()});break;
 case "shortcutAdd":form("Register existing iPhone Shortcut",field("Exact Shortcut name","name","text","","required maxlength='100'")+field("Purpose","purpose","text","","maxlength='150'"),async d=>{if(S!==st)return;if(x.shortcuts.length>=30)throw Error("Shortcut limit reached");const name=String(d.get("name")).trim(),purpose=String(d.get("purpose")).trim();if(!name||name.length>100||purpose.length>150||cmSensitive(name+" "+purpose))throw Error("Invalid shortcut description");x.shortcuts.push({id:uid(),name,purpose});await save()});break;
 case "shortcutRemove":if(confirm("Remove this saved Shortcut link? The iOS Shortcut remains installed.")){x.shortcuts=x.shortcuts.filter(r=>r.id!==id);await save()}break;
 case "decision":c18DecisionForm();break;
 }}catch(err){if(S===st)toast(String(err.message||"Operation failed").slice(0,180))}
});
