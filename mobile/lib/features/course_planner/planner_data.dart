/// 選課試排: next term's courses, gathered from the school's public classroom
/// timetables and syllabi by course-data/scripts/scrape.py.
library;

/// Where the published course lists live; the web version reads the same.
const plannerDataRoot =
    'https://raw.githubusercontent.com/windlessme/niu-app-android/main/course-data/';

/// The shareable plan link; the web planner answers it too.
const plannerLinkHost = 'niu-life.app';

const plannerDays = ['一', '二', '三', '四', '五', '六', '日'];

class CoursePeriod {
  const CoursePeriod(this.id, this.label, this.time);
  final String id, label, time;

  /// 第一節 → 1, 第A節 → A, 特早課 → 早.
  String get short => switch (label) {
    '特早課' => '早',
    _ => id,
  };
}

class CourseSlot {
  const CourseSlot(this.day, this.period, this.room);
  final int day;
  final String period, room;
}

class CatalogCourse {
  CatalogCourse.fromJson(Map<String, dynamic> json)
    : id = '${json['id']}',
      code = _text(json['code']),
      name = _text(json['name']),
      english = _text(json['english']),
      teacher = _text(json['teacher']),
      coTeachers = _text(json['coTeachers']),
      department = _text(json['department']),
      classes = _texts(json['classes']),
      openTo = _texts(json['openTo']),
      slots = [
        for (final s in json['slots'] as List? ?? const [])
          if (s is List && s.length >= 3 && s[0] is int)
            CourseSlot(s[0] as int, '${s[1]}', '${s[2]}'),
      ],
      credits = json['credits'] is num ? json['credits'] as num : null,
      type = _text(json['type']),
      span = _text(json['span']),
      limit = json['limit'] is num ? (json['limit'] as num).toInt() : null,
      enrolled = json['enrolled'] is num
          ? (json['enrolled'] as num).toInt()
          : null,
      englishTaught = json['englishTaught'] == true,
      distance = json['distance'] == true,
      remark = _text(json['remark']),
      objective = _text(json['objective']),
      prerequisite = _text(json['prerequisite']);

  final String id, code, name, english, teacher, coTeachers, department;
  final List<String> classes, openTo;
  final List<CourseSlot> slots;
  final num? credits;

  /// 必修, 選修…
  final String type, span;
  final int? limit, enrolled;
  final bool englishTaught, distance;
  final String remark, objective, prerequisite;

  bool get general =>
      department.contains('通識') || classes.any((c) => c.startsWith('通識'));

  Set<(int, String)> get times => {for (final s in slots) (s.day, s.period)};

  List<String> get rooms => {for (final s in slots) s.room}.toList();

  /// 二 1-3、四 5-6, from the catalog's period order.
  String timeText(List<CoursePeriod> periods) {
    final order = [for (final p in periods) p.id];
    final parts = <String>[];
    for (var day = 1; day <= 7; day++) {
      final ids =
          {
            for (final s in slots)
              if (s.day == day) s.period,
          }.toList()..sort(
            (a, b) => order.indexOf(a).compareTo(order.indexOf(b)),
          );
      if (ids.isEmpty) continue;
      final runs = <String>[];
      var start = 0;
      for (var i = 1; i <= ids.length; i++) {
        final broken =
            i == ids.length ||
            order.indexOf(ids[i]) != order.indexOf(ids[i - 1]) + 1;
        if (!broken) continue;
        final a = _short(periods, ids[start]), b = _short(periods, ids[i - 1]);
        runs.add(start == i - 1 ? a : '$a-$b');
        start = i;
      }
      parts.add('${plannerDays[day - 1]} ${runs.join(',')}');
    }
    return parts.join('、');
  }

  static String _short(List<CoursePeriod> periods, String id) =>
      periods.where((p) => p.id == id).firstOrNull?.short ?? id;

  /// Lower-cased text a search looks through.
  late final String haystack = [
    name,
    english,
    teacher,
    coTeachers,
    code,
    department,
    ...classes,
    ...openTo,
  ].join(' ').toLowerCase();
}

class CourseCatalog {
  CourseCatalog.fromJson(Map<String, dynamic> json)
    : term = '${json['term']}',
      generatedAt = DateTime.tryParse('${json['generatedAt']}'),
      periods = [
        for (final p in json['periods'] as List? ?? const [])
          if (p is Map)
            CoursePeriod('${p['id']}', '${p['label']}', '${p['time']}'),
      ],
      courses = [
        for (final c in json['courses'] as List? ?? const [])
          if (c is Map) CatalogCourse.fromJson(Map<String, dynamic>.from(c)),
      ];

