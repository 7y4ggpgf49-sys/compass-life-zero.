// Compile-time worker path. Neither model paths nor server credentials come
// from the request. Raw text and PCM travel through bounded anonymous pipes.
import {spawn} from "node:child_process";
import {isAbsolute} from "node:path";
import {fileURLToPath} from "node:url";

const worker = fileURLToPath(new URL("./kokoro_worker.py",import.meta.url));
const unavailable = (status=503) => Object.assign(Error("Local speech unavailable"),{status});
export function localVoice(env, launch=spawn, timeout=8000) {
  const python=env.KOKORO_PYTHON, directory=env.KOKORO_DIRECTORY;
  const enabled=env.ENABLE_KOKORO==="true" && !!python && !!directory && isAbsolute(python) && isAbsolute(directory);
  let child, pending, idle;
  function reset(process) {
    if(!process || child!==process) return;
    child=undefined;
    clearTimeout(idle);
    process.kill("SIGKILL");
    pending?.end(unavailable());
  }
  function open() {
    const process=launch(python,["-IBu",worker,directory],{
      env:{OPENBLAS_NUM_THREADS:"1",OMP_NUM_THREADS:"2",PATH:"/usr/bin:/bin",LANG:"C.UTF-8"},
      stdio:["pipe","pipe","ignore"]
    });
    child=process;
    const failed=()=>reset(process);
    process.once("error",failed);
    process.once("exit",failed);
    process.stdout.once("end",failed);
    process.stdin.once("close",failed);
    process.stdin.on("error",failed);
    process.stdout.on("error",failed);
    process.stdout.on("data",chunk=>{
      if(process!==child) return;
      const job=pending;
      if(!job) return failed();
      // Read the fixed header before allocating. Most replies are far shorter
      // than the 20 second limit. Never retain a maximum-sized backing buffer.
      if(!job.pcm) {
        const copied=chunk.copy(job.header,job.used,0,4-job.used);
        job.used+=copied;
        if(job.used<4) return;
        const count=job.header.readUInt32LE(0);
        if(count<4800 || count>960000 || count%2) return failed();
        job.pcm=Buffer.alloc(count);
        job.used=0;
        chunk=chunk.subarray(copied);
      }
      const pcm=job.pcm;
      if(chunk.length>pcm.length-job.used) return failed();
      job.used+=chunk.copy(pcm,job.used);
      if(job.used!==pcm.length) return;
      if(!pcm.some(x=>x!==0)) return failed();
      job.end(null,pcm);
      idle=setTimeout(failed,90000);
      idle.unref();
    });
  }
  function render(body,signal) {
    if(!enabled || signal?.aborted) throw unavailable();
    if(pending) throw unavailable(429);
    if(!body || typeof body.text!=="string" || !body.text.trim() || body.text.length>210 ||
       !["bf_emma","bf_isabella"].includes(body.voice) ||
       !Number.isFinite(body.speed) || body.speed<0.75 || body.speed>1.25 ||
       body.confirm!=="SYNTHESIZE ON PRIVATE SERVER") throw unavailable(400);
    clearTimeout(idle);
    if(!child) open();
    const running=child;
    return new Promise((resolve,reject)=>{
      const cancel=()=>reset(running);
      const timer=setTimeout(cancel,timeout);
      signal?.addEventListener("abort",cancel,{once:true});
      pending={header:Buffer.alloc(4),pcm:null,used:0,end(error,pcm){
        pending=undefined;
        clearTimeout(timer);
        signal?.removeEventListener("abort",cancel);
        if(error) reject(error); else resolve(pcm);
      }};
      try {
        running.stdin.write(JSON.stringify({text:body.text,voice:body.voice,speed:body.speed})+"\n");
      } catch {
        cancel();
      }
    });
  }
  return {render,close:()=>reset(child)};
}
