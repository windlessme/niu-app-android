// Scripts injected into the school's own pages, kept apart from the
// screens so the DOM fixture checks (tool/) can read them.

/// A read-only query postback. Its settled table, not a navigation event, is the result.
const leaveQueryPrepare = r'''
(() => {
 const d = document;
 if (!location.pathname.endsWith('/SEC4030_01.aspx')) return false;
 if (!d.__niuLeaveQueried) {
   const button=d.getElementById('QUERY_BTN1');
   if (!button || button.disabled) return false;
   d.__niuLeaveQueried=true;
   button.click(); return false;
 }
 const manager=window.Sys?.WebForms?.PageRequestManager?.getInstance();
 if (manager?.get_isInAsyncPostBack()) return false;
 return !!d.getElementById('DataGrid');
})()
''';

const leaveListExtract = r'''
(() => {
 const table=document.getElementById('DataGrid');
 if (!location.pathname.endsWith('/SEC4030_01.aspx') || !table) return null;
 const clean=v=>String(v||'').replace(/\s+/g,' ').trim();
 const headers=Array.from(table.rows[0]?.cells||[],c=>clean(c.textContent));
 if (!headers.includes('假單序號') || !headers.includes('審核結果')) return null;
 const records=Array.from(table.rows).slice(1).filter(r=>r.cells.length===headers.length).map(r=>Object.fromEntries(headers.map((h,i)=>[h,clean(r.cells[i].textContent)])));
 return JSON.stringify({records,page:clean(document.getElementById('PC_PageNo')?.value),pages:clean(document.getElementById('PC_TotalPage')?.textContent),total:clean(document.getElementById('PC_TotalRow')?.textContent)});
})()
''';

const leaveStatisticsExtract = r'''
(() => {
 const docs=[];function collect(w){try{docs.push(w.document);for(let i=0;i<w.frames.length;i++)collect(w.frames[i]);}catch(_){}}collect(window);
 for(const d of docs){
  const label=d.querySelector('[ml="PL_本學期請假節數統計"]');
  const table=label?.closest('tr')?.querySelector('table');
  if(!table || table.rows.length!==2)continue;
  const labels=Array.from(table.rows[0].cells,c=>c.textContent.trim());
  const values=Array.from(table.rows[1].cells,c=>c.textContent.trim());
  if(labels.length!==values.length)continue;
  return JSON.stringify({periods:Object.fromEntries(labels.map((l,i)=>[l,values[i]])),scope:'本學期'});
 }
 return null;
})()
''';

const leaveDetailExtract = r'''
(() => {
 const docs=[];function collect(w){try{docs.push(w.document);for(let i=0;i<w.frames.length;i++)collect(w.frames[i]);}catch(_){}}collect(window);
 for(const d of docs){
  if(!['/SEC2010_01.aspx','/SEC2010_04.aspx'].some(p=>d.location.pathname.endsWith(p)))continue;
  const fields={};
  for(const label of d.querySelectorAll('span[ml^="PL_"]')){
   const name=label.textContent.trim();
   if(!['申請日期','請假類別','請假日期','本次請假總節數','請假事由','檢附證明文件'].includes(name))continue;
   const cell=label.closest('td')?.nextElementSibling;if(!cell)continue;
   const inputs=Array.from(cell.querySelectorAll('input:not([type="hidden"]):not([type="button"]),textarea,select'));
   fields[name]=(inputs.length?inputs.map(e=>e.tagName==='SELECT'?e.selectedOptions[0]?.text:e.value).join(' '):cell.innerText).trim();
  }
  const periods=Array.from(d.querySelectorAll('table')).filter(t=>t.rows[0]?.textContent.includes('請假節次')).map(t=>Array.from(t.rows,r=>Array.from(r.cells,c=>c.innerText.trim())));
  const code=d.getElementById('H_FORM_CODE')?.value;
  const flow=d.getElementById('H_APPROVE_FLOW_CODE')?.value;
  const group=d.getElementById('H_GROUP_APPLY_NO')?.value;
  const form=d.getElementById('M_FORM_NO')?.value;
  let workflowUrl=null;
  // Group leaves (SEC2010_04) and individual leaves (SEC2010_01) use different flow pages.
  if(code && flow && (group || form)){
    const url=new URL(group?'/NIU/Application/FLO/FLO30/FLO3040_01.aspx':'/NIU/Application/FLO/FLO30/FLO3020_01.aspx',d.location.href);
    url.search=new URLSearchParams(group?{FORM_CODE:code,APPROVE_FLOW_CODE:flow,GROUP_APPLY_NO:group,STAFF_ID:''}:{FORM_CODE:code,APPROVE_FLOW_CODE:flow,FORM_NO:form,STAFF_ID:''}).toString();workflowUrl=url.href;
  }
  return JSON.stringify({fields,periods,workflowUrl});
 }return null;
})()
''';

const leaveWorkflowExtract = r'''
(() => {
 if(location.hostname!=='acade.niu.edu.tw' || !['/NIU/Application/FLO/FLO30/FLO3020_01.aspx','/NIU/Application/FLO/FLO30/FLO3040_01.aspx'].includes(location.pathname))return null;
 const table=document.getElementById('DataGrid');if(!table)return null;
 const clean=v=>String(v||'').replace(/\s+/g,' ').trim();
 const headers=Array.from(table.rows[0]?.cells||[],c=>clean(c.textContent));
 const fields=['簽核狀況','簽核日期','關卡說明','簽核單位'];
 if(!fields.every(f=>headers.includes(f)))return null;
 // Who signed and what they wrote, when the school lists them (as iOS reads).
 const columns=[...fields,...['簽核人','簽核意見'].filter(f=>headers.includes(f))];
 const workflow=Array.from(table.rows).slice(1).filter(r=>r.cells.length===headers.length)
   .map(r=>Object.fromEntries(columns.map(f=>[f,clean(r.cells[headers.indexOf(f)].textContent)])));
 const cells=Array.from(document.querySelectorAll('td'));
 const at=cells.findIndex(c=>clean(c.textContent)==='簽核流程：');
 const workflowName=at<0?'':clean(cells[at+1]?.textContent).replace(/^\d+-\s*/,'');
 return JSON.stringify({workflow,workflowName});
})()
''';
