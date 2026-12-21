// Keep the last working offline shell until a complete replacement installs.
(() => {
 const button=document.getElementById("compass-force-update");
 const status=document.getElementById("compass-update-status");
 if(!button)return;
 const worker=navigator.serviceWorker;
 const initial=worker?.controller;
 worker?.addEventListener("controllerchange",()=>{
  if(initial)status.textContent="Update ready. Save your work and reopen Compass.";
 });
 button.addEventListener("click",async()=>{
  button.disabled=true;
  try {
   if(!navigator.onLine)throw Error("Offline. Your installed copy is available.");
   if(!worker)throw Error("Updates require service worker support.");
   const reg=await worker.getRegistration(location.href);
   if(!reg||reg.scope!==new URL("./",location.href).href)throw Error("Offline installation unavailable. Reopen Compass online.");
   status.textContent="Checking for updates…";
   await reg.update();
   const installing=reg.installing||reg.waiting;
   if(installing)await new Promise((resolve,reject)=>{
    const timer=setTimeout(()=>end(false),30000);
    function end(ok){
     clearTimeout(timer);installing.removeEventListener("statechange",check);
     if(ok)resolve();else reject(Error("Update incomplete. Reopen online to retry."));
    }
    function check(){
     if(installing.state==="activated")end(true);
     if(installing.state==="redundant")end(false);
    }
    installing.addEventListener("statechange",check);check();
   });
   if(worker.controller!==initial||installing){
    status.textContent="Update ready. Reopen Compass to use the new release.";
    if(confirm("Reload Compass now? Unsaved form entries will close.")){
     await queue;
     location.reload();
    }
   }else status.textContent="No newer release found.";
  }catch(e){status.textContent=e instanceof TypeError?"Update unavailable. Check your connection.":e.message}
  finally{button.disabled=false}
 });
})();
