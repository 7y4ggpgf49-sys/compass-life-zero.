/* Bound request bursts without retaining client addresses indefinitely. */
export function createLimiter({windowMs=60000,max=120,limit=1000,clock=Date.now}={}){
 const map=new Map();return function permit(id){const now=clock();for(const [k,v] of map){if(v.until<=now)map.delete(k)}
 let item=map.get(id);if(!item){if(map.size>=limit)return false;item={count:0,until:now+windowMs};map.set(id,item)}
 if(item.count>=max)return false;item.count++;return true};
}
export function validOrigin(value,allowLocal=false){try{const u=new URL(value);return !u.username&&!u.password&&!u.search&&!u.hash&&u.pathname==="/"&&(u.protocol==="https:"||(allowLocal&&u.protocol==="http:"&&["127.0.0.1","localhost"].includes(u.hostname)))&&u.origin===value}catch{return false}}

/* Daily counters are persisted by the server's serialized state transaction. */
export function takeDailyQuota(usage,key,max,day){
 if(!usage||typeof usage!=="object"||Array.isArray(usage)||typeof key!=="string"||!/^[a-z0-9-]{1,50}$/.test(key)||!Number.isSafeInteger(max)||max<1||!/^\d{4}-\d{2}-\d{2}$/.test(day))throw Error("Invalid quota configuration");
 const prefix=day+":",id=prefix+key,next=Object.fromEntries(Object.entries(usage).filter(([k,v])=>k.startsWith(prefix)&&Number.isSafeInteger(v)&&v>=0));
 if((next[id]||0)>=max)throw Object.assign(Error("Daily request limit reached"),{status:429});
 next[id]=(next[id]||0)+1;return next;
}
export function readJsonObject(raw){
 let v;try{v=JSON.parse(raw||"{}")}catch{throw Object.assign(Error("Invalid JSON"),{status:400})}
 if(!v||typeof v!=="object"||Array.isArray(v))throw Object.assign(Error("JSON object required"),{status:400});
 return v;
}
