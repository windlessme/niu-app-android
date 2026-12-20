import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../shared/shared.dart';
import 'course_files.dart';
import 'moodle_forum_screen.dart';
import 'moodle_links.dart';
import 'moodle_repository.dart';

/// One course announcement in the list across every course.
class CourseAnnouncement {
  const CourseAnnouncement({
    required this.discussion,
    required this.courseId,
    required this.courseName,
  });
  final Json discussion;
  final int courseId;
  final String courseName;

  String get id => '${discussion['discussion'] ?? discussion['id']}';

  /// The discussion's first post, which Moodle marks read.
  int? get post => int.tryParse('${discussion['id']}');

  /// Moodle's own unread count, when it tracks this forum.
  int? get moodleUnread => discussion['tracked'] == true
      ? int.tryParse('${discussion['numunread']}')
      : null;
  String get title => plain(discussion['subject'] ?? discussion['name']);
  String get author => plain(discussion['userfullname']);
  String get excerpt => plain(discussion['message']).trim();
  int get seconds =>
      int.tryParse(
        '${discussion['timemodified'] ?? discussion['timecreated']}',
      ) ??
      0;
  DateTime get time => DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
}

/// Which announcements were opened. Where Moodle tracks the forum its own
/// unread count decides, so the website and the app agree; elsewhere it is
/// kept on this phone, and anything from before the first use counts as
/// read, so a new student is not greeted by a whole semester of posts.
class AnnouncementReads {
  AnnouncementReads._(this._prefs, this._read, this.since);
  static const readKey = 'moodle.announcements.read';
  static const sinceKey = 'moodle.announcements.since';
  final SharedPreferences _prefs;
  final Set<String> _read;

  /// Seconds; older announcements are read.
  final int since;

  static Future<AnnouncementReads> load({DateTime? now}) async {
    final prefs = await SharedPreferences.getInstance();
    var since = prefs.getInt(sinceKey);
    if (since == null) {
      since =
          (now ?? DateTime.now())
              .subtract(const Duration(days: 14))
              .millisecondsSinceEpoch ~/
          1000;
      await prefs.setInt(sinceKey, since);
    }
    return AnnouncementReads._(prefs, {
      ...?prefs.getStringList(readKey),
    }, since);
  }

  bool unread(CourseAnnouncement a) {
    if (_read.contains(a.id)) return false;
    final moodle = a.moodleUnread;
    return moodle != null ? moodle > 0 : a.seconds > since;
  }

  Future<void> mark(Iterable<CourseAnnouncement> items) async {
    _read.addAll(items.map((a) => a.id));
    await _prefs.setStringList(readKey, _read.toList());
  }

  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(readKey);
    await prefs.remove(sinceKey);
  }
}

/// Loads every course's announcements, newest first. A course that fails is
/// left out rather than failing the rest.
class AnnouncementsController extends ChangeNotifier {
  AnnouncementsController(this.repository);
  final MoodleRepository repository;

  Map<int, String> courses = {};
  Map<int, NiuHue> hues = {};
  List<CourseAnnouncement>? items;
  AnnouncementReads? reads;
  bool loading = false, failed = false;
  int _generation = 0;

  int get unread =>
      reads == null ? 0 : (items ?? const []).where(reads!.unread).length;

  void show(Map<int, String> courses, {Map<int, NiuHue> hues = const {}}) {
    this.hues = hues;
    final same =
        courses.length == this.courses.length &&
        courses.keys.every(this.courses.containsKey);
    if (same && (items != null || loading)) return;
    this.courses = courses;
    items = null;
    reload();
  }

  Future<void> reload() async {
    final generation = ++_generation;
    loading = true;
    failed = false;
    notifyListeners();
    try {
      reads ??= await AnnouncementReads.load();
      var failures = 0;
      final lists = await Future.wait([
        for (final MapEntry(key: id, value: name) in courses.entries)
          repository
              .trackedAnnouncements(id)
              .then(
                (list) => [
                  for (final d in list)
                    CourseAnnouncement(
                      discussion: d,
                      courseId: id,
                      courseName: name,
                    ),
                ],
              )
              .catchError((Object _) {
                failures++;
                return <CourseAnnouncement>[];
              }),
      ]);
      if (generation != _generation) return;
      items = [for (final l in lists) ...l]
        ..sort((a, b) => b.seconds.compareTo(a.seconds));
      failed = courses.isNotEmpty && failures == courses.length;
    } catch (_) {
      if (generation != _generation) return;
      failed = true;
    }
    loading = false;
    notifyListeners();
  }

  /// Marks it read and opens it.
  void open(BuildContext context, CourseAnnouncement a) {
    reads?.mark([a]);
    _markOnMoodle([a]);
    notifyListeners();
    pushMoodle(
      context,
      MoodleDiscussionScreen(repository: repository, discussion: a.discussion),
    );
  }

