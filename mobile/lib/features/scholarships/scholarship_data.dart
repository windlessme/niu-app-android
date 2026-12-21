import 'dart:convert';

/// One entry of 獎助學金列表 (SGM2015_01).
class Scholarship {
  Scholarship.fromJson(Map<String, dynamic> json)
    : category = _text(json['分類']),
      identities = [
        for (final part in _text(json['身分條件']).split(RegExp(r'[,，、]')))
          if (part.trim().isNotEmpty) part.trim(),
      ],
      name = _text(json['獎助學金名稱']),
      amount = _text(json['金額']),
      eligibility = _text(json['申請資格']),
      documents = _text(json['應繳資料']),
      notes = _text(json['注意事項']),
      period = _text(json['申請期限']),
      links = [
        for (final link in json['links'] as List? ?? const [])
          if (link is Map && '${link['url']}'.startsWith('https://'))
            (label: _text(link['label']), url: '${link['url']}'),
      ] {
    final dates = RegExp(
      r'(\d{4})/(\d{1,2})/(\d{1,2})',
    ).allMatches(period).toList();
    DateTime? at(RegExpMatch m) => DateTime.utc(
      int.parse(m[1]!),
      int.parse(m[2]!),
      int.parse(m[3]!),
    ).subtract(const Duration(hours: 8));
    opens = dates.isNotEmpty ? at(dates.first) : null;
    // The last day counts in full, so it closes at the next midnight.
    closes = dates.length > 1
        ? at(dates.last)!.add(const Duration(days: 1))
        : null;
  }

  final String category, name, amount, eligibility, documents, notes, period;
  final List<String> identities;
  final List<({String label, String url})> links;

  /// Taipei midnight of the first day, and of the day after the last.
  late final DateTime? opens, closes;

  /// The school leaves some names blank.
  String get title => name.isEmpty ? '（學校未填名稱）' : name;

  ScholarshipStatus status(DateTime now) {
    final opens = this.opens, closes = this.closes;
    if (closes != null && !now.isBefore(closes)) {
      return ScholarshipStatus.closed;
    }
    if (opens != null && now.isBefore(opens)) {
      return ScholarshipStatus.upcoming;
    }
    if (opens == null && closes == null) return ScholarshipStatus.unknown;
    return ScholarshipStatus.open;
  }

  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return [
      name,
      category,
      eligibility,
      documents,
      notes,
      ...identities,
    ].any((t) => t.toLowerCase().contains(q));
  }

  static String _text(Object? value) {
    final text = value?.toString().replaceAll(' ', ' ').trim() ?? '';
    return text.toLowerCase() == 'null' ? '' : text;
  }
}

enum ScholarshipStatus {
  open('受理中'),
  upcoming('即將開始'),
  unknown('未提供期限'),
  closed('已截止');

  const ScholarshipStatus(this.label);
  final String label;
}

/// Open ones closing soonest first, then those about to open, then the
/// rest, most recently closed first.
List<Scholarship> sortScholarships(List<Scholarship> list, DateTime now) {
  int order(Scholarship s) => s.status(now).index;
  return [...list]..sort((a, b) {
    final group = order(a).compareTo(order(b));
    if (group != 0) return group;
    final status = a.status(now);
    final x = status == ScholarshipStatus.upcoming ? a.opens : a.closes;
    final y = status == ScholarshipStatus.upcoming ? b.opens : b.closes;
    if (x == null || y == null) return x == null ? (y == null ? 0 : 1) : -1;
    return status == ScholarshipStatus.closed ? y.compareTo(x) : x.compareTo(y);
  });
}

/// The rows of one of 我的紀錄's school tables, without the student's own
/// 學號 and 姓名, which the page shows on every row.
class ScholarshipRecords {
  ScholarshipRecords.fromJson(Map<String, dynamic> json)
    : rows = [
        for (final row in json['rows'] as List? ?? const [])
          if (row is Map)
            {
              for (final e in row.entries)
                if (!const {'學號', '姓名', ''}.contains('${e.key}'.trim()) &&
                    '${e.value ?? ''}'.trim().isNotEmpty)
                  '${e.key}'.trim(): '${e.value}'.trim(),
            },
      ];
  final List<Map<String, String>> rows;
}

/// The three school pages behind 我的紀錄.
enum ScholarshipRecordKind {
  applications(
    '獎助學金申請',
    'SGM/SGM20/SGM2050_01.aspx?progcd=SGM2050',
    '目前沒有獎助學金申請紀錄',
  ),
  waivers(
    '學雜費減免補助',
    'SAC/SAC50/SAC5020_01.aspx?progcd=SAC5020',
    '目前沒有減免補助申請紀錄',
  ),
  loans('就學貸款', 'SAC/SAC50/SAC5010_01.aspx?progcd=SAC5010', '目前沒有就學貸款申請紀錄');

  const ScholarshipRecordKind(this.title, this.path, this.empty);
  final String title, path, empty;
  Uri get target => Uri.parse('https://acade.niu.edu.tw/NIU/Application/$path');
  String get page => path.split('/').last.split('?').first.toLowerCase();
}

final scholarshipListTarget = Uri.parse(
  'https://acade.niu.edu.tw/NIU/Application/SGM/SGM20/SGM2015_01.aspx?progcd=SGM2015',
);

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

String scholarshipRecordsInFrames(String script) =>
    '''
(() => {
  function run(w) { try { const value = w.eval(${jsonEncode(script)}); if (value) return value; for (let i = 0; i < w.frames.length; i++) { const result = run(w.frames[i]); if (result) return result; } } catch (_) {} return null; }
  return run(window);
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
