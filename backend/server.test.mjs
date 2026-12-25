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
 assert.equal((await req("/chat",{question:"test"})).status,503);
 for(const path of ["/bank/link","/bank/exchange","/bank/sync","/bank/records","/bank/balances","/bank/remove"]) {
   const body = path === "/bank/exchange" ? {publicToken:"public-sandbox-test-token"} : path === "/bank/remove" ? {id:"item-test"} : {};
   assert.equal((await req(path,body)).status,503,path+" must stay disabled without provider credentials");
 }
 const first=await (await req("/vault/read")).json();assert.equal(first.revision,0);
 const envelope={v:1,iv:randomBytes(12).toString("base64"),data:randomBytes(32).toString("base64")};
 const written=await req("/vault/write",{expected:0,envelope});assert.equal(written.status,200);assert.equal((await written.json()).revision,1);
 assert.equal((await req("/vault/write",{expected:0,envelope})).status,409);
 const remote=await (await req("/vault/read")).json();assert.deepEqual(remote.envelope,envelope);
 }finally{if(child.exitCode===null){child.kill();await once(child,"exit")}rmSync(dir,{recursive:true,force:true})}
});
