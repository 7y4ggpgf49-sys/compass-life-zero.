import {apnsReady,validDevice,sendApple} from './apple-push.mjs';
import test from 'node:test';
import assert from 'node:assert/strict';
test('Apple push requires explicit configuration, a Compass topic and a valid token',async()=>{
 const env={ENABLE_APNS:"true",APNS_TEAM_ID:"0123456789",APNS_KEY_ID:"ABCDEF0123",APNS_PRIVATE_KEY:"fixture",APNS_BUNDLE_ID:"com.compasslifezero.personal"};
 assert.equal(apnsReady(env),true);
 assert.equal(apnsReady({...env,APNS_BUNDLE_ID:"wrong"}),false);
 assert.equal(validDevice("ab".repeat(32)),true);
 assert.equal(validDevice("../devices"),false);
 await assert.rejects(sendApple({},"ab".repeat(32)));
 await assert.rejects(sendApple(env,"bad"));
});

import {fileURLToPath} from "node:url";
import {spawn} from "node:child_process";
import {createServer} from "node:net";
import {mkdtemp,rm} from "node:fs/promises";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {once} from "node:events";
const origin="https://compass.example";
const token="synthetic-test-token-012345678901234567890123456789";
test("Apple scheduling validates the caller, deduplicates and cancels jobs without publishing the token", {timeout:20000},async t=>{
 const dir=await mkdtemp(join(tmpdir(),"compass-test-")),reservation=createServer();
 reservation.listen(0,"127.0.0.1");await once(reservation,"listening");const port=reservation.address().port;
 await new Promise((resolve,reject)=>reservation.close(e=>e?reject(e):resolve()));
 const child=spawn(process.execPath,[fileURLToPath(new URL("./server.mjs",import.meta.url))],{env:{PATH:process.env.PATH,HOME:dir,HOST:"127.0.0.1",PORT:String(port),APP_ORIGIN:origin,OWNER_TOKEN:token,ENABLE_APNS:"true",APNS_TEAM_ID:"0123456789",APNS_KEY_ID:"ABCDEF0123",APNS_PRIVATE_KEY:"fixture",APNS_BUNDLE_ID:"com.compasslifezero.personal",STATE_KEY_HEX:"ab".repeat(32),STATE_FILE:join(dir,"state.enc")},stdio:["ignore","pipe","pipe"]});
 let logs="";child.stdout.on("data",b=>logs+=b);child.stderr.on("data",b=>logs+=b);
 t.after(async()=>{if(child.exitCode===null){const done=once(child,"exit");child.kill();await done}await rm(dir,{recursive:true,force:true})});
 const base="http://127.0.0.1:"+port;
 let ready=false;for(let i=0;i<80;i++){if(child.exitCode!==null)break;try{if((await fetch(base+"/health",{signal:AbortSignal.timeout(500)})).ok){ready=true;break}}catch{}await new Promise(r=>setTimeout(r,100))}
 assert.ok(ready,"Synthetic server failed to start: "+logs.slice(-500));
 const health=await fetch(base+"/health");assert.deepEqual(await health.json(),{ok:true});assert.equal(health.headers.get("cache-control"),"no-store");
 const post=(path,body={},headers={})=>fetch(base+path,{method:"POST",headers:{"Content-Type":"application/json",Authorization:"Bearer "+token,Origin:origin,...headers},body:JSON.stringify(body)});


 const body={device:"ab".repeat(32),bundle:"com.compasslifezero.personal",due:new Date(Date.now()+3600000).toISOString()};
 assert.equal((await post("/apple/remind",body,{Authorization:""})).status,401);
 assert.equal((await post("/apple/remind",{...body,bundle:"other"})).status,503);
 assert.equal((await post("/apple/remind",{...body,due:"bad"})).status,400);
 const result=await (await post("/apple/remind",body)).json();
 assert.ok(result.id);
 assert.deepEqual(await (await post("/apple/remind",body)).json(),result);
 const jobs=async()=>await (await post("/push/jobs")).json();
 assert.deepEqual(await jobs(),[{id:result.id,due:body.due,status:"queued"}]);
 assert.deepEqual(await (await post("/apple/remove",body)).json(),{removed:true});
 assert.equal((await jobs())[0].status,"cancelled");
});
