// Compass 2.2: presentation and local navigation. Uses the existing encrypted state.
const c33Templates=Object.freeze({
 morning:{title:"Morning briefing",roles:["planner","finance","wellness","chief"],description:"Review your schedule, money, wellness logs and daily priorities.",icon:"☀"},
 weekly:{title:"Weekly life review",roles:["finance","career","projects","wellness","chief"],description:"Review spending, career, projects and recorded wellness.",icon:"◷"},
 project:{title:"Project planning",roles:["career","projects","planner"],description:"Review next milestones and the tasks on your schedule.",icon:"↗"}
});
function c33Counts(state=S,day=date()){
 const platform=state.compass?.agentPlatform||{missions:[]},team=state.compass?.agentTeam||{jobs:[],runs:[]};
 const tasks=state.tasks.filter(t=>!t.done&&t.date<=day);
 return {due:tasks.length,overdue:tasks.filter(t=>t.date<day).length,missions:platform.missions.filter(m=>m.status!=="complete").length,failed:platform.missions.filter(m=>m.status==="failed").length,jobs:team.jobs.filter(j=>j.enabled).length,reports:team.runs.length+platform.missions.reduce((n,m)=>n+m.steps.filter(s=>s.status==="complete").length,0)};
}
function c33Stat(target,icon,title,value,caption,progress){
 const p=Number.isFinite(progress)?Math.max(0,Math.min(100,progress)):null;
 return '<button class="c33-stat" data-page="'+esc(target)+'"><span class="c33-stat-head"><span class="c33-stat-icon" aria-hidden="true">'+esc(icon)+'</span><span>'+esc(title)+'</span><span class="c33-arrow" aria-hidden="true">›</span></span>'+(p!==null?'<span class="c60-gauge" style="--progress:'+p+'%"><span>'+Math.round(p)+'%</span></span>':'')+'<strong>'+esc(value)+'</strong><small>'+esc(caption)+'</small></button>';
}
function c33Dashboard(){
 const f=finance(),day=date(),x=cx(),counts=c33Counts(),m=c32(),now=new Date();
 const tasks=S.tasks.filter(t=>!t.done&&t.date<=day).sort((a,b)=>a.date.localeCompare(b.date));
 const events=x.events.filter(e=>e.day===day).sort((a,b)=>a.time.localeCompare(b.time));
 const activeReminders=cz().reminders.filter(r=>r.enabled!==false).length;
 const h=now.getHours(),hello=h<12?"Good morning":h<18?"Good afternoon":"Good evening";
 const water=total("water"),protein=total("meal"),waterTarget=S.settings.water,proteinTarget=S.settings.protein;
 const model=c8Flags?.chat?String(c8Flags.chatProvider||"Connected AI"):"Local assistant";
 const priority=m.proactive.enabled&&m.proactive.day===day&&!m.proactive.dismissed;
 const available=!!c8Conn&&!!c8Flags?.agentJobs;
 return '<div class="c33-home-title"><div><p class="c33-date">'+esc(now.toLocaleDateString("en-US",{weekday:"long",month:"long",day:"numeric"}))+'</p><h1>'+hello+', Dee.</h1></div><button class="small c33-brief" data-act="brief">Daily briefing <span aria-hidden="true">›</span></button></div>'+
 widgetMenu()+'<div class="c33-dashboard'+(hiddenWidgets().size?' custom-grid':'')+'">'+
 '<section class="card c33-hero"><div class="c33-hero-content"><div class="c33-live"><span class="c33-dot '+(c8Flags?.chat?'connected':'')+'"></span>'+esc(model)+'</div><h2>COMMAND CENTER</h2><p>Personal intelligence system</p><div class="c33-hero-actions"><button class="primary" data-page="assistant">Open chat <span aria-hidden="true">↗</span></button><button data-page="agents">Agent team <span aria-hidden="true">›</span></button></div></div><div class="c33-compass" aria-hidden="true"><div class="c33-ring c33-ring-outer"></div><div class="c33-ring c33-ring-inner"></div><div class="c33-cross"></div><div class="c33-needle"></div><div class="c33-core"></div><span class="c60-n">N</span><span class="c60-e">E</span><span class="c60-s">S</span><span class="c60-w">W</span></div><div class="c60-wave" aria-hidden="true"><i style="--i:0"></i><i style="--i:1"></i><i style="--i:2"></i><i style="--i:3"></i><i style="--i:4"></i><i style="--i:5"></i><i style="--i:6"></i><i style="--i:7"></i><i style="--i:8"></i><i style="--i:9"></i><i style="--i:10"></i><i style="--i:11"></i><i style="--i:12"></i><i style="--i:13"></i><i style="--i:14"></i><i style="--i:15"></i><i style="--i:16"></i><i style="--i:17"></i><i style="--i:18"></i></div><div class="c33-hero-voice">'+c15VoiceBar()+'</div></section>'+
 '<section class="c33-metrics" '+(hiddenWidgets().has("metrics")?'hidden':'')+' aria-label="Daily overview">'+c33Stat("money","$","Safe spend",f.safe===null?"Not set":money(f.safe),"Recorded estimate")+c33Stat("goals","✓","Open tasks",counts.due,counts.overdue?counts.overdue+" overdue":"Due today or earlier")+c33Stat("healthplus","◉","Water",water+" / "+waterTarget+" oz","Today",waterTarget?water/waterTarget*100:0)+c33Stat("healthplus","+","Protein",protein+" / "+proteinTarget+" g","Logged today",proteinTarget?protein/proteinTarget*100:0)+'</section>'+
 '<section class="card c33-today" '+(hiddenWidgets().has("today")?'hidden':'')+'><div class="row c33-section-heading"><div><h2>Today</h2><small>'+tasks.length+' due tasks · '+events.length+' events</small></div><button class="small" data-act="task">+ Task</button></div>'+
 (tasks.length?'<div class="c33-subhead">Priorities</div>'+tasks.slice(0,4).map(t=>'<div class="list row c33-task"><input class="check" type="checkbox" data-task="'+esc(t.id)+'" aria-label="Complete '+esc(t.title)+'"><div class="c15-grow"><strong>'+esc(t.title)+'</strong><small>'+esc(t.date<day?"Overdue":"Due today")+'</small></div></div>').join(""):'<div class="c33-empty"><span aria-hidden="true">✓</span><div><strong>No due tasks</strong><small>Plan the next thing you want to finish.</small></div></div>')+
 (events.length?'<div class="c33-subhead">Schedule</div>'+events.slice(0,3).map(e=>'<div class="list row c33-event"><span>'+esc(e.time)+'</span><strong class="c15-grow">'+esc(e.title)+'</strong></div>').join(""):'<p class="muted c33-quiet">No events scheduled today.</p>')+'<div class="c33-link-row"><button data-page="planner" class="small">View schedule</button><button data-page="goals" class="small">All tasks</button></div></section>'+
 '<section class="card c33-agents" '+(hiddenWidgets().has("agents")?'hidden':'')+'><div class="row c33-section-heading"><div><h2>Agent workspace</h2><small>'+esc(available?"Private server available":"Local workers available")+'</small></div><button class="small" data-page="agents">Open <span aria-hidden="true">›</span></button></div><div class="c33-agent-grid">'+c33Stat("agents","↗","Open missions",counts.missions,counts.failed?counts.failed+" need retry":"Pending work")+c33Stat("agents","▤","Reports",counts.reports,counts.jobs+" active jobs")+'</div><div class="c33-link-row"><button class="primary" data-c33="missions">Missions</button><button data-c33="review">Priority review'+(priority?' · Ready':'')+'</button></div></section>'+
 '<section class="card c33-quick" '+(hiddenWidgets().has("quick")?'hidden':'')+'><div class="row c33-section-heading"><div><h2>Quick log</h2><small>Update your daily records</small></div><button class="small" data-page="log">History</button></div>'+quick(["water","meal","expense","workout","sleep","mood"])+'</section>'+
 '<section class="card c33-shortcuts" '+(hiddenWidgets().has("shortcuts")?'hidden':'')+'><h2>Life systems</h2><div class="c15-shortcuts">'+c15Button("planner","Planner","◷")+c15Button("goals","Tasks","✓")+c15Button("automation","Reminders","!")+c15Button("memory","Memory","▤")+'</div>'+(activeReminders?'<button class="c15-wide" data-page="automation">'+activeReminders+' active reminders</button>':'')+(c11Draft?.actions?.length?'<button class="c15-wide primary" data-page="assistant">Review pending actions</button>':'')+'<div class="c33-link-row"><button class="small" data-c11="review">Accountability</button><button class="small" data-c15="fullHome">Expanded dashboard</button></div></section></div>';
}
const c33OldHome=home;home=function(){return c15FullHome?c33OldHome():c33Dashboard()};

