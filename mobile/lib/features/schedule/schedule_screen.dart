import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/analytics/app_analytics.dart';
import '../../core/demo/demo_data.dart';
import '../academic_portal/academic_portal_screen.dart';
import '../../core/session/campus_session.dart';
import '../../shared/shared.dart';
import 'course_colors.dart';
import 'course_weeks.dart';
import 'course_weeks_screen.dart';
import 'custom_course_editor.dart';
import 'custom_courses.dart';
import 'schedule_presentation.dart';
import 'schedule_models.dart';
import 'schedule_settings_screen.dart';
import 'schedule_week_view.dart';
import '../../core/time/taipei.dart';
import 'schedule_scripts.dart';
import '../../core/time/campus_date.dart';
import '../academic_calendar/calendar_providers.dart';
import '../academic_calendar/calendar_repository.dart';
export 'schedule_scripts.dart';

class ScheduleScreen extends StatefulWidget {
  const ScheduleScreen({
    super.key,
    this.session,
    this.webViewBuilder,
    this.onOpenCourse,
  });
  final CampusSession? session;

  /// Opens the matching M 園區 course for a lesson.
  final void Function(String course)? onOpenCourse;
  final Widget Function(Widget Function() create)? webViewBuilder;

  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen> {
  late final session = widget.session ?? CampusSession.instance;
  bool refreshing = false;
  String? refreshOwner;
  int? refreshEpoch;
  List<List<String>>? parsedRows;
  ClassSchedule? parsedSchedule;

  late final store = CustomCourseStore.instance;
  late final weekStore = CourseWeekStore.instance;

  @override
  void initState() {
    super.initState();
    store.load(session.account);
    weekStore.load(session.account, session.cachedSchedule?.fetchedAt);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([session, store, weekStore]),
    builder: (context, _) => buildSchedule(context),
  );

  Widget buildSchedule(BuildContext context) {
    final owner = session.account;
    final cached = session.cachedSchedule;
    final fetching =
        refreshing &&
        refreshOwner == owner &&
        refreshEpoch == session.coordinator.epoch;
    if (!fetching && cached != null && cached.account == owner) {
      if (!identical(parsedRows, cached.rows)) {
        parsedSchedule = ClassSchedule.fromRows(cached.rows);
        parsedRows = cached.rows;
      }
      final schedule = parsedSchedule!;
      // As of this week, for display: courses already over are gone and
      // custom ones added. The cache stays the school's.
      final active = schedule
          .withLastDays(weekStore.weeksFor(owner))
          .activeInWeek(taipeiToday());
      final shown = active.withCustomCourses(
        store.coursesFor(owner),
        taipeiToday(),
      );
      final finished = identical(active, schedule)
          ? 0
          : schedule.distinctCourses.length - active.distinctCourses.length;
      void openWeeks() => Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              CourseWeeksScreen(schedule: schedule, account: owner!),
        ),
      );
      void edit({String? id, int? weekday}) {
        if (owner == null) return;
        editCustomCourse(
          context,
          // A finished course's slot is free for a custom one.
          schedule: active,
          account: owner,
          course: id == null
              ? null
              : store.coursesFor(owner).where((c) => c.id == id).firstOrNull,
          weekday: weekday,
        );
      }

      return NiuScrollPage(
        title: '課表',
        large: true,
        showBack: false,
        actions: [
          NiuIconButton(
            icon: Icons.people_alt_rounded,
            tooltip: '課表交換',
            onPressed: () => GoRouter.of(context).push('/schedule-exchange'),
          ),
          NiuIconButton(
            icon: NiuIcons.refresh,
            tooltip: '更新課表',
            onPressed: () => setState(() {
              refreshing = true;
              refreshOwner = owner;
              refreshEpoch = session.coordinator.epoch;
            }),
          ),
          NiuIconButton(
            icon: NiuIcons.settings,
            tooltip: '課表設定',
            onPressed: owner == null
                ? null
                : () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ScheduleSettingsScreen(
                        schedule: schedule,
                        account: owner,
                      ),
                    ),
                  ),
          ),
        ],
        children: [
          ScheduleView(
            schedule: shown,
            updatedAt: cached.fetchedAt,
            offline: session.isOffline,
            embedded: true,
            onOpenCourse: widget.onOpenCourse,
            onEditCustom: (id) => edit(id: id),
            onAddCustom: (weekday) => edit(weekday: weekday),
            onCourseWeeks: owner == null ? null : openWeeks,
            finishedCourses: finished,
          ),
        ],
      );
    }
    final portal = AcademicPortalScreen(
      key: ValueKey((owner, session.coordinator.epoch)),
      session: session,
      webViewBuilder: widget.webViewBuilder,
      title: '課表',
      referer: Uri.parse(
        'https://acade.niu.edu.tw/NIU/Application/TKE/TKE22/TKE2240_01.aspx',
      ),
      target: Uri.parse(
        'https://acade.niu.edu.tw/NIU/Application/TKE/TKE22/TKE2240_01.aspx',
      ),
      prepareScript: scheduleQueryScript,
      extractScript: scheduleExtractScript,
      demoSnapshot: () => DemoData.scheduleRows,
      onSnapshot: (value, epoch) async {
        final rows = (value as List)
            .map((r) => (r as List).map((v) => v.toString()).toList())
            .toList();
        ClassSchedule.fromRows(rows);
        if (owner != null) {
          await session.cacheScheduleRows(rows, epoch: epoch, owner: owner);
          if (mounted &&
              session.account == owner &&
              session.coordinator.epoch == epoch) {
            setState(() => refreshing = false);
          }
        }
      },
      snapshotBuilder: (_, value) => ScheduleView(
        schedule: ClassSchedule.fromRows(
          (value as List)
              .map((r) => (r as List).map((v) => v.toString()).toList())
              .toList(),
        ),
        onOpenCourse: widget.onOpenCourse,
      ),
    );
    if (fetching && cached != null && cached.account == owner) {
      return Column(
        children: [
          Expanded(child: portal),
          NiuBottomBar(
            child: OutlinedButton.icon(
              icon: const Icon(NiuIcons.history),
              label: const Text('先看已保存的課表'),
              onPressed: () => setState(() => refreshing = false),
            ),
          ),
        ],
      );
    }
    return portal;
  }
}

