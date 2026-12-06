// US National Weather Service public forecast, restricted to fixed provider endpoints.
const fail=(message,status=400)=>Object.assign(Error(message),{status});
const str=(v,n)=>String(v??"").replace(/\s+/g," ").trim().slice(0,n);
async function get(url,fetcher){
 const r=await fetcher(url,{headers:{Accept:"application/geo+json","User-Agent":"CompassLifeOS/1.3 (https://github.com/7y4ggpgf49-sys/compass-life-zero.)"},redirect:"error",signal:AbortSignal.timeout(12000)});
 if(!r.ok)throw fail("NWS forecast unavailable (HTTP "+r.status+")",502);
 return r.json();
}
export async function nwsForecast(b,fetcher=fetch){
 if(!b||!Number.isFinite(b.lat)||!Number.isFinite(b.lon)||b.lat<18||b.lat>72||b.lon< -180||b.lon> -60)throw fail("Enter approximate US location coordinates");
 const lat=Math.round(b.lat*100)/100,lon=Math.round(b.lon*100)/100;
 const p=await get("https://api.weather.gov/points/"+lat.toFixed(2)+","+lon.toFixed(2),fetcher);
 const url=p.properties?.forecast;
 if(typeof url!=="string"||!/^https:\/\/api\.weather\.gov\/gridpoints\/[A-Z]{3}\/\d{1,4},\d{1,4}\/forecast$/.test(url))throw fail("No supported forecast grid",502);
 const a=await get(url,fetcher),periods=Array.isArray(a.properties?.periods)?a.properties.periods.slice(0,6):[];
 if(!periods.length)throw fail("No forecast periods available",502);
 const place=p.properties?.relativeLocation?.properties;
 return {source:"National Weather Service",sourceUrl:url,place:str([place?.city,place?.state].filter(Boolean).join(", "),120)||"Requested forecast area",retrieved:new Date().toISOString(),updated:str(a.properties?.updated||a.properties?.updateTime,50),periods:periods.map(v=>({name:str(v.name,50),start:str(v.startTime,50),temperature:Number.isFinite(v.temperature)?v.temperature:null,unit:str(v.temperatureUnit,8),short:str(v.shortForecast,180),detail:str(v.detailedForecast,600)}))};
}
