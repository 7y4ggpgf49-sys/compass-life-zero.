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
 function target(el){if(!el||stopped||!visible())return;const r=el.getBoundingClientRect();tx=Math.max(55,Math.min(innerWidth-55,r.left+r.width/2));ty=Math.max(100,Math.min(innerHeight-105,r.top+r.height/2-45));followUntil=performance.now()+2400}
 let speechState=null,speechSeen=null,speechOwner=null,speechMask=null,speechDots=[],speechKey="",speechDrag=false,speechPoint=null;
 function particleSpeech(t,w,h){
 if(!S){speechState=null;speechSeen=null;speechOwner=null;speechDots=[];speechKey="";return false}
 const last=S.chat?.[S.chat.length-1];
 if(speechOwner!==S){speechOwner=S;speechSeen=last;speechState=null}
 if(last!==speechSeen){speechSeen=last;if(last?.role==="compass"&&last.text){const words=String(last.text).trim().split(/\s+/),pages=[];let part="";for(const word of words){if(part.length+word.length>125&&part){pages.push(part);part=""}part+=(part?" ":"")+word}if(part)pages.push(part);speechState={pages,start:t,interval:Math.max(6500,Math.min(12000,Math.ceil(String(last.text).length/Math.max(1,pages.length))*75))};speechKey=""}else speechState=null}
 if(!speechState){if(speechDots.length){const n=Math.min(speechDots.length,swarm.length);for(let i=0;i<n;i++){swarm[i].x=speechDots[i].x;swarm[i].y=speechDots[i].y;swarm[i].vx=0;swarm[i].vy=0}speechDots=[];speechKey=""}return false;}
 const interval=speechState.interval||6500,elapsed=t-speechState.start,index=Math.floor(elapsed/interval);if(index>=speechState.pages.length){speechState=null;return false}
 const bw=Math.min(w-24,340),bh=154,px=Math.max(bw/2+8,Math.min(w-bw/2-8,speechPoint?.x??w/2)),py=Math.max(bh/2+12,Math.min(h-bh/2-12,speechPoint?.y??h*.38));
 const key=index+":"+bw+":"+speechState.pages[index];if(key!==speechKey){
 speechKey=key;speechMask=speechMask||document.createElement("canvas");speechMask.width=Math.round(bw);speechMask.height=bh;const m=speechMask.getContext("2d");if(!m)return false;
 m.fillStyle="#fff";m.font="bold 16px sans-serif";m.textAlign="center";let lines=[],line="";for(const word of speechState.pages[index].split(" ")){if(m.measureText(line+" "+word).width>bw-32&&line){lines.push(line);line=""}line+=(line?" ":"")+word}if(line)lines.push(line);
 lines.forEach((v,i)=>m.fillText(v,bw/2,bh/2-(lines.length-1)*10+i*20));
 const pixels=m.getImageData(0,0,speechMask.width,bh).data,targets=[];for(let yy=0;yy<bh;yy+=2)for(let xx=0;xx<speechMask.width;xx+=2)if(pixels[(yy*speechMask.width+xx)*4+3]>100)targets.push([xx-bw/2,yy-bh/2]);
 for(let i=0;i<180;i++){const a=i*Math.PI*2/180;targets.push([Math.cos(a)*(bw/2-3),Math.sin(a)*(bh/2-3)])}
 speechDots=targets.map(([dx,dy],i)=>({dx,dy,x:speechDots[i]?.x??swarm[i%Math.max(1,swarm.length)]?.x??Math.random()*w,y:speechDots[i]?.y??swarm[i%Math.max(1,swarm.length)]?.y??Math.random()*h}));
 }
 const fade=Math.min(1,(elapsed%interval)/350,(interval-elapsed%interval)/450);ctx.globalCompositeOperation="lighter";for(let i=0;i<speechDots.length;i++){const p=speechDots[i];p.x+=(px+p.dx-p.x)*(reduced()?1:.16);p.y+=(py+p.dy-p.y)*(reduced()?1:.16);ctx.globalAlpha=fade*(.65+.25*Math.sin(i+t*.003)**2);ctx.fillStyle=i%7===0?"#fff5c5":"#e6b65b";ctx.beginPath();ctx.arc(p.x,p.y,.9,0,Math.PI*2);ctx.fill()}ctx.globalAlpha=1;ctx.globalCompositeOperation="source-over";return true
 }
 function draw(t){
 frame=requestAnimationFrame(draw);if(!canvas)return;
 const show=visible();if(canvas.hidden!==(!show||stopped))canvas.hidden=!show||stopped;if(button.hidden!==(!show||!S))button.hidden=!show||!S;if(!show||stopped){menu.hidden=true;return}
 if(t-last<(graphics==="low"?65:32))return;const elapsed=t-last;last=t;if(elapsed>55)slowFrames++;else slowFrames=Math.max(0,slowFrames-1);if(slowFrames>12){quality=Math.max(.45,quality-.15);slowFrames=0;}
 const w=innerWidth,h=innerHeight,d=.65;
 if(canvas.width!==Math.round(w*d)||canvas.height!==Math.round(h*d)){canvas.width=Math.round(w*d);canvas.height=Math.round(h*d);canvas.style.width=w+"px";canvas.style.height=h+"px"}
 if(!x){x=tx=w-65;y=ty=h*.42}
 if(!drag&&t>followUntil){tx=w*.5+Math.sin(t/2700)*w*.39;ty=h*.48+Math.cos(t/3900)*h*.34}
 if(reduced()){x=tx;y=ty}else{x+=(tx-x)*.065;y+=(ty-y)*.065}
 ctx.setTransform(d,0,0,d,0,0);ctx.clearRect(0,0,w,h);
 const active=!!S&&!!cvActive,phase=reduced()?0:t/1000,rm=reduced();
 const attract=!!tap||t<followUntil,dt=Math.min(2,Math.max(.1,(t-(previous||t-32))/16.67));previous=t;
 if(!swarm.length)for(let i=0;i<600;i++)swarm.push({x:Math.random()*w,y:Math.random()*h,vx:0,vy:0,seed:Math.random()*Math.PI*2,group:i%5,r:Math.sqrt(Math.random()),size:.5+Math.random()*1.5});
 const count=Math.floor(swarm.length*quality*({low:.25,medium:.5,high:1,off:0}[graphics]));if(!count)return;
 const cx=tap?.x??tx,cy=tap?.y??ty,radius=Math.min(w,h)*.14;
 ctx.globalCompositeOperation="lighter";
 for(let i=0;i<count;i++){
 const p=swarm[i],r=p.r*radius,angle=p.group*Math.PI*2/5+p.r*7+phase*(cvSpeaking?2.8:active?1.7:1.1);
 const gx=attract?cx+Math.cos(angle)*r:w*(.5+.47*Math.sin(p.seed+phase*.12+p.r*11));
 const gy=attract?cy+Math.sin(angle)*r:h*(.5+.47*Math.cos(p.seed*2+phase*.09+p.r*7));
 if(rm){p.x=gx;p.y=gy}else{
 const force=attract?.095:.008,damp=attract?.72:.92;
 const dx=p.x-cx,dy=p.y-cy,dist=Math.hypot(dx,dy),curl=attract?Math.min(9,dist*.045)*Math.min(1,Math.max(0,(dist-radius)/radius)):0;
 p.vx=(p.vx+((gx-p.x)*force-dy/Math.max(1,dist)*curl)*dt)*Math.pow(damp,dt);
 p.vy=(p.vy+((gy-p.y)*force+dx/Math.max(1,dist)*curl)*dt)*Math.pow(damp,dt);
 p.x=Math.max(2,Math.min(w-2,p.x+p.vx*dt));p.y=Math.max(2,Math.min(h-2,p.y+p.vy*dt))}
 ctx.globalAlpha=(attract?.55:.26)+.25*Math.sin(p.seed+phase*2)**2;ctx.fillStyle=i%11===0?"#fff2b0":i%3===0?"#ffc45b":"#b87522";ctx.beginPath();ctx.arc(p.x,p.y,p.size*(active?1.3:1),0,Math.PI*2);ctx.fill();
 }
 ctx.globalAlpha=1;ctx.globalCompositeOperation="source-over";
 if(graphics!=="off")particleSpeech(t,w,h);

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
 function populate(){menu.replaceChildren();const label=document.createElement("strong");label.textContent="Quantum Vortex";menu.append(label);const sel=document.createElement("select");sel.setAttribute("aria-label","Graphics quality");for(const q of ["low","medium","high","off"]){const o=document.createElement("option");o.value=q;o.textContent="Graphics: "+q;sel.append(o)}sel.value=graphics;sel.onchange=()=>{graphics=sel.value;quality=1};menu.append(sel);for(const [name,fn] of [["Talk",()=>{visualTap(document.querySelector('#nav button[data-page="assistant"]'))}],["Planner",()=>visualTap(document.querySelector('#nav button[data-page="planner"]'))],["Money",()=>visualTap(document.querySelector('#nav button[data-page="money"]'))],["Studio",()=>visualTap(document.querySelector('#nav button[data-page="studio"]'))],["Agents",()=>visualTap(document.querySelector('#nav button[data-page="agents"]'))],["Dismiss speech",()=>{speechState=null;speechDrag=false}],["Hold speech",()=>{if(speechState){speechState.interval=60000;speechState.start=performance.now()}}],[stopped?"Resume motion":"Stop motion",()=>{stopped=!stopped;epoch++;populate()}]]){const b=document.createElement("button");b.type="button";b.textContent=name;b.addEventListener("click",()=>{fn();menu.hidden=true});menu.append(b)}}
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
 document.addEventListener("pointerdown",e=>{if(speechState&&!e.target.closest("button,input,a,textarea,select")&&Math.abs(e.clientX-(speechPoint?.x??innerWidth/2))<Math.min(innerWidth-24,340)/2&&Math.abs(e.clientY-(speechPoint?.y??innerHeight*.38))<77){speechDrag=true;return}if(!stopped&&visible()&&Math.hypot(e.clientX-x,e.clientY-y)<24&&!e.target.closest("button,input,a,textarea,select")){drag=true;tx=e.clientX;ty=e.clientY}}, {passive:true});
 document.addEventListener("pointermove",e=>{if(speechDrag){speechPoint={x:e.clientX,y:e.clientY};return}if(drag){tx=e.clientX;ty=e.clientY}}, {passive:true});document.addEventListener("pointerup",()=>{speechDrag=false;if(drag){drag=false;followUntil=performance.now()+900}},{passive:true});document.addEventListener("pointercancel",()=>{drag=false;speechDrag=false},{passive:true});document.addEventListener("keydown",e=>{if(e.key==="Escape"&&speechState){speechState=null;speechDrag=false}});
 const root=document.getElementById("main");if(root)new MutationObserver(()=>{if(!stopped&&visible()){/* Keep idle particles dispersed on automatic renders. */}}).observe(root,{childList:true});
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


/* v92 idle guided tour: cycles through real navigation pages after three quiet minutes. */
(function(){
 if(typeof document.createElement!=="function"||!document.head)return;
 const IDLE=180000, PAGE_TIME=4200;
 let idle=null,cycle=null,active=false,navigating=false,origin=null,pages=[],position=0,banner=null,style=null;
 const app=()=>document.getElementById("app"),main=()=>document.getElementById("main");
 function current(){return document.querySelector("#nav [data-page].active")?.dataset.page||document.querySelector("#nav [data-page][aria-current='page']")?.dataset.page||page||"home"}
 function getPages(){
  const nav=document.getElementById("nav");
  if(!nav)return [];
  const all=[...nav.querySelectorAll("[data-page]")].map(b=>b.dataset.page).filter(Boolean);
  return [...new Set(all)];
 }
 function go(p){
  navigating=true;setTimeout(()=>{navigating=false},120);
  const nav=document.getElementById("nav");
  const b=[...(nav?.querySelectorAll("[data-page]")||[])].find(x=>x.dataset.page===p);
  if(b)b.click();
  else document.querySelector('#main [data-page="'+CSS.escape(p)+'"]')?.click();
 }
 function showBanner(){
  if(!banner){banner=document.createElement("div");banner.className="v92-tour-banner";banner.setAttribute("role","status");banner.innerHTML='<span>✧ COMPASS TOUR</span><small>Previewing your pages. Touch anywhere to exit.</small><button type="button" aria-label="Exit preview">Exit preview</button>';document.body.append(banner);banner.querySelector("button").addEventListener("click",()=>stop(true))}
  banner.hidden=false;
 }
 function hideBanner(){if(banner)banner.hidden=true}
 function stop(restore){
  if(!active)return;
  active=false;clearInterval(cycle);cycle=null;hideBanner();
  if(restore&&origin)go(origin);
  origin=null;position=0;schedule();
 }
 function start(){
  if(active||!app()||app().hidden||document.hidden||document.querySelector("dialog[open]"))return;
  pages=getPages();if(pages.length<2)return;
  origin=current();position=0;active=true;showBanner();
  go(pages[position]);
  cycle=setInterval(()=>{
   if(!active)return;
   position++;
   if(position>=pages.length){stop(true);return}
   go(pages[position]);
  },PAGE_TIME);
 }
 function schedule(){clearTimeout(idle);if(!active)idle=setTimeout(start,IDLE)}
 function activity(){if(navigating)return;if(active)stop(true);else schedule()}
 function addToggle(){
  if(!document.body||document.getElementById("v92-tour-toggle"))return;
  const b=document.createElement("button");
  b.id="v92-tour-toggle";b.type="button";b.textContent="✧ Preview all pages";
  b.setAttribute("aria-label","Start Compass page preview");
  b.addEventListener("click",e=>{e.stopPropagation();if(active)stop(true);else start()});
  document.body.append(b);
 }
 const observer=typeof MutationObserver==="function"?new MutationObserver(addToggle):null;
 observer?.observe(document.getElementById("app")||document.body,{childList:true,subtree:true});
 addToggle();
 const events=["pointerdown","keydown","touchstart","wheel","click"];
 events.forEach(name=>document.addEventListener(name,e=>{if(e.target?.closest?.("#v92-tour-toggle,.v92-tour-banner"))return;activity()},{passive:true,capture:true}));
 document.addEventListener("visibilitychange",()=>{if(document.hidden)stop(true);else schedule()});
 window.addEventListener("pagehide",()=>stop(false));
 style=document.createElement("style");
 style.textContent="#v92-tour-toggle{position:fixed;z-index:2147483590;left:50%;bottom:calc(env(safe-area-inset-bottom) + 14px);transform:translateX(-50%);display:block;width:min(92vw,430px);margin:0;padding:12px 16px;border:1px solid #a78645;border-radius:14px;background:linear-gradient(135deg,#302414,#17120b);color:#f0d59d;font-weight:700;min-height:48px;box-shadow:0 8px 28px #0009}.v92-tour-banner{position:fixed;z-index:2147483600;left:50%;top:calc(env(safe-area-inset-top) + 10px);transform:translateX(-50%);width:min(92vw,430px);display:flex;align-items:center;gap:10px;padding:10px 12px;border:1px solid #d5b36c;border-radius:16px;background:#15110bF2;color:#f0d59d;box-shadow:0 8px 35px #0009;font:600 12px system-ui}.v92-tour-banner small{font-weight:400;flex:1}.v92-tour-banner button{min-height:36px;border:1px solid #a78645;border-radius:10px;background:#302414;color:#fff0c5;padding:5px 10px}.v92-tour-banner[hidden]{display:none}";
 document.head.append(style);schedule();
})();

/* v80 visual workspace enhancements. Read-only summaries of existing state. */
(function(){
 if(typeof document.createElement!=="function"||!document.head)return;
 const style=document.createElement("style");style.textContent=".v80-visual{margin:12px 0;padding:16px;border:1px solid #665330;border-radius:20px;background:radial-gradient(ellipse at top,#30241488,#101010 70%);color:#f0d59d}.v80-visual h2{font-size:16px;margin-bottom:12px}.v80-orbit{position:relative;width:min(100%,300px);height:270px;margin:auto}.v80-orbit button{position:absolute;transform:translate(-50%,-50%);font-size:11px;max-width:90px;background:#17130d;border-radius:18px;padding:8px}.v80-core{position:absolute;left:50%;top:50%;transform:translate(-50%,-50%);border:1px solid #d5b36c;border-radius:50%;width:70px;height:70px;display:grid;place-items:center;box-shadow:0 0 24px #d5b36c44}.v80-bars{display:grid;gap:8px}.v80-bar{display:grid;grid-template-columns:90px 1fr auto;align-items:center;gap:8px;font-size:12px}.v80-track{height:8px;background:#302a20;border-radius:8px;overflow:hidden}.v80-track i{display:block;height:100%;background:linear-gradient(90deg,#8b6028,#e8c777)}.v80-line{border-left:2px solid #b89450;padding:8px 12px;margin-left:8px}.v80-line small{display:block}.v80-nodes{display:flex;flex-wrap:wrap;gap:8px}.v80-nodes button{border-radius:22px;font-size:12px}.v80-visual svg{width:100%;max-height:220px}.v80-visual details{margin-top:8px}";document.head.append(style);
 const e=v=>esc(String(v??"")),btn=(p,l)=>'<button data-page="'+e(p)+'">'+e(l)+'</button>';
 const bars=rows=>{const max=Math.max(1,...rows.map(r=>Math.abs(Number(r[1])||0)));return '<div class="v80-bars">'+rows.map(([n,v])=>'<div class="v80-bar"><span>'+e(n)+'</span><span class="v80-track"><i style="width:'+Math.min(100,Math.abs(Number(v)||0)/max*100)+'%"></i></span><strong>'+e(v)+'</strong></div>').join("")+'</div>'};
 const orbit=items=>'<div class="v80-orbit"><div class="v80-core">✧</div>'+items.map(([p,l],i)=>{const a=i*Math.PI*2/items.length-Math.PI/2;return '<button data-page="'+e(p)+'" style="left:'+(50+39*Math.cos(a))+'%;top:'+(50+40*Math.sin(a))+'%">'+e(l)+'</button>'}).join("")+'</div>';
 function visual(){
 const root=document.getElementById("main");if(!S||!root||root.querySelector(".v80-visual"))return;
 let title="",html="";const logs=S.logs||[],tasks=S.tasks||[],goals=S.goals||[],day=date(),today=logs.filter(l=>l.date===day);
 const sum=(type,list=today)=>list.filter(l=>l.type===type).reduce((a,l)=>a+(Number(l.amount)||0),0);
 switch(page){
 case "home":title="Life command center";html=orbit([["planner","Planner"],["agents","Agents"],["money","Money"],["healthplus","Health"],["goals","Goals"],["memory","Memory"]])+bars([["Open tasks",tasks.filter(t=>!t.done).length],["Goals",goals.length],["Today's logs",today.length]]);break;
 case "agents":{title="Mission control";const p=S.compass?.agentPlatform?.missions||[];html=bars([["Active",p.filter(m=>m.status!=="complete"&&m.status!=="failed").length],["Complete",p.filter(m=>m.status==="complete").length],["Failed",p.filter(m=>m.status==="failed").length]])+p.slice(-4).map(m=>'<div class="v80-line">'+e(m.title||m.name||"Mission")+'<small>'+e(m.status)+'</small></div>').join("");break}
 case "planner":{title="Today's timeline";const events=(cx().events||[]).filter(v=>v.day===day).sort((a,b)=>String(a.time).localeCompare(String(b.time)));html=events.length?events.map(v=>'<div class="v80-line"><small>'+e(v.time||"Any time")+'</small>'+e(v.title)+'</div>').join(""):"No appointments recorded today.";break}
 case "money":{
 title="Financial intelligence · last 7 days";
 const days=Array.from({length:7},(_,i)=>{const d=new Date();d.setDate(d.getDate()-6+i);return d.getFullYear()+"-"+String(d.getMonth()+1).padStart(2,"0")+"-"+String(d.getDate()).padStart(2,"0")});
 const rows=days.map(d=>{const records=logs.filter(l=>l.date===d);return [d.slice(-5),sum("expense",records),sum("income",records)]});
 const max=Math.max(1,...rows.flatMap(r=>[Math.abs(r[1]),Math.abs(r[2])]));
 html='<div class="v88-chart">'+rows.map(r=>'<div><button type="button" data-v88-day="'+e(r[0])+'" data-v88-expense="'+e(r[1])+'" data-v88-income="'+e(r[2])+'" aria-label="'+e(r[0]+": spending "+r[1]+", income "+r[2])+'"><i style="height:'+Math.max(2,Math.abs(r[1])/max*100)+'px"></i><i style="height:'+Math.max(2,Math.abs(r[2])/max*100)+'px"></i></button><small>'+e(r[0])+'</small></div>').join("")+'</div><p class="v88-detail" aria-live="polite">Select a day to compare spending and income.</p>'+bars([["Spending",rows.reduce((n,r)=>n+r[1],0).toFixed(2)],["Income",rows.reduce((n,r)=>n+r[2],0).toFixed(2)]]);
 break}
 case "healthplus":title="Biometric overview · recorded activity";html='<svg viewBox="0 0 240 180" aria-label="Decorative human silhouette"><g fill="none" stroke="#d5b36c" stroke-width="2"><circle cx="120" cy="25" r="15"/><path d="M105 44 L91 82 L68 115 M135 44 L149 82 L172 115 M105 44 Q120 53 135 44 L140 104 L130 167 M105 44 L100 104 L110 167 M100 104 Q120 114 140 104"/><circle cx="120" cy="72" r="23" stroke-dasharray="3 5"/><circle cx="120" cy="72" r="5"/></g></svg>'+bars([["Water",sum("water")],["Workout logs",today.filter(l=>l.type==="workout").length],["Sleep logs",today.filter(l=>l.type==="sleep").length]])+'<small>Illustration only, not a medical scan.</small>';break;
 case "goals":case "progression":{
 title="Life progression · goal tree";
 html=goals.length?'<div class="v89-tree"><strong>Life goals</strong>'+goals.map(g=>{const target=Number(g.target)||0,progress=Number(g.progress)||0,pct=target>0?Math.round(Math.min(100,Math.max(0,100*progress/target))):0;return '<details class="v89-branch"><summary>'+e(g.title)+' <b>'+pct+'%</b></summary><progress max="100" value="'+pct+'"></progress><p>'+e(progress)+' / '+e(target)+'</p><small>'+e(g.date||"No target date")+'</small></details>'}).join("")+'</div>':"No goals recorded.";break}
 case "memory":{title="Memory constellation";const memories=cx().memories||[],nodes=memories.slice(-12);html='<div class="v84-constellation"><svg viewBox="0 0 300 240" aria-hidden="true"><circle cx="150" cy="120" r="75" fill="none" stroke="#a78645" stroke-dasharray="2 6"/>'+nodes.map((m,i)=>{const a=i*2*Math.PI/Math.max(1,nodes.length)-Math.PI/2;return '<line x1="150" y1="120" x2="'+(150+105*Math.cos(a))+'" y2="'+(120+86*Math.sin(a))+'" stroke="#a78645" stroke-opacity=".5"/>'}).join("")+'</svg><div class="v84-memory-core">✧</div>'+nodes.map((m,i)=>{const a=i*2*Math.PI/Math.max(1,nodes.length)-Math.PI/2;return '<button type="button" aria-label="'+e(m.title||"Memory")+'" data-v80-memory="'+e(m.id)+'" style="left:'+(50+35*Math.cos(a))+'%;top:'+(50+36*Math.sin(a))+'%">'+(i+1)+'</button>'}).join("")+'</div><div class="v80-nodes">'+nodes.map((m,i)=>'<button type="button" data-v80-memory="'+e(m.id)+'">'+(i+1)+' · '+e(String(m.title||"Memory").slice(0,45))+'</button>').join("")+'</div><p>'+e(memories.length)+' saved memories</p><p class="v80-memory-detail" aria-live="polite"></p>';break}
 case "studio":title="Creative command center";html=orbit([["assistant","AI"],["memory","Knowledge"],["agents","Agents"],["planner","Plan"],["lifeplus","Projects"]]);break;
 case "more":title="Orbital navigation";html=orbit([["assistant","AI"],["planner","Plan"],["money","Money"],["healthplus","Health"],["studio","Studio"],["settings","System"]]);break;
 case "profile":case "lifeplus":title="Life overview";html=orbit([["goals","Goals"],["money","Finances"],["healthplus","Health"],["planner","Routine"],["memory","Memory"],["growth","Values"]]);break;
 case "settings":title="System diagnostics";html='<div class="v80-line">Network: '+(navigator.onLine?"Online":"Offline")+'</div><div class="v80-line">Vault: unlocked</div><div class="v80-line">Voice: '+(cvActive?"Active":"Inactive")+'</div><div class="v80-line">Service worker: '+(navigator.serviceWorker?.controller?"Controlling page":"Not controlling page")+'</div>';break;
 default:return;
 }
 const shortcuts={home:[["planner","Today"],["goals","Priorities"]],agents:[["automation","Automations"],["assistant","AI chat"]],planner:[["goals","Tasks"],["automation","Reminders"]],money:[["insights","Reports"],["goals","Targets"]],healthplus:[["log","Daily log"],["insights","Trends"]],goals:[["progression","Achievements"],["planner","Schedule"]],progression:[["goals","Goals"]],memory:[["assistant","Ask Compass"],["profile","Profile"]],studio:[["assistant","Create with AI"],["lifeplus","Projects"]],more:[["settings","Settings"]],profile:[["lifeplus","Life management"],["goals","Goals"]],lifeplus:[["profile","Profile"]],settings:[["imports","Backups"],["alerts","Alerts"]]};
 const links=shortcuts[page]||[];html+='<div class="v82-shortcuts">'+links.map(([p,l])=>btn(p,l)).join("")+'</div>';
 const panel=document.createElement("section");panel.className="v80-visual";panel.innerHTML='<h2>'+e(title)+'</h2>'+html;const heading=root.querySelector("h1");const host=heading?.closest(".c33-hero");if(host&&host.parentElement===root)host.after(panel);else if(heading&&heading.parentElement===root)heading.after(panel);else if(heading){let block=heading;while(block.parentElement&&block.parentElement!==root)block=block.parentElement;block.after(panel)}else root.prepend(panel);
 panel.addEventListener("click",ev=>{const dayButton=ev.target.closest("[data-v88-day]");if(dayButton){const out=panel.querySelector(".v88-detail");if(out)out.textContent=dayButton.dataset.v88Day+" · Spending $"+Number(dayButton.dataset.v88Expense).toFixed(2)+" · Income $"+Number(dayButton.dataset.v88Income).toFixed(2);return}const b=ev.target.closest("[data-v80-memory]");if(!b||!S)return;const m=(cx().memories||[]).find(v=>String(v.id)===b.dataset.v80Memory);const out=panel.querySelector(".v80-memory-detail");if(out)out.textContent=m?.text||""});
 }
 const base=render;render=function(){const result=base.apply(this,arguments);try{visual()}catch(err){console.warn("Visual workspace",err)}return result};
 if(S)try{visual()}catch{}
})();
