// Scripts injected into the school's own pages, kept apart from the
// screens so the DOM fixture checks (tool/) can read them.

/// SGM2015_01's #DataGrid: every row a scholarship, the last cell its
/// files and websites.
const scholarshipListExtract = r'''
(() => {
  const docs = [];
  function collect(w) { try { docs.push(w.document); for (let i = 0; i < w.frames.length; i++) collect(w.frames[i]); } catch (_) {} }
  collect(window);
  const doc = docs.find(d => d.location.hostname === 'acade.niu.edu.tw' &&
    d.location.pathname.toLowerCase().endsWith('/sgm2015_01.aspx') && d.getElementById('DataGrid'));
  if (!doc || doc.readyState !== 'complete') return null;
  const clean = v => String(v ?? '').replace(/ /g, ' ').replace(/[ \t]+/g, ' ').replace(/\s*\n\s*/g, '\n').trim();
  const grid = doc.getElementById('DataGrid');
  const rows = [...grid.rows];
  const header = rows.find(r => r.querySelector('th'));
  if (!header) return null;
  const headings = [...header.cells].map(c => clean(c.innerText));
  if (!['獎助學金名稱', '申請期限'].every(h => headings.includes(h))) return null;
  const files = headings.findIndex(h => h.startsWith('相關'));
  const list = rows.filter(r => r !== header && r.cells.length === headings.length).map(r => {
    const item = {};
    headings.forEach((h, i) => { if (i !== files) item[h] = clean(r.cells[i].innerText); });
    item.links = files < 0 ? [] : [...r.cells[files].querySelectorAll('a[href]')]
      .map(a => ({label: clean(a.innerText), url: a.href}))
      .filter(l => l.label && /^https:\/\//.test(l.url));
    return item;
  }).filter(i => Object.values(i).some(v => typeof v === 'string' && v));
  return JSON.stringify({items: list});
})()
''';

/// Clears the year so every year is listed, then runs the page's own
/// search once. The search may reload the page, so the mark that it ran
/// lives in sessionStorage; ready once the page has settled after it.
const scholarshipRecordsPrepare = r'''
(() => {
  const d = document;
  if (!/\/(sgm2050|sac5020|sac5010)_01\.aspx$/i.test(location.pathname)) return false;
  if (d.readyState !== 'complete') return false;
  const key = 'niuRecordsQueried:' + location.pathname.toLowerCase();
  const at = Number(sessionStorage.getItem(key) || 0);
  if (!at) {
    const button = d.getElementById('QUERY_BTN1');
    if (!button || button.disabled) return false;
    for (const id of ['Q_AYEAR', 'Q_APP_AYEAR', 'Q_SMS', 'Q_APP_SMS']) {
      const field = d.getElementById(id);
      if (field) field.value = '';
    }
    sessionStorage.setItem(key, String(Date.now()));
    button.click();
    return false;
  }
  const manager = window.Sys?.WebForms?.PageRequestManager?.getInstance();
  return !manager?.get_isInAsyncPostBack() && Date.now() - at > 1500;
})()
''';

/// Whatever columns the page has, as heading → text, once it has searched.
const scholarshipRecordsExtract = r'''
(() => {
  const d = document;
  if (!/\/(sgm2050|sac5020|sac5010)_01\.aspx$/i.test(location.pathname)) return null;
  if (!sessionStorage.getItem('niuRecordsQueried:' + location.pathname.toLowerCase())) return null;
  const clean = v => String(v ?? '').replace(/ /g, ' ').replace(/\s+/g, ' ').trim();
  const grid = d.getElementById('DataGrid');
  if (!grid) return JSON.stringify({rows: []});
  const rows = [...grid.rows];
  const header = rows.find(r => r.querySelector('th'));
  if (!header) return JSON.stringify({rows: []});
  const headings = [...header.cells].map(c => clean(c.innerText));
  const list = rows.filter(r => r !== header && r.cells.length === headings.length)
    .map(r => Object.fromEntries(headings.map((h, i) => [h, clean(r.cells[i].innerText)])))
    .filter(r => Object.values(r).some(v => v && v !== '查無符合資料!!'));
  return JSON.stringify({rows: list});
})()
''';
