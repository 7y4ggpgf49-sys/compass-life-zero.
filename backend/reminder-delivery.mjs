import {randomUUID} from "node:crypto";

// Persist the handoff before contacting the push gateway. A process restart
// after handoff cannot tell whether a notification was accepted. Keep the
// receipt visible for review and never automatically replay it.
export function recoverDeliveries(state) {
  let changed = false;
  for (const job of state.jobs) {
    if (job.status !== "sending") continue;
    job.status = "unconfirmed";
    delete job.delivery;
    changed = true;
  }
  return changed;
}

export function pendingCount(state) {
  return state.jobs.filter(job=>job.status==="queued" || job.status==="sending").length;
}

export function readyToDeliver(state, job, enabled, now=Date.now()) {
  if (job.status!=="queued" || !(Date.parse(job.due)<=now)) return false;
  const device=state.subs.find(sub=>sub.id===job.sub);
  return !device || enabled(device);
}

export function beginDelivery(state, id, enabled, now=Date.now()) {
  const job=state.jobs.find(item=>item.id===id);
  if (!job || !readyToDeliver(state,job,enabled,now)) return null;
  const device=state.subs.find(sub=>sub.id===job.sub);
  if (!device) {
    job.status="cancelled";
    return null;
  }
  job.status="sending";
  job.delivery=randomUUID();
  job.attempts=(job.attempts||0)+1;
  return {id,delivery:job.delivery,device:structuredClone(device)};
}

function sameRegistration(left,right) {
  if (!left) return false;
  if (right.apple) return left.apple===right.apple;
  return left.value?.endpoint===right.value?.endpoint &&
         left.value?.keys?.p256dh===right.value?.keys?.p256dh &&
         left.value?.keys?.auth===right.value?.keys?.auth;
}

export function finishDelivery(state,claim,statusCode,now=Date.now()) {
  const job=state.jobs.find(item=>item.id===claim.id && item.status==="sending" &&
                                 item.delivery && item.delivery===claim.delivery);
  if (!job) return false;
  delete job.delivery;
  const current=state.subs.find(sub=>sub.id===job.sub);
  if (!Number.isInteger(statusCode) || statusCode<200 || statusCode>599) {
    job.status="unconfirmed";
  } else if (statusCode>=200 && statusCode<300) {
    // Gateway acceptance, never a claim of physical delivery.
    job.status="sent";
  } else if (!sameRegistration(current,claim.device)) {
    job.status="cancelled";
  } else if ([404,410].includes(statusCode)) {
    state.subs=state.subs.filter(sub=>sub.id!==job.sub);
    job.status="expired";
    for (const other of state.jobs) {
      if (other.sub===job.sub && other.status==="queued") {
        other.status="cancelled";
        other.finishedAt=new Date(now).toISOString();
      }
    }
  } else if (job.attempts<3 && [408,429,500,502,503,504].includes(statusCode)) {
    job.status="queued";
    job.due=new Date(now+60000*job.attempts).toISOString();
  } else {
    job.status="failed";
  }
  // The history cap only applies to resolved entries. It must never evict
  // long-dated reminders when many shorter ones have been delivered.
  const resolved=new Set(["cancelled","expired","sent","failed"]);
  if (resolved.has(job.status)) job.finishedAt=new Date(now).toISOString();
  const completedAt=item=>Math.min(now, Date.parse(item.finishedAt??item.due));
  const keep=new Set(state.jobs.filter(item=>resolved.has(item.status) &&
    completedAt(item)>now-7*86400000).sort((a,b)=>a===job?1:b===job?-1:completedAt(a)-completedAt(b)).slice(-200));
  state.jobs=state.jobs.filter(item=>!resolved.has(item.status)||keep.has(item));
  return true;
}

export async function dispatchReminders({state,mutate,enabled,send,now=Date.now,timeoutMs=12000}) {
  const snapshot=state();
  const ids=snapshot.jobs.filter(job=>readyToDeliver(snapshot,job,enabled,now()))
    .sort((a,b)=>Date.parse(a.due)-Date.parse(b.due)).slice(0,10).map(j=>j.id);
  for (const id of ids) {
    const claim=await mutate(next=>beginDelivery(next,id,enabled,now()));
    if (!claim) continue;
    let code,timer;
    try {
      // An idle socket timeout alone does not bound a stalled DNS lookup
      // or a gateway sending headers indefinitely. Never replay a late send.
      const deadline=new Promise(resolve=>{timer=setTimeout(resolve,timeoutMs)});
      code=await Promise.race([send(claim.device),deadline]);
    } catch (error) {
      // Only a real HTTP response establishes a rejection. Timeouts and
      // network failures may occur after the gateway accepted the request.
      if (!error?.indeterminate && error?.statusCode>=400) code=error.statusCode;
    } finally {
      clearTimeout(timer);
    }
    await mutate(next=>finishDelivery(next,claim,code,now()));
  }
}
