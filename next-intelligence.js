// Compass 5.0: optional true local models, private evidence, goal execution, practice and work projects.
const c37Version="5.0";
let c37Busy=false,c37Abort=null,c37Result=null,c37Search="",c37GoalDraft=null,c37Doc=null,c37DocQuery="",c37Photo=null,c37ReviewId="",c37Reveal=false,c37SyncResult=null,c37FileEpoch=0;
function c37(){return cx().next5??={v:1,claims:[],cards:[],projects:[]}}
const c37Text=(v,n)=>typeof v==="string"&&v.trim().length>0&&v.length<=n&&!v.includes("\0");
const c37Id=v=>c37Text(v,100);
const c37Ratings=["Supports","Contradicts","Unclear"];
function c37Valid(v){
 const x=v?.compass?.next5;if(x===undefined)return true;
 if(x?.balances!==undefined&&(!Array.isArray(x.balances)||x.balances.length>1000||!x.balances.every((r,i)=>validBalance(r)&&(!i||r.day>x.balances[i-1].day))))return false;
 const list=(k,n,fn)=>Array.isArray(x[k])&&x[k].length<=n&&x[k].every(r=>r&&c37Id(r.id)&&fn(r))&&new Set(x[k].map(r=>r.id)).size===x[k].length;
 const amount=n=>Number.isSafeInteger(n)&&n>=0&&n<=100000000;
 return !!x&&x.v===1&&list("claims",30,r=>c37Text(r.claim,350)&&validDay(r.day)&&Array.isArray(r.evidence)&&r.evidence.length>=1&&r.evidence.length<=6&&r.evidence.every(e=>e&&c37Text(e.title,200)&&c37Text(e.url,2000)&&!!c23SafeSource(e)&&c37Text(e.quote,600)&&c37Ratings.includes(e.verdict))&&new Set(r.evidence.map(e=>e.url)).size===r.evidence.length)&&
 list("cards",100,r=>c37Text(r.question,250)&&c37Text(r.answer,800)&&validDay(r.due)&&Number.isInteger(r.stage)&&r.stage>=0&&r.stage<=4&&Number.isInteger(r.attempts)&&r.attempts>=0&&r.attempts<=10000&&Number.isInteger(r.remembered)&&r.remembered>=0&&r.remembered<=r.attempts&&typeof r.last==="string"&&(!r.last||validDay(r.last)))&&
 list("projects",30,r=>c37Text(r.title,100)&&validDay(r.day)&&Number.isFinite(r.hours)&&r.hours>=0&&r.hours<=240&&amount(r.rate)&&amount(r.expenses)&&amount(r.markup)&&r.markup<=10000&&c37Quote(r.hours,r.rate/100,r.expenses/100,r.markup/100).total<=100000000&&Array.isArray(r.shots)&&r.shots.length>=1&&r.shots.length<=30&&r.shots.every(s=>s&&c37Id(s.id)&&c37Text(s.title,140)&&typeof s.done==="boolean")&&new Set(r.shots.map(s=>s.id)).size===r.shots.length);
}
function c37ReviewerOrder(kinds){if(!kinds.includes("reviewer"))return true;const i=kinds.indexOf("reviewer");return i>=2&&i===kinds.length-2&&kinds.at(-1)==="coordinator"}
const c37VaultBase=czVaultValid;czVaultValid=function(v){try{return c37VaultBase(v)&&c37Valid(v)&&!(v.compass?.agentPlatform?.missions||[]).some(m=>!c37ReviewerOrder(m.steps.map(s=>s.kind)))}catch{return false}};
async function c37Change(fn){
 if(!S||c37Busy||c36Busy||c34Busy||!c32Ready())throw Error("Finish the current operation first.");
 const st=S,old=JSON.stringify(c37()),tasks=JSON.stringify(S.tasks),missions=JSON.stringify(c32());
 c37Busy=true;c22Busy=true;
 try{const out=fn(c37());if(!c37Valid(st))throw Error("Invalid workspace records");await persist();return out}
 catch(e){if(S===st){cx().next5=JSON.parse(old);S.tasks=JSON.parse(tasks);cx().agentPlatform=JSON.parse(missions)}throw e}
 finally{c37Busy=false;c22Busy=false;if(S===st)render()}
}
// Local lexical query expansion is clearly distinct from optional neural vector similarity.
const c37Synonyms=[["job","work","employment","career","role"],["photo","photography","photograph","camera","portrait","shoot"],["budget","money","finance","cash","spending","expense"],["study","learn","learning","practice","education"],["fitness","gym","exercise","workout","training"],["meeting","appointment","calendar","schedule"],["goal","target","objective","milestone"],["car","vehicle","automobile","van"],["family","relative","parent","sibling"],["sleep","rest","bedtime"]];
function c37Tokens(t){return [...new Set((String(t||"").toLowerCase().match(/[\p{L}\p{N}]+/gu)||[]).map(w=>w.length>4?w.replace(/(?:ing|ed|s)$/,""):w).filter(w=>w.length>1&&!["the","and","for","with","about","what","how","my","is","me","of","to","in","on","a","an"].includes(w)))]}
function c37Records(state=S){return [...(state.compass?.memories||[]).map(r=>({id:"memory:"+r.id,title:r.title,text:r.text,day:r.day,kind:"Saved memory"})),...(state.compass?.intelligence4?.lessons||[]).map(r=>({id:"lesson:"+r.id,title:r.topic,text:r.text,day:r.day,kind:"Your lesson"}))].filter(r=>c37Text(r.title,1000)&&c37Text(r.text,120000))}
function c37ExpandedRecall(query,records){
 const q=c37Tokens(query);if(!q.length)return [];const groups=c37Synonyms.map(g=>c37Tokens(g.join(" ")));
 return records.map(r=>{const words=new Set(c37Tokens(r.title+" "+r.text)),exact=q.filter(w=>words.has(w)),related=q.filter(w=>!words.has(w)&&groups.some(g=>g.includes(w)&&g.some(v=>words.has(v))));return {...r,exact:exact.length,related:related.length,score:exact.length*3+related.length}}).filter(r=>r.score>0).sort((a,b)=>b.score-a.score||String(b.day).localeCompare(String(a.day))).slice(0,8);
}
function c37ContextRows(q){const rows=c37ExpandedRecall(q,c37Records()),fallback=c37Records().slice(-8).reverse(),doc=c37Doc&&{id:"document",title:c37Doc.name,text:c37DocMatches(c37Doc.text,q)[0]?.excerpt||c37Doc.text.slice(0,1800),kind:"Opened document excerpt"};return [...(doc?[doc]:[]),...(rows.length?rows:fallback)].slice(0,8).map((r,i)=>({id:"R"+(i+1),title:String(r.title).slice(0,120),text:String(r.text).slice(0,1800),kind:r.kind}))}
function c37ModelAvailable(mode){return !!c8Conn&&c18Allowed("ai")&&c18Allowed("private-model")&&!!c8Flags?.[{chat:"privateModel",semantic:"privateEmbeddings",vision:"privateVision"}[mode]]}
c18Permissions["private-model"]="Reviewed private-model requests";
const c37ScopeBase=c18Scope;c18Scope=function(path){return path.startsWith("/model/")?"private-model":c37ScopeBase(path)};
async function c37Ask(mode,question,refs,image=null,caller=c8Call){
 if(!S||!c37ModelAvailable(mode)||c37Busy||document.hidden)throw Error("Connect a configured private local model and enable its permission first.");
 const st=S,conn=c8Conn,controller=new AbortController(),timer=setTimeout(()=>controller.abort(),50000);
 c37Busy=true;c37Abort=controller;c37Result=null;render();
 try{
  const a=await caller("/model/"+mode,{question,confirm:"ANALYZE SELECTED DATA LOCALLY",...(mode==="vision"?{image}:{refs:refs.map(({id,title,text})=>({id,title,text}))})},conn,controller.signal);
  if(S!==st||conn!==c8Conn||controller.signal.aborted||document.hidden||!c18Allowed("ai")||!c18Allowed("private-model"))return null;
  if(mode==="semantic"){if(!Array.isArray(a.matches)||a.matches.length!==refs.length||new Set(a.matches.map(m=>m.id)).size!==refs.length||a.matches.some(m=>!refs.some(r=>r.id===m.id)||!Number.isFinite(m.score)||Math.abs(m.score)>1))throw Error("Invalid similarity response");c37Result={mode,question,refs,matches:a.matches.slice().sort((a,b)=>b.score-a.score)}}
  else{if(!c37Text(a.answer,12000))throw Error("Model returned no usable response");c37Result={mode,question,refs,answer:a.answer}}
  return c37Result;
 }finally{clearTimeout(timer);if(c37Abort===controller)c37Abort=null;c37Busy=false;if(S===st)render()}
}
function c37AskEditor(mode){
 if(!c37ModelAvailable(mode))throw Error("The optional model is not connected or enabled.");
 const st=S;form(mode==="semantic"?"Semantic memory search":"Ask your configured local model",'<label>Question<textarea name="q" required maxlength="1200"></textarea></label><p>Next, review and select the exact excerpts. No automatic sharing, cloud fallback or model actions.</p>',async d=>{
  if(S!==st)return;const q=c34Text(d.get("q"),1200),refs=c37ContextRows(q);
  if(cmSensitive(q))throw Error("Do not send credentials or secrets.");
  // The modal framework closes the original form after success. Open selection in a fresh turn.
  setTimeout(()=>{if(S!==st)return;form("Review model input",'<p class="c36-pre">'+esc(q)+'</p>'+cxList(refs,r=>'<div class="list"><label><input type="checkbox" name="ref" value="'+r.id+'"> '+esc(r.id+" · "+r.title)+'</label><details><summary>Exact excerpt</summary><p class="c36-pre">'+esc(r.text)+'</p></details></div>',"No saved matching excerpts.")+'<label><input type="checkbox" name="approve" required> Send only the checked excerpts and question to my trusted backend, configured with an offline Ollama daemon.</label><p>The backend receives readable text. Only approve data you intend to share with it. Nothing is sent to paid fallback models.</p>',async f=>{if(S!==st||!f.has("approve"))throw Error("Approval required");const chosen=refs.filter(r=>f.getAll("ref").includes(r.id));if(mode==="semantic"&&!chosen.length)throw Error("Select at least one excerpt.");if(chosen.length>(mode==="chat"?6:8)||chosen.some(r=>cmSensitive(r.title+" "+r.text)))throw Error("Select fewer excerpts without credentials.");await c37Ask(mode,q,chosen)});},0);
 });
}
// Document passage search preserves actual copied content and location, not invented summaries.
function c37DocMatches(text,q){const terms=c37Tokens(q);if(!terms.length)return [];const blocks=[];for(let start=0;start<text.length;start+=900){const excerpt=text.slice(start,Math.min(text.length,start+1800)),w=new Set(c37Tokens(excerpt)),hits=terms.filter(t=>w.has(t)).length;if(hits)blocks.push({offset:start,excerpt,hits})}return blocks.sort((a,b)=>b.hits-a.hits||a.offset-b.offset).slice(0,5)}
async function c37LoadDoc(file){if(!file)throw Error("Choose a document");if(/\.pdf$/i.test(file.name))return c25PdfExtract(file);if(/\.(docx|xlsx)$/i.test(file.name))return c21ReadOffice(file);if(!/\.(txt|md|csv|json)$/i.test(file.name)||file.size>180000)throw Error("Choose supported text, PDF, DOCX or XLSX.");return c19DocumentText(file.name,await file.text())}
async function c37PhotoPreview(file){
 if(!file||file.size>10*1024*1024||!["image/jpeg","image/png","image/webp"].includes(file.type)||typeof createImageBitmap!=="function")throw Error("Choose JPEG, PNG or WebP under 10 MB.");
 const image=await createImageBitmap(file);try{if(!image.width||!image.height||image.width*image.height>40000000)throw Error("Photo exceeds 40 megapixels.");
 const max=768,scale=Math.min(1,max/Math.max(image.width,image.height)),canvas=document.createElement("canvas");canvas.width=Math.max(1,Math.round(image.width*scale));canvas.height=Math.max(1,Math.round(image.height*scale));const ctx=canvas.getContext("2d");if(!ctx)throw Error("Canvas unavailable");
 ctx.fillStyle="#ffffff";ctx.fillRect(0,0,canvas.width,canvas.height);ctx.drawImage(image,0,0,canvas.width,canvas.height);let jpeg="";
 for(const quality of [.78,.60,.42,.25]){jpeg=canvas.toDataURL("image/jpeg",quality).split(",")[1]||"";if(jpeg.length<=160000)break}
 if(!jpeg||jpeg.length>160000)throw Error("Preview exceeds model input limit.");
 const pixels=ctx.getImageData(0,0,canvas.width,canvas.height).data;let dark=0,bright=0,count=pixels.length/4;for(let i=0;i<pixels.length;i+=4){const l=.2126*pixels[i]+.7152*pixels[i+1]+.0722*pixels[i+2];if(l<16)dark++;if(l>239)bright++}
 return {name:String(file.name).slice(0,120),width:image.width,height:image.height,jpeg,previewWidth:canvas.width,previewHeight:canvas.height,dark:Math.round(dark/count*100),bright:Math.round(bright/count*100)};
 }finally{image.close()}
}
function c37VisionEditor(){if(!c37Photo||!c37ModelAvailable("vision"))throw Error("Load a photo and connect a configured local vision model.");const st=S,p=c37Photo;form("Approve photo analysis",'<p>Send a compressed '+p.previewWidth+' × '+p.previewHeight+' pixel JPEG preview of '+esc(p.name)+'. The original file and metadata stay on the device. The trusted backend receives the preview. No cloud fallback.</p><label>Technical question<textarea name="q" required maxlength="1200">Review the composition, lighting and visible technical detail. Suggest practical improvements.</textarea></label><label><input type="checkbox" name="approve" required> Send this preview to my configured offline Ollama daemon.</label>',async d=>{if(S!==st||p!==c37Photo||!d.has("approve"))throw Error("Photo or approval changed");await c37Ask("vision",c34Text(d.get("q"),1200),[],p.jpeg)})}
// Goal milestones are proposals for measurable checkpoints, not fabricated progress.
function c37GoalPlan(goal,day,deadline,weeks){
 if(!goal||!validDay(day)||!validDay(deadline)||deadline<=day||deadline>c7DayOffset(day,365)||!Number.isInteger(weeks)||weeks<1||weeks>8||!Number.isFinite(goal.target)||!Number.isFinite(goal.progress)||goal.target<=goal.progress||goal.target>1e9||goal.progress<0)throw Error("Choose an unfinished goal and valid checkpoint window.");
 const days=Math.round((Date.parse(deadline)-Date.parse(day))/86400000),count=Math.min(days,weeks),remaining=goal.target-goal.progress,items=[];
 for(let i=1;i<=count;i++){const due=c7DayOffset(day,Math.ceil(days*i/count)),value=i===count?goal.target:Math.round((goal.progress+remaining*i/count)*100)/100;const title=("Checkpoint: "+String(goal.title).slice(0,80)+" · "+value+" / "+goal.target).slice(0,140);items.push({title,date:due,value})}
 return {goal:goal.id,title:goal.title,target:goal.target,progress:goal.progress,day,deadline,weeks,items}
}
function c37ApproveGoal(state,p){
 const g=state.goals.find(g=>g.id===p?.goal);if(!g||p.day!==date()||g.title!==p.title||g.target!==p.target||g.progress!==p.progress)throw Error("Goal changed. Build a new preview.");
 const a=c37GoalPlan(g,p.day,p.deadline,p.weeks);if(JSON.stringify(a.items)!==JSON.stringify(p.items))throw Error("Invalid preview");
 const fresh=a.items.filter(r=>!state.tasks.some(t=>t.date===r.date&&cmNorm(t.title)===cmNorm(r.title)));if(state.tasks.length+fresh.length>1000)throw Error("Task limit reached");
 for(const r of fresh)state.tasks.push({id:uid(),title:r.title,date:r.date,done:false});return fresh.length;
}
function c37GoalEditor(){const st=S,goals=S.goals.filter(g=>Number.isFinite(g.target)&&Number.isFinite(g.progress)&&g.progress>=0&&g.progress<g.target).slice(0,100);if(!goals.length)throw Error("Add an unfinished measurable goal first.");
 form("Draft goal checkpoints",'<label>Goal<select name="goal">'+goals.map(g=>'<option value="'+esc(g.id)+'">'+esc(g.title)+'</option>').join("")+'</select></label>'+field("Finish by","deadline","date",c7DayOffset(date(),28),"required min='"+c7DayOffset(date(),1)+"' max='"+c7DayOffset(date(),365)+"'")+field("Number of checkpoints","weeks","number",4,"required min='1' max='8' step='1'")+'<p>Review a measured pace based on the recorded progress. No goal progress or tasks change until you approve.</p>',async d=>{if(S!==st)return;c37GoalDraft=c37GoalPlan(S.goals.find(g=>g.id===d.get("goal")),date(),String(d.get("deadline")),Number(d.get("weeks")));render()});
}
// Evidence assessments combine exact saved source links and owner-reviewed quotes.
// No automated truth judgment or URL navigation is triggered.
function c37SourcePool(rows){return [...new Map(rows.filter(r=>r.status==="Complete").flatMap(r=>(r.sources||[]).map(c23SafeSource).filter(Boolean)).map(s=>[s.url,s])).values()].slice(-30).reverse()}
function c37EvidenceSummary(rows){const domains=[...new Set(rows.map(r=>new URL(r.url).hostname))];return {domains:domains.length,supports:rows.filter(r=>r.verdict==="Supports").length,contradicts:rows.filter(r=>r.verdict==="Contradicts").length,unclear:rows.filter(r=>r.verdict==="Unclear").length}}
function c37EvidenceLinks(sources){return '<details><summary>Open saved sources</summary>'+sources.map((s,i)=>'<p>'+(i+1)+'. <a href="'+esc(s.url)+'" target="_blank" rel="noopener noreferrer">'+esc(s.title)+'</a><small class="c34-block">'+esc(s.snippet||"Open the source to inspect its claims.")+'</small></p>').join("")+'</details>'}
function c37ClaimEditor(){const st=S,sources=c37SourcePool(c11().research);if(!sources.length)throw Error("Save a public lookup with source links first.");
 form("Review a claim",'<label>Claim<textarea name="claim" required maxlength="350"></textarea></label><p>Select the saved source and paste the exact passage you reviewed. Record your assessment, not Compass’s verdict.</p><label>Source<select name="source">'+sources.map((s,i)=>'<option value="'+i+'">'+esc(s.title+" · "+new URL(s.url).hostname)+'</option>').join("")+'</select></label>'+c37EvidenceLinks(sources)+'<label>Reviewed excerpt<textarea name="quote" required maxlength="600"></textarea></label><label>Your assessment<select name="verdict">'+c37Ratings.map(v=>'<option>'+v+'</option>').join("")+'</select></label>',async d=>{if(S!==st)return;const s=sources[Number(d.get("source"))];if(!s||!c37Ratings.includes(d.get("verdict")))throw Error("Invalid evidence");const row={id:uid(),claim:c34Text(d.get("claim"),350),day:date(),evidence:[{title:s.title,url:s.url,quote:c34Text(d.get("quote"),600),verdict:d.get("verdict")}]};await c37Change(x=>{if(x.claims.length>=30)throw Error("Claim workspace full");x.claims.push(row)})});
}
function c37EvidenceEditor(id){const st=S,claim=c37().claims.find(r=>r.id===id),sources=c37SourcePool(c11().research).filter(s=>!claim?.evidence.some(e=>e.url===s.url));if(!claim||!sources.length||claim.evidence.length>=6)throw Error("No additional saved sources or evidence limit reached.");
 form("Add reviewed evidence",'<p>'+esc(claim.claim)+'</p><label>Source<select name="source">'+sources.map((s,i)=>'<option value="'+i+'">'+esc(s.title+" · "+new URL(s.url).hostname)+'</option>').join("")+'</select></label>'+c37EvidenceLinks(sources)+'<label>Exact excerpt<textarea name="quote" required maxlength="600"></textarea></label><label>Your assessment<select name="verdict">'+c37Ratings.map(v=>'<option>'+v+'</option>').join("")+'</select></label>',async d=>{if(S!==st)return;const s=sources[Number(d.get("source"))],verdict=String(d.get("verdict"));if(!s||!c37Ratings.includes(verdict))throw Error("Invalid evidence");await c37Change(x=>{const r=x.claims.find(r=>r.id===id);if(!r||r.evidence.length>=6||r.evidence.some(e=>e.url===s.url))throw Error("Evidence changed");r.evidence.push({title:s.title,url:s.url,quote:c34Text(d.get("quote"),600),verdict})})});
}
// Another local specialist audits actual earlier handoffs before the coordinator.
c32Kinds.reviewer="Reviewer: inspect completed worker reports";
const c37MissionBase=c32Mission;c32Mission=function(title,kinds,...rest){if(!Array.isArray(kinds)||!c37ReviewerOrder(kinds))throw Error("Review must follow at least two workers immediately before the final coordinator.");return c37MissionBase(title,kinds,...rest)};
function c37ReviewMission(m){
 const index=m.steps.findIndex(s=>s.kind==="reviewer"),rows=m.steps.slice(0,index);
 if(index<2||rows.some(r=>r.status!=="complete"||!r.body))throw Error("Review requires actual completed worker reports.");
 const lines=["Reviewer read "+rows.length+" completed worker reports.",...rows.map(r=>c32Kinds[r.kind]+": "+String(r.body).split(/\n/).map(s=>s.trim()).filter(Boolean).slice(0,2).join(" | ").slice(0,350)), "Review gaps: compare dates and amounts with linked records; confirm any external source independently; check task capacity and ask before making changes.","No independent truth assessment or external action was performed."];
 return lines.join("\n");
}
const c37ExecuteBase=c32Execute;c32Execute=async function(step,m,signal,conn){if(step.kind==="reviewer")return c37ReviewMission(m);return c37ExecuteBase(step,m,signal,conn)};
function c37TeamEditor(){const st=S;form("Create reviewed agent mission",field("Title","title","text","Reviewed goal execution","required maxlength='100'")+'<p>Planner → finance → projects → reviewer → coordinator. All reports and handoffs stay local. Review conclusions before taking action.</p>',async d=>{if(S!==st)return;const m=c32Mission(d.get("title"),["planner","finance","projects","reviewer","coordinator"],"",date(),c31Clock(),false);await c37Change(()=>{if(c32().missions.length>=20)throw Error("Mission queue full");c32().missions.push(m);c32Audit(c32(),"created",m.title)});if(S===st){c32Tab="missions";go("agents")}})}
// User-assessed spaced practice, never inferred ability or psychological profiling.
function c37Card(question,answer,day){return {id:uid(),question:c34Text(question,250),answer:c34Text(answer,800),due:day,stage:0,attempts:0,remembered:0,last:""}}
function c37Practice(card,remembered,day){
 if(!card||!validDay(day)||card.due>day||card.last===day||card.attempts>=10000)throw Error("Card is not due.");
 card.attempts++;card.last=day;if(remembered){card.remembered++;card.stage=Math.min(4,card.stage+1);card.due=c7DayOffset(day,[1,3,7,14,30][card.stage])}else{card.stage=0;card.due=c7DayOffset(day,1)}return card;
}
function c37CardEditor(){const st=S;form("Create practice card",'<label>Recall question<textarea name="q" required maxlength="250"></textarea></label><label>Answer to remember<textarea name="a" required maxlength="800"></textarea></label><p>Record your own answer; review intervals change only when you assess your recall.</p>',async d=>{if(S!==st)return;const card=c37Card(d.get("q"),d.get("a"),date());if(cmSensitive(card.question+" "+card.answer))throw Error("Do not store credentials");await c37Change(x=>{if(x.cards.length>=100)throw Error("Practice deck full");x.cards.push(card)})})}
function c37NextCard(){const r=c37().cards.filter(r=>r.due<=date()&&r.last!==date()).sort((a,b)=>a.due.localeCompare(b.due))[0];c37ReviewId=r?.id||"";c37Reveal=false;render()}
// Photographic shot checklist and transparent estimate in cents.
function c37Quote(hours,rate,expenses,markup){if(![hours,rate,expenses,markup].every(Number.isFinite)||hours<0||hours>240||rate<0||rate>1e6||expenses<0||expenses>1e6||markup<0||markup>100)throw Error("Invalid estimate inputs.");const labor=Math.round(hours*Math.round(rate*100)),cost=Math.round(expenses*100),base=labor+cost,add=Math.round(base*markup/100),total=base+add;if(total>100000000)throw Error("Estimate exceeds limit");return {labor,expenses:cost,markup:add,total}}
function c37ProjectEditor(id){const st=S,prior=c37().projects.find(r=>r.id===id);
 form(prior?"Edit shoot project":"Plan a photography project",field("Project","title","text",prior?.title||"","required maxlength='100'")+field("Shoot date","day","date",prior?.day||date(),"required")+field("Estimated labor hours","hours","number",prior?.hours??2,"required min='0' max='240' step='.25'")+field("Hourly rate ($)","rate","number",(prior?.rate??0)/100,"required min='0' step='.01'")+field("Additional expenses ($)","expenses","number",(prior?.expenses??0)/100,"required min='0' step='.01'")+field("Additional markup (%)","markup","number",(prior?.markup??0)/100,"required min='0' max='100' step='.01'")+'<label>Shot list or deliverables (one per line)<textarea name="shots" required maxlength="4000">'+esc(prior?.shots.map(s=>s.title).join("\n")||"")+'</textarea></label><p>Estimate only, excludes taxes and unlisted costs. No invoice or payment is sent.</p>',async d=>{if(S!==st)return;const title=c34Text(d.get("title"),100),day=String(d.get("day")),hours=Number(d.get("hours")),rate=Number(d.get("rate")),expenses=Number(d.get("expenses")),markup=Number(d.get("markup"));c37Quote(hours,rate,expenses,markup);let shots=String(d.get("shots")).split(/\n/).map(t=>t.trim()).filter(Boolean);if(!validDay(day)||!shots.length||shots.length>30||shots.some(t=>t.length>140)||new Set(shots.map(cmNorm)).size!==shots.length)throw Error("Enter 1–30 distinct shot labels.");const r={id:prior?.id||uid(),title,day,hours,rate:Math.round(rate*100),expenses:Math.round(expenses*100),markup:Math.round(markup*100),shots:shots.map(t=>prior?.shots.find(s=>s.title===t)||{id:uid(),title:t,done:false})};await c37Change(x=>{if(!prior&&x.projects.length>=30)throw Error("Project limit reached");x.projects=x.projects.filter(p=>p.id!==r.id);x.projects.push(r)})});
}
function c37ProjectExport(r){const q=c37Quote(r.hours,r.rate/100,r.expenses/100,r.markup/100);return [r.title,"Date: "+r.day,"Labor "+r.hours+" hours · "+money(q.labor/100),"Expenses: "+money(q.expenses/100),"Markup: "+money(q.markup/100),"Estimated quote: "+money(q.total/100),"Estimate only, excluding tax or unlisted costs.","\nShot list",...r.shots.map(s=>(s.done?"[x] ":"[ ] ")+s.title)].join("\n")}
// Read-only ciphertext reconciliation. No automatic merge, upload, restore or key disclosure.
function c37Canonical(value){if(Array.isArray(value))return "["+value.map(c37Canonical).join(",")+"]";if(value&&typeof value==="object")return "{"+Object.keys(value).sort().map(k=>JSON.stringify(k)+":"+c37Canonical(value[k])).join(",")+"}";return JSON.stringify(value)}
function c37VaultDiff(a,b){
 const groups=[["Tasks",a.tasks,b.tasks],["Goals",a.goals,b.goals],["Bills",a.bills,b.bills],["Logs",a.logs,b.logs],["Calendar",a.compass?.events,b.compass?.events],["Memories",a.compass?.memories,b.compass?.memories],["Lessons",a.compass?.intelligence4?.lessons,b.compass?.intelligence4?.lessons],["Claims",a.compass?.next5?.claims,b.compass?.next5?.claims],["Practice",a.compass?.next5?.cards,b.compass?.next5?.cards],["Projects",a.compass?.next5?.projects,b.compass?.next5?.projects]];
 return groups.map(([name,l,r])=>{const left=new Map((l||[]).map(v=>[v.id,v])),right=new Map((r||[]).map(v=>[v.id,v]));return {name,localOnly:[...left.keys()].filter(k=>!right.has(k)).length,remoteOnly:[...right.keys()].filter(k=>!left.has(k)).length,changed:[...left.keys()].filter(k=>right.has(k)&&c37Canonical(left.get(k))!==c37Canonical(right.get(k))).length,ambiguous:left.size!==(l||[]).length||right.size!==(r||[]).length}})
}
async function c37InspectSync(){return c10Session(async(e,st,conn)=>{if(!c10Key||c10Conn!==conn||!c18Allowed("cloud"))throw Error("Unlock encrypted cloud sync first");await queue;const before=c10Snapshot(),k=c10Key,remote=await c8Call("/vault/read",{},conn);if(!c10Active(e,st,conn))return;if(!remote.envelope)throw Error("No cloud snapshot");const raw=await c10Decrypt(remote.envelope,k);if(!c10Active(e,st,conn)||c10Snapshot()!==before||k!==c10Key)throw Error("Local vault changed; repeat comparison.");c37SyncResult={revision:remote.revision,updated:remote.updated||"",same:await c10Hash(before)===await c10Hash(raw),rows:c37VaultDiff(JSON.parse(before),JSON.parse(raw))};if(c10Active(e,st,conn)&&c10Snapshot()===before)render();else c37SyncResult=null})}
function c37ResultPanel(mode){
 const a=c37Result;if(!a||mode&&a.mode!==mode)return "";
 return '<section class="card"><div class="row"><h2>Model result</h2><button class="small" data-c37="clearResult">Clear</button></div><p class="muted">Generated by your configured loopback model. No action was performed. Review independently.</p><p>'+esc(a.question)+'</p>'+(a.mode==="semantic"?cxList(a.matches,m=>{const r=a.refs.find(r=>r.id===m.id);return '<div class="list"><strong>'+esc(r.id+" · "+r.title)+'</strong><small class="c34-block">Cosine similarity '+m.score.toFixed(3)+' (not a probability)</small><p>'+esc(r.text)+'</p></div>'},"No matches."):'<div class="c36-pre">'+esc(a.answer)+'</div>'+cxList(a.refs,r=>'<details><summary>'+esc(r.id+" · "+r.title)+'</summary><p class="c36-pre">'+esc(r.text)+'</p></details>',""))+'</section>';
}
function c37ModelPanel(){const flags=c8Flags||{};return '<section class="card"><h2>Private AI models</h2><p>Use your own configured offline Ollama daemon for language, embeddings or image critique. No automatic paid or cloud fallback. The trusted backend receives only approved readable inputs.</p><div class="c34-runtime"><span>Language model</span><strong>'+esc(c8Conn&&flags.privateModel?"Configured":"Not configured")+'</strong><span>Embedding model</span><strong>'+esc(c8Conn&&flags.privateEmbeddings?"Configured":"Not configured")+'</strong><span>Vision model</span><strong>'+esc(c8Conn&&flags.privateVision?"Configured":"Not configured")+'</strong></div><div class="c34-actions"><button class="primary" data-c37="ask" '+(!c37ModelAvailable("chat")||c37Busy?"disabled":"")+'>Ask local model</button><button data-c37="semantic" '+(!c37ModelAvailable("semantic")||c37Busy?"disabled":"")+'>Semantic recall</button><button data-page="settings">Configure connection</button></div>'+(c37Busy?'<button data-c37="cancel">Cancel model request</button>':"")+'<small>Configured does not mean reachable. No model is downloaded or server started automatically.</small></section>'+c37ResultPanel()+c37MemoryExtra(false)}
function c37GoalExtra(){const p=c37GoalDraft;return '<section class="card"><h2>Goal execution</h2><p>Generate measurable checkpoint tasks from an unfinished recorded goal. Review the pace before approval; goal progress stays unchanged.</p><div class="c34-actions"><button class="primary" data-c37="goal">Draft checkpoints</button><button data-page="goals">Goals</button></div>'+(p?'<h3>'+esc(p.title)+'</h3>'+cxList(p.items,r=>'<div class="list row"><span>'+esc(r.date)+'</span><strong>'+esc(String(r.value)+" / "+p.target)+'</strong></div>',"")+'<div class="c34-actions"><button class="primary" data-c37="applyGoal">Approve checkpoint tasks</button><button data-c37="discardGoal">Discard</button></div>':"")+'</section>'}
function c37MemoryExtra(includePractice=true){const r=c37Search?c37ExpandedRecall(c37Search,c37Records()):[];return '<section class="card"><h2>Related memory</h2><p>Private, rule-based word expansion works offline; optional semantic embeddings are available under Model.</p><div class="c34-actions"><button class="primary" data-c37="find">Find related notes</button><button data-c37="semantic" '+(!c37ModelAvailable("semantic")||c37Busy?"disabled":"")+'>Semantic recall</button></div>'+(c37Search?'<h3>'+esc(c37Search)+'</h3>'+cxList(r,v=>'<div class="list"><strong>'+esc(v.title)+'</strong><small class="c34-block">'+esc(v.kind+" · "+v.exact+" exact / "+v.related+" related terms")+'</small><p>'+esc(v.text)+'</p></div>',"No matching notes."):"")+'</section>'+(includePractice?c37PracticePanel():"")}
function c37PracticePanel(){const cards=c37().cards,due=cards.filter(r=>r.due<=date()&&r.last!==date()),card=cards.find(r=>r.id===c37ReviewId&&due.some(v=>v.id===r.id));return '<section class="card"><h2>Practice recall</h2><p>'+due.length+' due · '+cards.length+' saved · '+cards.reduce((n,r)=>n+r.attempts,0)+' self-assessed reviews</p><div class="c34-actions"><button data-c37="card">New practice card</button><button class="primary" data-c37="practice" '+(!due.length?"disabled":"")+'>Review next</button></div>'+(card?'<div class="list"><h3>'+esc(card.question)+'</h3>'+(c37Reveal?'<div class="c36-pre">'+esc(card.answer)+'</div><div class="c34-actions"><button data-c37="grade" data-value="again">Again</button><button class="primary" data-c37="grade" data-value="remembered">Remembered</button></div>':'<button data-c37="reveal">Reveal answer</button>')+'</div>':"")+cxList(cards.slice(-12).reverse(),r=>'<div class="list row"><div><strong>'+esc(r.question)+'</strong><small class="c34-block">'+esc("Due "+r.due+" · "+r.remembered+"/"+r.attempts+" remembered")+'</small></div><button class="small" data-c37="removeCard" data-id="'+esc(r.id)+'">Remove</button></div>',"No cards.")+'</section>'}
function c37AgentExtra(){return '<section class="card"><h2>Reviewed agent collaboration</h2><p>Three local specialists produce independent reports. The reviewer examines actual handoffs, then the coordinator combines them. No external changes.</p><button class="primary" data-c37="team">Create reviewed mission</button></section>'}
function c37ResearchExtra(){const rows=c37().claims;return '<section class="card"><h2>Claim evidence worksheet</h2><p>Record reviewed quotations, source links and your own assessments. Counts are not a factual verdict. Multiple domains do not prove independence.</p><button class="primary" data-c37="claim">Review claim</button>'+cxList(rows.slice().reverse(),r=>{const a=c37EvidenceSummary(r.evidence);return '<div class="list"><h3>'+esc(r.claim)+'</h3><small>'+a.supports+' supports · '+a.contradicts+' contradicts · '+a.unclear+' unclear · '+a.domains+' domains (your assessments)</small>'+cxList(r.evidence,e=>'<details><summary>'+esc(e.verdict+" · "+e.title)+'</summary><a href="'+esc(e.url)+'" target="_blank" rel="noopener noreferrer">Source</a><p class="c36-pre">'+esc(e.quote)+'</p></details>',"")+'<div class="c34-actions"><button data-c37="evidence" data-id="'+esc(r.id)+'">Add evidence</button><button data-c37="removeClaim" data-id="'+esc(r.id)+'">Remove</button></div></div>'},"No reviewed claims.")+'</section>'}
function c37WorkPanel(){const d=c37Doc,p=c37Photo,projects=c37().projects;return '<section class="card"><h2>Photography projects</h2><p>Track shots and deliverables with a transparent estimate. Nothing is published, invoiced or paid automatically.</p><button class="primary" data-c37="project">New shoot project</button>'+cxList(projects.slice().reverse(),r=>{const q=c37Quote(r.hours,r.rate/100,r.expenses/100,r.markup/100);return '<div class="list"><div class="row"><div><h3>'+esc(r.title)+'</h3><small>'+esc(r.day+" · "+r.shots.filter(s=>s.done).length+"/"+r.shots.length+" completed")+'</small></div><strong>'+esc(money(q.total/100))+'</strong></div><p>'+esc("Labor "+money(q.labor/100)+" · expenses "+money(q.expenses/100)+" · markup "+money(q.markup/100))+'</p>'+r.shots.map(s=>'<label class="c37-check"><input type="checkbox" data-c37-shot="'+esc(s.id)+'" data-project="'+esc(r.id)+'" '+(s.done?"checked":"")+'> '+esc(s.title)+'</label>').join("")+'<div class="c34-actions"><button data-c37="project" data-id="'+esc(r.id)+'">Edit</button><button data-c37="exportProject" data-id="'+esc(r.id)+'">Export estimate</button><button data-c37="deleteProject" data-id="'+esc(r.id)+'">Remove</button></div></div>'},"No shoot projects.")+'</section><section class="card"><h2>Document passages</h2><p>Read supported PDF, Word, Excel or text on-device. Find matching excerpts, then optionally review them with your model. No OCR.</p><label>Open document<input id="c37-document" type="file" accept=".pdf,.docx,.xlsx,.txt,.md,.csv,.json"></label>'+(d?'<p>'+esc(d.name+" · "+d.text.length+" characters")+'</p><div class="c34-actions"><button data-c37="docFind">Find passage</button><button data-c37="ask" '+(!c37ModelAvailable("chat")?"disabled":"")+'>Ask model</button><button data-c37="clearDoc">Clear</button></div>'+(c37DocQuery?cxList(c37DocMatches(d.text,c37DocQuery),m=>'<details><summary>Character '+m.offset+' · '+m.hits+' matching terms</summary><p class="c36-pre">'+esc(m.excerpt)+'</p></details>',"No matched passages."):'<details><summary>Preview beginning</summary><p class="c36-pre">'+esc(d.text.slice(0,1800))+'</p></details>'):"")+'</section><section class="card"><h2>Photo review</h2><p>Inspect a reduced image locally. Optional vision critique sends the compressed preview only after approval.</p><label>Open photo<input id="c37-photo" type="file" accept="image/jpeg,image/png,image/webp"></label>'+(p?'<img class="c37-photo" src="data:image/jpeg;base64,'+esc(p.jpeg)+'" alt="Local compressed photo preview"><p>'+esc(p.name+" · "+p.width+" × "+p.height+" pixels")+'</p><small>'+p.dark+'% near-black · '+p.bright+'% near-white in the resized sample. These figures do not prove exposure clipping.</small><div class="c34-actions"><button data-c37="vision" '+(!c37ModelAvailable("vision")||c37Busy?"disabled":"")+'>Approve vision critique</button><button data-c37="clearPhoto">Clear preview</button></div>':"")+'</section>'+c37ResultPanel("vision")}
function c37SyncExtra(){const r=c37SyncResult;return '<section class="card"><h2>Cross-device comparison</h2><p>Decrypt an existing cloud snapshot locally with its recovery key. Compare record counts and changes before choosing an upload or restore. This comparison never writes or merges records.</p><div class="c34-actions"><button class="primary" data-c37="syncInspect" '+(!c10Key||!c8Flags?.cloud||!c8Conn?"disabled":"")+'>Compare encrypted snapshots</button><button data-page="settings">Cloud recovery &amp; sync</button></div>'+(r?'<p>'+esc("Cloud revision "+r.revision+" · "+(r.updated||"unknown date")+" · "+(r.same?"Full snapshot hashes match":"Snapshots differ"))+'</p><div class="c37-diff"><div class="c37-diff-row"><strong>Records</strong><small>Local only</small><small>Cloud only</small><small>Changed</small></div>'+r.rows.map(a=>'<div class="c37-diff-row"><span>'+esc(a.name+(a.ambiguous?" (duplicate IDs)":""))+'</span><span>'+a.localOnly+'</span><span>'+a.remoteOnly+'</span><span>'+a.changed+'</span></div>').join("")+'</div><p>Compared collections only. Other vault settings and chat may also differ. Use existing revision-checked sync controls to reconcile explicitly.</p>':"")+'</section>'}
function c37Extra(tab){return ({plan:c37GoalExtra,memory:()=>c37MemoryExtra(true),auto:c37AgentExtra,research:c37ResearchExtra,system:c37SyncExtra})[tab]?.()||""}
c36Sections.splice(1,0,["model","Model"]);c36Sections.splice(c36Sections.length-1,0,["work","Work"]);
const c37CommandBase=command;command=async function(raw){if(!S)return;const t=String(raw).trim();let m;if(/^(?:open|show) (?:my |the )?(?:model|local ai|photography workspace|work projects)$/i.test(t)){c36Open(/photography|work projects/i.test(t)?"work":"model");return}
 if((m=t.match(/^find related (?:memory|notes) (.{1,100})\??$/i))){const rows=c37ExpandedRecall(m[1],c37Records());return c23LocalReply(t,rows.length?rows.slice(0,3).map(r=>r.title+": "+r.text+" ["+r.kind+"]").join("\n"):"No matching saved notes. Related search uses local word expansion.")}
 return c37CommandBase(raw)};
