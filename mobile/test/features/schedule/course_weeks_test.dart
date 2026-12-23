import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:niu_mobile/core/platform/schedule_gateway.dart';
import 'package:niu_mobile/core/platform/schedule_ics.dart';
import 'package:niu_mobile/core/session/cached_schedule.dart';
import 'package:niu_mobile/features/academic_calendar/calendar_repository.dart';
import 'package:niu_mobile/features/home/today_courses.dart';
import 'package:niu_mobile/features/schedule/course_weeks.dart';
import 'package:niu_mobile/features/schedule/course_weeks_screen.dart';
import 'package:niu_mobile/features/schedule/custom_courses.dart';
import 'package:niu_mobile/features/schedule/schedule_export.dart';
import 'package:niu_mobile/features/schedule/schedule_models.dart';
import 'package:niu_mobile/features/schedule/semester_dates.dart';
import 'package:shared_preferences/shared_preferences.dart';

const rows = [
  ['節次', '時間', '星期一', '星期二'],
  ['1', '08:10~09:00', '王老師\n微積分\nA101', '李老師\n物理\nB201'],
  ['2', '09:10~10:00', '王老師\n微積分\nA101', '王老師\n微積分\nC301'],
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final calendar = BundledCalendarRepository(rootBundle);
  final schedule = ClassSchedule.fromRows(rows);
  final fetched = DateTime.utc(2026, 11, 2);
  final calculus = ScheduleCell.parse('王老師\n微積分\nA101')!;
  final physics = ScheduleCell.parse('李老師\n物理\nB201')!;
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<CourseWeekStore> loaded() async {
    final store = CourseWeekStore(calendar: calendar);
    await store.load('b1', fetched);
    return store;
  }

  test('a course set to 16 weeks leaves the timetable in week 17', () async {
    final store = await loaded();
    expect(store.weeksFor('b1').term, '115-1');
    await store.setCourse('b1', calculus, const CourseEnd.week(16));
    final weeks = store.weeksFor('b1');
    // Week 16 ends Saturday 2026-12-26.
    expect(weeks.lastDayOf(calculus), '2026-12-26');
    expect(weeks.lastDayOf(physics), '');

    final week16 = schedule.forWeek(DateTime(2026, 12, 23), weeks: weeks);
    expect(week16.distinctCourses, hasLength(2));
    final week17 = schedule.forWeek(DateTime(2026, 12, 28), weeks: weeks);
    expect(week17.distinctCourses.single.name, '物理');
    // Every room and day of the course is gone, and its slot is free.
    expect(week17.periods[1].courses, isEmpty);
  });

  test('a course may stop midweek on a date', () async {
    final store = await loaded();
    // 第 15 週 runs to 12/19; the last class is Monday 12/14.
    await store.setCourse('b1', calculus, const CourseEnd.on('2026-12-14'));
    final again = CourseWeekStore(calendar: calendar);
    await again.load('b1', fetched);
    final weeks = again.weeksFor('b1');
    expect(weeks.lastDayOf(calculus), '2026-12-14');
    final week = schedule.forWeek(DateTime(2026, 12, 14), weeks: weeks);
    // Monday's class is still held, Tuesday's is not.
    expect(week.periods[1].courses.keys, ['星期一']);
  });

  test('home drops a finished course', () async {
    final store = await loaded();
    await store.setEvery('b1', const CourseEnd.week(16));
    final cached = CachedSchedule(
      account: 'b1',
      fetchedAt: fetched,
      rows: rows,
    );
    // Monday 07:00 in Taipei, week 17 and week 16.
    List<Object> on(DateTime now) =>
        todayCourses(cached, now: now, weeks: store.weeksFor('b1'));
    expect(on(DateTime.utc(2026, 12, 27, 23)), isEmpty);
    expect(on(DateTime.utc(2026, 12, 20, 23)), isNotEmpty);
  });

  test('widgets and the export get the last day', () async {
    final store = await loaded();
    await store.setCourse('b1', calculus, const CourseEnd.week(16));
    final blocks = scheduleBlocks(schedule.withLastDays(store.weeksFor('b1')));
    expect(
      {for (final b in blocks) b.title: b.lastDay},
      {'微積分': '2026-12-26', '物理': ''},
    );
    final ics = exportScheduleIcs(
      ScheduleSnapshot(
        semesterStart: '2026-09-07',
        semesterEnd: '2027-01-09',
        blocks: blocks,
      ),
    );
    expect(ics, contains('UNTIL=20261226T155959Z'));
    expect(ics, contains('UNTIL=20270109T155959Z'));
  });

  test(
    'choices survive a restart, stay per account and per semester',
    () async {
      final store = await loaded();
      await store.setEvery('b1', const CourseEnd.week(17));
      await store.setCourse('b1', physics, const CourseEnd.week(16));
      final again = CourseWeekStore(calendar: calendar);
      await again.load('b1', fetched);
      expect(again.weeksFor('b1').endOf(calculus).week, 17);
      expect(again.weeksFor('b1').endOf(physics).week, 16);
      await again.load('b2', fetched);
      expect(again.weeksFor('b2').limited, isFalse);
      await again.load('b1', DateTime.utc(2027, 3, 1));
      expect(again.weeksFor('b1').term, '115-2');
      expect(again.weeksFor('b1').limited, isFalse);
    },
  );

  group('semester dates', () {
    Future<SemesterDates?> resolve(
      String? start,
      String? end, {
      DateTime? at,
    }) async => SemesterDates.resolve(
      savedStart: start,
      savedEnd: end,
      term: await TimetableTerm.of(calendar, at ?? fetched),
      fetchedAt: at ?? fetched,
    );

    test('follow the teaching weeks, not the administrative end', () async {
      final fresh = (await resolve(null, null))!;
      expect([fresh.start, fresh.end], ['2026-09-07', '2027-01-09']);
      // The default saved by earlier versions moves along.
      final old = (await resolve('2026-09-07', '2027-01-31'))!;
      expect([old.end, old.manual], ['2027-01-09', false]);
    });

    test('keep dates the student chose until that semester is over', () async {
      final own = (await resolve('2026-09-14', '2026-12-31'))!;
      expect(
        [own.start, own.end, own.manual],
        ['2026-09-14', '2026-12-31', true],
      );
      final next = (await resolve(
        '2026-09-14',
        '2026-12-31',
        at: DateTime.utc(2027, 2, 24),
      ))!;
      expect(
        [next.start, next.end, next.manual],
        ['2027-02-22', '2027-06-26', false],
      );
    });
  });

  testWidgets('the settings page sets all courses or one', (tester) async {
    final store = (await tester.runAsync(loaded))!;
    await tester.pumpWidget(
      MaterialApp(
        home: CourseWeeksScreen(
          schedule: schedule,
          account: 'b1',
          store: store,
        ),
      ),
    );
    await tester.tap(find.text('全部設成'));
    await tester.pumpAndSettle();
    // Teachers may finish earlier with make-up classes: any week will do.
    await tester.tap(find.text('第 15 週'));
    await tester.pumpAndSettle();
    expect(store.weeksFor('b1').everyCourse, const CourseEnd.week(15));
    expect(find.textContaining('上到 2026/12/19'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  test('custom courses may take a finished course\'s slot', () async {
    final store = await loaded();
    await store.setEvery('b1', const CourseEnd.week(16));
    const own = CustomCourse(
      id: 'x',
      name: '讀書會',
      weekdays: [0],
      startPeriod: '1',
      endPeriod: '1',
      lastDay: '2027-01-31',
    );
    final shown = schedule.forWeek(
      DateTime(2026, 12, 28),
      weeks: store.weeksFor('b1'),
      custom: const [own],
    );
    expect(shown.periods.first.custom['星期一']?.name, '讀書會');
  });
}