const c33NavPrimary=[["home","⌂","Home"],["assistant","✧","Chat"],["agents","◎","Agents"],["planner","◷","Plan"],["more","▦","Tools"]];
const c33NavDesktop=[["studio","▧","Studio"],["money","$","Money"],["goals","✓","Tasks"],["automation","!","Reminders"],["healthplus","+","Health"],["memory","▤","Memory"],["settings","⚙","Settings"]];
function c33NavButton([p,icon,label],desktop=false){return '<button data-page="'+p+'" class="'+(page===p?"active ":"")+(desktop?"c33-desktop-nav":"")+'" '+(page===p?'aria-current="page"':'')+' aria-label="'+label+'"><b aria-hidden="true">'+icon+'</b><span>'+label+'</span></button>'}
const c33Render=render;render=function(){
 c33Render();if(!S)return;const nav=$("nav");if(nav){nav.innerHTML=c33NavPrimary.map(n=>c33NavButton(n)).join("")+'<div class="c33-nav-divider c33-desktop-nav" aria-hidden="true"></div>'+c33NavDesktop.map(n=>c33NavButton(n,true)).join("");nav.setAttribute("aria-label","Main navigation")}
 const g=$("cv-global");if(g)g.setAttribute("aria-pressed",String(!!cvActive));
};
const c33VoiceStatus=cvStatus;cvStatus=function(t){c33VoiceStatus(t);const b=$("cv-global");if(b)b.setAttribute("aria-pressed",String(!!cvActive));};