const c37Disconnect=c8Disconnect;c8Disconnect=function(){c37Abort?.abort();c37Abort=null;c37FileEpoch++;c37Result=null;c37Search="";c37DocQuery="";c37GoalDraft=null;c37Doc=null;c37Photo=null;c37ReviewId="";c37Reveal=false;c37SyncResult=null;return c37Disconnect()};
document.addEventListener("visibilitychange",()=>{if(document.hidden){c37Abort?.abort();c37FileEpoch++;c37Doc=null;c37Photo=null;c37Result=null;if(S&&page==="studio"&&c34Tab==="intelligence")render()}else if(S&&page==="studio"&&c34Tab==="intelligence")render()});
document.addEventListener("change",async e=>{if(!S)return;const target=e.target,st=S;
 if(target.matches?.("[data-c37-shot]")){try{await c37Change(x=>{const p=x.projects.find(r=>r.id===target.dataset.project),s=p?.shots.find(r=>r.id===target.dataset.c37Shot);if(!s)throw Error("Project changed");s.done=!!target.checked})}catch(err){if(S===st)toast(String(err.message).slice(0,180));}return}
 if(!["c37-document","c37-photo"].includes(target.id))return;const file=target.files?.[0];if(!file)return;const epoch=++c37FileEpoch;try{if(target.id==="c37-document"){const d=await c37LoadDoc(file);if(S===st&&epoch===c37FileEpoch&&!document.hidden){c37Doc=d;c37DocQuery="";render()}}else{const p=await c37PhotoPreview(file);if(S===st&&epoch===c37FileEpoch&&!document.hidden){c37Photo=p;render()}}}catch(err){if(S===st&&epoch===c37FileEpoch)toast(String(err.message||"Local file preview failed").slice(0,180))}
});
document.addEventListener("click",async e=>{const b=e.target.closest("[data-c37]");if(!S||!b)return;const st=S,id=b.dataset.id;try{switch(b.dataset.c37){
 case "ask":c37AskEditor("chat");break;case "semantic":c37AskEditor("semantic");break;case "cancel":c37Abort?.abort();break;case "clearResult":c37Result=null;render();break;
 case "find":form("Related memory",field("Topic","q","text","","required maxlength='150'"),async d=>{if(S===st){c37Search=c34Text(d.get("q"),150);render()}});break;
 case "goal":c37GoalEditor();break;
 case "applyGoal":if(c37GoalDraft&&confirm("Create the reviewed checkpoint tasks locally? Goal progress will not change.")){const p=c37GoalDraft,n=await c37Change(()=>c37ApproveGoal(S,p));c37GoalDraft=null;render();toast(n+" checkpoint tasks added.")}break;
 case "discardGoal":c37GoalDraft=null;render();break;
 case "claim":c37ClaimEditor();break;case "evidence":c37EvidenceEditor(id);break;
 case "removeClaim":if(confirm("Remove the saved claim assessment?"))await c37Change(x=>{x.claims=x.claims.filter(r=>r.id!==id)});break;
 case "team":c37TeamEditor();break;
 case "card":c37CardEditor();break;case "practice":c37NextCard();break;case "reveal":c37Reveal=true;render();break;
 case "grade":if(c37Reveal&&["again","remembered"].includes(b.dataset.value)){const key=c37ReviewId;await c37Change(x=>c37Practice(x.cards.find(r=>r.id===key),b.dataset.value==="remembered",date()));c37NextCard()}break;
 case "removeCard":if(confirm("Remove this practice card?"))await c37Change(x=>{x.cards=x.cards.filter(r=>r.id!==id);if(c37ReviewId===id){c37ReviewId="";c37Reveal=false}});break;
 case "project":c37ProjectEditor(id);break;
 case "exportProject":{const r=c37().projects.find(v=>v.id===id);if(r&&confirm("Export this private estimate as an unencrypted text file?"))c19Download("compass-shoot-estimate-"+r.day+".txt",c37ProjectExport(r),"text/plain;charset=utf-8");break}
 case "deleteProject":if(confirm("Remove project and shot checklist?"))await c37Change(x=>{x.projects=x.projects.filter(r=>r.id!==id)});break;
 case "docFind":if(c37Doc)form("Find document passage",field("Search terms","q","text","","required maxlength='150'"),async d=>{if(S===st){c37DocQuery=c34Text(d.get("q"),150);render()}});break;
 case "clearDoc":c37FileEpoch++;c37Doc=null;c37DocQuery="";render();break;
 case "vision":c37VisionEditor();break;case "clearPhoto":c37FileEpoch++;c37Photo=null;render();break;
 case "syncInspect":await c37InspectSync();break;
 }}catch(err){if(S===st)toast(String(err.message||"Operation unavailable").slice(0,180))}});


