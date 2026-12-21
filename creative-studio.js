// Local creation tools. They do not call image/AI providers, run supplied code, or upload files.
const c35Types=["business","content","document","code","json"];
function c35Draft(kind,values){
 if(!c35Types.includes(kind))throw Error("Unknown creative template.");
 const title=c34Text(values.title,120),brief=c34Text(values.brief,2000),audience=String(values.audience||"").trim().slice(0,300);
 let body="";
 if(kind==="business"){
  const price=Number(values.price),cost=Number(values.cost),fixed=Number(values.fixed);
  if(![price,cost,fixed].every(Number.isFinite)||[price,cost,fixed].some(n=>n<0||n>1e7))throw Error("Enter nonnegative scenario amounts.");
  const margin=price-cost,units=margin>0?Math.ceil(fixed/margin):null;
  body=[title,"Business planning worksheet","Offer / objective: "+brief,"Target customer: "+(audience||"To define"),"Scenario inputs: selling price "+money(price)+"; variable cost "+money(cost)+"; fixed cost "+money(fixed)+".","Per-unit contribution: "+money(margin),units===null?"Break-even unavailable: contribution is not positive.":"Illustrative break-even: "+units+" units (fixed costs / contribution).","Validation checklist:\n- Interview potential customers.\n- Verify actual costs and legal requirements.\n- Compare alternatives and quote realistic prices.\n- Test a small prototype before committing funds.","Planning template, not predicted revenue or individualized investment advice."].join("\n\n");
 }else if(kind==="content"){
  body=[title,"Content planning worksheet","Subject: "+brief,"Audience: "+(audience||"To define"),"Draft structure:\n1. Hook: state the problem or question.\n2. Demonstration: show one concrete example.\n3. Main point: explain the takeaway in plain language.\n4. Close: ask for the next relevant action.","Production checklist:\n- Capture an opening shot.\n- Capture the key demonstration.\n- Add captions and verify any claims.\n- Review accessibility and rights before publishing.","Draft only. No post is published."].join("\n\n");
 }else if(kind==="document"){
  body=[title,"Purpose",brief,"Audience",audience||"To define","Key points","• Add supporting evidence.\n• Identify constraints.\n• Review factual claims.","Next steps","• Confirm requirements.\n• Assign owners and dates.\n• Review before sharing."].join("\n\n");
 }else if(kind==="code"){
  const safe=JSON.stringify(title),description=brief.replace(/\*\//g,"* /").replace(/\r/g,"");
  body=["// Local JavaScript starter, not executed.","// Requirement: "+description.replace(/\n/g,"\n// "),"const projectName = "+safe+";","function createRecord(input) {","  if (typeof input !== \"string\" || !input.trim()) {","    throw new TypeError(\"A non-empty string is required\");","  }","  return { title: input.trim(), createdAt: new Date().toISOString() };","}","// Example (uncomment in your own development environment):","// console.log(createRecord(projectName));","// TODO: implement the specific requirements, tests and error handling."].join("\n");
 }else{
  const parsed=JSON.parse(brief);
  if(parsed===null||typeof parsed!=="object")throw Error("Enter a JSON object or array.");
  body=JSON.stringify(parsed,null,2);
 }
 if(body.length>10000)throw Error("Draft is too long.");
 return {id:uid(),kind,title,body,day:date()};
}
function c35DraftEditor(kind){const st=S;if(!c35Types.includes(kind))return;form("Create "+({business:"business worksheet",content:"content plan",document:"document draft",code:"code starter",json:"validated JSON"}[kind]),field("Title","title","text","","required maxlength='120'")+'<label>'+(kind==="json"?"JSON object or array":"Goal, brief or requirements")+'<textarea name="brief" required maxlength="2000"></textarea></label>'+(["business","content","document"].includes(kind)?field("Audience or customer","audience","text","","maxlength='300'"):"")+(kind==="business"?field("Illustrative unit price ($)","price","number","0","required min='0' max='10000000' step='.01'")+field("Illustrative unit cost ($)","cost","number","0","required min='0' max='10000000' step='.01'")+field("Illustrative fixed costs ($)","fixed","number","0","required min='0' max='10000000' step='.01'"):"")+'<p class="muted">Generated using a local structured template. No model request, external execution or publishing.</p>',async d=>{if(S!==st)return;const draft=c35Draft(kind,Object.fromEntries(d));await c34Change(x=>{if(x.drafts.length>=20||x.drafts.reduce((n,v)=>n+v.body.length,0)+draft.body.length>120000)throw Error("Creative vault limit. Export and remove old drafts.");x.drafts.push(draft);c34DraftId=draft.id});toast("Draft saved.")})}
function c35Palette(pixels){
 if(!pixels||pixels.length<4||pixels.length%4!==0)throw Error("No usable image pixels.");
 const buckets=new Map();let n=0,red=0,green=0,blue=0,lum=0;
 for(let i=0;i<pixels.length;i+=4){if(pixels[i+3]<128)continue;const r=pixels[i],g=pixels[i+1],b=pixels[i+2];red+=r;green+=g;blue+=b;lum+=.2126*r+.7152*g+.0722*b;n++;const key=[r,g,b].map(v=>Math.min(255,Math.floor(v/32)*32+16)).join(",");buckets.set(key,(buckets.get(key)||0)+1)}
 if(!n)throw Error("Image is fully transparent.");
 const hex=values=>"#"+values.map(v=>Math.max(0,Math.min(255,Math.round(v))).toString(16).padStart(2,"0")).join("");
 return {average:hex([red/n,green/n,blue/n]),brightness:Math.round(lum/n),colors:[...buckets].sort((a,b)=>b[1]-a[1]).slice(0,5).map(([k,count])=>({hex:hex(k.split(",").map(Number)),percent:Math.round(count/n*100)}))};
}
async function c35AnalyzeImage(file){
 if(!file||file.size>10*1024*1024||!["image/jpeg","image/png","image/webp"].includes(file.type))throw Error("Choose a JPEG, PNG or WebP file under 10 MB.");
 if(typeof createImageBitmap!=="function")throw Error("Local image decoder unavailable in this browser.");
 const image=await createImageBitmap(file);
 try{const width=image.width,height=image.height;if(width*height>40000000||!width||!height)throw Error("Photo exceeds the 40 megapixel local limit.");
  const canvas=document.createElement("canvas");canvas.width=64;canvas.height=64;const ctx=canvas.getContext("2d",{willReadFrequently:true});if(!ctx)throw Error("Canvas unavailable");
  ctx.drawImage(image,0,0,64,64);return {name:String(file.name).slice(0,120),width,height,bytes:file.size,...c35Palette(ctx.getImageData(0,0,64,64).data)};
 }finally{image.close()}
}
const c35Formats={square:[1080,1080],story:[1080,1920],landscape:[1200,675]};
const c35Themes={gold:["#111317","#e2bf76","#f6f0e5"],mono:["#111317","#aeb8c5","#f5f5f5"],forest:["#101b17","#8cb79b","#eff5ee"]};
function c35GraphicSpec(v){const title=c34Text(v.title,80),sub=String(v.sub||"").trim().slice(0,140),format=String(v.format),theme=String(v.theme);if(!Object.hasOwn(c35Formats,format)||!Object.hasOwn(c35Themes,theme))throw Error("Invalid visual style");return {title,sub,format,theme}}
function c35Lines(ctx,text,max,maxLines){const out=[];let line="";for(let word of text.split(/\s+/)){while(ctx.measureText(word).width>max&&word.length>1){let cut=word.length;while(cut>1&&ctx.measureText(word.slice(0,cut)).width>max)cut--;if(line){out.push(line);line=""}out.push(word.slice(0,cut));word=word.slice(cut)}if(!word)continue;const next=(line?line+" ":"")+word;if(ctx.measureText(next).width>max&&line){out.push(line);line=word}else line=next}if(line)out.push(line);if(out.length>maxLines){const a=out.slice(0,maxLines);a[maxLines-1]=a[maxLines-1].slice(0,-1)+"…";return a}return out}
function c35Draw(canvas,spec){
 const [w,h]=c35Formats[spec.format],[bg,accent,ink]=c35Themes[spec.theme];canvas.width=w;canvas.height=h;const c=canvas.getContext("2d");if(!c)throw Error("Canvas unavailable");
 c.fillStyle=bg;c.fillRect(0,0,w,h);const g=c.createRadialGradient(w*.82,h*.18,8,w*.82,h*.18,w*.76);g.addColorStop(0,accent+"44");g.addColorStop(1,bg+"00");c.fillStyle=g;c.fillRect(0,0,w,h);
 c.strokeStyle=accent;c.lineWidth=2;c.strokeRect(w*.055,h*.055,w*.89,h*.89);
 for(let n=0;n<4;n++){c.globalAlpha=.12+n*.04;c.beginPath();c.arc(w*.82,h*.19,w*(.12+n*.055),0,Math.PI*2);c.stroke()}c.globalAlpha=1;
 c.fillStyle=accent;c.font="600 "+Math.round(w*.034)+"px system-ui";c.fillText("✧",w*.10,h*.14);
 const margin=w*.1,available=w*.8,fs=Math.round(Math.min(w*.09,h*.115)),lineH=fs*1.11;c.font="700 "+fs+"px system-ui";c.fillStyle=ink;
 const lines=c35Lines(c,spec.title,available,4),start=Math.max(h*.28,(h-lines.length*lineH)*.40);lines.forEach((t,i)=>c.fillText(t,margin,start+i*lineH));
 c.font="400 "+Math.round(w*.034)+"px system-ui";c.fillStyle=accent;const ss=c35Lines(c,spec.sub,available,3),y=start+lines.length*lineH+Math.round(w*.05);ss.forEach((t,i)=>{if(y+i*w*.043<h*.9)c.fillText(t,margin,y+i*w*.043)});
 return canvas;
}
function c35GraphicEditor(){const st=S;form("Create a local graphic",field("Headline","title","text",c34Graphic?.title||"","required maxlength='80'")+field("Subtitle","sub","text",c34Graphic?.sub||"","maxlength='140'")+'<label>Format<select name="format"><option value="square">Square post</option><option value="story">Story</option><option value="landscape">Landscape</option></select></label><label>Theme<select name="theme"><option value="gold">Gold</option><option value="mono">Monochrome</option><option value="forest">Forest</option></select></label><p class="muted">Original procedural graphic, not a generative AI image.</p>',async d=>{if(S!==st)return;c34Graphic=c35GraphicSpec(Object.fromEntries(d));render()})}
function c35DownloadGraphic(){if(!c34Graphic)throw Error("Create a graphic first.");const canvas=document.createElement("canvas");c35Draw(canvas,c34Graphic);canvas.toBlob(blob=>{if(!blob||!S)return;const url=URL.createObjectURL(blob),a=document.createElement("a");a.href=url;a.download="compass-graphic.png";a.click();setTimeout(()=>URL.revokeObjectURL(url),3000)},"image/png")}
function c35CreativePanel(){
 const drafts=c34().drafts.slice().reverse(),a=c34ImageInfo;return '<section class="card"><h2>Creative drafts</h2><p>Generate structured local drafts and export them. No model subscription or code execution.</p><div class="c34-template-grid">'+[["business","Business plan"],["content","Content plan"],["document","Document"],["code","Code starter"],["json","JSON validator"]].map(([id,t])=>'<button class="c34-template" data-c35="draft" data-kind="'+id+'"><strong>'+t+'</strong><span>Create ›</span></button>').join("")+'</div>'+cxList(drafts,d=>'<details class="list" '+(d.id===c34DraftId?"open":"")+'><summary>'+esc(d.title+" · "+d.kind)+'</summary><pre class="c35-draft">'+esc(d.body)+'</pre><div class="c34-actions"><button data-c35="export" data-id="'+esc(d.id)+'">Export '+(d.kind==="code"?"JS":d.kind==="json"?"JSON":"text")+'</button>'+(!["code","json"].includes(d.kind)?'<button data-c35="docx" data-id="'+esc(d.id)+'">Export Word</button>':"")+'<button data-c35="remove" data-id="'+esc(d.id)+'">Remove</button></div></details>',"No creative drafts yet.")+'</section><section class="card"><h2>Graphic maker</h2><p>Create an original title card for photography, a business or content. Preview and export PNG locally.</p><button class="primary" data-c35="graphic">Create graphic</button>'+(c34Graphic?'<canvas id="c35-canvas" class="c35-preview" role="img" aria-label="'+esc(c34Graphic.title)+'"></canvas><button data-c35="downloadGraphic">Download PNG</button>':"")+'</section><section class="card"><h2>Photo analysis</h2><p>Inspect image dimensions, file size, sampled brightness and color palette. Files are never uploaded or stored. Semantic image understanding needs a vision model.</p><label>Choose photo<input id="c35-photo" type="file" accept="image/png,image/jpeg,image/webp"></label>'+(a?'<div class="list"><strong>'+esc(a.name)+'</strong><p>'+esc(a.width+" × "+a.height+" px · "+(a.bytes/1024/1024).toFixed(2)+" MB · brightness "+a.brightness+"/255")+'</p><div class="c35-palette">'+a.colors.map(v=>'<div><span style="background:'+v.hex+'"></span><small>'+esc(v.hex+" "+v.percent+"%")+'</small></div>').join("")+'</div><button data-c35="clearPhoto">Clear analysis</button></div>':"")+'</section><section class="card"><h2>Document analysis</h2><p>Read supported PDF, Word, spreadsheet and text extracts with existing document tools.</p><div class="c34-actions"><button data-c15-jump="assistant" data-c15-section="Document workspace">Open document workspace</button><button data-c15-jump="assistant" data-c15-section="Encrypted text library">Text library</button></div></section>';
}
const c35Render=render;render=function(){c35Render();if(!S||page!=="studio"||c34Tab!=="creative")return;const canvas=$("c35-canvas");if(canvas?.getContext&&c34Graphic)try{c35Draw(canvas,c34Graphic)}catch{}};
document.addEventListener("change",async e=>{if(!S||e.target.id!=="c35-photo")return;const st=S,file=e.target.files?.[0];if(!file)return;try{const info=await c35AnalyzeImage(file);if(S===st){c34ImageInfo=info;render()}}catch{if(S===st)toast("Unable to analyze this photo locally.")}});
document.addEventListener("click",async e=>{const b=e.target.closest("[data-c35]");if(!S||!b)return;const st=S,d=c34().drafts.find(v=>v.id===b.dataset.id);try{switch(b.dataset.c35){
 case "draft":c35DraftEditor(b.dataset.kind);break;
 case "export":if(d)c19Download("compass-draft."+(d.kind==="code"?"js":d.kind==="json"?"json":"txt"),d.body,"text/plain;charset=utf-8");break;
 case "docx":if(d&&!["code","json"].includes(d.kind))c19Download("compass-draft.docx",c22Docx({title:d.title,date:d.day,body:d.body}),"application/vnd.openxmlformats-officedocument.wordprocessingml.document");break;
 case "remove":if(d&&confirm("Remove this saved local draft?"))await c34Change(x=>{x.drafts=x.drafts.filter(v=>v.id!==d.id)});break;
 case "graphic":c35GraphicEditor();break;
 case "downloadGraphic":c35DownloadGraphic();break;
 case "clearPhoto":c34ImageInfo=null;render();break;
 }}catch{if(S===st)toast("Creative tool could not complete that operation.")}});
