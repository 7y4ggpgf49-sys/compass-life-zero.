import test from "node:test";
import assert from "node:assert/strict";
import {securityReview} from "./security-review.mjs";

const state={items:[{token:"private"}],credit:[],subs:[],nativeVault:{revision:2,envelope:{combined:"ciphertext"}}};
test("review expires at three minutes and rejects missing or closed credentials",()=>{
 let now=100;
 const {route}=securityReview(()=>now);
 const first=route("/security/start",{}),second=route("/security/start",{});
 assert.throws(()=>route("/security/vault",{},state),{status:403});
 assert.equal(route("/security/review",first,state).active,2);
 assert.equal(route("/security/vault",second,state).revision,2);
 route("/security/close",second);
 assert.throws(()=>route("/security/vault",second,state),{status:403});
 now+=180000;
 assert.throws(()=>route("/security/review",first,state),{status:403});
});
test("review history and sessions are bounded, redacted and revocable",()=>{
 const {record,route}=securityReview();
 const sessions=Array.from({length:16},()=>route("/security/start",{}));
 assert.throws(()=>route("/security/start",{}),{status:429});
 for(let i=0;i<120;i++)record("/bank/private?token=private",200);
 record("/private",401);
 const view=route("/security/review",sessions[0],state);
 assert.equal(view.events.length,100);
 assert.equal(view.events[0].group,"authentication");
 assert.equal(view.bankLinks,1);
 assert.doesNotMatch(JSON.stringify(view),/private|ciphertext|session/);
 assert.throws(()=>route("/security/revoke-all",sessions[0]),{status:403});
 route("/security/revoke-all",{...sessions[0],confirm:"END ALL SECURITY REVIEWS"});
 assert.throws(()=>route("/security/review",sessions[1],state),{status:403});
});
