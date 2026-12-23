// Scripts injected into the school's own pages, kept apart from the
// screens so the DOM fixture checks (tool/) can read them.

/// Second step of the 期中 read, run after the grades are stashed in `mid`:
/// opens 學生查詢當學期預警 in the same session and returns both together.
/// Gives up on the warnings (null) after 20 s rather than hide the grades.
const gradeWarningStage = r'''
const done = warnings => JSON.stringify(Object.assign({}, mid, {warnings}));
const ready = d => d.readyState === 'complete';
const headers = d => Array.from(d.querySelectorAll('#DataGrid tr:first-child > *'), c => clean(c.innerText));
const detail = docs.find(d => /GRD3060_02/i.test(d.URL) && ready(d) && headers(d).includes('期中警示'));
if (detail) {
  const head = headers(detail);
  const rows = Array.from(detail.querySelectorAll('#DataGrid tr')).slice(1).map(tr => {
    const cells = Array.from(tr.children);
    const cell = w => cells[head.indexOf(w)];
    const text = w => cell(w) ? clean(cell(w).innerText) : '';
    const box = w => { const input = cell(w) && cell(w).querySelector('input[type=checkbox]'); return input ? input.checked : text(w) === '是'; };
    return {code: text('課號'), teacher: text('授課教師'), name: text('中文課名'), warned: text('期中警示') === '是', grade: box('期中評量成績'), attendance: box('出席率'), assessment: box('報告/評量'), other: text('其他'), className: text('開課班級')};
  }).filter(r => r.name);
  return done(rows);
}
// viewFrame briefly holds an empty GRD3060_01 too; only the term list has
// a grid.
const list = docs.find(d => /GRD3060_01/i.test(d.URL) && ready(d) && d.querySelector('#DataGrid'));
if (list) {
  // The term list opens its one row by itself; press 詳 if it has not.
  // No row at all means no warnings this term, once the page has settled.
  const open = list.querySelector('#DataGrid [onclick*="doEdit"]');
  if (!list.__niuSeen) list.__niuSeen = Date.now();
  const waited = Date.now() - list.__niuSeen;
  if (!open) { if (waited > 1500) return done([]); }
  else if (!list.__niuOpened && waited > 2500) { list.__niuOpened = true; open.click(); }
} else {
  // The leaf if its folder is open, else the folder; never the same link
  // twice in a run, which would close a folder again.
  const links = docs.flatMap(d => Array.from(d.querySelectorAll('a')));
  for (const label of ['學生查詢當學期預警', '期中預警', '成績及計分冊']) {
    const link = links.find(a => a.textContent.replace(/\s+/g, '') === label);
    if (!link) continue;
    if (link.dataset.niuWarningOpened !== stash.run) { link.dataset.niuWarningOpened = stash.run; link.click(); }
    break;
  }
}
if (Date.now() - stash.at > 20000) return done(null);
return null;
''';
