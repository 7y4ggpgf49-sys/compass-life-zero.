import {DatabaseSync} from "node:sqlite";
import {mkdirSync,chmodSync} from "node:fs";
import {dirname,resolve} from "node:path";
export function openVaultDB(path){
 const file=resolve(path);mkdirSync(dirname(file),{recursive:true,mode:0o700});
 const db=new DatabaseSync(file);chmodSync(file,0o600);
 db.exec("PRAGMA journal_mode=DELETE; PRAGMA busy_timeout=5000; CREATE TABLE IF NOT EXISTS vault (id INTEGER PRIMARY KEY CHECK(id=1), revision INTEGER NOT NULL, envelope TEXT NOT NULL, updated TEXT NOT NULL)");
 const get=db.prepare("SELECT revision,envelope,updated FROM vault WHERE id=1");
 const put=db.prepare("INSERT INTO vault(id,revision,envelope,updated) VALUES(1,?,?,?) ON CONFLICT(id) DO UPDATE SET revision=excluded.revision,envelope=excluded.envelope,updated=excluded.updated");
 const fail=(message,status)=>Object.assign(Error(message),{status});
 function read(){const row=get.get();return row?{revision:row.revision,envelope:JSON.parse(row.envelope),updated:row.updated}:{revision:0,envelope:null,updated:null}}
 function write(expected,envelope){if(!Number.isSafeInteger(expected)||expected<0||!validEnvelope(envelope))throw fail("Invalid encrypted snapshot",400);
 db.exec("BEGIN IMMEDIATE");try{const old=read();if(old.revision!==expected)throw fail("Cloud revision changed. Review the remote snapshot before retrying.",409);
 const updated=new Date().toISOString(),revision=expected+1;put.run(revision,JSON.stringify(envelope),updated);db.exec("COMMIT");return {revision,updated}}catch(e){db.exec("ROLLBACK");throw e}}
 function remove(b){if(!b||b.confirm!=="DELETE CLOUD SNAPSHOT"||!Number.isSafeInteger(b.expected)||b.expected<1)throw fail("Deletion confirmation required",400);db.exec("BEGIN IMMEDIATE");try{const old=read();if(old.revision!==b.expected)throw fail("Cloud revision changed",409);const revision=b.expected+1,updated=new Date().toISOString();put.run(revision,"null",updated);db.exec("COMMIT");return {deleted:true,revision}}catch(e){db.exec("ROLLBACK");throw e}}
 return {read,write,delete:remove,close:()=>db.close()};
}
export function validEnvelope(e){return !!e&&e.v===1&&typeof e.iv==="string"&&/^[A-Za-z0-9+/]{16}$/.test(e.iv)&&typeof e.data==="string"&&e.data.length>=24&&e.data.length<=2000000&&/^[A-Za-z0-9+/]+={0,2}$/.test(e.data)&&e.data.length%4===0&&Object.keys(e).length===3}
