const roles=new Set(["research","analysis","review"]);
const fail=(message,status=400)=>Object.assign(new Error(message),{status});
export async function coordinateAgents({steps,tools}){
 if(!Array.isArray(steps)||steps.length<1||steps.length>5)throw fail("Provide 1–5 specialist steps");
 const ids=new Set();
 for(const step of steps){
  if(!step||typeof step.id!=="string"||!/^[a-zA-Z0-9_-]{1,32}$/.test(step.id)||ids.has(step.id)||!roles.has(step.role)||typeof step.input!=="string"||!step.input.trim()||step.input.length>1000||!Array.isArray(step.dependsOn)||step.dependsOn.some(id=>!ids.has(id))||typeof tools[step.role]!=="function")throw fail("Invalid specialist step or dependency");
  ids.add(step.id);
 }
 const results=new Map();
 for(const step of steps){
  const dependencies=step.dependsOn.map(id=>results.get(id));
  if(dependencies.some(r=>r.status!=="completed")){results.set(step.id,{id:step.id,role:step.role,status:"blocked"});continue}
  try{
   const output=await tools[step.role]({input:step.input,context:dependencies.map(r=>r.answer).join("\n").slice(0,2000)});
   if(typeof output?.answer!=="string"||!output.answer.trim())throw Error("Empty specialist response");
   results.set(step.id,{id:step.id,role:step.role,status:"completed",answer:output.answer.slice(0,4000),sources:Array.isArray(output.sources)?output.sources.slice(0,10):[]});
  }catch{results.set(step.id,{id:step.id,role:step.role,status:"failed"})}
 }
 return {steps:[...results.values()],complete:[...results.values()].every(r=>r.status==="completed")};
}
