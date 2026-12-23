import '../../core/session/cached_schedule.dart';
import '../schedule/course_weeks.dart';
import '../schedule/custom_courses.dart';
import '../schedule/schedule_models.dart';
import '../schedule/schedule_presentation.dart';
import 'home_screen.dart';
import '../../core/time/taipei.dart';

/// Preserve the record type even when there is no cached timetable.
List<HomeCourse> todayCourses(
  CachedSchedule? schedule, {
  required DateTime now,
  List<CustomCourse> custom = const [],
  CourseWeeks weeks = const CourseWeeks(),
}) {
  if (schedule == null) return const [];
  final taipei = taipeiWallClock(now);
  final minute = taipei.hour * 60 + taipei.minute;
  final result = <HomeCourse>[];
  var lastEnd = 0;
  for (final row in _rows(schedule, taipei, custom, weeks, now)) {
    final times = RegExp(r'(\d{1,2}):(\d{2})').allMatches(row.time).toList();
    if (times.length < 2) continue;
    final start = int.parse(times[0][1]!) * 60 + int.parse(times[0][2]!);
    final end = int.parse(times[1][1]!) * 60 + int.parse(times[1][2]!);
    if (end <= minute) continue;
    final cell = ScheduleCell.parse(row.course);
    // Back-to-back periods of one class are one entry; a break between
    // periods is ten minutes.
    if (result.lastOrNull case final last?
        when last.name == cell?.name &&
            last.room == (cell?.room ?? '') &&
            start - lastEnd <= 20) {
      final from = last.range?.$1 ?? times[0][0]!;
      result.last = HomeCourse(
        name: last.name,
        time: '$from~${times[1][0]}',
        room: last.room,
        current: last.current || start <= minute,
      );
      lastEnd = end;
      continue;
    }
    if (result.length == 2) break;
    result.add(
      HomeCourse(
        name: cell?.name ?? '',
        time: row.time,
        room: cell?.room ?? '',
        current: start <= minute,
      ),
    );
    lastEnd = end;
  }
  return result;
}

/// Today's periods with a course, school cells as text and courses added on
/// this device written the same way (teacher line empty).
List<({String period, String time, String course})> _rows(
  CachedSchedule cached,
  DateTime taipei,
  List<CustomCourse> custom,
  CourseWeeks weeks,
  DateTime now,
) {
  if (custom.isEmpty && !weeks.limited) return cached.today(now: now);
  try {
    final day = scheduleWeekdays[taipei.weekday - 1];
    final merged = ClassSchedule.fromRows(
      cached.rows,
    ).forWeek(taipei, weeks: weeks, custom: custom);
    return [
      for (final period in merged.periods)
        if (period.custom[day] case final course?)
          (
            period: period.label,
            time: period.time,
            course: '-\n${course.name}\n${course.classroom}',
          )
        else if ((period.courses[day] ?? '').trim().isNotEmpty)
          (
            period: period.label,
            time: period.time,
            course: period.courses[day]!,
          ),
    ];
  } on FormatException {
    return cached.today(now: now);
  }
}
