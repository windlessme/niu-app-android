import 'dart:async';

import 'package:flutter/material.dart';
import '../../shared/shared.dart';
import 'course_files.dart';
import 'course_presentation.dart';
import 'course_widgets.dart';
import 'moodle_assignment_screen.dart';
import 'moodle_forum_screen.dart';
import 'moodle_links.dart';
import 'moodle_repository.dart';
import 'moodle_upcoming.dart';
import 'course_overview.dart';
export 'course_overview.dart';
import 'course_destination_screen.dart';
export 'course_destination_screen.dart';

/// A course, as on iOS: who teaches it, what is due next, the latest news
/// and every part of the course one tap away, with search across all of it.
class MoodleCourseScreen extends StatefulWidget {
  const MoodleCourseScreen({
    super.key,
    required this.repository,
    required this.course,
  });
  final MoodleRepository repository;
  final Json course;
  @override
  State<MoodleCourseScreen> createState() => _MoodleCourseScreenState();
}

class _MoodleCourseScreenState extends State<MoodleCourseScreen> {
  late final presentation = CoursePresentation(widget.course);
  late final overview = CourseOverview(
    widget.repository,
    number(widget.course['id']),
  );
  final query = TextEditingController();
  Timer? clock;

  @override
  void initState() {
    super.initState();
    overview.load();
    // Deadlines read 「2 小時後」; keep them current.
    clock = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    clock?.cancel();
    overview.dispose();
    query.dispose();
    super.dispose();
  }

