import {apnsReady,validDevice,sendApple} from './apple-push.mjs';
import test from 'node:test';
import assert from 'node:assert/strict';
test('Apple push requires explicit configuration, a Compass topic and a valid token',async()=>{
 const env={ENABLE_APNS:"true",APNS_TEAM_ID:"0123456789",APNS_KEY_ID:"ABCDEF0123",APNS_PRIVATE_KEY:"fixture",APNS_BUNDLE_ID:"com.compasslifezero.personal"};
 assert.equal(apnsReady(env),true);
 assert.equal(apnsReady({...env,APNS_BUNDLE_ID:"wrong"}),false);
 assert.equal(validDevice("ab".repeat(32)),true);
 assert.equal(validDevice("../devices"),false);
 await assert.rejects(sendApple({},"ab".repeat(32)));
 await assert.rejects(sendApple(env,"bad"));
});
