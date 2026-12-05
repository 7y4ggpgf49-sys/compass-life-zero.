/* Bound request bursts without retaining client addresses indefinitely. */
export function createLimiter({windowMs=60000,max=120,limit=1000,clock=Date.now}={}){
 const map=new Map();return function permit(id){const now=clock();for(const [k,v] of map){if(v.until<=now)map.delete(k)}
 let item=map.get(id);if(!item){if(map.size>=limit)return false;item={count:0,until:now+windowMs};map.set(id,item)}
 if(item.count>=max)return false;item.count++;return true};
}
export function validOrigin(value,allowLocal=false){try{const u=new URL(value);return !u.username&&!u.password&&!u.search&&!u.hash&&u.pathname==="/"&&(u.protocol==="https:"||(allowLocal&&u.protocol==="http:"&&["127.0.0.1","localhost"].includes(u.hostname)))&&u.origin===value}catch{return false}}
