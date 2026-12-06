// Free-only OpenRouter, fixed model and endpoint. Never forwards vault or chat history.
const fail=(message,status=502)=>Object.assign(Error(message),{status});
export async function freeChat({apiKey,question,fetcher=fetch}){
 if(!apiKey)throw fail("Free backup API key not configured",503);
 if(typeof question!=="string"||!question.trim()||question.length>2000)throw fail("Question must be 1–2000 characters",400);
 let r;try{r=await fetcher("https://openrouter.ai/api/v1/chat/completions",{method:"POST",headers:{Authorization:"Bearer "+apiKey,"Content-Type":"application/json","X-Title":"Compass Life OS"},body:JSON.stringify({model:"openrouter/free",messages:[{role:"system",content:"You are Compass, a personal assistant. Answer directly. Never claim to have executed actions or accessed private records."},{role:"user",content:question}],stream:false,max_tokens:1200,provider:{data_collection:"deny",max_price:{prompt:0,completion:0,request:0}}}),redirect:"error",signal:AbortSignal.timeout(30000)})}catch{throw fail("Free backup connection unavailable")}
 if(!r.ok)throw fail(r.status===429?"Free backup rate limit reached.":r.status===401||r.status===403?"Free backup authorization failed.":"Free backup unavailable (HTTP "+r.status+").",r.status===429?429:502);
 let a;try{a=await r.json()}catch{throw fail("Invalid backup response")}
 if(a.error||a.usage?.cost!=null&&Number(a.usage.cost)!==0)throw fail("Backup returned an error or nonzero reported cost. Stop and review.");
 const answer=a.choices?.[0]?.message?.content;if(typeof answer!=="string"||!answer.trim())throw fail("Free backup returned no answer");
 return {answer:answer.slice(0,12000),sources:[],provider:"OpenRouter free",model:String(a.model||"openrouter/free").slice(0,150)};
}