/* Compass phases 69–72: local decision support and runtime diagnostics. */
let c75Health=null;
function c75Brief(){
 const today=date(), tasks=Array.isArray(S.tasks)?S.tasks:[], goals=Array.isArray(S.goals)?S.goals:[];
 const due=tasks.filter(t=>!t.done&&t.date&&t.date<=today).sort((a,b)=>a.date.localeCompare(b.date));
 const active=goals.filter(g=>Number.isFinite(g.target)&&g.target>0&&Number.isFinite(g.progress)&&g.progress<g.target);
 return {today,due,active,completed:tasks.filter(t=>t.done&&t.date===today).length,memories:c37Records().length};
}
function c75Panel(){
 const b=c75Brief();
 return '<section class="card"><h2>Daily intelligence</h2><p>'+esc(b.today)+' · '+b.due.length+' due or overdue · '+b.completed+' completed tasks scheduled today · '+b.memories+' recall records</p><h3>Next actions</h3>'+cxList(b.due.slice(0,5),t=>'<div class="list">'+esc(t.title)+'<small class="c34-block">'+esc(t.date)+'</small></div>',"No due tasks.")+'<h3>Goal progress</h3>'+cxList(b.active.slice(0,5),g=>'<div class="list">'+esc(g.title)+'<small class="c34-block">'+Math.round(100*g.progress/g.target)+'% complete</small></div>',"No unfinished measurable goals.")+'<p>Recommendations use recorded deadlines and goal progress. No tasks are executed automatically.</p><button data-c75="brief">Read briefing</button></section>';
}
function c75System(){
 return '<section class="card"><h2>Runtime health</h2><p>Network: '+(navigator.onLine?'online':'offline')+' · WebAssembly: '+(typeof WebAssembly==='object'?'available':'unavailable')+' · Voice API: '+('speechSynthesis'in window?'available':'unavailable')+'</p><button data-c75="health">Check local voice asset</button>'+(c75Health?'<p role="status">'+esc(c75Health)+'</p>':'')+'<p>Asset checks do not prove neural playback. Offline support depends on previously cached assets.</p></section>';
}
const c75ExtraBase=c37Extra;
c37Extra=function(tab){return c75ExtraBase(tab)+(tab==='plan'?c75Panel():tab==='system'?c75System():'')};
document.addEventListener('click',async e=>{
 const b=e.target.closest('[data-c75]');if(!b||!S)return;const st=S;
 if(b.dataset.c75==='brief'){const d=c75Brief();const msg='You have '+d.due.length+' due or overdue tasks and '+d.active.length+' unfinished measurable goals. '+(d.due.length?'Start with '+d.due[0].title+'.':'No scheduled tasks are due.');return c23LocalReply('Daily briefing',msg)}
 if(b.dataset.c75==='health'){b.disabled=true;try{const r=await fetch(new URL('./vendor/kokoro/engine.mjs',document.baseURI),{method:'HEAD',cache:'no-store'});c75Health=r.ok&&/javascript|ecmascript/i.test(r.headers.get('content-type')||'')?'Local neural module reachable. Playback not tested.':'Neural asset unavailable or unexpected content type: '+r.status}catch(err){c75Health='Asset check failed: '+String(err.message).slice(0,150)}finally{if(S===st)render()}}
});

