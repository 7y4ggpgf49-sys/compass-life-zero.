import test from "node:test";
import assert from "node:assert/strict";
import {googleConsent} from "./google-consent.mjs";
function setup(overrides={}) {
 const state={},changes=[];
 let now=42;
 const env={ENABLE_GOOGLE_CONSENT:"true",BACKEND_ORIGIN:"https://example.org",GMAIL_CLIENT_ID:"id",GMAIL_CLIENT_SECRET:"secret",ENABLE_GMAIL:"true",ENABLE_GMAIL_SEND:"true",...overrides};
 const fetcher=async url=>Response.json(url.endsWith("/token")?
  {access_token:"access",refresh_token:"saved",scope:"https://www.googleapis.com/auth/gmail.readonly"}:
  {email:"user@example.org",email_verified:true});
 const service=googleConsent({env,read:()=>state,mutate:async f=>f(state),changed:k=>changes.push(k),clock:()=>now,fetcher});
 return {...service,state,changes,expire(){now+=600001}};
}
const body={service:"gmail",write:false,confirm:"AUTHORIZE GOOGLE"};
test("Google read-only grants require verified callback and owner review",async()=>{
 const g=setup();
 const {url,request}=await g.route("/google/start",body);
 const params=new URL(url).searchParams;
 assert.equal(params.get("code_challenge_method"),"S256");
 assert.equal(params.get("redirect_uri"),"https://example.org/google/callback");
 assert.ok(!params.has("client_secret"));
 params.set("code","one");
 assert.ok(await g.callback(params));
 assert.equal(await g.callback(params),false);
 assert.equal(g.state.googleLinks,undefined);
 const review=await g.route("/google/review",{...body,request});
 assert.equal(review.stage,"review");
 const approval={...body,request,confirm:"LINK REVIEWED ACCOUNT"};
 await assert.rejects(g.route("/google/approve",approval));
 await g.route("/google/approve",{...approval,email:review.email});
 assert.equal(g.credentials("gmail").GMAIL_REFRESH_TOKEN,"saved");
 assert.equal(g.credentials("gmail").ENABLE_GMAIL_SEND,"false");
 await g.route("/google/disconnect",{...body,email:review.email,confirm:"REMOVE GOOGLE LINK"});
 assert.equal(g.credentials("gmail").GMAIL_REFRESH_TOKEN,undefined);
 assert.deepEqual(g.changes,["gmail","gmail"]);
});
test("Google denies missing send scope, expired requests and managed credentials",async()=>{
 const g=setup();
 const {url,request}=await g.route("/google/start",{...body,write:true});
 const params=new URL(url).searchParams;
 params.set("code","one");
 assert.equal(await g.callback(params),false);
 g.expire();
 await assert.rejects(g.route("/google/review",{...body,request}));
 await assert.rejects(setup({GMAIL_REFRESH_TOKEN:"managed"}).route("/google/start",body));
 await assert.rejects(setup({BACKEND_ORIGIN:"http://example.org"}).route("/google/start",body));
});
