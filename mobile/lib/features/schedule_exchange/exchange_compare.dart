import '../../core/session/campus_session.dart';
import '../schedule/custom_course_editor.dart';
import '../schedule/course_weeks.dart';
import '../schedule/custom_courses.dart';
import '../schedule/schedule_models.dart';
import '../schedule/schedule_presentation.dart';
import 'schedule_share.dart';

/// The signed-in student's school timetable, when one is saved.
ClassSchedule? exchangeSchoolSchedule(CampusSession session) {
  final cached = session.cachedSchedule;
  if (cached == null || cached.account != session.account) return null;
  try {
    return ClassSchedule.fromRows(cached.rows);
  } on FormatException {
    return null;
  }
}

/// The timetable as the student sees it, custom courses included, so their
/// own commitments count as busy. Compared on this device only.
ClassSchedule? exchangeShownSchedule(CampusSession session) =>
    exchangeSchoolSchedule(session)?.forWeek(
      taipeiToday(),
      weeks: CourseWeekStore.instance.weeksFor(session.account),
      custom: CustomCourseStore.instance.coursesFor(session.account),
    );

ScheduleSharePayload? myComparison(
  ClassSchedule? shown,
  ScheduleShareTerm term,
) {
  if (shown == null || term != ScheduleShareTerm.containing(DateTime.now())) {
    return null;
  }
  return ScheduleSharePayload.fromSchedule(
    shown,
    shareId: ScheduleSharePayload.newShareId(),
    term: term,
    nickname: '我',
    createdAt: DateTime.now(),
    withCustom: true,
  );
}

/// [base]'s free rows with [others], keeping only rows between the first and
/// last period anyone has class: free evenings after everyone's last class
/// are not worth a row.
Set<int> commonFreeSlots(
  ScheduleSharePayload base,
  List<ScheduleSharePayload> others,
) {
  final everyone = [base, ...others];
  final busy = [
    for (final (row, p) in base.periods.indexed)
      if (base.days.any(
        (day) => everyone.any((e) => e.busy(day, p.start, p.end)),
      ))
        row,
  ];
  if (busy.isEmpty) return const {};
  final first = busy.first, last = busy.last;
  return {
    for (final key in base.freeSlots(others))
      if (key % 100 >= first && key % 100 <= last) key,
  };
}

/// 「週二・第 3–4 節・10:10–12:00」 for each run of free periods.
List<String> freeTimeLines(ScheduleSharePayload base, Set<int> keys) {
  String clock(int m) => '${m ~/ 60}:${(m % 60).toString().padLeft(2, '0')}';
  final lines = <String>[];
  for (final day in base.days) {
    final rows = [
      for (var row = 0; row < base.periods.length; row++)
        if (keys.contains(day * 100 + row)) row,
    ];
    for (var i = 0; i < rows.length;) {
      var j = i;
      while (j + 1 < rows.length && rows[j + 1] == rows[j] + 1) {
        j++;
      }
      final from = base.periods[rows[i]], to = base.periods[rows[j]];
      final a = schedulePeriodNumber(from.id), b = schedulePeriodNumber(to.id);
      lines.add(
        '週${'一二三四五六日'[day]}・第 ${a == b ? a : '$a–$b'} 節・${clock(from.start)}–${clock(to.end)}',
      );
      i = j + 1;
    }
  }
  return lines;
}
