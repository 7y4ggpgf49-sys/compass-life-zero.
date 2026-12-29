// Explicitly bounded free-first public reasoning. Never accepts a paid adapter.
const ALLOWED=new Set(["local Ollama","Groq","OpenRouter free"]);
const fail=(m,status=503)=>Object.assign(Error(m),{status});
export async function freeAgentReason({adapters,allowFallback=false,cooldowns=new Map(),now=Date.now}){
 if(!Array.isArray(adapters)||!adapters.length||adapters.length>3||adapters.some(a=>!ALLOWED.has(a.name)||typeof a.run!=="function")||new Set(adapters.map(a=>a.name)).size!==adapters.length)throw fail("No eligible public reasoning provider");
 // Cooldowns store only provider names and expiry times. A new request
 // still needs explicit fallback consent even while the primary is limited.
 const tried=[],skipped=[];
 for(const adapter of (allowFallback===true?adapters:adapters.slice(0,1))){
  if(allowFallback===true&&cooldowns.get(adapter.name)>now()){
   skipped.push(adapter.name);
   continue;
  }
  tried.push(adapter.name);
  try{const a=await adapter.run();if(typeof a?.answer!=="string"||!a.answer.trim())throw Error("Empty answer");
   cooldowns.delete(adapter.name);
   return {answer:a.answer.slice(0,12000),sources:Array.isArray(a.sources)?a.sources.slice(0,10):[],provider:adapter.name,attempted:tried.slice(),skipped};
  }catch(e){
   if([400,401,403].includes(e?.status)||[401,403].includes(e?.providerStatus))throw e;
   if(e?.status===429)cooldowns.set(adapter.name,now()+60000);
  }
 }
 throw fail("Configured free-first providers unavailable; no paid fallback used.");
}
export function newsJobReport(a){
 if(!a||!Array.isArray(a.articles)||!Number.isFinite(Date.parse(a.retrieved)))throw fail("Invalid news response",502);
 const sources=a.articles.slice(0,10).map(v=>({title:String(v.title).slice(0,220),url:String(v.url)}));
 return {answer:["GDELT public article index · "+a.retrieved,...a.articles.slice(0,10).map(v=>String(v.title).slice(0,220)+" · "+String(v.domain).slice(0,100)+" · indexed "+String(v.seen).slice(0,30)),a.articles.length?"Headlines and source metadata only; claims not verified.":"No matching article metadata returned in this lookup."].join("\n").slice(0,3900),sources};
}
