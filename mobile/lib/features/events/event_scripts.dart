// Scripts injected into the school's own pages, kept apart from the
// screens so the DOM fixture checks (tool/) can read them.

const eventsExtractScript = r'''
(() => {
  if (document.querySelector('input[type="password"]')) return null;
  const container = document.querySelector('.col-md-11.col-md-offset-1.col-sm-10.col-xs-12.col-xs-offset-0');
  if (!container) return null;
  const clean = e => (e?.innerText || '').trim();
  const states = document.querySelectorAll('.row.bg-warning');
  return JSON.stringify(Array.from(container.querySelectorAll('.row.enr-list-sec'), (row, i) => {
    const table = row.querySelector('.table');
    const cell = n => clean(table?.querySelectorAll('tr')[n]?.querySelectorAll('td')[1]);
    const iconText = selector => clean(row.querySelector(selector)?.parentElement);
    const link = row.querySelector('a[href*="/Act/RegData/"],a[href*="/Act/Apply/"]')?.href || '';
    // The 活動編號 paragraph also holds status and 認證 badges: drop them and
    // accept digits only, so a badge never becomes part of the ID.
    const ids = new Set();
    for (const p of row.querySelectorAll('p')) {
      if (p.closest('.modal') || p.closest('.enr-list-sec') !== row) continue;
      const field = p.cloneNode(true);
      field.querySelectorAll('.badge').forEach(b => b.remove());
      const text = field.textContent.normalize('NFKC').trim();
      if (!/^活動編號\s*[:：]/.test(text)) continue;
      ids.add(text.match(/^活動編號\s*[:：]\s*([0-9]{1,20})\s*$/)?.[1] || '');
    }
    const listed = ids.size === 1 ? [...ids][0] : '';
    const serial = listed || link.match(/\/Act\/(?:RegData|Apply)\/(\d+)/)?.[1];
    return {id: serial || '', name: clean(row.querySelector('h3')),
      action: link, targets: iconText('.fa-id-badge'),
      department: (row.querySelector('.enr-list-dep-nam')?.title || '').replace(/^.*?[：:]/, '').trim(),
      status: clean(states[i]?.querySelector('.text-danger.text-shadow')) || clean(row.querySelector('.badge.alert-danger')) || clean(row.querySelector('.btn.btn-danger')),
      time: iconText('.fa-calendar'), location: iconText('.fa-map-marker'),
      people: iconText('.fa-user-plus'), details: cell(3), contact: cell(5),
      remark: cell(7), hours: cell(8), registration: cell(9)};
  }));
})()
''';

/// Presses the school's own 「我要報名」 button inside its checked form.
const eventRegisterScript = r'''
(() => {
  const forms = Array.from(document.forms).filter(f =>
    f.method.toLowerCase() === 'post' && f.querySelector('input[name="__RequestVerificationToken"]'));
  for (const form of forms) {
    const button = Array.from(form.querySelectorAll('button[type="submit"],input[type="submit"],button:not([type])'))
      .find(b => /報名/.test(b.value || b.textContent || '') && !/取消/.test(b.value || b.textContent || ''));
    if (!button || button.disabled) continue;
    // Reply before navigating; the page unload would discard the result.
    setTimeout(() => button.click(), 0);
    return 'submitted';
  }
  return 'missing';
})()
''';

/// Reads the RegData form (field names as used by the school system).
const eventFormReadScript = r'''
(() => {
  const form = Array.from(document.forms).find(f =>
    f.querySelector('input[name="__RequestVerificationToken"]') && f.querySelector('[name="SignId"]'));
  if (!form) return JSON.stringify({ok:false});
  const val = n => form.querySelector('[name="' + n + '"]')?.value ?? '';
  const clean = v => String(v || '').replace(/\s+/g, ' ').trim();
  const radios = n => Array.from(form.querySelectorAll('input[type="radio"][name="' + n + '"]')).map(r => {
    const label = r.id && form.querySelector('label[for="' + r.id + '"]') || r.closest('label');
    return {value: r.value, label: clean(label?.textContent || r.nextSibling?.textContent || r.value), checked: r.checked};
  });
  const info = [];
  for (const input of form.querySelectorAll('input[readonly],input[disabled]')) {
    if (input.type === 'hidden' || !input.value) continue;
    const label = input.id && form.querySelector('label[for="' + input.id + '"]') ||
      input.closest('.form-group')?.querySelector('label');
    if (label) info.push([clean(label.textContent), clean(input.value)]);
  }
  return JSON.stringify({ok:true, tel: val('SignTEL'), email: val('SignEmail'), memo: val('SignMemo'),
    food: radios('Food'), proof: radios('Proof'), info});
})()
''';

/// Presses the school's own cancel button on the RegData page.
const eventCancelScript = r'''
(() => {
  const forms = Array.from(document.forms).filter(f =>
    f.querySelector('input[name="__RequestVerificationToken"]') && f.querySelector('[name="SignId"]'));
  for (const form of forms) {
    const button = Array.from(form.querySelectorAll('button[type="submit"],input[type="submit"],button:not([type])'))
      .sort((a, b) => /取消報名/.test(b.value || b.textContent || '') - /取消報名/.test(a.value || a.textContent || ''))
      .find(b => /取消/.test(b.value || b.textContent || ''));
    if (!button || button.disabled) continue;
    // Reply before navigating; the page unload would discard the result.
    setTimeout(() => button.click(), 0);
    return 'submitted';
  }
  return 'missing';
})()
''';

const eventSessionVerifiedScript = r'''
(() => {
  const url = new URL(location.href);
  return url.origin === 'https://ccsys.niu.edu.tw' &&
    url.pathname.toLowerCase() === '/mvcteam/act/applyme' &&
    document.readyState === 'complete' &&
    !document.querySelector('input[type="password"], #loginLink') &&
    !!document.querySelector('.container.body-content') &&
    !!(document.body?.innerText || '').trim();
})()
''';
