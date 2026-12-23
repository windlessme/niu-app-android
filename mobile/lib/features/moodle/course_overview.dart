import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/analytics/app_analytics.dart';
import '../../shared/shared.dart';
import 'attendance/attendance_repository.dart';
import 'course_detail_presentation.dart';
import 'moodle_questions.dart';
import 'moodle_repository.dart';
import 'moodle_upcoming.dart';

/// The parts of a course, in the order iOS lists them.
enum CourseDestination {
  assignments('作業', NiuIcons.assignment, NiuHue.blue),
  announcements('公告', NiuIcons.announcement, NiuHue.orange),
  resources('資源', NiuIcons.folder, NiuHue.teal),
  questions('問答', Icons.quiz_outlined, NiuHue.pink),
  attendance('出缺席', Icons.how_to_reg_outlined, NiuHue.green),
  grades('成績', NiuIcons.grades, NiuHue.purple);

  const CourseDestination(this.title, this.icon, this.hue);
  final String title;
  final IconData icon;
  final NiuHue hue;
}

/// One part's load: the last good data stays while a refresh runs or fails.
class CoursePart<T> {
  T? data;
  Object? error;
  bool loading = false;
  bool get loaded => data != null;
}

/// A search hit: what it is and where it sits.
typedef CourseSearchResult = ({String title, String subtitle});

/// Everything a course page shows, loaded in parallel, each part on its own
/// so one failure never hides the rest.
class CourseOverview extends ChangeNotifier {
  CourseOverview(this.repository, this.courseId);
  final MoodleRepository repository;
  final int courseId;
  final assignments = CoursePart<List<Json>>();
  final announcements = CoursePart<List<Json>>();
  final contents = CoursePart<List<Json>>();
  final grades = CoursePart<List<Json>>();
  final attendance = CoursePart<List<AttendanceSection>>();
  bool _disposed = false;

  CoursePart<Object?> part(CourseDestination d) => switch (d) {
    CourseDestination.assignments => assignments,
    CourseDestination.announcements => announcements,
    CourseDestination.resources || CourseDestination.questions => contents,
    CourseDestination.attendance => attendance,
    CourseDestination.grades => grades,
  };

