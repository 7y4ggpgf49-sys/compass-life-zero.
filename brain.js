/* Compass Phase 5: local-first command center and accountable planning. */
const c21Version="1.4";
let c21Busy=false;
function c21(){const x=cx().brain??={};x.activity??=[];x.lastPlan??=null;x.routinePeriods??={};x.analyticsType??="water";x.financeAlerts??=false;x.alertDay??="";return x}
function c21Parse(raw,now=new Date()){
 const t=c18Text(raw),low=t.toLowerCase();let m;
 if(!t||cmSensitive(t)||/\b(?:don't|do not|never|cancel|delete|remove|instead of)\b/i.test(t))return null;
 if(/^(?:open|show)(?: me)?(?: my| the)? (?:command center|command centre|agent activity)$/.test(low))return {tool:"center"};
 if(/^(?:how am i doing|show my goal progress|review my goals|goal progress)$/.test(low))return {tool:"goals"};
 if(/^(?:check my budget|financial review|money check|review my finances)$/.test(low))return {tool:"money"};
 if((m=t.match(/^(?:find|search)(?: my)? (?:conversation|chat history|past conversations) (?:for|about) (.+)$/i)))return {tool:"history",query:m[1].slice(0,180)};
 if((m=t.match(/^(?:create|add|draft) (?:these )?tasks (?:for )?(today|tomorrow|\d{4}-\d{2}-\d{2})\s*:\s*(.+)$/is))){
  const day=c18Date(m[1].toLowerCase(),now);if(!day)return {tool:"clarify",message:"Choose a valid future task date."};
  const titles=m[2].split(/[;\n]/).map(v=>v.trim()).filter(Boolean);
  return titles.length>=1&&titles.length<=5&&titles.every(v=>v.length<=140&&!cmSensitive(v))?{tool:"tasks",day,titles}:{tool:"clarify",message:"Use one to five task titles, separated by semicolons."};
 }
 if((m=t.match(/^(?:plan|schedule|organize|organise) (?:my day (?:for )?)?(today|tomorrow|\d{4}-\d{2}-\d{2}) (?:with|including)\s+(.+)$/i))){
  const day=c18Date(m[1].toLowerCase(),now),titles=m[2].split(/\s+(?:and|then)\s+|[,;]+/i).map(v=>v.trim()).filter(Boolean);
  if(!day||!titles.length||titles.length>5||titles.some(v=>v.length>140||cmSensitive(v)||/\b(?:at|before|after|until|from|between|for \d+|without|except|not)\b|\d{1,2}:\d{2}/i.test(v)))return {tool:"clarify",message:"Use simple activity names without times, such as 'Plan tomorrow with gym and studying'. For fixed times use Planner."};
  return {tool:"activities",day,titles};
 }
 if((m=low.match(/^(?:same plan|repeat (?:that|the) plan|same activities) (?:for )?(today|tomorrow|\d{4}-\d{2}-\d{2})$/))&&c18Date(m[1],now))return {tool:"repeat",day:c18Date(m[1],now)};
 return null;
}
function c21ActivityPlan(day,titles,now=new Date()){
 const o=c16(),minutes=[15,30,45,60].includes(o.block)?o.block:30;
 if(!c18Date(day,now)||!titles.length||titles.length>5||!c7Time(o.planStart)||!c7Time(o.planEnd))throw Error("Invalid plan");
 const low=Math.max(c7Minutes(o.planStart),day===date(now)?Math.ceil((now.getHours()*60+now.getMinutes()+5)/15)*15:0);
 if(low>=c7Minutes(o.planEnd))throw Error("No remaining time in planning window");
 const busy=[...c16BusyEvents(cx().events,c9Calendar?.events,day),...c18ExtraBusy(day,c18().rules)];
 for(const r of cx().routines)if(c7Time(r.time)&&!r.days.includes(day))busy.push({day,time:r.time,minutes});
 const actions=[];for(const title of titles){const time=c7Slots(busy,day,c7Clock(low),o.planEnd,minutes,1)[0];if(!time)throw Error("Not enough free time for every requested activity. No partial plan prepared.");const a=c11Action({type:"event",title,date:day,time,minutes},date(now));actions.push(a);busy.push({day,time,minutes})}
 c16Preflight(actions);return actions;
}
function c21Record(tool,status,count=0){const x=c21();x.activity=[...x.activity,{id:uid(),at:new Date().toISOString(),tool,status,count}].slice(-60)}
async function c21Draft(raw,actions,tool,day,titles=null){
 if(c21Busy||c11Sending||c13Busy||c18Running)throw Error("Finish the current action first");
 if(!actions.length||actions.length>5)throw Error("Invalid action count");
 c16Preflight(actions);
 if(c11Draft?.actions?.length&&!confirm("Replace the existing unapproved draft?"))return false;
 const st=S,x=c21(),old={draft:c11Draft,pending:c11().pending,activity:x.activity,lastPlan:x.lastPlan,page,mode:c15AssistantMode};
 c21Busy=true;
 try{c11Draft={actions};c11().pending=actions;if(titles)x.lastPlan={day,titles:titles.slice(),at:new Date().toISOString()};c21Record(tool,"draft",actions.length);page="assistant";c15AssistantMode="chat";await c18Reply(raw,"Prepared "+actions.length+" "+(tool==="tasks"?"task":"time-block")+" proposals for "+day+". "+(titles?"Each activity uses your configured planning duration. ":"")+"Review and approve before saving.",tool,day);return true}
 catch(err){if(S===st){c11Draft=old.draft;c11().pending=old.pending;x.activity=old.activity;x.lastPlan=old.lastPlan;page=old.page;c15AssistantMode=old.mode;render()}throw err}
 finally{c21Busy=false}
}
function c21History(q,rows=S.chat){const terms=c16Words(q);if(!terms.length)return [];return rows.filter(r=>r.role==="you"&&typeof r.text==="string"&&!cmSensitive(r.text)&&!/^find (?:my )?(?:conversation|chat history)|^search (?:my )?(?:conversation|chat history)/i.test(r.text)).slice(-500).map((r,i)=>({text:r.text,score:terms.filter(t=>c16Words(r.text).includes(t)).length,i})).filter(r=>r.score===terms.length).sort((a,b)=>b.i-a.i).slice(0,5)}
function c21GoalStats(){const g=S.goals.filter(v=>Number.isFinite(v.target)&&v.target>0&&Number.isFinite(v.progress));return {total:g.length,complete:g.filter(v=>v.progress>=v.target).length,overdue:g.filter(v=>validDay(v.date)&&v.date<date()&&v.progress<v.target).length,open:S.tasks.filter(t=>!t.done&&t.date<=date()).length,missions:c19().missions.filter(m=>c19MissionProgress(m).status!=="complete").length}}
function c21GoalText(){const g=c21GoalStats();return "Recorded progress: "+g.complete+"/"+g.total+" goals complete; "+g.overdue+" overdue goals; "+g.open+" open tasks due today or earlier; "+g.missions+" open missions. Goal progress reflects your recorded values."}
function c21MoneyText(){const f=finance(),p=cfProjected();if(f.balance===null)return "Set your opening balance and payday to calculate cash flow. No bank balance was fetched.";return "Recorded balance: "+money(f.balance)+". "+(p.ready?"Projected shortfall before payday: "+money(p.shortfall)+". Estimated discretionary spending today: "+money(f.safe)+".":"Set a future payday for a spending estimate.")+" Based on your local records; check pending bills and transactions."}
function c21Series(type,days=7,today=date()){if(!["water","meal","sleep","workout","expense","income","learning","smoke"].includes(type)||!Number.isInteger(days)||days<1||days>30)throw Error("Unsupported analytics");return Array.from({length:days},(_,i)=>{const day=c7DayOffset(today,i-days+1),rows=S.logs.filter(l=>l.type===type&&l.date===day&&Number.isFinite(l.amount));return {day,count:rows.length,value:rows.length?rows.reduce((n,r)=>n+r.amount,0):null}})}
function c21Chart(type){const rows=c21Series(type),max=Math.max(1,...rows.map(r=>Math.abs(r.value??0)));return '<div role="img" aria-label="'+esc("Seven-day recorded "+modules[type][0])+'">'+rows.map(r=>'<div class="list"><div class="row"><small>'+esc(r.day.slice(5))+'</small><span>'+esc(r.value===null?"No entry":Number(r.value.toFixed(2))+" "+modules[type][2])+'</span></div><div class="bar"><i style="width:'+Math.min(100,Math.abs(r.value??0)/max*100)+'%"></i></div></div>').join("")+'</div>'}
function c21RoutineRows(period){return cx().routines.filter(r=>c21().routinePeriods[r.id]===period)}
function c21RoutineText(period){const rows=c21RoutineRows(period),day=date();return rows.length?"Your "+period+" routine: "+rows.map(r=>r.title+" ("+(r.days.includes(day)?"complete":"open")+")").join("; ")+".":"No "+period+" routine assigned. Open Command center to assign existing routines."}
function c21Panel(){const x=c21(),g=c21GoalStats();return '<div class="card"><h2>Command center</h2><p>Local agent · '+esc(c21Version)+' · '+esc(c8Conn?(c8Flags?.chatProvider||"Connected"):"Offline")+'</p><div class="grid">'+metric("Due tasks",g.open,"Today or overdue")+metric("Goals",g.complete+"/"+g.total,"Completed")+metric("Missions",g.missions,"Open")+metric("Agent queue",c18().queue.filter(j=>j.status==="ready").length,"Ready to review")+'</div><button data-c19="mission">New mission</button> <button data-c15-jump="automation" data-c15-section="Agent task queue">Queue</button><p><small>Local tasks and plans work without Groq. Proposals still require approval.</small></p><details><summary>Recent agent activity</summary>'+cxList(x.activity.slice(-8).reverse(),r=>'<div class="list"><strong>'+esc(r.tool+" · "+r.status)+'</strong><p>'+esc(r.at.slice(0,16).replace("T"," ")+" UTC · "+r.count+" proposals")+'</p></div>','No local activity recorded.')+'</details><details><summary>Goal and budget review</summary><p>'+esc(c21GoalText())+'</p><p>'+esc(c21MoneyText())+'</p><button data-c21="alerts">'+(x.financeAlerts?"Disable":"Enable")+' local shortfall prompts</button></details><details><summary>Morning &amp; evening routines</summary><button data-c21="assign">Assign routine period</button><p>'+esc(c21RoutineText("morning"))+'</p><p>'+esc(c21RoutineText("evening"))+'</p><button data-page="planner">Open routines</button></details></div>'}
function c21AnalyticsPanel(){const x=c21(),type=Object.hasOwn(modules,x.analyticsType)&&["water","meal","sleep","workout","expense","income","learning","smoke"].includes(x.analyticsType)?x.analyticsType:"water";return '<div class="card"><h2>Seven-day analytics</h2><label>Metric<select id="c21-metric">'+["water","meal","sleep","workout","expense","income","learning","smoke"].map(t=>'<option value="'+t+'" '+(t===type?"selected":"")+'>'+esc(modules[t][0])+'</option>').join("")+'</select></label>'+c21Chart(type)+'<small>Missing entries are not treated as zero. Values are sums of recorded entries, not independent measurements.</small></div>'}
const c21Assistant=c15AssistantTools;c15AssistantTools=function(){return c21Panel()+c21Assistant()};
const c21Insights=insights;insights=function(){return c21AnalyticsPanel()+c21Insights()};
c15Direct.unshift(["assistant","Command center","agent activity goals routine financial review","✧","Command center"],["insights","Seven-day analytics","daily tracked metrics charts","▥","Seven-day analytics"]);
const c21Command=command;command=async function(input){
 if(!S)return;const raw=String(input).trim();if(cmSensitive(raw))return c21Command(input);const a=c21Parse(raw);
 if(!a){if(/^(?:show|review)(?: my)? (morning|evening) routine[.!?]?$/i.test(raw))return c18Reply(raw,c21RoutineText(/evening/i.test(raw)?"evening":"morning"),"routine");return c21Command(input)}
 try{
  switch(a.tool){
   case "center":return c15OpenSection("assistant","Command center");
   case "goals":return await c18Reply(raw,c21GoalText(),"goals");
   case "money":return await c18Reply(raw,c21MoneyText(),"money");
   case "history":{const rows=c21History(a.query);return await c18Reply(raw,rows.length?"Matching saved user messages:\n"+rows.map(r=>r.text.slice(0,250)).join("\n\n"):"No matching saved user messages.","history")}
   case "clarify":return await c18Reply(raw,a.message,"clarify");
   case "tasks":return await c21Draft(raw,a.titles.map(title=>c11Action({type:"task",title,date:a.day},date())),"tasks",a.day);
   case "activities":return await c21Draft(raw,c21ActivityPlan(a.day,a.titles),"activities",a.day,a.titles);
   case "repeat":{const prev=c21().lastPlan;if(!prev?.titles?.length||Date.now()-Date.parse(prev.at)>7*86400000)return await c18Reply(raw,"No recent activity plan to repeat. Specify the activities first.","clarify");return await c21Draft(raw,c21ActivityPlan(a.day,prev.titles),"activities",a.day,prev.titles)}
  }
 }catch(e){if(S)toast(String(e.message||"Local request failed").slice(0,180))}
};
function c21FinanceTick(){if(!S||document.hidden||c21Busy||c14Busy||c19Busy||c18Running||$("modal").open)return;const st=S,x=c21(),day=date(),t=new Date().toTimeString().slice(0,5);if(!x.financeAlerts||x.alertDay===day||c7Quiet(t,c7().quietStart,c7().quietEnd))return;const p=cfProjected();if(!p.ready||p.shortfall<=0)return;x.alertDay=day;persist().then(()=>{if(S===st&&!document.hidden)toast("Review your recorded budget forecast.")}).catch(()=>{if(S===st)x.alertDay=""})}
setInterval(c21FinanceTick,60000);
document.addEventListener("change",async e=>{if(!S||e.target.id!=="c21-metric")return;const x=c21(),old=x.analyticsType,v=e.target.value;if(!["water","meal","sleep","workout","expense","income","learning","smoke"].includes(v))return;x.analyticsType=v;try{await save()}catch{x.analyticsType=old}});
document.addEventListener("click",async e=>{const b=e.target.closest("[data-c21]");if(!S||!b)return;const st=S,x=c21();try{
 if(b.dataset.c21==="alerts"){if(!x.financeAlerts&&!confirm("Show one generic local shortfall prompt per day while Compass is open?"))return;const old=x.financeAlerts;x.financeAlerts=!old;try{await save()}catch(err){x.financeAlerts=old;throw err}}
 if(b.dataset.c21==="assign"){const rows=cx().routines;if(!rows.length)throw Error("Create a routine in Planner first");form("Assign routine period",'<label>Routine<select name="id">'+rows.map(r=>'<option value="'+esc(r.id)+'">'+esc(r.title)+'</option>').join("")+'</select></label>'+selection("Period","period",["morning","evening","none"],"morning"),async d=>{if(S!==st)return;const id=String(d.get("id")),period=String(d.get("period"));if(!cx().routines.some(r=>r.id===id)||!["morning","evening","none"].includes(period))throw Error("Invalid routine");const old={...x.routinePeriods};if(period==="none")delete x.routinePeriods[id];else x.routinePeriods[id]=period;try{await save()}catch(err){x.routinePeriods=old;throw err}})}
 }catch(err){if(S===st)toast(String(err.message||"Could not save").slice(0,150))}});


// Local Office Open XML extraction. Never execute macros, formulas, relationships or embedded links.
const c21OfficeLimit=2*1024*1024;
function c21ZipIndex(bytes){
 if(!(bytes instanceof Uint8Array)||bytes.length<22||bytes.length>5*1024*1024)throw Error("Office file must be under 5 MB");
 const v=new DataView(bytes.buffer,bytes.byteOffset,bytes.byteLength),u16=p=>v.getUint16(p,true),u32=p=>v.getUint32(p,true);
 let end=-1;for(let i=bytes.length-22;i>=Math.max(0,bytes.length-65557);i--)if(u32(i)===0x06054b50&&i+22+u16(i+20)===bytes.length){end=i;break}
 if(end<0||u16(end+4)||u16(end+6)||u16(end+8)!==u16(end+10))throw Error("Unsupported ZIP archive");
 const count=u16(end+10),size=u32(end+12),start=u32(end+16);if(count>1024||start+size>end)throw Error("Archive directory exceeds limits");
 const entries=new Map(),decoder=new TextDecoder("utf-8",{fatal:true});let p=start;
 for(let i=0;i<count;i++){
  if(p+46>start+size||u32(p)!==0x02014b50)throw Error("Invalid archive directory");
  const flags=u16(p+8),method=u16(p+10),crc=u32(p+16),packed=u32(p+20),plain=u32(p+24),n=u16(p+28),extra=u16(p+30),comment=u16(p+32),offset=u32(p+42),next=p+46+n+extra+comment;
  if(!n||next>start+size||flags&1||packed===0xffffffff||plain===0xffffffff||offset===0xffffffff||u16(p+34))throw Error("Encrypted, split or ZIP64 archive unsupported");
  const name=decoder.decode(bytes.subarray(p+46,p+46+n));if(entries.has(name)||name.includes("\0")||name.startsWith("/")||name.includes("\\")||name.split("/").includes(".."))throw Error("Invalid archive path");
  entries.set(name,{name,method,crc,packed,plain,offset,flags});p=next;
 }
 if(p!==start+size)throw Error("Invalid archive directory size");return {bytes,entries,start};
}
function c21Crc32(bytes){let c=0xffffffff;for(const v of bytes){c^=v;for(let i=0;i<8;i++)c=(c>>>1)^((c&1)?0xedb88320:0)}return (c^0xffffffff)>>>0}
async function c21ZipRead(zip,name,budget){
 const a=zip.entries.get(name);if(!a)return null;
 if(a.plain>c21OfficeLimit||a.plain>budget.remaining||a.packed>5*1024*1024||![0,8].includes(a.method))throw Error("Office entry exceeds extraction limits");
 const b=zip.bytes,v=new DataView(b.buffer,b.byteOffset,b.byteLength),p=a.offset;
 if(p+30>zip.start||v.getUint32(p,true)!==0x04034b50||v.getUint16(p+8,true)!==a.method||v.getUint16(p+6,true)!==a.flags)throw Error("Invalid ZIP entry");
 const n=v.getUint16(p+26,true),extra=v.getUint16(p+28,true),data=p+30+n+extra;
 if(data+a.packed>zip.start||new TextDecoder("utf-8",{fatal:true}).decode(b.subarray(p+30,p+30+n))!==name)throw Error("Invalid ZIP entry bounds");
 const packed=b.subarray(data,data+a.packed);let out;
 if(a.method===0){if(a.packed!==a.plain)throw Error("Invalid uncompressed entry");out=packed}
 else{
  if(typeof DecompressionStream!=="function")throw Error("This browser cannot extract compressed Office files");
  const reader=new Blob([packed]).stream().pipeThrough(new DecompressionStream("deflate-raw")).getReader(),parts=[];let length=0;
  try{while(true){const r=await reader.read();if(r.done)break;length+=r.value.length;if(length>a.plain||length>c21OfficeLimit)throw Error("Office entry exceeds declared size");parts.push(r.value)}}catch(e){await reader.cancel().catch(()=>{});throw e}
  if(length!==a.plain)throw Error("Office entry size mismatch");out=new Uint8Array(length);let at=0;for(const part of parts){out.set(part,at);at+=part.length}
 }
 if(c21Crc32(out)!==a.crc)throw Error("Office archive checksum failed");
 budget.remaining-=out.length;return new TextDecoder("utf-8",{fatal:true}).decode(out);
}
function c21Xml(xml){
 if(typeof xml!=="string"||/<!DOCTYPE|<!ENTITY/i.test(xml))throw Error("Unsafe XML or unsupported file");
 const d=new DOMParser().parseFromString(xml,"application/xml");if(d.getElementsByTagNameNS("*","parsererror").length)throw Error("Invalid Office XML");return d;
}
function c21Nodes(root,name){return Array.from(root.getElementsByTagNameNS("*",name))}
function c21OfficeText(nodes){return nodes.map(n=>n.textContent||"").join("")}
async function c21ReadOffice(file){
 if(file.size>5*1024*1024||!/\.(docx|xlsx)$/i.test(file.name))throw Error("Choose a DOCX or XLSX under 5 MB");
 const zip=c21ZipIndex(new Uint8Array(await file.arrayBuffer())),budget={remaining:4*1024*1024};
 if(/\.docx$/i.test(file.name)){
  const xml=await c21ZipRead(zip,"word/document.xml",budget);if(!xml)throw Error("Word document text not found");
  const doc=c21Xml(xml);const paragraphs=c21Nodes(doc,"p").slice(0,2000).map(p=>c21OfficeText(c21Nodes(p,"t"))).filter(Boolean);
  return c19DocumentText(file.name,("Word body text extraction (formatting, images, headers and other parts omitted)\n\n"+paragraphs.join("\n")).slice(0,120000));
 }
 const sharedXml=await c21ZipRead(zip,"xl/sharedStrings.xml",budget),shared=sharedXml?c21Nodes(c21Xml(sharedXml),"si").slice(0,20000).map(n=>c21OfficeText(c21Nodes(n,"t"))):[];
 const names=[...zip.entries.keys()].filter(n=>/^xl\/worksheets\/sheet\d+\.xml$/.test(n)).sort((a,b)=>Number(a.match(/sheet(\d+)/)[1])-Number(b.match(/sheet(\d+)/)[1])).slice(0,5);
 if(!names.length)throw Error("No supported worksheet parts found");
 const out=["Excel cached cell extraction. Up to five worksheet parts, 250 rows per part and 40 cells per row. Formula results are cached values only; dates may appear as serial numbers."];
 for(const name of names){const xml=await c21ZipRead(zip,name,budget),doc=c21Xml(xml);out.push("\n"+name);for(const row of c21Nodes(doc,"row").slice(0,250)){const values=c21Nodes(row,"c").slice(0,40).map(cell=>{
  const kind=cell.getAttribute("t"),ref=cell.getAttribute("r")||"cell",value=c21Nodes(cell,"v")[0]?.textContent||"";
  let text=kind==="s"?shared[Number(value)]??"[Unavailable shared text]":kind==="inlineStr"?c21OfficeText(c21Nodes(cell,"t")):value;
  if(c21Nodes(cell,"f").length&&!value)text="[Formula without cached value]";return ref+": "+String(text).slice(0,300);
 });if(values.length)out.push(values.join(" | "))}}
 return c19DocumentText(file.name,out.join("\n").slice(0,120000));
}
const c21DocsPanel=c19DocsPanel;c19DocsPanel=function(){return c21DocsPanel().replace("PDF and Office extraction are not supported yet.","PDF extraction is not supported yet.")+'<div class="card"><h2>Word and Excel reading</h2><p>Read DOCX body text or XLSX cached cells locally, up to 5 MB. Formatting, images, macros, external relationships and live formulas are not processed. Supported modern browser required.</p><label>Choose Office file<input id="c21-office" type="file" accept=".docx,.xlsx"></label><small>Preview stays in the existing Document workspace, never uploaded. Large or unsupported archives are rejected.</small></div>'};
c15Direct.push(["assistant","Word and Excel","DOCX XLSX local document reading","▤","Word and Excel reading"]);
document.addEventListener("change",async e=>{if(!S||e.target.id!=="c21-office")return;const st=S,epoch=c19Epoch,file=e.target.files?.[0];if(!file)return;try{const doc=await c21ReadOffice(file);if(S!==st||epoch!==c19Epoch)return;c19Document=doc;c19Analysis="";render();toast("Office text loaded locally. Open Document workspace to review.")}catch(err){if(S===st&&epoch===c19Epoch)toast(String(err.message||"Office extraction failed").slice(0,180))}});


// Apply the same calendar collision checks to individual approvals and bulk workflows.
const c21Conflict=c11Conflict;c11Conflict=function(a,tasks,events,memories,reminders=[]){
 const reason=c21Conflict(a,tasks,events,memories,reminders);if(reason||a.type!=="event")return reason;
 const start=c7Minutes(a.time),previous=c7DayOffset(a.date,-1);
 if(events.some(e=>e.day===previous&&c7Time(e.time)&&Number.isFinite(e.minutes)&&c7Minutes(e.time)+e.minutes>1440+start))return "Time overlaps a previous-day event";
 return null;
};
const c21Apply=c11Apply;c11Apply=function(a){if(a.type==="event")c16Preflight([a]);return c21Apply(a)};
async function c21ApproveOne(index){
 if(!S||c21Busy||c19Busy||c18Running||c13Busy)throw Error("Another action is in progress");
 const a=c11Draft?.actions?.[index];if(!a)return false;
 const v=c11Action(a,date());c16Preflight([v]);
 const st=S,x=cx(),z=cz(),intel=c11(),brain=c21(),old={tasks:S.tasks.slice(),events:x.events.slice(),memories:x.memories.slice(),reminders:z.reminders.slice(),approvals:intel.approvals.slice(),draft:c11Draft,pending:intel.pending,activity:brain.activity};
 c21Busy=true;
 try{
  c11Apply(v);const rest=old.draft.actions.filter((_,i)=>i!==index);
  c11Draft=rest.length?{...old.draft,actions:rest}:null;intel.pending=rest;
  c21Record(v.type,"approved",1);await persist();if(S===st){render();toast("Approved record saved.")}return true;
 }catch(e){if(S===st){S.tasks=old.tasks;x.events=old.events;x.memories=old.memories;z.reminders=old.reminders;intel.approvals=old.approvals;c11Draft=old.draft;intel.pending=old.pending;brain.activity=old.activity;render()}throw e}
 finally{c21Busy=false}
}
