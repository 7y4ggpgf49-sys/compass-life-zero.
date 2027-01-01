// Explicit, offline integration test. Launch a disposable authenticated server
// instead of using the developer's personal server, saved records or accounts.
import assert from "node:assert/strict";
import {spawn} from "node:child_process";
import {once} from "node:events";
import {randomBytes} from "node:crypto";
import {mkdtempSync,rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {join,isAbsolute} from "node:path";
import net from "node:net";

const {KOKORO_DIRECTORY,KOKORO_PYTHON}=process.env;
if(![KOKORO_DIRECTORY,KOKORO_PYTHON].every(x=>x && isAbsolute(x))) {
  throw Error("Set KOKORO_DIRECTORY and KOKORO_PYTHON to absolute local paths.");
}
const socket=net.createServer();
socket.listen(0,"127.0.0.1");
await once(socket,"listening");
const {port}=socket.address();
socket.close();
await once(socket,"close");
const dir=mkdtempSync(join(tmpdir(),"compass-offline-speech-"));
const token=randomBytes(32).toString("hex");
const env={HOST:"127.0.0.1",PORT:String(port),HOME:dir,PATH:process.env.PATH,
  STATE_KEY_HEX:randomBytes(32).toString("hex"),STATE_FILE:join(dir,"state.enc"),
  OWNER_TOKEN:token,APP_ORIGIN:"https://invalid.example",ENABLE_KOKORO:"true",KOKORO_DIRECTORY,KOKORO_PYTHON};
const child=spawn(process.execPath,["server.mjs"],{cwd:new URL(".",import.meta.url),env,stdio:["ignore","pipe","ignore"]});
try {
  await once(child.stdout,"data",{signal:AbortSignal.timeout(7000)});
  const ask=(voice,secret)=>fetch("http://127.0.0.1:"+port+"/voice/local",{
    method:"POST",signal:AbortSignal.timeout(10000),
    headers:{"Content-Type":"application/json",Authorization:"Bearer "+secret},
    body:JSON.stringify({text:"Hello, I’m Friday. Shall we look at tomorrow together?",voice,speed:1,confirm:"SYNTHESIZE ON PRIVATE SERVER"})
  });
  assert.equal((await ask("bf_emma","invalid")).status,401);
  assert.equal((await ask("other",token)).status,400);
  let previous;
  for(const voice of ["bf_emma","bf_isabella"]){
    const start=performance.now();
    const reply=await ask(voice,token);
    assert.equal(reply.status,200);
    assert.equal(reply.headers.get("content-type"),"audio/x-compass-s16le-24000");
    assert.equal(reply.headers.get("cache-control"),"no-store");
    const pcm=Buffer.from(await reply.arrayBuffer());
    assert.equal(Number(reply.headers.get("content-length")),pcm.length);
    assert.ok(pcm.length>=4800 && pcm.length<=960000 && pcm.length%2===0);
    assert.ok(pcm.some(x=>x!==0));
    assert.ok(!previous || !previous.equals(pcm));
    previous=pcm;
    console.log(voice,pcm.length/48000,"seconds of mono PCM,",Math.round(performance.now()-start),"ms synthesis and loopback");
  }
} finally {
  if(child.exitCode===null) {const exit=once(child,"exit");child.kill();await exit}
  rmSync(dir,{recursive:true,force:true});
}
