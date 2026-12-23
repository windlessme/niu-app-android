import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/demo/demo_data.dart';
import '../../core/session/campus_session.dart';
import '../../core/session/portal_snapshot_cache.dart';
import '../../shared/shared.dart';
export 'grades_scripts.dart';

/// One course on 學生查詢當學期預警 (GRD3060). The school marks the reasons
/// with disabled checkboxes, not text.
class GradeWarning {
  const GradeWarning({
    required this.name,
    this.code = '',
    this.teacher = '',
    this.className = '',
    this.warned = false,
    this.grade = false,
    this.attendance = false,
    this.assessment = false,
    this.other = '',
  });
  final String name, code, teacher, className, other;
  final bool warned;

  /// 期中評量成績, 出席率 and 報告/評量.
  final bool grade, attendance, assessment;

  List<String> get reasons => [
    if (grade) '期中評量',
    if (attendance) '出席率',
    if (assessment) '報告/評量',
    if (other.isNotEmpty) other,
  ];

  static GradeWarning? fromJson(Object? json) {
    if (json is! Map) return null;
    final name = '${json['name'] ?? ''}'.trim();
    if (name.isEmpty) return null;
    String text(String key) => '${json[key] ?? ''}'.trim();
    return GradeWarning(
      name: name,
      code: text('code'),
      teacher: text('teacher'),
      className: text('className'),
      warned: json['warned'] == true,
      grade: json['grade'] == true,
      attendance: json['attendance'] == true,
      assessment: json['assessment'] == true,
      other: text('other'),
    );
  }

  /// The courses in a 期中 snapshot; null when warnings were not read
  /// (older snapshots, or the school page did not answer).
  static List<GradeWarning>? parse(Map snapshot) {
    final list = snapshot['warnings'];
    if (list is! List) return null;
    return [for (final item in list) ?fromJson(item)];
  }
}

/// Home reminder preferences, and the 期中 snapshot it reads.
class GradeWarningMemory {
  const GradeWarningMemory._();
  static const _enabledKey = 'grades.warningReminder';
  static const _dismissedKey = 'grades.warningDismissed';
  static const _collapsedKey = 'grades.warningCollapsed';

  /// Whether home shows the reminder at all; on unless turned off in 設定.
  static final enabled = ValueNotifier<bool>(true);

  /// Whether the 期中 tab shows the warning card folded; folded unless
  /// opened.
  static final collapsed = ValueNotifier<bool>(true);

  /// Bumped when a new 期中 snapshot arrives or a reminder is closed.
  static final revision = ValueNotifier<int>(0);

  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      enabled.value = prefs.getBool(_enabledKey) ?? true;
      collapsed.value = prefs.getBool(_collapsedKey) ?? true;
    } catch (_) {}
  }

  static Future<void> toggleCollapsed() async {
    collapsed.value = !collapsed.value;
    try {
      await (await SharedPreferences.getInstance()).setBool(
        _collapsedKey,
        collapsed.value,
      );
    } catch (_) {}
  }

  static Future<void> setEnabled(bool value) async {
    enabled.value = value;
    try {
      await (await SharedPreferences.getInstance()).setBool(_enabledKey, value);
    } catch (_) {}
  }

  /// Identifies one set of warned courses, so a closed reminder comes back
  /// only when the set changes. Course codes only, nothing else.
  static String signature(List<GradeWarning> warned) => ([
    for (final w in warned) w.code.isEmpty ? w.name : w.code,
  ]..sort()).join(',');

  static Future<bool> dismissed(String signature) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_dismissedKey) == signature;
    } catch (_) {
      return false;
    }
  }

  /// Which warned courses were dismissed is the account's, so logout
  /// forgets it; the on/off and folded preferences are the device's.
  static Future<void> forgetDismissed() async {
    try {
      await (await SharedPreferences.getInstance()).remove(_dismissedKey);
    } catch (_) {}
    revision.value++;
  }

  static Future<void> dismiss(String signature) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_dismissedKey, signature);
    } catch (_) {}
    revision.value++;
  }

  /// Warned courses from the last 期中 read on this device.
  static Future<List<GradeWarning>> warned(CampusSession session) async {
    final Map? snapshot = session.isDemo
        ? DemoData.grades('midterm')
        : (await PortalSnapshotCache.of(session).read('grades.midterm'))?.data;
    return [
      for (final w in GradeWarning.parse(snapshot ?? const {}) ?? const [])
        if (w.warned) w,
    ];
  }
}

/// The 期中預警 block at the top of the 期中 tab.
class GradeWarningSection extends StatelessWidget {
  const GradeWarningSection({super.key, required this.warnings});