const _weekdayShort = '一二三四五六日';

class ScheduleView extends StatefulWidget {
  const ScheduleView({
    super.key,
    required this.schedule,
    this.updatedAt,
    this.offline = false,
    this.initialWeekday,
    this.embedded = false,
    this.onOpenCourse,
    this.onEditCustom,
    this.onAddCustom,
    this.calendar,
    this.onCourseWeeks,
    this.finishedCourses = 0,
  });

  /// Opens 上課週數.
  final VoidCallback? onCourseWeeks;

  /// School courses not shown because they ended early.
  final int finishedCourses;
  final ClassSchedule schedule;

  /// Where the week number comes from; the app's calendar by default.
  final CalendarRepository? calendar;

  /// Edit a course added on this device; add one on a Monday-based weekday.
  final void Function(String id)? onEditCustom;
  final void Function(int weekday)? onAddCustom;
  final DateTime? updatedAt;
  final bool offline;
  final int? initialWeekday;

  /// Embedded views render inside a parent scroll view instead of their own.
  final bool embedded;
  final void Function(String course)? onOpenCourse;

  @override
  State<ScheduleView> createState() => _ScheduleViewState();
}

class _ScheduleViewState extends State<ScheduleView> {
  late Map<String, List<ScheduleLesson>> lessonsByDay = _parseLessons();

  Map<String, List<ScheduleLesson>> _parseLessons() => {
    for (final day in scheduleWeekdays)
      day: scheduleLessons(widget.schedule, day),
  };

