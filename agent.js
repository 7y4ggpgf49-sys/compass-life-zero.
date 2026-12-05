/* Compass 1.1: proactive local agent, bounded integrations, explicit action review. */
let c16Diag=null,c16Results=null,c16Busy=false,c16Epoch=0,c16Auth={};
const c16DisconnectBase=c8Disconnect;
c8Disconnect=function(){c16Epoch++;c16Busy=false;c16Diag=null;c16Results=null;c16Auth={};return c16DisconnectBase()};
function c16(){const x=cx().agent??={};x.proactive??=false;x.autoPlan??=false;x.planStart??="08:00";x.planEnd??="21:00";x.block??=30;x.templates??=[];x.dismissed??={};x.adaptiveVoice??=false;x.spendLimit??=0;return x}
// Recognize common day-planning requests locally before considering external AI.
function c17PlanningIntent(raw){
 const t=String(raw).toLowerCase().replace(/[’']/g,"'").replace(/[.!?,]+/g," ").replace(/\s+/g," ").trim();
 if(!t||/\b(?:don't|do not|never|cancel|delete|remove|stop|skip|instead of)\b/.test(t))return null;
 const clean=t.replace(/^(?:(?:hey|yo|okay|ok)\s+)?compass\s+/,"").replace(/^(?:please\s+)?(?:(?:can|could|would|will)\s+you\s+|i (?:need|want|would like) you to\s+|help me\s+|let's\s+)?/,"").replace(/\s+please$/,"").trim();
 if(/^(?:(?:plan|schedule|organize|organise|map out|lay out|structure|prepare)\s+(?:(?:my|the|our)\s+)?(?:whole\s+|entire\s+)?(?:day|schedule|daily schedule)?\s*(?:out\s+)?(?:for\s+)?(?:me\s+)?(?:for\s+)?(?:today|tomorrow|tonight)|(?:plan|schedule|organize|organise|map out|lay out|structure|prepare)\s+(?:today|tomorrow|tonight)(?:'s)?(?:\s+(?:day|schedule|out|for me))?|(?:make|build|create|give|draft|put together)\s+(?:(?:me|my)\s+)?(?:a\s+)?(?:daily\s+)?(?:plan|schedule|agenda)(?:\s+(?:for\s+)?me)?\s+(?:for\s+)?(?:today|tomorrow|tonight))$/.test(clean)){
  return /\btomorrow\b/.test(clean)?"tomorrow":"today";
 }
 if(/^(?:plan|organize|organise|map out|lay out|structure)\s+(?:my|the)\s+day$/.test(clean))return "today";
 return null;
}
function c16Normalize(raw){
 let t=String(raw).trim().replace(/^(?:(?:hey|yo|okay|ok)\s+)?compass[,: ]+/i,"").replace(/^(?:please\s+|(?:can|could|would)\s+you\s+)/i,"").trim();
 t=t.replace(/,\s*please[.!]?$/i,"").replace(/^(?:i need you to|i want you to)\s+/i,"");
 t=t.replace(/^(?:put|add)\s+(.+?)\s+(?:on|to)\s+my\s+(?:task list|to-do list|todo list)(.*)$/i,"Create a task to $1$2");
 t=t.replace(/^(?:make|add|create)\s+(?:me\s+)?(?:a\s+)?(?:new\s+)?(?:to do|to-do item|todo item|priority)\s+(?:for\s+|to\s+)?(.+)$/i,"Create a task to $1");
 t=t.replace(/^set\s+(?:me\s+)?(?:a\s+)?reminder\s+that\s+i\s+need\s+to\s+/i,"Remind me to ");
 t=t.replace(/^(?:help me|can we)\s+(?:plan|organize)\s+(?:my\s+)?(today|tomorrow|day)$/i,(_,a)=>"Plan "+(a.toLowerCase()==="day"?"today":a));
 return t;
}
function c16Words(text){const stop=new Set(["the","and","for","about","what","have","you","your","my","me","was","were","is","are","to","of","a","an","i","remember","tell","know"]);return [...new Set(cmNorm(text).split(" ").filter(w=>w.length>1&&!stop.has(w)).map(w=>({favourite:"favorite",colour:"color",colours:"color",colors:"color",job:"work",jobs:"work",preferences:"preference",tasks:"task",goals:"goal"}[w]||w)))]}
function c16Rank(rows,query,limit=12){
 const terms=c16Words(query);if(!terms.length)return [];
 const q=cmNorm(query);
 return rows.filter(r=>r&&typeof r.text==="string").map((r,i)=>{const all=c16Words(r.title+" "+r.text),title=c16Words(r.title);const hits=terms.filter(w=>all.includes(w)).length;return {r,i,hits,score:hits*3+terms.filter(w=>title.includes(w)).length*2+(cmNorm(r.text).includes(q)?4:0)}}).filter(a=>a.hits===terms.length).sort((a,b)=>b.score-a.score||b.i-a.i).slice(0,limit).map(a=>a.r);
}
const c16RecallBase=c14Recall;c14Recall=function(q,rows){return c16RecallBase(q,rows).length?c16RecallBase(q,rows):c16Rank(rows,q,5)};
function c16MemoryRows(includeChat=false){return [...cx().memories.map(a=>({...a,kind:"Memory"})),...Object.entries(ci().answers).map(([id,a])=>({title:ciQuestions.find(q=>q[0]===id)?.[1]||id,text:String(a.value||""),day:String(a.updated||"").slice(0,10),kind:"Profile"})),...(includeChat?S.chat.filter(a=>a.role==="you").slice(-500).map(a=>({title:"Your chat message",text:a.text,kind:"Conversation"})):[])]}
function c16BusyEvents(events,external,day){
 const rows=events.slice();for(const v of (external||[]).slice(0,500)){const start=new Date(v.start),end=new Date(v.end);if(!Number.isFinite(+start)||!Number.isFinite(+end)||end<=start)continue;
 const lo=new Date(day+"T00:00:00"),hi=new Date(lo);hi.setDate(hi.getDate()+1);
 const a=new Date(Math.max(+lo,+start)),b=new Date(Math.min(+hi,+end));if(b<=a)continue;
 const minute=a.getHours()*60+a.getMinutes(),duration=Math.ceil((+b-+a)/60000);
 rows.push({day,time:c7Clock(minute),minutes:Math.min(1440-minute,duration),title:"Connected calendar busy block"});
 }return rows;
}
function c16Plan(day,now=new Date(),opts=c16()){
 if(!validDay(day)||day<date(now)||!c7Time(opts.planStart)||!c7Time(opts.planEnd)||opts.planStart>=opts.planEnd)return [];
 const duration=[15,30,45,60].includes(opts.block)?opts.block:30;
 const low=Math.max(c7Minutes(opts.planStart),day===date(now)?Math.ceil((now.getHours()*60+now.getMinutes()+5)/15)*15:0),high=c7Minutes(opts.planEnd);
 if(low+duration>high)return [];
 const busy=c16BusyEvents(cx().events,c9Calendar?.events,day);
 // Fixed-time routines are treated as occupied for one configured block.
 for(const r of cx().routines)if(c7Time(r.time)&&!r.days.includes(day))busy.push({day,time:r.time,minutes:duration});
 const available=c7Slots(busy,day,c7Clock(low),c7Clock(high),duration,5);
 const tasks=S.tasks.filter(t=>!t.done&&t.date<=day&&!cmSensitive(t.title)&&!cx().events.some(e=>e.day===day&&cmNorm(e.title)===cmNorm(t.title))).sort((a,b)=>a.date.localeCompare(b.date)).slice(0,5);
 const labels=tasks.map(t=>t.title);
 if(!labels.length)labels.push("Review priorities","Focused work on a chosen priority","Review progress and prepare next steps");
 return labels.slice(0,available.length).map((title,i)=>({type:"event",title:String(title).slice(0,140),date:day,time:available[i],minutes:duration}));
}
c14DayPlan=c16Plan;
function c16Suggestion(){
 const x=c16();if(!x.proactive||x.dismissed[date()])return "";
 const day=date(),tasks=S.tasks.filter(t=>!t.done&&t.date<=day),events=cx().events.filter(e=>e.day===day),due=S.bills.filter(b=>!b.paid&&b.date<=day),f=finance();
 if(due.length)return due.length+" recorded bills are due. Review your money dashboard.";
 if(tasks.length&&!events.length)return "You have "+tasks.length+" open tasks and no local events today. "+(c16Plan(day).length?"Would you like a suggested plan?":"Your planning window has ended or is full. Prepare tomorrow instead.");
 if(tasks.length)return "You have "+tasks.length+" open priorities today. Choose the next one.";
 if(f.safe!==null&&f.safe<=0)return "Your recorded discretionary spending estimate is exhausted. Review your budget.";
 if(total("water")<S.settings.water)return "Your recorded hydration target is not yet reached. Log water when appropriate.";
 return "Review today's progress and plan your next priority.";
}
function c16HomePanel(){const s=c16Suggestion(),today=date(),target=c16Plan(today).length?today:c7DayOffset(today,1),label=target===today?"Plan today":"Plan tomorrow";return s?'<div class="card"><div class="row"><h2>Suggested next step</h2><button class="small" data-c16="dismiss">Dismiss</button></div><p>'+esc(s)+'</p><button data-c16="planSuggested" data-id="'+esc(target)+'" class="primary">'+label+'</button> <button data-page="goals">Tasks</button> <button data-page="money">Money</button></div>':""}
const c16Home=home;home=function(){return c16HomePanel()+c16Home()};
function c16AgentPanel(){const x=c16();return '<div class="card"><h2>Personal agent preferences</h2><p>Local suggestions and daily plan drafts. Nothing is applied or sent externally without your approval.</p><button data-c16="proactive">'+(x.proactive?"Disable":"Enable")+' proactive suggestions</button> <button data-c16="autoPlan">'+(x.autoPlan?"Disable":"Enable")+' daily plan drafts</button> <button data-c16="planSettings">Planning hours</button><p>Plan window: '+esc(x.planStart+" – "+x.planEnd+" · "+x.block+" min blocks")+'</p><button data-c16="voiceStyle">'+(x.adaptiveVoice?"Disable":"Enable")+' expressive speech pacing</button><p><small>Device voice only; pacing adapts to message type, not inferred emotions. Native neural speech is not enabled.</small></p></div>'}
function c16MemoryPanel(){return '<div class="card"><h2>Search long-term memory</h2><p>Search your local facts, profile and optionally your last 500 user chat messages. No network request.</p><button data-c16="memorySearch">Search memory</button><p><small>Results stay in your unlocked vault. Existing backups and cloud sync preserve saved facts.</small></p></div>'}
function c16WorkflowPanel(){const x=c16();return '<div class="card"><h2>Reusable workflows</h2><p>Save a pending plan as a reusable template. Each run creates a fresh draft for review, with dates shifted relative to your selected start date. No external sends or purchases.</p><button data-c16="saveTemplate">Save pending plan as template</button>'+cxList(x.templates.slice().reverse(),t=>'<div class="list"><strong>'+esc(t.title)+'</strong><p>'+t.actions.length+' steps</p><button data-c16="loadTemplate" data-id="'+esc(t.id)+'">Prepare run</button> <button data-c16="deleteTemplate" data-id="'+esc(t.id)+'">Delete template</button></div>','No templates saved.')+'</div>'}
function c16Template(actions,title,day){const valid=actions.map(a=>c11Action(a,day));if(!valid.length||valid.length>5)throw Error("Prepare one to five actions first");return {id:uid(),title:c11Title(title,100),base:day,actions:valid}}
function c16Instantiate(t,day){if(!validDay(day)||day<date())throw Error("Choose a future start date");return t.actions.map(a=>{const offset=a.date?Math.round((Date.parse(a.date+"T12:00:00Z")-Date.parse(t.base+"T12:00:00Z"))/86400000):0;return c11Action(a.date?{...a,date:c7DayOffset(day,offset)}:a,date())})}
function c16Preflight(actions){
 const t=S.tasks.slice(),e=c16BusyEvents(cx().events,c9Calendar?.events,date()),m=cx().memories.slice(),r=cz().reminders.slice();
 // Check each day's external blocks and collisions between proposed steps.
 for(const day of new Set(actions.filter(a=>a.date).map(a=>a.date)))if(day!==date())e.push(...c16BusyEvents([],c9Calendar?.events,day));
 for(const a of actions){const err=c11Conflict(a,t,e,m,r);if(err)throw Error(err+": "+a.title);if(a.type==="task")t.push({date:a.date,title:a.title});else if(a.type==="event")e.push({day:a.date,time:a.time,minutes:a.minutes});else if(a.type==="remember")m.push({text:a.text});else r.push({day:a.date,time:a.time,repeat:a.repeat,title:a.title})}
 return true;
}
const c16ApplyPlan=c13RunPlan;c13RunPlan=async function(){if(c11Draft?.actions?.length)c16Preflight(c11Draft.actions.map(a=>c11Action(a,date())));return c16ApplyPlan()};
function c16ReminderDates(r,now=new Date()){
 if(!r||r.enabled===false||!validDay(r.day)||!c7Time(r.time)||!["once","daily","weekly"].includes(r.repeat))return [];
 const start=date(now),out=[];
 for(let i=0;i<=30&&out.length<14;i++){const day=c7DayOffset(start,i);if(day<r.day||r.repeat==="once"&&day!==r.day||r.repeat==="weekly"&&new Date(day+"T12:00:00Z").getUTCDay()!==new Date(r.day+"T12:00:00Z").getUTCDay())continue;
 const d=new Date(day+"T"+r.time+":00");if(+d>+now&&+d<=+now+31*86400000)out.push(d.toISOString())}
 return out;
}
function c16PushPanel(){return '<div class="card"><h2>Recurring background alerts</h2><p>Schedule up to 14 upcoming occurrences from a saved reminder. Exact times are reviewed first. The backend receives generic timestamps only. Delivery needs notification permission and an awake backend.</p>'+cxList(cz().reminders.filter(r=>c16ReminderDates(r).length).slice(0,15),r=>'<div class="list"><strong>'+esc(r.title)+'</strong><p>'+esc(r.time+" · "+r.repeat)+'</p><button data-c16="pushSeries" data-id="'+esc(r.id)+'">Review dates</button> <button data-c16="cancelSeries" data-id="'+esc(r.id)+'">Cancel future alerts</button></div>','No upcoming reminders.')+'</div>'}
function c16FinancePanel(){const x=c16(),f=cfProjected(),used=cost(),limit=x.spendLimit;return '<div class="card"><h2>Financial monitoring</h2><p>Recorded spending today: '+money(used)+(limit>0?" / "+money(limit)+" alert threshold":"")+'</p>'+(limit>0&&used>=limit?'<p class="danger">Your recorded spending threshold has been reached.</p>':'')+(f.ready?'<p>Projected shortfall: '+money(f.shortfall)+'</p>':'<p>Set balance and payday for projections.</p>')+'<button data-c16="spendLimit">Set daily spending alert</button><p><small>Manual ledger only. Live bank data stays separate; no automatic transfers or paid sync.</small></p></div>'}
function c16DiagnosticsPanel(){const d=c16Diag;return '<div class="card"><h2>Connection diagnostics</h2><p>Backend '+(c8Conn?"connected":"disconnected")+' · AI '+esc(c8Flags?.chatProvider||"off")+'</p><button data-c16="diag">Check server &amp; AI status</button>'+(d?'<p>Last provider result: '+esc(d.ai?.state||"unknown")+(d.ai?.status?" (HTTP "+esc(d.ai.status)+")":"")+' · Remaining daily request allowance: '+esc(d.groqRemaining)+'</p><small>'+esc(d.ai?.at||"No provider test yet")+'</small>':'')+'<button data-c16="testAI">Run a harmless AI test</button></div>'}
function c16GooglePanel(){return '<div class="card"><h2>Google account authorization</h2><p>Gmail: '+(c8Flags?.gmail?"configured":"not connected")+' · Calendar: '+(c8Flags?.calendar?"configured":"not connected")+'</p><button data-c16="gmailCheck">Verify Gmail access</button> <button data-c16="calendarCheck">Verify Calendar access</button><p>'+esc(c16Auth.gmail||"")+' '+esc(c16Auth.calendar||"")+'</p><p><a href="https://console.cloud.google.com/" target="_blank" rel="noopener noreferrer">Google Cloud setup</a> · <a href="https://developers.google.com/identity/protocols/oauth2/web-server" target="_blank" rel="noopener noreferrer">OAuth setup guide</a></p><small>Use private Railway variables for OAuth credentials. This screen tests configured read permissions without fetching email bodies or event titles. Send and calendar write require separate configuration. Testing-mode refresh tokens may expire in seven days.</small></div>'}
function c16ResearchPanel(){return '<div class="card"><h2>Scholarly research</h2><p>Search Crossref publication metadata using a public question. Results include DOI links, not full-text findings.</p><button data-c16="scholar">Search publications</button>'+(c16Results?'<p style="white-space:pre-wrap">'+esc(c16Results.answer)+'</p>'+c11Sources(c16Results.sources).map(a=>'<p><a href="'+esc(a.url)+'" target="_blank" rel="noopener noreferrer">'+esc(a.title)+'</a></p>').join(""):'')+'<p><small>Broader general web search requires separate Brave authorization; no paid provider is automatically activated.</small></p></div>'}
function c16SecurityPanel(){return '<div class="card"><h2>Security readiness</h2><p>Before entering real data: use a dedicated origin, rotate your owner token using a cryptographically secure generator, retain your original state-encryption key, verify backups and arrange independent review.</p><button data-c16="token">Generate secure owner token locally</button><p><small>Generated token is not saved or uploaded. Set it privately in Railway, then reconnect Compass. Never replace STATE_KEY_HEX without a tested migration.</small></p></div>'}
const c16Settings=settings;settings=function(){return c16Settings()+c16AgentPanel()+c16DiagnosticsPanel()+c16GooglePanel()+c16SecurityPanel()};
const c16Memory=cxMemory;cxMemory=function(){return c16Memory()+c16MemoryPanel()};
const c16Money=cash;cash=function(){return c16Money()+c16FinancePanel()};
const c16Auto=czAutomation;czAutomation=function(){return c16Auto()+c16WorkflowPanel()+c16PushPanel()};
const c16Tools=c15AssistantTools;c15AssistantTools=function(){return c16Tools()+c16WorkflowPanel()+c16ResearchPanel()+c16DiagnosticsPanel()+c16GooglePanel()+c16MemoryPanel()};
c15Direct.push(["assistant","Scholarly research","Crossref publications DOI","⌕","Scholarly research"],["assistant","Workflow templates","Reusable plans","↗","Reusable workflows"],["settings","Diagnostics","Groq errors backend status","⚙","Connection diagnostics"],["settings","Google authorization","Gmail Calendar OAuth","○","Google account authorization"],["settings","Agent preferences","Planning hours proactive voice","⚙","Personal agent preferences"],["settings","Security readiness","Generate token review","⚙","Security readiness"]);
const c16Prosody=cvProsody;cvProsody=function(style){if(S&&c16().adaptiveVoice){const t=String(cvSpeechText||"");if(/(?:reminder due|task saved|saved in your|scheduled)/i.test(t))return [1.04,1.02];if(t.length>400)return [.92,1];if(/[?]$/.test(t.trim()))return [.96,1.04]}return c16Prosody(style)};
const c16Command=command;
command=async function(input){if(!S)return;const raw=String(input).trim(),t=c16Normalize(raw);if(!t||cmSensitive(raw))return c16Command(raw);const plan=c17PlanningIntent(raw)||c17PlanningIntent(t);if(plan){c15AssistantMode="chat";return c16Command("Plan "+plan)}if(/^(?:search|look up|find)\s+(?:my\s+)?(?:saved\s+)?memor(?:y|ies)\s+(?:for|about)\s+(.+)$/i.test(t)){const q=t.replace(/^(?:search|look up|find)\s+(?:my\s+)?(?:saved\s+)?memor(?:y|ies)\s+(?:for|about)\s+/i,"");return c16Command("Find memory "+q)}return c16Command(t)};
async function c16DraftPlan(day){const a=c16Plan(day);if(!a.length)throw Error("No free slots on that date. Adjust planning hours or review existing events.");if(c11Draft?.actions?.length&&!confirm("Replace the existing unapproved plan?"))return;c11Draft={actions:a.map(v=>c11Action(v,date()))};c11().pending=c11Draft.actions;page="assistant";await save()}
document.addEventListener("click",async e=>{
 const b=e.target.closest("[data-c16]");if(!b||!S||c16Busy)return;const st=S,x=c16(),conn=c8Conn,epoch=c16Epoch,id=b.dataset.id;
 try{switch(b.dataset.c16){
 case "proactive":x.proactive=!x.proactive;await save();break;
 case "autoPlan":if(!x.autoPlan&&!confirm("Prepare one local daily plan draft when Compass is unlocked? Nothing is scheduled until you approve. Cached calendar data may be stale."))return;x.autoPlan=!x.autoPlan;await save();if(x.autoPlan)void c16AutoDraft();break;
 case "dismiss":x.dismissed={[date()]:true};await save();break;
 case "planToday":await c16DraftPlan(c16Plan(date()).length?date():c7DayOffset(date(),1));break;
 case "planSuggested":await c16DraftPlan(id===date()? (c16Plan(date()).length?date():c7DayOffset(date(),1)):c7DayOffset(date(),1));break;
 case "planSettings":form("Planning hours",field("Start","start","time",x.planStart,"required")+field("End","end","time",x.planEnd,"required")+selection("Block minutes","block",["15","30","45","60"],String(x.block)),async d=>{if(S!==st)return;const start=d.get("start"),end=d.get("end"),block=Number(d.get("block"));if(!c7Time(start)||!c7Time(end)||start>=end||![15,30,45,60].includes(block))throw Error("Invalid planning window");Object.assign(x,{planStart:start,planEnd:end,block});await save()});break;
 case "voiceStyle":x.adaptiveVoice=!x.adaptiveVoice;await save();break;
 case "memorySearch":form("Search local memory",field("Search terms","q","text","","required maxlength='200'")+'<label><input type="checkbox" name="chat"> Include recent user chat messages</label>',async d=>{if(S!==st)return;const rows=c16Rank(c16MemoryRows(d.has("chat")),String(d.get("q")),12);alert(rows.length?rows.map(r=>r.kind+": "+r.text.slice(0,350)).join("\n\n"):"No matching saved records.")});break;
 case "saveTemplate":if(!c11Draft?.actions?.length)throw Error("Generate a plan first");{const actions=c11Draft.actions.map(a=>({...a}));form("Save workflow template",field("Template name","title","text","","required maxlength='100'"),async d=>{if(S!==st)return;if(x.templates.length>=30)throw Error("Template limit reached");x.templates.push(c16Template(actions,String(d.get("title")),date()));await save()})}break;
 case "loadTemplate":{const t=x.templates.find(a=>a.id===id);if(!t)return;form("Prepare workflow",field("Start date","day","date",date(),"required min='"+date()+"'"),async d=>{if(S!==st)return;const a=c16Instantiate(t,String(d.get("day")));if(c11Draft?.actions?.length&&!confirm("Replace pending plan?"))return;c11Draft={actions:a};c11().pending=a;page="assistant";c15AssistantMode="chat";await save()});break}
 case "deleteTemplate":if(confirm("Delete this template? Previously saved actions remain.")){x.templates=x.templates.filter(t=>t.id!==id);await save()}break;
 case "pushSeries":case "cancelSeries":{if(!c8Flags?.push)throw Error("Background push is not activated");const r=cz().reminders.find(a=>a.id===id),sub=c8().pushDevice?.origin===conn?.url?c8().pushDevice.id:null;if(!r||!sub)throw Error("Subscribe this device first");if(b.dataset.c16==="cancelSeries"){if(!confirm("Cancel future alerts for this series?"))return;c16Busy=true;const a=await c8Call("/push/series/cancel",{sub,series:r.id,confirm:"CANCEL SERIES"},conn);if(S===st&&c8Conn===conn)toast(a.cancelled+" alerts cancelled.");break}const dates=c16ReminderDates(r);if(!dates.length)throw Error("No future dates");if(!confirm("Schedule these generic alerts?\n"+dates.map(d=>new Date(d).toLocaleString()).join("\n")))return;c16Busy=true;const a=await c8Call("/push/batch",{sub,series:r.id,dates,confirm:"SCHEDULE EXACT DATES"},conn);if(S===st&&c8Conn===conn)toast(a.jobs.length+" reminder occurrences registered.");break}
 case "spendLimit":form("Daily recorded spending threshold",field("USD (0 disables)","amount","number",x.spendLimit,"required min='0' max='1000000' step='.01'"),async d=>{if(S!==st)return;const n=Number(d.get("amount"));if(!Number.isFinite(n)||n<0||n>1e6)throw Error("Invalid amount");x.spendLimit=n;await save()});break;
 case "diag":c16Busy=true;{const a=await c8Call("/diagnostics",{},conn);if(S===st&&c8Conn===conn){c16Diag=a;render()}}break;
 case "testAI":if(!confirm("Send the sample question 'Reply with OK' to the configured AI? No memory or private data included."))return;c16Busy=true;{const a=await c8Call("/chat",{question:"Reply with OK.",history:[]},conn);if(S===st&&c8Conn===conn){toast("AI test: "+String(a.answer).slice(0,80));c16Diag=await c8Call("/diagnostics",{},conn);if(S===st&&c8Conn===conn)render()}}break;
 case "gmailCheck":case "calendarCheck":{const kind=b.dataset.c16==="gmailCheck"?"gmail":"calendar";if(!c8Flags?.[kind])throw Error("Configure "+kind+" OAuth credentials privately first");if(!confirm("Verify "+kind+" read authorization? No personal content will be displayed."))return;c16Busy=true;const a=await c8Call("/"+kind+"/check",{},conn);if(S===st&&c8Conn===conn){c16Auth[kind]=kind+": "+(a.authorized?"authorized":"not authorized");render()}break}
 case "scholar":form("Scholarly publication search",field("Public search query","q","text","","required maxlength='500'")+'<label><input type="checkbox" name="approve" required> Send this public query to Crossref</label>',async d=>{if(S!==st||!d.has("approve"))return;const q=String(d.get("q"));if(cmSensitive(q))throw Error("Use a non-sensitive public query");const a=await c8Call("/research/scholarly",{question:q},conn);if(S===st&&c8Conn===conn){c16Results=a;render()}});break;
 case "token":if(!confirm("Generate a new secure owner token locally? This does not change the server. Keep the token private."))return;{const value=Array.from(crypto.getRandomValues(new Uint8Array(32)),v=>v.toString(16).padStart(2,"0")).join("");form("New owner token",'<p>Copy this token directly to Railway Variables. It is not saved.</p><input type="text" aria-label="Generated token" readonly value="'+esc(value)+'"><p>Do not paste into chat. The current token stays valid until you rotate it in Railway.</p>',async()=>{});break}
 }}catch(err){if(S===st)toast(String(err.message||"Operation failed").slice(0,180))}finally{if(epoch===c16Epoch)c16Busy=false}
});

let c16AutoBusy=false;
async function c16AutoDraft(){
 if(!S||document.hidden||c16AutoBusy||c16Busy||c14Busy||c11Sending||c11Draft?.actions?.length||$("modal").open)return;
 const st=S,x=c16(),day=date();if(!x.autoPlan||x.lastAutoPlan===day)return;
 const actions=c16Plan(day);if(!actions.length)return;
 c16AutoBusy=true;try{const a=actions.map(v=>c11Action(v,day));c16Preflight(a);c11Draft={actions:a};c11().pending=a;x.lastAutoPlan=day;await persist();if(S===st){render();toast("Today's draft plan is ready for approval.")}}catch{if(S===st){c11Draft=null;delete c11().pending;delete x.lastAutoPlan;toast("Automatic draft could not be saved.")}}finally{c16AutoBusy=false}
}
setInterval(()=>void c16AutoDraft(),60000);
document.addEventListener("visibilitychange",()=>{if(!document.hidden)void c16AutoDraft()});
// Clear closed form content so credential inputs do not remain in a hidden modal.
$("modal").addEventListener("close",()=>{if(!$("modal").open){$("form").replaceChildren();$("form").onsubmit=null}});
