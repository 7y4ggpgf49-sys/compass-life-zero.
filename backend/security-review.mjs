import {randomBytes,createHash,randomUUID} from "node:crypto";

// Supplementary review sessions always require the existing owner authorization.
// Tokens are returned once and held as digests in this process only.
const digest=value=>createHash("sha256").update(value).digest("hex");
const reject=(message,status=403)=>{throw Object.assign(Error(message),{status})};
export function securityReview(clock=Date.now){
 const sessions=new Map(),events=[];
 const groups=new Set(["security","bank","credit","gmail","calendar","agents","research","push","native-vault","vault","chat","model","voice"]);
 function record(path,status){
  const name=path.split("/")[1];
  const group=status===401?"authentication":groups.has(name)?name:"other";
  events.unshift({id:randomUUID(),at:new Date().toISOString(),group,status});
  if(events.length>100)events.pop();
 }
 function route(path,body,state){
  const now=clock();
  for(const [key,expiry] of sessions)if(now>=expiry)sessions.delete(key);
  if(path==="/security/start"){
   if(sessions.size>=16)reject("Too many active reviews. Wait three minutes.",429);
   const session=randomBytes(32).toString("hex"),expires=now+180000;
   sessions.set(digest(session),expires);
   return {session,expires:new Date(expires).toISOString()};
  }
  if(typeof body.session!=="string"||body.session.length!==64)reject("Open a security review.");
  const key=digest(body.session);
  if(!sessions.has(key))reject("Security review expired or revoked.");
  if(path==="/security/close"){
   sessions.delete(key);
   return {closed:true};
  }
  if(path==="/security/revoke-all"){
   if(body.confirm!=="END ALL SECURITY REVIEWS")reject("Confirm ending security reviews.");
   sessions.clear();
   return {closed:true};
  }
  if(path==="/security/vault")return state.nativeVault??{revision:0,envelope:null};
  if(path!=="/security/review")reject("Unknown review action.",404);
  const pending=jobs=>(jobs||[]).filter(job=>["queued","running","sending"].includes(job.status)).length;
  return {active:sessions.size,events,revision:state.nativeVault?.revision??0,
   updated:state.nativeVault?.updated??null,bankLinks:state.items.length,creditRows:state.credit.length,
   subscriptions:state.subs.length,pushJobs:pending(state.jobs),unconfirmedPushJobs:(state.jobs||[]).filter(j=>j.status==="unconfirmed").length,researchJobs:pending(state.researchJobs),
   agentJobs:pending(state.agentJobs)};
 }
 return {record,route};
}