  /// Best effort: the phone's record already shows them read.
  Future<void> _markOnMoodle(Iterable<CourseAnnouncement> items) async {
    final posts = [
      for (final a in items)
        if ((a.moodleUnread ?? 0) > 0 && a.post != null) a.post!,
    ];
    try {
      await repository.markPostsRead(posts);
    } catch (_) {}
  }

  Future<void> markAll() async {
    final all = items ?? const <CourseAnnouncement>[];
    unawaited(_markOnMoodle(all));
    await reads?.mark(all);
    notifyListeners();
  }
}

/// The row on M 園區 that leads to every course's announcements.
class MoodleAnnouncementsEntry extends StatelessWidget {
  const MoodleAnnouncementsEntry({super.key, required this.controller});
  final AnnouncementsController controller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final unread = controller.unread;
      return NiuGroup(
        children: [
          NiuRow(
            icon: NiuIcons.announcement,
            hue: NiuHue.orange,
            title: '所有課程公告',
            subtitle: controller.items == null
                ? (controller.failed ? '載入失敗，點進去重試' : '載入中…')
                : unread > 0
                ? '$unread 則未讀'
                : '沒有未讀公告',
            trailing: unread > 0
                ? NiuBadge(label: '$unread', tone: NiuTone.accent, solid: true)
                : null,
            chevron: true,
            onTap: () => pushMoodle(
              context,
              MoodleAnnouncementsScreen(controller: controller),
            ),
          ),
        ],
      );
    },
  );
}

/// Every course's announcements in one list, newest first.
class MoodleAnnouncementsScreen extends StatefulWidget {
  const MoodleAnnouncementsScreen({super.key, required this.controller});
  final AnnouncementsController controller;
  @override
  State<MoodleAnnouncementsScreen> createState() =>
      _MoodleAnnouncementsScreenState();
}

class _MoodleAnnouncementsScreenState extends State<MoodleAnnouncementsScreen> {
  bool unreadOnly = false;
  int? course;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final c = widget.controller;
      final now = DateTime.now();
      final all = c.items ?? const <CourseAnnouncement>[];
      final shown = [
        for (final a in all)
          if ((course == null || a.courseId == course) &&
              (!unreadOnly || (c.reads?.unread(a) ?? false)))
            a,
      ];
      final withPosts = {for (final a in all) a.courseId};
      return NiuScrollPage(
        title: '所有課程公告',
        onRefresh: c.reload,
        actions: [
          if (c.unread > 0)
            TextButton(onPressed: c.markAll, child: const Text('全部標為已讀')),
        ],
        children: [
          NiuFilterBar<bool>(
            options: [(false, '全部'), (true, '只看未讀（${c.unread}）')],
            value: unreadOnly,
            onChanged: (v) => setState(() => unreadOnly = v),
          ),
          const SizedBox(height: NiuSpacing.sm),
          NiuFilterBar<int?>(
            options: [
              (null, '所有課程'),
              for (final MapEntry(key: id, value: name) in c.courses.entries)
                if (withPosts.contains(id)) (id, name),
            ],
            value: course,
            onChanged: (v) => setState(() => course = v),
          ),
          const SizedBox(height: NiuSpacing.lg),
          if (c.items == null)
            c.failed
                ? NiuError(
                    title: '公告載入失敗',
                    message: '檢查網路後再試一次。',
                    onRetry: c.reload,
                  )
                : const NiuLoading(message: '正在讀取各課程公告')
          else if (shown.isEmpty)
            NiuEmpty(
              icon: NiuIcons.announcement,
              title: unreadOnly ? '沒有未讀公告' : '還沒有公告',
              message: unreadOnly ? '新的公告會標成未讀。' : '老師發布的消息會出現在這裡。',
            )
          else
            NiuGroup(
              children: [
                for (final a in shown)
                  _AnnouncementRow(
                    item: a,
                    unread: c.reads?.unread(a) ?? false,
                    hue: c.hues[a.courseId],
                    now: now,
                    onTap: () => c.open(context, a),
                  ),
              ],
            ),
        ],
      );
    },
  );
}

class _AnnouncementRow extends StatelessWidget {
  const _AnnouncementRow({
    required this.item,
    required this.unread,
    required this.hue,
    required this.now,
    required this.onTap,
  });
  final CourseAnnouncement item;
  final bool unread;
  final NiuHue? hue;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => NiuRow(
    leading: Container(
      width: 4,
      height: 36,
      decoration: BoxDecoration(
        color: (hue ?? NiuHue.blue).foreground(context),
        borderRadius: BorderRadius.circular(2),
      ),
    ),
    title: item.title,
    subtitle: [
      item.courseName,
      if (item.seconds > 0) CourseFile.dayLabel(item.time, now),
      if (item.author.isNotEmpty) item.author,
    ].join(' · '),
    trailing: unread ? const NiuBadge(label: '未讀', tone: NiuTone.accent) : null,
    chevron: true,
    onTap: onTap,
  );
}
