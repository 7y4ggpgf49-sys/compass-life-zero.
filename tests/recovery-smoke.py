"""Run against staged files on port 8898. Network requests to Cloud use an in-memory fixture."""
import sys
from playwright.sync_api import sync_playwright
with sync_playwright() as api:
    browser=api.chromium.launch(executable_path=sys.argv[1],args=['--no-sandbox'])
    page=browser.new_page(viewport={'width':390,'height':844})
    page.set_default_timeout(6000)
    errors=[]
    page.on('pageerror',lambda error:errors.append(str(error)))
    page.on('dialog',lambda d:d.accept('a'*64) if d.type=='prompt' else d.accept())
    page.goto('http://127.0.0.1:8898/')
    page.fill('#password','synthetic test password 123')
    page.click('#unlockbtn')
    page.wait_for_selector('#app')
    page.click('.widget-menu summary')
    page.uncheck('[data-widget=metrics]')
    assert not page.is_visible('.c33-metrics')
    page.evaluate("c36Open('money')")
    page.click('[data-balance=add]')
    for k,v in dict(liquid=1500,assets=300,liabilities=2000,reserve=1200,essentials=800,target=2500,contribution=300).items():
        page.fill('#form [name='+k+']',str(v))
    page.click('#form button.primary')
    page.wait_for_function("c37().balances?.length===1 && !c37Busy")
    assert '-$200.00 net worth' in page.inner_text('#main')
    assert '5 months' in page.inner_text('#main')
    page.evaluate('go("settings")')
    page.fill('.section-search input','compass cloud')
    page.click('summary:text-is("Compass Cloud")')
    page.click('summary:text-is("Encrypted backup history")')
    page.evaluate("""async()=>{
      ccCloudSession={user:{id:"owner"},access_token:'fake',expires_at:Date.now()/1000+3600};ccCloudOwner=S;
      S.settings.water=77;
      const env=await c10Encrypt(c10Snapshot(),await c10ImportKey("a".repeat(64)));
      const snapshot={revision:2,ciphertext:env.data,nonce:env.iv};
      S.settings.water=88;await persist();
      const slots=[];
      ccCloudRequest=async(path,method="GET",body)=>{
        if(path.includes("compass_snapshots"))return [snapshot];
        if(!path.includes("compass_checkpoints"))throw Error("Unexpected request");
        if(method==="POST")slots.push({...body,created_at:new Date().toISOString()});
        return slots;
      };
    }""")
    page.click('[data-cc-cloud=history]')
    page.click('[data-cc-cloud=pin]')
    page.click('[data-cc-cloud=recover]')
    page.wait_for_function('S.settings.water===77 && !ccCloudBusy')
    assert page.evaluate('c37().balances[0].reserve===120000 && !!localStorage.getItem(c7BackupKey) && ccCloudRevision===null')
    page.evaluate("""()=>{
      const jobs=[];
      ccCloudRequest=async(path,method='GET',body)=>{
        if(!path.includes('compass_jobs'))throw Error('Unexpected route');
        if(method==='POST')jobs.push({...body,id:'123',status:'queued'});
        if(method==='PATCH'){
          if(!path.includes('status=eq.queued')||!path.includes('priority=eq.2'))throw Error('Missing stale guard');
          Object.assign(jobs[0],body);
        }
        return structuredClone(jobs);
      }
    }""")
    page.fill('.section-search input','cloud workflows')
    page.click('summary:text-is("Cloud workflows")')
    page.fill('#cc-job-time','2036-05-02T14:00')
    page.select_option('#cc-priority','2')
    page.select_option('#cc-job-repeat','1440')
    page.check('#cc-local-zone')
    page.click('[data-cc-job=add]')
    page.wait_for_function('ccJobs[0]?.priority===2 && !!ccJobs[0]?.zone')
    page.fill('#cc-job-time','2036-05-03T14:00')
    page.select_option('#cc-job-repeat','10080')
    page.click('[data-cc-job=edit]')
    page.wait_for_function('ccJobs[0]?.repeat_minutes===10080 && ccJobs[0].priority===1')
    print("PASS priority, local recurrence and schedule edit with mock transport")
    page.evaluate('go("home")')
    assert not page.is_visible('.c33-metrics')
    page.wait_for_function('!!navigator.serviceWorker.controller')
    page.context.set_offline(True)
    page.click('#compass-force-update')
    assert 'Offline' in page.inner_text('#compass-update-status')
    assert not errors,errors
    print('PASS dashboard, section search, encrypted restore with mock transport, local checkpoint, offline update protection')
    browser.close()
