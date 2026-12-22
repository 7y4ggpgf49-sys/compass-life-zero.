/* Compass compact UI. Existing views and actions remain available. */
let c15FullHome=false,c15ChatCount=12,c15LastPage="",c15LastChat=-1,c15DraftText="",c15SearchText="",c15AssistantMode="chat";
const c15Opened=new Set();
const c15Routes=[
 ["assistant","Chat & AI","Conversation, voice, research, email, workflows","✧"],
 ["agents","Agents","Specialist team, delegated jobs, scheduled reports, results","✧"],
 ["planner","Planner","Calendar, appointments, daily routines, schedule","◷"],
 ["goals","Tasks & goals","Priorities, quests, responsibilities, targets","◎"],
 ["automation","Reminders","Alerts, notifications, accountability, workflows","!"],
 ["money","Money","Budget, bills, spending, banking, debt, credit","$"],
 ["healthplus","Health & fitness","Boxing, workout, training, nutrition, sleep, Apple Health","+"],
 ["log","Daily log","Journal, check-in, activity history, entries","≡"],
 ["memory","Memory","Saved facts, preferences, search records","▤"],
 ["lifeplus","Life management","Career, projects, housing, vehicle, documents","▣"],
 ["insights","Insights","Reports, metrics, analytics, weekly review","▥"],
 ["profile","Profile","Onboarding, interview, personal preferences","○"],
 ["growth","Faith & principles","Scripture, reflection, learning, values","◇"],
 ["progression","Progress","XP, skill trees, achievements","↗"],
 ["imports","Import & export","CSV, backups, Apple Health files","⇄"],
 ["alerts","Daily alerts","Targets, check-in, warnings","!"],
 ["settings","Settings","Connection, Groq, cloud sync, security, voice, privacy, backup","⚙"]
];
const c15Nav=[["home","⌂","Home"],["assistant","✧","Chat"],["planner","◷","Plan"],["money","$","Money"],["more","▦","Tools"]];
const c15Direct=[["assistant","Research","Web, public search, source links","⌕","Independent AI & research"],["assistant","Email","Gmail, inbox, drafts, compose","✉","Email workspace"],["assistant","Workflows","Action studio, execute approved plan","↗","Workflow execution"],["assistant","iPhone actions","Calls, messages, Shortcuts","↗","iPhone actions"],["settings","Connections","Backend, Groq, provider setup","⚙","External integrations"],["settings","Cloud sync","Recovery, cloud backup","⇄","Encrypted cloud sync & recovery"]];
function c15OpenSection(p,label){
 go(p);if(p==="assistant"){c15AssistantMode="tools";render()}
 const root=$("main");if(!root?.querySelectorAll)return;
 const d=Array.from(root.querySelectorAll("details[data-c15-disclosure]")).find(v=>v.querySelector("summary")?.textContent.trim()===label);
 if(d){for(let parent=d;parent&&parent!==root;parent=parent.parentElement){if(parent.tagName==="DETAILS"){parent.open=true;if(parent.dataset.c15Disclosure)c15Opened.add(parent.dataset.c15Disclosure)}}d.scrollIntoView({block:"start",behavior:"auto"})}
}

