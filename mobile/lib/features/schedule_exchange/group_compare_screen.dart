import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/session/campus_session.dart';
import '../../shared/shared.dart';
import '../schedule/custom_courses.dart';
import '../schedule/schedule_models.dart';
import '../schedule/schedule_presentation.dart';
import 'group_availability.dart';
import 'schedule_exchange_store.dart';
import 'schedule_share.dart';
import 'schedule_exchange_screen.dart';

class GroupCompareScreen extends StatefulWidget {
  const GroupCompareScreen({
    super.key,
    required this.ids,
    required this.session,
    required this.store,
  });
  final Set<String> ids;
  final CampusSession session;
  final ScheduleExchangeStore store;
  @override
  State<GroupCompareScreen> createState() => _GroupCompareScreenState();
}

class _GroupCompareScreenState extends State<GroupCompareScreen> {
  late Set<String> ids = widget.ids;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      widget.session,
      widget.store,
      CustomCourseStore.instance,
    ]),
    builder: (context, _) {
      final term = ScheduleShareTerm.containing(DateTime.now());
      final classmates = widget.store.isReadyFor(widget.session.account)
          ? ([
              ...widget.store.schedules.where(
                (e) => ids.contains(e.id) && e.payload.term == term,
              ),
            ]..sort((a, b) => a.displayName.compareTo(b.displayName)))
          : <ExchangedSchedule>[];
      final shown = exchangeShownSchedule(widget.session);
      final mine = myComparison(shown, term);
      final theme = Theme.of(context);
      if (shown == null || mine == null || classmates.isEmpty) {
        return const NiuScrollPage(
          title: '共同空堂',
          children: [
            NiuEmpty(
              icon: Icons.groups_rounded,
              title: '沒有可以比對的課表',
              message: '請確認你的課表已載入，並至少選一位本學期的同學。',
            ),
          ],
        );
      }
      final names = ['我', ...classmates.map((e) => e.displayName)];
      final group = GroupAvailability(mine, [
        mine,
        ...classmates.map((e) => e.payload),
      ], names);
      return NiuScrollPage(
        title: '共同空堂',
        children: [
          NiuCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    SizedBox(
                      width: 32.0 + 22 * (names.take(4).length - 1),
                      height: 32,
                      child: Stack(
                        children: [
                          for (final (i, name) in names.take(4).indexed)
                            Positioned(
                              left: 22.0 * i,
                              child: ClassmateAvatar(
                                name,
                                me: i == 0,
                                size: 32,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: NiuSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${names.length} 人一起比對',
                            style: theme.textTheme.titleMedium,
                          ),
                          Text(
                            names.join('、'),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: NiuSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '顏色越深越多人有空，點格子看誰有空。',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () async {
                        final picked = await pickClassmates(
                          context,
                          widget.store,
                          term,
                          ids,
                        );
                        if (picked != null && picked.isNotEmpty && mounted) {
                          setState(() => ids = picked);
                        }
                      },
                      icon: const Icon(Icons.manage_accounts_rounded),
                      label: const Text('調整人選'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: NiuSpacing.xl),
          GroupAvailabilityView(group: group),
        ],
      );
    },
  );
}

class FreeTimeList extends StatelessWidget {
  const FreeTimeList({super.key, required this.lines});
  final List<String> lines;
  @override
  Widget build(BuildContext context) => NiuSection(
    title: '都沒課的時間',
    child: lines.isEmpty
        ? const NiuCard(
            child: NiuEmpty(
              icon: Icons.event_busy_rounded,
              title: '這學期沒有共同空堂',
              message: '試著少選幾位同學。',
            ),
          )
        : NiuGroup(
            insetDividers: NiuSpacing.lg,
            children: [
              for (final line in lines)
                NiuRow(
                  leading: Icon(
                    Icons.check_circle_rounded,
                    color: NiuHue.green.foreground(context),
                  ),
                  title: line,
                ),
            ],
          ),
  );
}

/// Sample classmates for the review account, lined up with its periods.
Future<void> addDemoClassmates(
  ScheduleExchangeStore store,
  String account,
  ClassSchedule school,
) async {
  final term = ScheduleShareTerm.containing(DateTime.now());
  const samples = [
    ('小安（示範）', ['經濟學', '英文閱讀', '程式設計']),
    ('阿哲（示範）', ['微積分', '體育', '普通物理']),
  ];
  for (final (n, (name, courses)) in samples.indexed) {
    final rows = school.periods.where(
      (p) => ScheduleSharePayload.periodSpan(p.time) != null,
    );
    final sample = ClassSchedule(scheduleWeekdays.take(5).toList(), [
      for (final (row, period) in rows.indexed)
        SchedulePeriod(period.label, period.time, {
          for (var day = 0; day < 5; day++)
            if ((row + day + n) % 3 == 0 && row < 8)
              scheduleWeekdays[day]: courses[(row + day) % courses.length],
        }),
    ]);
    final payload = ScheduleSharePayload.fromSchedule(
      sample,
      shareId: '00000000-0000-4000-8000-00000000000${n + 1}',
      term: term,
      nickname: name,
      createdAt: DateTime.now(),
    );
    await store.save(account, payload, replacing: store.existing(payload)?.id);
  }
}

/// Height the week grid may fill below a page's header card.
double exchangeGridHeight(BuildContext context) =>
    MediaQuery.sizeOf(context).height -
    MediaQuery.paddingOf(context).vertical -
    330;
