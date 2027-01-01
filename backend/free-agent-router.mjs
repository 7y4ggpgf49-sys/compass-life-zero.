// Explicitly bounded free-first public reasoning. Never accepts a paid adapter.
const ALLOWED = new Set(["local Ollama","Groq","OpenRouter free"]);
const fail = (message,status=503) => Object.assign(Error(message),{status});
// Scope transient failure counts to the server's credential-specific cooldown
// map. Never retain questions, keys, responses or exception objects.
const outages = new WeakMap();

function denial(error,code) {
  if (error?.declined) return Object.assign(fail("Provider declined this request.",502),{declined:true});
  if (error?.stopFallback) return Object.assign(fail("Free provider billing response requires review.",502),{stopFallback:true});
  const status = [400,401,402,403,422,451].includes(code) ? code : error?.status;
  if (![400,401,402,403,422,451].includes(status)) return null;
  const reason = status===402 ? "Free provider billing requires review." :
    [401,403].includes(status) ? "Free provider authorization failed." : "Provider declined this request.";
  const result = fail(reason,error?.providerStatus ? 502 : status);
  if (error?.providerStatus) result.providerStatus = status;
  return result;
}

async function attempt(adapter,signal,timeoutMs) {
  const controller = new AbortController();
  const deadline = setTimeout(()=>controller.abort(fail("Provider timed out.",504)),timeoutMs);
  const cancel = ()=>controller.abort(fail("Public reasoning cancelled.",499));
  signal?.addEventListener("abort",cancel,{once:true});
  try {
    if (signal?.aborted) cancel();
    controller.signal.throwIfAborted();
    const aborted = new Promise((_,reject)=>{
      controller.signal.addEventListener("abort",()=>reject(controller.signal.reason),{once:true});
    });
    // Bound even an adapter that ignores cancellation. Real fetch adapters
    // receive the same signal so the network request is cancelled too.
    return await Promise.race([adapter.run(controller.signal),aborted]);
  } finally {
    clearTimeout(deadline);
    signal?.removeEventListener("abort",cancel);
  }
}

export async function freeAgentReason({adapters,allowFallback=false,cooldowns=new Map(),now=Date.now,signal,timeoutMs=40500}) {
  if (!Array.isArray(adapters) || !adapters.length || adapters.length>3 ||
      adapters.some(a=>!ALLOWED.has(a?.name) || typeof a.run!=="function") ||
      new Set(adapters.map(a=>a.name)).size!==adapters.length ||
      !Number.isInteger(timeoutMs) || timeoutMs<1 || timeoutMs>45000) {
    throw fail("No eligible public reasoning provider");
  }
  const tried=[],skipped=[];
  const failures=outages.get(cooldowns) ?? new Map();
  outages.set(cooldowns,failures);
  // Freeze the validated call set before yielding to the first provider.
  const candidates=(allowFallback===true ? adapters : adapters.slice(0,1))
    .map(({name,run})=>({name,run}));
  // Compass sends this request with a 45 s transport timeout. Preserve room
  // for a consented fallback and response transit even when the primary hangs.
  const deadline=performance.now()+timeoutMs;
  let throttled=false;
  for (const [index,adapter] of candidates.entries()) {
    if (signal?.aborted) throw fail("Public reasoning cancelled.",499);
    const name=adapter.name;
    const prior=cooldowns.get(name);
    // An explicit primary-only request can probe its own provider. A cooldown
    // must never turn that request into permission to send data elsewhere.
    if (allowFallback===true && prior>now()) {
      throttled ||= failures.get(name)?.limited === true;
      skipped.push(name);
      continue;
    }
    const remaining=deadline-performance.now();
    if (remaining<=0) break;
    const slots=candidates.slice(index).filter(a=>!(cooldowns.get(a.name)>now())).length;
    const budget=Math.max(1,Math.floor(remaining/Math.max(1,slots)));
    tried.push(name);
    try {
      const a=await attempt(adapter,signal,budget);
      if (signal?.aborted) throw fail("Public reasoning cancelled.",499);
      if (typeof a?.answer!=="string" || !a.answer.trim() || a.answer.length>12000) throw fail("Invalid answer",502);
      // A late result must not clear a newer rate limit.
      if (cooldowns.get(name)===prior) {
        cooldowns.delete(name);
        failures.delete(name);
      }
      return {answer:a.answer,sources:Array.isArray(a.sources)?a.sources.slice(0,10):[],
              provider:name,attempted:tried.slice(),skipped};
    } catch (e) {
      if (signal?.aborted || e?.status===499 || e?.name==="AbortError") throw fail("Public reasoning cancelled.",499);
      const code=e?.providerStatus ?? e?.status;
      const denied=denial(e,code);
      if (denied) throw denied;
      if (code===429 || e?.status===429 || code===408 || code===498 || code>=500 || !code) {
        const limited=code===429 || e?.status===429;
        throttled ||= limited;
        const count=Math.min(5,(failures.get(name)?.count ?? 0)+1);
        const requested=Number.isFinite(e?.retryAfterMs) && e.retryAfterMs>0 ? Math.min(86_400_000,e.retryAfterMs) : 0;
        const stamp=now();
        // The Compass quota ledger rolls over at 00:00 UTC. An exhausted
        // quota cannot recover after an arbitrary one-minute delay.
        const daily=limited && e?.message==="Daily request limit reached";
        const wait=daily ? 86_400_000-stamp%86_400_000 : requested || (limited ? 60_000 : 5_000*2**(count-1));
        if (stamp+wait >= (cooldowns.get(name) ?? 0)) {
          failures.set(name,{count,limited});
          cooldowns.set(name,stamp+wait);
        }
      }
    }
  }
  const failure=throttled ? fail("Configured free-first providers unavailable due to rate limits.",429) :
    fail("Configured free-first providers unavailable; no paid fallback used.");
  failure.retryAfterMs=Math.max(0,Math.min(...candidates.map(a=>cooldowns.get(a.name) ?? 0))-now());
  throw failure;
}

export function newsJobReport(a){
 if(!a||!Array.isArray(a.articles)||!Number.isFinite(Date.parse(a.retrieved)))throw fail("Invalid news response",502);
 const sources=a.articles.slice(0,10).map(v=>({title:String(v.title).slice(0,220),url:String(v.url)}));
 return {answer:["GDELT public article index · "+a.retrieved,...a.articles.slice(0,10).map(v=>String(v.title).slice(0,220)+" · "+String(v.domain).slice(0,100)+" · indexed "+String(v.seen).slice(0,30)),a.articles.length?"Headlines and source metadata only; claims not verified.":"No matching article metadata returned in this lookup."].join("\n").slice(0,3900),sources};
}
