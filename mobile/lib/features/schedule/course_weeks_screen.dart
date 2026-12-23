import 'package:flutter/material.dart';

import '../../core/analytics/app_analytics.dart';
import '../../shared/shared.dart';
import 'course_weeks.dart';
import 'schedule_models.dart';

/// 上課週數: which teaching week each school course ends in.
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

  static List<(int, String)> get _segments => [
    for (final week in CourseWeeks.options) (week, '$week 週'),
  ];

  @override
  Widget build(BuildContext context) {
    final store = this.store ?? CourseWeekStore.instance;
    final theme = Theme.of(context);
    Future<void> save(Future<void> Function() action) async {
      try {
        await action();
        AppAnalytics.instance.event('course_weeks');
      } catch (_) {
        if (context.mounted) showNiuMessage(context, '沒有儲存成功，請再試一次');
      }
    }

    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final weeks = store.weeksFor(account);
        final courses = schedule.distinctCourses;
        if (weeks.term == null) {
          return const NiuScrollPage(
            title: '上課週數',
            children: [NiuEmpty(title: '找不到這學期的週次', message: '請先更新課表，再回來設定。')],
          );
        }
        return NiuScrollPage(
          title: '上課週數',
          children: [
            NiuSection(
              first: true,
              title: '所有課程',
              subtitle: '每門課上到第幾週由老師決定。上完之後，課表、小工具和上課提醒就不再顯示那門課。',
              child: NiuSegmented<int?>(
                segments: _segments,
                // Nothing is selected while courses differ.
                value: weeks.courses.isEmpty ? weeks.everyCourse : null,
                onChanged: (week) => save(() => store.setEvery(account, week!)),
              ),
            ),
            NiuSection(
              title: '個別課程',
              child: Column(
                children: [
                  for (final cell in courses)
                    Padding(
                      padding: const EdgeInsets.only(bottom: NiuSpacing.md),
                      child: NiuCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(cell.name, style: theme.textTheme.titleMedium),
                            const SizedBox(height: 2),
                            Text(
                              [
                                if (cell.teacher.isNotEmpty) cell.teacher,
                                if (weeks.weekEnds[weeks.weekOf(cell)]
                                    case final day?)
                                  '上到 ${day.replaceAll('-', '/')}',
                              ].join('・'),
                              style: theme.textTheme.bodySmall,
                            ),
                            const SizedBox(height: NiuSpacing.md),
                            Semantics(
                              label: '${cell.name}上到第幾週',
                              container: true,
                              child: NiuSegmented<int>(
                                segments: _segments,
                                value: weeks.weekOf(cell),
                                onChanged: (week) => save(
                                  () => store.setCourse(account, cell, week),
                                ),
                              ),
                            ),
                          ],
                        ),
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
