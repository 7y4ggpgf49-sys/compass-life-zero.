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
const c23Version="1.6";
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
