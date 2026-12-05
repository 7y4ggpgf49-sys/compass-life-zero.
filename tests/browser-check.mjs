import assert from "node:assert/strict";
import {readFileSync} from "node:fs";
import {join} from "node:path";
const root=new URL("../",import.meta.url);
const read=p=>readFileSync(new URL(p,root),"utf8");
const html=read("index.html"),body=html.match(/<script>([\s\S]*?)<\/script>/)[1],scripts=["integrations.js","connectivity.js","cloud-sync.js","intelligence.js","world.js"];
for(const p of scripts)assert.ok(html.includes('src="'+p+'"'),p);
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
return out;`)();
for(const [name,passed,error] of results){assert.ok(passed,name+": "+(error||"failed"));console.log("PASS",name)}
console.log(results.length+" simulated checks passed");
