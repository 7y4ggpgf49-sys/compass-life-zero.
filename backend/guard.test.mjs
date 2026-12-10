import test from "node:test";
import assert from "node:assert/strict";
import {createLimiter,validOrigin,takeDailyQuota,readJsonObject} from "./guard.mjs";
test("request bursts bounded and expired buckets removed",()=>{let now=0;const permit=createLimiter({windowMs:100,max:2,limit:2,clock:()=>now});assert.equal(permit("a"),true);assert.equal(permit("a"),true);assert.equal(permit("a"),false);assert.equal(permit("b"),true);assert.equal(permit("c"),false);now=101;assert.equal(permit("c"),true)});
test("HTTPS origin validation",()=>{assert.equal(validOrigin("https://api.example.com"),true);assert.equal(validOrigin("http://api.example.com"),false);assert.equal(validOrigin("https://api.example.com/path"),false);assert.equal(validOrigin("https://user:pass@api.example.com"),false);assert.equal(validOrigin("http://127.0.0.1:8787",true),true)});

test("persistent daily quotas reset only by UTC date and reject over-limit requests",()=>{
 const a=takeDailyQuota({},"groq",2,"2026-12-10");const b=takeDailyQuota(a,"groq",2,"2026-12-10");
 assert.equal(a["2026-12-10:groq"],1);assert.equal(b["2026-12-10:groq"],2);
 assert.throws(()=>takeDailyQuota(b,"groq",2,"2026-12-10"),e=>e.status===429);
 const other=takeDailyQuota(b,"free-backup",1,"2026-12-10");assert.equal(other["2026-12-10:free-backup"],1);
 assert.deepEqual(takeDailyQuota(other,"groq",2,"2026-12-11"),{"2026-12-11:groq":1});
});
test("request parser rejects nonobjects including bank authorization payloads",()=>{
 for(const v of ["null","[]","1","true",'"x"',"{"])assert.throws(()=>readJsonObject(v),e=>e.status===400);
 assert.deepEqual(readJsonObject('{"question":"hello"}'),{question:"hello"});
});
