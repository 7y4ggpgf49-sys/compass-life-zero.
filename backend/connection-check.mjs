import {validOrigin} from "./guard.mjs";
// Fixed codes only. Never return environment values or Google account IDs.
export function connectionHints(env) {
 const enabled=k=>env[k]==="true";
 const missing=(...keys)=>keys.some(k=>!env[k]?.trim());
 function google(prefix,flag) {
  if(!enabled(flag))return "disabled";
  if(missing(prefix+"_CLIENT_ID",prefix+"_CLIENT_SECRET")||(prefix==="GOOGLE"&&missing("GOOGLE_CALENDAR_ID")))return "credentials";
  if(!missing(prefix+"_REFRESH_TOKEN"))return "configured";
  if(!enabled("ENABLE_GOOGLE_CONSENT")||!validOrigin(env.BACKEND_ORIGIN))return "redirect";
  return "consent";
 }
 return {
  gmail:google("GMAIL","ENABLE_GMAIL"),calendar:google("GOOGLE","ENABLE_CALENDAR"),
  groq:!enabled("ENABLE_GROQ")?"disabled":missing("GROQ_API_KEY")?"credentials":"configured",
  bank:!enabled("ENABLE_BANK")?"disabled":missing("PLAID_CLIENT_ID","PLAID_SECRET")?"credentials":
   env.PLAID_ENV!=="production"?"sandbox":!enabled("ALLOW_LIVE_BANK")?"liveOff":!validOrigin(env.BACKEND_ORIGIN)?"redirect":"configured",
  credit:!enabled("ENABLE_CREDIT")?"disabled":missing("CREDIT_FEED_URL","CREDIT_FEED_TOKEN")?"credentials":"configured"
 };
}
