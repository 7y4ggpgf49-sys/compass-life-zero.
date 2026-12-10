// Browser integration fixture: runs the actual pinned PDF.js module and worker.
import * as pdfjs from "./vendor/pdfjs/pdf.mjs";
function samplePDF() {
 const stream="BT /F1 12 Tf 72 720 Td (Compass PDF extraction test) Tj ET";
 const objects=["<< /Type /Catalog /Pages 2 0 R >>","<< /Type /Pages /Kids [3 0 R] /Count 1 >>","<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 5 0 R >> >> /Contents 4 0 R >>","<< /Length "+stream.length+" >>\nstream\n"+stream+"\nendstream","<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>"];
 let file="%PDF-1.4\n",offsets=[0];for(let i=0;i<objects.length;i++){offsets.push(file.length);file+=(i+1)+" 0 obj\n"+objects[i]+"\nendobj\n"}
 const xref=file.length;file+="xref\n0 "+offsets.length+"\n0000000000 65535 f \n"+offsets.slice(1).map(x=>String(x).padStart(10,"0")+" 00000 n \n").join("")+"trailer\n<< /Size "+offsets.length+" /Root 1 0 R >>\nstartxref\n"+xref+"\n%%EOF\n";
 return new TextEncoder().encode(file)
}
let task;
try{
 const baseURL=new URL("./vendor/pdfjs/",document.baseURI);
 pdfjs.GlobalWorkerOptions.workerSrc=new URL("pdf.worker.mjs",baseURL).href;
 task=pdfjs.getDocument({data:samplePDF(),isEvalSupported:false,useWasm:false,disableFontFace:true,useSystemFonts:false,enableXfa:false,stopAtErrors:true,cMapUrl:new URL("cmaps/",baseURL).href,cMapPacked:true,standardFontDataUrl:new URL("standard_fonts/",baseURL).href,wasmUrl:new URL("wasm/",baseURL).href});
 const pdf=await task.promise;if(pdf.numPages!==1)throw Error("Unexpected page count");
 const page=await pdf.getPage(1),text=await page.getTextContent();
 if(!text.items.map(i=>i.str||"").join(" ").includes("Compass PDF extraction test"))throw Error("Expected PDF text missing");
 document.body.dataset.result="pass";document.body.textContent="Actual PDF worker extraction passed";
}catch(e){document.body.dataset.result="fail";document.body.textContent=String(e.message||e)}
finally{if(task)await task.destroy()}
