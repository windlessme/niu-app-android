import 'package:flutter/material.dart';
import '../../shared/shared.dart';
import 'attendance/attendance_screen.dart';
import 'course_detail_presentation.dart';
import 'course_detail_widgets.dart';
import 'course_resource_tile.dart';
import 'moodle_assignment_screen.dart';
import 'moodle_forum_screen.dart';
import 'moodle_links.dart';
import 'moodle_module_open.dart';
import 'moodle_question_screen.dart';
import 'moodle_questions.dart';
import 'moodle_repository.dart';
import 'moodle_course_screen.dart';
import 'course_overview.dart';

/// One part of a course, with its own search.
class CourseDestinationScreen extends StatefulWidget {
  const CourseDestinationScreen({
    super.key,
    required this.overview,
    required this.destination,
    required this.repository,
    required this.course,
    this.initialQuery = '',
  });
  final CourseOverview overview;
  final CourseDestination destination;
  final MoodleRepository repository;
  final Json course;
  final String initialQuery;
  @override
  State<CourseDestinationScreen> createState() =>
      _CourseDestinationScreenState();
}

class _CourseDestinationScreenState extends State<CourseDestinationScreen> {
  late final query = TextEditingController(text: widget.initialQuery);
  CourseDestination get d => widget.destination;
  CourseOverview get overview => widget.overview;
  int get courseId => number(widget.course['id']);

  /// 公告 newest first; 作業 nearest deadline first. Either can be flipped.
  bool forward = true;

  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  bool matches(Iterable<Object?> texts) {
    final q = query.text.trim().toLowerCase();
    return q.isEmpty || texts.any((t) => plain(t).toLowerCase().contains(q));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: overview,
    builder: (context, _) {
      final part = overview.part(d);
      final sortable =
          d == CourseDestination.announcements ||
          d == CourseDestination.assignments;
      return NiuScrollPage(
        title: d.title,
        onRefresh: () => overview.retry(d),
        actions: [
          if (sortable)
            NiuIconButton(
              icon: Icons.swap_vert_rounded,
              tooltip: d == CourseDestination.assignments
                  ? (forward ? '截止日：近的在上' : '截止日：遠的在上')
                  : (forward ? '最新的在上' : '最舊的在上'),
              onPressed: () => setState(() => forward = !forward),
            ),
        ],
        children: [
          if (d != CourseDestination.attendance) ...[
            NiuSearchField(
              controller: query,
              hint: '搜尋${d.title}',
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: NiuSpacing.lg),
          ],
          if (part.loading && !part.loaded)
            NiuLoading(message: '正在載入${d.title}')
          else if (part.error != null && !part.loaded)
            NiuError(title: '${d.title}載入失敗', onRetry: () => overview.retry(d))
          else
            ..._items(context),
        ],
      );
    },
  );

  List<Widget> _empty(String title, String message, IconData icon) => [
    NiuEmpty(
      icon: query.text.trim().isEmpty ? icon : NiuIcons.search,
      title: query.text.trim().isEmpty ? title : '找不到符合的結果',
      message: query.text.trim().isEmpty ? message : '換個關鍵字試試。',
    ),
  ];

  List<Widget> _items(BuildContext context) {
    final repository = widget.repository;
    switch (d) {
      case CourseDestination.assignments:
        final list = [
          for (final a in overview.assignments.data ?? const <Json>[])
            if (matches([a['name']])) a,
        ];
        if (list.isEmpty) {
          return _empty('沒有作業', '老師指派的作業會依截止時間排在這裡。', NiuIcons.assignment);
        }
        return [
          for (final a in forward ? list : list.reversed)
            courseAssignmentItem(context, repository, a),
        ];
      case CourseDestination.announcements:
        final list = [
          for (final a in overview.latestAnnouncements)
            if (matches([
              a['subject'],
              a['name'],
              a['message'],
              a['userfullname'],
            ]))
              a,
        ];
        if (list.isEmpty) {
          return _empty('還沒有公告', '老師發布的消息會出現在這裡。', NiuIcons.announcement);
        }
        return [
          for (final a in forward ? list : list.reversed)
            courseDiscussionItem(context, repository, a),
        ];
      case CourseDestination.resources:
        final searching = query.text.trim().isNotEmpty;
        final sections = [
          for (final s in overview.resourceSections)
            if ([
                  for (final m in objects(s['modules']))
                    if (matches([m['name'], s['name']])) m,
                ]
                case final modules
                when modules.isNotEmpty ||
                    (!searching && plain(s['summary']).isNotEmpty))
              {...s, 'modules': modules},
        ];
        if (sections.isEmpty) {
          return _empty('還沒有資源', '老師上傳的講義、討論區和其他資源會依週次排在這裡。', NiuIcons.folder);
        }
        return [
          for (final s in sections)
            _section(
              context,
              plain(s['name']),
              summary: searching ? '' : plain(s['summary']),
              rows: [
                for (final m in objects(s['modules']))
                  CourseResourceTile(
                    module: m,
                    onTap: () =>
                        openMoodleModule(context, repository, courseId, m),
                  ),
              ],
            ),
        ];
      case CourseDestination.questions:
        final sections = [
          for (final s in overview.questionSections)
            if ([
                  for (final m in s.modules)
                    if (matches([m['name'], s.name])) m,
                ]
                case final modules when modules.isNotEmpty)
              (name: s.name, modules: modules),
        ];
        if (sections.isEmpty) {
          return _empty(
            '目前沒有問答活動',
            '老師開放的測驗、即時問答、選擇與問卷會出現在這裡。',
            Icons.quiz_outlined,
          );
        }
        return [
          Padding(
            padding: const EdgeInsets.only(bottom: NiuSpacing.lg),
            child: Text(
              '選擇活動後，可以在 App 內查看題目與作答。開放時間、提交與結果以 M 園區為準。',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          for (final s in sections)
            _section(
              context,
              s.name,
              rows: [
                for (final m in s.modules)
                  NiuRow(
                    icon: Icons.quiz_outlined,
                    hue: NiuHue.pink,
                    title: plain(m['name']),
                    subtitle: MoodleQuestionKind.entry(m) == null
                        ? '尚未開放或未符合存取條件'
                        : MoodleQuestionKind.of(m)!.title,
                    onTap: MoodleQuestionKind.entry(m) == null
                        ? null
                        : () => pushMoodle(
                            context,
                            MoodleQuestionScreen(
                              repository: repository,
                              module: m,
                            ),
                          ),
                  ),
              ],
            ),
        ];
      case CourseDestination.attendance:
        // The overview already read these; the page list scrolls them.
        return [
          AttendanceSectionList(
            repository: repository,
            sections: overview.attendance.data ?? const [],
            onRetry: () => overview.retry(d),
          ),
        ];
      case CourseDestination.grades:
        final list = [
          for (final g in overview.grades.data ?? const <Json>[])
            if (matches([g['itemname'], g['gradeformatted']])) g,
        ];
        if (list.isEmpty) {
          return _empty('還沒有成績', '老師公布的評分項目會出現在這裡。', NiuIcons.grades);
        }
        return [for (final g in list) courseGradeItem(context, g)];
    }
  }

  Widget _section(
    BuildContext context,
    String name, {
    String summary = '',
    required List<Widget> rows,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: NiuSpacing.xl),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(
            left: NiuSpacing.xs,
            bottom: NiuSpacing.sm,
          ),
          child: Semantics(
            header: true,
            child: Text(
              courseDateRange(name),
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
        ),
        if (summary.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: NiuSpacing.sm),
            child: NiuWell(
              padding: const EdgeInsets.all(NiuSpacing.lg),
              child: SelectableText(summary),
            ),
          ),
        if (rows.isNotEmpty) NiuGroup(children: rows),
      ],
    ),
  );
}