  @override
  void didUpdateWidget(covariant ScheduleView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.schedule, widget.schedule)) {
      lessonsByDay = _parseLessons();
    }
  }

  late int selected =
      (widget.initialWeekday ?? taipeiWallClock(DateTime.now()).weekday) - 1;

  /// 整週 or 單日; remembered on this device across visits. Until the
  /// student picks one, tablets show the whole week and phones one day.
  bool? week;
  static const _weekKey = 'scheduleWeekView';

  /// This week in the school's week table: 「第 8 週」, 「寒一」.
  CalendarWeek? schoolWeek;

  @override
  void initState() {
    super.initState();
    academicWeek(
      CampusDate.at(DateTime.now()),
      repository: widget.calendar,
    ).then((found) {
      if (mounted && found != null) setState(() => schoolWeek = found);
    });
    SharedPreferences.getInstance().then((prefs) {
      final saved = prefs.getBool(_weekKey);
      if (mounted && saved != null && saved != week) {
        setState(() => week = saved);
      }
    }, onError: (_) {});
  }

  void _setWeek(bool value) {
    setState(() => week = value);
    AppAnalytics.instance.event('schedule_view', {
      'mode': value ? 'week' : 'day',
    });
    SharedPreferences.getInstance().then(
      (prefs) => prefs.setBool(_weekKey, value),
      onError: (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final week = this.week ?? NiuLayout.isWide(context);
    final theme = Theme.of(context);
    final now = taipeiWallClock(DateTime.now());
    final today = now.weekday - 1;
    final minute = now.hour * 60 + now.minute;
    final lessons = lessonsByDay[scheduleWeekdays[selected]]!;
    final switcher = NiuSegmented<bool>(
      segments: const [(false, '單日'), (true, '整週')],
      value: week,
      onChanged: _setWeek,
    );
    final schoolWeek = this.schoolWeek;
    final mode = schoolWeek == null
        ? switcher
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              switcher,
              const SizedBox(height: NiuSpacing.sm),
              Text(
                schoolWeek.teaching
                    ? '第 ${schoolWeek.semester} 學期・${schoolWeek.text}'
                    : schoolWeek.text,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: NiuColors.of(context).inkSecondary,
                  fontFeatures: tabularFigures,
                ),
              ),
            ],
          );
    final finishedNote = [
      if (widget.finishedCourses > 0)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: widget.onCourseWeeks,
            icon: const Icon(NiuIcons.history),
            label: Text('${widget.finishedCourses} 門課已上完，不再顯示'),
          ),
        ),
    ];
    final children = week
        ? [
            mode,
            const SizedBox(height: NiuSpacing.xl),
            ScheduleWeekView(
              schedule: widget.schedule,
              now: now,
              // Fill the screen below the switch: title bar, tab bar, the
              // switch itself and the sync line take the rest.
              height:
                  MediaQuery.sizeOf(context).height -
                  MediaQuery.paddingOf(context).vertical -
                  290,
              onOpenCourse: widget.onOpenCourse,
              onEditCustom: widget.onEditCustom,
              onCourseWeeks: widget.onCourseWeeks,
            ),
            ...finishedNote,
            if (widget.updatedAt != null || widget.offline) ...[
              const SizedBox(height: NiuSpacing.lg),
              NiuSyncStatus(
                updatedAt: widget.updatedAt,
                offline: widget.offline,
              ),
            ],
          ]
        : [
            mode,
            const SizedBox(height: NiuSpacing.lg),
            _DayPicker(
              selected: selected,
              today: today,
              hasLessons: [
                for (final day in scheduleWeekdays)
                  lessonsByDay[day]!.isNotEmpty,
              ],
              onSelected: (index) => setState(() => selected = index),
            ),
            const SizedBox(height: NiuSpacing.xxl),
            Semantics(
              header: true,
              child: Text(
                selected == today
                    ? '今天・${scheduleWeekdays[selected]}'
                    : scheduleWeekdays[selected],
                style: theme.textTheme.titleLarge,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              lessons.isEmpty
                  ? '沒有課'
                  : '${lessons.length} 堂課・${lessons.first.start}–${lessons.last.end}',
              style: theme.textTheme.bodySmall?.copyWith(
                fontFeatures: tabularFigures,
              ),
            ),
            const SizedBox(height: NiuSpacing.lg),
            if (lessons.isEmpty)
              NiuCard(
                child: NiuEmpty(
                  padding: const EdgeInsets.symmetric(
                    vertical: NiuSpacing.xxl,
                    horizontal: NiuSpacing.lg,
                  ),
                  icon: NiuIcons.sunny,
                  tone: NiuTone.warning,
                  title: selected == today ? '今天沒有課' : '這天沒有課',
                  message: '留點時間給自己。',
                ),
              ),
            for (final lesson in lessons)
              Padding(
                padding: const EdgeInsets.only(bottom: NiuSpacing.md),
                child: _LessonTile(
                  lesson: lesson,
                  onOpen: lesson.customId != null
                      ? (widget.onEditCustom == null
                            ? null
                            : (_) => widget.onEditCustom!(lesson.customId!))
                      : widget.onOpenCourse,
                  current:
                      selected == today &&
                      _minutes(lesson.start) != null &&
                      _minutes(lesson.end) != null &&
                      _minutes(lesson.start)! <= minute &&
                      minute < _minutes(lesson.end)!,
                ),
              ),
            ...finishedNote,
            if (widget.onAddCustom != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => widget.onAddCustom!(selected),
                  icon: const Icon(NiuIcons.add),
                  label: const Text('新增自訂課程'),
                ),
              ),
            if (widget.updatedAt != null || widget.offline) ...[
              const SizedBox(height: NiuSpacing.md),
              NiuSyncStatus(
                updatedAt: widget.updatedAt,
                offline: widget.offline,
              ),
            ],
          ];
    if (widget.embedded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      );
    }
    return ListView(
      padding: NiuLayout.page(
        context,
        top: NiuSpacing.lg,
        bottom: NiuSpacing.huge,
        // The week grid uses a tablet's width; one day stays readable.
        maxWidth: week ? NiuLayout.spacious : NiuLayout.readable,
      ),
      children: children,
    );
  }
}

int? _minutes(String clock) {
  final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(clock);
  if (match == null) return null;
  return int.parse(match[1]!) * 60 + int.parse(match[2]!);
}

