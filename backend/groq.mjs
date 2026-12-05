// Groq text adapter. No provider key or vault data is sent to the browser.
export async function groqChat({apiKey,messages,model="openai/gpt-oss-20b",fetcher=fetch}){
 const fail=(message,status)=>Object.assign(Error(message),{status});
 if(!apiKey)throw fail("Groq API key not configured",503);
 if(model!=="openai/gpt-oss-20b"&&model!=="openai/gpt-oss-120b")throw fail("Unsupported Groq model",503);
 const r=await fetcher("https://api.groq.com/openai/v1/chat/completions",{
 method:"POST",headers:{Authorization:"Bearer "+apiKey,"Content-Type":"application/json"},
 body:JSON.stringify({model,messages,max_completion_tokens:1200,reasoning_effort:"low",stream:false}),
 redirect:"error",signal:AbortSignal.timeout(40000)});
 if(!r.ok)throw fail(r.status===429?"Groq rate limit reached; try again later.":r.status===401||r.status===403?"Groq key or model authorization failed.":"Groq request failed.",r.status===429?429:502);
 const data=await r.json(),answer=data.choices?.[0]?.message?.content;
 if(typeof answer!=="string"||!answer.trim())throw fail("Groq returned no answer.",502);
 return {answer:answer.slice(0,12000),sources:[]};
}
