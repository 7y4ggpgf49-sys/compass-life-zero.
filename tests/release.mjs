import {readFileSync,existsSync,writeFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import assert from 'node:assert/strict';
const base=process.argv[2]||'.';
const read=p=>readFileSync(base+'/'+p,'utf8');
const sw=read('sw.js'),html=read('index.html');
const paths=JSON.parse(sw.match(/const ASSETS=(\[.*?\]);/)[1].replaceAll("'",'"'));
for(const [,asset] of html.matchAll(/(?:src|href)="([\w.-]+\.(?:js|css|webmanifest|png))"/g))
 assert(paths.includes('./'+asset),asset+' missing from offline install');
const hash=createHash('sha256');
for(const path of paths){
 if(path==='./')continue;
 assert(existsSync(base+'/'+path),path+' missing from deployment');
 hash.update(path).update(readFileSync(base+'/'+path));
}
assert(html.includes('· '+sw.match(/CACHE=PREFIX\+'(v\d+)'/)[1]));
if(base==='_site'){
 for(const name of ['engine.mjs','ort-wasm-simd-threaded.jsep.mjs','ort-wasm-simd-threaded.jsep.wasm','ort-wasm-simd-threaded.mjs','ort-wasm-simd-threaded.wasm']){
  hash.update(readFileSync(base+'/vendor/kokoro/'+name));
 }
 const id=hash.update(sw).digest('hex').slice(0,16);
 writeFileSync(base+'/sw.js',sw.replace(/CACHE=PREFIX\+'(v\d+)'/,"CACHE=PREFIX+'$1-"+id+"'"));
 writeFileSync(base+'/index.html',html.replace('· v64','· v64 · '+id.slice(0,7)));
 console.log('Shell build',id);
}
