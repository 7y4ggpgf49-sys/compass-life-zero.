import assert from "node:assert/strict";
import {readFileSync} from "node:fs";
import {join} from "node:path";
const root=new URL("../",import.meta.url);
const read=p=>readFileSync(new URL(p,root),"utf8");
const html=read("index.html"),body=read("core.js"),scripts=["integrations.js","connectivity.js","cloud-sync.js","intelligence.js","world.js","compact.js","agent.js","independence.js","executive.js","brain.js"];
for(const p of scripts)assert.ok(html.includes('src="'+p+'"'),p);
assert.ok(html.includes('src="core.js"')&&html.includes("Content-Security-Policy")&&!/<script>/.test(html));
const combined=[body,...scripts.map(read)].join("\n");
new Function(combined);new Function(read("sw.js"));
const stub=String.raw`
const els=new Map();const document={hidden:false,getElementById(id){if(!els.has(id))els.set(id,{addEventListener(){},setAttribute(){},replaceChildren(){},dataset:{},hidden:false,innerHTML:"",textContent:"",open:false});return els.get(id)},addEventListener(){}};
const window={addEventListener(){}},navigator={userAgent:"iPhone",platform:"iPhone",maxTouchPoints:1};const memory=new Map(),localStorage={getItem(k){return memory.get(k)||null},setItem(k,v){memory.set(k,String(v))},removeItem(k){memory.delete(k)}};
const location={protocol:"file:",origin:"https://example.com"};const setInterval=()=>0;const setTimeout=()=>0;const clearTimeout=()=>{};`;
const results=new Function(stub+combined+String.raw`
S=init();const out=[];for(const [name,fn] of Object.entries({home,assistant,cash,czHealth,czLife,settings,insights,goals,cxProgress,czAutomation,cxPlanner})){try{out.push([name,fn().length>100])}catch(e){out.push([name,false,String(e)])}}
out.push(["AI action controls",assistant().includes('data-c11="plan"')]);
out.push(["research workspace",assistant().includes('data-c11="researchAdd"')]);
out.push(["accountability",home().includes('data-c11="review"')]);
out.push(["providers default off",c8Flags===null&&c8Conn===null&&!c10Auto]);
out.push(["cloud recovery",settings().includes('data-c10="create"')]);
out.push(["calendar controls",czAutomation().includes('data-c9="calRefresh"')]);
const day=date(),rem=c11Action({type:"reminder",title:"Take a walk",date:day,time:"18:30",repeat:"daily"},day);
out.push(["action intent routes creation but not lookup",c12ActionIntent("Compass, remind me to walk every day at 6:30 PM")==="proposal"&&c12ActionIntent("plan my day")==="proposal"&&c12ActionIntent("schedule")===null&&c12ActionIntent("what can you do?")==="capabilities"]);
c11Apply(rem);out.push(["approved reminder creates real record",cz().reminders.some(r=>r.title===rem.title&&r.time===rem.time&&r.repeat==="daily")&&c11Conflict(rem,S.tasks,cx().events,cx().memories,cz().reminders)==="Duplicate reminder"]);
let bad=false;try{c11Action({...rem,repeat:"hourly"},day)}catch{bad=true}out.push(["reject unsupported recurrence",bad]);

out.push(["world controls available",assistant().includes('data-c13="draft"')&&assistant().includes('data-c13="call"')&&assistant().includes('data-c13="memory"')&&czAutomation().includes("Background reminder bridge")&&cash().includes("Connected account balances")&&czHealth().includes("Imported Apple Health")&&cxPlanner().includes("Publish to connected calendar")]);
out.push(["phone normalization",c13Phone("+1 (555) 123-4567")==="+15551234567"]);
let unsafePhone=false;try{c13Phone("123;456,789")}catch{unsafePhone=true}out.push(["unsafe phone rejected",unsafePhone]);
let unsafeMail=false;try{c13Email({to:"a@example.com\nBcc:b@example.com",subject:"test",body:"test"})}catch{unsafeMail=true}out.push(["mail header injection blocked",unsafeMail]);
out.push(["session AI defaults disabled",!c8SessionChat]);
out.push(["spoken output removes model markdown",c13CleanReply("**Hello**")==="Hello"]);
c11().pending=[{type:"task",title:"Example task",date:day}];c13RestorePending();out.push(["pending workflow reload",c11Draft?.actions?.length===1&&c11Draft.actions[0].title==="Example task"]);
out.push(["compact home keeps quick navigation",home().includes("Open chat")&&home().includes('data-page="automation"')&&home().includes('data-c15="fullHome"')]);
out.push(["assistant restores text composer",assistant().includes('id="chat-form"')&&assistant().includes('id="chat-input"')&&assistant().includes('id="c15-messages"')]);
out.push(["searchable directory includes every module",c15SearchEntries().filter(v=>v.module).length===Object.keys(modules).length&&more().includes('id="c15-tool-search"')]);
S.chat=Array.from({length:50},(_,i)=>({role:"you",text:"fixture "+i}));out.push(["chat history initially bounded",!assistant().includes("fixture 0</div>")&&assistant().includes("fixture 49</div>")&&assistant().includes("Load earlier messages (38)")]);
S.chat=[];
out.push(["agent controls present",settings().includes("Connection diagnostics")&&settings().includes("Google account authorization")&&settings().includes("Security readiness")&&assistant().includes("Reusable workflows")&&assistant().includes("Scholarly research")&&cxMemory().includes("Search long-term memory")&&czAutomation().includes("Recurring background alerts")&&cash().includes("Financial monitoring")]);
out.push(["flexible command normalization",c16Normalize("Could you put wash my car on my to-do list tomorrow?")==="Create a task to wash my car tomorrow?"&&c16Normalize("I need you to create a task to stretch")==="create a task to stretch"]);
out.push(["memory recognizes spelling variants",c16Rank([{title:"Preference",text:"My favorite color is blue"}],"favourite colour").length===1]);
out.push(["proactive suggestions opt in",c16Suggestion()===""]);
const fixtureDay="2027-01-01",busy=c16BusyEvents([],[{start:new Date(fixtureDay+"T09:00").toISOString(),end:new Date(fixtureDay+"T10:00").toISOString()}],fixtureDay);
out.push(["connected calendar busy blocks",busy[0]?.time==="09:00"&&busy[0]?.minutes===60]);
out.push(["daily push batch bounded",c16ReminderDates({day:fixtureDay,time:"10:00",repeat:"daily",enabled:true},new Date(fixtureDay+"T08:00")).length===14]);
out.push(["weekly push respects weekday",c16ReminderDates({day:fixtureDay,time:"10:00",repeat:"weekly",enabled:true},new Date(fixtureDay+"T08:00")).every(t=>new Date(t).getDay()===5)]);
let blocked=false;try{c16Preflight([{type:"event",title:"One",date:fixtureDay,time:"09:00",minutes:30},{type:"event",title:"Two",date:fixtureDay,time:"09:15",minutes:30}])}catch{blocked=true}out.push(["workflow preflight blocks internal conflicts",blocked]);

out.push(["independence screens",settings().includes("Permissions center")&&settings().includes("Google activation guide")&&czAutomation().includes("Agent task queue")&&cxPlanner().includes("Adaptive scheduling")&&cxMemory().includes("Memory consolidation")&&assistant().includes("Saved iPhone Shortcuts")&&assistant().includes("Decision assistant")]);
out.push(["local tool selection",c18Tool("Can you plan for tomorrow?")?.tool==="plan"&&c18Tool("Queue a day plan for tomorrow")?.tool==="queuePlan"&&c18Tool("Morning briefing")?.tool==="briefing"]);
out.push(["no implicit destructive tool",c18Tool("Don't plan tomorrow")===null&&!c18Candidate("Send a message to someone")]);
let invalidTool=false;try{c18ValidateProposal('{"tool":"send_email","to":"example"}',date())}catch{invalidTool=true}
out.push(["reject unsupported model tool",invalidTool]);
out.push(["permissions route mapping",c18Scope("/gmail/send")==="gmail"&&c18Scope("/vault/write")==="cloud"&&c18Scope("/status")===null]);
out.push(["model routing and auto queue are opt-in",!c18().modelRouter&&!c18().autoQueue]);
out.push(["exact memory duplicate groups",c18DuplicateGroups([{text:"My color is blue"},{text:"my color is blue."},{text:"My color is red"}]).length===1]);
const rr=c18RankDecision(["A","B"],[{name:"Cost",weight:10},{name:"Time",weight:2},{name:"Alignment",weight:3}],[[9,2,5],[3,10,5]]);
out.push(["decision scoring",rr[0].name==="A"&&rr[0].score>rr[1].score]);
return out;`)();
for(const [name,passed,error] of results){assert.ok(passed,name+": "+(error||"failed"));console.log("PASS",name)}
console.log(results.length+" simulated checks passed");

