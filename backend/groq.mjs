// Bounded text retries, no alternate paid provider, no raw provider errors.
const fail=(message,status,providerStatus=null)=>Object.assign(Error(message),{status,providerStatus});
const supported=["openai/gpt-oss-20b","openai/gpt-oss-120b"];
export async function groqModels({apiKey,fetcher=fetch,onRetry=async()=>{}}){
 if(!apiKey)throw fail("Groq API key not configured",503);
 let reply;
 for(let attempt=0;attempt<2;attempt++){
  try {
   reply=await fetcher("https://api.groq.com/openai/v1/models",{
    headers:{Authorization:"Bearer "+apiKey},redirect:"error",signal:AbortSignal.timeout(10000)
   });
  } catch(e) {
   if(!attempt){await onRetry();continue}
   throw fail("Groq model discovery unavailable.",e?.name==="TimeoutError"?504:502);
  }
  if(reply.ok)break;
  if(!attempt&&[408,500,502,503,504].includes(reply.status)){await onRetry();continue}
  throw fail("Groq model discovery failed (HTTP "+reply.status+").",reply.status===429?429:502,reply.status);
 }
 const data=await reply.json().catch(()=>null);
 if(!Array.isArray(data?.data))throw fail("Invalid Groq model list.",502);
 return {models:supported.filter(id=>data.data.some(m=>m?.id===id&&m.active!==false))};
}
export function normalizeMessages(messages){
 if(!Array.isArray(messages))return [];
 const system=messages.filter(m=>m?.role==="system"&&typeof m.content==="string"&&m.content.trim()).slice(0,1).map(m=>({role:"system",content:m.content.slice(0,6000)})),rows=[];
 for(const m of messages.filter(m=>m&&["user","assistant"].includes(m.role)&&typeof m.content==="string"&&m.content.trim()).slice(-9)){
  const content=m.content.trim().slice(0,2000);
  if(!rows.length&&m.role==="assistant")continue;
  if(rows.at(-1)?.role===m.role)rows[rows.length-1]={role:m.role,content:(rows.at(-1).content+"\n"+content).slice(-2000)};
  else rows.push({role:m.role,content});
 }
 return [...system,...rows];
}
export async function groqChat({apiKey,messages,model="openai/gpt-oss-20b",fetcher=fetch,onRetry=async()=>{},onStatus=()=>{},onDelta,signal}){
 if(!apiKey)throw fail("Groq API key not configured",503);
 if(!supported.includes(model))throw fail("Unsupported Groq model",503);
 let input=normalizeMessages(messages);
 if(input.at(-1)?.role!=="user")throw fail("A user question is required",400);
 for(let attempt=0;attempt<2;attempt++){
  signal?.throwIfAborted();
  const stream=!!onDelta&&attempt===0;
  const timeout=AbortSignal.timeout(18000);
  let r;
  try{r=await fetcher("https://api.groq.com/openai/v1/chat/completions",{method:"POST",headers:{Authorization:"Bearer "+apiKey,"Content-Type":"application/json"},body:JSON.stringify({model,messages:input,max_completion_tokens:1600,reasoning_effort:"low",stream}),redirect:"error",signal:signal?AbortSignal.any([signal,timeout]):timeout})}
  catch{signal?.throwIfAborted();onStatus({state:"network-error",status:null,attempt:attempt+1});if(!attempt){await onRetry();continue}throw fail("Groq connection timed out or was unavailable.",502)}
  if(!r.ok){
   onStatus({state:"rejected",status:r.status,attempt:attempt+1});
   if(r.status===429)throw fail("Groq rate limit reached; try again later.",429,429);
   if(r.status===401||r.status===403)throw fail("Groq key or model authorization failed.",502,r.status);
   if(!attempt&&([408,498,500,502,503,504].includes(r.status)||(r.status===400&&(input.length>2||stream)))){
    if(r.status===400)input=input.filter(m=>m.role==="system").concat(input.at(-1));
    await onRetry();continue;
   }
   throw fail("Groq rejected the request (provider HTTP "+r.status+").",502,r.status);
  }
  if(stream){
   let answer="";
   try{
    for await(const chunk of streamContent(r.body)){
     if(answer.length+chunk.length>12000)throw Error("overflow");
     answer+=chunk;
     onDelta(chunk);
    }
    if(!answer.trim())throw Error("empty");
    onStatus({state:"ok",status:200,attempt:attempt+1});
    return {answer,sources:[]};
   }catch{
    signal?.throwIfAborted();
    onStatus({state:"interrupted",status:200,attempt:attempt+1});
    if(answer.length)throw fail("Groq stream interrupted. Please retry.",502);
    await onRetry();
    continue;
   }
  }
  let data;try{data=await r.json()}catch{onStatus({state:"invalid-response",status:r.status||200,attempt:attempt+1});if(!attempt){await onRetry();continue}throw fail("Groq returned an unreadable response.",502)}
  const answer=data?.choices?.[0]?.message?.content;
  if(typeof answer==="string"&&answer.trim()){onStatus({state:"ok",status:200,attempt:attempt+1});return {answer:answer.slice(0,12000),sources:[]}}
  onStatus({state:"empty",status:200,attempt:attempt+1});
  if(!attempt){await onRetry();continue}
  throw fail("Groq returned no answer.",502);
 }
}

// Only forward visible answer text. Never return provider metadata or reasoning.
async function* streamContent(body){
 const decoder=new TextDecoder("utf-8",{fatal:true});
 let pending="",bytes=0;
 for await(const buffer of body){
  bytes+=buffer.byteLength;
  if(bytes>1_000_000)throw Error("oversized");
  pending+=decoder.decode(buffer,{stream:true});
  const lines=pending.split("\n");
  pending=lines.pop();
  for(const line of lines){
   if(!line.startsWith("data:"))continue;
   const event=line.slice(5).trim();
   if(event==="[DONE]")return;
   const packet=JSON.parse(event);
   if(packet.error)throw Error("provider");
   const choice=packet.choices?.[0];
   if(choice?.finish_reason && choice.finish_reason!=="stop")throw Error("incomplete");
   const delta=choice?.delta?.content;
   if(typeof delta==="string"&&delta)yield delta;
  }
 }
 throw Error("incomplete");
}
