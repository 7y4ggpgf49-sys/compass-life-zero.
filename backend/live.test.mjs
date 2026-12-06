import test from "node:test";
import assert from "node:assert/strict";
import {nwsForecast} from "./live.mjs";
const response=a=>({ok:true,json:async()=>a});
test("NWS forecast follows only a fixed weather.gov grid URL",async()=>{const seen=[];const a=await nwsForecast({lat:38.9567,lon:-92.3333},async(url,opts)=>{seen.push(url);assert.equal(opts.redirect,"error");if(seen.length===1)return response({properties:{forecast:"https://api.weather.gov/gridpoints/LSX/10,20/forecast",relativeLocation:{properties:{city:"Example",state:"MO"}}}});return response({properties:{periods:[{name:"Today",temperature:40,temperatureUnit:"F",shortForecast:"Cloudy"}]}})});assert.equal(seen[0],"https://api.weather.gov/points/38.96,-92.33");assert.equal(a.periods[0].temperature,40);assert.equal(a.source,"National Weather Service")});
test("Reject invalid coordinates and provider-supplied arbitrary URLs",async()=>{let calls=0;await assert.rejects(nwsForecast({lat:100,lon:-92},async()=>{calls++}));assert.equal(calls,0);await assert.rejects(nwsForecast({lat:39,lon:-92},async()=>{calls++;return response({properties:{forecast:"https://example.com/secret"}})}));assert.equal(calls,1)});
