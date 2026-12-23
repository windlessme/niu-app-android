import 'custom_courses.dart';

class SchedulePeriod {
  const SchedulePeriod(
    this.label,
    this.time,
    this.courses, [
    this.custom = const {},
    this.cells = const {},
    this.lastDays = const {},
  ]);
  final String label;
  final String time;

  /// The school's cell text per day: teacher, course and room on lines.
  final Map<String, String> courses;

  /// Courses added on this device, per day, merged for display only.
  final Map<String, CustomCourse> custom;

  /// Already-split fields per day, for tables that did not come from the
  /// school's text cells (a classmate's shared timetable).
  final Map<String, ScheduleCell> cells;

  /// Last day (`2026-12-26`) of each day's school course, where the student
  /// said it ends before the semester does.
  final Map<String, String> lastDays;

  SchedulePeriod copyWith({
    Map<String, String>? courses,
    Map<String, CustomCourse>? custom,
    Map<String, String>? lastDays,
  }) => SchedulePeriod(
    label,
    time,
    courses ?? this.courses,
    custom ?? this.custom,
    cells,
    lastDays ?? this.lastDays,
  );
}

class ScheduleCell {
  const ScheduleCell(this.name, {this.teacher = '', this.room = ''});
  final String name, teacher, room;

  /// A school timetable cell: teacher, course and room on separate lines;
  /// a single line is the course alone. Null for an empty cell.
  static ScheduleCell? parse(String? text) {
    final lines = (text ?? '')
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    if (lines.isEmpty) return null;
    return ScheduleCell(
      lines.length > 1 ? lines[1] : lines.first,
      teacher: lines.length > 1 ? lines.first : '',
      room: lines.skip(2).join(' '),
    );
  }
}

class ClassSchedule {
  const ClassSchedule(this.days, this.periods);
  final List<String> days;
  final List<SchedulePeriod> periods;

  /// Supports both school table layouts: separate and combined period/time.
  factory ClassSchedule.fromRows(List<List<String>> rows) {
    if (rows.isEmpty) throw const FormatException('找不到課表');
    final start = rows.first.indexWhere((cell) => cell.contains('星期'));
    if (start < 1) throw const FormatException('課表欄位不符');
    final days = rows.first.skip(start).map((e) => e.trim()).toList();
    final periods = <SchedulePeriod>[];
    for (final row in rows.skip(1)) {
      if (row.length <= start) continue;
      final parts = row.first
          .split('\n')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      if (parts.isEmpty) continue;
      final time = start >= 2 ? row[1].trim() : parts.skip(1).join('\n');
      periods.add(
        SchedulePeriod(parts.first, time, {
          for (var i = 0; i < days.length && i + start < row.length; i++)
            if (row[i + start].trim().isNotEmpty)
              days[i]: row[i + start].trim(),
        }),
      );
    }
    return ClassSchedule(days, periods);
  }
}
