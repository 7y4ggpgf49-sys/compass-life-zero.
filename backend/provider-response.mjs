// Apply a decoded-byte limit even for compressed and chunked provider bodies.
// Upstream text, response headers and provider errors stay out of diagnostics.
export async function readProviderJSON(response, maxBytes) {
  if (!response.body?.getReader) {
    if (response.body === null) throw Error("Missing response");
    // Non-streaming adapters (including injected test clients).
    const data = await response.json();
    if (Buffer.byteLength(JSON.stringify(data)) > maxBytes) throw RangeError();
    return data;
  }
  const reader = response.body.getReader(), chunks = [];
  let total = 0;
  try {
    if (Number(response.headers?.get?.("content-length")) > maxBytes) throw RangeError();
    while (true) {
      const {value,done} = await reader.read();
      if (done) break;
      total += value.byteLength;
      if (total > maxBytes) throw RangeError();
      chunks.push(value);
    }
  } finally {
    await reader.cancel().catch(()=>{});
    reader.releaseLock();
  }
  return JSON.parse(new TextDecoder("utf-8",{fatal:true}).decode(Buffer.concat(chunks)));
}

export function retryAfter(response) {
  const header = response.headers?.get?.("retry-after")?.trim();
  if (!header) return undefined;
  const delay = /^\d+$/.test(header) ? Number(header)*1000 :
    /^[A-Za-z]{3},/.test(header) ? Date.parse(header)-Date.now() : NaN;
  return delay > 0 ? Math.min(delay,86_400_000) : undefined;
}

export function assertZeroReportedCost(data) {
  const cost = data?.usage?.cost;
  if (cost != null && cost !== 0 && !(typeof cost === "string" && /^0(?:\.0+)?$/.test(cost))) {
    throw Object.assign(Error("Provider returned invalid or nonzero reported cost. Stop and review."),
                        {status:502,stopFallback:true});
  }
}

// A successful HTTP envelope can still contain a denial, tool invocation or
// unfinished generation. Never publish such output as a complete answer.
export function checkGeneration(packet,response) {
  assertZeroReportedCost(packet);
  const choice=packet?.choices?.[0];
  if (packet?.error || choice?.error || choice?.finish_reason==="error") {
    const code=Number((packet?.error||choice?.error)?.code);
    const known=Number.isInteger(code)&&code>=400&&code<=599;
    throw Object.assign(Error("Provider rejected the request."),{
      status:code===429?429:502,providerStatus:known?code:undefined,
      retryAfterMs:retryAfter(response),declined:!known
    });
  }
  if (choice?.finish_reason==="content_filter" || choice?.message?.refusal || choice?.delta?.refusal) {
    throw Object.assign(Error("Provider declined this request."),{status:403});
  }
  if (choice?.message?.content?.length>12000 || choice?.message?.tool_calls?.length ||
      choice?.delta?.tool_calls?.length || choice?.message?.function_call || choice?.delta?.function_call)
    throw Object.assign(Error("Expected a complete text answer within the response limit."),{status:502});
  if (choice?.finish_reason!=null && choice.finish_reason!=="stop") {
    throw Object.assign(Error("Provider returned an incomplete answer."),{status:502});
  }
}