class _DayPicker extends StatelessWidget {
  const _DayPicker({
    required this.selected,
    required this.today,
    required this.hasLessons,
    required this.onSelected,
  });
  final int selected, today;
  final List<bool> hasLessons;
  final ValueChanged<int> onSelected;
  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(16) > 22;
    final days = [
      for (var i = 0; i < 7; i++)
        _DayChip(
          index: i,
          active: i == selected,
          today: i == today,
          hasLessons: hasLessons[i],
          onTap: () => onSelected(i),
        ),
    ];
    if (large) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final day in days)
              Padding(
                padding: const EdgeInsets.only(right: NiuSpacing.sm),
                child: SizedBox(width: 64, child: day),
              ),
          ],
        ),
      );
    }
    return Row(
      children: [
        for (final (i, day) in days.indexed) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(child: day),
        ],
      ],
    );
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip({
    required this.index,
    required this.active,
    required this.today,
    required this.hasLessons,
    required this.onTap,
  });
  final int index;
  final bool active, today, hasLessons;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = NiuColors.of(context);
    final fg = active ? colors.onAccent : colors.ink;
    return Semantics(
      selected: active,
      button: true,
      excludeSemantics: true,
      onTap: onTap,
      label:
          '${scheduleWeekdays[index]}${today ? '，今天' : ''}，${hasLessons ? '有課' : '沒有課'}',
      child: Tooltip(
        message: scheduleWeekdays[index],
        child: Material(
          color: active ? colors.accent : colors.surface,
          borderRadius: BorderRadius.circular(NiuRadius.lg),
          child: InkWell(
            borderRadius: BorderRadius.circular(NiuRadius.lg),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 64),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      today ? '今天' : '週${_weekdayShort[index]}',
                      maxLines: 1,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: active
                            ? colors.onAccent.withValues(alpha: .8)
                            : today
                            ? colors.accent
                            : colors.inkTertiary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _weekdayShort[index],
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: fg,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: !hasLessons
                            ? Colors.transparent
                            : active
                            ? colors.onAccent
                            : colors.accent,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LessonTile extends StatelessWidget {
  const _LessonTile({required this.lesson, this.current = false, this.onOpen});
  final ScheduleLesson lesson;
  final bool current;
  final void Function(String course)? onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = NiuColors.of(context);
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final compact = MediaQuery.sizeOf(context).width < 360 && scale > 1.5;
    final tint = customCourseTint(lesson.colorId);
    final card = NiuCard(
      color: tint?.background(context),
      onTap: onOpen == null ? null : () => onOpen!(lesson.name),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: NiuSpacing.sm,
            runSpacing: NiuSpacing.xs,
            children: [
              if (current)
                const NiuBadge(label: '上課中', tone: NiuTone.accent, solid: true),
              if (lesson.customId != null)
                tint == null
                    ? const NiuBadge(label: '自訂')
                    : _TintBadge(label: '自訂', tint: tint),
              NiuBadge(label: lesson.periodLabel, tone: NiuTone.accent),
              if (compact) NiuBadge(label: '${lesson.start}–${lesson.end}'),
            ],
          ),
          const SizedBox(height: NiuSpacing.sm),
          Text(
            lesson.name,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          if (lesson.teacher.isNotEmpty || lesson.room.isNotEmpty)
            const SizedBox(height: NiuSpacing.sm),
          if (lesson.room.isNotEmpty)
            _detail(context, NiuIcons.location, lesson.room),
          if (lesson.teacher.isNotEmpty)
            _detail(context, NiuIcons.person, lesson.teacher),
        ],
      ),
    );
    if (compact) return card;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: scale > 1.5 ? 76 : 52,
            child: Padding(
              padding: const EdgeInsets.only(top: NiuSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    lesson.start,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: current ? colors.accent : colors.ink,
                      fontFeatures: tabularFigures,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    lesson.end,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontFeatures: tabularFigures,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: NiuSpacing.sm),
          Expanded(child: card),
        ],
      ),
    );
  }

  Widget _detail(BuildContext context, IconData icon, String text) => Padding(
    padding: const EdgeInsets.only(top: 2),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 16, color: NiuColors.of(context).inkTertiary),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(text, style: Theme.of(context).textTheme.bodySmall),
        ),
      ],
    ),
  );
}

/// 「自訂」 filled with a custom course's chosen colour.
class _TintBadge extends StatelessWidget {
  const _TintBadge({required this.label, required this.tint});
  final String label;
  final LessonTint tint;
  @override
  Widget build(BuildContext context) {
    // Solid, so it stands out on a card washed in the same colour.
    final fill = tint.foreground(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(NiuRadius.pill),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: ThemeData.estimateBrightnessForColor(fill) == Brightness.dark
              ? Colors.white
              : Colors.black,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
