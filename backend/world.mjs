import {readProviderJSON,retryAfter} from "./provider-response.mjs";
import {googleAccess} from "./google-access.mjs";
import {createHash} from "node:crypto";
const error=(message,status=400)=>Object.assign(Error(message),{status});
const clean=(x,n=500)=>String(x??"").replace(/<[^>]*>/g,"").replace(/\s+/g," ").trim().slice(0,n);
const flag=(e,k)=>e[k]==="true";
export function providerFlags(e=process.env){
 const mail=flag(e,"ENABLE_GMAIL")&&!!e.GMAIL_CLIENT_ID&&!!e.GMAIL_CLIENT_SECRET&&!!e.GMAIL_REFRESH_TOKEN;
 return {publicResearch:flag(e,"ENABLE_PUBLIC_RESEARCH"),webSearch:flag(e,"ENABLE_BRAVE_SEARCH")&&!!e.BRAVE_SEARCH_API_KEY,gmail:mail,gmailSend:mail&&flag(e,"ENABLE_GMAIL_SEND")};
}
async function request(url,opts={},fetcher=fetch,limit=0){
 const r=await fetcher(url,{...opts,redirect:"error",signal:AbortSignal.timeout(15000)});
 if(!r.ok){
  await r.body?.cancel?.().catch(()=>{});
  throw Object.assign(error("External provider rejected request ("+r.status+").",r.status===429?429:502),
    {providerStatus:r.status,retryAfterMs:retryAfter(r)});
 }
 if(!limit)return r.json();
 let data;
 try{data=await readProviderJSON(r,limit)}catch{throw error("Invalid public research response",502)}
 if(data?.error){
  const code=Number(data.error.code);
  const providerStatus=Number.isInteger(code)&&code>=400&&code<=599?code:undefined;
  throw Object.assign(error("Public search rejected the request",code===429?429:502),
    {providerStatus,retryAfterMs:retryAfter(r),declined:!providerStatus});
 }
 return data;
}
export async function publicSearch(query,{e=process.env,fetcher=fetch}={}){
 if(typeof query!=="string"||!query.trim()||query.length>500)throw error("Use a public search query of 1–500 characters.");
 const f=providerFlags(e);let rows=[],provider="",fallback=false;
 const safe=items=>items.filter(x=>{try{const u=new URL(x.url);return u.protocol==="https:"&&!u.username&&!u.password&&x.title}catch{return false}}).filter((x,i,a)=>a.findIndex(y=>y.url===x.url)===i).slice(0,5);
 if(f.webSearch){
  try{
   const p=new URLSearchParams({q:query,count:"5",safesearch:"moderate"});
   const a=await request("https://api.search.brave.com/res/v1/web/search?"+p,{headers:{"X-Subscription-Token":e.BRAVE_SEARCH_API_KEY,Accept:"application/json"}},fetcher,1_000_000);
   if(!Array.isArray(a?.web?.results))throw error("Invalid web search results",502);
   rows=safe(a.web.results.map(x=>({title:clean(x.title,200),url:x.url,snippet:clean(x.description,500)})));provider="Brave web search";
   if(!rows.length&&f.publicResearch)fallback=true;
  }catch(err){
   if(!f.publicResearch||err?.declined||[400,401,402,403,422,451].includes(err?.providerStatus))throw err;
   fallback=true;
  }
 }
 if(f.publicResearch&&(!f.webSearch||fallback)){
  const p=new URLSearchParams({q:query,limit:"5"});
  const a=await request("https://en.wikipedia.org/w/rest.php/v1/search/page?"+p,{headers:{"User-Agent":"CompassLifeOS/1.0 (https://github.com/7y4ggpgf49-sys/compass-life-zero.)",Accept:"application/json"}},fetcher,1_000_000);
  // An absent or corrupted page array would turn a failed poll into a
  // false "all sources disappeared" event. Only a real empty list means none.
  if(!Array.isArray(a?.pages)||a.pages.some(x=>typeof x?.key!=="string"||!x.key.trim()||typeof x.title!=="string"||!clean(x.title,200)))
   throw error("Invalid knowledge search results",502);
  rows=safe(a.pages.map(x=>({title:clean(x.title,200),url:"https://en.wikipedia.org/wiki/"+encodeURIComponent(x.key),snippet:clean(x.excerpt||x.description,500)})));provider="Wikipedia knowledge search";
 }else if(!f.webSearch)throw error("Public research provider disabled",503);
 return {provider,fallback,answer:provider+" • Retrieved "+new Date().toISOString()+(fallback?"\nPrimary web search returned no usable results or was unavailable. Using the explicitly enabled free knowledge provider.":"")+"\n\n"+(rows.length?rows.map((x,i)=>(i+1)+". "+x.title+"\n"+x.snippet).join("\n\n"):"No matching results.")+"\n\nSearch excerpts, not independently verified findings.",sources:rows.map(({title,url})=>({title,url}))};
}
export async function scholarlySearch(query,{fetcher=fetch}={}){
 if(typeof query!=="string"||!query.trim()||query.length>500)throw error("Use a public research query of 1–500 characters.");
 const p=new URLSearchParams({"query.bibliographic":query,rows:"5",select:"DOI,title,container-title,published"});
 const a=await request("https://api.crossref.org/works?"+p,{headers:{"User-Agent":"CompassLifeOS/1.1 (https://github.com/7y4ggpgf49-sys/compass-life-zero.)",Accept:"application/json"}},fetcher);
 const rows=(Array.isArray(a.message?.items)?a.message.items:[]).slice(0,5).filter(x=>typeof x.DOI==="string"&&/^10\.\d{4,9}\/\S{1,300}$/.test(x.DOI)).map(x=>({title:clean(x.title?.[0]||x.DOI,200),url:"https://doi.org/"+x.DOI.split("/").map(encodeURIComponent).join("/"),venue:clean(x["container-title"]?.[0],160),year:Number(x.published?.["date-parts"]?.[0]?.[0])||null}));
 return {provider:"Crossref",answer:"Scholarly publication metadata • "+new Date().toISOString()+"\n\n"+(rows.length?rows.map((x,i)=>(i+1)+". "+x.title+" — "+x.venue+(x.year?" ("+x.year+")":"")).join("\n\n"):"No matching publications.")+"\n\nThese are publication records, not full-text research findings.",sources:rows.map(({title,url})=>({title,url}))};
}
export function mailFields(b){
 if(!b||typeof b.to!=="string"||b.to.length>254||! /^[a-zA-Z0-9.!#$%&'*+/=?^_ -]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,63}$/.test(b.to)||/\s/.test(b.to))throw error("Enter one valid recipient address.");
 if(typeof b.subject!=="string"||!b.subject.trim()||b.subject.length>180||/[\r\n\0]/.test(b.subject))throw error("Invalid subject.");
 if(typeof b.body!=="string"||!b.body.trim()||b.body.length>12000||b.body.includes("\0"))throw error("Invalid email body.");
 return {to:b.to,subject:b.subject.trim(),body:b.body};
}
export function mailRaw(b){
 const v=mailFields(b),subject="=?UTF-8?B?"+Buffer.from(v.subject).toString("base64")+"?=";
 return Buffer.from("To: "+v.to+"\r\nSubject: "+subject+"\r\nMIME-Version: 1.0\r\nContent-Type: text/plain; charset=UTF-8\r\nContent-Transfer-Encoding: base64\r\n\r\n"+Buffer.from(v.body).toString("base64").match(/.{1,76}/g).join("\r\n")+"\r\n").toString("base64url");
}
export function mailFingerprint(b){return createHash("sha256").update(JSON.stringify(mailFields(b))).digest("hex")}
export function plainPart(p){
 const visit=(a,depth=0)=>{if(!a||depth>8)return "";if(a.mimeType==="text/plain"&&typeof a.body?.data==="string"&&a.body.data.length<=100000)return Buffer.from(a.body.data,"base64url").toString("utf8").slice(0,12000);for(const b of (Array.isArray(a.parts)?a.parts:[]).slice(0,25)){const t=visit(b,depth+1);if(t)return t}return ""};return visit(p);
}
export function createGmail(e=process.env,fetcher=fetch){
 const flags=providerFlags(e);
 const access=googleAccess(async()=>{
  if(!flags.gmail)throw error("Gmail is not configured",503);
  const body=new URLSearchParams({client_id:e.GMAIL_CLIENT_ID,client_secret:e.GMAIL_CLIENT_SECRET,refresh_token:e.GMAIL_REFRESH_TOKEN,grant_type:"refresh_token"});
  return request("https://oauth2.googleapis.com/token",{method:"POST",body},fetcher);
 });
 async function call(path,body){
  for(let attempt=0;attempt<2;attempt++){
   const token=await access.token();
   try{
    return await request("https://gmail.googleapis.com/gmail/v1/users/me/"+path,{method:body?"POST":"GET",headers:{Authorization:"Bearer "+token,...(body?{"Content-Type":"application/json"}:{})},...(body?{body:JSON.stringify(body)}:{})},fetcher);
   }catch(e){
    if(e.providerStatus===401)access.invalidate(token);
    if(body||attempt||e.providerStatus!==401)throw e;
   }
  }
 }
 function id(v){if(typeof v!=="string"||! /^[a-zA-Z0-9_-]{1,100}$/.test(v))throw error("Invalid message ID");return encodeURIComponent(v)}
 function record(m,full=false){const h=n=>clean((m.payload?.headers||[]).find(x=>x.name.toLowerCase()===n)?.value,350);return {id:m.id,from:h("from"),subject:h("subject")||"(no subject)",date:h("date"),snippet:clean(m.snippet,500),...(full?{body:plainPart(m.payload)||"No inline plain-text body. Open Gmail to view this message."}:{})}}
 return {
  async check(){const profile=await call("profile?fields=messagesTotal");if(!Number.isSafeInteger(profile?.messagesTotal)||profile.messagesTotal<0)throw error("Invalid Gmail profile response",502);return {authorized:true,sendConfigured:flags.gmailSend}},
  async inbox(limit=5){
   if(![5,10,20].includes(limit))throw error("Choose 5, 10 or 20 headers");
   const list=await call("messages?labelIds=INBOX&maxResults="+limit);
   const messages=(list.messages||[]).slice(0,limit),result=[];
   for(let i=0;i<messages.length;i+=5){
    const chunk=messages.slice(i,i+5);
    result.push(...await Promise.all(chunk.map(async m=>record(await call("messages/"+id(m.id)+"?format=metadata&metadataHeaders=From&metadataHeaders=Subject&metadataHeaders=Date")))));
   }
   return result;
  },
  async read(b){return record(await call("messages/"+id(b.id)+"?format=full"),true)},
  async send(b){if(!flags.gmailSend)throw error("Gmail sending disabled",503);const a=await call("messages/send",{raw:mailRaw(b)});if(typeof a.id!=="string")throw error("Delivery result unknown; verify in Gmail Sent before retrying.",502);return {id:a.id,sent:true}}
 };
}
