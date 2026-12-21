"""Place model files in _site/fixture and pass the Chromium path. Serve _site on port 8898."""
import sys
from playwright.sync_api import sync_playwright
with sync_playwright() as api:
    browser=api.chromium.launch(executable_path=sys.argv[1],args=['--no-sandbox','--no-proxy-server','--autoplay-policy=no-user-gesture-required'])
    page=browser.new_page()
    page.on("pageerror",lambda error:print(error))
    page.on("console",lambda m:print(m.text[:200]))
    page.add_init_script("""const orig=window.fetch; window.fetch=(url,opts)=>String(url).startsWith("https://huggingface.co/")?orig("/fixture/"+String(url).split("/").pop(),opts):orig(url,opts)""")
    page.goto('http://127.0.0.1:8898/')
    page.evaluate('async()=>{await navigator.serviceWorker.ready;if(!navigator.serviceWorker.controller)await new Promise(resolve=>navigator.serviceWorker.addEventListener("controllerchange",()=>resolve(),{once:true}))}')
    generate="""async()=>{
      const model=await cvLoadNeural();
      const result=await model.generate('Good morning, Dee.',{voice:'bf_emma',speed:1});
      const blob=result.toBlob(),audio=new Audio(URL.createObjectURL(blob));
      await new Promise((resolve,reject)=>{audio.onended=resolve;audio.onerror=reject;audio.play().catch(reject)});
      if(!(audio.duration>0.2))throw Error('Missing audio');
      return {seconds:audio.duration,bytes:blob.size}
    }"""
    page.context.set_offline(True)
    assert page.evaluate("async()=>{try{await cvLoadNeural();return false}catch{return true}}")
    page.context.set_offline(False)
    print("Recovered from offline import",page.evaluate(generate))
    page.context.set_offline(True)
    page.reload()
    print("Offline reload",page.evaluate(generate))
    browser.close()
