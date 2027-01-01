import {connect} from "node:http2";
import {createPrivateKey, sign} from "node:crypto";

export function apnsReady(env) {
  return env.ENABLE_APNS==="true" && /^[A-Z0-9]{10}$/.test(env.APNS_KEY_ID||"") &&
    /^[A-Z0-9]{10}$/.test(env.APNS_TEAM_ID||"") && !!env.APNS_PRIVATE_KEY &&
    ["com.compasslifezero.personal","com.compasslifezero.rebuilt"].includes(env.APNS_BUNDLE_ID);
}
export const validDevice = value => typeof value==="string" && /^(?:[a-f0-9]{2}){16,128}$/.test(value);
const encode = value => Buffer.from(JSON.stringify(value)).toString("base64url");
let cached;
function bearer(env) {
  const now=Math.floor(Date.now()/1000);
  if(cached && now>=cached.time && now-cached.time<2400 && cached.key===env.APNS_KEY_ID && cached.team===env.APNS_TEAM_ID) return cached.token;
  const header=encode({alg:"ES256",kid:env.APNS_KEY_ID});
  const claims=encode({iss:env.APNS_TEAM_ID,iat:now});
  const data=header+"."+claims;
  const key=createPrivateKey(env.APNS_PRIVATE_KEY.replace(/\\n/g,"\n"));
  const token=data+"."+sign("sha256",Buffer.from(data),{key,dsaEncoding:"ieee-p1363"}).toString("base64url");
  cached={key:env.APNS_KEY_ID,team:env.APNS_TEAM_ID,time:now,token};
  return token;
}
export async function sendApple(env,device) {
  if(!apnsReady(env)||!validDevice(device)) throw Error("Apple push unavailable");
  const authorization="bearer "+bearer(env);
  const host=env.APNS_SANDBOX==="true"?"https://api.sandbox.push.apple.com":"https://api.push.apple.com";
  return new Promise((resolve,reject)=>{
    const client=connect(host);
    const timer=setTimeout(()=>finish(504),10000);
    let finished=false;
    function finish(code,indeterminate=true) {
      if(finished)return;
      finished=true;
      clearTimeout(timer);
      client.destroy();
      if(code===200)resolve();
      else reject(Object.assign(Error("Apple delivery failed"),{statusCode:code,indeterminate}));
    }
    client.on("error",()=>finish(502));
    const req=client.request({":method":"POST",":path":"/3/device/"+device,authorization,
      "apns-topic":env.APNS_BUNDLE_ID,"apns-push-type":"alert","apns-priority":"10",
      "apns-expiration":String(Math.floor(Date.now()/1000)+3600)});
    req.on("error",()=>finish(502));
    req.on("response",headers=>finish(headers[":status"],false));
    req.end(JSON.stringify({aps:{alert:{title:"Compass",body:"Your scheduled check-in is ready."},sound:"default"}}));
  });
}