/* Local weekly planning and measurable goal accountability. */
function c140Review(tasks,goals,today){
 const end=new Date(today+"T12:00:00Z");end.setUTCDate(end.getUTCDate()+7);const horizon=end.toISOString().slice(0,10);
 const pending=tasks.filter(t=>!t.done),overdue=pending.filter(t=>t.date&&t.date<today),upcoming=pending.filter(t=>t.date>=today&&t.date<horizon);
 const measurable=goals.filter(g=>Number.isFinite(g.target)&&g.target>0&&Number.isFinite(g.progress));
 return {overdue,upcoming,unscheduled:pending.filter(t=>!t.date),measurable:measurable.map(g=>({title:g.title,percent:Math.round(g.progress/g.target*100),remaining:Math.max(0,g.target-g.progress)})),scheduledDone:tasks.filter(t=>t.done&&t.date>=today&&t.date<horizon).length};
}
function c140PlanPanel(){
 const r=c140Review(S.tasks||[],S.goals||[],date());
 return '<section class="card"><h2>Seven-day planning review</h2><p>'+r.overdue.length+' overdue · '+r.upcoming.length+' upcoming · '+r.unscheduled.length+' unscheduled</p><h3>Prioritize overdue work</h3>'+cxList(r.overdue.slice().sort((a,b)=>String(a.date).localeCompare(String(b.date))).slice(0,8),t=>'<div class="list">'+esc(t.title)+'<small class="c34-block">'+esc(t.date)+'</small></div>',"No overdue work.")+'<h3>Upcoming deadlines</h3>'+cxList(r.upcoming.slice().sort((a,b)=>String(a.date).localeCompare(String(b.date))).slice(0,8),t=>'<div class="list">'+esc(t.title)+'<small class="c34-block">'+esc(t.date)+'</small></div>',"No upcoming deadlines.")+'<h3>Measurable goals</h3>'+cxList(r.measurable.slice(0,8),g=>'<div class="list">'+esc(g.title)+'<small class="c34-block">'+g.percent+'% · '+g.remaining+' remaining</small></div>',"No measurable goals.")+'<p>Review only. No deadlines or progress records are changed.</p></section>';
}
const c140ExtraBase=c37Extra;
c37Extra=function(tab){return c140ExtraBase(tab)+(tab==="plan"?c140PlanPanel():"")};