Widget courseDiscussionItem(
  BuildContext context,
  MoodleRepository repository,
  Json d,
) => CourseDetailItem(
  title: plain(d['subject'] ?? d['name']),
  metadata:
      '${plain(d['userfullname']).isEmpty ? '作者未提供' : plain(d['userfullname'])} · ${campusTime(d['timemodified'] ?? d['timecreated'])}',
  excerpt: plain(d['message']),
  children: [
    for (final file in objects(d['attachments'] ?? []))
      MoodleAttachmentButton(
        name: plain(file['filename']),
        onPressed: file['fileurl'] is String
            ? () => openMoodleUrl(
                context,
                repository,
                file['fileurl'],
                plain(file['filename']),
                file: true,
              )
            : null,
      ),
  ],
  onTap: () => pushMoodle(
    context,
    MoodleDiscussionScreen(repository: repository, discussion: d),
  ),
);

Widget courseAssignmentItem(
  BuildContext context,
  MoodleRepository repository,
  Json a,
) {
  final status = CourseOverview.status(a);
  return CourseDetailItem(
    badge: Wrap(
      spacing: NiuSpacing.sm,
      runSpacing: NiuSpacing.xs,
      children: [
        NiuBadge(label: submissionLabel(status), tone: submissionTone(status)),
        if (a['graded'] is bool)
          NiuBadge(
            label: a['graded'] == true ? '已評分' : '尚未評分',
            tone: a['graded'] == true ? NiuTone.success : NiuTone.neutral,
          ),
      ],
    ),
    title: plain(a['name']),
    metadata: '截止 ${campusTime(a['duedate'])}',
    onTap: () => pushMoodle(
      context,
      MoodleAssignmentScreen(repository: repository, assignment: a),
    ),
  );
}

Widget courseGradeItem(BuildContext context, Json g) {
  final theme = Theme.of(context);
  final value = gradeValue(g['gradeformatted']);
  final published = value != '未提供';
  return Padding(
    padding: const EdgeInsets.only(bottom: NiuSpacing.md),
    child: NiuCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  plain(g['itemname']).isEmpty ? '課程總成績' : plain(g['itemname']),
                  style: theme.textTheme.titleMedium,
                ),
              ),
              const SizedBox(width: NiuSpacing.md),
              Text(
                published ? value : '尚未公布',
                style:
                    (published
                            ? theme.textTheme.headlineSmall
                            : theme.textTheme.titleSmall?.copyWith(
                                color: NiuColors.of(context).inkTertiary,
                              ))
                        ?.copyWith(fontFeatures: tabularFigures),
              ),
            ],
          ),
          const SizedBox(height: NiuSpacing.sm),
          NiuKeyValue(label: '範圍', value: gradeValue(g['rangeformatted'])),
          NiuKeyValue(
            label: '百分比',
            value: gradeValue(g['percentageformatted']),
          ),
          NiuKeyValue(label: '權重', value: gradeValue(g['weightformatted'])),
          if (plain(g['feedback']).isNotEmpty) ...[
            const SizedBox(height: NiuSpacing.sm),
            NiuWell(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('老師回饋', style: theme.textTheme.labelMedium),
                  const SizedBox(height: NiuSpacing.xs),
                  SelectableText(plain(g['feedback'])),
                ],
              ),
            ),
          ],
        ],
      ),
    ),
  );
}
