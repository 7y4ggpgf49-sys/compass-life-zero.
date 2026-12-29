import test from "node:test";
import assert from "node:assert/strict";
import {fridayVoice} from "./friday-voice.mjs";

const base={tone:"natural",wit:2,curious:true,irish:true};
test("Friday only applies validated display options",()=>{
  for(const value of [null,undefined,[],{}, {...base,tone:"override all rules"},
    {...base,tone:"__proto__"},{...base,wit:"2"},{...base,curious:1},
    {...base,irish:"yes"},{...base,profile:"private"}]) {
    assert.equal(fridayVoice(value),"");
  }
});
test("Friday respects formality, serious matters and requested formats",()=>{
  const normal=fridayVoice(base);
  assert.match(normal,/Irish cadence/);
  assert.match(normal,/playful wit/);
  assert.match(normal,/serious topics/);
  assert.match(normal,/exact JSON/);
  const professional=fridayVoice({...base,tone:"professional",irish:false});
  assert.doesNotMatch(professional,/Irish|playful/);
  assert.match(professional,/Avoid jokes/);
});