const c33Groups=[
 ["Plan & organize",["planner","goals","automation","lifeplus","progression","alerts"]],
 ["Assist & connect",["studio","assistant","agents","memory","profile"]],
 ["Money & wellbeing",["money","healthplus","log","insights","growth"]],
 ["Data & settings",["imports","settings"]]
];
const c33Attach=c15Attach;c15Attach=function(){
 c33Attach();if(!S||page!=="more")return;const root=$("main"),search=$("c15-tool-search");if(!root?.querySelectorAll||!search?.addEventListener)return;
 const groups=()=>{for(const section of root.querySelectorAll(".c33-tool-group"))section.hidden=Array.from(section.querySelectorAll("[data-c15-search]")).every(b=>b.hidden)};
 search.addEventListener("input",groups);groups();
};

const c33Assistant=assistant;assistant=function(){
 const content=c33Assistant();
 if(S.chat.length||c15AssistantMode==="tools")return content;
 return content.replace('<p class="muted c15-empty">Ask a question, create a task, or tell Compass something to remember.</p>','<div class="c33-chat-empty"><div class="c33-chat-mark" aria-hidden="true">✧</div><h2>What are we working on?</h2><p class="muted">Start a conversation or use a local command.</p><div class="c33-chat-prompts"><button data-c33="prompt" data-prompt="briefing">Daily briefing <span>↗</span></button><button data-c33="prompt" data-prompt="schedule">My schedule <span>↗</span></button><button data-c33="missions">Delegate a mission <span>↗</span></button></div></div>');
};
function c33TemplateEditor(id){
 const t=c33Templates[id];if(!t||!Object.hasOwn(c33Templates,id))return;
 const st=S;
 form("Use mission template",field("Mission name","title","text",t.title,"required maxlength='100'")+'<div class="c33-template-preview"><strong>Included specialists</strong>'+t.roles.map(role=>'<p>'+esc(c32Kinds[role])+'</p>').join("")+'</div>'+field("Start date","day","date",date(),"required min='"+date()+"'")+field("Time","time","time",c31Clock(),"required")+'<label class="c33-check-label"><input type="checkbox" name="automatic"> Run automatically while Compass is open and unlocked</label><p class="muted">Uses saved local records. No external requests or paid model.</p>',async d=>{
  if(S!==st)return;
  const m=c32Mission(d.get("title"),t.roles,"",String(d.get("day")),String(d.get("time")),d.has("automatic"));
  await c32Change(x=>{if(x.missions.length>=20)throw Error("Mission limit reached");x.missions.push(m);c32Audit(x,"created",m.title+" · template")});
  if(S===st){c32Tab="missions";render();toast("Mission saved. Run or resume from Missions.")}
 });
}
const c33MissionPanel=c32MissionPanel;c32MissionPanel=function(){
 const html=c33MissionPanel();
 const cards=Object.entries(c33Templates).map(([id,t])=>'<button class="c33-template" data-c33="template" data-id="'+id+'"><span class="c33-stat-icon" aria-hidden="true">'+t.icon+'</span><strong>'+esc(t.title)+'</strong><small>'+esc(t.description)+'</small><span class="c33-template-link">Use template ›</span></button>').join("");
 const content='<p class="muted">These workflows use local specialists and require no paid model.</p><div class="c33-template-grid">'+cards+'</div>';
 return c32().missions.length?html+'<details class="c15-disclosure c33-template-fold"><summary>Mission templates</summary><div class="c33-mission-intro">'+content+'</div></details>':'<section class="c33-mission-intro"><h2>Start with a template</h2>'+content+'</section>'+html;
};
const c33TeamPanel=c31Panel;c31Panel=function(){
 const counts=c33Counts();
 return '<div class="c33-agent-top"><div><h1>Agent workspace</h1><p class="muted">Delegate, review and manage your specialists.</p></div><div class="c33-agent-totals"><span><strong>'+counts.missions+'</strong> open missions</span><span><strong>'+counts.reports+'</strong> reports</span></div></div>'+c33TeamPanel().replace('<p class="eyebrow">COMPASS</p>','').replace('<h1>Agents</h1>','<h2>Specialist team</h2>').replace('<h1>Missions</h1>','<h2>Missions</h2>').replace('<h1>Cloud workers</h1>','<h2>Cloud workers</h2>').replace('<h1>Review &amp; controls</h1>','<h2>Review &amp; controls</h2>');
};
document.addEventListener("click",async e=>{
 const b=e.target.closest("[data-c33]");if(!S||!b)return;
 try{switch(b.dataset.c33){
 case "missions":c32Open("missions");break;
 case "review":c32Open("review");break;
 case "template":c33TemplateEditor(b.dataset.id);break;
 case "prompt":if(["briefing","schedule"].includes(b.dataset.prompt))await command(b.dataset.prompt);break;
 }}catch{if(S)toast("Unable to complete this operation. Try again.")}
});

