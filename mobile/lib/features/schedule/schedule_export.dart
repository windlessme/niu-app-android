import 'package:flutter/material.dart';
import '../../core/analytics/app_analytics.dart';
import '../../shared/shared.dart';
import '../../core/platform/schedule_gateway.dart';
import '../../core/platform/schedule_ics.dart';
import '../../core/session/campus_session.dart';
import 'course_colors.dart';
import '../../core/session/cached_schedule.dart';
import '../academic_calendar/calendar_providers.dart';
import '../academic_calendar/calendar_repository.dart';
import 'schedule_models.dart';
import 'semester_dates.dart';

List<ScheduleBlock> scheduleBlocks(ClassSchedule schedule) {
  const days = schoolWeekdays;
  final result = <ScheduleBlock>[];
  for (var day = 0; day < days.length; day++) {
    ScheduleBlock? pending;
    String? identity;
    void flush() {
      if (pending != null) result.add(pending!);
      pending = null;
      identity = null;
    }

    for (final period in schedule.periods) {
      // A device-added course is identified by its id, not its text.
      final custom = period.custom[days[day]];
      final raw = custom == null
          ? period.courses[days[day]]
          : 'custom:${custom.id}';
      if (raw == null) {
        flush();
        continue;
      }
      final times = RegExp(
        r'(\d{1,2}):(\d{2})',
      ).allMatches(period.time).toList();
      if (times.length != 2) {
        throw FormatException('無法解析 ${period.label} 的上課時間');
      }
      int minute(RegExpMatch match) {
        final h = int.parse(match[1]!);
        final m = int.parse(match[2]!);
        if (h > 24 || m > 59 || (h == 24 && m != 0)) {
          throw const FormatException('課表時間格式錯誤');
        }
        return h * 60 + m;
      }

      final start = minute(times.first);
      final end = minute(times.last);
      if (end <= start || start >= 1440) {
        throw const FormatException('課表時間範圍錯誤');
      }
      final cell = custom == null ? ScheduleCell.parse(raw) : null;
      final title = custom?.name ?? cell?.name ?? '';
      final teacher = custom?.note ?? cell?.teacher ?? '';
      final room = custom?.classroom ?? cell?.room ?? '';
      final tint = customCourseTint(custom?.colorId);
      if (pending != null && raw == identity && start >= pending!.endMinute) {
        pending = ScheduleBlock(
          id: pending!.id,
          title: title,
          weekday: day + 1,
          startMinute: pending!.startMinute,
          endMinute: end,
          teacher: teacher,
          room: room,
          lastDay: pending!.lastDay,
          color: pending!.color,
          colorDark: pending!.colorDark,
        );
      } else {
        flush();
        identity = raw;
        pending = ScheduleBlock(
          id: '${day + 1}-$start-$title-$teacher-$room',
          title: title,
          weekday: day + 1,
          startMinute: start,
          endMinute: end,
          teacher: teacher,
          room: room,
          lastDay: custom?.lastDay ?? period.lastDays[days[day]] ?? '',
          color: tint == null ? '' : hexFromColour(tint.light),
          colorDark: tint == null ? '' : hexFromColour(tint.dark),
        );
      }
    }
    flush();
  }
  return result;
}

class ScheduleExportBar extends StatefulWidget {
  const ScheduleExportBar({
    super.key,
    required this.schedule,
    required this.onDevice,
    this.calendar,
    this.session,
  });
  final CampusSession? session;

  /// The school's courses, which the export writes out.
  final ClassSchedule schedule;

  /// What widgets and reminders get: this week's courses, custom included.
  final ClassSchedule onDevice;
  final CalendarRepository? calendar;
  @override
  State<ScheduleExportBar> createState() => _ScheduleExportBarState();
}

