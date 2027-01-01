// Transaction reads are staged outside the shared state writer. Do not commit
// a cursor until every page and every account has been checked.
const issue = (message,status=502)=>Object.assign(Error(message),{status});
const validID = value=>typeof value==="string" && value.length>0 && value.length<=500;
const validDay = day=>typeof day==="string" && /^\d{4}-\d{2}-\d{2}$/.test(day) &&
  Number.isFinite(Date.parse(day)) && new Date(day).toISOString().slice(0,10)===day;

export function validBankMode(item, mode) {
  // Older records predate explicit mode information. Standard Plaid keys
  // encode their environment. Never relabel cached sandbox data as production.
  const legacy = /^access-(production|sandbox|development)-/.exec(item?.token)?.[1];
  return !!item && (item.mode ?? legacy)===mode && (!legacy || legacy===mode);
}

export function assertUnchanged(original,current) {
  if (original.length!==current.length || original.some((item,index)=>{
    const next = current[index];
    return item.id!==next.id || item.token!==next.token || item.cursor!==next.cursor;
  })) throw issue("Bank links or revisions changed. Review the accounts and retry.",409);
}

function apply(map,page,replaced) {
  if (!Array.isArray(page?.added) || !Array.isArray(page.modified) || !Array.isArray(page.removed) ||
      typeof page.next_cursor!=="string" || !page.next_cursor || typeof page.has_more!=="boolean") {
    throw issue("Incomplete transaction response. Previous records preserved.");
  }
  for (const row of [...page.added,...page.modified]) {
    if (!validID(row?.transaction_id) || !validDay(row.date) || !Number.isFinite(row.amount) ||
        typeof row.pending!=="boolean" || (row.iso_currency_code!=null && typeof row.iso_currency_code!=="string")) {
      throw issue("Invalid transaction. Previous records preserved.");
    }
    if (!row.pending && validID(row.pending_transaction_id) && row.pending_transaction_id!==row.transaction_id) {
      replaced.add(row.pending_transaction_id);
      if (map.get(row.pending_transaction_id)?.pending) map.delete(row.pending_transaction_id);
    }
    if (row.pending && replaced.has(row.transaction_id)) continue;
    map.set(row.transaction_id,{
      id:row.transaction_id,date:row.date,amount:row.amount,pending:row.pending,
      currency:row.iso_currency_code??null,name:String(row.merchant_name||row.name||"Transaction").slice(0,180)
    });
  }
  for (const row of page.removed) {
    if (!validID(row?.transaction_id)) throw issue("Invalid transaction removal. Previous records preserved.");
    map.delete(row.transaction_id);
  }
}

export async function syncItem(item,read) {
  for (let attempt=0;attempt<2;attempt++) {
    const replaced=new Set(), seen=new Set();
    const map=new Map(item.transactions.map(t=>[t.id,t]));
    let cursor=item.cursor||"";
    try {
      for (let page=0;page<50;page++) {
        if (seen.has(cursor)) throw issue("Repeated bank cursor. Previous records preserved.");
        seen.add(cursor);
        const result=await read({access_token:item.token,cursor,count:500});
        apply(map,result,replaced);
        cursor=result.next_cursor;
        if(!result.has_more){
          if(map.size>20000)throw issue("History limit exceeded",409);
          return {...item,cursor,transactions:[...map.values()]};
        }
      }
      throw issue("Sync limit reached. No partial changes saved.",409);
    } catch(error) {
      if(attempt || error.providerCode!=="TRANSACTIONS_SYNC_MUTATION_DURING_PAGINATION") throw error;
      // A provider mutation invalidates all pages since the original cursor.
    }
  }
}
