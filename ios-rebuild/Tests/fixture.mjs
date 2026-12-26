import {webcrypto as crypto, randomUUID} from "node:crypto";
const E = new TextEncoder();
async function derive(pass,s){let p=await crypto.subtle.importKey('raw',E.encode(pass),'PBKDF2',false,['deriveKey']);return crypto.subtle.deriveKey({name:'PBKDF2',salt:s,iterations:600000,hash:'SHA-256'},p,{name:'AES-GCM',length:256},false,['encrypt','decrypt'])}
const salt = crypto.getRandomValues(new Uint8Array(16)), iv = crypto.getRandomValues(new Uint8Array(12))
const state = {v:1, tasks:[{id:randomUUID(),title:"Gym",done:false,date:"2026-12-26"}],goals:[{id:randomUUID(),title:"Photos",progress:1,target:2}],compass:{memories:[{id:randomUUID(),title:"Language",text:"Café"}]}}
const key = await derive("synthetic-only-π",salt)
const data = await crypto.subtle.encrypt({name:"AES-GCM",iv},key,E.encode(JSON.stringify(state)))
const b = x => Buffer.from(x).toString("base64")
console.log(JSON.stringify({v:1,salt:b(salt),iv:b(iv),data:b(data)}))