/* Local task scheduling suggestions, without automatic mutation. */
function c141Schedule(tasks,today,capacity=3){
 const days=Array.from({length:7},(_,i)=>{const d=new Date(today+"T12:00:00Z");d.setUTCDate(d.getUTCDate()+i);return {date:d.toISOString().slice(0,10),count:0,tasks:[]}});
 const pending=tasks.filter(t=>!t.done);
 for(const t of pending){const day=days.find(d=>d.date===t.date);if(day)day.count++}
 const backlog=pending.filter(t=>!t.date||t.date<today).slice().sort((a,b)=>String(a.date||"9999").localeCompare(String(b.date||"9999")));
 const overflow=[];
 for(const t of backlog){const day=days.find(d=>d.count<capacity);if(!day){overflow.push(t);continue}day.count++;day.tasks.push(t)}
 return {days,overflow};
}
let c141Capacity=3;
function c141Panel(){const r=c141Schedule(S.tasks||[],date(),c141Capacity);
 return '<section class="card"><h2>Suggested weekly workload</h2><p>Task count is a rough workload estimate, not a duration estimate. Existing future deadlines remain unchanged.</p><label>Daily task limit <select id="c141-capacity">'+[1,2,3,4,5,6,8,10].map(n=>'<option value="'+n+'"'+(n===c141Capacity?' selected':'')+'>'+n+'</option>').join("")+'</select></label>'+r.days.map(d=>'<div class="list"><strong>'+esc(d.date)+'</strong><small class="c34-block">'+d.count+' total tasks</small>'+d.tasks.map(t=>'<p>Suggested: '+esc(t.title)+'</p>').join("")+'</div>').join("")+'<p>'+r.overflow.length+' backlog tasks exceed the selected capacity.</p></section>';
}
const c141ExtraBase=c37Extra;
c37Extra=function(tab){return c141ExtraBase(tab)+(tab==="plan"?c141Panel():"")};
document.addEventListener("change",e=>{if(S&&e.target.id==="c141-capacity"){const n=Number(e.target.value);if([1,2,3,4,5,6,8,10].includes(n)){c141Capacity=n;render()}}});