/* Living Gold: local procedural visual companion. No external graphics service. */
(function(){
 let canvas,ctx,menu,button,frame=0,x=0,y=0,tx=0,ty=0,followUntil=0,stopped=false,drag=false,last=0,tap=null,busy=false,epoch=0,swarm=[],previous=0,sprites=[],quality=1,slowFrames=0,graphics='medium';
 const motionQuery=typeof matchMedia==="function"?matchMedia("(prefers-reduced-motion: reduce)"):null;
 const reduced=()=>!!motionQuery?.matches;
 const visible=()=>!document.hidden&&!document.querySelector("dialog[open]");
 function target(el){if(!el||stopped||!visible())return;const r=el.getBoundingClientRect();tx=Math.max(55,Math.min(innerWidth-55,r.left+r.width/2));ty=Math.max(100,Math.min(innerHeight-105,r.top+r.height/2-45));followUntil=performance.now()+1700}
 function draw(t){
 frame=requestAnimationFrame(draw);if(!canvas)return;
 const show=visible();if(canvas.hidden!==(!show||stopped))canvas.hidden=!show||stopped;if(button.hidden!==(!show||!S))button.hidden=!show||!S;if(!show||stopped){menu.hidden=true;return}
 if(t-last<32)return;const elapsed=t-last;last=t;if(elapsed>55)slowFrames++;else slowFrames=Math.max(0,slowFrames-1);if(slowFrames>12){quality=Math.max(.45,quality-.15);slowFrames=0;}
 const w=innerWidth,h=innerHeight,d=.65;
 if(canvas.width!==Math.round(w*d)||canvas.height!==Math.round(h*d)){canvas.width=Math.round(w*d);canvas.height=Math.round(h*d);canvas.style.width=w+"px";canvas.style.height=h+"px"}
 if(!x){x=tx=w-65;y=ty=h*.42}
 if(!drag&&t>followUntil){tx=w*.5+Math.sin(t/2700)*w*.39;ty=h*.48+Math.cos(t/3900)*h*.34}
 if(reduced()){x=tx;y=ty}else{x+=(tx-x)*.065;y+=(ty-y)*.065}
 ctx.setTransform(d,0,0,d,0,0);ctx.clearRect(0,0,w,h);
 const active=!!S&&!!cvActive,phase=reduced()?0:t/1000;
 const attract=!!tap||t<followUntil,rm=reduced(),speed=active?1.7:.55;
 if(!swarm.length)for(let i=0;i<600;i++)swarm.push({seed:Math.random()*Math.PI*2,group:i%5,r:Math.sqrt(Math.random()),size:.5+Math.random()*1.5,drift:i%5===0});
 const count=Math.floor(swarm.length*quality*({low:.25,medium:.5,high:1,off:0}[graphics]));
 if(!count)return;
 const cx=rm?w*.5:x,cy=rm?h*.46:y;
 const radius=Math.min(w,h)*(attract?.13:.30),pulse=1+.07*Math.sin(phase*3);
 ctx.globalCompositeOperation="lighter";
 const glow=ctx.createRadialGradient(cx,cy,0,cx,cy,radius*.42);
 glow.addColorStop(0,active?"rgba(255,210,100,.22)":"rgba(255,180,55,.12)");glow.addColorStop(1,"rgba(180,80,10,0)");
 ctx.fillStyle=glow;ctx.fillRect(cx-radius,cy-radius,radius*2,radius*2);
 for(let i=0;i<count;i++){
 const p=swarm[i],r=p.r*radius*pulse,angle=p.group*Math.PI*2/5+p.r*7+phase*speed*(1.4-p.r)+Math.sin(p.seed)*.22;
 const roaming=p.drift&&!attract&&!rm; const px=roaming?w*(.5+.46*Math.sin(phase*.17+p.seed+p.r*9)):cx+Math.cos(angle)*r,py=roaming?h*(.5+.45*Math.cos(phase*.13+p.seed*2+p.r*5)):cy+Math.sin(angle)*r*.78;
 const alpha=(.18+.55*(1-p.r))*(.7+.3*Math.sin(p.seed+phase*2)**2);
 ctx.globalAlpha=alpha;ctx.fillStyle=i%11===0?"#fff2b0":i%3===0?"#ffc45b":"#b87522";
 const size=p.size*(active?1.4:1);
 ctx.beginPath();ctx.arc(px,py,size,0,Math.PI*2);ctx.fill();
 if(i%4===0&&!rm&&!roaming){ctx.strokeStyle=ctx.fillStyle;ctx.lineWidth=.6;ctx.beginPath();ctx.moveTo(px,py);ctx.lineTo(cx+Math.cos(angle-.065)*r,cy+Math.sin(angle-.065)*r*.78);ctx.stroke()}
 }
 ctx.globalAlpha=1;ctx.globalCompositeOperation="source-over";

 }
 let replay=false;
 async function visualTap(el,point){
 if(!S||!el||!el.isConnected||!visible()||stopped||busy||el.disabled)return false;
 const r=el.getBoundingClientRect();if(!r.width||!r.height)return false;
 busy=true;const token=epoch;target(el);tap={x:point?.x??r.left+r.width/2,y:point?.y??r.top+r.height/2,start:performance.now()};tx=tap.x;ty=tap.y;
 try{await new Promise(resolve=>setTimeout(resolve,reduced()?0:100));if(!S||token!==epoch||stopped||!visible()||!el.isConnected||el.disabled)return false;replay=true;try{el.click()}finally{replay=false}return true}finally{tap=null;busy=false}
 }
 function init(){
 if(typeof requestAnimationFrame!=="function"||typeof document.createElement!=="function")return;
 const app=document.getElementById("app");if(!app||document.getElementById("c60-living"))return;
 canvas=document.createElement("canvas");canvas.id="c60-living";canvas.setAttribute("aria-hidden","true");document.body.append(canvas);ctx=canvas.getContext("2d");if(!ctx){canvas.remove();return}
 button=document.createElement("button");button.id="c60-living-toggle";button.type="button";button.textContent="✧ AI";button.setAttribute("aria-label","Living AI controls");document.body.append(button);
 menu=document.createElement("section");menu.id="c60-living-menu";menu.hidden=true;menu.setAttribute("aria-label","Living AI controls");document.body.append(menu);
 function populate(){menu.replaceChildren();const label=document.createElement("strong");label.textContent="Quantum Vortex";menu.append(label);const sel=document.createElement("select");sel.setAttribute("aria-label","Graphics quality");for(const q of ["low","medium","high","off"]){const o=document.createElement("option");o.value=q;o.textContent="Graphics: "+q;sel.append(o)}sel.value=graphics;sel.onchange=()=>{graphics=sel.value;quality=1};menu.append(sel);for(const [name,fn] of [["Talk",()=>{visualTap(document.querySelector('#nav button[data-page="assistant"]'))}],["Planner",()=>visualTap(document.querySelector('#nav button[data-page="planner"]'))],["Money",()=>visualTap(document.querySelector('#nav button[data-page="money"]'))],["Studio",()=>visualTap(document.querySelector('#nav button[data-page="studio"]'))],["Agents",()=>visualTap(document.querySelector('#nav button[data-page="agents"]'))],[stopped?"Resume motion":"Stop motion",()=>{stopped=!stopped;epoch++;populate()}]]){const b=document.createElement("button");b.type="button";b.textContent=name;b.addEventListener("click",()=>{fn();menu.hidden=true});menu.append(b)}}
 populate();button.addEventListener("click",()=>{menu.hidden=!menu.hidden});
 document.addEventListener("click",e=>{
 if(replay||stopped||!visible()||e.target.closest?.("#c60-living-menu,#c60-living-toggle,input,textarea,select,label"))return;
 const el=e.target.closest?.("button,[role=button],a,summary");
 if(el){
 target(el);
 // Delay only safe in-app navigation and non-submit disclosure controls.
 const safe=!!S&&e.isTrusted&&e.detail>0&&!el.disabled&&!el.closest("form,dialog")&&(el.matches("button[data-page],summary"));
 if(safe&&!busy&&graphics!=='off'){e.preventDefault();e.stopImmediatePropagation();visualTap(el,{x:e.clientX,y:e.clientY});return}
 const r=el.getBoundingClientRect(),effect={x:e.clientX||r.left+r.width/2,y:e.clientY||r.top+r.height/2,start:performance.now()};
 if(!busy){tap=effect;tx=effect.x;ty=effect.y;setTimeout(()=>{if(tap===effect)tap=null},700)}
 }else if(e.clientX||e.clientY){tx=e.clientX;ty=e.clientY;followUntil=performance.now()+1800}
 },true);
 document.addEventListener("pointerdown",e=>{if(!stopped&&visible()&&Math.hypot(e.clientX-x,e.clientY-y)<24&&!e.target.closest("button,input,a,textarea,select")){drag=true;tx=e.clientX;ty=e.clientY}}, {passive:true});
 document.addEventListener("pointermove",e=>{if(drag){tx=e.clientX;ty=e.clientY}}, {passive:true});document.addEventListener("pointerup",()=>{if(drag){drag=false;followUntil=performance.now()+900}},{passive:true});document.addEventListener("pointercancel",()=>{drag=false},{passive:true});
 const root=document.getElementById("main");if(root)new MutationObserver(()=>{if(!stopped&&visible()){const el=root.querySelector("h1,h2");if(el)target(el)}}).observe(root,{childList:true});
 const base=command;
 command=async function(input){
 const raw=String(input||"").trim(),m=raw.match(/^(?:compass[, ]+)?(?:open|show|go to|navigate to) (?:my |the )?(home|dashboard|chat|assistant|calendar|planner|plan|money|finances|budget|tasks|goals|agents|studio|tools|settings|memory|health|reminders)(?: tab| screen| page)?[.!?]*$/i);
 if(m&&S&&!stopped&&visible()){
 const aliases={dashboard:"home",chat:"assistant",calendar:"planner",plan:"planner",finances:"money",budget:"money",tasks:"goals",tools:"more",health:"healthplus",reminders:"automation"};
 const name=m[1].toLowerCase(),dest=aliases[name]||name;
 let el=document.querySelector('#nav button[data-page="'+dest+'"]');
 if(!el||!el.getClientRects().length||!el.getBoundingClientRect().width){const more=document.querySelector('#nav button[data-page="more"]');if(more&&await visualTap(more)){el=Array.from(document.querySelectorAll('#main [data-page]')).find(b=>b.dataset.page===dest)}}
 if(el&&await visualTap(el))return;
 }
 return base(input);
 };
 frame=requestAnimationFrame(draw);
 }
 if(document.readyState==="loading")document.addEventListener("DOMContentLoaded",init,{once:true});else init();
})();