function c15Button(page,label,icon){return '<button class="c15-shortcut" data-page="'+esc(page)+'"><span aria-hidden="true">'+esc(icon)+'</span>'+esc(label)+'</button>'}
function c15VoiceBar(){
 return '<div class="c15-voice"><button id="c15-voice-toggle" class="primary" data-cv="'+(cvActive?'stop':'listen')+'">'+(cvActive?'Stop voice':'Start voice')+'</button><button data-c5="interrupt" aria-label="Interrupt and listen">Interrupt</button><span id="cv-status" role="status">'+esc(cvMessage)+'</span><span id="c5-partial" aria-live="polite">'+esc(c5Partial)+'</span></div>'
}
function c15Pending(){
 const a=c11Draft?.actions||[];if(!a.length)return "";
 return '<section class="card c15-pending"><div class="row"><h2>Review '+a.length+' proposed actions</h2><button class="primary small" data-c13="runPlan">Apply all</button></div>'+a.map((v,i)=>'<div class="list"><p>'+esc(c11Describe(v))+'</p><button class="small" data-c11="approve" data-index="'+i+'">Approve</button> <button class="small" data-c11="reject" data-index="'+i+'">Dismiss</button></div>').join("")+'</section>';
}
const c15OldHome=home;
home=function(){
 if(c15FullHome)return '<div class="c15-topline"><button data-c15="compactHome">Compact dashboard</button></div>'+c15OldHome();
 const f=finance(),day=date(),x=cx(),today=S.tasks.filter(t=>!t.done&&t.date<=day),events=x.events.filter(e=>e.day===day).sort((a,b)=>a.time.localeCompare(b.time)),pending=cz().reminders.filter(r=>r.enabled!==false);
 const hour=new Date().getHours(),hello=hour<12?"Good morning":hour<18?"Good afternoon":"Good evening";
 return '<p class="eyebrow">'+esc(new Date().toLocaleDateString("en-US",{weekday:"long",month:"long",day:"numeric"}))+'</p><div class="row c15-welcome"><h1>'+hello+', Zero.</h1><button class="small" data-act="brief">Briefing</button></div>'+
 '<div class="card c15-ask"><div class="row"><div><h2>Compass</h2><small>'+esc(c8Flags?.chat?c8Flags.chatProvider+" connected":"Local tools ready")+'</small></div><div><button class="primary" data-page="assistant">Open chat</button> <button data-page="agents">Agents</button></div></div>'+c15VoiceBar()+'</div>'+
 '<div class="grid c15-stats">'+metric("Safe spend",f.safe===null?"Not set":money(f.safe),"Recorded estimate")+metric("Water",total("water")+" / "+S.settings.water+" oz","Today")+metric("Protein",total("meal")+" / "+S.settings.protein+" g","Today")+metric("Open tasks",today.length,"Due today or earlier")+'</div>'+
 '<div class="c15-shortcuts">'+c15Button("planner","Planner","◷")+c15Button("goals","Tasks","◎")+c15Button("automation","Reminders","!")+c15Button("memory","Memory","▤")+'</div>'+
 '<div class="card"><div class="row"><h2>Today</h2><button class="small" data-act="task">+ Task</button></div>'+today.slice(0,3).map(t=>'<div class="list row"><input class="check" type="checkbox" data-task="'+esc(t.id)+'" aria-label="Complete '+esc(t.title)+'"><span class="c15-grow">'+esc(t.title)+'</span></div>').join("")+events.slice(0,2).map(e=>'<div class="list row"><small>'+esc(e.time)+'</small><span class="c15-grow">'+esc(e.title)+'</span></div>').join("")+(!today.length&&!events.length?'<p class="muted">No due tasks or events.</p>':'')+'<button class="small" data-page="planner">View schedule</button> <button class="small" data-page="goals">All tasks</button></div>'+
 '<div class="card"><div class="row"><h2>Quick log</h2><button class="small" data-page="log">History</button></div>'+quick(["water","meal","expense","workout","sleep","mood"])+'</div>'+
 (pending.length?'<button class="c15-wide" data-page="automation">'+pending.length+' active reminder'+(pending.length===1?'':'s')+'</button>':'')+
 (c11Draft?.actions?.length?'<button class="c15-wide primary" data-page="assistant">Review pending actions</button>':'')+
 '<div class="row c15-footer"><button class="small" data-c11="review">Accountability</button><button class="small" data-c15="fullHome">Expanded dashboard</button></div>';
};
const c15OldAssistant=assistant;
function c15AssistantTools(){
 const html=c15OldAssistant(),start=html.indexOf('<div class="card"><h2>Assistant mode</h2>');
 return start>=0?html.slice(start):html;
}
assistant=function(){
 const total=S.chat.length,visible=S.chat.slice(-c15ChatCount);
 return '<div class="row c15-chat-title"><div><p class="eyebrow">COMPASS ASSISTANT</p><h1>Chat</h1></div><button data-c15="assistantTools">'+(c15AssistantMode==="tools"?"Back to chat":"Tools")+'</button></div>'+
 '<div class="c15-chat-shell"><div class="c15-chat-status"><span>'+esc(c8Flags?.chat?c8Flags.chatProvider+" connected":"Local mode")+'</span><button class="small" data-c8="sessionChat">'+(c8SessionChat?"Stop AI session":"Enable AI session")+'</button></div>'+
 '<div id="c15-messages" class="c15-messages" role="log" aria-label="Conversation" aria-live="off">'+(total>visible.length?'<button class="c15-wide small" data-c15="older">Load earlier messages ('+(total-visible.length)+')</button>':'')+
 (visible.length?visible.map(c=>'<div class="chat '+(c.role==="you"?"me":"")+'"><small>'+esc(c.role==="you"?"You":"Compass")+'</small><div>'+esc(c.text)+'</div></div>').join(""):'<p class="muted c15-empty">Ask a question, create a task, or tell Compass something to remember.</p>')+'</div>'+
 '<form id="chat-form" class="c15-composer"><input id="chat-input" aria-label="Message Compass" maxlength="2000" required placeholder="Message Compass…" autocomplete="off"><button class="primary" aria-label="Send message">Send</button></form>'+c15VoiceBar()+'</div>'+
 c15Pending()+
 '<div class="c15-shortcuts c15-chat-shortcuts">'+c15Button("goals","Tasks","◎")+c15Button("memory","Memory","▤")+'<button class="c15-shortcut" data-c15-jump="assistant" data-c15-section="Independent AI &amp; research"><span aria-hidden="true">⌕</span>Research</button><button class="c15-shortcut" data-c15-jump="assistant" data-c15-section="Email workspace"><span aria-hidden="true">✉</span>Email</button></div>'+
 '<details id="c15-assistant-tools" class="c15-disclosure" data-c15-disclosure="assistant-tools"><summary>All assistant tools</summary><div class="c15-fold-body">'+c15AssistantTools()+'</div></details>';
};
function c15SearchEntries(){
 const modulesList=Object.entries(modules).map(([k,v])=>({key:k,label:v[0],keywords:v[0]+" log track record",icon:v[1],module:true}));
 return [...c15Routes.map(([key,label,keywords,icon])=>({key,label,keywords,icon,module:false})),...c15Direct.map(([key,label,keywords,icon,section])=>({key,label,keywords,icon,section,module:false})),...modulesList];
}
function c15EntryButton(v){return '<button class="c15-tool" '+(v.section?'data-c15-jump="'+esc(v.key)+'" data-c15-section="'+esc(v.section)+'"':(v.module?'data-module':'data-page')+'="'+esc(v.key)+'"')+' data-c15-search="'+esc((v.label+" "+v.key+" "+v.keywords).toLowerCase())+'"><span class="c15-tool-icon" aria-hidden="true">'+esc(v.icon)+'</span><span>'+esc(v.label)+'</span><span aria-hidden="true" class="c15-chevron">›</span></button>'}
const c15OldMore=more;