  Future<void> _run<T>(CoursePart<T> part, Future<T> Function() load) async {
    part.loading = true;
    _notify();
    try {
      part.data = await load();
      part.error = null;
    } catch (error) {
      part.error = error;
    } finally {
      part.loading = false;
      _notify();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<void> load() => Future.wait([
    for (final d in [
      CourseDestination.assignments,
      CourseDestination.announcements,
      CourseDestination.resources,
      CourseDestination.grades,
      CourseDestination.attendance,
    ])
      retry(d),
  ]);

  Future<void> retry(CourseDestination d) => switch (d) {
    CourseDestination.assignments => _run(
      assignments,
      () => loadCourseAssignments(repository, courseId),
    ),
    CourseDestination.announcements => _run(
      announcements,
      () => repository.announcements(courseId),
    ),
    CourseDestination.resources || CourseDestination.questions => _run(
      contents,
      () => repository.contents(courseId),
    ),
    CourseDestination.attendance => _run(attendance, () async {
      try {
        final sections = await AttendanceRepository(
          repository,
        ).course(courseId).timeout(const Duration(seconds: 45));
        // A section that could not be read shows its own message.
        if (sections.any((s) => s.error != null)) {
          AppAnalytics.instance.error('course_attendance', 'section');
        }
        return sections;
      } catch (error) {
        AppAnalytics.instance.error('course_attendance', switch (error) {
          TimeoutException() => 'timeout',
          FormatException() => 'format',
          _ => 'other',
        });
        rethrow;
      }
    }),
    CourseDestination.grades => _run(grades, () => repository.grades(courseId)),
  };

  static Object? status(Json a) =>
      a['submissionstatus'] ??
      (a['submission'] is Map ? a['submission']['status'] : null);

  /// Assignments known not to be submitted, due soonest first; those with no
  /// deadline last.
  List<Json> get pending =>
      [
        for (final a in assignments.data ?? const <Json>[])
          if (status(a) != null && status(a) != 'submitted') a,
      ]..sort((a, b) {
        final x = number(a['duedate']), y = number(b['duedate']);
        if (x <= 0 || y <= 0) return x <= 0 ? (y <= 0 ? 0 : 1) : -1;
        return x.compareTo(y);
      });

  /// Assignments whose submission state could not be read.
  int get unknown => (assignments.data ?? const <Json>[])
      .where((a) => status(a) == null)
      .length;

  List<Json> get latestAnnouncements => [...?announcements.data]
    ..sort(
      (a, b) => number(
        b['timemodified'] ?? b['timecreated'],
      ).compareTo(number(a['timemodified'] ?? a['timecreated'])),
    );

  /// Course sections with their materials and forums; question activities
  /// are listed under 問答 instead.
  List<Json> get resourceSections => [
    for (final s in contents.data ?? const <Json>[])
      if ([
            for (final m in objects(s['modules'] ?? []))
              if (MoodleQuestionKind.of(m) == null) m,
          ]
          case final modules
          when modules.isNotEmpty || plain(s['summary']).isNotEmpty)
        {...s, 'modules': modules},
  ];

  List<({String name, List<Json> modules})> get questionSections =>
      moodleQuestionSections(contents.data ?? const []);

  /// Present out of the sessions already marked, like iOS.
  int? get attendancePercent {
    final sections = attendance.data;
    if (sections == null) return null;
    final present = sections.fold(0, (n, s) => n + s.present);
    final marked = sections.fold(0, (n, s) => n + s.present + s.absent);
    return marked == 0 ? null : (present * 100 / marked).round();
  }

  String? get currentGrade {
    final course = (grades.data ?? const <Json>[])
        .where((g) => g['itemtype'] == 'course')
        .firstOrNull;
    if (course == null) return null;
    final value = gradeValue(course['gradeformatted']);
    return value == '未提供' ? null : value;
  }

  String nextDeadline(DateTime now) {
    if (assignments.error != null && !assignments.loaded) return '暫時無法更新';
    if (!assignments.loaded) return '載入中…';
    final next = pending.firstOrNull;
    if (next == null) return unknown > 0 ? '狀態未知' : '無待繳';
    final due = number(next['duedate']);
    if (due <= 0) return '未設定截止日';
    return UpcomingRules.countdown(
      DateTime.fromMillisecondsSinceEpoch(due * 1000),
      now,
    );
  }

  /// The short note beside each part in 課程內容, once it has loaded.
  String? detail(CourseDestination d) {
    if (!part(d).loaded) return null;
    return switch (d) {
      CourseDestination.assignments =>
        unknown > 0
            ? (pending.isEmpty
                  ? '$unknown 份狀態未知'
                  : '${pending.length} 份待繳、$unknown 份狀態未知')
            : '${pending.length} 份待繳',
      CourseDestination.announcements => '${announcements.data!.length} 則公告',
      CourseDestination.resources =>
        '${resourceSections.fold(0, (n, s) => n + objects(s['modules']).length)} 個項目',
      CourseDestination.questions =>
        '${questionSections.fold(0, (n, s) => n + s.modules.length)} 個活動',
      CourseDestination.attendance =>
        attendancePercent == null ? null : '出席 $attendancePercent%',
      CourseDestination.grades =>
        currentGrade == null ? null : '目前成績 $currentGrade',
    };
  }

  /// What each part holds, as searchable title, subtitle and other text.
  List<(CourseSearchResult, String)> _entries(
    CourseDestination d,
  ) => switch (d) {
    CourseDestination.assignments => [
      for (final a in assignments.data ?? const <Json>[])
        (
          (
            title: plain(a['name']),
            subtitle: number(a['duedate']) > 0
                ? '截止 ${campusTime(a['duedate'])}'
                : '未設定截止日',
          ),
          '',
        ),
    ],
    CourseDestination.announcements => [
      for (final a in latestAnnouncements)
        (
          (
            title: plain(a['subject'] ?? a['name']),
            subtitle:
                '${plain(a['userfullname'])}・${campusTime(a['timemodified'] ?? a['timecreated'])}',
          ),
          plain(a['message']),
        ),
    ],
    CourseDestination.resources => [
      for (final s in resourceSections)
        for (final m in objects(s['modules']))
          (
            (
              title: plain(m['name']),
              subtitle: courseDateRange(plain(s['name'])),
            ),
            '',
          ),
    ],
    CourseDestination.questions => [
      for (final s in questionSections)
        for (final m in s.modules)
          ((title: plain(m['name']), subtitle: courseDateRange(s.name)), ''),
    ],
    CourseDestination.attendance => [
      for (final s in attendance.data ?? const <AttendanceSection>[])
        for (final r in s.records)
          (
            (
              title: r.description.isEmpty ? '課堂點名' : r.description,
              subtitle: '${r.date}・${r.label}',
            ),
            r.remarks,
          ),
    ],
    CourseDestination.grades => [
      for (final g in grades.data ?? const <Json>[])
        (
          (
            title: plain(g['itemname']).isEmpty
                ? '課程總成績'
                : plain(g['itemname']),
            subtitle: gradeValue(g['gradeformatted']) == '未提供'
                ? '尚未公布'
                : gradeValue(g['gradeformatted']),
          ),
          '',
        ),
    ],
  };

  List<CourseSearchResult> search(CourseDestination d, String query) {
    final q = query.trim().toLowerCase();
    return [
      for (final (result, other) in _entries(d))
        if ([
          result.title,
          result.subtitle,
          other,
        ].any((t) => t.toLowerCase().contains(q)))
          result,
    ];
  }
}

/// Assignments with their submission state, read per assignment; a missing
/// state never hides one or implies it was not submitted.
Future<List<Json>> loadCourseAssignments(
  MoodleRepository repository,
  int course,
) async {
  final assignments = sortCourseAssignments(
    await repository.assignments(course),
  );
  return Future.wait(
    assignments.map((assignment) async {
      try {
        final detail = await repository.submission(number(assignment['id']));
        final attempt = detail['lastattempt'];
        final submission = attempt is Map ? attempt['submission'] : null;
        return <String, dynamic>{
          ...assignment,
          if (submission is Map) 'submissionstatus': submission['status'],
          if (attempt is Map && attempt['graded'] is bool)
            'graded': attempt['graded'],
        };
      } catch (_) {
        return assignment;
      }
    }),
  );
}