/* Apply reviewed scheduling suggestions using existing vault transaction helper. */
let c142Draft=null;
const c142PanelBase=c141Panel;
c141Panel=function(){return c142PanelBase()+'<section class="card"><h3>Apply scheduling suggestions</h3><button data-c142="preview">Review proposed dates</button><div id="c142-preview" role="status"></div><button data-c142="apply">Apply reviewed dates</button></section>'};
document.addEventListener("click",async e=>{
 const b=e.target.closest("[data-c142]");if(!b||!S)return;const st=S;
 try{
 if(b.dataset.c142==="preview"){
 const plan=c141Schedule(S.tasks||[],date(),c141Capacity);
 const changes=plan.days.flatMap(d=>d.tasks.filter(t=>t.id!=null).map(t=>({id:t.id,old:t.date||"",title:t.title,next:d.date})));
 c142Draft={owner:st,day:date(),capacity:c141Capacity,changes};
 const out=$("c142-preview");if(out)out.textContent=changes.length?changes.map(t=>t.title+": "+(t.old||"Unscheduled")+" → "+t.next).join(" | "):"No changes proposed.";
 return;
 }
 const draft=c142Draft;if(!draft||draft.owner!==st||draft.day!==date()||draft.capacity!==c141Capacity||!draft.changes.length)throw Error("Review current suggestions first.");
 if(!confirm("Apply "+draft.changes.length+" reviewed task date changes?"))return;
 await c37Change(()=>{
 if(S!==st)throw Error("Vault changed.");
 const current=c141Schedule(S.tasks||[],date(),c141Capacity).days.flatMap(d=>d.tasks.filter(t=>t.id!=null).map(t=>({id:t.id,old:t.date||"",title:t.title,next:d.date})));
 if(JSON.stringify(current)!==JSON.stringify(draft.changes))throw Error("Schedule changed. Review again.");
 for(const change of draft.changes){const t=S.tasks.find(x=>x.id===change.id);if(!t||t.done||(t.date||"")!==change.old)throw Error("Task changed. Review again.")}
 for(const change of draft.changes)S.tasks.find(x=>x.id===change.id).date=change.next;
 });c142Draft=null;render();toast("Reviewed task dates applied.");
 }catch(err){if(S===st)toast(String(err.message).slice(0,180))}
});