let c15Editing=false;
function c15ToolPrefs(){try{return JSON.parse(localStorage.getItem("compass-tool-layout")||"null")||{pins:["Money","Planner","Agents","Memory"],recent:[]}}catch{return {pins:["Money","Planner","Agents","Memory"],recent:[]}}}
function c15SaveToolPrefs(p){try{localStorage.setItem("compass-tool-layout",JSON.stringify(p))}catch{}}
function c15BrowseTools(){
 const entries=c15SearchEntries(),groups=[
 ["AI intelligence & research",["Chat & AI","Research","Memory","Knowledge"],/research|intelligence|reasoning|model|memory|knowledge|search|ai\b/i],
 ["Agents & automation",["Agents","Workflows","Reminders","Daily alerts"],/agent|automat|workflow|mission|schedule|alert|reminder/i],
 ["Voice & communication",["Email","iPhone actions"],/voice|speech|email|message|communication|call|chat/i],
 ["Planning & productivity",["Planner","Tasks & goals","Progress","Insights","Decisions"],/planner|task|goal|progress|insight|decision|calendar|routine|productiv/i],
 ["Career & education",["Work","Learning"],/career|work|job|education|learn|study|skill/i],
 ["Photography & creative studio",["Compass Studio","Projects"],/photo|creative|studio|design|image|video|project|document/i],
 ["Personal development",["Profile","Faith & principles","Faith","Journal","Daily log","Life management"],/profile|faith|journal|personal|growth|habit|life/i],
 ["Banking & finances",["Money","Expense","Income","Inventory"],/bank|money|financ|expense|income|inventory|budget|bill|credit|debt|saving|payment/i],
 ["Nutrition & fitness",["Health & fitness","Water","Meal","Workout","Sleep","Supplements","Caffeine","Alcohol","Smoking","Health notes","Grooming"],/health|fitness|nutrition|water|meal|workout|sleep|supplement|caffeine|alcohol|smok|groom/i],
 ["Relationships & wellbeing",["Relationships","Mood"],/relationship|social|mood|emotion|wellbeing|mental/i],
 ["Housing & transportation",["Housing","Vehicle","Travel","Emergency plan"],/hous|vehicle|travel|transport|emergency|home/i],
 ["Security & privacy",["Cloud sync"],/security|privacy|vault|encrypt|recovery|backup|cloud/i],
 ["Device integrations",["Connections"],/device|integration|connection|apple|iphone|sync|shortcut/i],
 ["System maintenance & diagnostics",["Settings","Import & export"],/setting|import|export|diagnostic|system|update|maintenance|performance|status/i]
 ];
 const buckets=groups.map(()=>[]),other=[];
 for(const v of entries){let i=groups.findIndex(g=>g[1].includes(v.label));if(i<0)i=groups.findIndex(g=>g[2].test(v.label+" "+v.key));if(i<0)other.push(v);else buckets[i].push(v)}
 const section=(name,items,i)=>'<details class="c15-disclosure c15-tool-group" data-c15-disclosure="tool-group-'+i+'" '+(c15Opened.has("tool-group-"+i)?'open':'')+'><summary>'+esc(name)+' · '+items.length+'</summary><div class="c15-tool-list">'+items.map(c15EntryButton).join("")+'</div></details>';
 const grouped=groups.map((g,i)=>buckets[i].length?section(g[0],buckets[i],i):"").join("");
 const remaining={};for(const v of other){const name=v.module?"Other tracking logs":v.section?"Other connected actions":"Other app features";(remaining[name]||=[]).push(v)}
 return '<div id="c15-tool-list">'+grouped+Object.entries(remaining).map(([n,items],i)=>section(n,items,groups.length+i)).join("")+'</div>';
}
more=function(){
 const p=c15ToolPrefs(),entries=c15SearchEntries(),lookup=n=>entries.find(v=>v.label===n);
 const pinned=p.pins.map(lookup).filter(Boolean),recent=p.recent.map(lookup).filter(Boolean).slice(0,4);
 const edit=pinned.map((v,i)=>'<div class="row"><span>'+esc(v.label)+'</span><button class="small" data-tool-layout="up" data-index="'+i+'" '+(!i?'disabled':'')+'>↑</button><button class="small" data-tool-layout="down" data-index="'+i+'" '+(i===pinned.length-1?'disabled':'')+'>↓</button><button class="small" data-tool-layout="remove" data-index="'+i+'">Remove</button></div>').join("");
 return '<h1>Command center</h1><label class="c15-search-label">Find a tool<input type="search" id="c15-tool-search" placeholder="Search all tools…" autocomplete="off"></label><div id="c15-tool-empty" hidden class="muted">No matching tools.</div><div class="row"><h2>Pinned tools</h2><button class="small" data-tool-layout="edit">'+(c15Editing?'Done':'Edit')+'</button></div><div class="c15-tool-list">'+pinned.map(c15EntryButton).join("")+'</div>'+
 (c15Editing?'<div class="card">'+edit+'<label>Add favorite<select id="c15-pin-choice">'+entries.filter(v=>!p.pins.includes(v.label)).map(v=>'<option>'+esc(v.label)+'</option>').join("")+'</select></label><button data-tool-layout="add">Pin tool</button></div>':'')+
 '<h2>Recently used</h2><div class="c15-tool-list">'+(recent.length?recent.map(c15EntryButton).join(""):'<p class="muted">Your recently opened tools appear here.</p>')+'</div><details id="c15-browse-all" class="c15-disclosure"><summary>Browse all tools</summary>'+c15BrowseTools()+'</details>';
};
document.addEventListener("click",e=>{
 if(page!=="more")return;
 const action=e.target.closest("[data-tool-layout]"),p=c15ToolPrefs();
 if(action){const i=Number(action.dataset.index);switch(action.dataset.toolLayout){case "edit":c15Editing=!c15Editing;break;case "add":{const n=document.getElementById("c15-pin-choice")?.value;if(n&&!p.pins.includes(n))p.pins.push(n);break}case "remove":p.pins.splice(i,1);break;case "up":if(i>0)[p.pins[i-1],p.pins[i]]=[p.pins[i],p.pins[i-1]];break;case "down":if(i<p.pins.length-1)[p.pins[i+1],p.pins[i]]=[p.pins[i],p.pins[i+1]];break}c15SaveToolPrefs(p);render();return}
 const tool=e.target.closest(".c15-tool");if(tool){const n=tool.children[1]?.textContent;if(n){p.recent=[n,...p.recent.filter(v=>v!==n)].slice(0,8);c15SaveToolPrefs(p)}}
},true);
function c15FolderTitle(el,i){const heading=el.querySelector("h2,h3,.eyebrow");return (heading?.textContent||"Details "+i).trim().slice(0,100)}
function c15FoldCards(root,scope,keep=0){
 if(!root?.children||typeof document.createElement!=="function")return;
 let n=0;for(const el of Array.from(root.children)){
  if(!el.classList?.contains("card"))continue;
  if(n++<keep)continue;
  const label=c15FolderTitle(el,n),id=scope+":"+n+":"+label;
  const d=document.createElement("details");d.className="c15-disclosure c15-card-fold";d.dataset.c15Disclosure=id;d.open=c15Opened.has(id);
  const summary=document.createElement("summary");summary.textContent=label;d.appendChild(summary);
  el.before(d);d.appendChild(el);
 }
}
function c15Attach(){
 const root=$("main");if(!root?.querySelectorAll)return;
 if(root.dataset)root.dataset.assistantMode=c15AssistantMode;
 if(page==="assistant"){const p=$("c15-assistant-tools");if(p){c15FoldCards(p.querySelector(".c15-fold-body"),"assistant",0);if(c15AssistantMode==="tools")p.open=true}}
 else if(!["home","more","agents","studio"].includes(page)&&!page.startsWith("module:")){
  c15FoldCards(root,page,["settings","automation","memory","lifeplus","healthplus"].includes(page)?0:1);
 }
 if(["settings","money","goals","healthplus","automation"].includes(page)&&root.children){
  const sections=Array.from(root.querySelectorAll(":scope > .c15-card-fold"));
  if(sections.length>3){
   const label=document.createElement("label"),search=document.createElement("input"),count=document.createElement("small");
   label.className="section-search";label.textContent="Find a section";
   search.type="search";search.autocomplete="off";search.placeholder="Filter by heading";
   count.setAttribute("role","status");label.append(search,count);sections[0].before(label);
   const titles=sections.map(d=>d.firstElementChild.textContent.toLowerCase());
   search.addEventListener("input",()=>{
    const words=search.value.trim().toLowerCase().split(/\s+/);
    let matches=0;
    sections.forEach((d,i)=>{d.hidden=!words.every(w=>titles[i].includes(w));if(!d.hidden)matches++});
    count.textContent=search.value?matches+" matching sections":"";
   });
  }
 }
 for(const d of root.querySelectorAll("details[data-c15-disclosure]")){
  if(c15Opened.has(d.dataset.c15Disclosure))d.open=true;
  d.addEventListener("toggle",()=>{if(!d.isConnected)return;if(d.open)c15Opened.add(d.dataset.c15Disclosure);else c15Opened.delete(d.dataset.c15Disclosure)});
 }
 if(page==="more"){
  const search=$("c15-tool-search"),mods=$("c15-modules"),empty=$("c15-tool-empty");
  if(search)search.value=c15SearchText;
  const applySearch=()=>{c15SearchText=search.value;const words=search.value.toLowerCase().trim().split(/\s+/).filter(Boolean);let found=0,moduleFound=0;for(const b of root.querySelectorAll("[data-c15-search]")){const match=words.every(w=>b.dataset.c15Search.includes(w));b.hidden=!match;if(match){found++;if(b.hasAttribute("data-module"))moduleFound++}}if(mods&&words.length){mods.open=moduleFound>0;mods.hidden=moduleFound===0}else if(mods){mods.hidden=false;mods.open=c15Opened.has("modules")}for(const group of root.querySelectorAll(".c15-tool-group")){const matches=Array.from(group.querySelectorAll("[data-c15-search]")).some(b=>!b.hidden);group.hidden=words.length>0&&!matches;group.open=words.length>0?matches:c15Opened.has(group.dataset.c15Disclosure)}const browse=document.getElementById('c15-browse-all');if(browse&&words.length)browse.open=true;if(empty)empty.hidden=found>0};
  if(search){search.addEventListener("input",applySearch);if(c15SearchText)applySearch()}
 }
 if(page==="assistant"){
  const input=$("chat-input"),log=$("c15-messages");
  if(input){input.value=c15DraftText;input.addEventListener("input",()=>{c15DraftText=input.value});const f=$("chat-form");if(f)f.onsubmit=async e=>{e.preventDefault();const value=input.value.trim();if(!value)return;c15DraftText="";input.value="";try{await command(value)}catch{toast("Message not saved. Try again.")}}}
  if(log&&c15LastPage!=="assistant"||log&&c15LastChat!==S.chat.length)log.scrollTop=log.scrollHeight;
 }
}
const c15OriginalRender=render;
render=function(){
 if(!S)return;
 const oldLog=$("c15-messages"),previousTop=oldLog?.scrollTop,focusId=document.activeElement?.id,selection=focusId==="chat-input"?$("chat-input")?.selectionStart:null;
 if(page==="assistant"&&c15LastPage!=="assistant")c15AssistantMode="chat";
 c15OriginalRender();const root=$("main"),nav=$("nav");
 if(root?.dataset)root.dataset.screen=page;
 if(nav)nav.innerHTML=c15Nav.map(([p,icon,label])=>'<button data-page="'+p+'" class="'+(page===p?"active":"")+'" '+(page===p?'aria-current="page"':'')+' aria-label="'+label+'"><b aria-hidden="true">'+icon+'</b>'+label+'</button>').join("");
 c15Attach();
 const log=$("c15-messages");if(log&&page==="assistant"&&c15LastPage==="assistant"&&c15LastChat===S.chat.length&&Number.isFinite(previousTop))log.scrollTop=previousTop;
 if(["chat-input","c15-tool-search"].includes(focusId)){const next=$ (focusId);if(next?.focus){next.focus({preventScroll:true});if(focusId==="chat-input"&&Number.isInteger(selection))try{next.setSelectionRange(selection,selection)}catch{}}}
 c15LastChat=S.chat.length;c15LastPage=page;
};
const c15OriginalDisconnect=c8Disconnect;c8Disconnect=function(){c15DraftText="";c15SearchText="";c15AssistantMode="chat";c15Opened.clear();c15ChatCount=12;c15FullHome=false;c15LastPage="";c15LastChat=-1;return c15OriginalDisconnect()};
document.addEventListener("click",e=>{const b=e.target.closest("[data-c15]");if(!S||!b)return;switch(b.dataset.c15){case "fullHome":c15FullHome=true;render();break;case "compactHome":c15FullHome=false;render();scrollTo(0,0);break;case "older":{const log=$("c15-messages"),height=log?.scrollHeight||0,top=log?.scrollTop||0;c15ChatCount+=20;render();const next=$("c15-messages");if(next)next.scrollTop=top+next.scrollHeight-height;break}case "assistantTools":{c15AssistantMode=c15AssistantMode==="tools"?"chat":"tools";render();scrollTo(0,0);break}}});

