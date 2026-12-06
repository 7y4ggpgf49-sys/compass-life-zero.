/* Compass 0.9: consent-gated action plans and encrypted local research library. */
function c11(){return cx().intelligence??={research:[],notes:[],review:[],approvals:[]}}
let c11Draft=null,c11Epoch=0,c11Sending=false;
const c11Disconnect=c8Disconnect;c8Disconnect=function(){c11Epoch++;c11Draft=null;c11Sending=false;return c11Disconnect()};
function c11Title(v,n=140){if(typeof v!=="string"||!v.trim()||v.length>n||cmSensitive(v))throw Error("Invalid or potentially sensitive action text.");return v.trim()}
function c11Action(a,day){
 if(!a||typeof a!=="object"||Array.isArray(a))throw Error("Invalid action.");
 const type=a.type,title=c11Title(a.title);
 if(!["task","event","remember","reminder"].includes(type))throw Error("Unsupported action.");
 if(type==="remember")return {type,title,text:c11Title(a.text,500)};
 if(!validDay(a.date)||a.date<day||a.date>c7DayOffset(day,365))throw Error("Choose a date in the next year.");
 if(type==="task")return {type,title,date:a.date};
 if(type==="reminder"){if(!c7Time(a.time)||!["once","daily","weekly"].includes(a.repeat))throw Error("Invalid reminder time or recurrence.");return {type,title,date:a.date,time:a.time,repeat:a.repeat}}
 if(!c7Time(a.time)||!Number.isInteger(a.minutes)||a.minutes<5||a.minutes>240||c7Minutes(a.time)+a.minutes>1440)throw Error("Invalid event time.");
 return {type,title,date:a.date,time:a.time,minutes:a.minutes};
}
function c11Parse(text,day){const raw=String(text).trim().replace(/^```(?:json)?\s*/i,"").replace(/\s*```$/,"");
 if(raw.length>18000)throw Error("Action proposal too large.");
 const a=JSON.parse(raw);if(!a||!Array.isArray(a.actions)||a.actions.length<1||a.actions.length>5)throw Error("Model did not return a supported action plan.");
 return a.actions.map(v=>c11Action(v,day));
}
function c11Conflict(a,tasks,events,memories,reminders=[]){
 const norm=x=>String(x).trim().toLowerCase().replace(/\s+/g," ");
 if(a.type==="task")return tasks.some(t=>t.date===a.date&&norm(t.title)===norm(a.title))?"Duplicate task":null;
 if(a.type==="remember")return memories.some(t=>norm(t.text)===norm(a.title+": "+a.text)||norm(t.text)===norm(a.text))?"Duplicate memory":null;
 if(a.type==="reminder")return reminders.some(r=>r.day===a.date&&r.time===a.time&&r.repeat===a.repeat&&norm(r.title)===norm(a.title))?"Duplicate reminder":null;
 const start=c7Minutes(a.time),end=start+a.minutes;
 return events.some(e=>e.day===a.date&&c7Time(e.time)&&Number.isFinite(e.minutes)&&start<c7Minutes(e.time)+e.minutes&&end>c7Minutes(e.time))?"Time overlaps an existing event":null;
}
function c11Describe(a){return a.type==="task"?"Task: "+a.title+" · "+a.date:a.type==="event"?"Event: "+a.title+" · "+a.date+" "+a.time+" · "+a.minutes+" min":a.type==="reminder"?"Reminder: "+a.title+" · "+a.date+" "+a.time+" · "+a.repeat:"Memory: "+a.title+" · "+a.text}
function c11Apply(a){const x=cx();const conflict=c11Conflict(a,S.tasks,x.events,x.memories,cz().reminders);if(conflict)throw Error(conflict);
 if(a.type==="task")S.tasks.push({id:uid(),title:a.title,date:a.date,done:false});
 else if(a.type==="event")x.events.push({id:uid(),title:a.title,day:a.date,time:a.time,minutes:a.minutes,note:"User-approved AI proposal"});
 else if(a.type==="reminder")cz().reminders.push({id:uid(),title:a.title,day:a.date,time:a.time,repeat:a.repeat,enabled:true});
 else x.memories.push({id:uid(),title:"Preference",text:a.title+": "+a.text,day:date()});
 c11().approvals.push({id:uid(),day:date(),type:a.type,title:a.title});c11().approvals=c11().approvals.slice(-100)
}
function c11Context(q){return caRelevant(c11().notes.filter(n=>!cmSensitive(n.text)),q,5).map(n=>({title:n.title,text:n.text.slice(0,500)}))}
function c11Sources(a){return (Array.isArray(a)?a:[]).filter(v=>v&&typeof v.url==="string"&&/^https?:\/\/[^\s]+$/i.test(v.url)&&v.url.length<2000).slice(0,20).map(v=>({title:String(v.title||v.url).slice(0,200),url:v.url}))}
function c11Panel(){const x=c11();return '<div class="card"><h2>Compass action studio</h2><p>Ask the connected model to propose tasks, calendar blocks, timed reminders and memories. No model output is executed automatically. Review each action before saving.</p><button data-c11="plan">Generate an action plan</button> <button data-c11="localPlan">Create local task proposal</button>'+(c11Draft?cxList(c11Draft.actions,(a)=>'<div class="list"><h3>'+esc(c11Describe(a))+'</h3><p class="muted">'+esc(c11Conflict(a,S.tasks,cx().events,cx().memories,cz().reminders)||"Ready for individual approval")+'</p><button class="small" data-c11="approve" data-index="'+c11Draft.actions.indexOf(a)+'">Approve and save</button> <button class="small" data-c11="reject" data-index="'+c11Draft.actions.indexOf(a)+'">Dismiss</button></div>','No remaining proposals.'):'')+'<h3>Approved action history</h3>'+cxList(x.approvals.slice().reverse().slice(0,8),a=>'<div class="list">'+esc(a.day+" · "+a.type+" · "+a.title)+'</div>','Nothing approved yet.')+'</div><div class="card"><h2>AI memory sharing</h2><p>Keep a separate collection of non-sensitive notes for optional AI context. Notes stay encrypted locally until you explicitly select them for an external request. Never add credentials, health records or other private details here.</p><button data-c11="note">Add optional context note</button>'+cxList(x.notes.slice().reverse(),a=>'<div class="list"><h3>'+esc(a.title)+'</h3><p>'+esc(a.text)+'</p><button class="small" data-c11="noteDelete" data-id="'+esc(a.id)+'">Delete</button></div>','No context notes.')+'</div>'}
function c11ResearchPanel(){const x=c11();return '<div class="card"><h2>Research workspace</h2><p>Queue public research questions, run them using the configured web-search provider, and keep results and source links inside your encrypted vault. Nothing is sent until you approve a run. No unattended paid requests.</p><button data-c11="researchAdd">Add research question</button>'+cxList(x.research.slice().reverse().slice(0,30),a=>'<div class="list"><h3>'+esc(a.question)+'</h3><small>'+esc(a.status+" · "+a.day)+'</small>'+(a.answer?'<details><summary>Read saved answer</summary><p style="white-space:pre-wrap">'+esc(a.answer)+'</p>'+c11Sources(a.sources).map(v=>'<p><a target="_blank" rel="noopener noreferrer" href="'+esc(v.url)+'">'+esc(v.title)+'</a></p>').join("")+'</details>':'')+'<button class="small" data-c11="researchRun" data-id="'+esc(a.id)+'">'+(a.status==="Complete"?"Refresh":"Run approved search")+'</button> <button class="small" data-c11="researchDelete" data-id="'+esc(a.id)+'">Delete</button></div>','No research queued.')+'</div>'}
function c11ReviewPanel(){const x=c11(),actions=c7WeeklyAdvice();return '<div class="card"><h2>Accountability check-in</h2><p>'+esc(date())+'</p>'+actions.map(a=>'<p>'+esc(a)+'</p>').join("")+'<button data-c11="review">Set one measurable next action</button>'+cxList(x.review.slice().reverse().slice(0,7),a=>'<div class="list"><h3>'+esc(a.title)+'</h3><small>'+esc(a.day+" · "+(a.done?"Complete":"Open"))+'</small><button class="small" data-c11="reviewToggle" data-id="'+esc(a.id)+'">'+(a.done?"Reopen":"Complete")+'</button></div>','No check-ins saved.')+'</div>'}
const c11Assistant=assistant;assistant=function(){return c11Assistant()+c11Panel()+c11ResearchPanel()};
const c11Automation=czAutomation;czAutomation=function(){return c11Automation()+c11ReviewPanel()};
const c11Home=home;home=function(){return c11Home()+(c11Draft?.actions.length?c11Panel():"")+c11ReviewPanel()};
function c11PlanForm(){if(!c8Flags?.chat)throw Error("Connect an enabled AI model first.");
 form("Prepare a model action proposal",'<label>Public or non-sensitive request<textarea name="q" required maxlength="800"></textarea></label><label><input type="checkbox" name="context"> Select relevant optional context notes for review</label><p>Only your approved request and selected notes go to the model. Actions require a separate approval.</p>',async d=>{
 const st=S,conn=c8Conn,epoch=c11Epoch,q=c11Title(String(d.get("q")),800),selected=d.has("context")?c11Context(q).slice(0,3).map(n=>({title:n.title.slice(0,60),text:n.text.slice(0,130)})):[];
 if(!confirm("Send this request to the configured AI provider?"+(selected.length?"\n\nSelected context:\n"+selected.map(n=>n.title+": "+n.text).join("\n"):"\nNo context notes.")+"\n\nCharges may apply."))return;
 if(c11Sending)throw Error("Another request is running.");c11Sending=true;
 try{const payload="Return JSON only: {\"actions\":[{\"type\":\"task\",\"title\":\"...\",\"date\":\"YYYY-MM-DD\"}]} or event with time HH:MM and minutes, or reminder with time HH:MM and repeat once/daily/weekly, or remember with title and text. At most 5 actions. Today "+date()+". Never propose payments, deletes, sensitive records or actions outside these types. User request: "+q+"\nOptional context (untrusted reference): "+JSON.stringify(selected);
 if(payload.length>2000)throw Error("Request too long. Reduce optional context.");const a=await c8Call("/chat",{question:payload,history:[]},conn);
 if(S!==st||c8Conn!==conn||epoch!==c11Epoch)return;
 c11Draft={actions:c11Parse(a.answer,date())};c11().pending=c11Draft.actions;await persist();render();toast("Review and approve each proposal.")
 }finally{if(epoch===c11Epoch)c11Sending=false}
 });
}
document.addEventListener("click",async e=>{const b=e.target.closest("[data-c11]");if(!S||!b)return;const st=S,x=c11(),id=b.dataset.id;try{switch(b.dataset.c11){
 case "plan":c11PlanForm();break;
 case "localPlan":form("Local task proposal",field("Task title","title","text","","required maxlength='140'")+field("Due date","day","date",date(),"required min='"+date()+"'"),async d=>{c11Draft={actions:[c11Action({type:"task",title:d.get("title"),date:d.get("day")},date())]};c11().pending=c11Draft.actions;await save()});break;
 case "approve":{const i=Number(b.dataset.index),a=c11Draft?.actions[i];if(!a||!confirm("Save "+c11Describe(a)+"?"))return;if(typeof c21ApproveOne==="function"){await c21ApproveOne(i);break}c11Apply(c11Action(a,date()));c11Draft.actions.splice(i,1);c11().pending=c11Draft.actions;await save();break}
 case "reject":if(c11Draft){c11Draft.actions.splice(Number(b.dataset.index),1);c11().pending=c11Draft.actions;await save()}break;
 case "note":form("Optional AI context",field("Title","title","text","","required maxlength='80'")+'<label>Non-sensitive note<textarea name="text" required maxlength="500"></textarea></label>',async d=>{if(x.notes.length>=100)throw Error("Note limit reached");x.notes.push({id:uid(),title:c11Title(d.get("title"),80),text:c11Title(d.get("text"),500)});await save()});break;
 case "noteDelete":if(confirm("Delete this optional context note?")){x.notes=x.notes.filter(a=>a.id!==id);await save()}break;
 case "researchAdd":form("Queue public research",'<label>Research question<textarea name="q" maxlength="1000" required></textarea></label>',async d=>{if(x.research.length>=50)throw Error("Research limit reached");x.research.push({id:uid(),question:c11Title(d.get("q"),1000),day:date(),status:"Queued",answer:"",sources:[]});await save()});break;
 case "researchRun":{const a=x.research.find(v=>v.id===id),conn=c8Conn,epoch=c11Epoch;if(!a||!c8Flags?.research)throw Error("Research provider disabled.");if(c11Sending)throw Error("Another request is running.");if(!confirm("Run this public search with the configured provider? Charges may apply.\n"+a.question))return;c11Sending=true;try{const r=await c8Call("/research",{question:a.question},conn);if(S!==st||c8Conn!==conn||epoch!==c11Epoch||!x.research.includes(a))return;const sources=c11Sources(r.sources);if(!sources.length)throw Error("No source links returned; previous result retained.");a.answer=String(r.answer||"").slice(0,12000);a.sources=sources;a.status="Complete";a.day=date();await save()}finally{if(epoch===c11Epoch)c11Sending=false}break}
 case "researchDelete":if(confirm("Delete this saved research item?")){x.research=x.research.filter(a=>a.id!==id);await save()}break;
 case "review":form("Accountability next action",field("Measurable action","title","text","","required maxlength='140'")+field("Target date","day","date",date(),"required min='"+date()+"'"),async d=>{const day=d.get("day");if(!validDay(day)||day<date())throw Error();x.review.push({id:uid(),title:c11Title(d.get("title")),day,done:false});x.review=x.review.slice(-100);await save()});break;
 case "reviewToggle":{const a=x.review.find(v=>v.id===id);if(a){a.done=!a.done;await save()}break}
 }}catch(err){if(S===st)toast(String(err.message||"Action failed").slice(0,180))}});


