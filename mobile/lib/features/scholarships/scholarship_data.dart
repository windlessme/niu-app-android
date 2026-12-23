import 'dart:convert';
import '../../core/time/taipei.dart';
export 'scholarship_scripts.dart';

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
    DateTime? at(RegExpMatch m) =>
        taipeiInstant(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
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

String scholarshipRecordsInFrames(String script) =>
    '''
(() => {
  function run(w) { try { const value = w.eval(${jsonEncode(script)}); if (value) return value; for (let i = 0; i < w.frames.length; i++) { const result = run(w.frames[i]); if (result) return result; } } catch (_) {} return null; }
  return run(window);
})()
''';
