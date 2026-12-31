import {retryAfter} from "./provider-response.mjs";
// Public article metadata only, fixed GDELT destination, bounded response.
const fail=(m,status=502)=>Object.assign(Error(m),{status});
const text=(v,n)=>String(v??"").replace(/\s+/g," ").trim().slice(0,n);
export async function publicNews(question,fetcher=fetch){
 if(typeof question!=="string"||question.trim().length<3||question.length>120||!/^[\p{L}\p{N} .,'’&-]+$/u.test(question))throw fail("Use a public news topic of 3–120 letters or numbers",400);
 const p=new URLSearchParams({query:'"'+question.trim().replace(/"/g,"")+'"',mode:"artlist",format:"json",maxrecords:"10",timespan:"3d",sort:"DateDesc"});
 let r;try{r=await fetcher("https://api.gdeltproject.org/api/v2/doc/doc?"+p,{headers:{Accept:"application/json","User-Agent":"CompassLifeOS/1.5"},redirect:"error",signal:AbortSignal.timeout(15000)})}catch{throw fail("Public news source unavailable")}
 if(!r.ok){
  await r.body?.cancel?.().catch(()=>{});
  throw Object.assign(fail("Public news source returned HTTP "+r.status,r.status===429?429:502),
    {providerStatus:r.status,retryAfterMs:retryAfter(r)});
 }
 const reader=r.body?.getReader();if(!reader)throw fail("Missing news response");
 const parts=[];let bytes=0;
 try{while(true){const v=await reader.read();if(v.done)break;bytes+=v.value.byteLength;if(bytes>500000)throw fail("News response exceeds size limit");parts.push(v.value)}}catch(e){await reader.cancel().catch(()=>{});throw e}
 const data=new Uint8Array(bytes);let pos=0;for(const a of parts){data.set(a,pos);pos+=a.length}
 let a;try{a=JSON.parse(new TextDecoder().decode(data))}catch{throw fail("News source did not return valid JSON")}
 if(a?.error||!Array.isArray(a?.articles))throw fail("News source did not return an article list");
 const seen=new Set(),articles=[];for(const v of a.articles.slice(0,30)){let u;try{u=new URL(v.url)}catch{continue}if(u.protocol!=="https:"||u.username||u.password||u.href.length>1800||seen.has(u.href)||!v.title)continue;seen.add(u.href);articles.push({url:u.href,title:text(v.title,220),domain:text(u.hostname,100),seen:text(v.seendate,30)});if(articles.length>=10)break}
 if(a.articles.length&&!articles.length)throw fail("News response contained no valid article records");
 return {source:"GDELT",retrieved:new Date().toISOString(),articles};
}