/* Local goal forecasting with explicit assumptions. */
function c143Forecast(target,progress,weekly){
 if(![target,progress,weekly].every(Number.isFinite)||target<=0||progress<0||weekly<=0)return null;
 const remaining=Math.max(0,target-progress);return {remaining,weeks:Math.ceil(remaining/weekly),percent:Math.round(progress/target*100)};
}
const c143ExtraBase=c37Extra;
c37Extra=function(tab){return c143ExtraBase(tab)+(tab==="plan"?'<section class="card"><h2>Goal completion forecast</h2><p>Estimate completion from a weekly contribution you enter. No assumed growth or guaranteed outcome.</p><label>Goal <select id="c143-goal">'+(S.goals||[]).filter(g=>Number.isFinite(g.target)&&g.target>0&&Number.isFinite(g.progress)&&g.progress>=0).map(g=>'<option value="'+esc(String(g.id))+'">'+esc(g.title)+'</option>').join("")+'</select></label><label>Progress per week <input id="c143-rate" type="number" min="0.01" step="any"></label><button data-c143="forecast">Calculate</button><p id="c143-result" role="status"></p></section>':"")};
document.addEventListener("click",e=>{if(!e.target.closest("[data-c143]")||!S)return;const g=(S.goals||[]).find(x=>String(x.id)===$("c143-goal")?.value),rate=Number($("c143-rate")?.value),r=g?c143Forecast(g.target,g.progress,rate):null;const out=$("c143-result");if(out)out.textContent=r?r.remaining+" remaining · "+r.percent+"% complete · "+r.weeks+" weeks at the entered rate.":"Choose a measurable goal and a positive weekly rate."});

/* Private bill risk review using existing bill records. */
function c144Bills(bills,today){
 const end=new Date(today+"T12:00:00Z");end.setUTCDate(end.getUTCDate()+7);const horizon=end.toISOString().slice(0,10);
 const valid=bills.filter(b=>!b.paid&&Number.isFinite(b.amount)&&b.amount>=0);
 const overdue=valid.filter(b=>b.date&&b.date<today),soon=valid.filter(b=>b.date>=today&&b.date<=horizon),unknown=valid.filter(b=>!b.date);
 const sum=a=>a.reduce((n,b)=>n+Math.round(b.amount*100),0)/100;
 return {overdue,soon,unknown,overdueTotal:sum(overdue),soonTotal:sum(soon),total:sum(valid)};
}
const c144ExtraBase=c37Extra;
c37Extra=function(tab){const base=c144ExtraBase(tab);if(tab!=="plan")return base;const r=c144Bills(S.bills||[],date());return base+'<section class="card"><h2>Payment risk review</h2><p>Overdue: '+esc(money(r.overdueTotal))+' · Due within seven days: '+esc(money(r.soonTotal))+' · Total unpaid: '+esc(money(r.total))+'</p><h3>Priority payments</h3>'+cxList([...r.overdue,...r.soon].sort((a,b)=>String(a.date).localeCompare(String(b.date))).slice(0,12),b=>'<div class="list">'+esc(b.title)+'<small class="c34-block">'+esc(money(b.amount))+' · '+esc(b.date)+(b.date<date()?' · Overdue':'')+'</small></div>',"No recorded urgent payments.")+'<p>'+r.unknown.length+' unpaid bills without due dates. Based only on manually recorded bills, not bank balances.</p></section>'};

/* Budget recommendations based on the existing finance engine. */
function c145Budget(f){
 if(f.balance===null)return {status:"Setup needed",message:"Record a starting balance to estimate available funds."};
 if(f.shortfall>0)return {status:"Funding gap",message:"Recorded obligations and reserves exceed estimated funds by "+money(f.shortfall)+". Review upcoming bills before discretionary purchases."};
 if(f.safe===null)return {status:"Payday needed",message:"Set a future payday to calculate a daily spending allowance."};
 return {status:f.safe===0?"No discretionary allowance":"Allowance available",message:"Estimated daily discretionary allowance: "+money(f.safe)+". Remaining unallocated funds: "+money(f.free)+"."};
}
const c145ExtraBase=c37Extra;
c37Extra=function(tab){const base=c145ExtraBase(tab);if(tab!=="plan")return base;const f=finance(),r=c145Budget(f);return base+'<section class="card"><h2>Budget guidance</h2><h3>'+esc(r.status)+'</h3><p>'+esc(r.message)+'</p><p>Estimated balance: '+esc(f.balance===null?"Not configured":money(f.balance))+' · Obligations before payday: '+esc(money(f.due))+'</p><small>Uses existing manual records and budget settings. No bank connection or payment execution.</small></section>'};

/* Recorded cash flow comparison across two consecutive seven-day periods. */
function c146Cash(logs,today){
 const shift=n=>{const d=new Date(today+"T12:00:00Z");d.setUTCDate(d.getUTCDate()+n);return d.toISOString().slice(0,10)};
 const summarize=(start,end)=>{let income=0,expense=0,vehicle=0,travel=0,count=0;for(const l of logs){if(!l.date||l.date<start||l.date>end||!Number.isFinite(l.amount)||!["income","expense","vehicle","travel"].includes(l.type))continue;const cents=Math.round(l.amount*100);count++;switch(l.type){case "income":income+=cents;break;case "expense":expense+=cents;break;case "vehicle":vehicle+=cents;break;case "travel":travel+=cents;break}}const spent=expense+vehicle+travel;return {income:income/100,spent:spent/100,net:(income-spent)/100,expense:expense/100,vehicle:vehicle/100,travel:travel/100,count}};
 return {current:summarize(shift(-6),today),previous:summarize(shift(-13),shift(-7))};
}
const c146ExtraBase=c37Extra;
c37Extra=function(tab){const base=c146ExtraBase(tab);if(tab!=="plan")return base;const r=c146Cash(S.logs||[],date()),a=r.current,b=r.previous;return base+'<section class="card"><h2>Weekly cash flow</h2><p>Recorded income: '+esc(money(a.income))+' · Spending: '+esc(money(a.spent))+' · Net: '+esc(money(a.net))+'</p><p>General expenses: '+esc(money(a.expense))+' · Vehicle: '+esc(money(a.vehicle))+' · Travel: '+esc(money(a.travel))+'</p><p>'+ (b.count?'Spending change versus previous seven days: '+esc(money(a.spent-b.spent)):'No previous-week financial records for comparison.')+'</p><small>'+a.count+' financial records in the current period. Unrecorded transactions are excluded.</small></section>'};

/* Compact planning sections: native accessible disclosure, no additional dependencies. */
function c147Compact(html){
 const headings=["Seven-day planning review","Suggested weekly workload","Goal completion forecast","Payment risk review","Budget guidance","Weekly cash flow"];
 for(const heading of headings){
 const prefix='<section class="card"><h2>'+heading+'</h2>';
 const start=html.indexOf(prefix);if(start<0)continue;
 const end=html.indexOf("</section>",start+prefix.length);if(end<0)continue;
 html=html.slice(0,start)+'<details class="card"><summary><strong>'+heading+'</strong></summary>'+html.slice(start+prefix.length,end)+'</details>'+html.slice(end+10);
 }
 return html;
}
const c147ExtraBase=c37Extra;
c37Extra=function(tab){const html=c147ExtraBase(tab);return tab==="plan"?c147Compact(html):html};

