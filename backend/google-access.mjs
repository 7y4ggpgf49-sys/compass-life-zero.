// A separate cache per configured consent grant. Duplicate readers share one
// exchange. A late 401 cannot invalidate a newer token from another exchange.
export function googleAccess(exchange, clock = Date.now) {
  let cached, inFlight;
  async function refresh() {
    const value = await exchange();
    if (typeof value?.access_token !== "string" || !value.access_token.trim() ||
        /\s/.test(value.access_token)) {
      throw Object.assign(Error("Google returned invalid authorization."),{status:502});
    }
    const seconds = Number(value.expires_in ?? 300);
    if (!Number.isFinite(seconds) || seconds <= 0) {
      throw Object.assign(Error("Google authorization expired."),{status:502});
    }
    cached = {token:value.access_token,expires:clock()+1000*Math.min(seconds,3600)};
    return cached.token;
  }
  return {
    token() {
      if (cached && cached.expires > clock()+60000) return Promise.resolve(cached.token);
      if (!inFlight) inFlight = refresh().finally(()=>{inFlight=undefined});
      return inFlight;
    },
    invalidate(token) {
      if (cached?.token === token) cached = undefined;
    }
  };
}
