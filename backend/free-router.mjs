// Fixed free route. Only the public question is sent, with zero-price ceilings.
const fail = (message,status=502,details={}) => Object.assign(Error(message),{status,...details});
const maxBytes = 512 * 1024;

function retryAfter(response) {
  const header = response.headers?.get?.("retry-after")?.trim();
  if (!header) return undefined;
  const delay = /^\d+$/.test(header) ? Number(header)*1000 :
    /^[A-Za-z]{3},/.test(header) ? Date.parse(header)-Date.now() : NaN;
  return delay > 0 ? Math.min(delay,86_400_000) : undefined;
}

// Some providers report errors inside a successful HTTP envelope. Never
// propagate an upstream message or body to the caller or a diagnostics log.
function rejected(response,code) {
  const providerStatus = Number.isInteger(code) && code >= 400 && code <= 599 ? code : undefined;
  const message = providerStatus === 429 ? "Free backup rate limit reached." :
    [401,403].includes(providerStatus) ? "Free backup authorization failed." :
    providerStatus === 402 ? "Free backup billing restrictions require review." :
    providerStatus ? "Free backup unavailable (HTTP "+providerStatus+")." : "Free backup returned an error.";
  return fail(message,providerStatus === 429 ? 429 : 502,{providerStatus,retryAfterMs:retryAfter(response)});
}

async function decode(response) {
  // Also cap the decoded stream for chunked or compressed responses.
  if (!response.body?.getReader) return response.json();
  const reader = response.body.getReader();
  const chunks = [];
  let total = 0;
  try {
    if (Number(response.headers?.get?.("content-length")) > maxBytes) throw Error();
    while (true) {
      const {value,done} = await reader.read();
      if (done) break;
      total += value.byteLength;
      if (total > maxBytes) throw Error();
      chunks.push(value);
    }
  } finally {
    await reader.cancel().catch(()=>{});
    reader.releaseLock();
  }
  return JSON.parse(Buffer.concat(chunks).toString("utf8"));
}

export async function freeChat({apiKey,question,fetcher=fetch,signal}) {
  if (typeof apiKey !== "string" || !apiKey.trim()) throw fail("Free backup API key not configured",503);
  if (typeof question !== "string" || !question.trim() || question.length>2000) throw fail("Question must be 1–2000 characters",400);
  const timeout = AbortSignal.timeout(30000);
  const request = signal ? AbortSignal.any([signal,timeout]) : timeout;
  let response, payload;
  try {
    request.throwIfAborted();
    response = await fetcher("https://openrouter.ai/api/v1/chat/completions",{
      method:"POST",redirect:"error",signal:request,
      headers:{Authorization:"Bearer "+apiKey,"Content-Type":"application/json","X-Title":"Compass Life OS"},
      body:JSON.stringify({
        model:"openrouter/free",stream:false,max_tokens:1200,
        messages:[
          {role:"system",content:"You are Compass, a personal assistant. Answer directly. Never claim to have executed actions or accessed private records."},
          {role:"user",content:question}
        ],
        provider:{data_collection:"deny",max_price:{prompt:0,completion:0,request:0}}
      })
    });
    if (response.ok) payload = await decode(response);
    else await response.body?.cancel?.().catch(()=>{});
    request.throwIfAborted();
  } catch {
    if (signal?.aborted) throw fail("Free backup cancelled.",499);
    if (timeout.aborted) throw fail("Free backup timed out.",504);
    throw fail(response ? "Invalid backup response" : "Free backup connection unavailable");
  }
  if (!response.ok) throw rejected(response,response.status);
  if (!payload || typeof payload !== "object") throw fail("Invalid backup response");
  const cost = payload.usage?.cost;
  if (cost != null && cost !== 0 && !(typeof cost === "string" && /^0(?:\.0+)?$/.test(cost))) {
    throw fail("Backup returned invalid or nonzero reported cost. Stop and review.",502,{stopFallback:true});
  }
  if (payload.error) throw rejected(response,Number(payload.error.code));
  const choice = payload.choices?.[0];
  if (choice?.finish_reason === "content_filter") throw fail("Free backup declined this question.",403);
  if (choice?.finish_reason === "error") throw rejected(response,Number(choice.error?.code));
  const answer = choice?.message?.content;
  if (typeof answer !== "string" || !answer.trim()) throw fail("Free backup returned no answer");
  const model = typeof payload.model === "string" && /^[\w.:-]+\/[\w.:-]+$/.test(payload.model) ? payload.model : "openrouter/free";
  return {answer:answer.slice(0,12000),sources:[],provider:"OpenRouter free",model:model.slice(0,150)};
}
