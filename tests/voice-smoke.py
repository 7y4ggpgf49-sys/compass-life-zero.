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
    print(page.evaluate("""async()=>{
      const model=await cvLoadNeural();
      const result=await model.generate('Good morning, Dee.',{voice:'bf_emma',speed:1});
      const blob=result.toBlob(),audio=new Audio(URL.createObjectURL(blob));
      await new Promise((resolve,reject)=>{audio.onended=resolve;audio.onerror=reject;audio.play().catch(reject)});
      if(!(audio.duration>0.2))throw Error('Missing audio');
      return {seconds:audio.duration,bytes:blob.size}
    }"""))
    browser.close()
