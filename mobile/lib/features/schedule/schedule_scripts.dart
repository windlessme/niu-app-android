// Scripts injected into the school's own pages, kept apart from the
// screens so the DOM fixture checks (tool/) can read them.

const scheduleExtractScript = r'''
(() => {
  const docs = [];
  function collect(w) {
    try { docs.push(w.document); for (let i=0;i<w.frames.length;i++) collect(w.frames[i]); } catch (_) {}
  }
  collect(window);
  const table = docs.map(d => d.getElementById('table2')).find(t => t && (t.innerText || '').includes('星期'));
  if (!table) return null;
  return JSON.stringify(Array.from(table.querySelectorAll('tr'), row =>
    Array.from(row.querySelectorAll('td,th'), cell => cell.innerText.trim())));
})()
''';

const scheduleQueryScript = r'''
(() => {
  function query(w) {
    try {
      const d = w.document;
      const url = new URL(d.location.href);
      if (url.hostname === 'acade.niu.edu.tw' && /\/TKE2240_01\.aspx$/i.test(url.pathname)) {
        if (d.readyState !== 'complete') return false;
        const button = d.querySelector('input#QUERY_BTN3');
        if (!button || button.disabled) return false;
        const run = w.__niuAcademicRun;
        if (!run) return false;
        const key = 'niu.schedule.query.' + url.pathname;
        let state = d.__niuScheduleQuery;
        if (!state || state.run !== run) {
          let previous;
          try { previous = JSON.parse(w.sessionStorage.getItem(key)); } catch (_) {}
          state = d.__niuScheduleQuery = {
            run, phase: previous && previous.run === run ? 'settled' : 'idle',
            response: !!(previous && previous.run === run), stable: null,
          };
          if (state.response) w.sessionStorage.removeItem(key);
        }
        const manager = w.Sys && w.Sys.WebForms && w.Sys.WebForms.PageRequestManager.getInstance();
        if (manager && manager.get_isInAsyncPostBack()) return false;
        if (state.phase === 'idle') {
          state.phase = 'pending';
          // This receipt belongs to this load attempt, not a previous refresh or
          // account. Only a replacement document may consume a postback receipt.
          w.sessionStorage.setItem(key, JSON.stringify({run}));
          w.addEventListener('beforeunload', () => { state.leaving = true; });
          if (manager) manager.add_endRequest(() => {
            state.response = true;
            state.phase = 'settled';
            state.stable = null;
            w.sessionStorage.removeItem(key);
          });
          const table = d.getElementById('table2');
          const before = table && table.innerHTML;
          button.click();
          // Some portal variants render synchronously instead of posting back.
          const after = d.getElementById('table2');
          if (after && (after !== table || after.innerHTML !== before)) {
            state.phase = 'settled';
            state.response = true;
            w.sessionStorage.removeItem(key);
          }
          return false;
        }
        if (state.phase !== 'settled' || state.leaving) return false;
        const table = d.getElementById('table2');
        if (!table || !(table.innerText || '').includes('星期')) return false;
        const rows = Array.from(table.querySelectorAll('tr'), row =>
          Array.from(row.querySelectorAll('td,th'), cell => cell.innerText.trim()));
        if (!rows.length || !rows[0].some(cell => cell.includes('星期'))) return false;
        // Empty timetables are valid after a confirmed query response, including
        // header-only responses. Require two identical reads of the settled DOM.
        const value = JSON.stringify(rows);
        if (state.stable !== value) { state.stable = value; return false; }
        return state.response;
      }
      for (let i=0;i<w.frames.length;i++) { if (query(w.frames[i])) return true; }
    } catch (_) {}
    return false;
  }
  return query(window);
})()
''';