class _ScheduleExportBarState extends State<ScheduleExportBar> {
  late final session = widget.session ?? CampusSession.instance;
  final gateway = const ScheduleGateway();
  late final epoch = session.coordinator.epoch;
  late final owner = session.account;
  SemesterDates? dates;
  SemesterDates? followed;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    _restoreDates();
  }

  /// The dates in use: the school calendar's, or the student's own.
  Future<void> _restoreDates() async {
    try {
      final fetchedAt = session.cachedSchedule?.fetchedAt ?? DateTime.now();
      final term = await TimetableTerm.of(
        widget.calendar ?? AppCalendarRepository.shared,
        fetchedAt,
      );
      final status = await gateway.reminderStatus();
      final found = await SemesterDates.resolve(
        savedStart: status.semesterStart,
        savedEnd: status.semesterEnd,
        term: term,
        fetchedAt: fetchedAt,
      );
      if (!mounted || dates != null) return;
      setState(() {
        dates = found;
        followed = term == null
            ? null
            : SemesterDates('${term.classesStart}', '${term.classesEnd}');
      });
    } catch (_) {
      /* The dates can still be chosen by hand. */
    }
  }

  ScheduleSnapshot snapshot(SemesterDates dates, ClassSchedule schedule) =>
      ScheduleSnapshot(
        semesterStart: dates.start,
        semesterEnd: dates.end,
        blocks: scheduleBlocks(schedule),
      );

  void current() {
    session.coordinator.requireCurrent(epoch);
    if (owner == null || session.account != owner) {
      throw StateError('請重新登入並更新課表');
    }
  }

  Future<void> configure() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      initialDateRange: switch (dates) {
        final d? => DateTimeRange(
          start: DateTime.parse(d.start),
          end: DateTime.parse(d.end),
        ),
        null => null,
      },
      helpText: '選擇學期的第一天與最後一天',
      saveText: '完成',
    );
    if (picked == null || !mounted) return;
    if (picked.end.difference(picked.start).inDays > 366) {
      throw const FormatException('學期範圍不可超過 366 天');
    }
    await use(
      SemesterDates(
        picked.start.toIso8601String().substring(0, 10),
        picked.end.toIso8601String().substring(0, 10),
        manual: true,
      ),
    );
  }

  /// Puts [next] on the device for widgets and reminders.
  Future<void> use(SemesterDates next) async {
    current();
    await session.saveSchedule(
      snapshot(next, widget.onDevice),
      epoch: epoch,
      owner: owner!,
    );
    await SemesterDates.remember(manual: next.manual);
    current();
    if (mounted) setState(() => dates = next);
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      current();
      await action();
    } catch (_) {
      if (mounted) {
        showNiuMessage(context, '沒有完成，請確認登入狀態與學期日期');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> export() => run(() async {
    if (dates == null) await configure();
    final span = dates;
    if (span == null) return;
    current();
    await gateway.shareCalendar(
      exportScheduleIcs(snapshot(span, widget.schedule)),
    );
    AppAnalytics.instance.event('schedule_export');
  });

  @override
  Widget build(BuildContext context) => NiuGroup(
    children: [
      NiuRow(
        icon: Icons.date_range_rounded,
        title: '學期日期',
        subtitle: switch (dates) {
          null => '設定後會同步到桌面小工具',
          final d =>
            '${d.start} – ${d.end}\n${d.manual ? '自己設定的日期' : '跟著學校行事曆'}',
        },
        onTap: busy ? null : () => run(configure),
      ),
      if (dates?.manual == true && followed != null)
        NiuRow(
          icon: NiuIcons.refresh,
          hue: NiuHue.gray,
          title: '改回跟著學校行事曆',
          subtitle: '${followed!.start} – ${followed!.end}',
          onTap: busy ? null : () => run(() => use(followed!)),
        ),
      Tooltip(
        message: '匯出行事曆',
        child: NiuRow(
          icon: NiuIcons.share,
          hue: NiuHue.red,
          title: '匯出到行事曆',
          subtitle: '產生 .ics 檔，分享到 Google 日曆等 App',
          onTap: busy ? null : export,
        ),
      ),
    ],
  );
}
