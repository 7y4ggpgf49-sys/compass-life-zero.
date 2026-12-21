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
 '<div class="c33-dashboard">'+
 '<section class="card c33-hero"><div class="c33-hero-content"><div class="c33-live"><span class="c33-dot '+(c8Flags?.chat?'connected':'')+'"></span>'+esc(model)+'</div><h2>COMMAND CENTER</h2><p>Personal intelligence system</p><div class="c33-hero-actions"><button class="primary" data-page="assistant">Open chat <span aria-hidden="true">↗</span></button><button data-page="agents">Agent team <span aria-hidden="true">›</span></button></div></div><div class="c33-compass" aria-hidden="true"><div class="c33-ring c33-ring-outer"></div><div class="c33-ring c33-ring-inner"></div><div class="c33-cross"></div><div class="c33-needle"></div><div class="c33-core"></div><span class="c60-n">N</span><span class="c60-e">E</span><span class="c60-s">S</span><span class="c60-w">W</span></div><div class="c60-wave" aria-hidden="true"><i style="--i:0"></i><i style="--i:1"></i><i style="--i:2"></i><i style="--i:3"></i><i style="--i:4"></i><i style="--i:5"></i><i style="--i:6"></i><i style="--i:7"></i><i style="--i:8"></i><i style="--i:9"></i><i style="--i:10"></i><i style="--i:11"></i><i style="--i:12"></i><i style="--i:13"></i><i style="--i:14"></i><i style="--i:15"></i><i style="--i:16"></i><i style="--i:17"></i><i style="--i:18"></i></div><div class="c33-hero-voice">'+c15VoiceBar()+'</div></section>'+
 '<section class="c33-metrics" aria-label="Daily overview">'+c33Stat("money","$","Safe spend",f.safe===null?"Not set":money(f.safe),"Recorded estimate")+c33Stat("goals","✓","Open tasks",counts.due,counts.overdue?counts.overdue+" overdue":"Due today or earlier")+c33Stat("healthplus","◉","Water",water+" / "+waterTarget+" oz","Today",waterTarget?water/waterTarget*100:0)+c33Stat("healthplus","+","Protein",protein+" / "+proteinTarget+" g","Logged today",proteinTarget?protein/proteinTarget*100:0)+'</section>'+
 '<section class="card c33-today"><div class="row c33-section-heading"><div><h2>Today</h2><small>'+tasks.length+' due tasks · '+events.length+' events</small></div><button class="small" data-act="task">+ Task</button></div>'+
 (tasks.length?'<div class="c33-subhead">Priorities</div>'+tasks.slice(0,4).map(t=>'<div class="list row c33-task"><input class="check" type="checkbox" data-task="'+esc(t.id)+'" aria-label="Complete '+esc(t.title)+'"><div class="c15-grow"><strong>'+esc(t.title)+'</strong><small>'+esc(t.date<day?"Overdue":"Due today")+'</small></div></div>').join(""):'<div class="c33-empty"><span aria-hidden="true">✓</span><div><strong>No due tasks</strong><small>Plan the next thing you want to finish.</small></div></div>')+
 (events.length?'<div class="c33-subhead">Schedule</div>'+events.slice(0,3).map(e=>'<div class="list row c33-event"><span>'+esc(e.time)+'</span><strong class="c15-grow">'+esc(e.title)+'</strong></div>').join(""):'<p class="muted c33-quiet">No events scheduled today.</p>')+'<div class="c33-link-row"><button data-page="planner" class="small">View schedule</button><button data-page="goals" class="small">All tasks</button></div></section>'+
 '<section class="card c33-agents"><div class="row c33-section-heading"><div><h2>Agent workspace</h2><small>'+esc(available?"Private server available":"Local workers available")+'</small></div><button class="small" data-page="agents">Open <span aria-hidden="true">›</span></button></div><div class="c33-agent-grid">'+c33Stat("agents","↗","Open missions",counts.missions,counts.failed?counts.failed+" need retry":"Pending work")+c33Stat("agents","▤","Reports",counts.reports,counts.jobs+" active jobs")+'</div><div class="c33-link-row"><button class="primary" data-c33="missions">Missions</button><button data-c33="review">Priority review'+(priority?' · Ready':'')+'</button></div></section>'+
 '<section class="card c33-quick"><div class="row c33-section-heading"><div><h2>Quick log</h2><small>Update your daily records</small></div><button class="small" data-page="log">History</button></div>'+quick(["water","meal","expense","workout","sleep","mood"])+'</section>'+
 '<section class="card c33-shortcuts"><h2>Life systems</h2><div class="c15-shortcuts">'+c15Button("planner","Planner","◷")+c15Button("goals","Tasks","✓")+c15Button("automation","Reminders","!")+c15Button("memory","Memory","▤")+'</div>'+(activeReminders?'<button class="c15-wide" data-page="automation">'+activeReminders+' active reminders</button>':'')+(c11Draft?.actions?.length?'<button class="c15-wide primary" data-page="assistant">Review pending actions</button>':'')+'<div class="c33-link-row"><button class="small" data-c11="review">Accountability</button><button class="small" data-c15="fullHome">Expanded dashboard</button></div></section></div>';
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
more=function(){
 const entries=c15SearchEntries(),normal=entries.filter(v=>!v.module&&!v.section),direct=entries.filter(v=>v.section),logs=entries.filter(v=>v.module);
 const card=(label,items)=>'<section class="c33-tool-group"><h2>'+esc(label)+'</h2><div class="c15-tool-list">'+items.map(c15EntryButton).join("")+'</div></section>';
 const known=new Set(c33Groups.flatMap(g=>g[1]));
 return '<div class="c33-page-heading"><h1>Tools</h1><p class="muted">Find a part of your life system.</p></div><label class="c15-search-label c33-search">Search tools<input type="search" id="c15-tool-search" placeholder="Try email, banking, fitness…" autocomplete="off"></label><div id="c15-tool-empty" hidden class="muted">No matching tools.</div><div id="c15-tool-list">'+c33Groups.map(([name,keys])=>card(name,normal.filter(v=>keys.includes(v.key)))).join("")+card("Quick connections",direct)+(normal.some(v=>!known.has(v.key))?card("Other tools",normal.filter(v=>!known.has(v.key))):"")+'</div><details class="c15-disclosure" id="c15-modules" data-c15-disclosure="modules"><summary>All personal logs · '+logs.length+'</summary><div class="c15-tool-list">'+logs.map(c15EntryButton).join("")+'</div></details>';
};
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
 let canvas,ctx,menu,button,frame=0,x=0,y=0,tx=0,ty=0,followUntil=0,stopped=false,drag=false,last=0,tap=null,busy=false,epoch=0,swarm=[],previous=0,sprites=[],quality=1,slowFrames=0;
 const motionQuery=typeof matchMedia==="function"?matchMedia("(prefers-reduced-motion: reduce)"):null;
 const reduced=()=>!!motionQuery?.matches;
 const visible=()=>!document.hidden&&!document.querySelector("dialog[open]");
 function target(el){if(!el||stopped||!visible())return;const r=el.getBoundingClientRect();tx=Math.max(55,Math.min(innerWidth-55,r.left+r.width/2));ty=Math.max(100,Math.min(innerHeight-105,r.top+r.height/2-45));followUntil=performance.now()+1700}
 let gpu=null,program=null,uniforms=null,lastDraw=0,buf=null;
 const drops=new Float32Array(36*4);
 function initGPU(){try{
 const gl=canvas.getContext("webgl",{alpha:true,antialias:false,premultipliedAlpha:false});if(!gl)return false;
 const shader=(type,src)=>{const sh=gl.createShader(type);gl.shaderSource(sh,src);gl.compileShader(sh);if(!gl.getShaderParameter(sh,gl.COMPILE_STATUS))throw Error(gl.getShaderInfoLog(sh));return sh};
 const vs=shader(gl.VERTEX_SHADER,"attribute vec2 pos;void main(){gl_Position=vec4(pos,0.,1.);}");
 const fs=shader(gl.FRAGMENT_SHADER,`precision highp float;
 uniform vec2 res;uniform vec4 drops[36];
 void main(){vec2 p=vec2(gl_FragCoord.x,res.y-gl_FragCoord.y);float f=0.;vec2 g=vec2(0.);
 for(int i=0;i<36;i++){vec4 s=drops[i];vec2 d=(p-s.xy)/s.z;float q=dot(d,d);if(q<4.){float a=1.-q*.25;float v=a*a*a*s.w;f+=v;g-=d*(1.5*a*a*s.w/s.z);}}
 float mask=smoothstep(.89,1.02,f);if(mask<.005){gl_FragColor=vec4(0.);return;}
 vec3 n=normalize(vec3(-g*28.,sqrt(max(.025,f-.85))*.65));vec3 r=reflect(vec3(0.,0.,-1.),n);
 float sky=smoothstep(-.15,.45,r.y);float panel=exp(-pow((r.x+.35)*4.,2.))*smoothstep(-.8,-.2,r.y);float strip=exp(-pow((r.y+.42+.18*r.x)*13.,2.));float strip2=exp(-pow((r.x-.62+.2*r.y)*9.,2.));
 vec3 metal=vec3(.10,.065,.038)+sky*vec3(.38,.29,.18)+panel*vec3(.85,.79,.68)+strip*vec3(1.,.94,.82)+strip2*vec3(.8,.68,.49);
 metal+=pow(1.-abs(n.z),3.)*vec3(.32,.22,.12);gl_FragColor=vec4(metal,mask);
 }`);
 program=gl.createProgram();gl.attachShader(program,vs);gl.attachShader(program,fs);gl.linkProgram(program);if(!gl.getProgramParameter(program,gl.LINK_STATUS))throw Error(gl.getProgramInfoLog(program));gl.useProgram(program);buf=gl.createBuffer();gl.bindBuffer(gl.ARRAY_BUFFER,buf);gl.bufferData(gl.ARRAY_BUFFER,new Float32Array([-1,-1,1,-1,-1,1,1,1]),gl.STATIC_DRAW);const loc=gl.getAttribLocation(program,"pos");gl.enableVertexAttribArray(loc);gl.vertexAttribPointer(loc,2,gl.FLOAT,false,0,0);uniforms={res:gl.getUniformLocation(program,"res"),drops:gl.getUniformLocation(program,"drops[0]")};gpu=gl;return true;
 }catch(e){return false}}
 function draw(t){frame=requestAnimationFrame(draw);if(!canvas)return;const show=visible();if(canvas.hidden!==(!show||stopped))canvas.hidden=!show||stopped;if(button.hidden!==(!show||!S))button.hidden=!show||!S;if(!show||stopped){menu.hidden=true;return}if(t-lastDraw<40)return;lastDraw=t;
 const w=innerWidth,h=innerHeight,d=.85,W=Math.round(w*d),H=Math.round(h*d);if(canvas.width!==W||canvas.height!==H){canvas.width=W;canvas.height=H;canvas.style.width=w+"px";canvas.style.height=h+"px"}
 const p=reduced()?0:t/1000,active=!!tap||t<followUntil,scale=Math.min(w,h),gx=active?(tap?tap.x:tx):w*(.5+.22*Math.sin(p*.23)),gy=active?(tap?tap.y:ty):h*(.5+.25*Math.cos(p*.19));if(!x){x=gx;y=gy}x+=(gx-x)*(active?.35:.07);y+=(gy-y)*(active?.35:.07);
 for(let i=0;i<36;i++){let px,py,r,weight;const a=i*2.39996;
 if(i<24){const branch=Math.floor(i/6),u=(i%6)/5,theta=branch*Math.PI/2+p*.34+Math.sin(p*.7+branch)*.6;const len=scale*(active?.09:.24);const bend=Math.sin(u*5+p*1.2+branch)*len*.32;px=x+Math.cos(theta)*u*len-Math.sin(theta)*bend;py=y+Math.sin(theta)*u*len+Math.cos(theta)*bend;r=scale*(.032+.035*Math.sin(Math.PI*(.15+.8*u)))*(1+.16*Math.sin(p*2+i));weight=1.65}
 else {const dist=scale*(active?.045:.13+.09*Math.sin(p*.5+a));px=x+Math.cos(a+p*.42)*dist;py=y+Math.sin(a+p*.42)*dist;r=scale*(.008+.009*(.5+.5*Math.sin(a+p)));weight=1.5}
 drops.set([px*d,py*d,Math.max(2,r*d),weight],i*4)}
 if(gpu&&!gpu.isContextLost()){gpu.viewport(0,0,W,H);gpu.useProgram(program);gpu.uniform2f(uniforms.res,W,H);gpu.uniform4fv(uniforms.drops,drops);gpu.drawArrays(gpu.TRIANGLE_STRIP,0,4)}
 else if(ctx){ctx.setTransform(d,0,0,d,0,0);ctx.clearRect(0,0,w,h);for(let i=0;i<36;i++){const px=drops[i*4]/d,py=drops[i*4+1]/d,r=drops[i*4+2]/d*.65;const g=ctx.createRadialGradient(px-r*.4,py-r*.4,0,px,py,r);g.addColorStop(0,"#f8efdf");g.addColorStop(.35,"#b9a080");g.addColorStop(.75,"#58422d");g.addColorStop(1,"#25190e");ctx.fillStyle=g;ctx.beginPath();ctx.arc(px,py,r,0,Math.PI*2);ctx.fill()}}
 }

 let replay=false;
 async function visualTap(el,point){
 if(!S||!el||!el.isConnected||!visible()||stopped||busy||el.disabled)return false;
 const r=el.getBoundingClientRect();if(!r.width||!r.height)return false;
 busy=true;const token=epoch;target(el);tap={x:point?.x??r.left+r.width/2,y:point?.y??r.top+r.height/2,start:performance.now()};tx=tap.x;ty=tap.y;
 try{await new Promise(resolve=>setTimeout(resolve,reduced()?0:260));if(!S||token!==epoch||stopped||!visible()||!el.isConnected||el.disabled)return false;replay=true;try{el.click()}finally{replay=false}return true}finally{tap=null;busy=false}
 }
 function init(){
 if(typeof requestAnimationFrame!=="function"||typeof document.createElement!=="function")return;
 const app=document.getElementById("app");if(!app||document.getElementById("c60-living"))return;
 canvas=document.createElement("canvas");canvas.id="c60-living";canvas.setAttribute("aria-hidden","true");document.body.append(canvas);if(!initGPU()){const replacement=canvas.cloneNode(false);canvas.replaceWith(replacement);canvas=replacement;ctx=canvas.getContext("2d");if(!ctx){canvas.remove();return}}
 button=document.createElement("button");button.id="c60-living-toggle";button.type="button";button.textContent="✧ AI";button.setAttribute("aria-label","Living AI controls");document.body.append(button);
 menu=document.createElement("section");menu.id="c60-living-menu";menu.hidden=true;menu.setAttribute("aria-label","Living AI controls");document.body.append(menu);
 function populate(){menu.replaceChildren();const label=document.createElement("strong");label.textContent="Living Gold";menu.append(label);for(const [name,fn] of [["Talk",()=>{visualTap(document.querySelector('#nav button[data-page="assistant"]'))}],["Planner",()=>visualTap(document.querySelector('#nav button[data-page="planner"]'))],["Money",()=>visualTap(document.querySelector('#nav button[data-page="money"]'))],["Studio",()=>visualTap(document.querySelector('#nav button[data-page="studio"]'))],["Agents",()=>visualTap(document.querySelector('#nav button[data-page="agents"]'))],[stopped?"Resume motion":"Stop motion",()=>{stopped=!stopped;epoch++;populate()}]]){const b=document.createElement("button");b.type="button";b.textContent=name;b.addEventListener("click",()=>{fn();menu.hidden=true});menu.append(b)}}
 populate();button.addEventListener("click",()=>{menu.hidden=!menu.hidden});
 document.addEventListener("click",e=>{
 if(replay||stopped||!visible()||e.target.closest?.("#c60-living-menu,#c60-living-toggle,input,textarea,select,label"))return;
 const el=e.target.closest?.("button,[role=button],a,summary");
 if(el){
 target(el);
 // Delay only safe in-app navigation and non-submit disclosure controls.
 const safe=!!S&&e.isTrusted&&e.detail>0&&!el.disabled&&!el.closest("form,dialog")&&(el.matches("button[data-page],summary"));
 if(safe&&!busy){e.preventDefault();e.stopImmediatePropagation();visualTap(el,{x:e.clientX,y:e.clientY});return}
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