const commandTests=await new Function("confirm",stub+combined+String.raw`
return (async()=>{
 S=init();salt=crypto.getRandomValues(new Uint8Array(16));key=await crypto.subtle.generateKey({name:"AES-GCM",length:256},false,["encrypt","decrypt"]);c7Expected=null;
 const st=S,out=[],future=c14Day(new Date(),1);
 let taskForm=null;const originalForm=form;form=(title,fields,submit)=>{taskForm={title,submit}};
 await command("Create a task");out.push(["bare task opens local form without Groq",taskForm?.title==="Create a task"]);
 await taskForm.submit(new Map([["title","Form test task"],["day",future]]));out.push(["local task form commits task",S.tasks.some(t=>t.title==="Form test task"&&t.date===future)]);
 form=originalForm;
 ci().active=true;
 await command("Compass, remember my favorite color is blue");
 out.push(["explicit memory persisted during interview",cx().memories.some(r=>r.text==="my favorite color is blue")]);
 const v=JSON.parse(localStorage.getItem(K));S=JSON.parse(D.decode(await crypto.subtle.decrypt({name:"AES-GCM",iv:unb(v.iv)},key,unb(v.data))));
 await command("What is my favorite color?");
 out.push(["memory recall after encrypted reload",S.chat.at(-1).text.includes("blue")]);
 await command("Compass, create a task to wash my car tomorrow");
 out.push(["natural-language task persisted",S.tasks.some(t=>t.title==="wash my car"&&t.date===future)]);
 await command("Set a test to wash car tomorrow");
 out.push(["misheard task requires confirmation then saves locally",S.tasks.some(t=>t.title==="wash car"&&t.date===future)]);
 await command("Remind me to stretch in five minutes");
 out.push(["relative reminder persisted",cz().reminders.some(r=>r.title==="stretch"&&r.repeat==="once"&&new Date(r.day+"T"+r.time)>new Date())]);
 await command("Create a reminder for five minutes from now");
 out.push(["generic relative reminder",cz().reminders.some(r=>r.title==="Check Compass")]);
 const now=new Date(2026,11,4,12,0,0);
 out.push(["AM/PM recurring reminder parser",c14Parse("Remind me to walk every day at 6:30 PM",now).time==="18:30"&&c14Parse("Remind me to walk every day at 6:30 PM",now).repeat==="daily"]);
 const today=date(),time=new Date().toTimeString().slice(0,5);cz().auto.enabled=false;cz().reminders.push({id:"test-due",title:"Test due alert",day:today,time,enabled:true,repeat:"once"});await czTick();out.push(["foreground reminder independent of automation switch",c14Notified.has("test-due|"+today)]);
 ci().active=false;
 const planPhrases=["Plan tomorrow","Plan for tomorrow","Can you plan for tomorrow?","Plan my day for tomorrow","Make me a schedule for tomorrow","Plan tomorrow's schedule","Plan out tomorrow","Plan my entire day for tomorrow"];
 const originalCall=c8Call;let networkCalls=0;c8Call=async()=>{networkCalls++;throw Error("Network disabled for local planning test")};
 for(const phrase of planPhrases){await command(phrase);out.push(["local planning: "+phrase,c11Draft?.actions?.length>0&&c11Draft.actions.every(a=>a.date===future)]);}
 out.push(["planning never calls provider",networkCalls===0]);
 out.push(["planning leaves specific appointments and negations alone",c17PlanningIntent("Schedule a dentist appointment tomorrow")===null&&c17PlanningIntent("Don't plan tomorrow")===null]);c8Call=originalCall;
 const n=c11Draft.actions.length,before=cx().events.length;await c13RunPlan();out.push(["workflow applies approved records",cx().events.length===before+n&&!c11Draft&&c13().runs.at(-1).count===n]);
 const saved=JSON.parse(localStorage.getItem(K));const plain=JSON.parse(D.decode(await crypto.subtle.decrypt({name:"AES-GCM",iv:unb(saved.iv)},key,unb(saved.data))));out.push(["workflow and reminder survive encrypted persistence",plain.compass.events.length===before+n&&plain.compass.lifePlus.reminders.some(r=>r.title==="stretch")]);

 out.push(["ISO date is not treated as private account number",!cmSensitive("Queue a plan for "+future)&&cmSensitive("account number 123456789")]);
 const mission=c19Mission("Sample mission","Complete a test objective",c7DayOffset(date(),7),["Research sample requirements","Prepare sample deliverable"]);
 await c19SaveMission(mission);
 const missionBefore=S.tasks.length;await c19Execute(mission);
 out.push(["mission activation verified",mission.status==="active"&&S.tasks.length===missionBefore+2&&mission.links.every(id=>S.tasks.some(t=>t.id===id))]);
 let repeatBlocked=false;try{await c19Execute(mission)}catch{repeatBlocked=true}out.push(["mission duplicate execution blocked",repeatBlocked]);
 S.tasks.find(t=>t.id===mission.links[0]).done=true;out.push(["mission progress follows task completion",c19MissionProgress(mission).done===1]);
 S.tasks=S.tasks.filter(t=>t.id!==mission.links[1]);out.push(["mission detects missing task",c19MissionProgress(mission).missing===1]);await c19Repair(mission);out.push(["mission repairs missing task after approval",c19MissionProgress(mission).missing===0]);
 out.push(["document search grounded in excerpts",c19DocSearch("The sky is blue. The dog runs.","dog")[0]?.text==="The dog runs."]);
 out.push(["CSV injection blocked",c19CsvCell("=2+2").includes("'=2+2")]);
 const pdf=c19PdfText({title:"Report (test)",date:future,body:"Sample text\n".repeat(55)});const xref=Number(pdf.match(/startxref\n(\d+)\n%%EOF/)[1]);
 out.push(["PDF report has correct cross-reference and multiple pages",pdf.startsWith("%PDF-1.4")&&pdf.slice(xref,xref+4)==="xref"&&pdf.includes("/Count 2")&&pdf.includes("Report \\(test\\)")]);

 out.push(["financial scenario arithmetic",c19Forecast(100,200,150,25,2)[1].balance===175]);
 out.push(["executive modules render",assistant().includes("Mission control")&&assistant().includes("Document workspace")&&assistant().includes("Live information")&&cash().includes("Personal CFO scenarios")]);
 let weatherBlocked=false;try{await c8Call("/live/weather",{lat:38,lon:-92})}catch(e){weatherBlocked=/paused/.test(e.message)}out.push(["weather requires explicit local permission",weatherBlocked]);
 out.push(["free backup settings available",settings().includes("Free AI backup")&&c18Scope("/chat/backup")==="ai"]);
 c18().permissions.ai=false;let freeBlocked=false;try{await c8Call("/chat/backup",{question:"test"})}catch(e){freeBlocked=/paused/.test(e.message)}out.push(["backup respects AI permission",freeBlocked]);delete c18().permissions.ai;
 out.push(["backup distinguishes old server from disabled provider",c20Status(null,null)==="Disconnected"&&c20Status({}, {})==="Backend update required"&&c20Status({}, {freeBackup:false})==="Disabled or key missing"&&c20Status({}, {freeBackup:true})==="Configured"]);
 const queuedDay=c7DayOffset(date(),2);
 const j=c18QueueAdd(queuedDay);
 c18().rules.push({id:"weekly",weekday:new Date(queuedDay+"T12:00:00").getDay(),start:"08:00",end:"12:00"});
 c18QueuePrepare(j);
 out.push(["queue draft avoids reserved weekly hours",j.status==="ready"&&j.actions.every(a=>a.time>="12:00")]);
 const pre=cx().events.length;await c18ApplyJob(j);
 out.push(["approved queue execution verified",j.status==="complete"&&j.progress===j.actions.length&&cx().events.length===pre+j.actions.length&&c18().receipts.at(-1).jobId===j.id]);
 let doubleBlocked=false;try{await c18ApplyJob(j)}catch{doubleBlocked=true}out.push(["queue prevents repeat execution",doubleBlocked&&cx().events.length===pre+j.actions.length]);
 cx().memories.push({id:"duplicateA",title:"Sample",text:"My example is green",day:date()},{id:"duplicateB",title:"Sample",text:"My example is green",day:date()});
 out.push(["duplicate consolidation reversible",c18Consolidate()===1&&c18().archive.some(m=>m.id==="duplicateA")&&cx().memories.some(m=>m.id==="duplicateB")]);
 c18().permissions.ai=false;let paused=false;try{await c8Call("/chat",{question:"test"})}catch(e){paused=/paused/.test(e.message)}out.push(["permission blocks AI before network",paused]);delete c18().permissions.ai;
 const present=c8DevicePresent;c8DevicePresent=()=>true;c18().autoReconnect=false;
 out.push(["auto reconnect opt-out honored on unlock",!c18ReconnectEligible()&&c18ReconnectEligible(true)]);
 c18().autoReconnect=true;c18ReconnectPaused=true;
 out.push(["manual disconnect stops automatic reconnect",!c18ReconnectEligible()&&c18ReconnectEligible(true)]);
 c18ReconnectPaused=false;c18Failures=3;
 out.push(["automatic retries bounded",!c18ReconnectEligible()&&c18ReconnectEligible(true)]);
 c18Failures=0;c8DevicePresent=present;
 c18().permissions.shortcuts=false;let shortcutBlocked=false;try{c13DeviceLink("shortcut","Sample")}catch(e){shortcutBlocked=/paused/.test(e.message)}out.push(["legacy shortcut respects permissions",shortcutBlocked]);delete c18().permissions.shortcuts;
 const oldPersist=persist,chatBefore=S.chat.length,queueBefore=c18().queue.length,contextBefore=c18().context;persist=async()=>{throw Error("simulated storage failure")};
 await command("Queue a plan for "+c7DayOffset(date(),3));
 out.push(["failed queue save rolls back local state",c18().queue.length===queueBefore&&S.chat.length===chatBefore&&c18().context===contextBefore]);
 persist=oldPersist;
 await command("Morning briefing");out.push(["local morning briefing",S.chat.at(-1).text.startsWith("Morning briefing:")]);
 await command("What did we just discuss?");out.push(["saved conversation context",S.chat.at(-1).text.includes("Morning briefing")]);
 await persist();const encrypted=JSON.parse(localStorage.getItem(K));const reopened=JSON.parse(D.decode(await crypto.subtle.decrypt({name:"AES-GCM",iv:unb(encrypted.iv)},key,unb(encrypted.data))));out.push(["queue progress survives encrypted reload",reopened.compass.independence.queue.find(q=>q.id===j.id).status==="complete"]);
 
 // Phase 5: encrypted drafts and deterministic local requests, no network.
 const brainDay=c7DayOffset(date(),4),brainDay2=c7DayOffset(date(),5);
 const brainCall=c8Call;let brainNetwork=0;c8Call=async()=>{brainNetwork++;throw Error("Offline test")};
 const initialTaskCount=S.tasks.length;
 await command("Create tasks for "+brainDay+": Review notes; Buy groceries");
 out.push(["multi-task command creates draft only",c11Draft?.actions.length===2&&S.tasks.length===initialTaskCount&&c11Draft.actions.every(a=>a.type==="task"&&a.date===brainDay)]);
 const origPersist=persist,oldDraft=c11Draft;persist=async()=>{throw Error("Storage failure")};
 let approvalFailed=false;try{await c21ApproveOne(0)}catch{approvalFailed=true}
 out.push(["individual approval rolls back on failed persistence",approvalFailed&&S.tasks.length===initialTaskCount&&c11Draft===oldDraft&&c11Draft.actions.length===2]);
 persist=origPersist;await c21ApproveOne(0);out.push(["individual approval persists exactly one record",S.tasks.length===initialTaskCount+1&&c11Draft?.actions.length===1&&S.tasks.some(t=>t.title==="Review notes")]);
 c18().rules.push({id:"brain-reserved",weekday:new Date(brainDay+"T12:00:00").getDay(),start:"08:00",end:"10:00"});
 await command("Plan "+brainDay+" with gym and studying");
 out.push(["activity plan retains all requested titles and reserved hours",c11Draft?.actions.length===2&&c11Draft.actions.map(a=>a.title).join("|")==="gym|studying"&&c11Draft.actions.every(a=>a.time>="10:00")]);
 const beforeBrain=JSON.parse(localStorage.getItem(K)),brainPlain=JSON.parse(D.decode(await crypto.subtle.decrypt({name:"AES-GCM",iv:unb(beforeBrain.iv)},key,unb(beforeBrain.data))));
 out.push(["repeat plan context persisted encrypted",brainPlain.compass.brain.lastPlan.titles.join("|")==="gym|studying"]);
 await command("Same plan for "+brainDay2);
 out.push(["repeat plan uses previous activities for requested date",c11Draft?.actions.length===2&&c11Draft.actions.every(a=>a.date===brainDay2)&&c11Draft.actions[0].title==="gym"]);
 out.push(["timed constraints require clarification",c21Parse("Plan tomorrow with gym at 6 PM").tool==="clarify"]);
 await command("Find my conversation about studying");
 out.push(["history search returns actual saved message",S.chat.at(-1).text.includes("gym and studying")]);
 await command("Check my budget");out.push(["local financial review",/balance|payday/i.test(S.chat.at(-1).text)]);
 out.push(["all new local commands avoid network",brainNetwork===0]);c8Call=brainCall;
 const sampleSeriesDay=c7DayOffset(date(),-2);S.logs.push({id:"brain-log",date:sampleSeriesDay,type:"water",amount:24});
 const series=c21Series("water",1,sampleSeriesDay);
 out.push(["analytics uses recorded values and distinguishes missing",series[0].value===24&&c21Series("water",1,c7DayOffset(sampleSeriesDay,-2))[0].value===null]);
 out.push(["command center and analytics available",assistant().includes("Command center")&&insights().includes("Seven-day analytics")&&assistant().includes("Word and Excel reading")]);
 const overnight={type:"event",title:"Early appointment",date:brainDay,time:"00:15",minutes:30};
 out.push(["previous-day overlap blocked",/previous-day/.test(c11Conflict(overnight,[],[{day:c7DayOffset(brainDay,-1),time:"23:30",minutes:60}],[],[]))]);
 function zipSample(method,packed,plain){
  const name=Buffer.from("word/document.xml"),crc=c21Crc32(plain),local=Buffer.alloc(30),central=Buffer.alloc(46),end=Buffer.alloc(22);
  local.writeUInt32LE(0x04034b50,0);local.writeUInt16LE(20,4);local.writeUInt16LE(method,8);local.writeUInt32LE(crc,14);local.writeUInt32LE(packed.length,18);local.writeUInt32LE(plain.length,22);local.writeUInt16LE(name.length,26);
  central.writeUInt32LE(0x02014b50,0);central.writeUInt16LE(20,4);central.writeUInt16LE(20,6);central.writeUInt16LE(method,10);central.writeUInt32LE(crc,16);central.writeUInt32LE(packed.length,20);central.writeUInt32LE(plain.length,24);central.writeUInt16LE(name.length,28);
  end.writeUInt32LE(0x06054b50,0);end.writeUInt16LE(1,8);end.writeUInt16LE(1,10);end.writeUInt32LE(central.length+name.length,12);end.writeUInt32LE(local.length+name.length+packed.length,16);
  return Buffer.concat([local,name,packed,central,name,end]);
 }
 const xml=Buffer.from("<document>Sample content</document>"),zip=zipSample(0,xml,xml);
 out.push(["Office ZIP extraction validates stored entry",await c21ZipRead(c21ZipIndex(zip),"word/document.xml",{remaining:1000})===xml.toString()]);
 const corrupt=Buffer.from(zip);corrupt[30+"word/document.xml".length]^=1;let crcBlocked=false;try{await c21ZipRead(c21ZipIndex(corrupt),"word/document.xml",{remaining:1000})}catch{crcBlocked=true}out.push(["Office ZIP checksum rejects damaged content",crcBlocked]);
 let budgetBlocked=false;try{await c21ZipRead(c21ZipIndex(zip),"word/document.xml",{remaining:1})}catch{budgetBlocked=true}out.push(["Office extraction bounded",budgetBlocked]);
 return out;
})();
`)(()=>true);
for(const [name,passed] of commandTests){assert.ok(passed,name);console.log("PASS",name)}
console.log(commandTests.length+" encrypted command-path checks passed");
