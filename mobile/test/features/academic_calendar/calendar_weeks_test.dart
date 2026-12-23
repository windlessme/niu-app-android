import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:niu_mobile/core/time/campus_date.dart';
import 'package:niu_mobile/features/academic_calendar/calendar_providers.dart';
import 'package:niu_mobile/features/academic_calendar/calendar_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final bundled = BundledCalendarRepository(rootBundle);

  test('the bundled 115 week table gives school week numbers', () async {
    final calendar = await bundled.load(115);
    expect(calendar.weeks, isNotEmpty);
    // 2026-09-07 is the first class day: 第 1 週 of semester 1.
    final first = calendar.weekOn(CampusDate(2026, 9, 7))!;
    expect(first.text, '第 1 週');
    expect(first.semester, 1);
    expect(calendar.weekOn(CampusDate(2026, 9, 1))!.text, '預備週');
    // Winter break keeps the school's label, never 「第 1 週」.
    final winter = calendar.weekOn(CampusDate(2027, 1, 12))!;
    expect(winter.teaching, isFalse);
    expect(winter.text, '寒一');
    expect(calendar.lastTeachingDay(1), CampusDate(2027, 1, 9));
  });

  test('academicWeek reads the year the day belongs to', () async {
    final week = await academicWeek(
      CampusDate(2026, 11, 2),
      repository: bundled,
    );
    expect(week?.teaching, isTrue);
    expect(week?.number, 9);
    expect(
      await academicWeek(CampusDate(2040, 1, 1), repository: bundled),
      isNull,
    );
  });
}
