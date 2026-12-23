import 'package:flutter/material.dart';

import '../../core/analytics/app_analytics.dart';
import '../../shared/shared.dart';
import 'course_weeks.dart';
import 'custom_courses.dart';
import 'schedule_models.dart';

/// Asks when a course ends: any teaching week, latest first, or a date for
/// one that stops midweek. Null when dismissed.
Future<CourseEnd?> pickCourseEnd(
  BuildContext context, {
  required String title,
  required Map<int, String> weekEnds,
  CourseEnd? current,
}) async {
  final weeks = weekEnds.keys.toList()..sort((a, b) => b.compareTo(a));
  final picked = await showModalBottomSheet<Object>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheet) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: .6,
      maxChildSize: .9,
      builder: (context, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(
          NiuSpacing.gutter,
          0,
          NiuSpacing.gutter,
          NiuSpacing.xl,
        ),
        children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: NiuSpacing.lg),
          NiuGroup(
            children: [
              NiuRow(
                icon: NiuIcons.calendar,
                hue: NiuHue.red,
                title: '選擇最後上課日',
                subtitle: current?.day == null
                    ? '在某一週的中間就結束'
                    : '目前是 ${current!.label}',
                onTap: () => Navigator.pop(sheet, true),
              ),
              for (final week in weeks)
                NiuRow(
                  title: '第 $week 週',
                  value: current?.week == week
                      ? '已選'
                      : '到 ${CourseEnd.on(weekEnds[week]!).label}',
                  onTap: () => Navigator.pop(sheet, CourseEnd.week(week)),
                ),
            ],
          ),
        ],
      ),
    ),
  );
  if (picked is CourseEnd) return picked;
  if (picked != true || !context.mounted) return null;
  final last = CustomCourse.date(weekEnds[weeks.first]!)!;
  final first = CustomCourse.date(
    weekEnds[weeks.last]!,
  )!.subtract(const Duration(days: 6));
  final now = CustomCourse.date(current?.day ?? weekEnds[current?.week] ?? '');
  final day = await showDatePicker(
    context: context,
    initialDate: now == null || now.isBefore(first) || now.isAfter(last)
        ? last
        : now,
    firstDate: first,
    lastDate: last,
    helpText: '最後上課日',
  );
  return day == null ? null : CourseEnd.on(CustomCourse.day(day));
}

/// 上課週數: when each school course has its last class.
class CourseWeeksScreen extends StatelessWidget {
  const CourseWeeksScreen({
    super.key,
    required this.schedule,
    required this.account,
    this.store,
  });

  /// The whole school timetable, finished courses included.
  final ClassSchedule schedule;
  final String account;
  final CourseWeekStore? store;

  @override
  Widget build(BuildContext context) {
    final store = this.store ?? CourseWeekStore.instance;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final weeks = store.weeksFor(account);
        if (weeks.term == null || weeks.weekEnds.isEmpty) {
          return const NiuScrollPage(
            title: '上課週數',
            children: [NiuEmpty(title: '找不到這學期的週次', message: '請先更新課表，再回來設定。')],
          );
        }
        Future<void> choose(
          String title,
          CourseEnd? current,
          Future<void> Function(CourseEnd end) save,
        ) async {
          final end = await pickCourseEnd(
            context,
            title: title,
            weekEnds: weeks.weekEnds,
            current: current,
          );
          if (end == null) return;
          try {
            await save(end);
            AppAnalytics.instance.event('course_weeks');
          } catch (_) {
            if (context.mounted) showNiuMessage(context, '沒有儲存成功，請再試一次');
          }
        }

        return NiuScrollPage(
          title: '上課週數',
          children: [
            NiuSection(
              first: true,
              title: '所有課程',
              subtitle: '每門課上到什麼時候由老師決定。上完之後，課表、小工具和上課提醒就不再顯示那門課。',
              child: NiuGroup(
                children: [
                  NiuRow(
                    icon: Icons.date_range_rounded,
                    hue: NiuHue.orange,
                    title: '全部設成',
                    // Courses that differ have no common end.
                    value: weeks.courses.isEmpty
                        ? weeks.everyCourse.label
                        : '各課不同',
                    onTap: () => choose(
                      '所有課程上到',
                      weeks.courses.isEmpty ? weeks.everyCourse : null,
                      (end) => store.setEvery(account, end),
                    ),
                  ),
                ],
              ),
            ),
            NiuSection(
              title: '個別課程',
              child: NiuGroup(
                children: [
                  for (final cell in schedule.distinctCourses)
                    NiuRow(
                      title: cell.name,
                      subtitle: [
                        if (cell.teacher.isNotEmpty) cell.teacher,
                        '上到 ${weeks.dayOf(weeks.endOf(cell)).replaceAll('-', '/')}',
                      ].join('・'),
                      value: weeks.endOf(cell).label,
                      onTap: () => choose(
                        '${cell.name}上到',
                        weeks.endOf(cell),
                        (end) => store.setCourse(account, cell, end),
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
