// Explicitly bounded free-first public reasoning. Never accepts a paid adapter.
const ALLOWED=new Set(["local Ollama","Groq","OpenRouter free"]);
const fail=(m,status=503)=>Object.assign(Error(m),{status});
export async function freeAgentReason({adapters,allowFallback=false}){
 if(!Array.isArray(adapters)||!adapters.length||adapters.length>3||adapters.some(a=>!ALLOWED.has(a.name)||typeof a.run!=="function")||new Set(adapters.map(a=>a.name)).size!==adapters.length)throw fail("No eligible public reasoning provider");
 const tried=[];
 for(const adapter of (allowFallback?adapters:adapters.slice(0,1))){
  tried.push(adapter.name);
  try{const a=await adapter.run();if(typeof a?.answer!=="string"||!a.answer.trim())throw Error("Empty answer");
   return {answer:a.answer.slice(0,12000),sources:Array.isArray(a.sources)?a.sources.slice(0,10):[],provider:adapter.name,attempted:tried.slice()};
  }catch(e){if(e?.status===400||e?.status===403)throw e}
 }
 throw fail("Configured free-first providers unavailable; no paid fallback used.");
}
export function newsJobReport(a){
 if(!a||!Array.isArray(a.articles)||!Number.isFinite(Date.parse(a.retrieved)))throw fail("Invalid news response",502);
 const sources=a.articles.slice(0,10).map(v=>({title:String(v.title).slice(0,220),url:String(v.url)}));
 return {answer:["GDELT public article index · "+a.retrieved,...a.articles.slice(0,10).map(v=>String(v.title).slice(0,220)+" · "+String(v.domain).slice(0,100)+" · indexed "+String(v.seen).slice(0,30)),a.articles.length?"Headlines and source metadata only; claims not verified.":"No matching article metadata returned in this lookup."].join("\n").slice(0,3900),sources};
}
