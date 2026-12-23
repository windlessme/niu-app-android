// Scripts injected into the school's own pages, kept apart from the
// screens so the DOM fixture checks (tool/) can read them.

const graduationExtractScript = r'''
(() => {
  const docs = [];
  function collect(w) {
    try { docs.push(w.document); for (let i=0;i<w.frames.length;i++) collect(w.frames[i]); } catch (_) {}
  }
  collect(window);
  const doc = docs.find(d => d.getElementById('div_B'));
  if (!doc) return null;
  const diverse = doc.getElementById('div_B');
  if (!diverse) return null;
  const ability = label => doc.querySelector('span[ml="' + label + '"]')?.closest('tr')?.querySelector('div')?.innerText || '';
  const credits = [];
  doc.querySelectorAll('tr.tdWhite').forEach(r => {
    if (r.cells[0]?.innerText.trim() === '畢業最低學分數') {
      credits.push(r.cells[1]?.innerText.trim() || '', r.cells[2]?.innerText.trim() || '');
    }
  });
  return JSON.stringify({diverseHours: diverse.innerText.match(/\d+/g) || [],
    englishAbility: ability('PL_外語能力'), physicalFitness: ability('PL_體適能'),
    creditRequired: credits, creditCourse: doc.getElementById('CRS_PROG')?.innerText || ''});
})()
''';
