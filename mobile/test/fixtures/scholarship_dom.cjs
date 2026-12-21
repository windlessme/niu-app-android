// Runs the shipped 獎助學金 scripts against SGM2015_01 and the record pages,
// shaped like the school's DOM: #DataGrid rows whose last list cell holds
// the files, a row the school left without a name, and empty anchors.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const s = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));

const cell = (innerText, links = []) => ({innerText, querySelectorAll: sel => sel === 'a[href]' ? links : []});
const row = (cells, header = false) => ({cells, querySelector: sel => header && sel === 'th' ? {} : null});
const link = (innerText, href) => ({innerText, href});
const page = (path, rows, extra = {}) => ({
  location: {hostname: 'acade.niu.edu.tw', pathname: path},
  readyState: 'complete',
  body: {innerText: extra.text || ''},
  getElementById: id => id === 'DataGrid' ? (rows ? {rows} : null) : (extra[id] || null),
});
const run = (script, document, extra = {}) =>
  vm.runInNewContext(script, {window: {document, frames: []}, document, location: document.location, ...extra});

const heads = ['分類', '身分條件', '獎助學金名稱', '金額', '申請資格', '應繳資料', '注意事項', '申請期限', '相關辦法、文件、檔案'];
const list = page('/NIU/Application/SGM/SGM20/SGM2015_01.aspx', [
  row(heads.map(h => cell(h)), true),
  row(['獎學金', '低收入戶,中低收入戶,', '扶輪社獎助學金', ' ', '1.在學學生\n2.成績75分以上', '在學證明', ' ', '2026/11/05 ~ 2027/02/03']
    .map(t => cell(t)).concat(cell('', [link('', ''), link('函、計畫、申請表', 'https://niuosa.niu.edu.tw/a.pdf'),
      link('申請表', 'https://acade.niu.edu.tw/niu/utility/downloadFile.aspx?name=x.pdf'), link('舊連結', 'http://example.com/')]))),
  row([' ', ' ', ' ', ' ', '就讀條件：大三以上', '在學證明正本', '受理網路報名', '2026/08/31 ~ 2026/09/18']
    .map(t => cell(t)).concat(cell('', [link('相關網站', 'https://service.taipower.com.tw/scholarship/')]))),
]);
const data = JSON.parse(run(s.list, list));
assert.equal(data.items.length, 2);
assert.equal(data.items[0]['獎助學金名稱'], '扶輪社獎助學金');
assert.equal(data.items[0]['申請資格'], '1.在學學生\n2.成績75分以上');
assert.equal(data.items[0]['金額'], '');
assert.deepEqual(data.items[0].links, [
  {label: '函、計畫、申請表', url: 'https://niuosa.niu.edu.tw/a.pdf'},
  {label: '申請表', url: 'https://acade.niu.edu.tw/niu/utility/downloadFile.aspx?name=x.pdf'},
]);
assert.equal(data.items[1]['獎助學金名稱'], '');
assert.equal(data.items[1]['申請期限'], '2026/08/31 ~ 2026/09/18');
// Another page, or the grid still missing, reads nothing.
assert.equal(run(s.list, page('/NIU/MainFrame.aspx', [])), null);
assert.equal(run(s.list, page('/NIU/Application/SGM/SGM20/SGM2015_01.aspx', null)), null);

// 我的紀錄: one search, then the grid without the empty-result row.
const storage = new Map();
const sessionStorage = {getItem: k => storage.get(k) ?? null, setItem: (k, v) => storage.set(k, v)};
let clicks = 0;
const year = {value: '115'};
const loanRows = [
  row(['', '學年期', '學號', '姓名', '申貸金額', '審查狀態'].map(h => cell(h)), true),
  row(['詳', '1151', 'B0000000', '王小明', '36,582', '已通過'].map(t => cell(t))),
];
const loans = page('/NIU/Application/SAC/SAC50/SAC5010_01.aspx', loanRows, {
  QUERY_BTN1: {disabled: false, click: () => clicks++}, Q_APP_AYEAR: year,
});
let now = 1000;
const env = {sessionStorage, Date: {now: () => now}};
assert.equal(run(s.recordsExtract, loans, env), null, 'not searched yet');
assert.equal(run(s.recordsPrepare, loans, env), false);
assert.equal(clicks, 1);
assert.equal(year.value, '');
assert.equal(run(s.recordsPrepare, loans, env), false, 'still settling');
now += 2000;
assert.equal(run(s.recordsPrepare, loans, env), true);
assert.equal(clicks, 1, 'searched once');
assert.deepEqual(JSON.parse(run(s.recordsExtract, loans, env)).rows, [
  {'': '詳', '學年期': '1151', '學號': 'B0000000', '姓名': '王小明', '申貸金額': '36,582', '審查狀態': '已通過'},
]);
const none = page('/NIU/Application/SGM/SGM20/SGM2050_01.aspx', [
  row(['學年期'].map(h => cell(h)), true), row([cell('查無符合資料!!')]),
]);
storage.set('niuRecordsQueried:/niu/application/sgm/sgm20/sgm2050_01.aspx', '1');
assert.deepEqual(JSON.parse(run(s.recordsExtract, none, env)).rows, []);
console.log('PASS: 獎助學金 list and records');
