/* Compass 1.5: bounded local operations across the remaining development phases.
   No unattended external actions, billing changes, or new cloud services. */
const c22Version="1.5";
let c22Busy=false,c22Diagnostics=null,c22Live=null;
function c22(){const x=cx().operationsPlus??={};x.workflows??=[];x.receipts??=[];x.savings??=[];x.subscriptions??=[];x.documents??=[];x.review??=[];x.followups??=[];x.verified??={};return x}
function c22Idle(){return !!S&&!c22Busy&&!c21Busy&&!c18Running&&!c19Busy&&!c13Busy&&!c14Busy&&!c11Sending}
async function c22Change(fn){
 if(!c22Idle())throw Error("Finish the current operation first");
 const st=S,x=c22(),old=JSON.parse(JSON.stringify(x)),tasks=S.tasks.slice(),approvals=c11().approvals.slice();
 c22Busy=true;
 try{const result=fn(x);await persist();if(S===st){render();toast("Saved securely in local vault.")}return result}
 catch(e){if(S===st){cx().operationsPlus=old;S.tasks=tasks;c11().approvals=approvals;render()}throw e}
 finally{c22Busy=false}
}
function c22Title(v,max=120){const t=String(v??"").trim();if(!t||t.length>max||/[\0-\x08\x0b\x0c\x0e-\x1f]/.test(t))throw Error("Enter valid text");return t}
function c22Workflow(title,steps,day){
 if(!c18Date(day)||!Array.isArray(steps)||!steps.length||steps.length>10)throw Error("Choose one to ten steps and a future date");
 const names=steps.map(t=>c11Title(t,140));if(new Set(names.map(cmNorm)).size!==names.length)throw Error("Duplicate workflow steps");
 return {id:uid(),title:c22Title(title),day,paused:false,steps:names.map((title,i)=>({title,offset:i,taskId:null})),created:new Date().toISOString()};
}
function c22WorkflowState(w,tasks=S.tasks){
 let done=0;for(let i=0;i<w.steps.length;i++){const step=w.steps[i];if(!step.taskId)return {status:w.paused?"paused":"ready",done,index:i};const task=tasks.find(t=>t.id===step.taskId);if(!task)return {status:"missing",done,index:i};if(!task.done)return {status:w.paused?"paused":"waiting",done,index:i};done++}
 return {status:"complete",done,index:w.steps.length};
}
async function c22Advance(id){
 const w=c22().workflows.find(w=>w.id===id);if(!w||w.paused)throw Error("Workflow paused or missing");
 const p=c22WorkflowState(w);if(!["ready","missing"].includes(p.status))throw Error("Complete the preceding task before advancing");
 const step=w.steps[p.index],day=[date(),c7DayOffset(w.day,step.offset)].sort().at(-1),a=c11Action({type:"task",title:step.title,date:day},date());c16Preflight([a]);
 if(!confirm((p.status==="missing"?"Recreate missing task?":"Create next local task?")+"\n"+c11Describe(a)))return;
 await c22Change(x=>{const current=x.workflows.find(v=>v.id===id);if(current!==w||c22WorkflowState(w).index!==p.index||c22WorkflowState(w).status!==p.status)throw Error("Workflow changed");const n=S.tasks.length;c11Apply(a);const t=S.tasks[n];if(S.tasks.length!==n+1||t.title!==a.title||t.date!==a.date)throw Error("Task receipt verification failed");step.taskId=t.id;x.receipts=[...x.receipts,{id:uid(),workflowId:id,step:p.index,taskId:t.id,at:new Date().toISOString()}].slice(-150)});
}
function c22WorkflowPanel(){return '<div class="card"><h2>Dependent workflows</h2><p>Create ordered tasks one step at a time. Finish the linked task before starting the next. Pause, resume or explicitly repair a missing record. No background execution.</p><button data-c22="workflow">New workflow</button>'+cxList(c22().workflows.slice().reverse(),w=>{const p=c22WorkflowState(w);return '<div class="list"><h3>'+esc(w.title)+'</h3><small>'+esc(p.status+" · "+p.done+"/"+w.steps.length+" complete")+'</small><details><summary>Steps</summary>'+w.steps.map((s,i)=>'<p>'+esc((i+1)+". "+s.title+(s.taskId?" · linked":""))+'</p>').join("")+'</details>'+(!w.paused&&["ready","missing"].includes(p.status)?'<button data-c22="advance" data-id="'+esc(w.id)+'">'+(p.status==="missing"?"Review missing record":"Approve next step")+'</button> ':'')+(p.status!=="complete"?'<button data-c22="pause" data-id="'+esc(w.id)+'">'+(w.paused?"Resume":"Pause")+'</button> ':'')+'<button data-c22="removeWorkflow" data-id="'+esc(w.id)+'">Remove tracking</button></div>'},'No dependent workflows yet.')+'</div>'}
function c22Savings(amount,target,weekly){if(![amount,target,weekly].every(Number.isFinite)||amount<0||target<=0||weekly<0||Math.max(amount,target,weekly)>1e8)throw Error("Invalid savings scenario");const remaining=Math.max(0,target-amount);return {remaining,weeks:remaining===0?0:weekly>0?Math.ceil(remaining/weekly):null,percent:Math.min(100,100*amount/target)}}
function c22Recurring(rows){return rows.filter(v=>v.active!==false&&Number.isFinite(v.amount)&&v.amount>=0).reduce((n,v)=>n+v.amount*(v.cycle==="annual"?1/12:v.cycle==="weekly"?52/12:1),0)}
function c22FinancePanel(){const x=c22();return '<div class="card"><h2>Savings and recurring costs</h2><p>Estimated monthly subscriptions: '+esc(money(c22Recurring(x.subscriptions)))+'. Manual estimates; not a live bank feed or additional bill deduction.</p><button data-c22="subscription">Add recurring cost</button>'+cxList(x.subscriptions,v=>'<div class="list row"><span>'+esc(v.name+" · "+money(v.amount)+"/"+v.cycle)+'</span><button class="small" data-c22="removeSubscription" data-id="'+esc(v.id)+'">Remove</button></div>','No recurring costs recorded.')+'<button data-c22="savings">Savings scenario</button>'+cxList(x.savings,v=>{const p=c22Savings(v.amount,v.target,v.weekly);return '<div class="list"><h3>'+esc(v.name)+'</h3><p>'+esc(money(v.amount)+" / "+money(v.target)+" · "+(p.weeks===null?"No contribution plan":p.weeks+" weeks at stated contribution"))+'</p><div class="bar"><i style="width:'+p.percent+'%"></i></div><button data-c22="savings" data-id="'+esc(v.id)+'">Edit</button> <button data-c22="removeSavings" data-id="'+esc(v.id)+'">Remove</button></div>'},'No savings scenarios.')+'<small>Forecasts assume constant contributions and no interest; never move money.</small></div>'}
function c22Wellness(logs=S.logs,day=date()){
 const days=czDays(7,day),rows=logs.filter(l=>days.includes(l.date)),types=["sleep","water","meal","workout","smoke","caffeine","alcohol","mood"];
 return types.map(type=>{const a=rows.filter(l=>l.type===type&&Number.isFinite(l.amount)),recorded=new Set(a.map(l=>l.date)).size,total=a.reduce((n,l)=>n+l.amount,0);return {type,days:recorded,value:!a.length?null:type==="mood"?total/a.length:total,unit:type==="mood"?"average rating":modules[type][2]}})
}
function c22WellnessPanel(){return '<div class="card"><h2>Weekly personal review</h2>'+c22Wellness().map(r=>'<div class="list row"><span>'+esc(modules[r.type][0])+'</span><span>'+esc(r.value===null?"Not logged":r.value.toFixed(1)+" "+r.unit)+' <small>'+r.days+'/7 days</small></span></div>').join("")+'<p>Totals are only recorded entries, not medical conclusions. Missing data stays missing.</p><button data-c22="review">Save a reflection</button>'+cxList(c22().review.slice(-3).reverse(),v=>'<div class="list"><h3>'+esc(v.day)+'</h3><p>'+esc(v.text)+'</p><p><small>Next action: '+esc(v.next)+'</small></p><button data-c22="removeReview" data-id="'+esc(v.id)+'">Remove</button></div>','No reflections saved.')+'</div>'}
function c22DocSize(rows){return rows.reduce((n,d)=>n+String(d.text||"").length+String(d.name||"").length,0)}
function c22DocAdd(doc,rows){const name=c22Title(doc.name,120),text=String(doc.text||"");if(!text.trim()||text.length>60000||rows.length>=20||c22DocSize(rows)+text.length+name.length>180000)throw Error("Document vault limit: 20 text extracts, 60,000 characters each, 180,000 total");return {id:uid(),name,text,day:date()}}
function c22DocsPanel(){return '<div class="card"><h2>Encrypted text library</h2><p>Save selected extracts from Document workspace into the existing encrypted vault. Limits protect browser storage and cloud snapshot size. Original binary files are not retained.</p><button data-c22="archiveDoc">Save current extract</button><button data-c22="searchDocs">Search library</button>'+cxList(c22().documents.slice().reverse(),d=>'<div class="list"><h3>'+esc(d.name)+'</h3><small>'+esc(d.day+" · "+d.text.length+" characters")+'</small><button data-c22="openDoc" data-id="'+esc(d.id)+'">Open locally</button> <button data-c22="removeDoc" data-id="'+esc(d.id)+'">Remove</button></div>','Library empty.')+'<p>Export an Office document from a prepared report or task spreadsheet.</p><button data-c22="docx">Export report DOCX</button> <button data-c22="xlsx">Export tasks XLSX</button></div>'}
function c22Xml(v){return String(v??"").replace(/[\x00-\x08\x0b\x0c\x0e-\x1f\uFFFE\uFFFF]/g,"").replace(/&/g,"&amp;").replace(/</g,"&lt;").replace(/>/g,"&gt;").replace(/"/g,"&quot;").replace(/'/g,"&apos;")}
function c22Zip(files){
 const encoder=new TextEncoder(),parts=[],central=[];let offset=0,centralSize=0;
 for(const [name,text] of Object.entries(files)){const n=encoder.encode(name),b=encoder.encode(text),crc=c21Crc32(b),l=new Uint8Array(30),c=new Uint8Array(46),lv=new DataView(l.buffer),cv=new DataView(c.buffer);
 lv.setUint32(0,0x04034b50,true);lv.setUint16(4,20,true);lv.setUint16(6,0x800,true);lv.setUint32(14,crc,true);lv.setUint32(18,b.length,true);lv.setUint32(22,b.length,true);lv.setUint16(26,n.length,true);
 cv.setUint32(0,0x02014b50,true);cv.setUint16(4,20,true);cv.setUint16(6,20,true);cv.setUint16(8,0x800,true);cv.setUint32(16,crc,true);cv.setUint32(20,b.length,true);cv.setUint32(24,b.length,true);cv.setUint16(28,n.length,true);cv.setUint32(42,offset,true);
 parts.push(l,n,b);central.push(c,n);offset+=l.length+n.length+b.length;centralSize+=c.length+n.length}
 const end=new Uint8Array(22),v=new DataView(end.buffer);v.setUint32(0,0x06054b50,true);v.setUint16(8,central.length/2,true);v.setUint16(10,central.length/2,true);v.setUint32(12,centralSize,true);v.setUint32(16,offset,true);
 const out=new Uint8Array(offset+centralSize+22);let p=0;for(const a of [...parts,...central,end]){out.set(a,p);p+=a.length}return out;
}
const c22XmlHeader='<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';
const c22RelNS="http://schemas.openxmlformats.org/package/2006/relationships",c22OfficeNS="http://schemas.openxmlformats.org/officeDocument/2006/relationships";
function c22Types(overrides){return c22XmlHeader+'<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/>'+overrides.map(([part,type])=>'<Override PartName="'+part+'" ContentType="'+type+'"/>').join("")+'</Types>'}
function c22Rels(rows){return c22XmlHeader+'<Relationships xmlns="'+c22RelNS+'">'+rows.map(([id,type,target])=>'<Relationship Id="'+id+'" Type="'+c22OfficeNS+'/'+type+'" Target="'+target+'"/>').join("")+'</Relationships>'}
function c22Docx(report){
 const p=(text,bold=false)=>'<w:p><w:r>'+(bold?'<w:rPr><w:b/><w:sz w:val="32"/></w:rPr>':'')+'<w:t xml:space="preserve">'+c22Xml(text)+'</w:t></w:r></w:p>';
 return c22Zip({"[Content_Types].xml":c22Types([["/word/document.xml","application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"]]),"_rels/.rels":c22Rels([["rId1","officeDocument","word/document.xml"]]),"word/document.xml":c22XmlHeader+'<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>'+p(report.title,true)+p(report.date)+String(report.body).slice(0,60000).split(/\r?\n/).map(v=>p(v)).join("")+'<w:sectPr><w:pgSz w:w="12240" w:h="15840"/><w:pgMar w:top="1440" w:right="1440" w:bottom="1440" w:left="1440"/></w:sectPr></w:body></w:document>'});
}
function c22Xlsx(rows){
 const sheet=c22XmlHeader+'<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>'+rows.slice(0,1000).map((r,i)=>'<row r="'+(i+1)+'">'+r.slice(0,12).map((v,j)=>'<c r="'+String.fromCharCode(65+j)+(i+1)+'" t="inlineStr"><is><t xml:space="preserve">'+c22Xml(String(v).slice(0,500))+'</t></is></c>').join("")+'</row>').join("")+'</sheetData></worksheet>';
 return c22Zip({"[Content_Types].xml":c22Types([["/xl/workbook.xml","application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"],["/xl/worksheets/sheet1.xml","application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"]]),"_rels/.rels":c22Rels([["rId1","officeDocument","xl/workbook.xml"]]),"xl/workbook.xml":c22XmlHeader+'<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="'+c22OfficeNS+'"><sheets><sheet name="Tasks" sheetId="1" r:id="rId1"/></sheets></workbook>',"xl/_rels/workbook.xml.rels":c22Rels([["rId1","worksheet","worksheets/sheet1.xml"]]),"xl/worksheets/sheet1.xml":sheet});
}
function c22Readiness(flags,conn){const f=flags||{};return [["Backend",!!conn],["Primary chat",!!conn&&!!f.chat],["Free backup",!!conn&&f.freeBackup===true],["Google Calendar",!!conn&&f.calendar===true],["Gmail read",!!conn&&f.gmail===true],["Bank read",!!conn&&f.bank===true],["Background push",!!conn&&f.push===true],["Encrypted cloud",!!conn&&f.cloud===true],["Weather",!!conn&&f.weather===true],["News lookup",!!conn&&f.publicNews===true]]}
function c22ReadinessPanel(){return '<div class="card"><h2>Integration readiness</h2><p>Configured is not the same as tested. Account authorization, provider credentials and deployment must be completed separately.</p><button data-c22="diagnostics">Refresh diagnostics</button>'+c22Readiness(c8Flags,c8Conn).map(([n,on])=>'<div class="list row"><span>'+esc(n)+'</span><small>'+ (on?"Reported configured":"Unavailable or not reported")+'</small></div>').join("")+(c22Diagnostics?'<p>'+esc("Backend time: "+String(c22Diagnostics.serverTime||"Unknown")+" · Groq remaining: "+String(c22Diagnostics.groqRemaining??"Unknown")+" · Backup remaining: "+String(c22Diagnostics.backupRemaining??"Unknown"))+'</p>':'')+'<button data-c15-jump="settings" data-c15-section="Permissions center">Review permissions</button><p><small>Independent security audit and native iPhone installation are outstanding. Keep using sample data.</small></p></div>'}
function c22FollowupPanel(){return '<div class="card"><h2>Communication follow-ups</h2><p>Private manual follow-up notes, no email content sent to AI.</p><button data-c22="followup">Add follow-up</button>'+cxList(c22().followups.slice().sort((a,b)=>a.day.localeCompare(b.day)),f=>'<div class="list"><h3>'+esc(f.title)+'</h3><p>'+esc(f.day+" · "+(f.done?"Complete":"Open"))+'</p><button data-c22="followupToggle" data-id="'+esc(f.id)+'">'+(f.done?"Reopen":"Complete")+'</button> <button data-c22="removeFollowup" data-id="'+esc(f.id)+'">Remove</button></div>','None saved.')+'</div>'}
function c22LivePanel(){return '<div class="card"><h2>Public news and road information</h2><p>Search public article metadata from GDELT after the upgraded backend is deployed. Articles are not automatically verified or summarized.</p><button data-c22="news">Search public news</button>'+(c22Live?'<small>'+esc("Retrieved "+c22Live.retrieved)+'</small>'+cxList(c22Live.articles,a=>'<div class="list"><a href="'+esc(a.url)+'" target="_blank" rel="noopener noreferrer">'+esc(a.title)+'</a><p>'+esc(a.domain+" · Indexed "+a.seen)+'</p></div>','No articles returned.'):'')+'<p><a href="https://traveler.modot.org/mapv3/index.html" target="_blank" rel="noopener noreferrer">Missouri live road conditions (MoDOT)</a></p><small>Traffic opens the official external map; no traffic estimate is inferred.</small></div>'}
const c22Assistant=c15AssistantTools;c15AssistantTools=function(){return c22Assistant()+c22WorkflowPanel()+c22FollowupPanel()+c22DocsPanel()+c22LivePanel()};
const c22Cash=cash;cash=function(){return c22Cash()+c22FinancePanel()};
const c22Health=czHealth;czHealth=function(){return c22Health()+c22WellnessPanel()};
const c22Settings=settings;settings=function(){return c22Settings()+c22ReadinessPanel()};
c15Direct.push(["assistant","Dependent workflows","ordered steps pause resume","◎","Dependent workflows"],["assistant","Communication follow-ups","email followup manual","◇","Communication follow-ups"],["assistant","Encrypted text library","private documents export word excel","▤","Encrypted text library"],["assistant","Public news","headlines traffic roads","⌕","Public news and road information"],["money","Savings and recurring costs","budget subscriptions savings","$","Savings and recurring costs"],["healthplus","Weekly personal review","wellness reflection health","♡","Weekly personal review"],["settings","Integration readiness","provider diagnostics security","⚙","Integration readiness"]);
const c22Disconnect=c8Disconnect;c8Disconnect=function(){c22Diagnostics=null;c22Live=null;return c22Disconnect()};
const c22Scope=c18Scope;c18Scope=function(path){return path==="/live/news"?"research":c22Scope(path)};
const c22Command=command;command=async function(input){if(!S)return;const raw=String(input).trim(),t=c18Text(raw);if(!cmSensitive(raw)&&/^(?:show|open)(?: my| the)? (?:dependent workflows|integration readiness|text library)$/i.test(t)){const lower=t.toLowerCase();return lower.includes("integration")?c15OpenSection("settings","Integration readiness"):c15OpenSection("assistant",lower.includes("library")?"Encrypted text library":"Dependent workflows")}return c22Command(input)};
document.addEventListener("click",async e=>{const b=e.target.closest("[data-c22]");if(!S||!b)return;const st=S,x=c22(),id=b.dataset.id,kind=b.dataset.c22,conn=c8Conn,epoch=c19Epoch;
 try{switch(kind){
 case "workflow":form("Ordered workflow",field("Title","title","text","","required maxlength='120'")+field("First due date","day","date",date(),"required min='"+date()+"'")+'<label>Steps, one per line<textarea name="steps" required maxlength="1400"></textarea></label><p>Each next step is initially due one day after the preceding planned date; overdue steps move to today. Each task requires approval.</p>',async d=>{if(S!==st)return;const w=c22Workflow(d.get("title"),String(d.get("steps")).split("\n").map(v=>v.trim()).filter(Boolean),String(d.get("day")));await c22Change(y=>{if(y.workflows.length>=30)throw Error("Workflow limit reached");y.workflows.push(w)})});break;
 case "advance":await c22Advance(id);break;
 case "pause":await c22Change(y=>{const w=y.workflows.find(v=>v.id===id);if(!w)throw Error("Missing workflow");w.paused=!w.paused});break;
 case "removeWorkflow":if(confirm("Remove workflow tracking only? Linked tasks remain."))await c22Change(y=>{y.workflows=y.workflows.filter(v=>v.id!==id)});break;
 case "subscription":form("Recurring cost",field("Name","name","text","","required maxlength='100'")+field("Cost","amount","number","","required min='0' max='1000000' step='.01'")+selection("Cycle","cycle",["weekly","monthly","annual"],"monthly"),async d=>{if(S!==st)return;const name=c22Title(d.get("name"),100),amount=Number(d.get("amount")),cycle=String(d.get("cycle"));if(!Number.isFinite(amount)||amount<0||amount>1e6||!["weekly","monthly","annual"].includes(cycle))throw Error("Invalid cost");await c22Change(y=>{if(y.subscriptions.length>=60)throw Error("Limit reached");y.subscriptions.push({id:uid(),name,amount,cycle,active:true})})});break;
 case "savings":{const old=x.savings.find(v=>v.id===id);form("Savings scenario",field("Name","name","text",old?.name||"","required maxlength='100'")+field("Saved amount","amount","number",old?.amount??0,"required min='0' step='.01'")+field("Target","target","number",old?.target??1000,"required min='.01' step='.01'")+field("Weekly contribution","weekly","number",old?.weekly??50,"required min='0' step='.01'"),async d=>{if(S!==st)return;const item={id:old?.id||uid(),name:c22Title(d.get("name"),100),amount:Number(d.get("amount")),target:Number(d.get("target")),weekly:Number(d.get("weekly"))};c22Savings(item.amount,item.target,item.weekly);await c22Change(y=>{if(!old&&y.savings.length>=30)throw Error("Limit reached");y.savings=[...y.savings.filter(v=>v.id!==item.id),item]})});break}
 case "review":form("Personal reflection",'<label>What went well or needs attention?<textarea name="text" required maxlength="1500"></textarea></label>'+field("One practical next action","next","text","","required maxlength='200'"),async d=>{if(S!==st)return;const v={id:uid(),day:date(),text:c22Title(d.get("text"),1500),next:c22Title(d.get("next"),200)};await c22Change(y=>{if(y.review.length>=50)throw Error("Reflection limit reached");y.review.push(v)})});break;
 case "archiveDoc":if(!c19Document)throw Error("Load a document extract first");if(confirm("Save this text extract inside the encrypted Compass vault? It will be included in encrypted backups.")){const doc=c22DocAdd(c19Document,x.documents);await c22Change(y=>y.documents.push(doc))}break;
 case "searchDocs":form("Search private text library",field("Search terms","q","text","","required maxlength='150'"),async d=>{if(S!==st)return;const q=String(d.get("q")),rows=c22().documents.flatMap(doc=>c19DocSearch(doc.text,q).slice(0,2).map(r=>doc.name+": "+r.text)).slice(0,8);alert(rows.join("\n\n")||"No matching passages")});break;
 case "openDoc":{const doc=x.documents.find(v=>v.id===id);if(!doc)throw Error("Missing document");c19Document=c19DocumentText(doc.name,doc.text);render();c15OpenSection("assistant","Document workspace");break}
 case "docx":if(!c19Report)throw Error("Prepare a report in Document creation first");if(confirm("Export this report as an unencrypted Word file?"))c19Download("compass-report.docx",c22Docx(c19Report),"application/vnd.openxmlformats-officedocument.wordprocessingml.document");break;
 case "xlsx":if(confirm("Export up to 999 tasks as an unencrypted Excel file?"))c19Download("compass-tasks.xlsx",c22Xlsx([["Task","Due date","Status"],...S.tasks.slice(0,999).map(t=>[t.title,t.date,t.done?"Done":"Open"])]),"application/vnd.openxmlformats-officedocument.spreadsheetml.sheet");break;
 case "followup":form("Manual communication follow-up",field("Title","title","text","","required maxlength='140'")+field("Due","day","date",date(),"required min='"+date()+"'"),async d=>{if(S!==st)return;const day=c18Date(String(d.get("day")));if(!day)throw Error("Invalid date");await c22Change(y=>{if(y.followups.length>=60)throw Error("Limit reached");y.followups.push({id:uid(),title:c22Title(d.get("title"),140),day,done:false})})});break;
 case "followupToggle":await c22Change(y=>{const v=y.followups.find(v=>v.id===id);if(!v)throw Error("Missing record");v.done=!v.done});break;
 case "removeSubscription":case "removeSavings":case "removeReview":case "removeDoc":case "removeFollowup":{const key={removeSubscription:"subscriptions",removeSavings:"savings",removeReview:"review",removeDoc:"documents",removeFollowup:"followups"}[kind];if(confirm("Remove this local record? Existing exported backups are unchanged."))await c22Change(y=>{y[key]=y[key].filter(v=>v.id!==id)});break}
 case "diagnostics":if(!conn)throw Error("Connect private backend first");{const a=await c8Call("/status",{},conn),d=await c8Call("/diagnostics",{},conn);if(S===st&&c8Conn===conn&&epoch===c19Epoch){c8Flags=a;c22Diagnostics=d;render()}}break;
 case "news":if(!c8Flags?.publicNews||!c18Allowed("research"))throw Error("New public news backend and research permission required");form("Public news search",field("Public topic","q","text","","required maxlength='120'"),async d=>{if(S!==st||c8Conn!==conn)return;const q=String(d.get("q")).trim();if(!q||cmSensitive(q)||!confirm("Send this public topic to GDELT for article metadata?"))return;const a=await c8Call("/live/news",{question:q},conn);if(S===st&&c8Conn===conn&&epoch===c19Epoch){c22Live={retrieved:String(a.retrieved||""),articles:(Array.isArray(a.articles)?a.articles:[]).filter(v=>v&&typeof v.url==="string"&&/^https:\/\/[^/\s]+/i.test(v.url)).slice(0,10).map(v=>({url:v.url,title:String(v.title||"").slice(0,220),domain:String(v.domain||"").slice(0,100),seen:String(v.seen||"").slice(0,30)}))};render()}});break;
 }}catch(err){if(S===st)toast(String(err.message||"Operation failed").slice(0,180))}
});


/* Compass 1.6: zero-key public research, recurring tasks and release checks.
   No new paid provider, native permission, or background execution is implied. */
const c23Version="1.9";
let c23Busy=false,c23Abort=null,c23Checks=null;
function c23(){const x=cx().releasePlus??={};x.rules??=[];return x}
function c23Clean(v,n=240){return String(v??"").replace(/<[^>]*>/g,"").replace(/\s+/g," ").trim().slice(0,n)}
function c23SafeSource(v){
 if(!v||typeof v.url!=="string"||v.url.length>2000)return null;
 try{const u=new URL(v.url);if(u.protocol!=="https:"||u.username||u.password)return null;
 const title=c23Clean(v.title,200);return title?{title,url:u.href,snippet:c23Clean(v.snippet,400),provider:c23Clean(v.provider,50)}:null}catch{return null}
}
function c23PublicQuery(q){
 const t=String(q??"").trim();if(!t||t.length>300||cmSensitive(t))throw Error("Use a non-sensitive public topic, 1–300 characters.");return t
}
async function c23PublicLookup(query,{fetcher=fetch,signal}={}){
 const q=c23PublicQuery(query);
 const wiki=new URL("https://en.wikipedia.org/w/api.php");
 wiki.search=new URLSearchParams({action:"query",list:"search",srsearch:q,srlimit:"5",format:"json",origin:"*"}).toString();
 const cross=new URL("https://api.crossref.org/works");
 cross.search=new URLSearchParams({"query.bibliographic":q,rows:"5",select:"DOI,title,container-title,published"}).toString();
 async function request(url){const r=await fetcher(url.href,{signal,credentials:"omit",redirect:"error",cache:"no-store",referrerPolicy:"no-referrer"});if(!r.ok)throw Error("Provider HTTP "+r.status);return r.json()}
 const jobs=[
  {name:"Wikipedia",run:async()=>{const a=await request(wiki);if(a.error||!Array.isArray(a.query?.search))throw Error("Unexpected Wikipedia response");return a.query.search.slice(0,5).filter(v=>Number.isSafeInteger(v.pageid)&&v.pageid>0).map(v=>({title:v.title,url:"https://en.wikipedia.org/?curid="+v.pageid,snippet:v.snippet,provider:"Wikipedia"}))}},
  {name:"Crossref",run:async()=>{const a=await request(cross);if(!Array.isArray(a.message?.items))throw Error("Unexpected Crossref response");return a.message.items.slice(0,5).filter(v=>typeof v.DOI==="string"&&/^10\.\d{4,9}\/\S{1,300}$/.test(v.DOI)).map(v=>({title:v.title?.[0]||v.DOI,url:"https://doi.org/"+v.DOI.split("/").map(encodeURIComponent).join("/"),snippet:[v["container-title"]?.[0],v.published?.["date-parts"]?.[0]?.[0]].filter(Boolean).join(" · "),provider:"Crossref metadata"}))}}
 ];
 const results=await Promise.allSettled(jobs.map(j=>j.run()));
 const providers=results.map((r,i)=>({name:jobs[i].name,status:r.status==="fulfilled"?"responded":"unavailable"}));
 const seen=new Set(),sources=results.flatMap(r=>r.status==="fulfilled"?r.value:[]).map(c23SafeSource).filter(v=>v&&!seen.has(v.url)&&seen.add(v.url));
 if(!sources.length)throw Error("No usable public sources returned. Previous research was not replaced.");
 const retrieved=new Date().toISOString();
 const answer="Public source lookup · "+retrieved+"\n"+providers.map(p=>p.name+": "+p.status).join(" · ")+"\n\n"+sources.map((s,i)=>(i+1)+". "+s.title+" ["+s.provider+"]\n"+s.snippet).join("\n\n")+"\n\nWikipedia excerpts and scholarly publication metadata are starting points, not independently verified findings or a comprehensive web search.";
 return {retrieved,providers,sources,answer}
}
async function c23Research(q,spoken=false){
 q=c23PublicQuery(q);if(!c18Allowed("research"))throw Error("Public research paused in Permissions center.");
 if(c23Busy||!c22Idle())throw Error("Finish the current operation first.");
 if(c11().research.length>=50)throw Error("Research library is full. Remove an older entry first.");
 if(!confirm("Send this public topic directly to Wikipedia and Crossref? No API key or paid search is used. Do not include personal information.\n\n"+q))return;
 const st=S,controller=new AbortController();c23Busy=true;c23Abort=controller;const timer=setTimeout(()=>controller.abort(),18000);
 let item=null,chat=[];
 try{
  const a=await c23PublicLookup(q,{signal:controller.signal});
  if(S!==st||document.hidden||controller.signal.aborted||!c18Allowed("research"))return;
  item={id:uid(),question:q,day:date(),status:"Complete",answer:a.answer,sources:a.sources,retrieved:a.retrieved,providers:a.providers};
  if(c11().research.length>=50)throw Error("Research library is full.");
  c11().research.push(item);
  if(spoken){chat=[{role:"you",text:"Search online for "+q},{role:"compass",text:"I found "+a.sources.length+" public source records. "+a.providers.map(p=>p.name+" "+p.status).join(". ")+". The results are saved in Research workspace. "+a.sources.slice(0,3).map(s=>s.title+". "+s.snippet).join(" ").slice(0,1000)+" These are excerpts and metadata, not verified conclusions."}];S.chat.push(...chat)}
  await persist();if(S===st){render();toast("Public research saved with source links.")}
 }catch(e){if(S===st){if(item)c11().research=c11().research.filter(v=>v!==item);S.chat=S.chat.filter(v=>!chat.includes(v));render()}throw e}
 finally{clearTimeout(timer);if(c23Abort===controller)c23Abort=null;c23Busy=false}
}
function c23Rule(title,start,repeat){
 const t=c11Title(title,140);if(!validDay(start)||!["daily","weekly"].includes(repeat))throw Error("Choose a valid date and recurrence.");
 return {id:uid(),title:t,start,repeat,enabled:true,generated:[]}
}
function c23Occurrences(rule,today,horizon=14){
 if(!rule||rule.enabled===false||!validDay(rule.start)||!validDay(today)||!["daily","weekly"].includes(rule.repeat)||!Number.isInteger(horizon)||horizon<1||horizon>31)return [];
 const seen=new Set(Array.isArray(rule.generated)?rule.generated:[]),start=Date.parse(rule.start+"T00:00:00Z");
 return Array.from({length:horizon},(_,i)=>c7DayOffset(today,i)).filter(day=>day>=rule.start&&!seen.has(day)&&(rule.repeat==="daily"||Math.round((Date.parse(day+"T00:00:00Z")-start)/86400000)%7===0))
}
function c23RecurringPanel(){
 return '<div class="card"><h2>Recurring tasks</h2><p>Set daily or weekly task rules. Preview and approve the next 14 days of tasks. Existing tasks and reminders remain separate; no unattended actions.</p><button data-c23="rule">New recurring task</button>'+cxList(c23().rules,r=>'<div class="list"><h3>'+esc(r.title)+'</h3><p>'+esc(r.repeat+" · "+r.start+" · "+(r.enabled?"active":"paused"))+'</p><button data-c23="generate" data-id="'+esc(r.id)+'">Preview next 14 days ('+c23Occurrences(r,date()).length+')</button> <button data-c23="toggle" data-id="'+esc(r.id)+'">'+(r.enabled?"Pause":"Resume")+'</button> <button data-c23="remove" data-id="'+esc(r.id)+'">Remove rule</button></div>','No recurring task rules.')+'</div>'
}
async function c23LocalChange(fn){
 if(!c22Idle()||c23Busy)throw Error("Finish the current operation first.");
 const st=S,previous=JSON.stringify(c23()),tasks=new Set(S.tasks);let added=[];c23Busy=true;c22Busy=true;
 try{const result=fn(c23());added=S.tasks.filter(t=>!tasks.has(t));await persist();if(S===st){render();toast("Saved in encrypted local vault.")}return result}
 catch(e){if(S===st){cx().releasePlus=JSON.parse(previous);S.tasks=S.tasks.filter(t=>!added.includes(t));render()}throw e}
 finally{c22Busy=false;c23Busy=false}
}
function c23Generate(rule,day,tasks){
 const days=c23Occurrences(rule,day),made=[];
 for(const d of days){if(tasks.some(t=>t.date===d&&cmNorm(t.title)===cmNorm(rule.title)))continue;const task={id:uid(),title:rule.title,date:d,done:false,ruleId:rule.id};tasks.push(task);made.push(task)}
 rule.generated=[...new Set([...rule.generated,...days])].filter(d=>d>=c7DayOffset(day,-31)).sort().slice(-90);
 return made
}
function c23Coverage(logs,type,target,days){
 const rows=days.map(day=>{const matches=logs.filter(l=>l.type===type&&l.date===day&&Number.isFinite(l.amount)&&l.amount>=0);return {day,value:matches.length?matches.reduce((n,l)=>n+l.amount,0):null}});
 const known=rows.filter(r=>r.value!==null);return {rows,recorded:known.length,met:known.filter(r=>r.value>=target).length}
}
function c23WellnessPanel(){
 const days=czDays(7,date()),rows=[["Water","water",S.settings.water],["Protein","meal",S.settings.protein],["Sleep","sleep",7]];
 return '<div class="card"><h2>Weekly target coverage</h2>'+rows.map(([name,type,target])=>{const v=c23Coverage(S.logs,type,target,days);return '<div class="list"><strong>'+esc(name)+'</strong><p>'+v.met+' target days · '+v.recorded+'/7 days recorded</p><small>'+esc(v.rows.map(r=>r.day.slice(5)+": "+(r.value===null?"not logged":r.value)).join(" · "))+'</small></div>'}).join("")+'<small>Sleep uses a seven-hour reference. Unlogged days are unknown, not failed targets. Not a medical assessment.</small></div>'
}
function c23Cashflow(logs,days){
 return days.map(day=>{const rows=logs.filter(l=>l.date===day&&Number.isFinite(l.amount)&&l.amount>=0);return {day,income:rows.filter(l=>l.type==="income").reduce((n,l)=>n+l.amount,0),outflow:rows.filter(l=>["expense","vehicle","travel"].includes(l.type)).reduce((n,l)=>n+l.amount,0)}})
}
function c23CashPanel(){
 const rows=c23Cashflow(S.logs,czDays(7,date())),n=rows.reduce((sum,r)=>sum+r.income-r.outflow,0);
 return '<div class="card"><h2>Seven-day recorded cash flow</h2><div class="metric">'+esc(money(n))+'</div><small>Recorded net cash movement, not a bank balance.</small>'+rows.map(r=>'<div class="list row"><span>'+esc(r.day.slice(5))+'</span><span>'+esc("+"+money(r.income)+" / −"+money(r.outflow))+'</span></div>').join("")+'<small>Includes labeled transfers and debt payments as recorded outflows. Missing transactions affect results.</small></div>'
}
function c23ResearchPanel(){
 return '<div class="card"><h2>Free public research</h2><p>Look up Wikipedia excerpts and Crossref publication records directly from GitHub Pages. A failed source is reported separately. Results are saved with links in your encrypted research library.</p><button data-c23="research">Search a public topic</button> <button data-c23="report">Export latest research report</button><small>Voice: “Search online for solar eclipses.” No paid provider is enabled. General web coverage is limited.</small></div>'
}
async function c23SelfCheck(){
 const checks=[],test=(name,fn)=>{try{checks.push({name,ok:fn()===true})}catch{checks.push({name,ok:false})}};
 const day="2027-01-01",rule={id:"sample",title:"Example task",start:day,repeat:"weekly",enabled:true,generated:[day]};
 test("Recurring schedule and duplicate protection",()=>c23Occurrences(rule,day,14).join(",")==="2027-01-08");
 test("Local task parser",()=>c14Parse("Create a task to stretch tomorrow",new Date(2027,0,1,8))?.date==="2027-01-02");
 test("Local reminder parser",()=>c14Parse("Remind me to stretch in five minutes",new Date(2027,0,1,8))?.time==="08:05");
 test("Local memory recall",()=>c14Recall("favorite color",[{title:"Preference",text:"my favorite color is gold"}])[0]?.text.endsWith("gold"));
 test("Unsafe source blocked",()=>c23SafeSource({title:"Sample",url:"javascript:alert(1)"})===null);
 test("Finance arithmetic",()=>c23Cashflow([{date:day,type:"income",amount:100},{date:day,type:"expense",amount:20}],[day])[0].outflow===20);
 test("Missing wellness records remain unknown",()=>c23Coverage([],"water",64,[day]).rows[0].value===null);
 test("Document export",()=>c22Xlsx([["Task","Date"],["Example",day]])[0]===80);
 try{const k=await crypto.subtle.generateKey({name:"AES-GCM",length:256},false,["encrypt","decrypt"]),iv=crypto.getRandomValues(new Uint8Array(12)),plain=new TextEncoder().encode("Compass synthetic test"),cipher=await crypto.subtle.encrypt({name:"AES-GCM",iv},k,plain),out=await crypto.subtle.decrypt({name:"AES-GCM",iv},k,cipher);checks.push({name:"Device encryption round trip",ok:new TextDecoder().decode(out)==="Compass synthetic test"})}catch{checks.push({name:"Device encryption round trip",ok:false})}
 return checks
}
function c23ReleasePanel(){
 const web=typeof navigator!=="undefined",standalone=web&&(navigator.standalone===true||typeof matchMedia==="function"&&matchMedia("(display-mode: standalone)").matches);
 return '<div class="card"><h2>Release verification</h2><p>Compass '+c23Version+' · '+esc(standalone?"Home Screen app":"Browser app")+'</p><button data-c23="checks">Run local synthetic checks</button>'+ (c23Checks?cxList(c23Checks,r=>'<div class="list row"><span>'+esc(r.name)+'</span><strong>'+ (r.ok?"Passed":"Failed")+'</strong></div>'):'<p>No checks run in this session.</p>')+'<p>Checks do not modify your personal records or contact providers. They are not an independent security audit or proof of live integration success.</p><p><strong>iPhone:</strong> Safari → Share → Add to Home Screen. Native Face ID, HealthKit, widgets and CarPlay need a signed iOS app; background push and cloud need a configured backend.</p><p><strong>Migration:</strong> Export an encrypted backup from the old website and import into this one with the original passphrase. Reconnect the backend separately. Browser origins do not share vault storage.</p><button data-act="export">Export encrypted backup</button> <button data-page="settings">Connection and restore settings</button></div>'
}
const c23Tools=c15AssistantTools;c15AssistantTools=function(){return c23Tools()+c23ResearchPanel()+c23RecurringPanel()};
const c23Auto=czAutomation;czAutomation=function(){return c23Auto()+c23RecurringPanel()};
const c23Health=czHealth;czHealth=function(){return c23Health()+c23WellnessPanel()};
const c23Cash=cash;cash=function(){return c23Cash()+c23CashPanel()};
const c23Settings=settings;settings=function(){return c23Settings()+c23ReleasePanel()};
c15Direct.push(["assistant","Free public research","Wikipedia Crossref search online","⌕","Free public research"],["automation","Recurring tasks","daily weekly task rules","◎","Recurring tasks"],["settings","Release verification","synthetic tests migration native iPhone","⚙","Release verification"]);
const c23Disconnect=c8Disconnect;c8Disconnect=function(){c23Abort?.abort();c23Checks=null;return c23Disconnect()};
document.addEventListener("visibilitychange",()=>{if(document.hidden)c23Abort?.abort()});
const c23Cmd=command;command=async function(raw){
 if(!S)return;
 const st=S,t=c18Text(String(raw)),m=t.match(/^(?:search online for|public research on|search public sources for)\s+(.+)$/i);
 if(!m)return c23Cmd(raw);
 try{await c23Research(m[1],true)}catch(e){if(S===st){const message="Public search not saved: "+String(e.message||"Provider unavailable").slice(0,180);S.chat.push({role:"compass",text:message});try{await persist()}catch{}render();toast(message)}}
};
document.addEventListener("click",async e=>{
 const b=e.target.closest("[data-c23]");if(!S||!b)return;const st=S,id=b.dataset.id;
 try{switch(b.dataset.c23){
 case "research":form("Free public research",'<label>Public topic<textarea name="q" required maxlength="300"></textarea></label>',async d=>{if(S===st)await c23Research(d.get("q"))});break;
 case "report":{const r=c11().research.filter(v=>v.status==="Complete"&&v.answer).at(-1);if(!r)throw Error("No completed research.");if(confirm("Export this unencrypted research report?"))c19Download("compass-research-"+date()+".txt",r.question+"\n\n"+r.answer+"\n\n"+c11Sources(r.sources).map(s=>s.title+"\n"+s.url).join("\n\n"),"text/plain");break}
 case "rule":form("Recurring task rule",field("Task","title","text","","required maxlength='140'")+field("First date","start","date",date(),"required")+selection("Repeat","repeat",["daily","weekly"],"daily"),async d=>{if(S!==st)return;const r=c23Rule(d.get("title"),d.get("start"),d.get("repeat"));await c23LocalChange(x=>{if(x.rules.length>=30||x.rules.some(v=>cmNorm(v.title)===cmNorm(r.title)&&v.start===r.start&&v.repeat===r.repeat))throw Error("Duplicate rule or rule limit reached.");x.rules.push(r)})});break;
 case "generate":{const r=c23().rules.find(v=>v.id===id);if(!r)break;const days=c23Occurrences(r,date());if(!days.length)throw Error("No new occurrences in the next 14 days.");if(!confirm("Create up to "+days.length+" local tasks?\n"+days.join("\n")))break;await c23LocalChange(x=>{const v=x.rules.find(z=>z.id===id);if(!v)throw Error("Rule no longer exists");c23Generate(v,date(),S.tasks)});break}
 case "toggle":await c23LocalChange(x=>{const v=x.rules.find(z=>z.id===id);if(v)v.enabled=!v.enabled});break;
 case "remove":if(confirm("Remove the recurrence rule? Existing tasks will remain."))await c23LocalChange(x=>{x.rules=x.rules.filter(z=>z.id!==id)});break;
 case "checks":{const r=await c23SelfCheck();if(S===st){c23Checks=r;render()}break}
 }}catch(err){if(S===st)toast(String(err.message||"Action failed").slice(0,180))}
});


/* Read-only personal briefing and voice diagnostics for the web release. */
function c23VoiceCapabilities(n=typeof navigator==="undefined"?{}:navigator,w=typeof window==="undefined"?{}:window){
 return {recognition:!!(w.SpeechRecognition||w.webkitSpeechRecognition),playback:!!w.speechSynthesis,microphone:typeof n.mediaDevices?.getUserMedia==="function",secure:typeof isSecureContext==="boolean"?isSecureContext:null,installed:n.standalone===true||(typeof matchMedia==="function"&&matchMedia("(display-mode: standalone)").matches)}
}
function c23VoicePanel(){
 const a=c23VoiceCapabilities();
 return '<div class="card"><h2>Voice readiness</h2><p>'+esc(Object.entries(a).map(([k,v])=>k+": "+(v===null?"unknown":v?"available":"not detected")).join(" · "))+'</p><small>Browser feature detection only, not a microphone permission or device playback test. Voice runs while unlocked and visible. Background voice and reliable simultaneous speech need native support.</small></div>'
}
function c23Brief(){
 const day=date(),days=czDays(7,day),tasks=S.tasks.filter(t=>!t.done&&t.date<=day).sort((a,b)=>a.date.localeCompare(b.date));
 const events=cx().events.filter(e=>e.day===day).sort((a,b)=>String(a.time).localeCompare(String(b.time)));
 const coverage=c23Coverage(S.logs,"water",S.settings.water,days),protein=c23Coverage(S.logs,"meal",S.settings.protein,days),cash=c23Cashflow(S.logs,days);
 return "Your local briefing for "+day+". "+tasks.length+" open tasks due today or earlier"+(tasks.length?". First: "+tasks.slice(0,3).map(t=>t.title).join("; "):"")+". "+events.length+" local calendar blocks"+(events.length?". First: "+events[0].title+" at "+events[0].time:"")+". Water target reached on "+coverage.met+" of "+coverage.recorded+" logged days. Protein target reached on "+protein.met+" of "+protein.recorded+" logged days. Seven-day recorded net cash flow: "+money(cash.reduce((n,r)=>n+r.income-r.outflow,0))+". Unlogged data and external calendars are not included."
}
function c23RuleIntent(raw){
 const t=c18Text(String(raw)),m=t.match(/^(?:create|add|set) (?:a )?recurring task (?:to )?(.+?) (every day|daily|every week|weekly)$/i);
 return m?{title:m[1],repeat:/week/i.test(m[2])?"weekly":"daily"}:null
}
async function c23LocalReply(raw,reply){
 const st=S,items=[{role:"you",text:raw},{role:"compass",text:reply}];S.chat.push(...items);
 try{await persist();if(S===st)render()}catch(e){if(S===st){S.chat=S.chat.filter(v=>!items.includes(v));render()}throw e}
}
const c23ReadCmd=command;command=async function(raw){
 if(!S)return;
 const st=S,t=c18Text(String(raw)),rule=c23RuleIntent(raw);
 try{
  if(rule){if(cmSensitive(rule.title))throw Error("Use the private local form for sensitive information.");
   const v=c23Rule(rule.title,date(),rule.repeat);
   await c23LocalChange(x=>{if(x.rules.length>=30||x.rules.some(a=>cmNorm(a.title)===cmNorm(v.title)&&a.start===v.start&&a.repeat===v.repeat))throw Error("Duplicate rule or rule limit reached.");x.rules.push(v)});
   if(S===st)await c23LocalReply(String(raw),"Recurring rule saved. Open Recurring tasks to review and generate the next 14 days.");return
  }
  if(/^(?:list|show)(?: my)? recurring tasks$/i.test(t)){const rows=c23().rules.filter(r=>r.enabled);await c23LocalReply(String(raw),rows.length?"Active recurring task rules: "+rows.map(r=>r.title+" "+r.repeat).join("; "):"No active recurring task rules.");return}
  if(/^(?:give me |read me |show me )?(?:my )?(?:local briefing|weekly progress briefing|weekly progress report)$/i.test(t)){await c23LocalReply(String(raw),c23Brief());return}
  return c23ReadCmd(raw)
 }catch(e){if(S===st)toast(String(e.message||"Local command failed").slice(0,180))}
};
const c23VoiceSettings=settings;settings=function(){return c23VoiceSettings()+c23VoicePanel()};
c15Direct.push(["settings","Voice readiness","microphone browser playback detection","◉","Voice readiness"]);
function c23ValidReleaseData(v){
 const x=v?.compass?.releasePlus;if(x===undefined)return true;
 if(!x||typeof x!=="object"||Array.isArray(x)||!Array.isArray(x.rules)||x.rules.length>30)return false;
 const ids=new Set();
 return x.rules.every(r=>r&&typeof r.id==="string"&&r.id.length>0&&r.id.length<=100&&!ids.has(r.id)&&ids.add(r.id)&&typeof r.title==="string"&&r.title.trim().length>0&&r.title.length<=140&&validDay(r.start)&&["daily","weekly"].includes(r.repeat)&&typeof r.enabled==="boolean"&&Array.isArray(r.generated)&&r.generated.length<=90&&r.generated.every(d=>validDay(d)&&d>=r.start)&&new Set(r.generated).size===r.generated.length)
}
const c23VaultValidator=czVaultValid;czVaultValid=function(v){return c23VaultValidator(v)&&c23ValidReleaseData(v)};


/* Compass 1.7 independent tools. Local, approval-gated writes; no external account access. */
const c24Version="1.9";
let c24Busy=false,c24DebtResult=null,c24VoiceRetries=0,c24VoiceLast=0;
function c24(){const x=cx().independentTools??={};x.reports??=[];x.researchReviews??=[];x.autoReports??=false;x.feedback??=[];return x}
function c24Ready(){return !!S&&c22Idle()&&!c23Busy&&!c24Busy&&!c7Rotating&&!c7Conflict}
async function c24Change(fn){
 if(!c24Ready())throw Error("Finish the current operation first.");
 const st=S,before=JSON.stringify(c24()),memories=cx().memories.slice(),oldTasks=S.tasks.slice();
 c24Busy=true;c22Busy=true;
 try{const result=fn(c24());await persist();if(S===st)render();return result}
 catch(e){if(S===st){cx().independentTools=JSON.parse(before);cx().memories=memories;S.tasks=oldTasks;render()}throw e}
 finally{c24Busy=false;c22Busy=false}
}
function c24ResearchRows(research){
 return research.filter(r=>r&&r.status==="Complete"&&typeof r.id==="string").slice(-20).reverse().map(r=>({id:r.id,question:String(r.question||"").slice(0,300),sources:c11Sources(r.sources).filter(v=>{try{const u=new URL(v.url);return u.protocol==="https:"&&!u.username&&!u.password}catch{return false}})}))
}
function c24Review(r,claim,verdict,links){
 const text=c11Title(claim,350),allowed=new Set(r.sources.map(s=>s.url)),selected=[...new Set(links)];
 if(!["Unverified","Supported by reviewed sources","Conflicting sources"].includes(verdict)||!selected.length||selected.some(url=>!allowed.has(url)))throw Error("Select source links from this research record.");
 if(verdict!=="Unverified"&&new Set(selected.map(url=>new URL(url).hostname)).size<2)throw Error("Review at least two distinct source domains for this label.");
 return {id:uid(),researchId:r.id,question:r.question,claim:text,verdict,links:selected,day:date()}
}
function c24ResearchPanel(){
 const rows=c24ResearchRows(c11().research),reviews=c24().researchReviews;
 return '<div class="card"><h2>Evidence review</h2><p>Compare cited sources and record your own assessment. Different domains are not proof of independence. Compass never labels uninspected source snippets as verified facts.</p>'+cxList(rows,r=>'<div class="list"><h3>'+esc(r.question)+'</h3>'+r.sources.map(s=>'<p><a target="_blank" rel="noopener noreferrer" href="'+esc(s.url)+'">'+esc(s.title)+'</a></p>').join("")+'<button data-c24="review" data-id="'+esc(r.id)+'">Record source review</button></div>','No completed research yet.')+cxList(reviews.slice(-10).reverse(),r=>'<div class="list"><strong>'+esc(r.verdict)+'</strong><p>'+esc(r.claim)+'</p><small>'+esc(r.day+" · "+r.links.length+" cited links")+'</small><p>'+r.links.map(u=>'<a target="_blank" rel="noopener noreferrer" href="'+esc(u)+'">'+esc(new URL(u).hostname)+'</a>').join(" · ")+'</p><button data-c24="rememberReview" data-id="'+esc(r.id)+'">Save cited note to memory</button></div>','No assessments saved.')+'</div>'
}
function c24Reschedule(tasks,today,target){
 if(!validDay(today)||!validDay(target)||target<today||target>c7DayOffset(today,30))throw Error("Choose a date within the next 30 days.");
 return tasks.filter(t=>!t.done&&t.date<today).slice(0,20).filter(t=>!tasks.some(v=>v.id!==t.id&&!v.done&&v.date===target&&cmNorm(v.title)===cmNorm(t.title))).map(t=>({id:t.id,title:t.title,from:t.date,to:target}))
}
function c24ApplyReschedule(tasks,plan){
 const ids=new Set();for(const p of plan){const current=tasks.find(t=>t.id===p.id);if(ids.has(p.id)||!current||current.done||current.date!==p.from||current.title!==p.title||!validDay(p.to)||tasks.some(t=>t.id!==p.id&&!t.done&&t.date===p.to&&cmNorm(t.title)===cmNorm(p.title)))throw Error("Task list changed; create another preview.");ids.add(p.id)}
 const keys=new Set();for(const p of plan){const k=p.to+"|"+cmNorm(p.title);if(keys.has(k))throw Error("Preview would create duplicate tasks. Reschedule individually.");keys.add(k)}
 return tasks.map(t=>ids.has(t.id)?{...t,date:plan.find(p=>p.id===t.id).to}:t)
}
function c24PlanPanel(){
 const n=S.tasks.filter(t=>!t.done&&t.date<date()).length;
 return '<div class="card"><h2>Overdue task recovery</h2><p>'+n+' unfinished past-due tasks. Preview a new due date for up to 20 records. Linked task IDs remain unchanged; no events, reminders or external calendar entries are modified.</p><button data-c24="reschedule">Preview overdue task reschedule</button></div>'
}
function c24DebtPlan(balance,apr,payment,extra=0){
 if(![balance,apr,payment,extra].every(Number.isFinite)||balance<=0||balance>100000000||apr<0||apr>100||payment<=0||payment>100000000||extra<0||extra>100000000)throw Error("Enter a positive balance and payment, and an APR from 0 to 100.");
 let cents=Math.round(balance*100),interest=0,paid=0;const monthly=apr/1200,pay=Math.round((payment+extra)*100);
 if(pay<=0||cents<=0)throw Error("Use dollar amounts of at least one cent.");
 for(let month=1;month<=600;month++){const charge=Math.round(cents*monthly),due=cents+charge;if(pay<=charge)return {months:null,interest:null,total:null,reason:"Payment does not exceed monthly interest."};const actual=Math.min(pay,due);interest+=charge;paid+=actual;cents=due-actual;if(cents===0)return {months:month,interest:interest/100,total:paid/100,reason:null}}
 return {months:null,interest:null,total:null,reason:"Balance remains after the 50-year modeling limit."}
}
function c24RecurringCandidates(logs,today){
 const start=c7DayOffset(today,-120),groups=new Map();
 for(const l of logs){if(!l||!["expense"].includes(l.type)||!validDay(l.date)||l.date<start||l.date>today||!Number.isFinite(l.amount)||l.amount<=0)continue;const merchant=String(l.note||"").trim();if(!merchant||merchant.length>100||cmSensitive(merchant))continue;
 const key=cmNorm(merchant);if(!key)continue;const a=groups.get(key)||[];a.push({day:l.date,amount:l.amount,merchant});groups.set(key,a)}
 const result=[];for(const a of groups.values()){const rows=a.sort((x,y)=>x.day.localeCompare(y.day));if(rows.length<3||new Set(rows.map(x=>x.day)).size!==rows.length)continue;
 const amounts=rows.map(x=>x.amount),avg=amounts.reduce((n,v)=>n+v,0)/amounts.length;if(amounts.some(v=>Math.abs(v-avg)>Math.max(1,avg*.05)))continue;
 const gaps=rows.slice(1).map((r,i)=>(Date.parse(r.day)-Date.parse(rows[i].day))/86400000),weekly=gaps.every(v=>v>=6&&v<=8),monthly=gaps.every(v=>v>=27&&v<=33);
 if(weekly||monthly)result.push({merchant:rows[0].merchant,cycle:weekly?"weekly":"monthly",count:rows.length,amount:Math.round(avg*100)/100,last:rows.at(-1).day})}
 return result.sort((a,b)=>b.count-a.count||a.merchant.localeCompare(b.merchant)).slice(0,20)
}
function c24FinancePanel(){
 const rows=c24RecurringCandidates(S.logs,date());
 return '<div class="card"><h2>Debt and recurring expense review</h2><p>Model a fixed-rate debt with your stated monthly payment. Estimates exclude fees and changing rates.</p><button data-c24="debt">Compare extra debt payments</button>'+(c24DebtResult?'<p style="white-space:pre-wrap">'+esc(c24DebtResult)+'</p>':'')+'<h3>Possible recurring expenses</h3><small>Three or more similar recorded amounts with a weekly or monthly interval. Candidates are not verified subscriptions or bills.</small>'+cxList(rows,r=>'<div class="list"><strong>'+esc(r.merchant)+'</strong><p>'+esc(money(r.amount)+" · "+r.cycle+" · "+r.count+" recorded charges")+'</p></div>','No recurring candidates found in the last 120 days.')+'</div>'
}
function c24CompareWeeks(logs,today){
 const current=czDays(7,today),previous=czDays(7,c7DayOffset(today,-7));
 const metric=(days,type,mode="sum")=>{const data=c23Coverage(logs,type,0,days),rows=data.rows.filter(r=>r.value!==null);if(!rows.length)return {value:null,days:0};const value=rows.reduce((n,r)=>n+r.value,0);return {value:mode==="average"?value/rows.length:value,days:rows.length}};
 return [["Workout minutes","workout","sum"],["Recorded smoking sessions","smoke","sum"],["Water per logged day","water","average"],["Protein per logged day","meal","average"],["Sleep per logged day","sleep","average"],["Mood per recorded day","mood","last"]].map(([name,type,mode])=>{
  if(mode==="last"){const mood=days=>{const values=days.map(day=>logs.filter(l=>l.type==="mood"&&l.date===day&&Number.isFinite(l.amount)&&l.amount>=0&&l.amount<=10).at(-1)?.amount).filter(Number.isFinite);return {value:values.length?values.reduce((n,v)=>n+v,0)/values.length:null,days:values.length}};return {name,type,current:mood(current),previous:mood(previous)}}
  return {name,type,current:metric(current,type,mode),previous:metric(previous,type,mode)}
 })
}
function c24TrendText(r){
 const fmt=v=>v.value===null?"not logged":Number(v.value.toFixed(1))+" ("+v.days+"/7 days logged)";
 return r.name+": "+fmt(r.previous)+" → "+fmt(r.current);
}
function c24WellnessPanel(){
 return '<div class="card"><h2>Personal progress trends</h2>'+c24CompareWeeks(S.logs,date()).map(r=>'<div class="list">'+esc(c24TrendText(r))+'</div>').join("")+'<small>Missing records are unknown. A change in logged totals may reflect inconsistent logging rather than a real change. Not a diagnosis or a treatment recommendation.</small></div>'
}
function c24GoalReview(goals,today){
 return goals.filter(g=>Number.isFinite(g.progress)&&Number.isFinite(g.target)&&g.target>0).map(g=>({title:g.title,pct:Math.max(0,Math.min(100,Math.round(g.progress/g.target*100))),remaining:Math.max(0,g.target-g.progress),day:validDay(g.date)?g.date:null,overdue:validDay(g.date)&&g.date<today&&g.progress<g.target})).sort((a,b)=>Number(b.overdue)-Number(a.overdue)||(a.day||"9999").localeCompare(b.day||"9999"))
}
function c24Report(period,day=date()){
 const days=czDays(period==="weekly"?7:1,day),range=new Set(days),rows=c23Cashflow(S.logs,days),incoming=rows.reduce((n,r)=>n+r.income,0),outgoing=rows.reduce((n,r)=>n+r.outflow,0);
 const open=S.tasks.filter(t=>!t.done&&t.date<=day),due=S.tasks.filter(t=>range.has(t.date)),goals=c24GoalReview(S.goals,day);
 const body=[(period==="weekly"?"Weekly":"Daily")+" local review · "+days[0]+" to "+day,"Tasks due in period: "+due.length+"; marked complete: "+due.filter(t=>t.done).length+"; outstanding through today: "+open.length,"Recorded income "+money(incoming)+"; outflow "+money(outgoing)+"; net "+money(incoming-outgoing),"Financial totals are local records, not current bank balances.",...goals.slice(0,10).map(g=>"Goal: "+g.title+" · "+g.pct+"%"+(g.overdue?" · overdue":"")),...(period==="weekly"?c24CompareWeeks(S.logs,day).map(c24TrendText):["Water: "+total("water",day)+" recorded oz","Protein: "+total("meal",day)+" recorded g"]),"Unrecorded activity is not included. Review before sharing."].join("\n");
 return {id:uid(),title:(period==="weekly"?"Weekly":"Daily")+" Compass report",date:day,period,body}
}
function c24ReportsPanel(){
 const x=c24();
 return '<div class="card"><h2>Local report history</h2><p>Generate daily and weekly reports from recorded tasks, goals, finances and wellness. Automatic snapshots run only while unlocked and visible, with no network use.</p><button data-c24="daily">Generate daily report</button> <button data-c24="weekly">Generate weekly report</button> <button data-c24="auto">'+(x.autoReports?"Disable":"Enable")+' automatic reports</button>'+cxList(x.reports.slice(-8).reverse(),r=>'<div class="list"><h3>'+esc(r.title+" · "+r.date)+'</h3><details><summary>Read report</summary><p style="white-space:pre-wrap">'+esc(r.body)+'</p></details><button data-c24="reportExport" data-id="'+esc(r.id)+'">Export DOCX</button></div>','No report snapshots saved.')+'</div>'
}
function c24StoreReport(x,r){const prior=x.reports.find(v=>v.period===r.period&&v.date===r.date);if(prior)x.reports=x.reports.filter(v=>v!==prior);x.reports.push(r);x.reports=x.reports.slice(-28)}
async function c24ReportTick(){
 if(!S||document.hidden||!c24Ready()||$( "modal").open||!c24().autoReports)return;
 const day=date(),now=new Date();if(now.getHours()<20)return;
 const periods=["daily",...(now.getDay()===0?["weekly"]:[])].filter(p=>!c24().reports.some(r=>r.period===p&&r.date===day));
 if(!periods.length)return;
 try{await c24Change(x=>periods.forEach(p=>c24StoreReport(x,c24Report(p,day))));toast("Local review saved.")}catch{}
}
setInterval(()=>void c24ReportTick(),60000);
function c24SearchDocs(rows,q){
 const terms=[...new Set(cmNorm(q).split(" ").filter(t=>t.length>=2))].slice(0,12);
 if(!terms.length)return [];
 return rows.map(r=>{const title=cmNorm(r.name),body=cmNorm(r.text),score=terms.reduce((n,t)=>n+(title.includes(t)?3:0)+(body.includes(t)?1:0),0);return {id:r.id,name:r.name,score}}).filter(r=>r.score>0).sort((a,b)=>b.score-a.score||a.name.localeCompare(b.name)).slice(0,12)
}
let c24DocQuery="";
function c24DocPanel(){
 const rows=c24DocQuery?c24SearchDocs(c22().documents,c24DocQuery):[];
 return '<div class="card"><h2>Document finder</h2><p>Search encrypted text extracts by name and contents. No files are uploaded.</p><button data-c24="docSearch">Find saved documents</button>'+(c24DocQuery?cxList(rows,r=>'<div class="list"><span>'+esc(r.name)+'</span><button data-c22="openDoc" data-id="'+esc(r.id)+'">Open extract</button></div>','No matching documents.'):'')+'</div>'
}
function c24VerifyEnvelope(raw){
 if(typeof raw!=="string"||raw.length>4500000)throw Error("Invalid vault envelope.");
 const v=JSON.parse(raw);if(v.v!==1||typeof v.salt!=="string"||typeof v.iv!=="string"||typeof v.data!=="string"||unb(v.salt).length!==16||unb(v.iv).length!==12)throw Error("Invalid encryption envelope.");return v
}
async function c24VerifyBackup(){
 const st=S,k=key,raw=localStorage.getItem(K),v=c24VerifyEnvelope(raw),plain=await crypto.subtle.decrypt({name:"AES-GCM",iv:unb(v.iv)},k,unb(v.data));if(S!==st||key!==k)return;
 if(!czVaultValid(JSON.parse(D.decode(plain))))throw Error("Stored vault schema is invalid.");toast("Current encrypted vault decrypted and validated. No data was restored or changed.")
}
function c24StylePanel(){
 return '<div class="card"><h2>Feedback and communication style</h2><p>Explicit preferences only. Compass does not infer psychological traits or change personality without permission.</p><button data-c24="feedback">Save a response preference</button>'+cxList(c24().feedback.slice(-5).reverse(),r=>'<div class="list">'+esc(r.style+" · "+r.day)+'</div>','No response preferences recorded.')+'</div>'
}
function c24SecurityPanel(){return '<div class="card"><h2>Local recovery verification</h2><p>Decrypt and validate the current encrypted record using the unlocked key. Does not overwrite data or verify an independent backup.</p><button data-c24="backupCheck">Validate current encrypted vault</button><small>Version '+c24Version+' · independent audit still outstanding.</small></div>'}
const c24Tools=c15AssistantTools;c15AssistantTools=function(){return c24Tools()+c24ResearchPanel()+c24DocPanel()+c24StylePanel()};
const c24Auto=czAutomation;czAutomation=function(){return c24Auto()+c24PlanPanel()+c24ReportsPanel()};
const c24Cash=cash;cash=function(){return c24Cash()+c24FinancePanel()};
const c24Health=czHealth;czHealth=function(){return c24Health()+c24WellnessPanel()};
const c24Settings=settings;settings=function(){return c24Settings()+c24SecurityPanel()};
c15Direct.push(["assistant","Evidence review","source verification citations","⌕","Evidence review"],["assistant","Document finder","search file text library","▤","Document finder"],["automation","Overdue task recovery","reschedule unfinished tasks","◎","Overdue task recovery"],["automation","Local report history","daily weekly reports","▤","Local report history"],["money","Debt and recurring expense review","debt payoff subscriptions","$","Debt and recurring expense review"],["settings","Local recovery verification","backup validate encrypted vault","⚙","Local recovery verification"]);
const c24Disconnect=c8Disconnect;c8Disconnect=function(){c24DebtResult=null;c24DocQuery="";c24VoiceRetries=0;return c24Disconnect()};
const c24Fail=cvFail;cvFail=function(g,message){
 const now=Date.now();if(now-c24VoiceLast>120000)c24VoiceRetries=0;c24VoiceLast=now;
 if(cvCan(g)&&/Microphone unavailable: (network|aborted|no-speech)\./i.test(message)&&c24VoiceRetries<2){c24VoiceRetries++;cvStatus("Speech service interrupted. Retrying "+c24VoiceRetries+"/2.");cvSchedule(g,1000*c24VoiceRetries);return}
 return c24Fail(g,message)
};
function c24ValidData(v){
 const x=v?.compass?.independentTools;if(x===undefined)return true;
 if(!x||typeof x!=="object"||Array.isArray(x)||typeof x.autoReports!=="boolean"||!Array.isArray(x.reports)||x.reports.length>28||!Array.isArray(x.researchReviews)||x.researchReviews.length>40||!Array.isArray(x.feedback)||x.feedback.length>30)return false;
 const txt=(s,n)=>typeof s==="string"&&s.length>0&&s.length<=n;
 return x.reports.every(r=>r&&txt(r.id,100)&&txt(r.title,150)&&txt(r.body,12000)&&validDay(r.date)&&["daily","weekly"].includes(r.period))&&x.feedback.every(r=>r&&["balanced","concise","analytical","supportive"].includes(r.style)&&validDay(r.day))&&x.researchReviews.every(r=>r&&txt(r.id,100)&&txt(r.researchId,100)&&txt(r.question,300)&&txt(r.claim,350)&&validDay(r.day)&&["Unverified","Supported by reviewed sources","Conflicting sources"].includes(r.verdict)&&Array.isArray(r.links)&&r.links.length>=1&&r.links.length<=20&&r.links.every(u=>{try{return typeof u==="string"&&u.length<2000&&new URL(u).protocol==="https:"&&!new URL(u).username&&!new URL(u).password}catch{return false}}))
}
const c24ValidBase=czVaultValid;czVaultValid=function(v){return c24ValidBase(v)&&c24ValidData(v)};
document.addEventListener("click",async e=>{
 const b=e.target.closest("[data-c24]");if(!S||!b)return;const st=S,id=b.dataset.id;
 try{switch(b.dataset.c24){
 case "review":{const r=c24ResearchRows(c11().research).find(v=>v.id===id);if(!r||!r.sources.length)throw Error("No cited sources.");form("Record evidence assessment",'<label>Claim<textarea name="claim" required maxlength="350"></textarea></label>'+selection("Your assessment","verdict",["Unverified","Supported by reviewed sources","Conflicting sources"],"Unverified")+r.sources.map((s,i)=>'<label><input type="checkbox" name="source'+i+'"> '+esc(s.title)+'</label>').join(""),async d=>{if(S!==st)return;const v=c24Review(r,d.get("claim"),d.get("verdict"),r.sources.filter((_,i)=>d.has("source"+i)).map(s=>s.url));await c24Change(x=>{if(x.researchReviews.length>=40)throw Error("Review limit reached.");x.researchReviews.push(v)})});break}
 case "rememberReview":{const r=c24().researchReviews.find(v=>v.id===id);if(!r||!confirm("Save this assessment as a cited research note, not a personal fact?"))break;await c24Change(()=>{if(cx().memories.length>=500)throw Error("Memory limit reached.");const text=("Research assessment ("+r.verdict+"): "+r.claim).slice(0,500);if(cx().memories.some(m=>m.reviewId===r.id))throw Error("Review already saved.");cx().memories.push({id:uid(),title:"Research note",text,day:date(),source:"research-review",reviewId:r.id,sources:r.links.slice()})});break}
 case "reschedule":form("Preview overdue task changes",field("New due date","target","date",date(),"required min='"+date()+"'"),async d=>{if(S!==st)return;const plan=c24Reschedule(S.tasks,date(),String(d.get("target")));if(!plan.length)throw Error("No eligible overdue tasks.");if(!confirm("Move "+plan.length+" tasks?\n"+plan.map(p=>p.title+": "+p.from+" → "+p.to).join("\n")))return;await c24Change(()=>{S.tasks=c24ApplyReschedule(S.tasks,plan)})});break;
 case "debt":form("Debt payment scenario",field("Balance ($)","balance","number","","required min='.01' step='.01'")+field("APR (%)","apr","number",0,"required min='0' max='100' step='.01'")+field("Monthly payment ($)","pay","number","","required min='.01' step='.01'")+field("Extra monthly payment ($)","extra","number",0,"required min='0' step='.01'"),async d=>{if(S!==st)return;const a=Number(d.get("balance")),r=Number(d.get("apr")),p=Number(d.get("pay")),x=Number(d.get("extra")),base=c24DebtPlan(a,r,p),plus=c24DebtPlan(a,r,p,x),format=v=>v.months===null?v.reason:v.months+" months; "+money(v.interest)+" interest; "+money(v.total)+" total";c24DebtResult="Base: "+format(base)+"\nWith extra: "+format(plus);render()});break;
 case "daily":case "weekly":await c24Change(x=>c24StoreReport(x,c24Report(b.dataset.c24)));break;
 case "auto":await c24Change(x=>{x.autoReports=!x.autoReports});break;
 case "reportExport":{const r=c24().reports.find(v=>v.id===id);if(r&&confirm("Export this private report as an unencrypted DOCX?"))c19Download("compass-"+r.period+"-"+r.date+".docx",c22Docx(r),"application/vnd.openxmlformats-officedocument.wordprocessingml.document");break}
 case "docSearch":form("Find saved documents",field("Keywords","q","text","","required maxlength='100'"),async d=>{if(S===st){c24DocQuery=String(d.get("q")).trim().slice(0,100);render()}});break;
 case "feedback":form("Response preference",selection("Preferred style","style",["balanced","concise","analytical","supportive"],c19().style),async d=>{if(S!==st)return;const style=String(d.get("style"));if(!["balanced","concise","analytical","supportive"].includes(style))throw Error("Invalid style");const previous=c19().style;try{await c24Change(x=>{c19().style=style;x.feedback.push({style,day:date()});x.feedback=x.feedback.slice(-30)})}catch(e){if(S===st)c19().style=previous;throw e}});break;
 case "backupCheck":await c24VerifyBackup();break;
 }}catch(err){if(S===st)toast(String(err.message||"Operation failed").slice(0,180))}
});


/* Compass 1.8: explicit memory resolution, bounded public research queue,
   fitness planning, local PDF extraction and backup checks. */
let c25Busy=false,c25Controller=null,c25Training=null;
function c25(){return cx().completion??={researchJobs:[]}}
function c25Favorite(raw){
 const t=c14Text(raw).replace(/^remember (?:that )?/i,""),m=t.match(/^my favorite ([\p{L}][\p{L} -]{0,60}) is (.{1,150})$/iu);
 if(!m||cmSensitive(t)||/[?]/.test(raw))return null;
 return {key:cmNorm("favorite "+m[1]),text:t}
}
function c25MemoryGroups(rows){
 const groups=new Map();
 for(const r of rows){const k=c25Favorite(r.text);if(!k||typeof r.id!=="string")continue;const a=groups.get(k.key)||[];a.push(r);groups.set(k.key,a)}
 return [...groups].filter(([,a])=>new Set(a.map(r=>cmNorm(r.text))).size>1)
}
function c25Resolve(rows,selected,expected){
 const keep=rows.find(r=>r.id===selected),k=keep&&c25Favorite(keep.text);if(!k)throw Error("Memory changed.");
 const group=rows.filter(r=>c25Favorite(r.text)?.key===k.key);
 if(group.length!==expected.length||group.some(r=>!expected.some(a=>a.id===r.id&&a.text===r.text)))throw Error("Memory changed; review again.");
 const remove=new Set(group.filter(r=>r.id!==selected).map(r=>r.id));
 return rows.filter(r=>!remove.has(r.id))
}
function c25MemoryPanel(){
 return '<div class="card"><h2>Memory conflict review</h2><p>Conflicting favorite preferences are shown together rather than guessed. Pick the current statement to keep; the alternatives are removed only after approval.</p>'+cxList(c25MemoryGroups(cx().memories),([k,rows])=>'<div class="list"><h3>'+esc(k)+'</h3>'+rows.map(r=>'<p>'+esc(r.text)+' <button data-c25="resolve" data-id="'+esc(r.id)+'">Keep this statement</button></p>').join("")+'</div>','No conflicting favorite preferences detected.')+'</div>'
}
const c25RecallBase=c14Recall;c14Recall=function(q,rows){
 const key=cmNorm(q).replace(/^(?:my|the)\s+/,"").trim(),g=c25MemoryGroups(rows).find(([k])=>k===key);
 return g?g[1].slice(-5):c25RecallBase(q,rows)
};
function c25ResearchJob(topic,repeat,day){
 const query=c23PublicQuery(topic);if(!["daily","weekly"].includes(repeat)||!validDay(day))throw Error("Invalid research schedule.");
 return {id:uid(),query,repeat,next:day,enabled:true,status:"Queued"}
}
function c25Due(jobs,day){return jobs.filter(j=>j.enabled&&j.next<=day).sort((a,b)=>a.next.localeCompare(b.next))[0]||null}
function c25Next(day,repeat){return c7DayOffset(day,repeat==="daily"?1:7)}
async function c25Change(fn){
 if(!c24Ready()||c25Busy)throw Error("Finish the current operation first.");
 const st=S,before=JSON.stringify(c25()),oldResearch=c11().research.slice(),oldMemories=cx().memories.slice(),oldProgram=cz().program.slice();
 c25Busy=true;c22Busy=true;
 try{const v=fn(c25());await persist();if(S===st)render();return v}
 catch(e){if(S===st){cx().completion=JSON.parse(before);c11().research=oldResearch;cx().memories=oldMemories;cz().program=oldProgram;render()}throw e}
 finally{c25Busy=false;c22Busy=false}
}
async function c25ResearchTick(){
 if(!S||document.hidden||!c24Ready()||c25Busy||$("modal").open||!c18Allowed("research")||c11().research.length>=50)return;
 const day=date(),j=c25Due(c25().researchJobs,day);if(!j)return;
 const st=S,query=j.query,controller=new AbortController();c25Controller=controller;c25Busy=true;c22Busy=true;
 const previous=JSON.stringify(c25()),research=c11().research.slice(),timer=setTimeout(()=>controller.abort(),18000);
 try{
  const a=await c23PublicLookup(query,{signal:controller.signal});
  if(S!==st||document.hidden||controller.signal.aborted||!c18Allowed("research")||!j.enabled)return;
  if(c11().research.length>=50)throw Error("Library full");
  c11().research.push({id:uid(),question:query,day,status:"Complete",answer:a.answer,sources:a.sources,retrieved:a.retrieved,providers:a.providers});
  j.next=c25Next(day,j.repeat);j.status="Saved";await persist();if(S===st){render();toast("Scheduled public research saved.")}
 }catch(e){if(S===st){cx().completion=JSON.parse(previous);c11().research=research;if(!document.hidden){const restored=c25().researchJobs.find(x=>x.id===j.id);if(restored){restored.next=c7DayOffset(day,1);restored.status="Retry tomorrow";try{await persist()}catch{cx().completion=JSON.parse(previous)}}}render()}}
 finally{clearTimeout(timer);if(c25Controller===controller)c25Controller=null;c25Busy=false;c22Busy=false}
}
setInterval(()=>void c25ResearchTick(),60000);
document.addEventListener("visibilitychange",()=>{if(document.hidden)c25Controller?.abort()});
const c25Disconnect=c8Disconnect;c8Disconnect=function(){c25Controller?.abort();c25Training=null;return c25Disconnect()};
function c25ResearchPanel(){
 return '<div class="card"><h2>Scheduled public research</h2><p>Opt in per public topic. The next due lookup runs while Compass is unlocked and visible. Uses Wikipedia and Crossref, not a comprehensive web crawler. Nothing runs while the vault is locked.</p><button data-c25="schedule">Schedule public topic</button>'+cxList(c25().researchJobs,r=>'<div class="list"><strong>'+esc(r.query)+'</strong><p>'+esc(r.repeat+" · "+r.next+" · "+r.status)+'</p><button data-c25="toggle" data-id="'+esc(r.id)+'">'+(r.enabled?"Pause":"Resume")+'</button> <button data-c25="delete" data-id="'+esc(r.id)+'">Remove</button></div>','No scheduled topics.')+'</div>'
}
function c25TrainingDraft(logs,day,days,minutes){
 if(!validDay(day)||!Number.isInteger(days)||days<2||days>5||!Number.isInteger(minutes)||minutes<20||minutes>90)throw Error("Choose 2–5 sessions of 20–90 minutes.");
 const recent=logs.filter(l=>l.type==="workout"&&validDay(l.date)&&l.date>=c7DayOffset(day,-6)&&l.date<=day),effort=recent.filter(l=>Number.isFinite(l.effort)&&l.effort>=1&&l.effort<=10),high=effort.length>0&&effort.reduce((n,l)=>n+l.effort,0)/effort.length>=8;
 const effective=Math.min(minutes,high?35:recent.length?60:30),kinds=days===2?["Strength","Boxing"]:days===3?["Strength","Boxing","Strength"]:days===4?["Strength","Boxing","Strength","Boxing"]:["Strength","Boxing","Recovery","Strength","Boxing"];
 return kinds.map((kind,i)=>{
  const weekday=czWeekdays[new Date(c7DayOffset(day,Math.floor(i*7/days))+"T12:00:00").getDay()];
  return {title:"Suggested "+kind.toLowerCase()+" session",day:weekday,kind,minutes:kind==="Recovery"?20:effective,details:kind==="Strength"?"Warm up. Choose familiar movements for upper/lower body; 2–3 sets of 8–12 at a comfortable load, stop before failure.":kind==="Boxing"?"Warm up, footwork, shadowboxing and controlled bag technique. No hard sparring prescribed.": "Easy mobility and walking. Rest as needed."}
 })
}
function c25TrainingPanel(){
 return '<div class="card"><h2>Adaptive training draft</h2><p>Build a conservative strength and boxing week using your recorded session effort and available time. No automatic load increases or medical conclusions. Review with your coach before applying.</p><button data-c25="training">Create training draft</button>'+(c25Training?cxList(c25Training,r=>'<div class="list"><strong>'+esc(r.day+" · "+r.kind+" · "+r.minutes+" min")+'</strong><p>'+esc(r.details)+'</p></div>')+'<button data-c25="saveTraining">Add reviewed sessions</button>':'')+'</div>'
}
async function c25PdfExtract(file,load=()=>import("./vendor/pdfjs/pdf.mjs")){
 if(!file||!Number.isFinite(file.size)||file.size<5||file.size>10*1024*1024||!/\.pdf$/i.test(file.name))throw Error("Choose a PDF under 10 MB.");
 const bytes=new Uint8Array(await file.arrayBuffer());if(new TextDecoder().decode(bytes.subarray(0,5))!=="%PDF-")throw Error("Invalid PDF header.");
 const lib=await load(),baseURL=new URL("./vendor/pdfjs/",document.baseURI||location.href||location.origin+"/");lib.GlobalWorkerOptions.workerSrc=new URL("pdf.worker.mjs",baseURL).href;
 const job=lib.getDocument({data:bytes,isEvalSupported:false,useWasm:false,disableFontFace:true,useSystemFonts:false,enableXfa:false,stopAtErrors:true,cMapUrl:new URL("cmaps/",baseURL).href,cMapPacked:true,standardFontDataUrl:new URL("standard_fonts/",baseURL).href,wasmUrl:new URL("wasm/",baseURL).href});
 try{
  const pdf=await job.promise;if(!Number.isInteger(pdf.numPages)||pdf.numPages<1||pdf.numPages>100)throw Error("PDF limit: 100 pages.");
  let out="",chars=0;
  for(let i=1;i<=pdf.numPages;i++){const page=await pdf.getPage(i),content=await page.getTextContent(),part=content.items.filter(v=>typeof v.str==="string").map(v=>v.str+(v.hasEOL?"\n":" ")).join("").trim();page.cleanup();chars+=part.length;out+="\n\nPage "+i+"\n"+(part||"[No extractable text; scanned page or unsupported encoding.]");if(out.length>119000)throw Error("Extracted text exceeds the 120,000-character workspace limit. Split the PDF.")}
  if(!chars)throw Error("No extractable PDF text. OCR is not included.");
  return c19DocumentText(file.name,("PDF text extraction; layout, images and handwriting are not interpreted."+out).slice(0,120000))
 }finally{try{await job.destroy()}catch{}}
}
const c25Docs=c19DocsPanel;c19DocsPanel=function(){return c25Docs().replace("PDF extraction is not supported yet.","PDF text extraction is available below.")+'<div class="card"><h2>PDF text reading</h2><p>Read text-based PDFs on your device, up to 10 MB and 100 pages. Scans, OCR and image interpretation are not supported. The pinned PDF.js library is served from Compass itself.</p><label>Choose PDF<input id="c25-pdf" type="file" accept=".pdf,application/pdf"></label></div>'};
document.addEventListener("change",async e=>{
 if(!S||e.target.id!=="c25-pdf")return;
 const st=S,epoch=c19Epoch,file=e.target.files?.[0];if(!file)return;
 try{const doc=await c25PdfExtract(file);if(S!==st||epoch!==c19Epoch||document.hidden)return;c19Document=doc;c19Analysis="";render();toast("PDF text loaded locally.")}
 catch(err){if(S===st&&epoch===c19Epoch)toast(String(err.message||"PDF extraction failed").slice(0,180))}
});
async function c25VerifyCheckpoint(){
 const st=S,a=c7BackupRead();if(!a)throw Error("No local checkpoint exists.");
 const v=c24VerifyEnvelope(a.raw),k=key,plain=await crypto.subtle.decrypt({name:"AES-GCM",iv:unb(v.iv)},k,unb(v.data));
 if(S!==st||key!==k)return;if(!czVaultValid(JSON.parse(D.decode(plain))))throw Error("Checkpoint failed schema validation.");toast("Checkpoint dated "+a.day+" decrypted and validated. Current vault unchanged.")
}
function c25SecurityPanel(){return '<div class="card"><h2>Backup recovery drill</h2><p>Validate the saved local checkpoint without restoring or overwriting anything. Older checkpoints may require their original passphrase.</p><button data-c25="checkpoint">Verify local checkpoint</button></div>'}
const c25Tools=c15AssistantTools;c15AssistantTools=function(){return c25Tools()+c25MemoryPanel()+c25ResearchPanel()};
const c25Auto=czAutomation;czAutomation=function(){return c25Auto()+c25ResearchPanel()};
const c25Health=czHealth;czHealth=function(){return c25Health()+c25TrainingPanel()};
const c25Settings=settings;settings=function(){return c25Settings()+c25SecurityPanel()};
c15Direct.push(["assistant","Memory conflict review","resolve preferences memory contradictions","◇","Memory conflict review"],["assistant","PDF text reading","PDF files documents extract text","▤","PDF text reading"],["automation","Scheduled public research","recurring public lookup","◎","Scheduled public research"],["health","Adaptive training draft","boxing strength weekly plan","⚡","Adaptive training draft"],["settings","Backup recovery drill","checkpoint validation","⚙","Backup recovery drill"]);
function c25ValidData(v){
 const x=v?.compass?.completion;if(x===undefined)return true;
 if(!x||typeof x!=="object"||!Array.isArray(x.researchJobs)||x.researchJobs.length>10)return false;
 const ids=new Set();return x.researchJobs.every(j=>j&&typeof j.id==="string"&&j.id.length<=100&&!ids.has(j.id)&&ids.add(j.id)&&typeof j.query==="string"&&j.query.trim()&&j.query.length<=300&&!cmSensitive(j.query)&&["daily","weekly"].includes(j.repeat)&&validDay(j.next)&&typeof j.enabled==="boolean"&&["Queued","Saved","Retry tomorrow"].includes(j.status))
}
const c25ValidBase=czVaultValid;czVaultValid=function(v){return c25ValidBase(v)&&c25ValidData(v)};
const c25Command=command;command=async function(raw){
 if(!S)return;
 const st=S,t=c14Text(raw),f=c25Favorite(raw);
 if(f&&cx().autoMemory!==false&&!/^remember /i.test(t)&&!ci().active&&!ci().casualPending){const existing=cx().memories.filter(r=>c25Favorite(r.text)?.key===f.key&&cmNorm(r.text)!==cmNorm(f.text));if(existing.length){
  if(!confirm("This conflicts with saved preferences:\n"+existing.map(r=>r.text).join("\n")+"\n\nSave the new statement for review without deleting anything?"))return;
  try{await c25Change(()=>{if(!cmExists(f.text))cx().memories.push({id:uid(),title:"Preference",text:f.text,day:date(),source:"user-confirmed"})});if(S===st)await c23LocalReply(String(raw),"Saved the new preference alongside the earlier statements. Open Memory conflict review to choose which statement is current.")}catch(e){if(S===st)toast(String(e.message||"Memory not saved"))}return
 }}
 return c25Command(raw)
};
document.addEventListener("click",async e=>{
 const b=e.target.closest("[data-c25]");if(!S||!b)return;const st=S,id=b.dataset.id;
 try{switch(b.dataset.c25){
 case "resolve":{const g=c25MemoryGroups(cx().memories).find(([,rows])=>rows.some(r=>r.id===id));if(!g)break;const expected=g[1].map(r=>({id:r.id,text:r.text}));if(confirm("Keep the chosen statement and remove "+(expected.length-1)+" conflicting statements from the local memory list?"))await c25Change(()=>{cx().memories=c25Resolve(cx().memories,id,expected)});break}
 case "schedule":form("Scheduled public research",field("Public topic","topic","text","","required maxlength='300'")+selection("Repeat","repeat",["daily","weekly"],"weekly"),async d=>{if(S!==st)return;const j=c25ResearchJob(d.get("topic"),d.get("repeat"),date());if(!confirm("Allow recurring public lookups of this exact topic at Wikipedia and Crossref while Compass is open?\n"+j.query))return;await c25Change(x=>{if(x.researchJobs.length>=10||x.researchJobs.some(r=>cmNorm(r.query)===cmNorm(j.query)))throw Error("Duplicate topic or limit reached.");x.researchJobs.push(j)})});break;
 case "toggle":await c25Change(x=>{const j=x.researchJobs.find(r=>r.id===id);if(j){j.enabled=!j.enabled;if(j.enabled)j.next=date()}});break;
 case "delete":if(confirm("Remove this scheduled topic? Past research remains."))await c25Change(x=>{x.researchJobs=x.researchJobs.filter(r=>r.id!==id)});break;
 case "training":form("Training draft",field("Sessions per week","days","number",4,"required min='2' max='5' step='1'")+field("Maximum minutes per session","minutes","number",45,"required min='20' max='90' step='1'"),async d=>{if(S===st){c25Training=c25TrainingDraft(S.logs,date(),Number(d.get("days")),Number(d.get("minutes")));render()}});break;
 case "saveTraining":if(c25Training&&confirm("Add the reviewed sessions to your existing training program?")){const rows=c25Training.slice();await c25Change(()=>{if(cz().program.length+rows.length>60)throw Error("Training program limit reached.");for(const r of rows)if(!cz().program.some(p=>p.title===r.title&&p.day===r.day))cz().program.push({id:uid(),...r})});c25Training=null;render()}break;
 case "checkpoint":await c25VerifyCheckpoint();break;
 }}catch(err){if(S===st)toast(String(err.message||"Operation failed").slice(0,180))}
});


/* Local tabular analysis and user-directed navigation. */
let c25Sheet=null,c25MapURL="";
function c25CSV(text){
 if(typeof text!=="string"||text.length>500000||text.includes("\0"))throw Error("Choose a UTF-8 CSV under 500,000 characters.");
 const rows=[];let row=[],field="",quoted=false,closed=false;
 const cell=()=>{if(field.length>5000||row.length>=80)throw Error("CSV cell or column limit reached.");row.push(field);field="";closed=false};
 const line=()=>{cell();if(rows.length>=1001)throw Error("CSV limit: 1000 data rows.");rows.push(row);row=[]};
 for(let i=0;i<text.length;i++){const ch=text[i];
  if(quoted){if(ch==='"'){if(text[i+1]==='"'){field+='"';i++}else{quoted=false;closed=true}}else field+=ch;continue}
  if(closed&&!['\n','\r',','].includes(ch))throw Error("Unexpected text after quoted CSV field.");
  if(ch==='"'){if(field.length)throw Error("Invalid CSV quote.");quoted=true}
  else if(ch===',')cell();
  else if(ch==='\n'||ch==='\r'){if(ch==='\r'&&text[i+1]==='\n')i++;line()}
  else field+=ch
 }
 if(quoted)throw Error("Unclosed CSV quote.");
 if(row.length||field.length||closed)line();
 if(rows.length<2)throw Error("CSV needs a header and at least one data row.");
 if(rows.some(r=>r.length!==rows[0].length))throw Error("CSV rows have inconsistent column counts.");
 return rows
}
function c25CSVStats(rows){
 const header=rows[0],data=rows.slice(1);
 return header.map((name,i)=>{
  const values=data.map(r=>r[i].trim()),present=values.filter(v=>v!=="");
  const nums=present.filter(v=>/^[+-]?(?:\d+\.?\d*|\.\d+)(?:e[+-]?\d+)?$/i.test(v)).map(Number).filter(v=>Number.isFinite(v)&&Math.abs(v)<=1e15);
  const numeric=present.length>0&&nums.length===present.length, sum=numeric?nums.reduce((n,v)=>n+v,0):null;
  return {name:name||"Column "+(i+1),count:present.length,missing:data.length-present.length,numeric,sum,average:numeric?sum/nums.length:null,min:numeric?Math.min(...nums):null,max:numeric?Math.max(...nums):null}
 })
}
function c25SheetPanel(){
 return '<div class="card"><h2>CSV analysis</h2><p>Inspect up to 1000 rows and 80 columns locally. Numeric columns get totals, averages, minimums and maximums; mixed or empty columns remain unclassified. No formulas execute.</p><label>Choose CSV<input id="c25-csv" type="file" accept=".csv,text/csv"></label>'+(c25Sheet?'<p>'+esc(c25Sheet.name+" · "+c25Sheet.rows+" data rows")+'</p>'+cxList(c25Sheet.stats,r=>'<div class="list"><strong>'+esc(r.name)+'</strong><p>'+esc(r.count+" present · "+r.missing+" missing"+(r.numeric?" · total "+r.sum.toLocaleString()+" · average "+Number(r.average.toFixed(3))+" · range "+r.min+" to "+r.max:" · text or mixed"))+'</p></div>')+'<button data-c25extra="clearSheet">Clear analysis</button>':'')+'</div>'
}
function c25MapLink(query){
 const q=String(query??"").trim();if(!q||q.length>200||/[\x00-\x1f]/.test(q))throw Error("Enter a destination or public place.");
 return "https://maps.apple.com/?q="+encodeURIComponent(q)
}
function c25MapPanel(){
 return '<div class="card"><h2>Navigation handoff</h2><p>Prepare an Apple Maps destination. The destination is shared with Maps only when you open the link. Compass does not transmit GPS or claim traffic estimates.</p><button data-c25extra="maps">Prepare destination</button>'+(c25MapURL?'<p><a href="'+esc(c25MapURL)+'" target="_blank" rel="noopener noreferrer">Open destination in Maps</a></p>':'')+'</div>'
}
function c25GoalsPanel(){
 return '<div class="card"><h2>Goal review and next steps</h2>'+cxList(c24GoalReview(S.goals,date()),r=>'<div class="list"><strong>'+esc(r.title)+'</strong><p>'+esc(r.pct+"% complete · "+r.remaining+" remaining"+(r.overdue?" · overdue":""))+'</p></div>','No goals configured.')+'<p>Review the highest-priority unfinished goal. Set the next measurable task yourself or use the local plan tool.</p></div>'
}
function c25NutritionPanel(){
 const d=date(),water=total("water",d),protein=total("meal",d),targetWater=S.settings.water,targetProtein=S.settings.protein;
 return '<div class="card"><h2>Nutrition target check</h2><p>'+esc("Water recorded: "+water+" / "+targetWater+" oz. Protein recorded: "+protein+" / "+targetProtein+" g.")+'</p><p>'+esc("Remaining against your configured goals: "+Math.max(0,targetWater-water)+" oz water and "+Math.max(0,targetProtein-protein)+" g protein.")+'</p><small>These are your own goals, not individualized medical or hydration prescriptions. Log actual intake rather than trying to make up missing records.</small></div>'
}
const c25MoreDocs=c19DocsPanel;c19DocsPanel=function(){return c25MoreDocs()+c25SheetPanel()};
const c25MoreAssistant=c15AssistantTools;c15AssistantTools=function(){return c25MoreAssistant()+c25MapPanel()};
const c25MoreHealth=czHealth;czHealth=function(){return c25MoreHealth()+c25NutritionPanel()};
const c25MoreGoals=goals;goals=function(){return c25MoreGoals()+c25GoalsPanel()};
const c25MoreDisconnect=c8Disconnect;c8Disconnect=function(){c25Sheet=null;c25MapURL="";return c25MoreDisconnect()};
c15Direct.push(["assistant","CSV analysis","numeric spreadsheet statistics","▤","CSV analysis"],["assistant","Navigation handoff","Apple Maps destination","⌕","Navigation handoff"]);
document.addEventListener("change",async e=>{
 if(!S||e.target.id!=="c25-csv")return;
 const st=S,epoch=c19Epoch,f=e.target.files?.[0];if(!f)return;
 try{if(f.size>600000||!/\.csv$/i.test(f.name))throw Error("Choose a CSV under 600 KB.");const rows=c25CSV((await f.text()).replace(/^\uFEFF/,""));if(S!==st||epoch!==c19Epoch||document.hidden)return;c25Sheet={name:String(f.name).slice(0,120),rows:rows.length-1,stats:c25CSVStats(rows)};render()}
 catch(err){if(S===st&&epoch===c19Epoch)toast(String(err.message||"CSV analysis failed").slice(0,180))}
});
document.addEventListener("click",e=>{
 const b=e.target.closest("[data-c25extra]");if(!S||!b)return;const st=S;
 if(b.dataset.c25extra==="clearSheet"){c25Sheet=null;render()}
 if(b.dataset.c25extra==="maps")form("Prepare Maps destination",field("Destination or public place","q","text","","required maxlength='200'"),async d=>{if(S===st){c25MapURL=c25MapLink(d.get("q"));render()}})
});
const c25StyleCommand=command;command=async function(raw){
 if(!S)return;
 const t=c14Text(raw),m=t.match(/^(?:switch to|use|set) (?:a )?(warm|calm|crisp|concise|analytical|supportive|balanced) (?:voice|mode|style)$/i);
 if(!m)return c25StyleCommand(raw);
 const style=m[1].toLowerCase(),st=S,voice=cx().voiceStyle,writing=c19().style;
 if(!c24Ready()||c25Busy)return;
 try{await c25Change(()=>{if(["warm","calm","crisp"].includes(style))cx().voiceStyle=style;else c19().style=style})}catch(e){if(S===st){cx().voiceStyle=voice;c19().style=writing;toast(String(e.message||"Style not saved"))}return}if(S===st){try{await c23LocalReply(String(raw),"Switched to "+style+" style.")}catch{if(S===st)toast("Style saved; chat acknowledgement failed.")}}
};


/* Foreground automation remains opt-in and uses the encrypted local vault. */
function c26Auto(){const x=c25();x.autoRules??=[];x.autoCategories??=false;return x}
function c26TodayTasks(rules,ids,tasks,day){
 const selected=new Set(ids),created=[],nextRules=rules.map(r=>{
  if(!selected.has(r.id)||!c23Occurrences(r,day,1).length)return r;
  if(!tasks.some(t=>t.date===day&&cmNorm(t.title)===cmNorm(r.title))&&!created.some(t=>cmNorm(t.title)===cmNorm(r.title)))created.push({id:uid(),title:r.title,date:day,done:false,ruleId:r.id});
  return {...r,generated:[...new Set([...r.generated,day])].filter(d=>d>=c7DayOffset(day,-31)).sort().slice(-90)}
 });
 return {rules:nextRules,created}
}
function c26CategoryDraft(logs,rules){
 return logs.filter(l=>l&&["expense","vehicle","travel"].includes(l.type)&&category(l)==="Other").map(l=>({id:l.id,category:c5Category(l.note,rules)})).filter(l=>l.category!=="Other").slice(0,100)
}
let c26Busy=false;
async function c26AutoTick(){
 if(!S||document.hidden||!c24Ready()||c25Busy||c26Busy||$("modal").open)return;
 const st=S,auto=c26Auto(),day=date(),plan=c26TodayTasks(c23().rules,auto.autoRules,S.tasks,day),changes=auto.autoCategories?c26CategoryDraft(S.logs,c5().rules):[];
 if(!changes.length&&!plan.rules.some((r,i)=>r!==c23().rules[i]))return;
 const oldRules=c23().rules,oldTasks=S.tasks,oldLogs=S.logs;
 c26Busy=true;c22Busy=true;
 try{
  if(S.tasks.length+plan.created.length>20000)throw Error("Task storage limit reached.");
  c23().rules=plan.rules;S.tasks=[...S.tasks,...plan.created];
  const byId=new Map(changes.map(r=>[r.id,r.category]));S.logs=S.logs.map(l=>byId.has(l.id)&&category(l)==="Other"?{...l,category:byId.get(l.id)}:l);
  await persist();if(S===st){render();toast("Local automation: "+plan.created.length+" tasks, "+changes.length+" categories.")}
 }catch{if(S===st){c23().rules=oldRules;S.tasks=oldTasks;S.logs=oldLogs;render();toast("Local automation could not save. Records unchanged.")}}
 finally{c26Busy=false;c22Busy=false}
}
setInterval(()=>void c26AutoTick(),60000);
function c26AutoPanel(){
 const a=c26Auto();
 return '<div class="card"><h2>Automatic local scheduling</h2><p>Opt in separately for each recurring rule. Create today’s task while unlocked and visible, once per date. No past dates are backfilled. Existing tasks remain unchanged.</p>'+cxList(c23().rules,r=>'<div class="list row"><span>'+esc(r.title)+'</span><button data-c26="autoRule" data-id="'+esc(r.id)+'">'+(a.autoRules.includes(r.id)?"Auto on · turn off":"Enable automatic creation")+'</button></div>','Create a recurring rule first.')+'</div>'
}
function c26CategoryPanel(){return '<div class="card"><h2>Automatic spending categories</h2><p>Optional local categorization of records marked Other using your merchant rules and unambiguous keywords. Review or change categories later. No bank connection is required.</p><button data-c26="autoCategories">'+(c26Auto().autoCategories?"Disable":"Enable")+' automatic categories</button></div>'}
function c26IncomeReview(logs,day){
 const end=c7DayOffset(day,-1),days=czDays(28,end),rows=c23Cashflow(logs,days),weeks=Array.from({length:4},(_,i)=>{const a=rows.slice(i*7,i*7+7);return {start:a[0].day,end:a[6].day,income:a.reduce((s,r)=>s+r.income,0),outflow:a.reduce((s,r)=>s+r.outflow,0),recordedDays:a.filter(r=>logs.some(l=>l.date===r.day&&["income","expense","vehicle","travel"].includes(l.type))).length}});
 const income=weeks.reduce((n,w)=>n+w.income,0),outflow=weeks.reduce((n,w)=>n+w.outflow,0);
 return {weeks,income,outflow,weeklyIncome:income/4,weeklyOutflow:outflow/4}
}
function c26IncomePanel(){
 const a=c26IncomeReview(S.logs,date());
 return '<div class="card"><h2>Recorded income baseline</h2><p>Four past seven-day periods, ending yesterday. These are recorded totals, not verified paychecks or a guarantee of future income.</p>'+a.weeks.map(w=>'<div class="list"><strong>'+esc(w.start+" to "+w.end)+'</strong><p>'+esc(money(w.income)+" income · "+money(w.outflow)+" outflow · "+w.recordedDays+"/7 days with a financial entry")+'</p></div>').join("")+'<p>'+esc("Arithmetic weekly average: "+money(a.weeklyIncome)+" income, "+money(a.weeklyOutflow)+" outflow.")+'</p><small>Missing entries make forecasts incomplete. Use the cash-flow scenario tool to enter your expected actual amounts.</small></div>'
}
function c26NewsIntent(raw){
 const t=c14Text(raw),m=t.match(/^(?:what(?: is|'s) the latest news (?:about|on)|(?:find|search for|show me|get) (?:the )?(?:latest|recent|current) news (?:about|on))\s+(.+)$/i);
 if(!m)return null;const q=m[1].trim();return q.length&&q.length<=120&&!cmSensitive(q)?q:null
}
async function c26News(q,raw){
 if(!c24Ready()||c25Busy||c26Busy)throw Error("Finish the current operation first.");
 if(!c18Allowed("research")||!c8Conn||!c8Flags?.publicNews)throw Error("Public news provider is not configured. Open Live information for external news links.");
 if(c11().research.length>=50)throw Error("Research library is full.");
 if(!confirm("Send this public topic to GDELT for recent article metadata? No personal records or chat history will be sent.\n\n"+q))return;
 const st=S,conn=c8Conn,controller=new AbortController(),timer=setTimeout(()=>controller.abort(),20000),oldResearch=c11().research.slice(),oldChat=S.chat.slice();
 c25Controller=controller;c26Busy=true;c22Busy=true;
 try{
  const a=await c8Call("/live/news",{question:q},conn,controller.signal);
  if(S!==st||c8Conn!==conn||document.hidden||controller.signal.aborted||!c18Allowed("research"))return;
  const rows=(Array.isArray(a.articles)?a.articles:[]).slice(0,10).map(v=>c23SafeSource({title:v.title,url:v.url,snippet:"Indexed "+String(v.seen||"unknown"),provider:"GDELT article metadata"})).filter(Boolean);
  const retrieved=String(a.retrieved||new Date().toISOString()),answer=rows.length?rows.map((r,i)=>(i+1)+". "+r.title+" ("+r.snippet+")").join("\n"):"No matching article metadata returned.";
  c11().research.push({id:uid(),question:q,day:date(),status:"Complete",answer:"GDELT article metadata · "+retrieved+"\n"+answer+"\nArticle content and claims are not independently verified.",sources:rows,retrieved});
  S.chat.push({role:"you",text:String(raw).slice(0,500)},{role:"compass",text:answer.slice(0,2200)+"\nSource links saved in Research workspace. These are article records, not verified conclusions."});
  await persist();if(S===st)render()
 }catch(e){if(S===st){c11().research=oldResearch;S.chat=oldChat;render()}throw e}
 finally{clearTimeout(timer);if(c25Controller===controller)c25Controller=null;c26Busy=false;c22Busy=false}
}
const c26Command=command;command=async function(raw){
 if(!S)return;const st=S,q=c26NewsIntent(raw);
 if(!q)return c26Command(raw);
 try{await c26News(q,raw)}catch(e){if(S===st)toast(String(e.message||"News lookup unavailable").slice(0,180))}
};
const c26Automation=czAutomation;czAutomation=function(){return c26Automation()+c26AutoPanel()};
const c26Finance=cash;cash=function(){return c26Finance()+c26CategoryPanel()+c26IncomePanel()};
const c26Memory=cxMemory;cxMemory=function(){return c26Memory()+c25MemoryPanel()};
c15Direct.push(["automation","Automatic local scheduling","auto recurring tasks","◎","Automatic local scheduling"],["money","Recorded income baseline","income forecast cash flow history","$","Recorded income baseline"]);
const c26Validate=czVaultValid;czVaultValid=function(v){
 if(!c26Validate(v))return false;
 const x=v?.compass?.completion;if(!x)return true;
 return (x.autoCategories===undefined||typeof x.autoCategories==="boolean")&&(x.autoRules===undefined||Array.isArray(x.autoRules)&&x.autoRules.length<=30&&x.autoRules.every(s=>typeof s==="string"&&s.length<=100)&&new Set(x.autoRules).size===x.autoRules.length)
};
document.addEventListener("click",async e=>{
 const b=e.target.closest("[data-c26]");if(!S||!b)return;const st=S;
 try{if(b.dataset.c26==="autoRule"){
  const id=b.dataset.id,r=c23().rules.find(v=>v.id===id);if(!r)return;
  const on=c26Auto().autoRules.includes(id);
  if(!on&&!confirm("Automatically create "+r.title+" on its scheduled days while Compass is unlocked?"))return;
  await c25Change(x=>{x.autoRules=c26Auto().autoRules.filter(v=>v!==id&&c23().rules.some(r=>r.id===v));if(!on)x.autoRules.push(id)});
  if(S===st&&!on)void c26AutoTick()
 }else if(b.dataset.c26==="autoCategories"){
  const on=c26Auto().autoCategories;if(!on&&!confirm("Automatically categorize Other expenses using local merchant and keyword rules? Existing assigned categories remain unchanged."))return;
  await c25Change(x=>{x.autoCategories=!on});if(S===st&&!on)void c26AutoTick()
 }}catch(err){if(S===st)toast(String(err.message||"Automation not saved").slice(0,180))}
});


/* Local planning improvements: explicit inputs, bounded computation, no account transfers. */
let c27Debt=null;
function c27Debts(rows,extra,method){
 if(!Array.isArray(rows)||!rows.length||rows.length>20||!Number.isFinite(extra)||extra<0||extra>1000000||!["avalanche","snowball"].includes(method))throw Error("Invalid debt scenario.");
 const debts=rows.map((r,i)=>{
  if(![r.balance,r.apr,r.minimum].every(Number.isFinite)||r.balance<.01||r.balance>1000000||r.apr<0||r.apr>100||r.minimum<.01||r.minimum>1000000)throw Error("Check balances, APRs and minimum payments.");
  return {i,name:String(r.name||"Debt "+(i+1)).slice(0,80),balance:Math.round(r.balance*100),apr:r.apr,minimum:Math.round(r.minimum*100)}
 });
 const budget=debts.reduce((n,r)=>n+r.minimum,Math.round(extra*100)),initial=debts.reduce((n,r)=>n+r.balance,0),order=[];
 let interest=0,paid=0;
 for(let month=1;month<=600;month++){
  let available=budget;
  for(const d of debts.filter(r=>r.balance>0)){const charge=Math.round(d.balance*d.apr/1200);d.balance+=charge;interest+=charge;const p=Math.min(d.minimum,d.balance);d.balance-=p;available-=p;paid+=p;if(!d.balance)order.push({name:d.name,month})}
  const remaining=debts.filter(r=>r.balance>0).sort((a,b)=>method==="avalanche"?b.apr-a.apr||a.balance-b.balance||a.i-b.i:a.balance-b.balance||b.apr-a.apr||a.i-b.i);
  for(const d of remaining){const p=Math.min(available,d.balance);d.balance-=p;available-=p;paid+=p;if(!d.balance)order.push({name:d.name,month});if(!available)break}
  if(debts.every(d=>d.balance===0))return {months:month,interest:interest/100,paid:paid/100,budget:budget/100,order,initial:initial/100};
  if(debts.some(d=>d.balance>1e13))break;
 }
 return {months:null,interest:null,paid:null,budget:budget/100,order,initial:initial/100}
}
function c27DebtPanel(){
 return '<div class="card"><h2>Multiple-debt payoff comparison</h2><p>Compare highest-interest-first and smallest-balance-first using a fixed total monthly payment. Assumes fixed APR, monthly interest and no fees or new charges.</p><button data-c27="debts">Compare payoff strategies</button>'+(c27Debt?'<p style="white-space:pre-wrap">'+esc(c27Debt)+'</p>':'')+'</div>'
}
function c27BillDraft(bills,reminders,today,lead=3,time="09:00"){
 if(!validDay(today)||!Number.isInteger(lead)||lead<0||lead>14||!c7Time(time))throw Error("Invalid reminder settings.");
 const next=c7DayOffset(today,30);
 return bills.filter(b=>b&&!b.paid&&validDay(b.date)&&b.date>=today&&b.date<=next&&typeof b.id==="string"&&typeof b.title==="string").slice(0,100).map(b=>({billId:b.id,title:("Bill due: "+b.title).slice(0,140),day:[today,c7DayOffset(b.date,-lead)].sort().at(-1),time,repeat:"once",enabled:true})).filter(b=>!reminders.some(r=>r.billId===b.billId||r.day===b.day&&cmNorm(r.title)===cmNorm(b.title))).slice(0,20)
}
function c27BillPanel(){return '<div class="card"><h2>Bill reminder generator</h2><p>Preview up to 20 local reminders for unpaid bills due within 30 days. No payments or background notifications are sent.</p><button data-c27="bills">Review reminders</button></div>'}
async function c27SaveBills(lead,time){
 if(!c24Ready()||c25Busy||c26Busy)throw Error("Finish the current operation first.");
 const st=S,rows=c27BillDraft(S.bills,cz().reminders,date(),lead,time);
 if(!rows.length)throw Error("No new reminders needed.");
 if(!confirm("Save these local reminders?\n"+rows.map(r=>r.day+" "+r.time+" "+r.title).join("\n")))return;
 const old=cz().reminders,latest=c27BillDraft(S.bills,old,date(),lead,time);
 if(JSON.stringify(rows)!==JSON.stringify(latest))throw Error("Bills changed. Preview again.");
 c22Busy=true;
 try{cz().reminders=[...old,...rows.map(r=>({id:uid(),...r}))];await persist();if(S===st){render();toast(rows.length+" bill reminders saved.")}}
 catch(e){if(S===st){cz().reminders=old;render()}throw e}finally{c22Busy=false}
}
function c27StrengthReview(sets,today){
 const start=c7DayOffset(today,-27),groups=new Map();
 for(const r of sets){if(!r||!validDay(r.day)||r.day<start||r.day>today||typeof r.exercise!=="string"||!r.exercise.trim()||!Number.isFinite(r.weight)||r.weight<0||!Number.isFinite(r.reps)||r.reps<=0)continue;
  const k=cmNorm(r.exercise),a=groups.get(k)||[];a.push(r);groups.set(k,a)
 }
 return [...groups.values()].map(a=>{
  const sorted=a.slice().sort((x,y)=>x.day.localeCompare(y.day)||String(x.created||"").localeCompare(String(y.created||"")));
  const first=sorted[0],last=sorted.at(-1),best=sorted.reduce((x,y)=>y.weight>x.weight||y.weight===x.weight&&y.reps>x.reps?y:x);
  return {exercise:last.exercise,sets:a.length,days:new Set(a.map(r=>r.day)).size,first:{weight:first.weight,reps:first.reps},last:{weight:last.weight,reps:last.reps},best:{weight:best.weight,reps:best.reps}}
 }).sort((a,b)=>b.days-a.days||a.exercise.localeCompare(b.exercise)).slice(0,30)
}
function c27StrengthPanel(){return '<div class="card"><h2>Strength progression</h2><p>Compare the first and last recorded sets and the highest recorded load over 28 days. Different rep counts or exercise variations are not equivalent strength tests.</p>'+cxList(c27StrengthReview(c5().sets,date()),r=>'<div class="list"><strong>'+esc(r.exercise)+'</strong><p>'+esc(r.days+" days · "+r.sets+" sets · first "+r.first.weight+" × "+r.first.reps+" · last "+r.last.weight+" × "+r.last.reps+" · highest load "+r.best.weight+" × "+r.best.reps)+'</p></div>','No strength sets recorded in this period.')+'</div>'}
function c27Fact(raw){
 const t=c14Text(raw).replace(/^remember (?:that )?/i,""),m=t.match(/^my (preferred name|nickname|job title|employer|work schedule|home city|current city|training goal|preferred language|preferred response style) (?:is|are) (.{1,150})$/i);
 return c25Favorite(raw)||(m&&!cmSensitive(t)&&!String(raw).includes("?")?{key:cmNorm(m[1]),text:t}:null)
}
function c27Groups(rows){
 const groups=new Map();for(const r of rows){const f=r&&c27Fact(r.text);if(!f||typeof r.id!=="string")continue;const a=groups.get(f.key)||[];a.push(r);groups.set(f.key,a)}
 return [...groups].filter(([,a])=>new Set(a.map(r=>cmNorm(r.text))).size>1)
}
function c27Resolution(rows,selected,expected){
 const keep=rows.find(r=>r.id===selected),f=keep&&c27Fact(keep.text);if(!f)throw Error("Memory changed.");
 const current=rows.filter(r=>c27Fact(r.text)?.key===f.key);
 if(current.length!==expected.length||current.some(r=>!expected.some(e=>e.id===r.id&&e.text===r.text)))throw Error("Memory changed. Review again.");
 const archived=current.filter(r=>r.id!==selected),ids=new Set(archived.map(r=>r.id));
 return {active:rows.filter(r=>!ids.has(r.id)),archived}
}
const c27Recall=c14Recall;c14Recall=function(q,rows){const k=cmNorm(q).replace(/^(?:my|the)\s+/,""),g=c27Groups(rows).find(([key])=>key===k);return g?g[1].slice(-5):c27Recall(q,rows)};
function c27MemoryPanel(){
 return '<div class="card"><h2>Extended memory review</h2><p>Review conflicting saved names, work details, goals and preferences. Older entries move to the existing reversible memory archive rather than being deleted.</p>'+cxList(c27Groups(cx().memories),([k,rows])=>'<div class="list"><h3>'+esc(k)+'</h3>'+rows.map(r=>'<p>'+esc(r.text)+' <button data-c27="resolve" data-id="'+esc(r.id)+'">Keep and archive alternatives</button></p>').join("")+'</div>','No conflicting supported statements.')+'</div>'
}
async function c27Archive(id,expected){
 if(!c24Ready()||c25Busy||c26Busy)throw Error("Finish the current operation first.");
 const st=S,old=cx().memories,archive=c18().archive,plan=c27Resolution(old,id,expected);
 if(archive.length+plan.archived.length>500)throw Error("Archive full. Export a backup first.");
 c22Busy=true;try{cx().memories=plan.active;c18().archive=[...archive,...plan.archived];await persist();if(S===st)render()}
 catch(e){if(S===st){cx().memories=old;c18().archive=archive;render()}throw e}finally{c22Busy=false}
}
const c27Cash=cash;cash=function(){return c27Cash()+c27DebtPanel()+c27BillPanel()};
const c27Health=czHealth;czHealth=function(){return c27Health()+c27StrengthPanel()};
const c27Mem=cxMemory;cxMemory=function(){return c27Mem()+c27MemoryPanel()};
const c27Tools=c15AssistantTools;c15AssistantTools=function(){return c27Tools()+c27MemoryPanel()};
const c27Disconnect=c8Disconnect;c8Disconnect=function(){c27Debt=null;return c27Disconnect()};
c15Direct.push(["money","Multiple-debt payoff comparison","avalanche snowball debt","$","Multiple-debt payoff comparison"],["money","Bill reminder generator","due unpaid bills","!","Bill reminder generator"],["healthplus","Strength progression","sets lifting weight reps","+","Strength progression"],["memory","Extended memory review","conflicts archive correction","▤","Extended memory review"]);
document.addEventListener("click",async e=>{
 const b=e.target.closest("[data-c27]");if(!b||!S)return;const st=S;
 try{switch(b.dataset.c27){
 case "debts":form("Compare debt strategies",'<label>One debt per line: name, balance, APR %, monthly minimum<textarea name="debts" required maxlength="4000" placeholder="Card, 1000, 20, 50"></textarea></label>'+field("Extra monthly payment ($)","extra","number",0,"required min='0' step='.01'"),async d=>{if(S!==st)return;const rows=String(d.get("debts")).trim().split(/\n/).map(l=>{const p=l.split(",").map(v=>v.trim());if(p.length!==4||p.some(v=>!v))throw Error("Enter four fields on each line.");return {name:p[0],balance:Number(p[1]),apr:Number(p[2]),minimum:Number(p[3])}}),extra=Number(d.get("extra")),fmt=v=>v.months===null?"Not paid off within 50-year model":v.months+" months · "+money(v.interest)+" interest · "+money(v.paid)+" total\nPayoff order: "+v.order.map(r=>r.name+" (month "+r.month+")").join(", ");
 const a=c27Debts(rows,extra,"avalanche"),s=c27Debts(rows,extra,"snowball");c27Debt="Monthly budget: "+money(a.budget)+"\nAvalanche: "+fmt(a)+"\nSnowball: "+fmt(s);render()});break;
 case "bills":form("Bill reminder preview",field("Days before due","lead","number",3,"required min='0' max='14' step='1'")+field("Local reminder time","time","time","09:00","required"),async d=>{if(S===st)await c27SaveBills(Number(d.get("lead")),String(d.get("time")))});break;
 case "resolve":{const g=c27Groups(cx().memories).find(([,rows])=>rows.some(r=>r.id===b.dataset.id));if(!g)break;const expected=g[1].map(r=>({id:r.id,text:r.text}));if(confirm("Keep selected statement and archive the alternatives?"))await c27Archive(b.dataset.id,expected);break}
 }}catch(err){if(S===st)toast(String(err.message||"Operation failed").slice(0,180))}
});


/* Compass 1.9: owner-authenticated scheduler and local decision support. */
let c28Service=null,c28Jobs=null,c28Controller=null;
function c28Priority(tasks,day){
 return tasks.filter(t=>t&&!t.done&&validDay(t.date)&&typeof t.title==="string").map(t=>({id:t.id,title:t.title,day:t.date,rank:t.date<day?0:t.date===day?1:2})).sort((a,b)=>a.rank-b.rank||a.day.localeCompare(b.day)).slice(0,12)
}
function c28Savings(balance,target,weekly){
 if(![balance,target,weekly].every(Number.isFinite)||balance<0||target<=0||weekly<0||[balance,target,weekly].some(n=>n>100000000))throw Error("Use valid nonnegative amounts and a positive target.");
 const gap=Math.max(0,target-balance);return {gap,weeks:gap===0?0:weekly>0?Math.ceil(gap/weekly):null}
}
function c28ResearchIntent(raw){
 const t=c14Text(raw),m=t.match(/^(?:research|look up|find public sources on|find information about)\s+(.+)$/i);
 if(!m||/\b(?:my|our|your|password|secret|account|address|phone)\b/i.test(m[1])||cmSensitive(m[1])||m[1].length>300)return null;
 return m[1].trim()
}
function c28Evidence(r){
 const sources=(Array.isArray(r?.sources)?r.sources:[]).map(c23SafeSource).filter(Boolean),domains=[...new Set(sources.map(s=>new URL(s.url).hostname))];
 return {sources,domains,assessment:domains.length<2?"Limited source coverage":"Multiple domains; independence and claim support unverified"}
}
function c28PriorityPanel(){return '<div class="card"><h2>Next priorities</h2><p>Unfinished tasks sorted by due date. Overdue and due-today tasks appear first. This does not infer urgency or move deadlines.</p>'+cxList(c28Priority(S.tasks,date()),r=>'<div class="list"><strong>'+esc(r.title)+'</strong><p>'+esc((r.rank===0?"Overdue":r.rank===1?"Today":"Upcoming")+" · "+r.day)+'</p></div>','No unfinished tasks.')+'</div>'}
let c28SavingsText="";
function c28FinancePanel(){return '<div class="card"><h2>Savings target projection</h2><p>Compare a savings target to your current balance and a weekly contribution you choose. No interest or automatic transfers assumed.</p><button data-c28="savings">Model target</button>'+(c28SavingsText?'<p>'+esc(c28SavingsText)+'</p>':'')+'</div>'}
function c28HealthPanel(){const a=c28Service;return '<div class="card"><h2>Backend health and performance</h2><button data-c28="health">Check private backend</button>'+(a?'<p>'+esc("Uptime "+a.uptimeSeconds+" seconds · "+a.requests+" requests · "+a.serverErrors+" server errors · p95 "+(a.p95Ms===null?"not measured":a.p95Ms+" ms"))+'</p>':'<p>No measurement in this session.</p>')+'<small>Process-level metrics, reset on restart. No user prompts or URLs retained in these metrics.</small></div>'}
function c28SchedulerPanel(){const a=c28Jobs;return '<div class="card"><h2>Server research queue</h2><p>Run approved public Wikipedia lookups when the server is awake, even if the app is closed. Topics are stored encrypted on the backend, separately from the device vault. No private chat or health/finance records are uploaded. Sleeping or offline hosting delays execution.</p><button data-c28="jobs">Refresh queue</button> <button data-c28="schedule">Schedule public topic</button>'+(a?'<p>'+esc(a.enabled?"Scheduler enabled":"Scheduler disabled")+'</p>'+cxList(a.jobs,j=>'<div class="list"><h3>'+esc(j.question)+'</h3><p>'+esc(j.status+" · "+j.repeat+" · "+j.due)+'</p>'+cxList((j.runs||[]).slice(-3).reverse(),r=>'<details><summary>'+esc(r.at+" · "+(r.ok?"Saved":"Failed"))+'</summary><p style="white-space:pre-wrap">'+esc(r.answer)+'</p>'+c28Evidence(r).sources.map(s=>'<p><a href="'+esc(s.url)+'" target="_blank" rel="noopener noreferrer">'+esc(s.title)+'</a></p>').join("")+'</details>','No results yet.')+(["queued","running"].includes(j.status)?'<button data-c28="cancel" data-id="'+esc(j.id)+'">Cancel schedule</button>':'<button data-c28="remove" data-id="'+esc(j.id)+'">Remove schedule and history</button>')+'</div>','No schedules.'):'')+'</div>'}
async function c28Request(path,body={}){
 if(!S||!c8Conn||document.hidden)throw Error("Connect the private backend while Compass is visible.");
 if(c28Controller)throw Error("Finish the current backend request.");
 const st=S,conn=c8Conn,controller=new AbortController();c28Controller=controller;
 const timer=setTimeout(()=>controller.abort(),20000);
 try{const a=await c8Call(path,body,conn,controller.signal);if(S!==st||c8Conn!==conn||document.hidden||controller.signal.aborted)return null;return a}
 finally{clearTimeout(timer);if(c28Controller===controller)c28Controller=null}
}
async function c28RefreshJobs(){const a=await c28Request("/research/jobs");if(a){c28Jobs=a;render()}}
const c28Disconnect=c8Disconnect;c8Disconnect=function(){c28Controller?.abort();c28Service=null;c28Jobs=null;c28SavingsText="";return c28Disconnect()};
document.addEventListener("visibilitychange",()=>{if(document.hidden)c28Controller?.abort()});
const c28Settings=settings;settings=function(){return c28Settings()+c28HealthPanel()};
const c28Auto=czAutomation;czAutomation=function(){return c28Auto()+c28PriorityPanel()+c28SchedulerPanel()};
const c28Cash=cash;cash=function(){return c28Cash()+c28FinancePanel()};
const c28Cmd=command;command=async function(raw){
 if(!S)return;const q=c28ResearchIntent(raw),st=S;
 if(!q||ci().active||ci().casualPending)return c28Cmd(raw);
 try{await c23Research(q,true)}catch(e){if(S===st)toast(String(e.message||"Public research unavailable").slice(0,180))}
};
document.addEventListener("click",async e=>{
 const b=e.target.closest("[data-c28]");if(!b||!S)return;const st=S;
 try{switch(b.dataset.c28){
 case "health":{const a=await c28Request("/diagnostics/health");if(a){c28Service=a;render()}break}
 case "jobs":await c28RefreshJobs();break;
 case "schedule":{const conn=c8Conn;form("Public server research",field("Public topic","topic","text","","required maxlength='120'")+field("First date","day","date",date(),"required")+field("Local time","time","time","09:00","required")+selection("Repeat (UTC interval)","repeat",["once","daily","weekly"],"weekly"),async d=>{if(S!==st||c8Conn!==conn)return;const q=c23PublicQuery(d.get("topic")),day=String(d.get("day")),time=String(d.get("time"));if(!validDay(day)||!c7Time(time))throw Error("Choose a valid date and time.");const due=new Date(day+"T"+time+":00");if(!Number.isFinite(+due)||+due<=Date.now())throw Error("Choose a future time.");if(!confirm("Store and repeatedly send this exact PUBLIC topic to Wikipedia from your backend? No private information. "+q))return;const a=await c28Request("/research/schedule",{question:q,due:due.toISOString(),repeat:d.get("repeat"),confirm:"SCHEDULE PUBLIC TOPIC"});if(a&&S===st)await c28RefreshJobs()});break}
 case "cancel":case "remove":{const action=b.dataset.c28,yes=confirm(action==="cancel"?"Cancel future runs? Existing history stays.":"Remove this schedule and its server history?");if(yes){const a=await c28Request("/research/"+action,{id:b.dataset.id,confirm:action==="cancel"?"CANCEL PUBLIC SCHEDULE":"REMOVE PUBLIC SCHEDULE"});if(a&&S===st)await c28RefreshJobs()}break}
 case "savings":form("Savings target projection",field("Current savings ($)","balance","number",0,"required min='0' step='.01'")+field("Target ($)","target","number","","required min='.01' step='.01'")+field("Weekly contribution ($)","weekly","number",0,"required min='0' step='.01'"),async d=>{if(S!==st)return;const v=c28Savings(...["balance","target","weekly"].map(k=>Number(d.get(k))));c28SavingsText=money(v.gap)+" remaining · "+(v.weeks===null?"No target date at zero contribution":v.weeks+" weeks at stated contribution");render()});break;
 }}catch(err){if(S===st)toast(String(err.message||"Request failed").slice(0,180))}
});


/* Structured local document analysis. No cloud AI, formula execution or external links are loaded. */
let c29Tables=null,c29Excel=null,c29TagFilter="";
function c29AlignedRows(items){
 const points=items.filter(v=>v&&typeof v.str==="string"&&v.str.trim()&&Array.isArray(v.transform)&&v.transform.length===6&&v.transform.every(Number.isFinite)&&Math.abs(v.transform[1])<.1&&Math.abs(v.transform[2])<.1&&v.transform[0]>0&&v.transform[3]>0&&Number.isFinite(v.width)&&v.width>=0).slice(0,4000).map(v=>({text:v.str.trim().slice(0,500),x:v.transform[4],y:v.transform[5],width:v.width})).sort((a,b)=>b.y-a.y||a.x-b.x);
 const rows=[];
 for(const p of points){let row=rows.at(-1);if(!row||Math.abs(p.y-row.y)>2){row={y:p.y,items:[]};rows.push(row)}row.items.push(p)}
 const lines=rows.map(row=>{
  const cells=[];for(const p of row.items.sort((a,b)=>a.x-b.x)){const prev=cells.at(-1);if(prev&&p.x-prev.end<12){prev.text+=" "+p.text;prev.end=Math.max(prev.end,p.x+p.width)}else cells.push({x:p.x,end:p.x+p.width,text:p.text})}
  return {y:row.y,cells}
 });
 const blocks=[];let group=[];
 function flush(){
  if(group.length>=3){const cols=group[0].cells.length;
   if(cols>=2&&cols<=12)blocks.push({rows:group.map(r=>r.cells.map(c=>c.text)),columns:cols});
  }group=[]
 }
 for(const row of lines){const n=row.cells.length;
  if(n<2||n>12){flush();continue}
  if(group.length){const first=group[0],prev=group.at(-1);if(n!==first.cells.length||prev.y-row.y>45||row.cells.some((c,i)=>Math.abs(c.x-first.cells[i].x)>5))flush()}
  group.push(row);if(group.length>=100)flush()
 }flush();return blocks.slice(0,10)
}
async function c29PdfTables(file,load=()=>import("./vendor/pdfjs/pdf.mjs")){
 if(!file||file.size<5||file.size>10*1024*1024||!/\.pdf$/i.test(file.name))throw Error("Choose a PDF under 10 MB.");
 const data=new Uint8Array(await file.arrayBuffer());if(new TextDecoder().decode(data.subarray(0,5))!=="%PDF-")throw Error("Invalid PDF header.");
 const lib=await load(),base=new URL("./vendor/pdfjs/",document.baseURI||location.href||location.origin+"/");
 lib.GlobalWorkerOptions.workerSrc=new URL("pdf.worker.mjs",base).href;
 const job=lib.getDocument({data,isEvalSupported:false,useWasm:false,disableFontFace:true,useSystemFonts:false,enableXfa:false,stopAtErrors:true,cMapUrl:new URL("cmaps/",base).href,cMapPacked:true,standardFontDataUrl:new URL("standard_fonts/",base).href,wasmUrl:new URL("wasm/",base).href});
 try{const pdf=await job.promise;if(pdf.numPages<1||pdf.numPages>30)throw Error("Table candidate analysis supports up to 30 pages.");const tables=[];
  for(let i=1;i<=pdf.numPages&&tables.length<10;i++){const page=await pdf.getPage(i),content=await page.getTextContent();for(const t of c29AlignedRows(content.items)){tables.push({page:i,...t});if(tables.length>=10)break}page.cleanup()}
  return {name:String(file.name).slice(0,120),tables}
 }finally{try{await job.destroy()}catch{}}
}
function c29ColumnIndex(ref){
 const m=String(ref||"").match(/^([A-Z]{1,3})([1-9]\d{0,6})$/i);if(!m)return -1;
 const n=[...m[1].toUpperCase()].reduce((a,ch)=>a*26+ch.charCodeAt(0)-64,0)-1;return n<40?n:-1
}
function c29SheetStats(rows){
 const stats=[];
 for(let i=0;i<40;i++){const cells=rows.map(row=>row[i]).filter(Boolean);if(!cells.length)continue;
  const nums=cells.filter(c=>c.numeric&&Number.isFinite(c.value)&&Math.abs(c.value)<=1e15).map(c=>c.value).sort((a,b)=>a-b);
  const n=nums.length,sum=nums.reduce((s,v)=>s+v,0),median=n?(nums[Math.floor((n-1)/2)]+nums[Math.floor(n/2)])/2:null;
  stats.push({column:i+1,filled:cells.length,missing:rows.length-cells.length,numeric:n,formulaCached:cells.filter(c=>c.formula&&c.numeric).length,formulaMissing:cells.filter(c=>c.formula&&!c.cached).length,sum:n?sum:null,mean:n?sum/n:null,median,min:n?nums[0]:null,max:n?nums.at(-1):null})
 }
 return stats
}
async function c29ExcelStats(file){
 if(!file||file.size>5*1024*1024||!/\.xlsx$/i.test(file.name))throw Error("Choose an XLSX under 5 MB.");
 const zip=c21ZipIndex(new Uint8Array(await file.arrayBuffer())),budget={remaining:4*1024*1024};
 const names=[...zip.entries.keys()].filter(n=>/^xl\/worksheets\/sheet\d+\.xml$/.test(n)).sort((a,b)=>Number(a.match(/sheet(\d+)/)[1])-Number(b.match(/sheet(\d+)/)[1])).slice(0,5);
 if(!names.length)throw Error("No supported worksheet parts found.");
 const sheets=[];
 for(const name of names){const xml=await c21ZipRead(zip,name,budget),doc=c21Xml(xml),all=c21Nodes(doc,"row"),rows=[];
  for(const row of all.slice(0,250)){const cells=[];
   for(const cell of c21Nodes(row,"c").slice(0,40)){const i=c29ColumnIndex(cell.getAttribute("r"));if(i<0||cells[i])continue;const kind=cell.getAttribute("t"),raw=c21Nodes(cell,"v")[0]?.textContent?.trim()||"",formula=c21Nodes(cell,"f").length>0,inline=kind==="inlineStr"&&c21OfficeText(c21Nodes(cell,"t")).trim();
    if(!raw&&!inline&&!formula)continue;
    const value=/^[+-]?(?:\d+\.?\d*|\.\d+)(?:e[+-]?\d+)?$/i.test(raw)?Number(raw):NaN,numeric=(!kind||kind==="n")&&Number.isFinite(value);
    cells[i]={numeric,value:numeric?value:null,formula,cached:!!raw};
   }rows.push(cells)
  }sheets.push({name,rows:rows.length,truncated:all.length>250,stats:c29SheetStats(rows)})
 }
 return {name:String(file.name).slice(0,120),sheets}
}
function c29Tags(raw){const tags=[...new Set(String(raw||"").split(",").map(s=>s.trim().toLowerCase()).filter(Boolean))];if(tags.length>8||tags.some(t=>t.length>30||!/^[\p{L}\p{N} _-]+$/u.test(t)))throw Error("Use up to eight short tags, separated by commas.");return tags}
function c29TagDocs(docs,tag){return docs.filter(d=>!tag||(d.tags||[]).includes(tag))}
function c29DocumentPanel(){
 const tags=[...new Set(c22().documents.flatMap(d=>Array.isArray(d.tags)?d.tags:[]))].sort();
 return '<div class="card"><h2>Document tags</h2><p>Organize saved encrypted extracts locally.</p><button data-c29="tagFilter">Choose tag filter</button><p>'+esc(c29TagFilter||"All extracts")+'</p>'+cxList(c29TagDocs(c22().documents,c29TagFilter),d=>'<div class="list"><strong>'+esc(d.name)+'</strong><p>'+esc((d.tags||[]).join(", ")||"Untagged")+'</p><button data-c29="tags" data-id="'+esc(d.id)+'">Edit tags</button> <button data-c22="openDoc" data-id="'+esc(d.id)+'">Open extract</button></div>','No matching extracts.')+'</div><div class="card"><h2>PDF aligned-text table candidates</h2><p>Find repeated text alignment on a PDF page. This is a heuristic, not a verified table parser. Scanned pages require OCR. Review the original before exporting.</p><label>Choose PDF<input id="c29-pdf" type="file" accept=".pdf,application/pdf"></label>'+(c29Tables?'<p>'+esc(c29Tables.name)+'</p>'+cxList(c29Tables.tables,(t)=>'<div class="list"><strong>'+esc("Page "+t.page+" · "+t.rows.length+" rows · "+t.columns+" columns")+'</strong><p style="white-space:pre-wrap">'+esc(t.rows.slice(0,4).map(r=>r.join(" | ")).join("\n"))+'</p><button data-c29="table" data-index="'+c29Tables.tables.indexOf(t)+'">Export candidate CSV</button></div>','No aligned table candidates.'):'')+'</div><div class="card"><h2>Excel column statistics</h2><p>Analyze up to five XLSX worksheet parts and 250 rows per sheet, first 40 columns. Formulas are not executed. Numeric date serials are not recognized as dates; cached formula results may be stale.</p><label>Choose workbook<input id="c29-xlsx" type="file" accept=".xlsx"></label>'+(c29Excel?'<p>'+esc(c29Excel.name)+'</p>'+cxList(c29Excel.sheets,s=>'<div class="list"><h3>'+esc(s.name+" · "+s.rows+" stored rows"+(s.truncated?" (truncated)":""))+'</h3>'+s.stats.map(r=>'<p>'+esc("Column "+r.column+" · "+r.numeric+" numeric · "+r.missing+" empty"+(r.numeric?" · total "+r.sum+" · median "+r.median+" · mean "+Number(r.mean.toFixed(3)):"")+(r.formulaMissing?" · "+r.formulaMissing+" formulas without cache":""))+'</p>').join("")+'</div>','No numeric cells.'):'')+'</div>'
}
const c29Docs=c19DocsPanel;c19DocsPanel=function(){return c29Docs()+c29DocumentPanel()};
const c29Disconnect=c8Disconnect;c8Disconnect=function(){c29Tables=null;c29Excel=null;c29TagFilter="";return c29Disconnect()};
const c29Validate=czVaultValid;czVaultValid=function(v){
 return c29Validate(v)&&(v?.compass?.operationsPlus?.documents||[]).every(d=>d.tags===undefined||Array.isArray(d.tags)&&d.tags.length<=8&&d.tags.every(t=>typeof t==="string"&&t.length>0&&t.length<=30&&/^[\p{L}\p{N} _-]+$/u.test(t))&&new Set(d.tags).size===d.tags.length)
};
document.addEventListener("change",async e=>{
 if(!S||!["c29-pdf","c29-xlsx"].includes(e.target.id))return;
 const st=S,epoch=c19Epoch,file=e.target.files?.[0],isPDF=e.target.id==="c29-pdf";if(!file)return;
 try{const value=await (isPDF?c29PdfTables(file):c29ExcelStats(file));if(S!==st||epoch!==c19Epoch||document.hidden)return;if(isPDF)c29Tables=value;else c29Excel=value;render()}
 catch(err){if(S===st&&epoch===c19Epoch)toast(String(err.message||"Local analysis failed").slice(0,180))}
});
document.addEventListener("click",e=>{
 const b=e.target.closest("[data-c29]");if(!S||!b)return;const st=S;
 if(b.dataset.c29==="tags"){const d=c22().documents.find(d=>d.id===b.dataset.id);if(!d)return;form("Document tags",field("Comma-separated tags","tags","text",(d.tags||[]).join(", "),"maxlength='250'"),async f=>{if(S!==st)return;const tags=c29Tags(f.get("tags"));await c22Change(x=>{const current=x.documents.find(v=>v.id===d.id);if(!current)throw Error("Document removed.");current.tags=tags})})}
 if(b.dataset.c29==="tagFilter"){const tags=["",...new Set(c22().documents.flatMap(d=>d.tags||[]))];form("Filter extracts",selection("Tag","tag",tags,c29TagFilter),async d=>{if(S===st){c29TagFilter=String(d.get("tag")||"");render()}})}
 if(b.dataset.c29==="table"){const t=c29Tables?.tables[Number(b.dataset.index)];if(t&&confirm("Export an unencrypted table candidate? Verify against the original first."))c19Download("compass-table-page-"+t.page+".csv",c19Csv(t.rows),"text/csv")}
});


/* Contextual local review. Recommendations are based on explicitly recorded inputs. */
function c30GoalPace(goal,day){
 if(!goal||!Number.isFinite(goal.target)||goal.target<=0||!Number.isFinite(goal.progress)||!validDay(day))return null;
 const remaining=Math.max(0,goal.target-goal.progress),days=validDay(goal.date)?Math.round((Date.parse(goal.date)-Date.parse(day))/86400000):null;
 return {title:String(goal.title||"Goal").slice(0,140),remaining,days,weekly:remaining===0?0:days!==null&&days>0?remaining*7/days:null,overdue:remaining>0&&days!==null&&days<0}
}
function c30HabitReview(routines,day){
 const a=new Set(czDays(7,day)),b=new Set(czDays(7,c7DayOffset(day,-7)));
 return routines.filter(r=>r&&typeof r.title==="string"&&Array.isArray(r.days)).map(r=>{const dates=new Set(r.days.filter(validDay));return {title:r.title,current:[...dates].filter(d=>a.has(d)).length,previous:[...dates].filter(d=>b.has(d)).length}}).sort((x,y)=>x.current-y.current||x.title.localeCompare(y.title)).slice(0,15)
}
function c30BudgetRisk(f,settings){
 const rows=[];
 if(f.balance===null||!Number.isFinite(f.balance))rows.push("No recorded balance available.");
 else if(f.shortfall>0)rows.push("Recorded bills and reserved amounts exceed modeled balance by "+money(f.shortfall)+". Verify the balance and due amounts.");
 if(f.safe!==null&&Number.isFinite(f.safe)&&f.safe<=0)rows.push("Recorded flexible-spending allowance is exhausted for today.");
 if(!validDay(settings.payday))rows.push("No valid next payday set; daily allowance estimate is incomplete.");
 return rows
}
function c30NextSteps(state,day){
 const tasks=c28Priority(state.tasks,day),due=state.bills.filter(b=>!b.paid&&validDay(b.date)&&b.date<=day),g=state.goals.map(r=>c30GoalPace(r,day)).filter(Boolean),notes=[];
 if(due.length)notes.push("Review "+due.length+" recorded due or overdue bills before discretionary spending.");
 if(tasks.some(t=>t.rank===0))notes.push("Review overdue task: "+tasks.find(t=>t.rank===0).title+". Keep or reschedule it explicitly.");
 else if(tasks.some(t=>t.rank===1))notes.push("Next due task: "+tasks.find(t=>t.rank===1).title+".");
 const goal=g.find(r=>r.overdue)||g.find(r=>r.remaining>0&&r.days!==null&&r.days<=7);
 if(goal)notes.push("Review target "+goal.title+"; "+goal.remaining+" units remaining"+(goal.overdue?" past deadline.":"."));
 const h=c30HabitReview(state.compass?.routines||[],day).find(r=>r.current<r.previous);
 if(h)notes.push("Recorded completions for "+h.title+" fell from "+h.previous+" to "+h.current+". Review logging and schedule.");
 return notes.length?notes:["No flagged local priorities from these records. Choose your next measurable action."];
}
function c30MemorySearch(rows,q){
 const query=cmNorm(q),terms=[...new Set(c16Words(q))];if(!terms.length)return [];
 const stem=t=>t.length>5?t.replace(/(?:ies|ing|ed|es|s)$/,""):t;
 const match=(word,term)=>word===term||stem(word)===stem(term)||(term.length>=5&&word.startsWith(term))||(word.length>=5&&term.startsWith(word));
 return rows.filter(r=>r&&typeof r.text==="string").map((r,i)=>{
  const title=c16Words(r.title||""),body=c16Words(r.text),all=[...title,...body];
  const found=terms.filter(t=>all.some(w=>match(w,t))),titleHits=terms.filter(t=>title.some(w=>match(w,t))).length;
  const hits=found.length,coverage=hits/terms.length,exact=!!query&&cmNorm(r.text).includes(query);
  const phrase=!!query&&cmNorm((r.title||"")+" "+r.text).includes(query);
  const age=Number.isFinite(Date.parse(r.updatedAt||r.day||""))?Math.max(0,(Date.now()-Date.parse(r.updatedAt||r.day))/86400000):3650;
  const recency=1/(1+age/180),score=(exact?100:0)+(phrase?35:0)+(coverage*30)+(titleHits*8)+(hits*2)+recency;
  return {r,i,hits,coverage,exact,score,titleHits};
 }).filter(r=>r.hits>0&&r.coverage>=.5)
 .sort((a,b)=>b.score-a.score||b.coverage-a.coverage||b.hits-a.hits||b.i-a.i).slice(0,8)
}
function c30ResearchDigest(records,reviews){
 const rows=records.filter(r=>r&&r.status==="Complete").slice(-5).reverse(),lines=["Source digest of saved research. Titles, excerpts and user assessments are evidence pointers, not verified facts."],urls=new Set();
 for(const r of rows){const info=c28Evidence(r);lines.push("\nTopic: "+String(r.question||"").slice(0,300),"Retrieved: "+String(r.retrieved||r.day||"unknown"),info.assessment);for(const s of info.sources.slice(0,5)){urls.add(s.url);lines.push(s.title+" — "+s.url+(s.snippet?"\nExcerpt: "+s.snippet:""))}
  for(const v of reviews.filter(v=>v.researchId===r.id).slice(-3)){lines.push("User assessment: "+v.verdict+" — "+v.claim);for(const u of v.links||[]){if(info.sources.some(s=>s.url===u))urls.add(u)}}
 }
 return {body:lines.join("\n").slice(0,18000),count:rows.length,links:[...urls]}
}
function c30Meals(target,meals){if(!Number.isFinite(target)||target<=0||target>500||!Number.isInteger(meals)||meals<2||meals>6)throw Error("Choose a personal protein target and 2–6 meals.");const base=Math.floor(target/meals),remaining=Math.round(target)-base*meals;return Array.from({length:meals},(_,i)=>base+(i<remaining?1:0))}
function c30Smoking(baseline,target,weeks){if(!Number.isInteger(baseline)||baseline<1||baseline>500||!Number.isInteger(target)||target<0||target>baseline||!Number.isInteger(weeks)||weeks<1||weeks>12)throw Error("Use your own recorded weekly session baseline, lower target and 1–12 weeks.");return Array.from({length:weeks},(_,i)=>({week:i+1,sessions:Math.round(baseline+(target-baseline)*(i+1)/weeks)}))}
function c30Boxing(minutes,focus){if(!Number.isInteger(minutes)||minutes<20||minutes>60||!["Footwork","Jab and guard","Defense","Combinations"].includes(focus))throw Error("Choose 20–60 minutes and a technique focus.");const rounds=Math.floor((minutes-10)/3),rest=Math.max(0,minutes-10-rounds*3);return {focus,rounds,rest,warmup:5,cooldown:5,detail:{"Footwork":"Practice balanced stance, step-and-slide and controlled pivots.","Jab and guard":"Practice relaxed jabs, return the hand to guard and reset stance.","Defense":"Practice controlled slips, blocks and step-backs with a coach or shadowboxing.","Combinations":"Practice simple two- and three-punch combinations at controlled effort."}[focus]}}
function c30ContextStyle(input){const t=String(input||"").toLowerCase();if(/^(?:help me understand|compare|analy[sz]e|explain|review my finances|check my budget)\b/.test(t))return "calm";if(/^(?:create|add|list|show|schedule|remind me|plan)\b/.test(t))return "crisp";return null}
let c30PlanText="";
function c30Panel(){return '<div class="card"><h2>Context review</h2><p>Local suggestions based on your own records. Nothing is transmitted to AI.</p>'+c30NextSteps(S,date()).map(t=>'<p>'+esc(t)+'</p>').join("")+'<button data-c30="digest">Export research digest</button> <button data-c30="memory">Search related memory</button><details><summary>Goal pace and routines</summary>'+S.goals.map(g=>c30GoalPace(g,date())).filter(Boolean).slice(0,12).map(r=>'<p>'+esc(r.title+" · "+r.remaining+" remaining"+(r.weekly!==null?" · arithmetic pace "+Number(r.weekly.toFixed(2))+" units/week":""))+'</p>').join("")+c30HabitReview(cx().routines,date()).map(r=>'<p>'+esc(r.title+" · "+r.previous+" → "+r.current+" logged completions")+'</p>').join("")+'</details></div>'}
function c30HealthPanel(){return '<div class="card"><h2>Personal practice plans</h2><p>Use your own targets and available time. No medical assessment or sparring prescription.</p><button data-c30="meal">Split protein target</button> <button data-c30="smoking">Model reduction target</button> <button data-c30="boxing">Build technique session</button>'+(c30PlanText?'<p style="white-space:pre-wrap">'+esc(c30PlanText)+'</p>':'')+'</div>'}
const c30Tools=c15AssistantTools;c15AssistantTools=function(){return c30Tools()+c30Panel()};
const c30Health=czHealth;czHealth=function(){return c30Health()+c30HealthPanel()};
const c30Money=cash;cash=function(){return c30Money()+'<div class="card"><h2>Recorded budget flags</h2>'+c30BudgetRisk(finance(),S.settings).map(t=>'<p>'+esc(t)+'</p>').join("")+'<small>These are bookkeeping checks, not verified balances or financial advice.</small></div>'};
const c30Settings=settings;settings=function(){return c30Settings()+'<div class="card"><h2>Contextual speech style</h2><p>Optional voice-rate selection based on the type of request, not inferred mood or personality. Your saved default is unchanged.</p><button data-c30="style">'+(c25().contextStyle?"Disable":"Enable")+' contextual style</button></div>'};
const c30Prosody=cvProsody;cvProsody=function(style){if(S&&c25().contextStyle){const last=S.chat.filter(r=>r.role==="you").at(-1);style=c30ContextStyle(last?.text)||style}return c30Prosody(style)};
const c30Disconnect=c8Disconnect;c8Disconnect=function(){c30PlanText="";return c30Disconnect()};
const c30Validate=czVaultValid;czVaultValid=function(v){return c30Validate(v)&&(v?.compass?.completion?.contextStyle===undefined||typeof v.compass.completion.contextStyle==="boolean")};
const c30Cmd=command;command=async function(raw){
 if(!S)return;const st=S,t=c14Text(raw);
 if(ci().active||ci().casualPending)return c30Cmd(raw);
 let result=null;
 if(/^(?:what should i do next|review my priorities|give me my next priorities)$/i.test(t))result=c30NextSteps(S,date()).join("\n");
 else if(/^(?:review my habits|habit progression)$/i.test(t)){const rows=c30HabitReview(cx().routines,date());result=rows.length?rows.map(r=>r.title+": "+r.previous+" → "+r.current+" recorded completions.").join("\n"):"No routines recorded."}
 else if(/^(?:review my relationships|relationship review)$/i.test(t)){const rows=cz().records.filter(r=>r.kind==="Relationships"&&r.status!=="Complete").slice(0,8);result=rows.length?rows.map(r=>r.title+(r.next?" · your chosen next action: "+r.next:" · no next action set")).join("\n"):"No open relationship records. Use Life management to add your own next actions."}
 if(result===null)return c30Cmd(raw);
 if(!c24Ready()||c25Busy||c26Busy)return;
 try{await c23LocalReply(String(raw),result)}catch(e){if(S===st)toast("Local review could not be saved.")}
};
document.addEventListener("click",async e=>{
 const b=e.target.closest("[data-c30]");if(!b||!S)return;const st=S;
 try{switch(b.dataset.c30){
 case "digest":{const r=c30ResearchDigest(c11().research,c24().researchReviews);if(!r.count)throw Error("No saved research.");if(confirm("Export an unencrypted source digest of the last "+r.count+" research records?"))c19Download("compass-source-digest-"+date()+".txt",r.body,"text/plain");break}
 case "memory":form("Related memory search",field("Search terms","q","text","","required maxlength='160'"),async d=>{if(S!==st)return;const q=String(d.get("q")),rows=c30MemorySearch(c16MemoryRows(false),q);c19Analysis=rows.length?rows.map(r=>"Saved "+r.r.kind+" · "+r.hits+" matching terms\n"+r.r.text.slice(0,450)).join("\n\n")+" \nRelated matches, not proof of an answer.":"No relevant saved notes.";render()});break;
 case "meal":form("Protein target split",field("Your daily target (g)","target","number",S.settings.protein,"required min='1' max='500' step='1'")+field("Meals per day","meals","number",3,"required min='2' max='6' step='1'"),async d=>{if(S===st){c30PlanText=c30Meals(Number(d.get("target")),Number(d.get("meals"))).map((n,i)=>"Meal "+(i+1)+": "+n+" g of your chosen target").join("\n")+"\nUse foods you tolerate and have access to. A target split is arithmetic, not a prescribed diet.";render()}});break;
 case "smoking":form("Model smoking reduction",field("Your weekly session baseline","baseline","number","","required min='1' max='500' step='1'")+field("Your chosen weekly target","target","number",0,"required min='0' max='500' step='1'")+field("Weeks","weeks","number",4,"required min='1' max='12' step='1'"),async d=>{if(S===st){c30PlanText=c30Smoking(...["baseline","target","weeks"].map(k=>Number(d.get(k)))).map(r=>"Week "+r.week+": "+r.sessions+" sessions target").join("\n")+"\nSelf-selected planning targets, not a medical taper. For nicotine dependence, professional cessation support can help.";render()}});break;
 case "boxing":form("Controlled boxing technique",field("Session minutes","minutes","number",30,"required min='20' max='60' step='1'")+selection("Skill focus","focus",["Footwork","Jab and guard","Defense","Combinations"],"Footwork"),async d=>{if(S===st){const r=c30Boxing(Number(d.get("minutes")),String(d.get("focus")));c30PlanText="5 min warmup; "+r.rounds+" rounds of 2 min technique and 1 min recovery; "+r.rest+" min additional recovery; 5 min cooldown.\n"+r.detail+"\nNo hard sparring or load increase. Stop if pain, dizziness or unusual symptoms.";render()}});break;
 case "style":await c25Change(x=>{x.contextStyle=!x.contextStyle});break;
 }}catch(err){if(S===st)toast(String(err.message||"Local review failed").slice(0,180))}
});

/* Compass 2.0: local specialist agent team and persistent delegated work.
   These workers execute bounded, read-only tools. No paid model or remote
   computer is implied. Public research is the sole optional network job. */
const c31Roles={
 chief:{name:"Chief of Staff",icon:"✧",desc:"Combines planner, finance, career and wellness reviews into one priority briefing."},
 planner:{name:"Secretary",icon:"◷",desc:"Reviews your calendar, outstanding tasks and upcoming appointments."},
 finance:{name:"Finance",icon:"$",desc:"Summarizes recorded cash flow, bills and budget flags."},
 career:{name:"Career",icon:"↗",desc:"Reviews career and learning records with your recorded next actions."},
 projects:{name:"Projects",icon:"▣",desc:"Reports open projects and unfinished milestones."},
 wellness:{name:"Wellness",icon:"♡",desc:"Reviews logged activity and coverage over the last two weeks."},
 research:{name:"Research",icon:"⌕",desc:"Finds public source references via Wikipedia and Crossref, without paid search."}
};
const c31Repeat=["once","daily","weekly"],c31Statuses=["Queued","Scheduled","Completed","Paused","Failed"];
let c31Busy=false,c31Controller=null,c31View=null;
function c31(){return cx().agentTeam??={jobs:[],runs:[]}}
function c31Clock(now=new Date()){return String(now.getHours()).padStart(2,"0")+":"+String(now.getMinutes()).padStart(2,"0")}
function c31NewJob(role,repeat,day,time,query=""){
 if(!Object.hasOwn(c31Roles,role)||!c31Repeat.includes(repeat)||!validDay(day)||!c7Time(time))throw Error("Choose a valid agent and schedule.");
 if(role==="research"){
  query=c23PublicQuery(query);if(!c28ResearchIntent("research "+query))throw Error("Use a public topic, not private records.");
 }else query="";
 return {id:uid(),role,repeat,day,time,query,enabled:true,status:"Queued",error:"",last:""};
}
function c31JobValid(j){
 return !!j&&typeof j.id==="string"&&j.id.length>0&&j.id.length<=100&&Object.hasOwn(c31Roles,j.role)&&c31Repeat.includes(j.repeat)&&validDay(j.day)&&c7Time(j.time)&&typeof j.query==="string"&&j.query.length<=300&&(j.role==="research"?!!j.query:j.query==="")&&typeof j.enabled==="boolean"&&c31Statuses.includes(j.status)&&typeof j.error==="string"&&j.error.length<=200&&typeof j.last==="string"&&j.last.length<=40;
}
function c31Valid(v){
 const x=v?.compass?.agentTeam;if(x===undefined)return true;
 if(!x||Array.isArray(x)||!Array.isArray(x.jobs)||x.jobs.length>40||!Array.isArray(x.runs)||x.runs.length>60||!x.jobs.every(c31JobValid)||new Set(x.jobs.map(j=>j.id)).size!==x.jobs.length)return false;
 return x.runs.every(r=>r&&typeof r.id==="string"&&r.id.length<=100&&typeof r.jobId==="string"&&r.jobId.length<=100&&Object.hasOwn(c31Roles,r.role)&&typeof r.at==="string"&&r.at.length<=40&&Number.isFinite(Date.parse(r.at))&&typeof r.body==="string"&&r.body.length>0&&r.body.length<=12000);
}
const c31ValidBase=czVaultValid;czVaultValid=function(v){return c31ValidBase(v)&&c31Valid(v)};
function c31Due(jobs,day,clock){
 return jobs.filter(j=>j.enabled&&["Queued","Scheduled"].includes(j.status)&&(j.day<day||j.day===day&&j.time<=clock)).sort((a,b)=>(a.day+a.time).localeCompare(b.day+b.time))[0]||null;
}
function c31NextRun(j,day,clock){
 if(j.repeat==="once"){j.enabled=false;j.status="Completed";return}
 if(j.day<day||j.day===day&&j.time<=clock)j.day=c7DayOffset(day,j.repeat==="daily"?1:7);
 j.status=j.enabled?"Scheduled":"Paused";
}
function c31LocalReport(role,day=date()){
 const list=(rows,empty)=>rows.length?rows.map(v=>"• "+v):[empty];
 const clean=v=>String(v??"").slice(0,180);
 switch(role){
 case "planner":{
  const tasks=c28Priority(S.tasks,day).slice(0,7),events=cx().events.filter(e=>e.day>=day&&e.day<=c7DayOffset(day,6)).sort((a,b)=>(String(a.day)+String(a.time)).localeCompare(String(b.day)+String(b.time))).slice(0,8);
  return ["Schedule and priorities · "+day,...list(tasks.map(t=>clean(t.title)+" · "+t.day+(t.rank===0?" (overdue)":t.rank===1?" (today)":"")),"No unfinished tasks."),"Upcoming seven-day calendar:",...list(events.map(e=>e.day+" "+e.time+" · "+clean(e.title)),"No recorded events in this period."),"Only saved Compass calendar records are included."].join("\n");
 }
 case "finance":{
  const days=czDays(7,day),rows=c23Cashflow(S.logs,days),incoming=rows.reduce((a,r)=>a+r.income,0),outgoing=rows.reduce((a,r)=>a+r.outflow,0),bills=S.bills.filter(b=>!b.paid&&b.date<=c7DayOffset(day,7)).sort((a,b)=>a.date.localeCompare(b.date)).slice(0,8);
  return ["Recorded seven-day finances · "+day,"Income: "+money(incoming)+" | Outflow: "+money(outgoing)+" | Net: "+money(incoming-outgoing),...c30BudgetRisk(finance(),S.settings),"Bills due or upcoming:",...list(bills.map(b=>clean(b.title)+" · "+money(b.amount)+" · "+b.date),"No unpaid bills recorded for this period."),"Local estimates only; no bank or credit account was accessed."].join("\n");
 }
 case "career":{
  const rows=cz().records.filter(r=>["Career","Learning"].includes(r.kind)&&r.status!=="Complete").slice(0,8);
  return ["Career & learning · "+day,...list(rows.map(r=>clean(r.title)+" · "+(r.next?"Next: "+clean(r.next):"No next action recorded")),"No open career or learning records. Add goals in Life management."),"No applications have been sent."].join("\n");
 }
 case "projects":{
  const rows=c7().projects.filter(p=>p.steps.some(m=>!m.done)).slice(0,8);
  return ["Project progress · "+day,...list(rows.map(p=>clean(p.title)+" · "+p.steps.filter(m=>m.done).length+"/"+p.steps.length+" complete · Next: "+clean(p.steps.find(m=>!m.done)?.title)),"No unfinished project milestones recorded."),"This is a local project report, not a code-editing agent."].join("\n");
 }
 case "wellness":return ["Recorded wellness review · "+day,...c24CompareWeeks(S.logs,day).map(c24TrendText),"Missing records are unknown. No medical diagnosis or treatment recommendation."].join("\n");
 case "chief":{
  // Real local delegation to the four specialist workers. No extra model calls.
  const parts=["planner","finance","career","wellness"].map(id=>c31Roles[id].name+"\n"+c31LocalReport(id,day));
  return ["Chief of Staff · "+day,"Top priorities",...c30NextSteps(S,day).map(t=>"• "+clean(t)),"Specialist findings",...parts,"No records were changed."].join("\n\n").slice(0,12000);
 }
 default:throw Error("This job requires external public research.");
 }
}
function c31ResearchReport(result){return (result.answer+"\n\nSources:\n"+result.sources.map(s=>s.title+" · "+s.url).join("\n")).slice(0,12000)}
function c31Ready(){return !c31Busy&&c24Ready()&&!c25Busy&&!c26Busy}
async function c31Mutate(fn){
 if(!c31Ready())throw Error("Finish the current operation first.");
 const st=S,before=JSON.stringify(c31());c31Busy=true;c22Busy=true;
 try{const value=fn(c31());await persist();if(S===st)render();return value}
 catch(err){if(S===st){cx().agentTeam=JSON.parse(before);render()}throw err}
 finally{c31Busy=false;c22Busy=false}
}
async function c31Run(id,now=new Date(),lookup=c23PublicLookup){
 if(!c31Ready()||document.hidden)throw Error("Agent requires Compass to be visible and unlocked.");
 const x=c31(),j=x.jobs.find(r=>r.id===id);if(!j)throw Error("Job not found.");
 if(j.role==="research"&&!c18Allowed("research"))throw Error("Public research is paused in Permissions center.");
 const st=S,before=JSON.stringify(x),day=date(now),clock=c31Clock(now);
 let controller=null,timer=null;
 c31Busy=true;c22Busy=true;
 try{
  let body="";
  if(j.role==="research"){
   const topic=c23PublicQuery(j.query);if(!c28ResearchIntent("research "+topic))throw Error("Public topic required.");
   controller=new AbortController();c31Controller=controller;timer=setTimeout(()=>controller.abort(),18000);
   body=c31ResearchReport(await lookup(topic,{signal:controller.signal}));
   if(document.hidden||S!==st||!c18Allowed("research"))return null;if(controller.signal.aborted)throw Error("Public lookup timed out.");
  }else body=c31LocalReport(j.role,day).slice(0,12000);
  if(S!==st||document.hidden)return null;
  const at=now.toISOString();x.runs.push({id:uid(),jobId:j.id,role:j.role,at,body});x.runs=x.runs.slice(-60);
  j.last=at;j.error="";c31NextRun(j,day,clock);
  await persist();if(S===st){if(page==="agents")render();toast(c31Roles[j.role].name+" · report ready.")}
  return body;
 }catch(err){
  if(S===st){
   cx().agentTeam=JSON.parse(before);
   if(!document.hidden){
    const failed=c31().jobs.find(v=>v.id===id);if(failed){failed.status="Failed";failed.enabled=false;failed.error="Job did not complete. Review the settings and retry.";try{await persist()}catch{cx().agentTeam=JSON.parse(before)}}
    if(page==="agents")render();
   }
  }
  throw err;
 }finally{clearTimeout(timer);if(c31Controller===controller)c31Controller=null;c31Busy=false;c22Busy=false}
}
async function c31Tick(){
 if(!S||document.hidden||$("modal").open||!c31Ready())return;
 const now=new Date(),eligible=c31().jobs.filter(j=>j.role!=="research"||c18Allowed("research")),j=c31Due(eligible,date(now),c31Clock(now));if(!j)return;
 try{await c31Run(j.id,now)}catch{if(S)toast("Agent job needs attention. Open Agents.")}
}
setInterval(()=>void c31Tick(),30000);
document.addEventListener("visibilitychange",()=>{if(document.hidden)c31Controller?.abort();else void c31Tick()});
const c31Disconnect=c8Disconnect;c8Disconnect=function(){c31Controller?.abort();c31View=null;return c31Disconnect()};
function c31Panel(){
 const x=c31(),ready=x.jobs.filter(j=>j.enabled).length;
 const roles=Object.entries(c31Roles).map(([id,r])=>'<div class="card"><div class="row"><h2>'+esc(r.icon+" "+r.name)+'</h2><button class="small primary" data-c31="new" data-role="'+id+'">Assign</button></div><p>'+esc(r.desc)+'</p></div>').join("");
 const jobs=cxList(x.jobs.slice().reverse(),j=>'<div class="list"><div class="row"><strong>'+esc(c31Roles[j.role].name)+'</strong><small>'+esc(j.status)+'</small></div>'+(j.query?'<p>'+esc(j.query)+'</p>':'')+'<p class="muted">'+esc(j.repeat+" · "+j.day+" "+j.time)+(j.last?' · Last '+esc(j.last.slice(0,10)):'')+'</p>'+(j.error?'<p class="danger">'+esc(j.error)+'</p>':'')+'<button class="small" data-c31="run" data-id="'+esc(j.id)+'">'+(j.status==="Completed"?"Run again":j.status==="Failed"?"Retry":"Run now")+'</button> '+(j.status==="Completed"?'':'<button class="small" data-c31="toggle" data-id="'+esc(j.id)+'">'+(j.enabled?"Pause":"Resume")+'</button> ')+'<button class="small" data-c31="remove" data-id="'+esc(j.id)+'">Remove</button></div>',"No delegated jobs. Choose a specialist to get started.");
 const runs=cxList(x.runs.slice().reverse(),r=>'<details class="list"><summary>'+esc(c31Roles[r.role].name+" · "+new Date(r.at).toLocaleString())+'</summary><p style="white-space:pre-wrap;overflow-wrap:anywhere">'+esc(r.body)+'</p><button class="small" data-c31="export" data-id="'+esc(r.id)+'">Export report</button></details>',"Reports will appear here after a job completes.");
 const view=c31View||(x.jobs.length?"jobs":"team"),tabs=[["team","Team"],["jobs","Jobs ("+x.jobs.length+")"],["results","Results ("+x.runs.length+")"]];
 return '<p class="eyebrow">COMPASS</p><div class="row"><h1>Agents</h1><button data-c31="new" class="primary">New job</button></div><p class="muted">Free local workers · '+ready+' active '+(ready===1?"job":"jobs")+'. Scheduled jobs run while Compass is open and visible.</p><div class="grid" style="grid-template-columns:repeat(3,minmax(0,1fr));gap:6px;margin:12px 0">'+tabs.map(([id,label])=>'<button class="'+(view===id?'primary':'')+'" data-c31="tab" data-tab="'+id+'" aria-pressed="'+(view===id)+'">'+esc(label)+'</button>').join("")+'</div>'+(view==="team"?'<div class="grid">'+roles+'</div>':view==="jobs"?'<div class="card"><h2>Job queue</h2>'+jobs+'</div>':'<div class="card"><h2>Completed work</h2>'+runs+'</div>');
}
function c31JobEditor(role="chief"){
 const st=S;
 if(!Object.hasOwn(c31Roles,role))role="chief";
 const opts=Object.entries(c31Roles).map(([id,r])=>'<option value="'+id+'" '+(id===role?'selected':'')+'>'+esc(r.name)+'</option>').join("");
 form("Delegate a job",'<label>Specialist<select name="role">'+opts+'</select></label><label>Schedule<select name="repeat"><option value="once">One time</option><option value="daily">Daily</option><option value="weekly">Weekly</option></select></label>'+field("Start date","day","date",date(),"required min='"+date()+"'")+field("Time","time","time",c31Clock(),"required")+field("Public research topic (Research only)","topic","text","","maxlength='300'")+'<p class="muted">Local reports use your saved records. Research queries leave the device only after explicit approval.</p>',async d=>{
  if(S!==st)return;
  const id=String(d.get("role")),j=c31NewJob(id,String(d.get("repeat")),String(d.get("day")),String(d.get("time")),String(d.get("topic")||""));
  if(j.role==="research"&&!confirm("Send this public topic to Wikipedia and Crossref at the chosen schedule? Do not include private information.\n\n"+j.query))return;
  c31View="jobs";await c31Mutate(x=>{if(x.jobs.length>=40)throw Error("Job queue full. Remove an old job.");x.jobs.push(j)});
  toast("Job assigned. Use Run now or leave Compass open until due.");
 });
}
document.addEventListener("click",async e=>{
 const b=e.target.closest("[data-c31]");if(!b||!S)return;const st=S,id=b.dataset.id;
 try{switch(b.dataset.c31){
 case "new":c31JobEditor(b.dataset.role);break;
 case "tab":if(["team","jobs","results"].includes(b.dataset.tab)){c31View=b.dataset.tab;render()}break;
 case "run":if(await c31Run(id)){c31View="results";if(S===st)render()}break;
 case "toggle":await c31Mutate(x=>{const j=x.jobs.find(v=>v.id===id);if(!j||j.status==="Completed")return;j.enabled=!j.enabled;j.status=j.enabled?"Queued":"Paused";j.error=""});break;
 case "remove":if(confirm("Remove this job? Completed reports will stay in history."))await c31Mutate(x=>{x.jobs=x.jobs.filter(v=>v.id!==id)});break;
 case "export":{const r=c31().runs.find(v=>v.id===id);if(r&&confirm("Export this report as unencrypted text?"))c19Download("compass-agent-"+r.role+"-"+r.at.slice(0,10)+".txt",r.body,"text/plain");break}
 }}catch(err){if(S===st)toast(String(err.message||"Agent operation failed.").slice(0,180))}
});
const c31CommandBase=command;command=async function(raw){
 if(!S)return;const t=c14Text(raw);if(ci().active||ci().casualPending)return c31CommandBase(raw);
 if(/^(?:open|show|list)(?: me)?(?: my| the)? (?:agents|agent team|specialist agents|agent jobs)$/i.test(t)){go("agents");return}
 const match=t.match(/^(ask|run|assign) (?:the |my )?(chief of staff|secretary|planner|finance|career|projects|wellness|research)(?: agent)?$/i);
 if(match){
  const role=({"chief of staff":"chief",secretary:"planner",planner:"planner",finance:"finance",career:"career",projects:"projects",wellness:"wellness",research:"research"})[match[2].toLowerCase()],st=S;
  if(match[1].toLowerCase()==="run"&&role!=="research"){
   try{
    const j=c31NewJob(role,"once",date(),c31Clock());
    c31View="results";go("agents");
    await c31Mutate(x=>{if(x.jobs.length>=40)throw Error("Job queue full. Remove an old job.");x.jobs.push(j)});
    if(S===st&&await c31Run(j.id)&&S===st)await c23LocalReply(String(raw),c31Roles[role].name+" completed the local report. Open Agents, Results, to review it.");
   }catch(err){if(S===st)toast(String(err.message||"Agent request failed.").slice(0,180))}
   return;
  }
  go("agents");c31JobEditor(role);return;
 }
 return c31CommandBase(raw);
};