  void open(CourseDestination d, {String search = ''}) => pushMoodle(
    context,
    CourseDestinationScreen(
      overview: overview,
      destination: d,
      repository: widget.repository,
      course: widget.course,
      initialQuery: search,
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: overview,
    builder: (context, _) {
      final searching = query.text.trim().isNotEmpty;
      return NiuScrollPage(
        title: '課程',
        onRefresh: overview.load,
        children: [
          if (!searching) ...[
            _header(context),
            const SizedBox(height: NiuSpacing.md),
          ],
          NiuSearchField(
            controller: query,
            hint: '搜尋整門課',
            onChanged: (_) => setState(() {}),
          ),
          if (searching) ..._search(context) else ..._sections(context),
        ],
      );
    },
  );

  Widget _header(BuildContext context) {
    final theme = Theme.of(context);
    final summary = [
      ('下一份待繳', overview.nextDeadline(DateTime.now())),
      if (overview.attendancePercent case final p?) ('出席率', '$p%'),
      if (overview.currentGrade case final g?) ('目前成績', g),
    ];
    return NiuCard(
      padding: const EdgeInsets.all(NiuSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(presentation.title, style: theme.textTheme.headlineSmall),
          if (presentation.teacher.isNotEmpty) ...[
            const SizedBox(height: NiuSpacing.xs),
            Text(presentation.teacher, style: theme.textTheme.bodySmall),
          ],
          const SizedBox(height: NiuSpacing.lg),
          Wrap(
            spacing: NiuSpacing.xxl,
            runSpacing: NiuSpacing.md,
            children: [
              for (final (label, value) in summary)
                Semantics(
                  label: '$label $value',
                  excludeSemantics: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: theme.textTheme.labelMedium),
                      const SizedBox(height: 2),
                      Text(value, style: theme.textTheme.titleSmall),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// Loading or a failure of one part, without hiding what it already has.
  Widget _status(CourseDestination d) {
    final part = overview.part(d);
    if (part.loading && !part.loaded) {
      return Padding(
        padding: const EdgeInsets.only(bottom: NiuSpacing.sm),
        child: NiuLoading(message: '正在載入${d.title}'),
      );
    }
    if (part.error != null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: NiuSpacing.sm),
        child: NiuBanner(
          tone: NiuTone.warning,
          message: part.loaded ? '${d.title}更新失敗，保留上次資料' : '${d.title}更新失敗',
          actionLabel: '重試',
          onAction: () => overview.retry(d),
        ),
      );
    }
    return const SizedBox.shrink();
  }

  List<Widget> _sections(BuildContext context) {
    final now = DateTime.now();
    final files = overview.contents.loaded
        ? CourseFile.from(overview.resourceSections)
        : const <CourseFile>[];
    final pending = overview.pending;
    final latest = overview.latestAnnouncements.take(3).toList();
    return [
      NiuSection(
        title: '待繳作業',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _status(CourseDestination.assignments),
            if (overview.assignments.loaded)
              NiuGroup(
                children: [
                  if (pending.isEmpty)
                    NiuRow(
                      title: overview.unknown > 0
                          ? '${overview.unknown} 份作業狀態未知，請到作業頁確認'
                          : '沒有待繳作業',
                      chevron: false,
                    ),
                  for (final a in pending.take(3))
                    NiuRow(
                      icon: NiuIcons.assignment,
                      hue: NiuHue.blue,
                      title: plain(a['name']),
                      subtitle: number(a['duedate']) > 0
                          ? UpcomingRules.deadline(
                              DateTime.fromMillisecondsSinceEpoch(
                                number(a['duedate']) * 1000,
                              ),
                              now,
                            )
                          : '未設定截止日',
                      onTap: () => pushMoodle(
                        context,
                        MoodleAssignmentScreen(
                          repository: widget.repository,
                          assignment: a,
                        ),
                      ),
                    ),
                  if (pending.length > 3)
                    NiuRow(
                      title: '查看全部作業（${pending.length}）',
                      onTap: () => open(CourseDestination.assignments),
                    ),
                ],
              ),
          ],
        ),
      ),
      NiuSection(
        title: '最新公告',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _status(CourseDestination.announcements),
            if (overview.announcements.loaded)
              NiuGroup(
                children: [
                  if (latest.isEmpty)
                    const NiuRow(title: '目前沒有公告', chevron: false),
                  for (final d in latest)
                    NiuRow(
                      title: plain(d['subject'] ?? d['name']),
                      subtitle:
                          '${plain(d['userfullname'])}・${campusTime(d['timemodified'] ?? d['timecreated'])}',
                      onTap: () => pushMoodle(
                        context,
                        MoodleDiscussionScreen(
                          repository: widget.repository,
                          discussion: d,
                        ),
                      ),
                    ),
                  if (latest.isNotEmpty)
                    NiuRow(
                      title: '查看全部公告',
                      onTap: () => open(CourseDestination.announcements),
                    ),
                ],
              ),
          ],
        ),
      ),
      if (files.isNotEmpty)
        NiuSection(
          title: '最近的教材',
          child: NiuGroup(
            children: [
              for (final f in files.take(3))
                CourseFileRow(file: f, repository: widget.repository, now: now),
              NiuRow(
                title: '查看全部教材（${files.length}）',
                onTap: () => pushMoodle(
                  context,
                  CourseFilesScreen(
                    repository: widget.repository,
                    files: files,
                  ),
                ),
              ),
            ],
          ),
        ),
      NiuSection(
        title: '課程內容',
        child: NiuGroup(
          children: [
            for (final d in CourseDestination.values)
              NiuRow(
                icon: d.icon,
                hue: d.hue,
                title: d.title,
                value: overview.detail(d),
                onTap: () => open(d),
              ),
            NiuRow(
              icon: NiuIcons.document,
              hue: NiuHue.gray,
              title: '課程說明',
              onTap: () => pushMoodle(
                context,
                Scaffold(
                  appBar: const NiuAppBar(title: '課程說明'),
                  body: ListView(
                    padding: const EdgeInsets.all(NiuSpacing.gutter),
                    children: [MoodleCourseInformation(course: presentation)],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _search(BuildContext context) {
    final groups = [
      for (final d in CourseDestination.values)
        (d, overview.search(d, query.text)),
    ];
    final settled = CourseDestination.values.every(
      (d) => overview.part(d).loaded || overview.part(d).error != null,
    );
    if (settled && groups.every((g) => g.$2.isEmpty)) {
      return [
        const SizedBox(height: NiuSpacing.xl),
        NiuEmpty(
          icon: NiuIcons.search,
          title: '找不到符合的結果',
          message: '找不到符合「${query.text.trim()}」的項目，請試試其他關鍵字。',
        ),
      ];
    }
    return [
      for (final (d, results) in groups)
        if (results.isNotEmpty || !overview.part(d).loaded)
          NiuSection(
            title: overview.part(d).loaded
                ? '${d.title}（${results.length}）'
                : d.title,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _status(d),
                if (results.isNotEmpty)
                  NiuGroup(
                    children: [
                      for (final r in results.take(3))
                        NiuRow(
                          title: r.title,
                          subtitle: r.subtitle,
                          onTap: () => open(d, search: query.text),
                        ),
                      NiuRow(
                        title: '查看全部${d.title}（${results.length}）',
                        onTap: () => open(d, search: query.text),
                      ),
                    ],
                  ),
              ],
            ),
          ),
    ];
  }
}
