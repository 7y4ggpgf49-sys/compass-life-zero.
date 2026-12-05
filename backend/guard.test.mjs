import test from "node:test";
import assert from "node:assert/strict";
import {createLimiter,validOrigin} from "./guard.mjs";
test("request bursts bounded and expired buckets removed",()=>{let now=0;const permit=createLimiter({windowMs:100,max:2,limit:2,clock:()=>now});assert.equal(permit("a"),true);assert.equal(permit("a"),true);assert.equal(permit("a"),false);assert.equal(permit("b"),true);assert.equal(permit("c"),false);now=101;assert.equal(permit("c"),true)});
test("HTTPS origin validation",()=>{assert.equal(validOrigin("https://api.example.com"),true);assert.equal(validOrigin("http://api.example.com"),false);assert.equal(validOrigin("https://api.example.com/path"),false);assert.equal(validOrigin("https://user:pass@api.example.com"),false);assert.equal(validOrigin("http://127.0.0.1:8787",true),true)});