  /// e.g. 1152: 115 學年度第 2 學期.
  final String term;
  final DateTime? generatedAt;
  final List<CoursePeriod> periods;
  final List<CatalogCourse> courses;

  late final Map<String, CatalogCourse> byId = {
    for (final c in courses) c.id: c,
  };

  String get termLabel => term.length == 4
      ? '${term.substring(0, 3)} 學年度第 ${term.substring(3)} 學期'
      : term;

  /// Periods anyone has a class in, keeping 特早課 and the evening only
  /// when used.
  List<CoursePeriod> shownPeriods(Iterable<CatalogCourse> plan) {
    final used = {
      for (final c in plan)
        for (final s in c.slots) s.period,
    };
    return [
      for (final p in periods)
        if (int.tryParse(p.id) case final n? when n >= 1 && n <= 8)
          p
        else if (used.contains(p.id))
          p,
    ];
  }

  List<CatalogCourse> search(
    String query, {
    PlannerFilter filter = const PlannerFilter(),
    Set<(int, String)> busy = const {},
  }) {
    final words = query
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty);
    return [
      for (final c in courses)
        if (words.every(c.haystack.contains) &&
            filter.accepts(c) &&
            (!filter.freeOnly || c.times.intersection(busy).isEmpty))
          c,
    ];
  }
}

class PlannerFilter {
  const PlannerFilter({this.kind, this.day, this.freeOnly = false});

  /// 必修, 選修, 通識, or every course.
  final String? kind;
  final int? day;

  /// Only what fits around the plan.
  final bool freeOnly;

  bool accepts(CatalogCourse c) =>
      (day == null || c.slots.any((s) => s.day == day)) &&
      switch (kind) {
        null => true,
        '通識' => c.general,
        final k => c.type == k && !c.general,
      };

  PlannerFilter copyWith({
    Object? kind = _keep,
    Object? day = _keep,
    bool? freeOnly,
  }) => PlannerFilter(
    kind: kind == _keep ? this.kind : kind as String?,
    day: day == _keep ? this.day : day as int?,
    freeOnly: freeOnly ?? this.freeOnly,
  );
}

const _keep = Object();

/// The slots two or more planned courses share.
Map<(int, String), List<CatalogCourse>> plannerClashes(
  Iterable<CatalogCourse> plan,
) {
  final at = <(int, String), List<CatalogCourse>>{};
  for (final c in plan) {
    for (final t in c.times) {
      (at[t] ??= []).add(c);
    }
  }
  return {
    for (final e in at.entries)
      if (e.value.length > 1) e.key: e.value,
  };
}

/// https://niu-life.app/plan?t=1152&c=A19S67YX.A19S6MQ0
Uri plannerLink(String term, Iterable<String> ids) => Uri.https(
  plannerLinkHost,
  '/plan',
  {'t': term, 'c': ids.join('.')},
);

/// A plan link's term and courses, or null for anything else. Keys are the
/// school's syllabus keys, checked by shape only.
({String term, List<String> ids})? parsePlannerLink(Uri uri) {
  if (uri.userInfo.isNotEmpty || uri.hasPort) return null;
  final web = uri.scheme == 'https' && uri.host == plannerLinkHost;
  final bare = !uri.hasScheme && uri.host.isEmpty;
  if (!web && !bare) return null;
  if (uri.pathSegments.where((s) => s.isNotEmpty).join('/') != 'plan') {
    return null;
  }
  final term = uri.queryParameters['t'] ?? '';
  final ids = (uri.queryParameters['c'] ?? '')
      .split('.')
      .where((s) => s.isNotEmpty)
      .toList();
  if (!RegExp(r'^\d{4}$').hasMatch(term) ||
      ids.isEmpty ||
      ids.length > 40 ||
      !ids.every(RegExp(r'^[A-Z0-9]{4,16}$').hasMatch)) {
    return null;
  }
  return (term: term, ids: ids);
}

String _text(Object? value) {
  final text = value?.toString().trim() ?? '';
  return text == 'null' ? '' : text;
}

List<String> _texts(Object? value) => [
  for (final v in value as List? ?? const [])
    if (_text(v).isNotEmpty) _text(v),
];
