import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../academic_calendar/calendar_providers.dart';
import '../academic_calendar/calendar_repository.dart';
import 'custom_courses.dart';
import 'schedule_models.dart';
import 'schedule_presentation.dart';
import 'semester_dates.dart';

/// How many weeks each school course runs. The school teaches 16+2 weeks and
/// every teacher decides whether the last two are held, which its timetable
/// does not say, so the student sets it here. It never leaves the device.
@immutable
class CourseWeeks {
  const CourseWeeks({
    this.term,
    this.everyCourse = full,
    this.courses = const {},
    this.weekEnds = const {},
  });

  /// The choices, longest first the default.
  static const options = [16, 17, 18];
  static const full = 18;

  /// The semester the choices are for, e.g. `115-1`; null before it is known.
  final String? term;
  final int everyCourse;

  /// [keyOf] a course → its last week, where it differs from [everyCourse].
  final Map<String, int> courses;

  /// Week number → last day, `2026-12-26`.
  final Map<int, String> weekEnds;

  /// A course by name and teacher: it may use several rooms and days.
  static String keyOf(ScheduleCell cell) => '${cell.name}\n${cell.teacher}';

  int weekOf(ScheduleCell cell) => courses[keyOf(cell)] ?? everyCourse;

  /// Whether some course may end before the semester's classes do.
  bool get limited =>
      everyCourse < full || courses.values.any((week) => week < full);

  /// The course's last day, or empty when it runs all semester.
  String lastDayOf(ScheduleCell cell) {
    final week = weekOf(cell);
    return week >= full ? '' : weekEnds[week] ?? '';
  }
}

extension CourseWeeksSchedule on ClassSchedule {
  /// Marks each school course that ends early with its last day.
  ClassSchedule withLastDays(CourseWeeks weeks) => !weeks.limited
      ? this
      : ClassSchedule(days, [
          for (final p in periods)
            p.copyWith(
              lastDays: {
                for (final MapEntry(key: day, value: text) in p.courses.entries)
                  if (ScheduleCell.parse(text) case final cell?)
                    if (weeks.lastDayOf(cell) case final last
                        when last.isNotEmpty)
                      day: last,
              },
            ),
        ]);

  /// Drops school courses already over in the Monday-based week of [date].
  ClassSchedule activeInWeek(DateTime date) {
    if (periods.every((p) => p.lastDays.isEmpty)) return this;
    final monday = DateTime(date.year, date.month, date.day - date.weekday + 1);
    bool over(SchedulePeriod p, String day) {
      final last = p.lastDays[day];
      final index = scheduleWeekdays.indexOf(day);
      return last != null &&
          index >= 0 &&
          CustomCourse.day(
                DateTime(monday.year, monday.month, monday.day + index),
              ).compareTo(last) >
              0;
    }

    return ClassSchedule(days, [
      for (final p in periods)
        p.copyWith(
          courses: {
            for (final e in p.courses.entries)
              if (!over(p, e.key)) e.key: e.value,
          },
        ),
    ]);
  }

  /// The timetable as it stands in the week of [date]: finished courses
  /// gone, the student's own courses in the free slots.
  ClassSchedule forWeek(
    DateTime date, {
    CourseWeeks weeks = const CourseWeeks(),
    List<CustomCourse> custom = const [],
  }) => withLastDays(weeks).activeInWeek(date).withCustomCourses(custom, date);

  /// Every school course once, in timetable order.
  List<ScheduleCell> get distinctCourses {
    final found = <String, ScheduleCell>{};
    for (final day in days) {
      for (final p in periods) {
        final cell = ScheduleCell.parse(p.courses[day]);
        if (cell != null) {
          found.putIfAbsent(CourseWeeks.keyOf(cell), () => cell);
        }
      }
    }
    return found.values.toList();
  }
}

/// The signed-in account's [CourseWeeks], kept on this device like custom
/// courses. Choices from another semester are ignored and then replaced.
class CourseWeekStore extends ChangeNotifier {
  CourseWeekStore({CalendarRepository? calendar}) : _calendar = calendar;
  static final instance = CourseWeekStore();
  static const key = 'courseWeeks.byAccount.v1';

  final CalendarRepository? _calendar;
  String? _account;
  CourseWeeks _weeks = const CourseWeeks();
  int _generation = 0;

  CourseWeeks weeksFor(String? account) =>
      account != null && account == _account ? _weeks : const CourseWeeks();

  Future<Map<String, dynamic>> _all() async {
    try {
      final data = jsonDecode(
        (await SharedPreferences.getInstance()).getString(key) ?? '{}',
      );
      return data is Map<String, dynamic> ? data : {};
    } catch (_) {
      return {};
    }
  }

  /// [fetchedAt] is when the timetable was read, which tells its semester.
  Future<void> load(String? account, DateTime? fetchedAt) async {
    final generation = ++_generation;
    var next = const CourseWeeks();
    if (account != null && fetchedAt != null) {
      final term = await TimetableTerm.of(
        _calendar ?? AppCalendarRepository.shared,
        fetchedAt,
      );
      if (term != null) {
        final saved = (await _all())[account];
        final same = saved is Map && saved['term'] == term.id;
        int? week(Object? v) =>
            CourseWeeks.options.contains(v) ? v as int : null;
        next = CourseWeeks(
          term: term.id,
          everyCourse: (same ? week(saved['all']) : null) ?? CourseWeeks.full,
          courses: {
            if (same && saved['courses'] is Map)
              for (final e in (saved['courses'] as Map).entries)
                '${e.key}': ?week(e.value),
          },
          weekEnds: {
            for (final e in term.weekEnds.entries) e.key: '${e.value}',
          },
        );
      }
    }
    if (generation != _generation) return;
    _set(account, next);
  }

  void _set(String? account, CourseWeeks next) {
    final before = _weeks, changed = _account != account;
    _account = account;
    _weeks = next;
    if (changed ||
        before.term != next.term ||
        before.everyCourse != next.everyCourse ||
        !mapEquals(before.courses, next.courses) ||
        !mapEquals(before.weekEnds, next.weekEnds)) {
      notifyListeners();
    }
  }

  /// One course's last week.
  Future<void> setCourse(String account, ScheduleCell cell, int week) {
    final now = weeksFor(account);
    final courses = {...now.courses};
    final id = CourseWeeks.keyOf(cell);
    week == now.everyCourse ? courses.remove(id) : courses[id] = week;
    return _save(account, now.everyCourse, courses);
  }

  /// Every course's last week, replacing the ones set one by one.
  Future<void> setEvery(String account, int week) =>
      _save(account, week, const {});

  Future<void> _save(
    String account,
    int everyCourse,
    Map<String, int> courses,
  ) async {
    final now = weeksFor(account);
    if (now.term == null) throw StateError('Semester unknown');
    _generation++;
    _set(
      account,
      CourseWeeks(
        term: now.term,
        everyCourse: everyCourse,
        courses: Map.unmodifiable(courses),
        weekEnds: now.weekEnds,
      ),
    );
    final all = await _all();
    all[account] = {'term': now.term, 'all': everyCourse, 'courses': courses};
    await (await SharedPreferences.getInstance()).setString(
      key,
      jsonEncode(all),
    );
  }
}