  /// Null when the school page could not be read this time.
  final List<GradeWarning>? warnings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final list = warnings;
    if (list == null) {
      return const NiuBanner(
        tone: NiuTone.neutral,
        message: '這次沒有讀到期中預警，下拉重新整理再試一次。',
      );
    }
    final warned = [
      for (final w in list)
        if (w.warned) w,
    ];
    if (warned.isEmpty) {
      return NiuCard(
        child: Row(
          children: [
            const NiuIconTile(icon: NiuIcons.success, hue: NiuHue.green),
            const SizedBox(width: NiuSpacing.md),
            Expanded(
              child: Text(
                list.isEmpty ? '目前沒有期中預警資料' : '這學期沒有期中預警',
                style: theme.textTheme.titleMedium,
              ),
            ),
          ],
        ),
      );
    }
    final colors = NiuColors.of(context);
    return ValueListenableBuilder<bool>(
      valueListenable: GradeWarningMemory.collapsed,
      builder: (context, folded, _) => NiuCard(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              button: true,
              expanded: !folded,
              label: '期中預警 ${warned.length} 科',
              excludeSemantics: true,
              child: InkWell(
                onTap: GradeWarningMemory.toggleCollapsed,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    NiuSpacing.lg,
                    NiuSpacing.md,
                    NiuSpacing.md,
                    NiuSpacing.md,
                  ),
                  child: Row(
                    children: [
                      const NiuIconTile(
                        icon: Icons.warning_amber_rounded,
                        hue: NiuHue.orange,
                      ),
                      const SizedBox(width: NiuSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '期中預警 ${warned.length} 科',
                              style: theme.textTheme.titleMedium,
                            ),
                            if (folded)
                              Text(
                                [for (final w in warned) w.name].join('、'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall,
                              ),
                          ],
                        ),
                      ),
                      AnimatedRotation(
                        turns: folded ? -0.25 : 0,
                        duration: NiuMotion.duration(context),
                        child: Icon(
                          Icons.expand_more_rounded,
                          color: colors.inkSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (!folded)
              for (final w in warned) ...[
                Divider(
                  height: 1,
                  indent: NiuSpacing.lg,
                  color: colors.hairline,
                ),
                _WarningRow(warning: w),
              ],
          ],
        ),
      ),
    );
  }
}

class _WarningRow extends StatelessWidget {
  const _WarningRow({required this.warning});
  final GradeWarning warning;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final w = warning;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: NiuSpacing.lg,
        vertical: NiuSpacing.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(w.name, style: theme.textTheme.titleMedium),
          if (w.teacher.isNotEmpty)
            Text(w.teacher, style: theme.textTheme.bodySmall),
          if (w.reasons.isNotEmpty) ...[
            const SizedBox(height: NiuSpacing.sm),
            Wrap(
              spacing: NiuSpacing.xs,
              runSpacing: NiuSpacing.xs,
              children: [
                for (final reason in w.reasons)
                  NiuBadge(label: reason, tone: NiuTone.warning),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Home card listing warned courses from the last 期中 read. Closing it
/// hides this set of courses; turning it off lives in 設定.
class GradeWarningReminder extends StatefulWidget {
  const GradeWarningReminder({super.key, this.session});
  final CampusSession? session;
  @override
  State<GradeWarningReminder> createState() => _GradeWarningReminderState();
}

class _GradeWarningReminderState extends State<GradeWarningReminder> {
  late final session = widget.session ?? CampusSession.instance;
  List<GradeWarning> warned = const [];
  String? signature;
  int generation = 0;

  @override
  void initState() {
    super.initState();
    session.addListener(_refresh);
    GradeWarningMemory.revision.addListener(_refresh);
    GradeWarningMemory.enabled.addListener(_refresh);
    unawaited(GradeWarningMemory.load());
    _refresh();
  }

  @override
  void dispose() {
    session.removeListener(_refresh);
    GradeWarningMemory.revision.removeListener(_refresh);
    GradeWarningMemory.enabled.removeListener(_refresh);
    super.dispose();
  }

  Future<void> _refresh() async {
    final current = ++generation;
    var list = const <GradeWarning>[];
    if (GradeWarningMemory.enabled.value && session.hasLocalAccount) {
      list = await GradeWarningMemory.warned(session);
      final key = GradeWarningMemory.signature(list);
      if (list.isNotEmpty && await GradeWarningMemory.dismissed(key)) {
        list = const [];
      }
    }
    if (!mounted || current != generation) return;
    setState(() {
      warned = list;
      signature = GradeWarningMemory.signature(list);
    });
  }

  void _close() {
    final key = signature;
    setState(() => warned = const []);
    if (key != null) unawaited(GradeWarningMemory.dismiss(key));
    showNiuMessage(context, '已移除。要完全關閉，請到「設定」。');
  }

  @override
  Widget build(BuildContext context) {
    if (warned.isEmpty) return const SizedBox.shrink();
    final text = Theme.of(context).textTheme;
    final colors = NiuColors.of(context);
    final names = [for (final w in warned) w.name].join('、');
    return Padding(
      padding: const EdgeInsets.only(top: NiuSpacing.lg),
      child: Material(
        color: NiuTone.warning.background(context),
        borderRadius: BorderRadius.circular(NiuRadius.lg),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push('/grades?tab=midterm'),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              NiuSpacing.lg,
              NiuSpacing.md,
              NiuSpacing.xs,
              NiuSpacing.md,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(
                    Icons.warning_amber_rounded,
                    color: colors.warning,
                    size: 22,
                  ),
                ),
                const SizedBox(width: NiuSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '期中預警：${warned.length} 科',
                        style: text.titleSmall?.copyWith(color: colors.ink),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        names,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodySmall?.copyWith(
                          color: colors.inkSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: '移除期中預警提醒',
                  visualDensity: VisualDensity.compact,
                  onPressed: _close,
                  icon: Icon(Icons.close_rounded, color: colors.inkTertiary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
