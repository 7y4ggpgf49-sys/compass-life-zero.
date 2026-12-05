import test from "node:test";
import assert from "node:assert/strict";
import {mkdtempSync,rmSync,readFileSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {randomBytes,createCipheriv,createDecipheriv} from "node:crypto";
import {openVaultDB,validEnvelope} from "./vault-db.mjs";
const key=randomBytes(32),aad=Buffer.from("Compass cloud snapshot v1");
function seal(raw){const iv=randomBytes(12),c=createCipheriv("aes-256-gcm",key,iv);c.setAAD(aad);return {v:1,iv:iv.toString("base64"),data:Buffer.concat([c.update(raw),c.final(),c.getAuthTag()]).toString("base64")}}
function unseal(e,k=key){const data=Buffer.from(e.data,"base64"),d=createDecipheriv("aes-256-gcm",k,Buffer.from(e.iv,"base64"));d.setAAD(aad);d.setAuthTag(data.subarray(-16));return Buffer.concat([d.update(data.subarray(0,-16)),d.final()]).toString()}
test("authenticated encryption and wrong key rejection",()=>{const a=seal("private example");assert.equal(unseal(a),"private example");assert.throws(()=>unseal(a,randomBytes(32)));assert.notEqual(seal("private example").data,a.data)});
test("reject malformed envelope",()=>{assert.equal(validEnvelope({v:1,iv:"bad",data:"abc"}),false);assert.equal(validEnvelope({...seal("sample"),plaintext:"secret"}),false)});
test("SQLite persistence, stale revision protection and ciphertext only",()=>{const dir=mkdtempSync(join(tmpdir(),"compass-test-")),path=join(dir,"vault.sqlite");let db;try{db=openVaultDB(path);assert.equal(db.read().revision,0);const a=seal("private test marker 8139");assert.equal(db.write(0,a).revision,1);assert.throws(()=>db.write(0,seal("stale")),e=>e.status===409);assert.deepEqual(db.read().envelope,a);assert.equal(db.write(1,seal("updated")).revision,2);db.close();db=null;assert.equal(readFileSync(path).includes(Buffer.from("private test marker 8139")),false);db=openVaultDB(path);assert.equal(unseal(db.read().envelope),"updated")}finally{db?.close();rmSync(dir,{recursive:true,force:true})}});

test("Deletion retains monotonic revision and rejects stale writers",()=>{const dir=mkdtempSync(join(tmpdir(),"compass-delete-"));const db=openVaultDB(join(dir,"vault.sqlite"));try{db.write(0,seal("sample"));assert.equal(db.delete({expected:1,confirm:"DELETE CLOUD SNAPSHOT"}).revision,2);assert.equal(db.read().envelope,null);assert.throws(()=>db.write(1,seal("stale")),e=>e.status===409);assert.equal(db.write(2,seal("new")).revision,3)}finally{db.close();rmSync(dir,{recursive:true,force:true})}});
