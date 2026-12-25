import assert from "node:assert/strict";
import {readFileSync} from "node:fs";
import {join} from "node:path";
const root=new URL("../",import.meta.url);
const read=p=>readFileSync(new URL(p,root),"utf8");
const ios=read("ios/CompassCompanion.swift"),iosProject=read("ios/project.yml");
const nativeVoice=read("ios/CompassNativeVoice.swift"),nativeVault=read("ios/CompassNativeVault.swift");
const nativeScan=read("ios/CompassScan.swift");
assert.match(ios,/navigationDelegate\s*=\s*context\.coordinator/);
assert.match(ios,/uiDelegate\s*=\s*context\.coordinator/);
assert.match(ios,/decidePolicyFor navigationAction/);
assert.match(ios,/func showOfflinePage/);
assert.match(ios,/Retry Compass/);
assert.match(ios,/UIApplication\.shared\.open\(url\)/);
assert.match(ios,/The web vault remains a separate vault/);
assert.doesNotMatch(ios,/defer \{ busy = false \}/);
assert.equal((ios.match(/defer \{ if ticket == generation \{ busy = false \} \}/g)||[]).length,5);
assert.match(iosProject,/COMPASS_FREE_SIGNING/);
assert.doesNotMatch(iosProject,/com\.apple\.HealthKit/);
assert.match(nativeVoice,/requiresOnDeviceRecognition\s*=\s*true/);
assert.match(nativeVoice,/supportsOnDeviceRecognition/);
assert.match(nativeVoice,/\.seconds\(15\)/);
const voiceCore=read("core.js"),voiceIntegrations=read("integrations.js");
assert.match(voiceCore,/function cvRetryDelay\(\)/);
assert.match(voiceCore,/cvTransientRecognitionError\(e\.error\)/);
assert.match(voiceCore,/five attempts/);
assert.match(voiceCore,/const irish=friday\?english\.filter/);
assert.match(voiceCore,/window\.addEventListener\('pageshow'/);
assert.match(voiceCore,/window\.addEventListener\('online'/);
assert.match(voiceCore,/window\.addEventListener\('offline'/);
assert.match(voiceIntegrations,/ongoing conversation as context/);
assert.match(voiceIntegrations,/Ask one clear question at a time/);
assert.match(nativeVault,/AES\.GCM\.seal/);
assert.match(nativeVault,/AES\.GCM\.open/);
assert.match(nativeVault,/kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly/);
assert.match(nativeScan,/size\s*<=\s*10\s*\*\s*1024\s*\*\s*1024/);
assert.match(nativeScan,/pageCount\s*<=\s*20/);
const updateRecovery=read("update-recovery.js"),serviceWorker=read("sw.js");
assert.match(updateRecovery,/location\.reload\(\)/);
assert.doesNotMatch(updateRecovery,/await\s+queue\b/);
assert.match(serviceWorker,/self\.skipWaiting\(\)/);
const html=read("index.html"),body=read("core.js"),scripts=["integrations.js","connectivity.js","cloud-sync.js","intelligence.js","world.js","compact.js","agent.js","independence.js","executive.js","brain.js","operations-plus.js","agent-platform.js","command-center.js","mission-studio.js","creative-studio.js","intelligence-center.js","next-intelligence.js","release-readiness.js"];
for(const p of scripts)assert.ok(html.includes('src="'+p+'"'),p);
assert.ok(html.includes('src="core.js"')&&html.includes("Content-Security-Policy")&&!/<script>/.test(html));
const combined=[body,...scripts.map(read)].join("\n");
new Function(combined);new Function(read("sw.js"));
const stub=String.raw`
const els=new Map();const document={hidden:false,getElementById(id){if(!els.has(id))els.set(id,{addEventListener(){},setAttribute(){},replaceChildren(){},dataset:{},hidden:false,innerHTML:"",textContent:"",open:false});return els.get(id)},addEventListener(){}};
const window={addEventListener(){}},navigator={userAgent:"iPhone",platform:"iPhone",maxTouchPoints:1};const memory=new Map(),localStorage={getItem(k){return memory.get(k)||null},setItem(k,v){memory.set(k,String(v))},removeItem(k){memory.delete(k)}};
const location={protocol:"file:",origin:"https://example.com"};const setInterval=()=>0;const setTimeout=()=>0;const clearTimeout=()=>{};const scrollTo=()=>{};`;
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
 const sampleSeriesDay=c7DayOffset(date(),-2);S.logs.push({id:"brain-log",date:sampleSeriesDay,type:"water",amount:24,note:"Synthetic test entry"});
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
 
 const workflow=c22Workflow("Sample dependent workflow",["Research sample options","Review sample options"],brainDay2);
 await c22Change(y=>y.workflows.push(workflow));
 const wfTasks=S.tasks.length;await c22Advance(workflow.id);
 out.push(["dependent workflow starts one verified task only",S.tasks.length===wfTasks+1&&c22WorkflowState(workflow).status==="waiting"&&workflow.steps[0].taskId===S.tasks.at(-1).id]);
 let waitBlocked=false;try{await c22Advance(workflow.id)}catch{waitBlocked=true}out.push(["workflow dependency blocks premature next step",waitBlocked&&S.tasks.length===wfTasks+1]);
 S.tasks.find(t=>t.id===workflow.steps[0].taskId).done=true;
 await c22Change(y=>{y.workflows.find(v=>v.id===workflow.id).paused=true});
 let pausedWorkflowBlocked=false;try{await c22Advance(workflow.id)}catch{pausedWorkflowBlocked=true}out.push(["paused workflow cannot execute",pausedWorkflowBlocked]);
 await c22Change(y=>{y.workflows.find(v=>v.id===workflow.id).paused=false});
 await c22Advance(workflow.id);out.push(["workflow advances after linked task completion",workflow.steps[1].taskId===S.tasks.at(-1).id&&S.tasks.length===wfTasks+2]);
 S.tasks=S.tasks.filter(t=>t.id!==workflow.steps[1].taskId);
 out.push(["missing workflow task detected",c22WorkflowState(workflow).status==="missing"]);await c22Advance(workflow.id);out.push(["missing workflow task explicitly repaired",c22WorkflowState(workflow).status==="waiting"]);
 out.push(["savings estimates and zero contribution handling",c22Savings(100,500,100).weeks===4&&c22Savings(100,500,0).weeks===null]);
 out.push(["recurring cost normalization",Math.abs(c22Recurring([{amount:120,cycle:"annual"},{amount:12,cycle:"monthly"},{amount:5,cycle:"weekly"}])-(22+5*52/12))<1e-9]);
 out.push(["wellness missing measurements stay missing",c22Wellness([],date()).every(v=>v.value===null&&v.days===0)]);
 const docItem=c22DocAdd({name:"Sample extract",text:"Confidential sample text"},[]);await c22Change(y=>y.documents.push(docItem));
 const savedOps=JSON.parse(localStorage.getItem(K)),plainOps=JSON.parse(D.decode(await crypto.subtle.decrypt({name:"AES-GCM",iv:unb(savedOps.iv)},key,unb(savedOps.data))));
 out.push(["text archive and workflow receipts encrypted at rest",plainOps.compass.operationsPlus.documents[0].text==="Confidential sample text"&&plainOps.compass.operationsPlus.receipts.length===3&&!savedOps.data.includes("Confidential sample text")]);
 const docxZip=c21ZipIndex(c22Docx({title:"Test < &",date:future,body:"One\nTwo"}));
 const docxXml=await c21ZipRead(docxZip,"word/document.xml",{remaining:100000});
 out.push(["DOCX package and XML escaping",docxXml.includes("Test &lt; &amp;")&&docxZip.entries.has("[Content_Types].xml")&&docxZip.entries.has("_rels/.rels")]);
 const xlsxZip=c21ZipIndex(c22Xlsx([["=2+2","<Sample>"]]));
 const xlsxXml=await c21ZipRead(xlsxZip,"xl/worksheets/sheet1.xml",{remaining:100000});
 out.push(["XLSX exports untrusted cell text rather than formulas",xlsxXml.includes('t="inlineStr"')&&xlsxXml.includes("=2+2")&&!xlsxXml.includes("<f>")&&xlsxXml.includes("&lt;Sample&gt;")]);
 out.push(["integration status distinguishes configuration from connection",c22Readiness({freeBackup:true},null).every(v=>v[1]===false)&&c22Readiness({freeBackup:true},{}).find(v=>v[0]==="Free backup")[1]===true]);
 out.push(["operations panels render",assistant().includes("Dependent workflows")&&assistant().includes("Encrypted text library")&&cash().includes("Savings and recurring costs")&&czHealth().includes("Weekly personal review")&&settings().includes("Integration readiness")]);
 out.push(["news access uses research permission",c18Scope("/live/news")==="research"]);
 const sampleDay="2027-01-01",rule23=c23Rule("Weekly sample",sampleDay,"weekly"),fixtureTasks=[];
 const generated23=c23Generate(rule23,sampleDay,fixtureTasks);
 out.push(["weekly task generation is bounded and idempotent",generated23.map(r=>r.date).join(",")==="2027-01-01,2027-01-08"&&c23Generate(rule23,sampleDay,fixtureTasks).length===0]);
 const blocked23=c23Rule("Daily sample",sampleDay,"daily");blocked23.enabled=false;
 out.push(["paused recurrence produces no tasks",c23Occurrences(blocked23,sampleDay).length===0]);
 const duplicate23=c23Rule("Existing sample",sampleDay,"daily"),existing23=[{title:"Existing sample",date:sampleDay}];
 out.push(["recurrence does not duplicate an existing task",c23Generate(duplicate23,sampleDay,existing23).length===13&&existing23.filter(t=>t.date===sampleDay).length===1]);
 await c23LocalChange(x=>x.rules.push(rule23));
 const envelope23=JSON.parse(localStorage.getItem(K)),vault23=JSON.parse(D.decode(await crypto.subtle.decrypt({name:"AES-GCM",iv:unb(envelope23.iv)},key,unb(envelope23.data))));
 out.push(["recurrence rules persist in encrypted vault",vault23.compass.releasePlus.rules[0].generated.length===2]);
 const persist23=persist,tasks23=S.tasks.length;persist=async()=>{throw Error("test failure")};
 let rolled23=false;try{await c23LocalChange(x=>{const r=c23Rule("Rollback sample",sampleDay,"daily");x.rules.push(r);c23Generate(r,sampleDay,S.tasks)})}catch{rolled23=true}finally{persist=persist23}
 out.push(["recurring task transaction rolls back failed save",rolled23&&S.tasks.length===tasks23&&c23().rules.length===1]);
 const apiCalls23=[],reply23=await c23PublicLookup("solar eclipses",{fetcher:async(url,options)=>{apiCalls23.push([url,options]);if(url.includes("wikipedia.org"))return {ok:true,json:async()=>({query:{search:[{pageid:123,title:"Solar eclipse",snippet:"<span>Example</span>"}]}})};return {ok:false,status:429}}});
 out.push(["free research returns citations and labels provider failure",reply23.sources.length===1&&reply23.sources[0].url==="https://en.wikipedia.org/?curid=123"&&reply23.providers[1].status==="unavailable"&&reply23.answer.includes("not independently verified")&&apiCalls23.every(r=>r[1].credentials==="omit"&&r[1].redirect==="error")]);
 let privateBlocked23=false;try{await c23PublicLookup("password: example",{fetcher:async()=>{throw Error("must not be called")}})}catch(e){privateBlocked23=/non-sensitive/.test(e.message)}
 out.push(["public lookup blocks sensitive query before network",privateBlocked23]);
 out.push(["release synthetic checks pass",(await c23SelfCheck()).every(r=>r.ok)]);
 out.push(["new release screens render",assistant().includes("Free public research")&&czAutomation().includes("Recurring tasks")&&czHealth().includes("Weekly target coverage")&&cash().includes("Seven-day recorded cash flow")&&settings().includes("Release verification")&&settings().includes("Voice readiness")]);
 out.push(["voice readiness handles unsupported browser",c23VoiceCapabilities({},{}).recognition===false]);
 out.push(["recurring task parser distinguishes daily and weekly",c23RuleIntent("Create a recurring task to stretch every week")?.repeat==="weekly"&&c23RuleIntent("Create a recurring task to stretch every day")?.repeat==="daily"&&c23RuleIntent("Don't create a recurring task to stretch every day")===null]);
 await command("Create a recurring task to practice guitar every week");
 out.push(["voice recurrence command creates an actual encrypted rule",c23().rules.some(r=>r.title==="practice guitar"&&r.repeat==="weekly")&&S.chat.at(-1).text.includes("Recurring rule saved")]);
 await command("Give me my local briefing");
 out.push(["local briefing is based on recorded task and wellness data",S.chat.at(-1).text.includes("open tasks")&&S.chat.at(-1).text.includes("Unlogged data")]);
 out.push(["old backup remains supported and malformed recurrence data rejected",c23ValidReleaseData({})&&!c23ValidReleaseData({compass:{releasePlus:{rules:[{id:"malformed"}]}}})&&c23ValidReleaseData(S)]);
 const day24="2027-03-01",sample24=[{id:"t1",title:"Overdue example",date:"2027-02-28",done:false},{id:"t2",title:"Finished",date:"2027-02-27",done:true}];
 const move24=c24Reschedule(sample24,day24,day24),moved24=c24ApplyReschedule(sample24,move24);
 out.push(["overdue recovery retains IDs and completed records",move24.length===1&&moved24[0].id==="t1"&&moved24[0].date===day24&&sample24[0].date==="2027-02-28"&&moved24[1]===sample24[1]]);
 let stale24=false;try{c24ApplyReschedule([{...sample24[0],done:true}],move24)}catch{stale24=true}
 out.push(["stale task reschedule is blocked",stale24]);
 out.push(["debt payoff handles zero interest and insufficient payment",c24DebtPlan(1000,0,100).months===10&&c24DebtPlan(1000,12,10).months===null&&c24DebtPlan(1000,12,100,50).interest<c24DebtPlan(1000,12,100).interest]);
 const repeat24=c24RecurringCandidates(["2027-01-01","2027-02-01","2027-03-01"].map(date=>({date,type:"expense",note:"Sample service",amount:10})),day24);
 out.push(["recurring cost candidates require repeated intervals",repeat24.length===1&&repeat24[0].cycle==="monthly"&&repeat24[0].amount===10&&c24RecurringCandidates([{date:day24,type:"expense",note:"One charge",amount:10}],day24).length===0]);
 const source24={id:"r24",question:"Public topic",sources:[{title:"Example",url:"https://example.com/"},{title:"Second",url:"https://example.org/"}]};
 let insufficient24=false;try{c24Review(source24,"Sample claim","Supported by reviewed sources",["https://example.com/"])}catch{insufficient24=true}
 const review24=c24Review(source24,"Sample claim","Supported by reviewed sources",source24.sources.map(s=>s.url));
 out.push(["evidence reviews preserve citations and require two domains",insufficient24&&review24.links.length===2]);
 const trend24=c24CompareWeeks([{date:day24,type:"water",amount:64}],day24).find(r=>r.type==="water");
 out.push(["wellness trends distinguish missing measurements",trend24.previous.value===null&&trend24.current.value===64&&trend24.current.days===1]);
 out.push(["goal review flags incomplete overdue goals",c24GoalReview([{title:"Goal",target:100,progress:25,date:"2027-02-01"}],day24)[0].overdue===true]);
 out.push(["local document search ranks title matches first",c24SearchDocs([{id:"a",name:"Training",text:"sample"},{id:"b",name:"Misc",text:"training example"}],"training")[0].id==="a"]);
 await c24Change(x=>{x.researchReviews.push(review24);c24StoreReport(x,c24Report("weekly",date()))});
 const envelope24=JSON.parse(localStorage.getItem(K)),plain24=JSON.parse(D.decode(await crypto.subtle.decrypt({name:"AES-GCM",iv:unb(envelope24.iv)},key,unb(envelope24.data))));
 out.push(["reports and research reviews persist encrypted",plain24.compass.independentTools.reports.length===1&&plain24.compass.independentTools.researchReviews[0].links.length===2&&!envelope24.data.includes("Sample claim")]);
 out.push(["independent tool data validation accepts current vault and rejects malformed imports",c24ValidData(S)&&!c24ValidData({compass:{independentTools:{autoReports:true,reports:[{}],researchReviews:[],feedback:[]}}})]);
 const before24=S.tasks.slice(),oldPersist24=persist;persist=async()=>{throw Error("test storage failure")};let rolled24=false;
 try{await c24Change(x=>{x.feedback.push({style:"concise",day:date()});S.tasks=[]})}catch{rolled24=true}finally{persist=oldPersist24}
 out.push(["independent tool transaction rolls back failed save",rolled24&&S.tasks.length===before24.length&&c24().feedback.length===0]);
 out.push(["new tool panels render",assistant().includes("Evidence review")&&assistant().includes("Document finder")&&czAutomation().includes("Overdue task recovery")&&czAutomation().includes("Local report history")&&cash().includes("Debt and recurring expense review")&&czHealth().includes("Personal progress trends")&&settings().includes("Local recovery verification")]);
 const memory25=[{id:"old",text:"My favorite color is blue"},{id:"new",text:"My favorite color is gold"},{id:"other",text:"My favorite sport is boxing"}];
 out.push(["conflicting preferences are shown instead of silently discarded",c25MemoryGroups(memory25).length===1&&c14Recall("favorite color",memory25).length===2]);
 out.push(["explicit conflict resolution keeps selected fact and unrelated records",c25Resolve(memory25,"new",memory25.slice(0,2)).map(m=>m.id).join(",")==="new,other"]);
 let stale25=false;try{c25Resolve([...memory25,{id:"third",text:"My favorite color is red"}],"new",memory25.slice(0,2))}catch{stale25=true}
 out.push(["stale memory conflict resolution is blocked",stale25]);
 const job25=c25ResearchJob("solar eclipse","weekly",date());
 out.push(["schedule selection and recurrence",c25Due([job25],date())===job25&&c25Next("2027-01-01","weekly")==="2027-01-08"&&c25Due([{...job25,enabled:false}],date())===null]);
 await c25Change(x=>x.researchJobs.push(job25));
 const lookup25=c23PublicLookup,allowed25=c18Allowed;
 c23PublicLookup=async q=>({answer:"Synthetic research record",sources:[{title:"Example",url:"https://example.com/"}],retrieved:"2027-01-01T00:00:00Z",providers:[]});c18Allowed=()=>true;
 try{await c25ResearchTick()}finally{c23PublicLookup=lookup25;c18Allowed=allowed25}
 out.push(["scheduled research saves result and advances once",c25().researchJobs[0].next===c25Next(date(),"weekly")&&c11().research.some(r=>r.answer==="Synthetic research record")&&c25Due(c25().researchJobs,date())===null]);
 const high25=c25TrainingDraft([{date:"2027-01-01",type:"workout",effort:9}],"2027-01-01",4,60);
 out.push(["training drafts reduce duration when recorded effort is high",high25.length===4&&high25.every(r=>r.minutes<=35)&&new Set(high25.map(r=>r.day)).size===4&&c25TrainingDraft([],"2027-01-01",2,90).every(r=>r.minutes===30)]);
 let destroyed25=false,opts25=null;
 const pdf25=await c25PdfExtract({name:"sample.pdf",size:8,arrayBuffer:async()=>new TextEncoder().encode("%PDF-1.4").buffer},async()=>({GlobalWorkerOptions:{},getDocument(o){opts25=o;return {promise:Promise.resolve({numPages:2,getPage:async i=>({getTextContent:async()=>({items:i===1?[{str:"Sample paragraph",hasEOL:true}]:[]}),cleanup(){}})}),destroy:async()=>{destroyed25=true}}}}));
 out.push(["PDF extraction is page-labeled, bounded and disables evaluation",pdf25.text.includes("Sample paragraph")&&pdf25.text.includes("No extractable text")&&opts25.isEvalSupported===false&&opts25.standardFontDataUrl==="https://example.com/vendor/pdfjs/standard_fonts/"&&destroyed25]);
 let malformed25=false;try{await c25PdfExtract({name:"bad.pdf",size:8,arrayBuffer:async()=>new TextEncoder().encode("bad file").buffer},async()=>{throw Error("unexpected loader")})}catch(e){malformed25=/Invalid PDF header/.test(e.message)}
 out.push(["malformed PDF blocked before parser load",malformed25]);
 const csv25=c25CSV('Name,Amount,Note\r\n"A, B",10,"First\nline"\r\nC,20,"Quoted ""text"""'),stats25=c25CSVStats(csv25);
 out.push(["CSV parses quoted separators, embedded newlines and doubled quotes",csv25[1][0]==="A, B"&&csv25[1][2]==="First\nline"&&csv25[2][2]==='Quoted "text"'&&stats25[1].sum===30&&stats25[1].average===15&&!stats25[0].numeric]);
 let broken25=false;try{c25CSV('Name,Amount\nA,1,2')}catch{broken25=true}
 out.push(["inconsistent spreadsheet rows rejected",broken25&&c25CSVStats([["Value"],[""],["=2+2"]])[0].numeric===false]);
 out.push(["navigation destination encoded without executing a URL",c25MapLink("Park & ride")==="https://maps.apple.com/?q=Park%20%26%20ride"]);
 await command("Switch to calm voice");
 out.push(["spoken style changes affect saved local settings",cx().voiceStyle==="calm"&&S.chat.at(-1).text.includes("Switched to calm")]);
 const encrypted25=JSON.parse(localStorage.getItem(K)),decoded25=JSON.parse(D.decode(await crypto.subtle.decrypt({name:"AES-GCM",iv:unb(encrypted25.iv)},key,unb(encrypted25.data))));
 out.push(["scheduled topics persist encrypted and invalid schedules rejected",decoded25.compass.completion.researchJobs.length===1&&c25ValidData(decoded25)&&!c25ValidData({compass:{completion:{researchJobs:[{}]}}})]);
 out.push(["completion panels render",assistant().includes("Memory conflict review")&&assistant().includes("PDF text reading")&&assistant().includes("CSV analysis")&&czAutomation().includes("Scheduled public research")&&czHealth().includes("Adaptive training draft")&&goals().includes("Goal review and next steps")&&settings().includes("Backup recovery drill")]);
 const rule26=c23Rule("Independent daily example",date(),"daily"),first26=c26TodayTasks([rule26],[rule26.id],[],date());
 out.push(["opt-in automatic recurring tasks are generated once per scheduled date",first26.created.length===1&&first26.created[0].date===date()&&c26TodayTasks(first26.rules,[rule26.id],first26.created,date()).created.length===0&&c26TodayTasks([rule26],[],[],date()).created.length===0]);
 out.push(["automatic task generation respects an existing matching task",c26TodayTasks([rule26],[rule26.id],[{title:rule26.title,date:date()}],date()).created.length===0]);
 const rows26=[{id:"one",type:"expense",note:"Netflix",category:"Other",amount:15,date:date()},{id:"two",type:"expense",note:"Netflix",category:"Housing",amount:20,date:date()},{id:"three",type:"expense",note:"unknown",category:"Other",amount:4,date:date()}];
 out.push(["auto expense categories preserve manually assigned and ambiguous values",c26CategoryDraft(rows26,[]).length===1&&c26CategoryDraft(rows26,[])[0].id==="one"&&c26CategoryDraft(rows26,[])[0].category==="Entertainment"]);
 const baseline26=c26IncomeReview([{type:"income",amount:800,date:"2027-01-01"},{type:"expense",amount:100,date:"2027-01-02"},{type:"income",amount:900,date:"2027-01-08"}],"2027-01-08");
 out.push(["income baseline excludes today's incomplete period and labels recording coverage",baseline26.income===800&&baseline26.weeklyIncome===200&&baseline26.outflow===100&&baseline26.weeks.reduce((n,w)=>n+w.recordedDays,0)===2]);
 out.push(["recent news voice intent preserves public topic and avoids non-news commands",c26NewsIntent("What's the latest news about solar energy?")==="solar energy"&&c26NewsIntent("Create a task to read the news")===null]);
 await c23LocalChange(x=>x.rules.push(rule26));
 await c25Change(x=>{x.autoRules=[rule26.id];x.autoCategories=false});
 await c26AutoTick();
 const task26=S.tasks.find(t=>t.ruleId===rule26.id);
 out.push(["automatic scheduling saves a real task",!!task26&&task26.date===date()&&c23().rules.find(r=>r.id===rule26.id).generated.includes(date())]);
 const taskCount26=S.tasks.length;await c26AutoTick();
 out.push(["automatic foreground tick is idempotent",S.tasks.length===taskCount26]);
 out.push(["automatic scheduling and income panels render",czAutomation().includes("Automatic local scheduling")&&cash().includes("Automatic spending categories")&&cash().includes("Recorded income baseline")&&cxMemory().includes("Memory conflict review")]);
 const validation26={...init(),compass:{routines:[],events:[],memories:[],principles:[],imported:[],releasePlus:JSON.parse(JSON.stringify(c23())),completion:JSON.parse(JSON.stringify(c26Auto()))}};
 out.push(["new automation data supports validated backup restores",czVaultValid(validation26)&&!czVaultValid({...validation26,compass:{...validation26.compass,completion:{...validation26.compass.completion,autoRules:["duplicate","duplicate"]}}})]);
 const debts27=[{name:"A",balance:1000,apr:20,minimum:50},{name:"B",balance:500,apr:5,minimum:25}],av27=c27Debts(debts27,100,"avalanche"),sn27=c27Debts(debts27,100,"snowball");
 out.push(["debt portfolio strategy honors fixed budget and principal reconciliation",av27.budget===175&&av27.months>0&&Math.abs(av27.paid-av27.interest-1500)<.01&&av27.interest<=sn27.interest]);
 out.push(["zero APR debt comparison",c27Debts([{balance:100,apr:0,minimum:10}],0,"snowball").months===10]);
 const bill27={id:"b27",title:"Example",date:c7DayOffset(date(),5),paid:false},draft27=c27BillDraft([bill27],[],date(),3,"09:00");
 out.push(["bill reminders bounded and deduplicated",draft27.length===1&&draft27[0].day===c7DayOffset(date(),2)&&c27BillDraft([bill27],draft27,date()).length===0&&c27BillDraft([{...bill27,paid:true}],[],date()).length===0]);
 const sets27=c27StrengthReview([{exercise:"Bench",day:date(),weight:100,reps:8},{exercise:"Bench",day:date(),weight:110,reps:6}],date());
 out.push(["strength review retains actual load and repetitions",sets27.length===1&&sets27[0].best.weight===110&&sets27[0].best.reps===6&&sets27[0].days===1]);
 const facts27=[{id:"a",text:"My job title is driver"},{id:"b",text:"My job title is engineer"},{id:"c",text:"My hobbies are reading and boxing"}];
 out.push(["extended memory conflicts avoid guessing and preserve other facts",c27Groups(facts27).length===1&&c14Recall("job title",facts27).length===2&&c27Resolution(facts27,"b",facts27.slice(0,2)).active.map(r=>r.id).join(",")==="b,c"&&c27Resolution(facts27,"b",facts27.slice(0,2)).archived[0].id==="a"]);
 const archiveBefore27=c18().archive.length;cx().memories.push(...facts27);await c27Archive("b",facts27.slice(0,2));
 out.push(["conflicting memory archived rather than deleted",!cx().memories.some(r=>r.id==="a")&&cx().memories.some(r=>r.id==="b")&&c18().archive.length===archiveBefore27+1]);
 out.push(["new independent panels render",cash().includes("Multiple-debt payoff comparison")&&cash().includes("Bill reminder generator")&&czHealth().includes("Strength progression")&&cxMemory().includes("Extended memory review")]);
 const priority28=c28Priority([{id:"a",title:"Future",date:"2027-01-03",done:false},{id:"b",title:"Due",date:"2027-01-02",done:false},{id:"c",title:"Late",date:"2027-01-01",done:false},{id:"d",title:"Done",date:"2027-01-01",done:true}],"2027-01-02");
 out.push(["local priority ordering ignores completed records",priority28.map(r=>r.id).join(",")==="c,b,a"]);
 out.push(["savings projections handle zero contribution and completed goals",c28Savings(100,1000,100).weeks===9&&c28Savings(100,1000,0).weeks===null&&c28Savings(1000,1000,0).weeks===0]);
 out.push(["public research intent excludes personal requests",c28ResearchIntent("Research solar eclipses")==="solar eclipses"&&c28ResearchIntent("Look up my account")===null]);
 out.push(["source coverage avoids false verification",c28Evidence({sources:[{title:"A",url:"https://example.org/a"},{title:"B",url:"https://example.org/b"},{title:"unsafe",url:"javascript:alert(1)"}]}).domains.length===1&&c28Evidence({sources:[]}).assessment==="Limited source coverage"]);
 out.push(["server queue and diagnostics panels render",czAutomation().includes("Server research queue")&&czAutomation().includes("Next priorities")&&cash().includes("Savings target projection")&&settings().includes("Backend health and performance")]);
 const pdf29=[...Array(3)].flatMap((_,i)=>[{str:"Item "+i,transform:[10,0,0,10,20,100-i*20],width:40},{str:String(i+1),transform:[10,0,0,10,150,100-i*20],width:10}]);
 const aligned29=c29AlignedRows(pdf29);
 out.push(["PDF candidate groups aligned rows into columns",aligned29.length===1&&aligned29[0].columns===2&&aligned29[0].rows[2].join(",")==="Item 2,3"&&c29AlignedRows(pdf29.slice(0,4)).length===0]);
 out.push(["spreadsheet column references stay bounded",c29ColumnIndex("A1")===0&&c29ColumnIndex("AN250")===39&&c29ColumnIndex("AO1")===-1&&c29ColumnIndex("A0")===-1]);
 const stat29=c29SheetStats([[{numeric:true,value:2,formula:false,cached:true}],[{numeric:true,value:6,formula:true,cached:true}],[],[{numeric:false,value:null,formula:true,cached:false}]]).at(0);
 out.push(["Excel statistics distinguish missing and cached formula cells",stat29.sum===8&&stat29.mean===4&&stat29.median===4&&stat29.numeric===2&&stat29.missing===1&&stat29.formulaMissing===1&&stat29.formulaCached===1]);
 out.push(["document tags deduplicate and filter locally",c29Tags("Work, work, bills").join(",")==="work,bills"&&c29TagDocs([{id:"a",tags:["work"]},{id:"b"}],"work").length===1]);
 let invalid29=false;try{c29Tags("<script>")}catch{invalid29=true}
 out.push(["malformed tags rejected",invalid29]);
 out.push(["structured document tools render",assistant().includes("PDF aligned-text table candidates")&&assistant().includes("Excel column statistics")&&assistant().includes("Document tags")]);
 const pace30=c30GoalPace({title:"Goal",target:100,progress:30,date:"2027-01-15"},"2027-01-01");
 out.push(["goal pace is based on stated deadline, not projected success",pace30.remaining===70&&pace30.weekly===35&&c30GoalPace({target:100,progress:0,date:"2026-12-31"},"2027-01-01").overdue]);
 const habits30=c30HabitReview([{title:"Review",days:["2027-01-01","2027-01-01","2026-12-25"]}],"2027-01-01");
 out.push(["routine comparisons deduplicate recorded completions",habits30[0].current===1&&habits30[0].previous===1]);
 const near30=c30NextSteps({tasks:[{id:"t",title:"Stretch",done:false,date:"2026-12-31"}],bills:[{paid:false,date:"2027-01-01"}],goals:[],compass:{routines:[]}},"2027-01-01");
 out.push(["local recommendations use recorded obligations before other tasks",near30[0].includes("bills")&&near30[1].includes("Stretch")]);
 const memory30=c30MemorySearch([{title:"Work schedule",text:"I work mornings"},{title:"Unrelated",text:"I enjoy pizza"}],"work mornings");
 out.push(["related memory ranks matching notes without unrelated results",memory30.length===1&&memory30[0].coverage===1]);
 const research30=c30ResearchDigest([{id:"r",status:"Complete",question:"Public example",sources:[{title:"Example",url:"https://example.com/"}]}],[{researchId:"r",verdict:"Unverified",claim:"Example claim",links:["https://example.com/"]}]);
 out.push(["research digest preserves citations and uncertainty",research30.links.length===1&&research30.body.includes("not verified facts")&&research30.body.includes("Example claim")]);
 out.push(["personal target split and smoking scenarios reconcile",c30Meals(161,3).reduce((n,v)=>n+v,0)===161&&c30Smoking(20,8,4).at(-1).sessions===8]);
 const box30=c30Boxing(30,"Footwork");
 out.push(["boxing draft accounts for all minutes without prescribing sparring",box30.rounds*3+box30.rest+box30.warmup+box30.cooldown===30]);
 out.push(["context speech classification is task-based",c30ContextStyle("Compare these options")==="calm"&&c30ContextStyle("Create a task")==="crisp"&&c30ContextStyle("Hello")===null]);
 out.push(["contextual review panels render",assistant().includes("Context review")&&czHealth().includes("Personal practice plans")&&cash().includes("Recorded budget flags")&&settings().includes("Contextual speech style")]);
 return out;
})();
`)(()=>true);
for(const [name,passed] of commandTests){assert.ok(passed,name);console.log("PASS",name)}
console.log(commandTests.length+" encrypted command-path checks passed");

// Trusted-device regression: browser IndexedDB semantics are mocked here; WebCrypto is real.
const savedDeviceKeys=new Map();
globalThis.indexedDB={
 open(){
  const request={};
  queueMicrotask(()=>{
   request.result={
    close(){},createObjectStore(){},
    transaction(){
     const tx={objectStore(){return {
      get(id){return operation(()=>structuredClone(savedDeviceKeys.get(id)))},
      put(value,id){return operation(()=>{savedDeviceKeys.set(id,structuredClone(value));return id})},
      delete(id){return operation(()=>savedDeviceKeys.delete(id))}
     }}};
     function operation(fn){const r={};queueMicrotask(()=>{r.result=fn();r.onsuccess?.();tx.oncomplete?.()});return r}
     return tx;
    }
   };
   request.onsuccess?.();
  });
  return request;
 }
};
const trustedTests=await new Function(stub+combined+String.raw`
return (async()=>{
 const out=[],pass="local-test-passphrase-only";
 // Keep this test focused on vault handling rather than rendering or speaking.
 let opened=0;c27OpenVault=()=>{opened++};
 S=init();S.tasks.push({id:"kept",title:"Preserved task",date:date(),done:false});
 salt=crypto.getRandomValues(new Uint8Array(16));key=await derive(pass,salt);c7Expected=null;c7Conflict=false;
 await persist();const raw=localStorage.getItem(K);
 await c27RememberDevice();
 const stored=await c27KeyStore("get");
 out.push(["trusted device stores non-extractable encryption key, not password",c27Trusted&&stored.key.extractable===false&&!JSON.stringify(stored).includes(pass)&&!raw.includes("Preserved task")]);
 S=null;key=null;salt=null;c27Trusted=false;
 await c27AutoOpen();
 out.push(["trusted device opens existing encrypted vault without password",opened===1&&c27Trusted&&S.tasks[0].id==="kept"&&raw===localStorage.getItem(K)]);
 await c27ForgetDevice();S=null;key=null;salt=null;
 await c27AutoOpen();
 out.push(["forgetting the device disables automatic unlock",opened===1&&!S&&!localStorage.getItem(c27DeviceMark)&&!(await c27KeyStore("get"))]);
 const v=JSON.parse(raw);
 const recovered=JSON.parse(D.decode(await crypto.subtle.decrypt({name:"AES-GCM",iv:unb(v.iv)},await derive(pass,unb(v.salt)),unb(v.data))));
 out.push(["original password remains usable for recovery",recovered.tasks[0].id==="kept"]);
 S=recovered;key=await derive(pass,unb(v.salt));salt=unb(v.salt);await c27RememberDevice();
 await c27KeyStore("delete");S=null;key=null;salt=null;c27Trusted=false;
 await c27AutoOpen();
 out.push(["missing browser key falls back safely without erasing vault",!S&&!localStorage.getItem(c27DeviceMark)&&localStorage.getItem(K)===raw&&$("error").textContent.includes("original passphrase")]);
 return out;
})();
`)();
for(const [name,passed] of trustedTests){assert.ok(passed,name);console.log("PASS",name)}
delete globalThis.indexedDB;

// Specialist-agent runs use real encrypted persistence, with network calls injected in the test.
const agentTests=await new Function(stub+combined+String.raw`
return (async()=>{
 const out=[],now=new Date(),day=date(now),clock=c31Clock(now);
 S=init();salt=crypto.getRandomValues(new Uint8Array(16));key=await derive("agent-queue-test-passphrase",salt);c7Expected=null;c7Conflict=false;
 S.tasks.push({id:"task",title:"Review personal goals",date:day,done:false});
 S.logs.push({id:"money",type:"income",date:day,amount:500,note:"Test pay",created:now.toISOString()});
 cx().events.push({id:"event",title:"Test appointment",day,time:"13:30",minutes:30,note:""});
 cz().records.push({id:"career",kind:"Career",title:"Job applications",next:"Update resume",status:"Open"});
 c7().projects.push({id:"project",title:"Compass",due:"",steps:[{title:"Design",done:true},{title:"Test",done:false}]});
 const chief=c31NewJob("chief","once",day,clock),planner=c31NewJob("planner","daily",day,clock),research=c31NewJob("research","once",day,clock,"solar eclipses");
 c31().jobs.push(chief,planner,research);
 await persist();
 out.push(["Agents is a real restorable application screen",c12ResumePage("agents")==="agents"&&c31Panel().includes("Job queue")&&c31Panel().includes("Chief of Staff")&&home().includes('data-page="agents"')]);
 // The Team tab actually contains the role cards.
 c31View="team";out.push(["Agents team tab exposes all seven specialists",Object.values(c31Roles).every(r=>c31Panel().includes(r.name))]);
 out.push(["due queue sorts and honors time and paused state",c31Due([{...chief,enabled:false},planner,{...research,day:c7DayOffset(day,1)}],day,clock).id===planner.id]);
 const priorTasks=JSON.stringify(S.tasks),body=await c31Run(chief.id,now);
 out.push(["Chief delegates to real local specialist reports",body.includes("Review personal goals")&&body.includes("Test appointment")&&body.includes("$500.00")&&body.includes("Update resume")&&body.includes("Recorded wellness review")&&JSON.stringify(S.tasks)===priorTasks]);
 out.push(["one-off agent only completes after report is saved",chief.status==="Completed"&&chief.enabled===false&&c31().runs.some(r=>r.jobId===chief.id)]);
 await c31Run(planner.id,now);
 out.push(["daily agent schedules next occurrence",planner.status==="Scheduled"&&planner.day===c7DayOffset(day,1)&&planner.enabled&&c31().runs.length===2]);
 let seen="",networkCalls=0;
 const fakeLookup=async(q)=>{seen=q;networkCalls++;return {answer:"Public starting point",sources:[{title:"Eclipse",url:"https://example.org/eclipse"}]}};
 await c31Run(research.id,now,fakeLookup);
 out.push(["public lookup uses only approved topic and reports sources",seen==="solar eclipses"&&networkCalls===1&&c31().runs.at(-1).body.includes("https://example.org/eclipse")&&research.status==="Completed"]);
 const envelope=JSON.parse(localStorage.getItem(K)),restored=JSON.parse(D.decode(await crypto.subtle.decrypt({name:"AES-GCM",iv:unb(envelope.iv)},key,unb(envelope.data))));
 out.push(["job schedule and completed results survive encrypted reload",restored.compass.agentTeam.jobs.find(j=>j.id===planner.id).day===c7DayOffset(day,1)&&restored.compass.agentTeam.runs.length===3&&c31Valid(restored)&&czVaultValid(restored)]);
 const fail=c31NewJob("research","daily",day,clock,"cloud formation");c31().jobs.push(fail);
 try{await c31Run(fail.id,now,async()=>{throw Error("simulated failure")})}catch{}
 out.push(["failed research pauses with no fabricated report",c31().jobs.find(j=>j.id===fail.id).status==="Failed"&&!c31().jobs.find(j=>j.id===fail.id).enabled&&c31().runs.length===3]);
 let invalid=false;try{c31NewJob("research","once",day,clock,"my account password")}catch{invalid=true}
 out.push(["private research requests and malformed agent backups rejected",invalid&&!c31Valid({compass:{agentTeam:{jobs:[{...chief,role:"unknown"}],runs:[]}}})]);
 await command("run projects agent");
 out.push(["voice or text command executes a specialist and records the report",page==="agents"&&c31().runs.at(-1).role==="projects"&&c31().runs.at(-1).body.includes("Next: Test")&&S.chat.at(-1).text.includes("completed the local report")]);
 return out;
})();
`)();
for(const [name,passed] of agentTests){assert.ok(passed,name);console.log("PASS",name)}

// Ordered missions and recovery retain only actually completed work.
const missionTests=await new Function(stub+combined+String.raw`
return (async()=>{
 const out=[],day=date(),clock=c31Clock();
 S=init();salt=crypto.getRandomValues(new Uint8Array(16));key=await derive("mission-test-passphrase",salt);c7Expected=null;c7Conflict=false;
 S.tasks.push({id:"m1",title:"Review contracts",date:day,done:false});
 S.logs.push({id:"pay",type:"income",date:day,amount:500,note:"Sample pay"});
 const m=c32Mission("Morning review",["planner","finance","chief"],"",day,clock,true);
 c32().missions.push(m);await persist();
 const seen=[];
 await c32RunMission(m.id,{automatic:true,executor:async(s,v,signal,conn)=>{seen.push(s.kind);return c32Execute(s,v,signal,conn)}});
 out.push(["local mission executes specialists in order and records each completion",seen.join(",")==="planner,finance,chief"&&m.status==="complete"&&m.steps.every(s=>s.body&&s.at)&&c32().audit.length===3]);
 const f=c32Mission("Retry test",["planner","finance"],"",day,clock);c32().missions.push(f);await persist();
 try{await c32RunMission(f.id,{approved:true,executor:async(s)=>{if(s.kind==="finance")throw Error("simulated provider failure");return "Saved planner report"}})}catch{}
 const failed=c32().missions.find(x=>x.id===f.id);
 out.push(["failed mission keeps earlier report and marks unfinished step",failed.status==="failed"&&failed.steps[0].body==="Saved planner report"&&failed.steps[1].status==="failed"]);
 const retried=[];await c32RunMission(f.id,{approved:true,executor:async(s)=>{retried.push(s.kind);return "Recovered finance report"}});
 out.push(["retry resumes only unfinished step",retried.join(",")==="finance"&&c32().missions.find(x=>x.id===f.id).status==="complete"]);
 const v=JSON.parse(localStorage.getItem(K)),reloaded=JSON.parse(D.decode(await crypto.subtle.decrypt({name:"AES-GCM",iv:unb(v.iv)},key,unb(v.data))));
 out.push(["mission reports and receipts survive encrypted reload",czVaultValid(reloaded)&&!JSON.stringify(v).includes("Saved planner report")&&reloaded.compass.agentPlatform.missions[1].steps[0].body==="Saved planner report"]);
 let denied=0;for(const kind of ["research","calendar","reason","inbox"])try{c32Mission("Private automatic",["planner",kind],"solar weather",day,clock,true)}catch{denied++}
 try{c32Mission("Private input",["reason"],"my bank account",day,clock)}catch{denied++}
 out.push(["external automatic steps and sensitive public topics rejected",denied===5]);
 let invalid=0;for(const url of ["http://en.wikipedia.org/wiki/Test","https://en.wikipedia.org/wiki/Special:Search","https://docs.python.org/3/library/os.html?q=secret","https://evil.example/wiki/Test","https://user@en.wikipedia.org/wiki/Test"])try{c32URL(url)}catch{invalid++}
 out.push(["browser allowlist rejects unsafe URL variants",invalid===5&&c32URL("https://docs.python.org/3/library/os.html").includes("/3/library/")]);
 const ready=c32Mission("Due local",["chief"],"",day,clock,true);c32().missions.push(ready);out.push(["automatic queue respects due time and pending state",c32Due(c32().missions,day,clock).id===ready.id]);ready.status="paused";
 const savedTasks=JSON.stringify(S.tasks);c32().proactive.enabled=true;await c32Tick();
 out.push(["proactive review produces local priorities without creating tasks",c32().proactive.day===day&&c32().proactive.items.length>0&&JSON.stringify(S.tasks)===savedTasks]);
 out.push(["external scopes distinguish public jobs from reasoning",c18Scope("/agents/schedule")==="agent-cloud"&&c18Scope("/agents/think")==="agent-reasoning"]);
 c32Tab="missions";out.push(["mission and cloud panels render real saved state",c31Panel().includes("Morning review")&&c31Panel().includes("Read result")&&c32CloudPanel().includes("Not connected")]);
 await command("open missions");out.push(["text and voice mission navigation",page==="agents"&&c32Tab==="missions"]);
 return out;
})();
`)();
for(const [name,passed] of missionTests){assert.ok(passed,name);console.log("PASS",name)}


// Command-center visual shell. Counts come from real local state and templates
// compose validated missions without enabling external or automatic actions.
const cockpitTests=await new Function(stub+combined+String.raw`
return (async()=>{
 const out=[],day=date(),clock=c31Clock();S=init();
 salt=crypto.getRandomValues(new Uint8Array(16));key=await derive("command-center-test-passphrase",salt);c7Expected=null;c7Conflict=false;
 S.tasks.push({id:"past",title:"Unsafe <img onerror=bad>",date:c7DayOffset(day,-1),done:false},{id:"today",title:"Read a book",date:day,done:false},{id:"future",title:"Later",date:c7DayOffset(day,1),done:false});
 const m=c32Mission("Retry",["planner","finance"],"",day,clock);m.status="failed";m.steps[0].status="complete";m.steps[0].body="Planner report";m.steps[0].at=new Date().toISOString();m.steps[1].status="failed";c32().missions.push(m);
 const a=c33Counts();
 out.push(["dashboard counts due, overdue, failed missions and actual reports",a.due===2&&a.overdue===1&&a.failed===1&&a.missions===1&&a.reports===1]);
 const dashboard=home();out.push(["dashboard escapes private titles and preserves direct actions",dashboard.includes("&lt;img onerror=bad&gt;")&&!dashboard.includes("<img onerror=bad>")&&dashboard.includes('data-page="money"')&&dashboard.includes('data-page="agents"')&&dashboard.includes('data-act="task"')&&dashboard.includes('data-c33="missions"')]);
 out.push(["dashboard does not claim a connected backend while offline",dashboard.includes("Local assistant")&&dashboard.includes("Local workers available")&&!dashboard.includes("Private server available")]);
 out.push(["mobile navigation includes chat, agent and planner access",c33NavPrimary.map(n=>n[0]).join(",")==="home,assistant,agents,planner,more"]);
 for(const t of Object.values(c33Templates)){const fresh=c32Mission(t.title,t.roles,"",day,clock);out.push(["validated local template: "+t.title,fresh.steps.every(s=>!c32External.includes(s.kind))&&!fresh.automatic&&fresh.status==="queued"])}
 c32Tab="missions";out.push(["mission templates render without auto-creating workflows",c31Panel().includes("Use template")&&c32().missions.length===1]);
 const dir=more();out.push(["directory groups retain all existing destinations",c15SearchEntries().every(v=>dir.includes(c15EntryButton(v)))]);
 out.push(["chat empty state keeps composer and local shortcuts",assistant().includes('id="chat-input"')&&assistant().includes('data-c33="prompt"')&&assistant().includes('data-c33="missions"')]);
 await persist();const envelope=JSON.parse(localStorage.getItem(K));const restored=JSON.parse(D.decode(await crypto.subtle.decrypt({name:"AES-GCM",iv:unb(envelope.iv)},key,unb(envelope.data))));
 out.push(["same encrypted vault schema remains valid",czVaultValid(restored)&&restored.compass.agentPlatform.missions[0].steps[0].body==="Planner report"]);
 return out;
})();
`)();
for(const [name,passed] of cockpitTests){assert.ok(passed,name);console.log("PASS",name)}
assert.ok(html.includes('href="command-center.css"')&&read("sw.js").includes("'./command-center.css'")&&read("sw.js").includes("'./command-center.js'"),"offline visual assets");

// New v3.0 studio regression coverage.
const studioTests=await new Function(stub+combined+String.raw`
return (async()=>{
 const out=[],day=date(),clock=c31Clock();S=init();salt=crypto.getRandomValues(new Uint8Array(16));key=await derive("studio-test-passphrase",salt);c7Expected=null;c7Conflict=false;
 S.tasks.push({id:"t1",title:"Review contracts",date:day,done:false});
 S.logs.push({id:"income1",type:"income",amount:500,date:day,note:"Sample pay"});
 await persist();await command("Remember my favorite color is gold");await command("Correct my favorite color to blue");await command("What is my favorite color?");
 out.push(["explicit memory correction drives later recall",c34Recall("favorite color")?.value==="blue"&&cx().memories.filter(m=>m.text==="My favorite color is blue").length===1&&c34().corrections.at(-1)?.old==="gold"&&/blue/.test(S.chat.at(-1).text)]);
 const coordinated=c32Mission("Joint review",["planner","finance","coordinator"],"",day,clock,false);c32().missions.push(coordinated);await persist();await c32RunMission(coordinated.id,{approved:true});
 out.push(["coordinator consumes actual completed worker reports",coordinated.status==="complete"&&coordinated.steps.at(-1).body.includes("2 completed worker handoffs")&&coordinated.steps.at(-1).body.includes("Review contracts")]);
 let bad=false;try{c32Mission("Invalid",["coordinator","finance"],"",day,clock)}catch{bad=true}out.push(["reject coordinator before workers",bad]);
 const r=c34Rule("morning","daily",day,clock,true);c34().rules.push(r);const now=Date.now(),scheduled=await c34Change(x=>c34ApplySchedule(x,c32(),r.id,day,clock,now));
 out.push(["recurring mission creates one due job",scheduled.automatic&&r.lastMission===scheduled.id&&r.next===c7DayOffset(day,1)&&c34ScheduleAction(r,c32().missions,day,clock,now)===null]);
 scheduled.status="failed";out.push(["bounded recurrence retry waits before requeue",c34ScheduleAction(r,c32().missions,day,clock,now+60000)===null&&c34ScheduleAction(r,c32().missions,day,clock,now+120000)?.kind==="retry"]);
 await c34Change(x=>c34ApplySchedule(x,c32(),r.id,day,clock,now+120000));out.push(["retry reuses mission and increments attempt",scheduled.status==="queued"&&r.attempts===1]);scheduled.status="failed";r.attempts=2;out.push(["retry stops after two attempts",c34ScheduleAction(r,c32().missions,day,clock,now+300000)===null]);
 const wake=c34WakeText("Hey Compass",true,0,now);
 out.push(["wake word gates finalized foreground recognition",wake.value===""&&c34WakeText("Review my day",true,wake.until,now+1000).value==="Review my day"&&c34WakeText("ambient talking",true,wake.until,now+21000).value===null&&c34WakeText("ordinary command",false,0,now).value==="ordinary command"]);
 const ledger=c34CashRows(S.logs,7,day);out.push(["studio chart uses recorded money",ledger.income===500&&ledger.outflow===0&&ledger.rows.length===7]);
 const draft=c35Draft("business",{title:"Photo studio",brief:"Portraits",price:100,cost:40,fixed:120});let invalid=false;try{c35Draft("json",{title:"Bad",brief:"{no}"})}catch{invalid=true}
 out.push(["creative templates calculate break-even and validate JSON",draft.body.includes("2 units")&&invalid&&c35Draft("json",{title:"Sample",brief:'{"ok":true}'}).body.includes('"ok": true')]);
 const palette=c35Palette(new Uint8ClampedArray([255,0,0,255,255,0,0,255,0,255,0,0]));out.push(["photo analysis derives colors from local visible pixels",palette.average==="#ff0000"&&palette.colors[0].percent===100]);
 c34().drafts.push(draft);await persist();const envelope=JSON.parse(localStorage.getItem(K)),restored=JSON.parse(D.decode(await crypto.subtle.decrypt({name:"AES-GCM",iv:unb(envelope.iv)},key,unb(envelope.data))));
 out.push(["new facts, schedules and drafts survive encrypted reload",czVaultValid(restored)&&restored.compass.studio.facts[0].value==="blue"&&restored.compass.studio.drafts[0].title==="Photo studio"&&!JSON.stringify(envelope).includes("Photo studio")]);
 for(const [id] of c34Tabs){c34Tab=id;out.push(["studio renders "+id,c34Panel().length>100])}
 return out;
})();
`)();
for(const [name,passed] of studioTests){assert.ok(passed,name);console.log("PASS",name)}
assert.ok(html.includes('href="studio.css"')&&read("sw.js").includes("'./studio.css'")&&read("sw.js").includes("'./creative-studio.js'"),"offline studio assets");

// Compass 4.0: verified local decision support, execution and encrypted recovery.
const intelligenceTests=await new Function(stub+combined+String.raw`
return(async()=>{
 const out=[],today=date(),day=c7DayOffset(today,1);S=init();salt=crypto.getRandomValues(new Uint8Array(16));key=await derive("intelligence-test-passphrase",salt);c7Expected=null;c7Conflict=false;
 S.tasks.push({id:"t1",title:"Project edits",date:day,done:false},{id:"t2",title:"File paperwork",date:today,done:false},{id:"t3",title:"Long appointment",date:day,done:false},{id:"t4",title:"Future task",date:c7DayOffset(day,1),done:false});
 S.goals.push({id:"g1",title:"Deliver project",target:5,progress:1,date:day});
 cx().events.push({id:"e1",title:"Existing meeting",day,time:"09:30",minutes:60,note:""});
 const x=c36();x.meta.push({id:"t1",priority:3,minutes:30,goal:"g1"},{id:"t2",priority:3,minutes:30,goal:""},{id:"t3",priority:2,minutes:240,goal:""});
 const rank=c36Rank(S.tasks,S.goals,x.meta,today);
 out.push(["private reasoning ranks by due date, explicit priority and goal",rank[0].id==="t2"&&rank.find(r=>r.id==="t1").goal==="Deliver project"&&rank.find(r=>r.id==="t4").estimated]);
 const p=c36Plan(S,x,day,"09:00","11:00");out.push(["focus plan avoids existing calendar events and excludes future tasks",p.slots.length===2&&p.slots[0].time==="09:00"&&p.slots[1].time==="10:30"&&p.unplaced.some(t=>t.id==="t3")&&!p.unplaced.some(t=>t.id==="t4")]);
 const original=JSON.stringify(cx().events);out.push(["planning does not mutate calendar before approval",cx().events.length===1&&JSON.stringify(cx().events)===original]);
 cx().events.push({id:"e2",title:"New conflict",day,time:"09:00",minutes:30,note:""});let stale=false;try{c36CommitPlan(S,p,x)}catch{stale=true}cx().events.pop();
 out.push(["approval rejects stale calendar preview",stale&&cx().events.length===1]);
 await persist();const count=await c36Change(a=>c36CommitPlan(S,p,a));
 out.push(["approved calendar blocks are real and subsequent plans don't repeat tasks",count===2&&cx().events.length===3&&c36Plan(S,x,day,"09:00","11:00").slots.length===0]);
 await command("brief me");out.push(["local briefing uses recorded tasks and goals",S.chat.at(-1).text.includes("File paperwork")&&S.chat.at(-1).text.includes("Deliver project")]);
 await c36Change(a=>a.lessons.push({id:"lesson1",topic:"Focus schedule",text:"Work in thirty-minute blocks",day:today}));await command("recall about focus schedule");
 out.push(["explicit lesson is retrieved by local command",S.chat.at(-1).text.includes("thirty-minute blocks")&&c36Recall("nonexistent",S,c36()).length===0]);
 const rule=c36Rule("Review invoices","daily",today,"00:00");await c36Change(a=>a.rules.push(rule));const r=await c36Change(a=>c36RunRule(a,S.tasks,rule.id,today,c31Clock()));
 out.push(["approved autopilot creates one actual task and receipt",r.result==="created"&&S.tasks.some(t=>t.id===r.task)&&c36().receipts.at(-1).rule===rule.id&&c36RunRule(c36(),S.tasks,rule.id,today,c31Clock())===null]);
 const other=c36Rule("Review invoices","weekly",today,"00:00");await c36Change(a=>a.rules.push(other));const dup=await c36Change(a=>c36RunRule(a,S.tasks,other.id,today,c31Clock()));
 out.push(["autopilot skips duplicate task and records why",dup.result==="duplicate"&&S.tasks.filter(t=>t.title==="Review invoices").length===1]);
 const src=(url,title,snippet)=>({url,title,snippet,provider:"Test"}),a={sources:[src("https://a.example/one","First","old"),src("https://b.example/two","Old","")]},b={sources:[src("https://a.example/one","First","new"),src("https://a.example/three","New",""),src("javascript:bad","Unsafe","")]};const diff=c36Diff(a,b);
 out.push(["research comparison detects new, absent and changed safe source URLs",diff.added.length===1&&diff.missing.length===1&&diff.changed.length===1&&diff.retained.length===1]);
 const scenario=c36CashScenario([{id:"b1",title:"Bill",date:today,amount:40.15,paid:false},{id:"b2",title:"Paid",date:day,amount:100,paid:true},{id:"b3",title:"Future",date:c7DayOffset(day,1),amount:200,paid:false}],today,day,100,50,25.10,20);
 out.push(["cash scenario includes only unpaid due bills and uses cents",scenario.obligations===40.15&&scenario.closing===84.75&&scenario.afterReserve===64.75]);
 out.push(["device-only voice selection refuses nonlocal fallback",!c36CanSpeak([{lang:"en-US",localService:false}],true)&&c36CanSpeak([{lang:"en-US",localService:true}],true)&&c36P95([1,2,3,4,5])===5]);
 await persist();const raw=localStorage.getItem(K),envelope=JSON.parse(raw),restored=JSON.parse(D.decode(await crypto.subtle.decrypt({name:"AES-GCM",iv:unb(envelope.iv)},key,unb(envelope.data))));
 out.push(["new data survives encrypted save and schema validation",czVaultValid(restored)&&restored.compass.intelligence4.lessons[0].text.includes("thirty-minute")&&restored.compass.intelligence4.receipts.length===2&&!raw.includes("Review invoices")]);
 const damaged=structuredClone(restored);damaged.compass.intelligence4.rules[0].repeat="hourly";out.push(["corrupted automation backup refuses invalid recurrence",!czVaultValid(damaged)]);
 localStorage.setItem(c7BackupKey,JSON.stringify({day:today,raw}));const audit=await c36Verify();out.push(["authenticated readback verifies saved vault and checkpoint",audit.tasks===S.tasks.length&&audit.events===3&&audit.checkpoint==="Decrypted and validated"&&!!c36().lastVerification]);
 for(const [id] of c36Sections){c36Tab=id;out.push(["intelligence renders "+id,c36Panel().length>100])}
 return out;
})();
`)();
for(const [name,passed] of intelligenceTests){assert.ok(passed,name);console.log("PASS",name)}
assert.ok(read("sw.js").includes("'./intelligence-center.js'")&&read("sw.js").includes("c.match(e.request)"),"versioned offline shell");

// Compass 5.0 local model boundary, goal approval, practice and project audits.
const nextTests=await new Function(stub+combined+String.raw`
return(async()=>{
 const out=[],today=date(),deadline=c7DayOffset(today,14);S=init();salt=crypto.getRandomValues(new Uint8Array(16));key=await derive("next-intelligence-test",salt);c7Expected=null;c7Conflict=false;
 S.goals.push({id:"next-goal",title:"Finish portfolio",target:10,progress:2,date:deadline});
 cx().memories.push({id:"note-photo",title:"Photography",text:"Review portrait lighting",day:today},{id:"note-finance",title:"Budget",text:"Track expenses",day:today});
 const search=c37ExpandedRecall("camera",c37Records());
 out.push(["offline related memory expands explicit terms without calling a model",search[0]?.id==="memory:note-photo"&&search[0].related>0&&search[0].exact===0&&!search.some(r=>r.id==="memory:note-finance")]);
 await command("find related memory camera");out.push(["local command returns recorded source note",S.chat.at(-1).text.includes("Review portrait lighting")]);
 const g=S.goals[0],p=c37GoalPlan(g,today,deadline,2);out.push(["goal checkpoints derive actual remaining units and dates",p.items.length===2&&p.items[0].value===6&&p.items[1].value===10&&p.items[1].date===deadline&&S.tasks.length===0]);
 await persist();const n=await c37Change(()=>c37ApproveGoal(S,p));const dup=await c37Change(()=>c37ApproveGoal(S,p));out.push(["goal approval creates local tasks once without inventing progress",n===2&&dup===0&&S.tasks.length===2&&g.progress===2]);
 g.progress=3;let stale=false;try{c37ApproveGoal(S,p)}catch{stale=true}out.push(["changed goal rejects stale checkpoint proposal",stale]);g.progress=2;
 const card=c37Card("Camera exposure factor?","Shutter speed",today);await c37Change(x=>x.cards.push(card));await c37Change(x=>c37Practice(x.cards[0],true,today));let repeat=false;try{c37Practice(card,true,today)}catch{repeat=true}
 out.push(["practice interval changes only after explicit self-assessment",card.attempts===1&&card.remembered===1&&card.due===c7DayOffset(today,3)&&repeat]); 
 const quote=c37Quote(2,100.25,19.5,10);out.push(["photo quote arithmetic stays in integer cents",quote.labor===20050&&quote.expenses===1950&&quote.markup===2200&&quote.total===24200]);
 const project={id:"shoot-demo",title:"Portfolio shoot",day:today,hours:2,rate:10025,expenses:1950,markup:1000,shots:[{id:"shot1",title:"Wide portrait",done:false},{id:"shot2",title:"Detail",done:true}]};await c37Change(x=>x.projects.push(project));
 out.push(["shoot project exports actual recorded labels and estimate",c37ProjectExport(project).includes("$242.00")&&c37ProjectExport(project).includes("[x] Detail")]);
 const rawDoc="Heading\nThe subject uses a softbox and a white reflector.\nEnd.";
 out.push(["local document passage lookup uses copied text",c37DocMatches(rawDoc,"softbox")[0]?.excerpt.includes("softbox")&&!c37DocMatches(rawDoc,"unmatched").length]);
 const claim={id:"claim1",claim:"Example claim",day:today,evidence:[{title:"Public A",url:"https://a.example/page",quote:"Reviewed statement",verdict:"Supports"},{title:"Public B",url:"https://b.example/page",quote:"Contrasting statement",verdict:"Contradicts"}]};await c37Change(x=>x.claims.push(claim));const ev=c37EvidenceSummary(claim.evidence);
 out.push(["claim worksheet counts only explicit assessments",ev.supports===1&&ev.contradicts===1&&ev.domains===2]);
 let order=false;try{c32Mission("Invalid review",["planner","reviewer","coordinator"],"",today,"00:00",false)}catch{order=true}
 const m=c32Mission("Reviewed handoffs",["planner","finance","projects","reviewer","coordinator"],"",today,"00:00",false);await c37Change(()=>c32().missions.push(m));await c32RunMission(m.id,{approved:true});out.push(["reviewer requires two or more completed workers and coordinator consumes review",order&&m.status==="complete"&&m.steps[3].body.includes("Reviewer read 3 completed worker reports")&&m.steps[4].body.includes("4 completed worker handoffs")]);
 const local=structuredClone(S),remote=structuredClone(S);remote.tasks[0].title="Different title";remote.tasks.pop();remote.tasks.push({id:"cloud-task",title:"Other device",date:today,done:false});const diff=c37VaultDiff(local,remote).find(r=>r.name==="Tasks");
 out.push(["read-only sync comparison detects conflicting and both-side records",diff.localOnly===1&&diff.remoteOnly===1&&diff.changed===1&&S.tasks.length===2]);
 c8Conn={url:"https://private.example",token:"synthetic"};c8Flags={privateModel:true,privateEmbeddings:true,privateVision:true};const refs=[{id:"R1",title:"Reviewed",text:"Approved excerpt",kind:"Saved memory"}];
 let exact=false;const reply=await c37Ask("chat","Question",refs,null,async(path,body)=>{exact=path==="/model/chat"&&body.confirm==="ANALYZE SELECTED DATA LOCALLY"&&body.refs.length===1&&JSON.stringify(body.refs[0])===JSON.stringify({id:"R1",title:"Reviewed",text:"Approved excerpt"})&&!JSON.stringify(body).includes("Review portrait lighting");return {answer:"Model response based on R1"}});
 out.push(["model adapter sends only explicitly selected excerpt and returns read-only response",exact&&reply.answer.includes("R1")&&S.tasks.length===2]);
 const semantic=await c37Ask("semantic","Question",refs,null,async()=>({matches:[{id:"R1",score:.85}]}));out.push(["actual model similarity response remains linked to reviewed record",semantic.matches[0].score===.85&&semantic.refs[0].text==="Approved excerpt"]);
 c18().permissions["private-model"]=false;let blocked=false;try{await c37Ask("chat","Question",refs,null,async()=>{throw Error("should not call")})}catch{blocked=true}out.push(["private model permission blocks requests",blocked&&!c37ModelAvailable("chat")&&c18Scope("/model/vision")==="private-model"]);c18().permissions["private-model"]=true;
 c8Conn=null;c8Flags=null;await persist();const raw=localStorage.getItem(K),envelope=JSON.parse(raw),restored=JSON.parse(D.decode(await crypto.subtle.decrypt({name:"AES-GCM",iv:unb(envelope.iv)},key,unb(envelope.data))));
 out.push(["projects practice and claims survive encrypted reload",czVaultValid(restored)&&restored.compass.next5.projects[0].shots[1].done&&restored.compass.next5.cards[0].attempts===1&&restored.compass.next5.claims[0].evidence.length===2&&!raw.includes("Portfolio shoot")]);
 const invalid=structuredClone(restored);invalid.compass.next5.projects[0].shots.push(invalid.compass.next5.projects[0].shots[0]);out.push(["duplicate shot IDs reject corrupted recovery state",!czVaultValid(invalid)]);
 const unsafe=structuredClone(restored);unsafe.compass.next5.claims[0].evidence[0].url="javascript:alert(1)";out.push(["unsafe source links reject corrupted recovery state",!czVaultValid(unsafe)]);
 for(const [id] of c36Sections){c36Tab=id;out.push(["5.0 intelligence renders "+id,c36Panel().length>100])}
 return out;
})();
`)();
for(const [name,passed] of nextTests){assert.ok(passed,name);console.log("PASS",name)}
assert.ok(read("sw.js").includes("'./next-intelligence.js'"),"5.0 offline asset");
const balanceTests=new Function(stub+combined+String.raw`
const r={day:"2026-12-21",liquid:150000,assets:30000,liabilities:200000,reserve:120000,essentials:80000,target:250000,contribution:30000};
const periods=spendingPeriods([{date:r.day,type:"expense",amount:0.1},{date:"2026-12-15",type:"vehicle",amount:0.2},{date:"2026-12-14",type:"income",amount:55},{date:"2026-12-22",type:"travel",amount:99}],r.day,7);
return [balanceSummary(r),validBalance({...r,reserve:160000}),periods,balanceSummary({...r,contribution:0}).months];
`)();
assert.deepEqual(balanceTests,[{net:-20000,gap:130000,months:5,coverage:1.5},false,[{spent:30,income:0,count:2},{spent:0,income:5500,count:1}],null]);
console.log("PASS cent rounding, negative net worth, reserve bounds, savings forecasts and date boundaries");

const iosWorkflow=read(".github/workflows/compass-ios-device.yml");
assert.match(iosWorkflow,/CODE_SIGNING_ALLOWED=NO/);
assert.match(iosWorkflow,/Compass-unsigned\.ipa/);
assert.match(iosWorkflow,/Validate unsigned iPhone IPA/);
assert.match(iosWorkflow,/PlugIns\/CompassWidget\.appex/);
assert.match(iosWorkflow,/retention-days: 7/);
assert.doesNotMatch(iosWorkflow,/APPLE_ID_PASSWORD|APP_STORE_CONNECT_API_KEY|PROVISIONING_PROFILE/);
const cachedAssets=read("sw.js");
for(const match of html.matchAll(/<script[^>]+src=["']([^"']+)/g)){
 const asset=match[1];
 if(/^https?:/.test(asset))continue;
 assert.ok(cachedAssets.includes("'./"+asset+"'"),"service worker caches "+asset);
}
for(const asset of ["./manifest.webmanifest","./command-center.css","./studio.css","./icon-192.png","./icon-512.png"]){
 assert.ok(cachedAssets.includes("'"+asset+"'"),"service worker caches "+asset);
}
console.log("PASS iPhone package validation workflow and complete offline shell asset coverage");


// AI reliability: backup is opt-in, free-only, question-only and never used for research or stale sessions.
const executiveSource=read("executive.js");
assert.match(executiveSource,/const c20PrimaryAsk=c8Ask/);
assert.match(executiveSource,/c8Ask=async function\(question,web=false\)/);
assert.match(executiveSource,/web\|\|!state\|\|S!==state\|\|!connection\|\|connection!==c8Conn\|\|document\.hidden/);
assert.match(executiveSource,/primaryError\?\.name==="AbortError"/);
assert.match(executiveSource,/!c8Flags\?\.freeBackup/);
assert.match(executiveSource,/const backup=await c20AskBackup\(String\(question\)\)/);
assert.match(executiveSource,/confirm:"SEND QUESTION TO FREE BACKUP"/);
console.log("PASS primary AI failure recovery requires approval and sends only the current question to free backup");


// Long-term memory retrieval: run inside the app's isolated browser harness.
const memoryResults=new Function(stub+combined+String.raw`
 const a=c30MemorySearch([
  {id:"old",title:"Work routine",text:"I work in the mornings",day:"2024-01-01"},
  {id:"recent",title:"Work schedule",text:"My current work schedule starts early mornings",day:date()},
  {id:"other",title:"Weekend plans",text:"I enjoy quiet weekends",day:date()}
 ],"working morning schedule");
 const b=c30MemorySearch([
  {id:"a",title:"Preference",text:"My preferred training style is boxing",day:date()},
  {id:"b",title:"Training",text:"I prefer running and strength training",day:date()}
 ],"preferred training style");
 return [a,b];
`)();
assert.equal(memoryResults[0][0]?.r.id,"recent","memory search ranks current context and related word forms");
assert.equal(memoryResults[1][0]?.r.id,"a","memory search prioritizes exact phrase matches");
console.log("PASS long-term memory ranking and contextual retrieval");

const readinessSource=read("release-readiness.js");
assert.match(readinessSource,/15 workstreams/);
assert.match(readinessSource,/never sends vault contents/);
const readiness=new Function(stub+combined+readinessSource+String.raw`
 S=init();key={};c8Flags=null;c8Conn=null;
 return window.c40Assess({ai:false,voice:false,memory:true,background:false,productivity:true,finance:false,wellness:false,coaching:true,communication:false,creative:true,coding:false,cloud:false,ios:false,ui:true,security:false});
`)();
assert.equal(readiness.length,15,"readiness report covers all 15 workstreams");
assert.equal(readiness[2].status,"Encrypted local memory available");
assert.ok(readiness.every(row=>typeof row.name==="string"&&typeof row.status==="string"));
console.log("PASS 15-workstream privacy-preserving readiness diagnostics");

