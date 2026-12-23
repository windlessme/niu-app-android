import 'package:shared_preferences/shared_preferences.dart';

import '../../core/time/campus_date.dart';
import '../academic_calendar/calendar_repository.dart';

/// The semester a timetable belongs to, from the school calendar.
class TimetableTerm {
  const TimetableTerm({
    required this.year,
    required this.semester,
    required this.classesStart,
    required this.classesEnd,
    required this.semesterEnd,
    this.weekEnds = const {},
  });
  final int year, semester;

  /// First class day and the last day of teaching week 18.
  final CampusDate classesStart, classesEnd;

  /// The administrative end (1/31, 7/31), weeks into the break.
  final CampusDate semesterEnd;

  /// Teaching week number → its last day.
  final Map<int, CampusDate> weekEnds;

  String get id => '$year-$semester';

  /// The semester in progress when the timetable was read at [fetchedAt]:
  /// an old timetable never moves on to the next semester by itself.
  static Future<TimetableTerm?> of(
    CalendarRepository calendar,
    DateTime fetchedAt,
  ) async {
    final day = CampusDate.at(fetchedAt);
    for (final year in [day.academicYear, day.academicYear + 1]) {
      try {
        final snapshot = await calendar.load(year);
        for (final semester in snapshot.semesters) {
          if (semester.end.compareTo(day) < 0) continue;
          return TimetableTerm(
            year: year,
            semester: semester.number,
            classesStart: semester.classesStart,
            classesEnd:
                snapshot.lastTeachingDay(semester.number) ?? semester.end,
            semesterEnd: semester.end,
            weekEnds: {
              for (final week in snapshot.weeks)
                if (week.teaching && week.semester == semester.number)
                  week.number!: week.end,
            },
          );
        }
      } catch (_) {}
    }
    return null;
  }
}

/// The span widgets, class reminders and the calendar export run over. It
/// follows the school calendar unless the student picked their own dates.
class SemesterDates {
  const SemesterDates(this.start, this.end, {this.manual = false});

  /// Inclusive ISO dates.
  final String start, end;
  final bool manual;

  static const modeKey = 'schedule.semesterDates';

  static Future<void> remember({required bool manual}) async =>
      (await SharedPreferences.getInstance()).setString(
        modeKey,
        manual ? 'manual' : 'auto',
      );

  /// [savedStart] and [savedEnd] are what the device holds now. Dates the
  /// student chose stay until that semester is over; others are taken from
  /// [term] again, so a new semester or a revised calendar gets through.
  static Future<SemesterDates?> resolve({
    required String? savedStart,
    required String? savedEnd,
    required TimetableTerm? term,
    required DateTime fetchedAt,
  }) async {
    final calendar = term == null
        ? null
        : SemesterDates('${term.classesStart}', '${term.classesEnd}');
    if (savedStart == null || savedEnd == null) return calendar;
    String? mode;
    try {
      mode = (await SharedPreferences.getInstance()).getString(modeKey);
    } catch (_) {}
    // Before 1.11 nothing recorded who set the dates; the old default ran
    // to the administrative end of the semester.
    final followed =
        mode == 'auto' ||
        (mode == null &&
            term != null &&
            savedStart == '${term.classesStart}' &&
            savedEnd == '${term.semesterEnd}');
    final over = savedEnd.compareTo('${CampusDate.at(fetchedAt)}') < 0;
    final saved = SemesterDates(savedStart, savedEnd, manual: !followed);
    return followed || over ? calendar ?? saved : saved;
  }
}