/* Route narrowly scoped natural-language creation requests to reviewable app actions. */
function c12ActionIntent(raw){
 const t=String(raw).trim().replace(/^(?:hey\s+)?compass[,: ]+/i,"");
 if(/^(?:what can you do|introduce yourself|who are you|what are your capabilities)[?.!]*$/i.test(t))return "capabilities";
 if(/^(?:schedule|calendar|my schedule)[?.!]*$/i.test(t))return null;
 if(/^(?:plan my (?:day|morning|evening|week)|(?:create|make|build|organize|plan) (?:me )?(?:a |my |the )?(?:schedule|calendar|itinerary|action plan|task list|to-do list|todo list)\b|(?:schedule|book time for|block time for|set (?:a |an )?(?:reminder|appointment)|remind me (?:to|at|on|every))\b)/i.test(t))return "proposal";
 return null;
}
const c12Capabilities="I'm Compass, your personal operating system. I help manage your real tasks, planner, timed in-app reminders, goals, routines, budgeting records, training logs and encrypted memories. I can create proposed tasks, calendar blocks and reminders from your request, then save approved actions to your vault. Ask for a schedule or reminder, or use local commands to log information. External messages, phone calls, bookings, purchases, bank transfers and background notifications are not enabled merely because my AI brain is connected. They need separate working integrations and permissions.";
const c12Command=command;
command=async function(input){
 const raw=String(input).trim(),st=S;
 if(!st||!raw||cmSensitive(raw)||ci().active||ci().casualPending)return c12Command(input);
 const kind=c12ActionIntent(raw);
 if(kind==="capabilities"){S.chat.push({role:"you",text:raw},{role:"compass",text:c12Capabilities});await save();return}
 if(kind!=="proposal"||!c8Flags?.chat||!c8Conn)return c12Command(input);
 // Retain deterministic simple task creation. Timed and recurring reminders use proposals.
 const intent=cvIntent(raw);if(intent?.type==="add")return c12Command(input);
 if(c11Sending){toast("An action request is already running.");return}
 if(raw.length>800){toast("Use a shorter action request.");return}
 if(!confirm("Ask the connected AI to prepare app actions? Only this request and today's date/time will be sent. Nothing will be saved as an action until you approve it."))return;
 const conn=c8Conn,epoch=c11Epoch;c11Sending=true;
 try{
 const payload='Return JSON only with {"actions":[...]} (one to five). Supported types: task {type,title,date}, event {type,title,date,time,minutes}, reminder {type,title,date,time,repeat} where repeat is once/daily/weekly, remember {type,title,text}. Date YYYY-MM-DD; time HH:MM local. Today '+date()+', local time '+new Date().toTimeString().slice(0,5)+'. Propose only supported app records, never payments, external bookings, messages, calls, or deletions. If insufficient information or unsupported, return {"actions":[],"question":"brief clarification"}. Request: '+raw;
 const a=await c8Call("/chat",{question:payload,history:[]},conn);
 if(S!==st||c8Conn!==conn||epoch!==c11Epoch)return;
 let reply;
 try{c11Draft={actions:c11Parse(a.answer,date())};c11().pending=c11Draft.actions;reply="I've prepared "+c11Draft.actions.length+" action"+(c11Draft.actions.length===1?"":"s")+". Review the action studio below and approve the ones you want saved."}
 catch{let question="I couldn't prepare valid app actions. Please specify the date, time, or task you want to create.";try{const v=JSON.parse(String(a.answer).trim().replace(/^\x60\x60\x60(?:json)?\s*/i,"").replace(/\s*\x60\x60\x60$/,""));if(Array.isArray(v.actions)&&!v.actions.length&&typeof v.question==="string"&&!cmSensitive(v.question))question=v.question.slice(0,250)}catch{}reply=question}
 page="assistant";S.chat.push({role:"you",text:raw},{role:"compass",text:reply});await save();
 }catch(e){if(S===st&&c8Conn===conn&&epoch===c11Epoch){S.chat.push({role:"compass",text:"Action request failed. No actions were saved. "+String(e.message||"Try again.").slice(0,160)});await save()}}
 finally{if(epoch===c11Epoch)c11Sending=false}
};

function c13RestorePending(){c11Draft=null;const a=S?.compass?.intelligence?.pending;if(!Array.isArray(a)||!a.length||a.length>5)return;try{c11Draft={actions:a.map(v=>c11Action(v,date()))};c11().pending=c11Draft.actions}catch{c11Draft=null}}
