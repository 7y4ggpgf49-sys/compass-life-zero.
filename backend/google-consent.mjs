import {createHash,randomBytes} from "node:crypto";
import {validOrigin} from "./guard.mjs";

const random = () => randomBytes(32).toString("base64url");
const reject = (message,status=400) => { throw Object.assign(Error(message),{status}) };
const services = {
  gmail: {prefix:"GMAIL",enabled:"ENABLE_GMAIL",write:"ENABLE_GMAIL_SEND",readScope:"gmail.readonly",writeScope:"gmail.send"},
  calendar: {prefix:"GOOGLE",enabled:"ENABLE_CALENDAR",write:"ENABLE_CALENDAR_WRITE",readScope:"calendar.events.readonly",writeScope:"calendar.events"}
};
const scopeBase="https://www.googleapis.com/auth/";
export function googleConsent({env,read,mutate,changed,fetcher=fetch,clock=Date.now}){
  const flows=new Map();
  const redirect=env.BACKEND_ORIGIN+"/google/callback";
  const enabled=env.ENABLE_GOOGLE_CONSENT==="true" && validOrigin(env.BACKEND_ORIGIN);
  const config=kind=>{
    if(!Object.hasOwn(services,kind))reject("Choose Gmail or Calendar.");
    const s=services[kind], id=env[s.prefix+"_CLIENT_ID"],secret=env[s.prefix+"_CLIENT_SECRET"];
    const managed=!!env[s.prefix+"_REFRESH_TOKEN"];
    const ready=!!(enabled && !managed && env[s.enabled]==="true" && id && secret &&
      (kind!=="calendar"||env.GOOGLE_CALENDAR_ID));
    return {id,secret,managed,ready,write:env[s.write]==="true",s};
  };
  function linked(kind){
    const {ready,id}=config(kind);
    const grant=read().googleLinks?.[kind];
    return ready && grant?.client===id ? grant : null;
  }
  function credentials(kind){
    const grant=linked(kind);
    if(!grant)return env;
    const {s,write}=config(kind);
    return {...env,[s.prefix+"_REFRESH_TOKEN"]:grant.refresh,[s.write]:String(write&&grant.write)};
  }
  function cleanup(){
    for(const [key,row] of flows)if(clock()>=row.expires)flows.delete(key);
  }
  async function route(path,b){
    cleanup();
    const kind=b.service;
    const {ready,managed,id,write,s}=config(kind);
    const current=linked(kind);
    if(path==="/google/connection"){
      return {ready,managed,canWrite:write,email:current?.email??null,write:!!(current?.write&&write)};
    }
    if(!ready)reject("Configure Google consent on the private backend first. Existing environment grants are managed there.",503);
    if(path==="/google/disconnect"){
      if(!current||b.confirm!=="REMOVE GOOGLE LINK"||b.email!==current.email)reject("Review the linked account first.",409);
      await mutate(state=>{
        if(state.googleLinks?.[kind]?.grantID!==current.grantID)reject("Connection changed.",409);
        delete state.googleLinks[kind];
      });
      changed(kind);
      return {closed:true};
    }
    if(current)reject("Disconnect the current account before linking another.",409);
    if(path==="/google/start"){
      if(b.confirm!=="AUTHORIZE GOOGLE"||typeof b.write!=="boolean"||(b.write&&!write))reject("Review the requested Google permissions.",403);
      if(flows.size>=12)reject("Too many pending authorizations. Wait ten minutes.",429);
      const state=random(),verifier=random(),request=random(),expires=clock()+600000;
      const scopes=["openid","email",scopeBase+(kind==="calendar"&&b.write?s.writeScope:s.readScope)];
      if(kind==="gmail"&&b.write)scopes.push(scopeBase+s.writeScope);
      flows.set(state,{request,kind,verifier,expires,scopes,write:b.write,stage:"waiting"});
      const params=new URLSearchParams({client_id:id,redirect_uri:redirect,response_type:"code",scope:scopes.join(" "),
        access_type:"offline",prompt:"consent select_account",state,code_challenge_method:"S256",
        code_challenge:createHash("sha256").update(verifier).digest("base64url")});
      return {request,url:"https://accounts.google.com/o/oauth2/v2/auth?"+params};
    }
    const found=[...flows.entries()].find(([,v])=>v.kind===kind&&v.request===b.request);
    if(!found)reject("Approval expired. Restart Google sign-in.",410);
    const [key,flow]=found;
    if(path==="/google/cancel"){flows.delete(key);return {closed:true}}
    if(path==="/google/review")return {stage:flow.stage,email:flow.email??null,write:flow.write};
    if(path!=="/google/approve"||flow.stage!=="review"||b.email!==flow.email||b.confirm!=="LINK REVIEWED ACCOUNT")reject("Review this account first.",409);
    flows.delete(key);
    await mutate(state=>{
      state.googleLinks??={};
      if(state.googleLinks[kind]||clock()>=flow.expires)reject("Approval expired or account changed.",409);
      state.googleLinks[kind]={grantID:random(),client:id,email:flow.email,refresh:flow.refresh,write:flow.write};
    });
    changed(kind);
    return {linked:true};
  }
  async function callback(params){
    cleanup();
    const flow=flows.get(params.get("state"));
    if(!flow||flow.stage!=="waiting")return false;
    flow.stage="exchanging";
    try{
      const code=params.get("code");
      if(params.has("error")||!code||code.length>4096)throw Error();
      const {id,secret}=config(flow.kind);
      const response=await fetcher("https://oauth2.googleapis.com/token",{
        method:"POST",redirect:"error",signal:AbortSignal.timeout(15000),
        body:new URLSearchParams({client_id:id,client_secret:secret,code,code_verifier:flow.verifier,redirect_uri:redirect,grant_type:"authorization_code"})
      });
      if(!response.ok)throw Error();
      const value=await response.json();
      const allowed=new Set(String(value.scope).split(" "));
      if(!flow.scopes.slice(2).every(s=>allowed.has(s))||typeof value.refresh_token!=="string"||!value.refresh_token||
          typeof value.access_token!=="string"||!value.access_token)throw Error();
      const identity=await fetcher("https://openidconnect.googleapis.com/v1/userinfo",{
        headers:{Authorization:"Bearer "+value.access_token},redirect:"error",signal:AbortSignal.timeout(15000)
      });
      if(!identity.ok)throw Error();
      const account=await identity.json();
      if(account.email_verified!==true||typeof account.email!=="string"||!account.email.includes("@")||
         clock()>=flow.expires||flows.get(params.get("state"))!==flow)throw Error();
      flow.email=account.email;
      flow.refresh=value.refresh_token;
      flow.stage="review";
      return true;
    }catch{flow.stage="failed";return false}
    finally{delete flow.verifier}
  }
  return {route,callback,credentials};
}
