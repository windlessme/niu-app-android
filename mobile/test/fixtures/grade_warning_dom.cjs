// Runs the shipped 期中 extract script through its two steps: the grades
// page (GRD5131), then 學生查詢當學期預警 (GRD3060) opened from the menu.
// Reasons on the warning page are disabled checkboxes, not text.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const s = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));

const cell = (text, checked) => ({
  innerText: text,
  querySelector: sel => sel === 'input[type=checkbox]' && checked !== undefined ? {checked} : null,
  querySelectorAll: () => [],
});
const tr = cells => ({children: cells, querySelectorAll: sel => sel === 'td' ? cells : []});
// Header rows hold <th> cells, which a 'td' query does not return.
const th = cells => ({children: cells, querySelectorAll: () => []});
const page = (url, rows, extra = {}) => {
  const head = rows[0];
  return {
    URL: url, readyState: 'complete', body: {innerText: ''},
    querySelector: sel => extra[sel] || null,
    querySelectorAll: sel => sel === '#DataGrid tr:first-child > *' ? head.children
      : sel === '#DataGrid tr' ? rows
      : sel === 'a' ? extra.links || [] : [],
  };
};
const grades = page('https://acade.niu.edu.tw/NIU/Application/GRD/GRD51/GRD5131_02.aspx', [
  th(['序號', '學年', '學期', '選別', '課程名稱', '成績'].map(t => cell(t))),
  tr(['1', '115', '1', '必修', '程式設計', '68.00'].map(t => cell(t))),
  tr(['2', '115', '1', '必修', '普通物理', '未上傳'].map(t => cell(t))),
]);
const clicks = [];
const link = text => ({textContent: text, dataset: {}, click: () => clicks.push(text)});
const menu = page('https://acade.niu.edu.tw/NIU/Menutree.aspx', [tr([])], {
  links: [link('成績及計分冊'), link('期中預警'), link('學生查詢當學期預警')],
});
const header = ['序號', '課號', '授課教師', '中文課名', '期中警示', '期中評量成績', '出席率', '報告/評量', '其他', '開課班級'];
const warning = page('https://acade.niu.edu.tw/NIU/Application/GRD/GRD30/GRD3060_02.aspx', [
  th(header.map(t => cell(t))),
  tr([cell('1'), cell('A0001'), cell('甲老師'), cell('程式設計'), cell(''), cell('', false), cell('', false), cell('', false), cell(' '), cell('資工一')]),
  tr([cell('2'), cell('A0002'), cell('乙老師'), cell('普通物理'), cell('是'), cell('', true), cell('', false), cell('', true), cell('缺交作業'), cell('資工一')]),
]);
const listUrl = 'https://acade.niu.edu.tw/NIU/Application/GRD/GRD30/GRD3060_01.aspx?progcd=GRD3060';
const emptyList = page(listUrl, [th([cell('學年期')])], {'#DataGrid': {}});
// While loading, viewFrame holds a GRD3060_01 with no grid at all.
const blank = page(listUrl, [th([])]);

function run(window, docs) {
  window.document = docs[0];
  window.frames = docs.slice(1).map(document => ({document, frames: {length: 0}}));
  window.frames.length = docs.length - 1;
  const context = vm.createContext({window, JSON, Array, String, Object, Date});
  const out = vm.runInContext(s.midterm, context);
  return out ? JSON.parse(out) : null;
}

// Step 1: grades stashed, the warning menu opened; no result yet.
const window = {__niuAcademicRun: 'run-1'};
assert.equal(run(window, [menu, grades]), null);
assert.deepEqual(clicks, ['學生查詢當學期預警']);
assert.equal(run(window, [menu]), null);
assert.deepEqual(clicks, ['學生查詢當學期預警'], 'the same link is not pressed twice');

// Step 2: the warning page answers with both together.
const value = run(window, [menu, warning]);
assert.equal(value.rows.length, 2);
assert.equal(value.rows[0][5], '68.00');
assert.equal(value.warnings.length, 2);
assert.deepEqual(value.warnings[1], {
  code: 'A0002', teacher: '乙老師', name: '普通物理', warned: true,
  grade: true, attendance: false, assessment: true, other: '缺交作業', className: '資工一',
});
assert.equal(value.warnings[0].warned, false);
assert.equal(value.warnings[0].other, '');

// The blank placeholder is not a term list without warnings.
const loading = {__niuAcademicRun: 'run-4'};
assert.equal(run(loading, [menu, grades]), null);
assert.equal(run(loading, [menu, blank]), null);
assert.equal(run(loading, [menu, warning, blank]).warnings.length, 2);

// No warning data this term: an empty list once the page has settled.
const quiet = {__niuAcademicRun: 'run-2'};
assert.equal(run(quiet, [menu, grades]), null);
assert.equal(run(quiet, [menu, emptyList]), null);
emptyList.__niuSeen -= 2000;
assert.deepEqual(run(quiet, [menu, emptyList]).warnings, []);

// The warning page never comes: grades alone after 20 s.
const slow = {__niuAcademicRun: 'run-3'};
assert.equal(run(slow, [menu, grades]), null);
slow.__niuMidterm.at -= 21000;
const late = run(slow, [menu]);
assert.equal(late.warnings, null);
assert.equal(late.rows.length, 2);
console.log('PASS: 期中 grades and 期中預警 in one read');
