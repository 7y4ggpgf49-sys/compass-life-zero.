/* Compass 1.3 executive workspace. Local-first, explicit approval, bounded tools. */
const c19Version="1.3";
let c19Busy=false,c19Weather=null,c19Document=null,c19Analysis="",c19Report=null,c19Epoch=0;
function c19(){const x=cx().executive??={};x.missions??=[];x.style??="balanced";x.weatherAllowed??=false;x.missionReceipts??=[];return x}
const c19Disconnect=c8Disconnect;c8Disconnect=function(){c19Epoch++;c19Weather=null;c19Document=null;c19Analysis="";c19Report=null;return c19Disconnect()};
function c19Mission(title,objective,day,steps){
 title=c11Title(title,100);objective=c11Title(objective,700);if(!c18Date(day))throw Error("Choose a target date within the next year");
 if(!Array.isArray(steps)||steps.length<1||steps.length>5)throw Error("Enter one to five steps");
 const actions=steps.map(t=>c11Action({type:"task",title:t,date:day},date()));
 c16Preflight(actions);return {id:uid(),title,objective,day,status:"draft",actions,links:[],created:new Date().toISOString()};
}
function c19MissionProgress(m,tasks=S.tasks){const links=m.links||[],done=links.filter(id=>tasks.some(t=>t.id===id&&t.done)).length,missing=links.filter(id=>!tasks.some(t=>t.id===id)).length;return {done,missing,total:m.actions.length,status:m.status==="draft"?"draft":missing?"needs review":done===m.actions.length?"complete":"active"}}
function c19Milestones(goal,day){return ["Define a measurable result: "+goal.slice(0,90),"Identify requirements and next practical action","Complete first milestone and review progress"].map(title=>c11Action({type:"task",title,date:day},date()))}
async function c19SaveMission(m){
 if(!S||c19Busy)throw Error("Another mission operation is running");
 const x=c19();if(x.missions.length>=40)throw Error("Mission limit reached");if(x.missions.some(v=>v.id===m.id))throw Error("Mission already exists");
 x.missions.push(m);try{await persist()}catch(e){x.missions=x.missions.filter(v=>v!==m);throw e}render();
}
async function c19Execute(m){
 if(!S||c19Busy||m.status!=="draft"||!c19().missions.includes(m))throw Error("Mission is not ready");
 if(m.actions.some(a=>a.type!=="task"))throw Error("Missions may create local tasks only");
 const actions=m.actions.map(a=>c11Action(a,date()));c16Preflight(actions);
 if(!confirm("Create these "+actions.length+" local tasks?\n\n"+actions.map(c11Describe).join("\n")))return;
 const st=S,x=c19(),oldTasks=S.tasks.slice(),oldApprovals=c11().approvals.slice(),oldLinks=m.links.slice(),oldStatus=m.status,oldReceipts=x.missionReceipts.slice();
 c19Busy=true;
 try{
  for(const a of actions){const n=S.tasks.length;c11Apply(a);const t=S.tasks[n];if(S.tasks.length!==n+1||!t||t.title!==a.title||t.date!==a.date)throw Error("Task verification failed");m.links.push(t.id)}
  if(new Set(m.links).size!==actions.length)throw Error("Duplicate mission record ID");
  m.status="active";x.missionReceipts.push({id:uid(),mission:m.id,count:actions.length,at:new Date().toISOString()});x.missionReceipts=x.missionReceipts.slice(-100);
  await persist();if(S===st){render();toast("Mission activated. "+actions.length+" tasks verified and saved.")}
 }catch(e){if(S===st){S.tasks=oldTasks;c11().approvals=oldApprovals;m.links=oldLinks;m.status=oldStatus;x.missionReceipts=oldReceipts;render()}throw e}finally{c19Busy=false}
}
async function c19Repair(m){if(c19Busy||m.status!=="active")throw Error("Mission not active");const missing=m.links.map((id,i)=>({id,i})).filter(v=>!S.tasks.some(t=>t.id===v.id));if(!missing.length)throw Error("No missing mission records");const day=date();const actions=missing.map(v=>c11Action({...m.actions[v.i],date:m.actions[v.i].date<day?day:m.actions[v.i].date},day));c16Preflight(actions);if(!confirm("Recreate "+actions.length+" missing local tasks? Existing records remain."))return;
 const st=S,oldTasks=S.tasks.slice(),oldApprovals=c11().approvals.slice(),oldLinks=m.links.slice(),oldActions=m.actions.slice();c19Busy=true;
 try{for(let i=0;i<actions.length;i++){const n=S.tasks.length;c11Apply(actions[i]);if(S.tasks.length!==n+1)throw Error("Repair verification failed");m.links[missing[i].i]=S.tasks[n].id;m.actions[missing[i].i]=actions[i]}await persist();if(S===st)render()}catch(e){if(S===st){S.tasks=oldTasks;c11().approvals=oldApprovals;m.links=oldLinks;m.actions=oldActions;render()}throw e}finally{c19Busy=false}
}
function c19MissionPanel(){const x=c19();return '<div class="card"><h2>Mission control</h2><p>Track long-term objectives, review plans and create verified local task records. Execution is approval-based, not an unattended agent.</p><button class="primary" data-c19="mission">New mission</button> <button data-c19="aiMission">Ask AI for steps</button>'+cxList(x.missions.slice().reverse(),m=>{const p=c19MissionProgress(m);return '<div class="list"><h3>'+esc(m.title)+'</h3><p>'+esc(m.objective)+'</p><small>'+esc(m.day+" · "+p.status+" · "+p.done+"/"+p.total+" complete")+'</small><details><summary>Mission steps</summary>'+m.actions.map((a,i)=>'<p>'+esc((m.status==="draft"?"Proposed":S.tasks.find(t=>t.id===m.links[i])?.done?"Done":S.tasks.some(t=>t.id===m.links[i])?"Open":"Missing")+" · "+a.title)+'</p>').join("")+'</details>'+(m.status==="draft"?'<button data-c19="execute" data-id="'+esc(m.id)+'">Review &amp; activate</button> ':'')+(p.missing?'<button data-c19="repair" data-id="'+esc(m.id)+'">Review missing tasks</button> ':'')+'<button data-c19="remove" data-id="'+esc(m.id)+'">Remove mission</button></div>'},'No missions yet.')+'<small>Saved task receipts: '+x.missionReceipts.length+'. Task completion reflects actual task records.</small></div>'}
function c19Related(q){return c16Rank(c16MemoryRows(false),q,8)}
function c19ReasonPanel(){return '<div class="card"><h2>Reasoning workspace</h2><p>Compare tradeoffs using your own ratings, retrieve related saved facts, or send a public problem to AI for analysis. Results are recommendations, not verified facts.</p><button data-c18="decision">Compare options</button> <button data-c19="related">Find related memory</button> <button data-c19="reason">Analyze a public problem</button>'+(c19Analysis?'<p style="white-space:pre-wrap">'+esc(c19Analysis)+'</p>':'')+'</div>'}
function c19DocumentText(name,text){if(typeof text!=="string"||!text.trim()||text.length>120000||text.includes("\0"))throw Error("Choose a UTF-8 text document up to 120,000 characters");return {name:String(name).slice(0,120),text:text.replace(/\r\n?/g,"\n"),loaded:new Date().toISOString()}}
function c19Passages(text){return text.split(/\n\s*\n|\n|(?<=[.!?])\s+(?=[A-Z0-9])/).map(v=>v.trim()).filter(Boolean).slice(0,1500)}
function c19Summary(text,limit=5){const lines=c19Passages(text);return lines.slice(0,limit).map((v,i)=>({line:i+1,text:v.slice(0,500)}))}
function c19DocSearch(text,q){const tokens=c16Words(q);if(!tokens.length)return [];return c19Passages(text).map((v,i)=>({line:i+1,text:v,score:tokens.filter(k=>c16Words(v).includes(k)).length})).filter(v=>v.score>0).sort((a,b)=>b.score-a.score||a.line-b.line).slice(0,8).map(v=>({line:v.line,text:v.text.slice(0,600)}))}
function c19DocsPanel(){const d=c19Document;return '<div class="card"><h2>Document workspace</h2><p>Read TXT, Markdown, CSV or JSON locally (maximum 180 KB file and 120,000 characters). PDF and Office extraction are not supported yet. Nothing is uploaded or permanently stored.</p><label>Choose text file<input id="c19-file" type="file" accept=".txt,.md,.csv,.json,text/plain,text/markdown,text/csv,application/json"></label><button data-c19="paste">Paste text</button> '+(d?'<button data-c19="clearDoc">Clear document</button><p>'+esc(d.name+" · "+d.text.length+" characters")+'</p><button data-c19="summary">Extract opening passages</button> <button data-c19="docSearch">Find relevant passages</button> <button data-c19="docReport">Make report</button>':'')+'</div>'}
function c19CsvCell(value){let s=String(value??"");if(/^[\s\u0000-\u001f]*[=+\-@]/.test(s))s="'"+s;return '"'+s.replace(/"/g,'""')+'"'}
function c19Csv(rows){return rows.map(r=>r.map(c19CsvCell).join(",")).join("\r\n")}
// Minimal paginated, ASCII-compatible PDF with byte-accurate xref. No remote library.
function c19PdfText(report){
 const ascii=v=>String(v).normalize("NFKD").replace(/[\u0300-\u036f]/g,"").replace(/[‘’]/g,"'").replace(/[“”]/g,'"').replace(/[–—]/g,"-").replace(/[^\x20-\x7e\n\t]/g,"?").replace(/\t/g,"    ");
 const safe=v=>v.replace(/\\/g,"\\\\").replace(/\(/g,"\\(").replace(/\)/g,"\\)");
 const lines=[];for(const line of ascii(report.title+"\n"+report.date+"\n\n"+report.body).split("\n")){if(!line.length){lines.push("");continue}for(let i=0;i<line.length;i+=88)lines.push(line.slice(i,i+88))}
 const pages=[];for(let i=0;i<lines.length;i+=48)pages.push(lines.slice(i,i+48));if(!pages.length)pages.push([""]);
 const objects=["<< /Type /Catalog /Pages 2 0 R >>","", "<< /Type /Font /Subtype /Type1 /BaseFont /Courier >>"];
 const kids=[];for(const rows of pages){const page=objects.length+1,stream=page+1;kids.push(page+" 0 R");const contents="BT /F1 10 Tf 14 TL 42 748 Td\n"+rows.map((line,i)=>(i?"T*\n":"")+"("+safe(line)+") Tj").join("\n")+"\nET\n";objects.push("<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 3 0 R >> >> /Contents "+stream+" 0 R >>","<< /Length "+contents.length+" >>\nstream\n"+contents+"endstream")}
 objects[1]="<< /Type /Pages /Kids ["+kids.join(" ")+"] /Count "+pages.length+" >>";
 let pdf="%PDF-1.4\n",offsets=[0];for(let i=0;i<objects.length;i++){offsets.push(pdf.length);pdf+=(i+1)+" 0 obj\n"+objects[i]+"\nendobj\n"}const xref=pdf.length;
 return pdf+"xref\n0 "+offsets.length+"\n0000000000 65535 f \n"+offsets.slice(1).map(n=>String(n).padStart(10,"0")+" 00000 n \n").join("")+"trailer\n<< /Size "+offsets.length+" /Root 1 0 R >>\nstartxref\n"+xref+"\n%%EOF\n";
}
function c19Download(name,text,type){const url=URL.createObjectURL(new Blob([text],{type})),a=document.createElement("a");a.href=url;a.download=name;document.body.appendChild(a);a.click();a.remove();setTimeout(()=>URL.revokeObjectURL(url),3000)}
function c19DailyReport(){const d=date();return {title:"Compass daily report",body:[c18Brief("morning"),c18Brief("evening"),"Open missions: "+c19().missions.filter(m=>c19MissionProgress(m).status!=="complete").length,"Recorded data only; not an external account audit."].join("\n\n"),date:d}}
function c19ReportPanel(){const r=c19Report;return '<div class="card"><h2>Document creation</h2><p>Create a private daily report, a custom text document or a spreadsheet-compatible CSV of local tasks. Download a text-only PDF, or use system printing. PDF export uses basic Latin characters; unsupported characters become question marks.</p><button data-c19="dailyReport">Daily report</button> <button data-c19="customReport">Custom report</button> <button data-c19="taskCsv">Export task CSV</button>'+(r?'<div id="c19-report-print"><h2>'+esc(r.title)+'</h2><p>'+esc(r.date)+'</p><p style="white-space:pre-wrap">'+esc(r.body)+'</p></div><button data-c19="textExport">Download TXT</button> <button data-c19="pdfExport">Download PDF</button> <button data-c19="print">Print report</button>':'')+'<small>Exports are unencrypted files outside the vault. Review before saving or sharing.</small></div>'}
function c19Forecast(balance,weeklyIncome,weeklyCosts,oneOff,weeks){if(![balance,weeklyIncome,weeklyCosts,oneOff].every(Number.isFinite)||weeklyIncome<0||weeklyCosts<0||oneOff<0||!Number.isInteger(weeks)||weeks<1||weeks>26)throw Error("Invalid scenario");return Array.from({length:weeks},(_,i)=>({week:i+1,balance:Math.round((balance-oneOff+(i+1)*(weeklyIncome-weeklyCosts))*100)/100}))}
function c19CfoPanel(){const f=finance(),p=cfProjected();return '<div class="card"><h2>Personal CFO scenarios</h2><p>Recorded balance: '+esc(f.balance===null?"Not set":money(f.balance))+' · Projected shortfall: '+esc(p.ready?money(p.shortfall):"Unknown")+'</p><p>Compare hypothetical cash flow using your own assumptions. No bank transfers or investment recommendations.</p><button data-c19="forecast">Model weekly cash flow</button> <button data-c19="purchase">Check purchase against budget</button></div>'}
function c19LivePanel(){return '<div class="card"><h2>Live information</h2><p>US weather forecasts use National Weather Service with explicitly entered, rounded coordinates. News, traffic and local searches open the corresponding external services; no live feed is claimed.</p><button data-c19="weather">Get US forecast</button>'+(c19Weather?'<h3>'+esc(c19Weather.place)+'</h3><small>Retrieved '+esc(c19Weather.retrieved)+'</small>'+cxList(c19Weather.periods,p=>'<div class="list"><strong>'+esc(p.name+" · "+(p.temperature??"?")+"°"+p.unit)+'</strong><p>'+esc(p.short)+'</p></div>')+'<a href="https://www.weather.gov/" target="_blank" rel="noopener noreferrer">National Weather Service</a>':'')+'<p><a href="https://news.google.com/" target="_blank" rel="noopener noreferrer">News</a> · <a href="https://maps.google.com/" target="_blank" rel="noopener noreferrer">Traffic &amp; local places</a> · <a href="https://www.weather.gov/" target="_blank" rel="noopener noreferrer">Weather alerts</a></p></div>'}
function c19StylePanel(){return '<div class="card"><h2>Communication preferences</h2><p>Current: '+esc(c19().style)+'. Select a style for external chat; no automatic psychological profiling or emotion inference.</p><button data-c19="style">Choose response style</button></div>'}
const c19Tools=c15AssistantTools;c15AssistantTools=function(){return c19Tools()+c19MissionPanel()+c19ReasonPanel()+c19DocsPanel()+c19ReportPanel()+c19LivePanel()};
const c19Cash=cash;cash=function(){return c19Cash()+c19CfoPanel()};
const c19Settings=settings;settings=function(){return c19Settings()+c19StylePanel()+'<div class="card"><h2>Executive permissions</h2><button data-c19="weatherPermission">'+(c19().weatherAllowed?"Pause":"Allow")+' public weather requests</button><p>All external calls retain their existing permission checks. Weather coordinates are sent only after approval.</p></div>'};
const c19Home=home;home=function(){const active=c19().missions.filter(m=>c19MissionProgress(m).status!=="complete").length;return (active?'<div class="card row"><span>'+active+' open missions</span><button data-c15-jump="assistant" data-c15-section="Mission control">Review</button></div>':'')+c19Home()};
c15Direct.push(["assistant","Mission control","objectives goals agent steps progress","◎","Mission control"],["assistant","Reasoning workspace","compare options facts problem","◇","Reasoning workspace"],["assistant","Documents","read search uploaded text file","▤","Document workspace"],["assistant","Create reports","text CSV print PDF","▤","Document creation"],["assistant","Live information","weather news traffic local","⌕","Live information"],["money","CFO scenarios","budget cash flow purchase","$","Personal CFO scenarios"],["settings","Communication preferences","style personality","⚙","Communication preferences"]);
const c19Call=c8Call;c8Call=async function(path,b={},conn=c8Conn,signal){if(path==="/live/weather"&&(!S||!c19().weatherAllowed||!c18Allowed("research")))throw Error("Public weather requests paused");return c19Call(path,b,conn,signal)};
const c19Command=command;command=async function(input){if(!S)return;const t=c18Text(input).toLowerCase();if(/^(?:open|show)(?: me)?(?: my)? mission control$/.test(t))return c15OpenSection("assistant","Mission control");if(/^(?:show|list)(?: my)? missions$/.test(t))return c18Reply(input,c19().missions.length?c19().missions.map(m=>m.title+": "+c19MissionProgress(m).status).slice(0,8).join(". "):"No missions saved.","missions");return c19Command(input)};
document.addEventListener("change",async e=>{if(!S||e.target.id!=="c19-file")return;const st=S,epoch=c19Epoch,file=e.target.files?.[0];if(!file)return;try{if(file.size>180000||!/\.(txt|md|csv|json)$/i.test(file.name))throw Error("Choose a supported text file under 180 KB");const data=await file.text();if(S!==st||epoch!==c19Epoch)return;c19Document=c19DocumentText(file.name,data);c19Analysis="";render()}catch(err){if(S===st)toast(String(err.message).slice(0,160))}});
document.addEventListener("click",async e=>{
 const b=e.target.closest("[data-c19]");if(!S||!b||c19Busy)return;const st=S,x=c19(),m=x.missions.find(v=>v.id===b.dataset.id),conn=c8Conn,epoch=c19Epoch;
 try{switch(b.dataset.c19){
 case "mission":case "aiMission":{const ai=b.dataset.c19==="aiMission";form(ai?"Draft mission with AI":"Create mission",field("Title","title","text","","required maxlength='100'")+field("Objective","objective","text","","required maxlength='700'")+field("Target date","day","date",c7DayOffset(date(),7),"required min='"+date()+"'")+(ai?"<p>Only the objective and target date go to AI after approval.</p>":'<label>Steps (one per line, 1–5; blank uses a generic milestone outline)<textarea name="steps" maxlength="700"></textarea></label>'),async d=>{if(S!==st)return;const title=c11Title(String(d.get("title")),100),objective=c11Title(String(d.get("objective")),700),day=String(d.get("day"));if(!c18Date(day))throw Error("Invalid target date");let steps;if(ai){if(!c8Conn||!c8Flags?.chat||!c18Allowed("ai"))throw Error("Connect AI first");if(!confirm("Send only this objective and date to your AI provider? Nothing will execute."))return;const result=await c8Call("/chat",{question:'Return JSON only, {"steps":["task title", "..."]}, 1–5 concrete local tasks, each <=140 characters. No external actions. Objective: '+objective+"; target date: "+day,history:[]},conn);if(S!==st||c8Conn!==conn||epoch!==c19Epoch)return;const parsed=JSON.parse(String(result.answer).trim().replace(/^\x60\x60\x60(?:json)?\s*/i,"").replace(/\s*\x60\x60\x60$/,""));steps=parsed.steps;if(!Array.isArray(steps)||steps.some(t=>typeof t!=="string"||/^(?:send|buy|transfer|purchase|book|delete)\b/i.test(t)))throw Error("Unsupported step proposal")}else{steps=String(d.get("steps")||"").split("\n").map(v=>v.trim()).filter(Boolean);if(!steps.length)steps=c19Milestones(objective,day).map(v=>v.title)}await c19SaveMission(c19Mission(title,objective,day,steps))});break}
 case "execute":if(m)await c19Execute(m);break;
 case "repair":if(m)await c19Repair(m);break;
 case "remove":if(m&&confirm("Remove mission tracking? Existing tasks remain.")){const old=x.missions;x.missions=x.missions.filter(v=>v!==m);try{await save()}catch(e){x.missions=old;throw e}}break;
 case "related":form("Find related facts",field("Topic","q","text","","required maxlength='180'"),async d=>{if(S!==st)return;const rows=c19Related(String(d.get("q")));alert(rows.length?rows.map(r=>r.kind+": "+r.text.slice(0,300)).join("\n\n"):"No matching facts.")});break;
 case "reason":form("Analyze a public problem",'<label>Problem<textarea name="q" required maxlength="1200"></textarea></label><p>No personal records are included.</p>',async d=>{const q=String(d.get("q"));if(S!==st||cmSensitive(q)||!confirm("Send this problem to your AI provider?"))return;const a=await c8Call("/chat",{question:"Analyze the problem. List assumptions, options, tradeoffs, uncertainties and practical next steps. Do not claim to execute anything. Problem: "+q,history:[]},conn);if(S===st&&c8Conn===conn&&epoch===c19Epoch){c19Analysis=String(a.answer).slice(0,12000);render()}});break;
 case "paste":form("Read pasted text",'<label>Document name<input name="name" required maxlength="100"></label><label>Text<textarea name="body" required maxlength="120000"></textarea></label>',async d=>{if(S===st){c19Document=c19DocumentText(d.get("name"),String(d.get("body")));render()}});break;
 case "clearDoc":c19Document=null;c19Analysis="";render();break;
 case "summary":if(c19Document)alert("Opening excerpts (not a full summary)\n\n"+c19Summary(c19Document.text).map(p=>p.text).join("\n\n"));break;
 case "docSearch":if(c19Document){const doc=c19Document;form("Search document",field("Search terms","q","text","","required maxlength='150'"),async d=>{if(S!==st||c19Document!==doc)return;const rows=c19DocSearch(doc.text,String(d.get("q")));alert(rows.length?rows.map(v=>"Passage "+v.line+": "+v.text).join("\n\n"):"No matching passages.")})}break;
 case "docReport":if(c19Document){c19Report={title:"Extracts from "+c19Document.name,date:date(),body:"Opening excerpts only.\n\n"+c19Summary(c19Document.text).map(p=>p.text).join("\n\n")};render();c15OpenSection("assistant","Document creation")}break;
 case "dailyReport":c19Report=c19DailyReport();render();break;
 case "customReport":form("Create text document",field("Title","title","text","","required maxlength='120'")+'<label>Content<textarea name="body" required maxlength="20000"></textarea></label>',async d=>{if(S===st){c19Report={title:String(d.get("title")),body:String(d.get("body")),date:date()};render()}});break;
 case "taskCsv":if(confirm("Export local tasks as an unencrypted CSV file?"))c19Download("compass-tasks.csv",c19Csv([["Task","Due date","Status"],...S.tasks.map(t=>[t.title,t.date,t.done?"Done":"Open"])]),"text/csv;charset=utf-8");break;
 case "textExport":if(c19Report&&confirm("Download this report as an unencrypted text file?"))c19Download("compass-report.txt",c19Report.title+"\n"+c19Report.date+"\n\n"+c19Report.body,"text/plain;charset=utf-8");break;
 case "pdfExport":if(c19Report&&confirm("Download this report as an unencrypted text-only PDF? Unsupported characters become question marks."))c19Download("compass-report.pdf",c19PdfText(c19Report),"application/pdf");break;
 case "print":if(c19Report&&confirm("Open the system print dialog for this report?")){document.body.classList.add("c19-print");try{window.print()}finally{document.body.classList.remove("c19-print")}}break;
 case "forecast":form("Cash flow scenario",field("Starting balance","balance","number",finance().balance??0,"required step='.01'")+field("Weekly income","income","number",0,"required min='0' step='.01'")+field("Weekly costs","costs","number",0,"required min='0' step='.01'")+field("One-time cost","one","number",0,"required min='0' step='.01'")+field("Weeks","weeks","number",4,"required min='1' max='26'"),async d=>{if(S!==st)return;const rows=c19Forecast(...["balance","income","costs","one","weeks"].map(k=>Number(d.get(k))));alert("Hypothetical cash flow\n"+rows.map(v=>"Week "+v.week+": "+money(v.balance)).join("\n"))});break;
 case "purchase":form("Check proposed purchase",field("Cost ($)","cost","number","","required min='0.01' step='.01'"),async d=>{if(S!==st)return;const n=Number(d.get("cost")),f=finance();if(!Number.isFinite(n)||n<=0)throw Error("Invalid amount");alert(f.safe===null?"Set balance and payday first.":n<=f.safe?"Within today's recorded discretionary estimate. Verify pending bills first.":"Exceeds today's recorded discretionary estimate by "+money(n-f.safe)+". Review your budget before buying.")});break;
 case "weatherPermission":x.weatherAllowed=!x.weatherAllowed;await save();break;
 case "weather":if(!x.weatherAllowed||!c18Allowed("research"))throw Error("Enable public weather in Settings > Executive permissions");if(!c8Flags?.weather)throw Error("Weather provider not enabled on backend");form("US city forecast",field("Approximate latitude","lat","number","","required min='18' max='72' step='.01'")+field("Approximate longitude","lon","number","","required min='-180' max='-60' step='.01'")+'<p>Enter city coordinates, not a home address. Coordinates are rounded before sending.</p>',async d=>{if(S!==st||!confirm("Send approximate coordinates to National Weather Service?"))return;const lat=Math.round(Number(d.get("lat"))*100)/100,lon=Math.round(Number(d.get("lon"))*100)/100;const a=await c8Call("/live/weather",{lat,lon},conn);if(S===st&&c8Conn===conn&&epoch===c19Epoch){c19Weather=a;render()}});break;
 case "style":form("Response style",'<label>Style<select name="style">'+["balanced","concise","analytical","supportive"].map(v=>'<option '+(v===x.style?"selected":"")+'>'+v+'</option>').join("")+'</select></label>',async d=>{if(S!==st)return;const v=String(d.get("style"));if(!["balanced","concise","analytical","supportive"].includes(v))throw Error("Invalid style");x.style=v;await save()});break;
 }}catch(err){if(S===st)toast(String(err.message||"Operation failed").slice(0,180))}
});


// Optional second provider, never automatically shares previous conversations.
let c20Busy=false,c20Result="";
async function c20AskBackup(question){
 if(!S||document.hidden||!c8Flags?.freeBackup||!c18Allowed("ai")||c20Busy||cmSensitive(question)||!question.trim()||question.length>2000)return null;
 if(!confirm("Send ONLY this question to OpenRouter's free model router? No saved memories, files or previous chat will be sent. Keep personal information out.\n\n"+question))return null;
 const st=S,conn=c8Conn,epoch=c19Epoch;c20Busy=true;
 try{const a=await c8Call("/chat/backup",{question,confirm:"SEND QUESTION TO FREE BACKUP"},conn);if(S!==st||conn!==c8Conn||epoch!==c19Epoch||document.hidden)return null;return "OpenRouter free ("+String(a.model||"free model").slice(0,150)+"): "+String(a.answer||"No answer").slice(0,12000)}
 finally{c20Busy=false}
}
const c20OldDisconnect=c8Disconnect;c8Disconnect=function(){c20Result="";return c20OldDisconnect()};
function c20Status(conn,flags){if(!conn)return "Disconnected";if(!flags||!Object.hasOwn(flags,"freeBackup"))return "Backend update required";return flags.freeBackup?"Configured":"Disabled or key missing"}
function c20Panel(){return '<div class="card"><h2>Free AI backup</h2><p>OpenRouter: '+esc(c20Status(c8Conn,c8Flags))+'. Primary AI remains Groq. Free-only routing, zero price caps, 45 attempts per UTC day, explicit consent for each backup question.</p><button data-c20="refresh">Refresh provider status</button> <button data-c20="test">Test free backup</button> <button data-c20="ask">Ask free backup</button>'+(c20Result?'<p style="white-space:pre-wrap">'+esc(c20Result)+'</p>':'')+'<small>No chat history or vault records are included. If free providers are unavailable, stop rather than switch to paid models.</small></div>'}
const c20Settings=settings;settings=function(){return c20Settings()+c20Panel()};
c15Direct.push(["settings","Free AI backup","OpenRouter provider free test","⚙","Free AI backup"]);
document.addEventListener("click",async e=>{
 const b=e.target.closest("[data-c20]");if(!b||!S||c20Busy)return;const st=S,conn=c8Conn,epoch=c19Epoch;
 try{
 if(!conn)throw Error("Connect private backend first");
 if(b.dataset.c20==="refresh"){const a=await c8Call("/status",{},conn);if(S===st&&conn===c8Conn&&epoch===c19Epoch){c8Flags=a;render()}return}
 if(!c8Flags||!Object.hasOwn(c8Flags,"freeBackup"))throw Error("Connected to an older backend. Deploy the free-backup server update in Railway first.");
 if(!c8Flags.freeBackup)throw Error("Free backup disabled or key missing. Verify the private Railway variables and live deployment.");
 if(b.dataset.c20==="test"){const result=await c20AskBackup("Reply with OK.");if(result&&S===st){c20Result=result;render()}return}
 if(b.dataset.c20==="ask")form("Ask free backup",'<label>Non-sensitive question<textarea name="q" required maxlength="2000"></textarea></label>',async d=>{if(S!==st||conn!==c8Conn)return;const a=await c20AskBackup(String(d.get("q")));if(a&&S===st){c20Result=a;render()}});
 }catch(err){if(S===st)toast(String(err.message||"Backup unavailable").slice(0,180))}
});


// Primary AI failure recovery: ask before sending only the current question to the free backup.
// No history, saved memory, files or paid-provider fallback is included.
const c20PrimaryAsk=c8Ask;
c8Ask=async function(question,web=false){
 const state=S,connection=c8Conn;
 try{return await c20PrimaryAsk(question,web)}
 catch(primaryError){
  if(web||!state||S!==state||!connection||connection!==c8Conn||document.hidden||
     primaryError?.name==="AbortError"||!c8Flags?.freeBackup||
     !c18Allowed("ai")||cmSensitive(question))throw primaryError;
  try{
   const backup=await c20AskBackup(String(question));
   if(S!==state||connection!==c8Conn||document.hidden)return null;
   if(backup)return backup;
  }catch(backupError){
   throw Error("Primary AI failed: "+String(primaryError?.message||"unavailable").slice(0,120)+
     ". Free backup failed: "+String(backupError?.message||"unavailable").slice(0,120));
  }
  throw primaryError;
 }
};