/* Remember non-sensitive dashboard display preferences across renders and reloads. */
const c148Labels=["Seven-day planning review","Suggested weekly workload","Goal completion forecast","Payment risk review","Budget guidance","Weekly cash flow"];
const c148Key="compass.plan.disclosure.v1";
let c148Open=new Set();
try{const saved=JSON.parse(localStorage.getItem(c148Key)||"[]");if(Array.isArray(saved))c148Open=new Set(saved.filter(x=>c148Labels.includes(x)))}catch{}
const c148CompactBase=c147Compact;
c147Compact=function(html){let out=c148CompactBase(html);for(const name of c148Labels){const old='<details class="card"><summary><strong>'+name+'</strong>';out=out.replace(old,'<details class="card" data-c148="'+name+'"'+(c148Open.has(name)?' open':'')+'><summary><strong>'+name+'</strong>')}return out};
document.addEventListener("toggle",e=>{const el=e.target;if(!el.matches?.("details[data-c148]")||!el.isConnected)return;const name=el.dataset.c148;if(!c148Labels.includes(name))return;if(el.open)c148Open.add(name);else c148Open.delete(name);try{localStorage.setItem(c148Key,JSON.stringify([...c148Open]))}catch{}},true);

/* Local operational review: deadline collisions and recorded activity trends. */
function c149Review(tasks,logs,today){
 const days=new Map();for(const t of tasks){if(t.done||!t.date||t.date<today)continue;days.set(t.date,(days.get(t.date)||0)+1)}
 const start=new Date(today+"T12:00:00Z");start.setUTCDate(start.getUTCDate()-6);const first=start.toISOString().slice(0,10);
 const counts=new Map();for(const l of logs){if(l.date>=first&&l.date<=today&&typeof l.type==="string")counts.set(l.type,(counts.get(l.type)||0)+1)}
 return {busy:[...days].filter(x=>x[1]>=4).sort((a,b)=>a[0].localeCompare(b[0])),activity:[...counts].sort((a,b)=>b[1]-a[1]),completed:tasks.filter(t=>t.done&&t.date>=first&&t.date<=today).length};
}
const c149ExtraBase=c37Extra;
c37Extra=function(tab){const base=c149ExtraBase(tab);if(tab!=="plan")return base;const r=c149Review(S.tasks||[],S.logs||[],date());return base+'<details class="card"><summary><strong>Weekly activity review</strong></summary><p>'+r.completed+' completed tasks with scheduled dates in the last seven days.</p><h3>Heavy deadline days</h3>'+cxList(r.busy.slice(0,7),d=>'<p>'+esc(d[0])+': '+d[1]+' pending tasks</p>',"No dates with four or more pending tasks.")+'<h3>Recorded activity</h3>'+cxList(r.activity.slice(0,10),d=>'<p>'+esc(d[0])+': '+d[1]+' records</p>',"No activity recorded.")+'<small>Task counts do not measure hours worked or actual calendar conflicts.</small></details>'};

// Personal balance sheet. All amounts are integer cents, with no account identifiers.
const balanceFields={
 liquid:"Cash and deposits, including emergency savings",
 assets:"Other assets, excluding cash",
 liabilities:"Total outstanding debt",
 reserve:"Emergency savings included in cash",
 essentials:"Monthly essential costs",
 target:"Emergency savings target",
 contribution:"Planned monthly savings"
};
function validBalance(r){
 return !!r&&validDay(r.day)&&Object.keys(balanceFields).every(k=>Number.isSafeInteger(r[k])&&r[k]>=0&&r[k]<=99999999999)&&r.reserve<=r.liquid;
}
function balanceSummary(r){
 if(!validBalance(r))throw Error("Check amounts and reserve.");
 const gap=Math.max(0,r.target-r.reserve);
 return {net:r.liquid+r.assets-r.liabilities,gap,
  months:gap===0?0:r.contribution?Math.ceil(gap/r.contribution):null,
  coverage:r.essentials?r.reserve/r.essentials:null};
}
function spendingPeriods(logs,day,days){
 const end=Date.parse(day+"T00:00:00Z"),result=[{income:0,spent:0,count:0},{income:0,spent:0,count:0}];
 for(const l of logs){
  if(!["income","expense","vehicle","travel"].includes(l.type)||!validDay(l.date)||!Number.isFinite(l.amount))continue;
  const age=(end-Date.parse(l.date+"T00:00:00Z"))/86400000;
  if(age<0||age>=days*2)continue;
  const p=result[age<days?0:1];
  p[l.type==="income"?"income":"spent"]+=Math.round(l.amount*100);p.count++;
 }
 return result;
}
const asCash=cents=>(cents/100).toLocaleString("en-US",{style:"currency",currency:"USD"});
function balancePanel(){
 const rows=c37().balances||[],r=rows.at(-1),s=r&&balanceSummary(r);
 let html='<div class="card"><h2>Net worth and reserves</h2><p>Manual snapshots in your encrypted vault. Log totals only.</p>';
 if(s){
  html+='<small>'+esc(r.day)+'</small><h3>'+asCash(s.net)+' net worth</h3>';
  if(rows.length>1)html+='<p>Change since '+esc(rows.at(-2).day)+' · '+asCash(s.net-balanceSummary(rows.at(-2)).net)+'</p>';
  html+='<p>Emergency fund · '+asCash(r.reserve)+(s.coverage===null?'':' · '+s.coverage.toFixed(1)+' months of essentials')+'</p>';
  if(r.target)html+='<progress style="width:100%" aria-label="Emergency fund" value="'+Math.min(r.reserve,r.target)+'" max="'+r.target+'"></progress><p>'+(!s.gap?'Target reached':asCash(s.gap)+' left · '+(s.months===null?'Set a monthly contribution':s.months+' months at '+asCash(r.contribution)+'/month, assuming no withdrawals or interest'))+'</p>';
 }
 html+='<button data-balance="add">Record snapshot</button><details><summary>History ('+rows.length+')</summary>';
 for(const row of rows.slice().reverse())html+='<div class="list"><strong>'+esc(row.day)+' · '+asCash(balanceSummary(row).net)+'</strong><p>Reserves '+asCash(row.reserve)+' · Debt '+asCash(row.liabilities)+'</p><button data-balance="edit" data-day="'+esc(row.day)+'">Edit</button> <button data-balance="remove" data-day="'+esc(row.day)+'">Delete</button></div>';
 html+='</details><h3>Recorded cash flow</h3>';
 for(const n of [7,30]){
  const [a,b]=spendingPeriods(S.logs,date(),n);
  html+='<p>Last '+n+' days · '+(!a.count?'No entries':asCash(a.income)+' income · '+asCash(a.spent)+' spent · '+asCash(a.income-a.spent)+' net'+(b.count?'<br>Spending change vs prior '+n+' days · '+asCash(a.spent-b.spent):''))+'</p>';
 }
 return html+'</div>';
}
const balanceCashBase=cash;
cash=function(){return balanceCashBase()+balancePanel()};
const balanceIntelligenceBase=c37Extra;
c37Extra=function(tab){return balanceIntelligenceBase(tab)+(tab==="money"?balancePanel():"")};
document.addEventListener("click",async e=>{
 const button=e.target.closest("[data-balance]");if(!button||!S)return;
 const st=S,action=button.dataset.balance,rows=c37().balances||[],old=rows.find(r=>r.day===button.dataset.day);
 if(action==="remove"){
  if(old&&confirm("Delete the saved snapshot for "+old.day+"?")){
   try{await c37Change(x=>{x.balances=x.balances.filter(r=>r!==old)})}catch{toast("Unable to delete snapshot.")}
  }
  return;
 }
 const base=old||rows.at(-1);
 form("Balance sheet",field("Date","day","date",old?.day||date(),'required max="'+date()+'" '+(old?'readonly':''))+
 Object.entries(balanceFields).map(([k,label])=>field(label+" ($)",k,"number",base?(base[k]/100).toFixed(2):"","required min=0 max=999999999.99 step=0.01")).join("")+
 '<p id="balance-error" role="alert"></p>',async data=>{
  if(S!==st)throw Error("Vault changed");
  const row={day:data.get("day")};
  for(const k of Object.keys(balanceFields))row[k]=Math.round(Number(data.get(k))*100);
  const conflict=rows.some(r=>r.day===row.day&&r!==old);
  if(!validBalance(row)||row.day>date()||conflict||(!old&&rows.length>=1000)){
   $("balance-error").textContent=conflict?"Date already recorded. Edit the existing entry.":row.reserve>row.liquid?"Reserve exceeds total cash.":"Check date and amounts. Limit 1,000 snapshots.";
   throw Error("Invalid balance");
  }
  await c37Change(x=>{x.balances=[...(x.balances||[]).filter(r=>r!==old),row].sort((a,b)=>a.day.localeCompare(b.day))});
 });
});
