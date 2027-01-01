import test from "node:test";
import assert from "node:assert/strict";
import {spawn} from "node:child_process";
import {once} from "node:events";
import {mkdtempSync,rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {randomBytes} from "node:crypto";
import net from "node:net";
async function freePort(){const n=net.createServer();await new Promise((resolve,reject)=>{n.once("error",reject);n.listen(0,"127.0.0.1",resolve)});const p=n.address().port;await new Promise(resolve=>n.close(resolve));return p}
test("real HTTP server: owner auth, CORS, disabled providers, SQLite revisions",async()=>{
 const dir=mkdtempSync(join(tmpdir(),"compass-http-")),port=await freePort(),token=randomBytes(32).toString("hex"),origin="https://test.example.com";
 const env={PATH:process.env.PATH,HOME:dir,OWNER_TOKEN:token,STATE_KEY_HEX:randomBytes(32).toString("hex"),STATE_FILE:join(dir,"state.enc"),CLOUD_DB_FILE:join(dir,"vault.sqlite"),ENABLE_CLOUD_SYNC:"true",APP_ORIGIN:origin,HOST:"127.0.0.1",PORT:String(port)};
 const child=spawn(process.execPath,["server.mjs"],{cwd:new URL(".",import.meta.url),env,stdio:["ignore","pipe","pipe"]});let stderr="";child.stderr.on("data",x=>stderr+=x);
 const url="http://127.0.0.1:"+port;const req=(path,body={},headers={})=>fetch(url+path,{method:"POST",headers:{Authorization:"Bearer "+token,"Content-Type":"application/json",Origin:origin,...headers},body:JSON.stringify(body)});
 try{
 let ready=false;for(let i=0;i<80;i++){try{if((await fetch(url+"/health")).ok){ready=true;break}}catch{}if(child.exitCode!==null)break;await new Promise(r=>setTimeout(r,100))}
 assert.ok(ready,stderr.slice(0,2000));
 assert.equal((await req("/status",{}, {Authorization:"Bearer wrong"})).status,401);
 assert.equal((await req("/status",{}, {Origin:"https://untrusted.example"})).status,403);
 assert.equal((await req("/status",{}, {"Content-Type":"text/plain"})).status,415);
 const status=await (await req("/status")).json();assert.equal(status.cloud,true);for(const k of ["chat","voice","research","bank","credit","push","calendar"])assert.equal(status[k],false,k);
 assert.equal((await req("/voice/local",{}, {Authorization:"Bearer wrong"})).status,401);
 const unavailable=await req("/voice/local",{text:"private test phrase"});
 assert.equal(unavailable.status,503);
 assert.equal(unavailable.headers.get("cache-control"),"no-store");
 assert.ok(!(await unavailable.text()).includes("private test phrase"));
 assert.equal((await req("/chat",{question:"test"})).status,503);
 const first=await (await req("/vault/read")).json();assert.equal(first.revision,0);
 const envelope={v:1,iv:randomBytes(12).toString("base64"),data:randomBytes(32).toString("base64")};
 const written=await req("/vault/write",{expected:0,envelope});assert.equal(written.status,200);assert.equal((await written.json()).revision,1);
 assert.equal((await req("/vault/write",{expected:0,envelope})).status,409);
 const remote=await (await req("/vault/read")).json();assert.deepEqual(remote.envelope,envelope);
 }finally{if(child.exitCode===null){child.kill();await once(child,"exit")}rmSync(dir,{recursive:true,force:true})}
});

test("encrypted agent queue survives an actual process restart, respects approval and remains cancelled on replay", {timeout:15000},async()=>{
 const dir=mkdtempSync(join(tmpdir(),"compass-jobs-"));
 const key=randomBytes(32).toString("hex"),token=randomBytes(32).toString("hex"),origin="https://test.example.com";
 const job={kind:"search",requestId:"restore-1",input:"Lunar eclipse",repeat:"once",confirm:"SCHEDULE PUBLIC AGENT",due:new Date(Date.now()+3600000).toISOString()};
 let id,researchID;
 try{
  for(let run=0;run<2;run++){
   const port=await freePort(),url="http://127.0.0.1:"+port;
   const env={PATH:process.env.PATH,HOME:dir,OWNER_TOKEN:token,STATE_KEY_HEX:key,STATE_FILE:join(dir,"state.enc"),APP_ORIGIN:origin,HOST:"127.0.0.1",PORT:String(port),ENABLE_PUBLIC_RESEARCH:"true",ENABLE_BACKGROUND_RESEARCH:"true",ENABLE_AGENT_JOBS:"true"};
   const child=spawn(process.execPath,["server.mjs"],{cwd:new URL(".",import.meta.url),env,stdio:["ignore","pipe","pipe"]});
   const post=(path,body={},service="agents")=>fetch(url+"/"+service+"/"+path,{method:"POST",headers:{Authorization:"Bearer "+token,"Content-Type":"application/json",Origin:origin},body:JSON.stringify(body)});
   try{
    await once(child.stdout,"data",{signal:AbortSignal.timeout(5000)});
    const research=(path,body)=>post(path,body,"research");
    const request={question:"Lunar phases",requestId:"restore-1",repeat:"once",due:job.due,confirm:"SCHEDULE PUBLIC TOPIC"};
    const receipt=await (await research("schedule",request)).json();
    assert.ok(receipt.id);
    if(!run){
     researchID=receipt.id;
     assert.equal((await research("cancel",{id:researchID,confirm:"CANCEL PUBLIC SCHEDULE"})).status,200);
     const jobs=await Promise.all([post("schedule",job),post("schedule",job)]);
     const [a,b]=await Promise.all(jobs.map(response=>response.json()));
     assert.ok(a.id);
     id=a.id;
     assert.equal(b.id,id);
     assert.equal((await post("cancel",{id})).status,403);
     assert.equal((await post("cancel",{id,confirm:"CANCEL PUBLIC AGENT",expectedStatus:"running",expectedDue:a.due})).status,409);
     assert.equal((await post("cancel",{id,confirm:"CANCEL PUBLIC AGENT"})).status,200);
    }else{
     assert.equal(receipt.id,researchID);
     assert.equal(receipt.status,"cancelled");
     const listed=await (await research("jobs")).json();
     assert.equal(listed.jobs.length,1);
     assert.equal(listed.jobs[0].requestId,undefined);
     const restored=await (await post("schedule",job)).json();
     assert.equal(restored.id,id);
     assert.equal(restored.status,"cancelled");
     assert.equal((await post("schedule",{...job,input:"Updated topic"})).status,409);
     assert.equal((await post("retry",{id,confirm:"RETRY PUBLIC AGENT"})).status,409);
     const state=await (await post("jobs")).json();
     assert.deepEqual(state.jobs,[restored]);
    }
   }finally{
    if(child.exitCode===null){const exit=once(child,"exit");child.kill();await exit}
   }
  }
 }finally{rmSync(dir,{recursive:true,force:true})}
});

test("real worker dispatch with an isolated provider stub aborts a cancelled read and commits the next report", {timeout:15000},async()=>{
 // Only the test child has a fast scheduler clock and a stub provider. No
 // network request is allowed out of it and production has no test hooks.
 const shim=`
  const interval=globalThis.setInterval;
  globalThis.setInterval=(task,ms,...args)=>interval(task,ms===60000?50:ms,...args);
  globalThis.fetch=async(url,opts)=>{
   if(!String(url).startsWith("https://en.wikipedia.org/w/rest.php/v1/search/page?"))throw Error("Unexpected URL");
   if(new URL(url).searchParams.get("q")==="First topic"){
    return new Promise((_,reject)=>{
     opts.signal.addEventListener("abort",()=>{process.send("cancelled");reject(opts.signal.reason)},{once:true});
     process.send("reading");
    });
   }
   return Response.json({pages:[{title:"Second result",key:"Second_result",excerpt:"Synthetic test excerpt"}]});
  };`;
 const port=await freePort(),dir=mkdtempSync(join(tmpdir(),"compass-worker-"));
 const token=randomBytes(32).toString("hex"),origin="https://test.example.com";
 const env={PATH:process.env.PATH,HOME:dir,OWNER_TOKEN:token,STATE_KEY_HEX:randomBytes(32).toString("hex"),STATE_FILE:join(dir,"state.enc"),APP_ORIGIN:origin,HOST:"127.0.0.1",PORT:String(port),ENABLE_PUBLIC_RESEARCH:"true",ENABLE_AGENT_JOBS:"true"};
 const child=spawn(process.execPath,["--import","data:text/javascript;base64,"+Buffer.from(shim).toString("base64"),"server.mjs"],{cwd:new URL(".",import.meta.url),env,stdio:["ignore","pipe","pipe","ipc"]});
 const post=async(path,body={},expected=200)=>{
  const response=await fetch("http://127.0.0.1:"+port+"/agents/"+path,{method:"POST",headers:{Authorization:"Bearer "+token,"Content-Type":"application/json",Origin:origin},body:JSON.stringify(body)});
  assert.equal(response.status,expected);
  return response.json();
 };
 const event=()=>once(child,"message",{signal:AbortSignal.timeout(4000)}).then(([value])=>value);
 try{
  await once(child.stdout,"data",{signal:AbortSignal.timeout(4000)});
  const job={kind:"search",requestId:"halt",input:"First topic",repeat:"once",confirm:"SCHEDULE PUBLIC AGENT",due:new Date().toISOString()};
  const started=event(),first=await post("schedule",job);
  assert.equal(await started,"reading");
  assert.equal((await post("jobs")).jobs[0].status,"running");
  const stopped=event();
  await post("cancel",{id:first.id,confirm:"CANCEL PUBLIC AGENT"});
  assert.equal(await stopped,"cancelled");
  const next=await post("schedule",{...job,input:"Second topic",requestId:"resume"});
  let jobs;
  for(let i=0;i<60;i++){
   jobs=(await post("jobs")).jobs;
   if(jobs.some(j=>j.status==="complete"))break;
   await new Promise(resolve=>setTimeout(resolve,50));
  }
  const aborted=jobs.find(j=>j.id===first.id),complete=jobs.find(j=>j.id===next.id);
  assert.equal(aborted.status,"cancelled");
  assert.deepEqual(aborted.runs,[]);
  assert.equal(complete.status,"complete");
  assert.equal(complete.runs.length,1);
  assert.equal(complete.runs[0].sources[0].title,"Second result");
  await post("remove",{id:first.id,confirm:"REMOVE PUBLIC AGENT"});
  await post("schedule",job,409);
  assert.deepEqual((await post("jobs")).jobs.map(j=>j.id),[next.id]);
 }finally{
  if(child.exitCode===null){const exit=once(child,"exit");child.kill();await exit}
  rmSync(dir,{recursive:true,force:true});
 }
});

test("stub local denial never reaches the backup, incomplete replies fail and disconnect cancels inference", {timeout:15000},async()=>{
 const shim=`
  globalThis.fetch=async(url,opts)=>{
   if(!String(url).startsWith("http://127.0.0.1:11434/")){
    process.send("unexpected backup");
    throw Error("No external requests");
   }
   const text=JSON.parse(opts.body).messages.at(-1).content;
   if(text.includes("Denied topic"))return new Response("",{status:403});
   if(text.includes("Incomplete"))return Response.json({done:false,message:{content:"Partial"}});
   return new Promise((_,reject)=>{
    opts.signal.addEventListener("abort",()=>{process.send("cancelled");reject(opts.signal.reason)},{once:true});
    process.send("running");
   });
  };`;
 const port=await freePort(),dir=mkdtempSync(join(tmpdir(),"compass-reasoning-"));
 const token=randomBytes(32).toString("hex"),origin="https://test.example.com";
 const env={PATH:process.env.PATH,HOME:dir,OWNER_TOKEN:token,STATE_KEY_HEX:randomBytes(32).toString("hex"),STATE_FILE:join(dir,"state.enc"),APP_ORIGIN:origin,HOST:"127.0.0.1",PORT:String(port),ENABLE_LOCAL_AI:"true",OLLAMA_MODEL:"test",ENABLE_AGENT_FREE_FALLBACK:"true",ENABLE_FREE_BACKUP:"true",OPENROUTER_API_KEY:"fixture"};
 const child=spawn(process.execPath,["--import","data:text/javascript;base64,"+Buffer.from(shim).toString("base64"),"server.mjs"],{cwd:new URL(".",import.meta.url),env,stdio:["ignore","pipe","pipe","ipc"]});
 const post=(path,body,signal)=>fetch("http://127.0.0.1:"+port+path,{method:"POST",headers:{Authorization:"Bearer "+token,"Content-Type":"application/json",Origin:origin},body:JSON.stringify(body),signal});
 const events=[];
 child.on("message",m=>events.push(m));
 try{
  await once(child.stdout,"data",{signal:AbortSignal.timeout(4000)});
  const job={topic:"Denied topic",confirm:"ANALYZE PUBLIC TOPIC",allowFallback:true};
  const denied=await post("/agents/think",job);
  assert.equal(denied.status,502);
  assert.equal((await denied.json()).providerStatus,403);
  assert.equal((await post("/chat",{question:"Incomplete"})).status,502);
  const c=new AbortController(),started=once(child,"message",{signal:AbortSignal.timeout(4000)});
  const result=post("/agents/think",{...job,topic:"Stalled topic"},c.signal);
  assert.equal((await started)[0],"running");
  const stopped=once(child,"message",{signal:AbortSignal.timeout(4000)});
  c.abort();
  await assert.rejects(result,{name:"AbortError"});
  assert.equal((await stopped)[0],"cancelled");
  assert.deepEqual(events,["running","cancelled"]);
 }finally{
  if(child.exitCode===null){const exit=once(child,"exit");child.kill();await exit}
  rmSync(dir,{recursive:true,force:true});
 }
});

test("removed research and agent requests remain retired through encrypted server restart",async()=>{
 const dir=mkdtempSync(join(tmpdir(),"compass-restart-")),port=await freePort();
 const token=randomBytes(32).toString("hex"),origin="https://test.example.com";
 const env={PATH:process.env.PATH,HOME:dir,OWNER_TOKEN:token,STATE_KEY_HEX:randomBytes(32).toString("hex"),
  STATE_FILE:join(dir,"state.enc"),APP_ORIGIN:origin,HOST:"127.0.0.1",PORT:String(port),
  ENABLE_PUBLIC_RESEARCH:"true",ENABLE_BACKGROUND_RESEARCH:"true",ENABLE_AGENT_JOBS:"true"};
 let child;
 async function start(){
  child=spawn(process.execPath,["server.mjs"],{cwd:new URL(".",import.meta.url),env,stdio:["ignore","pipe","pipe"]});
  await once(child.stdout,"data",{signal:AbortSignal.timeout(7000)});
 }
 async function stop(){
  if(child && child.exitCode===null && child.signalCode===null){
   const done=once(child,"exit");
   child.kill();
   await done;
  }
 }
 const send=async(route,body,status=200)=>{
  const response=await fetch("http://127.0.0.1:"+port+route,{method:"POST",signal:AbortSignal.timeout(5000),
   headers:{Authorization:"Bearer "+token,"Content-Type":"application/json",Origin:origin},body:JSON.stringify(body)});
  assert.equal(response.status,status,route);
  return response.json();
 };
 // Future due time means no research or provider requests run during the test.
 const common={requestId:"same-id-in-each-scope",due:new Date(Date.now()+86400000).toISOString(),repeat:"once"};
 const cases=[
  ["/agents","PUBLIC AGENT",{...common,confirm:"SCHEDULE PUBLIC AGENT",kind:"search",input:"Test fixture"}],
  ["/research","PUBLIC SCHEDULE",{...common,confirm:"SCHEDULE PUBLIC TOPIC",question:"Test fixture"}]
 ];
 try{
  await start();
  for(const [base,scope,body] of cases){
   const job=await send(base+"/schedule",body);
   assert.equal((await send(base+"/schedule",body)).id,job.id);
   await send(base+"/cancel",{id:job.id,confirm:"CANCEL "+scope});
   await send(base+"/remove",{id:job.id,confirm:"REMOVE "+scope});
  }
  await stop();
  await start();
  for(const [base,,body] of cases){
   await send(base+"/schedule",body,409);
   assert.deepEqual((await send(base+"/jobs",{})).jobs,[]);
   const replacement=await send(base+"/schedule",{...body,requestId:"approved-replacement"});
   assert.ok(replacement.id);
  }
 }finally{
  await stop();
  rmSync(dir,{recursive:true,force:true});
 }
});