// Only display preferences are saved outside the vault.
const compassWidgets={metrics:"Daily overview",today:"Today's agenda",agents:"Agent workspace",quick:"Quick log",shortcuts:"Life systems"};
const widgetStorage="compass.home.hidden.v1";
function hiddenWidgets(){
 try{
  const names=JSON.parse(localStorage.getItem(widgetStorage)||"[]");
  return new Set(Array.isArray(names)?names.filter(n=>Object.hasOwn(compassWidgets,n)):[]);
 }catch{return new Set()}
}
function widgetMenu(){
 const hidden=hiddenWidgets();
 return '<details class="widget-menu"><summary>Customize home</summary><div>'+
 Object.entries(compassWidgets).map(([name,label])=>'<label><input type="checkbox" data-widget="'+name+'" '+(hidden.has(name)?'':'checked')+'>'+esc(label)+'</label>').join('')+'</div></details>';
}
document.addEventListener("change",e=>{
 const name=e.target.dataset?.widget;
 if(!S||!Object.hasOwn(compassWidgets,name))return;
 const hidden=hiddenWidgets();
 if(e.target.checked)hidden.delete(name);else hidden.add(name);
 try{localStorage.setItem(widgetStorage,JSON.stringify([...hidden]))}
 catch{toast("Display preference unavailable on this device.");e.target.checked=!e.target.checked;return}
 const grid=document.querySelector(".c33-dashboard");
 grid?.classList.toggle("custom-grid",hidden.size>0);
 const section=grid?.querySelector(".c33-"+name);
 if(section)section.hidden=hidden.has(name);
});