const c15OldVoiceStatus=cvStatus;cvStatus=function(t){c15OldVoiceStatus(t);const b=$("c15-voice-toggle");if(b){b.textContent=cvActive?"Stop voice":"Start voice";b.dataset.cv=cvActive?"stop":"listen";b.setAttribute("aria-label",b.textContent)}};

document.addEventListener("click",e=>{const b=e.target.closest("[data-c15-jump]");if(S&&b)c15OpenSection(b.dataset.c15Jump,b.dataset.c15Section)});


/* Fullscreen applies to the conversation panel itself, not the surrounding page. */
(function(){
 if(typeof document.createElement!=="function"||!document.head)return;
 let expanded=false;
 const style=document.createElement("style");
 style.textContent=".c15-chat-shell.c15-panel-full{position:fixed!important;inset:0!important;z-index:2147483000!important;width:100%!important;height:100dvh!important;max-width:none!important;max-height:none!important;min-height:0!important;margin:0!important;padding:env(safe-area-inset-top) 0 env(safe-area-inset-bottom)!important;border:0!important;border-radius:0!important;background:#15171a!important;display:flex!important;flex-direction:column!important;overflow:hidden!important;box-sizing:border-box!important}.c15-panel-full .c15-chat-status{flex:0 0 auto!important;flex-wrap:wrap}.c15-panel-full .c15-messages{flex:1 1 0!important;min-height:0!important;height:0!important;max-height:none!important;overflow-y:auto!important;overscroll-behavior:contain}.c15-panel-full .c15-composer,.c15-panel-full .c15-voice{flex:0 0 auto!important}body:has(.c15-panel-full){overflow:hidden!important}";
 document.head.appendChild(style);
 function sync(){
 const root=document.getElementById("main"),app=document.getElementById("app");
 const shell=root?.querySelector(".c15-chat-shell");
 if(!shell)return;
 const active=!!S&&!app?.hidden&&page==="assistant"&&c15AssistantMode==="chat";
 shell.classList.toggle("c15-panel-full",active&&expanded);
 const bar=shell.querySelector(".c15-chat-status");if(!bar)return;
 let b=bar.querySelector("[data-full-chat]");if(!b){b=document.createElement("button");b.type="button";b.className="small";b.dataset.fullChat="1";bar.appendChild(b)}
 const label=expanded?"Exit fullscreen":"Fullscreen";if(b.textContent!==label)b.textContent=label;b.setAttribute("aria-pressed",String(expanded));
 }
 const root=document.getElementById("main");if(root)new MutationObserver(sync).observe(root,{childList:true,subtree:true});
 document.addEventListener("click",e=>{if(!e.target.closest("[data-full-chat]")||!S)return;expanded=!expanded;sync();const log=document.getElementById("c15-messages");if(log)log.scrollTop=log.scrollHeight});
 document.addEventListener("keydown",e=>{if(e.key==="Escape"&&expanded){expanded=false;sync()}});
 sync();
})();
