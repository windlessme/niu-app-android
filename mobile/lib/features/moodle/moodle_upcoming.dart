import 'moodle_repository.dart';
import '../../core/time/taipei.dart';

/// One assignment still to hand in, as listed under 即將截止.
class UpcomingAssignment {
  const UpcomingAssignment({
    required this.assignment,
    required this.courseName,
    required this.due,
  });

  /// The `mod_assign_get_assignments` entry; opens the assignment screen.
  final Json assignment;
  final String courseName;
  final DateTime due;
  int get id => number(assignment['id']);
  int get courseId => int.tryParse('${assignment['course']}') ?? 0;
  String get name => plain(assignment['name']);

  /// When late work stops being accepted; null when it never does.
  DateTime? get cutoff {
    final seconds = int.tryParse('${assignment['cutoffdate']}') ?? 0;
    return seconds > 0
        ? DateTime.fromMillisecondsSinceEpoch(seconds * 1000)
        : null;
  }

  UpcomingGroup group(DateTime now) =>
      UpcomingRules.group(due, now, cutoff: cutoff);
}

enum UpcomingGroup {
  late('逾期・還能補交'),
  today('今天'),
  tomorrow('明天'),
  thisWeek('本週'),
  later('之後'),
  closed('已截止・無法繳交');

  const UpcomingGroup(this.label);
  final String label;
}

/// The same rules as the iOS app: assignments due from seven days ago to two
/// weeks ahead that are not submitted, grouped and labelled in Taipei time.
class UpcomingRules {
  const UpcomingRules._();

  static bool inWindow(DateTime due, DateTime now) =>
      !due.isBefore(now.subtract(const Duration(days: 7))) &&
      !due.isAfter(now.add(const Duration(days: 14)));

  static DateTime _taipei(DateTime instant) => taipeiWallClock(instant);

  /// Whole Taipei calendar days from [now]'s date to [due]'s date.
  static int _days(DateTime due, DateTime now) {
    final a = _taipei(now), b = _taipei(due);
    return DateTime.utc(
      b.year,
      b.month,
      b.day,
    ).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
  }

  static UpcomingGroup group(DateTime due, DateTime now, {DateTime? cutoff}) {
    if (due.isBefore(now)) {
      return cutoff != null && !cutoff.isAfter(now)
          ? UpcomingGroup.closed
          : UpcomingGroup.late;
    }
    final days = _days(due, now);
    if (days == 0) return UpcomingGroup.today;
    if (days == 1) return UpcomingGroup.tomorrow;
    // Weeks start on Monday.
    final untilSunday = DateTime.daysPerWeek - _taipei(now).weekday;
    return days <= untilSunday ? UpcomingGroup.thisWeek : UpcomingGroup.later;
  }

  static const _weekdays = ['一', '二', '三', '四', '五', '六', '日'];

  /// The day and time it is due, such as 明天（二）23:59. Midnight reads as
  /// 24:00 of the day before, which is the day students mean.
  static String when(DateTime due, DateTime now) {
    var local = _taipei(due);
    var time =
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
    var days = _days(due, now);
    if (local.hour == 0 && local.minute == 0) {
      local = local.subtract(const Duration(days: 1));
      time = '24:00';
      days--;
    }
    final weekday = '（${_weekdays[local.weekday - 1]}）';
    final day = switch (days) {
      0 => '今天',
      1 => '明天$weekday',
      -1 => '昨天$weekday',
      _ => '${local.month}/${local.day}$weekday',
    };
    // A full-width bracket already sets the time apart.
    return day.endsWith('）') ? '$day$time' : '$day $time';
  }

  /// How long is left, or how late it is: 剩 47 小時, 已逾期 5 天.
  static String countdown(DateTime due, DateTime now) {
    final gap = due.difference(now);
    final span = gap.abs();
    final amount = span.inHours < 1
        ? '${span.inMinutes < 1 ? 1 : span.inMinutes} 分鐘'
        : span.inHours < 48
        ? '${span.inHours} 小時'
        : '${span.inDays} 天';
    return gap.isNegative ? '已逾期 $amount' : '剩 $amount';
  }

  static String deadline(DateTime due, DateTime now) =>
      '${when(due, now)} · ${countdown(due, now)}';

  /// Null when the status does not show this student's attempt (for
  /// example a teacher or a non-participant); the item is then left out.
  static bool? submitted(Json status) {
    final attempt = status['lastattempt'];
    if (attempt is! Map) return null;
    final states = [
      for (final key in ['submission', 'teamsubmission'])
        if (attempt[key] is Map && attempt[key]['status'] is String)
          attempt[key]['status'] as String,
    ];
    if (states.isEmpty ||
        !states.every(
          (s) => const {'new', 'draft', 'reopened', 'submitted'}.contains(s),
        )) {
      return null;
    }
    return states.contains('submitted');
  }
}

/// Loads the not-yet-submitted assignments of [courses] (id → name), soonest
/// first. Statuses are read four at a time.
Future<List<UpcomingAssignment>> loadUpcoming(
  MoodleRepository repository,
  Map<int, String> courses, {
  required DateTime now,
}) async {
  if (courses.isEmpty) return [];
  final candidates = <UpcomingAssignment>[];
  for (final assignment in await repository.assignmentsFor(
    courses.keys.toList(),
  )) {
    final course = int.tryParse('${assignment['course']}');
    final seconds = int.tryParse('${assignment['duedate']}') ?? 0;
    if (course == null || !courses.containsKey(course) || seconds <= 0) {
      continue;
    }
    final due = DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
    if (!UpcomingRules.inWindow(due, now)) continue;
    candidates.add(
      UpcomingAssignment(
        assignment: assignment,
        courseName: courses[course]!,
        due: due,
      ),
    );
  }
  final pending = <UpcomingAssignment>[];
  for (var i = 0; i < candidates.length; i += 4) {
    final batch = candidates.skip(i).take(4);
    final states = await Future.wait(
      batch.map((item) async {
        return UpcomingRules.submitted(await repository.submission(item.id));
      }),
    );
    for (final (item, submitted) in [
      for (final (index, item) in batch.indexed) (item, states[index]),
    ]) {
      if (submitted == false) pending.add(item);
    }
  }
  // Still-open work first; closed ones only as a record at the end.
  pending.sort((a, b) {
    final group = a.group(now).index.compareTo(b.group(now).index);
    if (group != 0) return group;
    final order = a.due.compareTo(b.due);
    return order == 0 ? a.id.compareTo(b.id) : order;
  });
  return pending;
}
