import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../shared/shared.dart';
import '../schedule/course_colors.dart';
import '../schedule_exchange/my_schedule_code_screen.dart' show ScheduleQrView;
import 'planner_data.dart';
import 'planner_repository.dart';
import 'planner_scan_screen.dart';

enum _Tab { plan, search }

/// 選課試排: search next term's courses and lay them out on a week, with
/// clashes marked. Plans stay on the device and travel as a link or QR code.
class CoursePlannerScreen extends StatefulWidget {
  const CoursePlannerScreen({
    super.key,
    this.incoming,
    this.repository,
    this.store = const PlannerStore(),
  });

  /// A plan someone shared, from a link.
  final ({String term, List<String> ids})? incoming;
  final PlannerRepository? repository;
  final PlannerStore store;
  @override
  State<CoursePlannerScreen> createState() => _CoursePlannerScreenState();
}

class _CoursePlannerScreenState extends State<CoursePlannerScreen> {
  late final repository = widget.repository ?? PlannerRepository();
  late Future<({CourseCatalog catalog, bool fresh})> loading = _load();
  CourseCatalog? catalog;
  List<String> plan = [];
  var tab = _Tab.plan;
  var query = '';
  var filter = const PlannerFilter();

  /// Search results drawn so far; scrolling near the end draws more.
  var shown = PlannerSearch.page;
  var growing = false;

  Future<({CourseCatalog catalog, bool fresh})> _load() async {
    final result = await repository.load();
    final saved = await widget.store.read(result.catalog.term);
    catalog = result.catalog;
    plan = [
      for (final id in saved)
        if (result.catalog.byId.containsKey(id)) id,
    ];
    final incoming = widget.incoming;
    if (incoming != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => receive(incoming));
    }
    return result;
  }

  List<CatalogCourse> get planned => [
    for (final id in plan) ?catalog?.byId[id],
  ];

  Future<void> _save() => widget.store.write(catalog!.term, plan);

  void toggle(CatalogCourse course) {
    setState(() {
      if (!plan.remove(course.id)) plan.add(course.id);
    });
    _save();
  }

  Future<void> receive(({String term, List<String> ids}) shared) async {
    final c = catalog;
    if (c == null || !mounted) return;
    if (shared.term != c.term) {
      showNiuMessage(context, '這份試排是 ${shared.term} 學期的，和目前的課程資料不同');
      return;
    }
    final known = [
      for (final id in shared.ids)
        if (c.byId.containsKey(id)) id,
    ];
    if (known.isEmpty) {
      showNiuMessage(context, '找不到這份試排裡的課程');
      return;
    }
    final missing = shared.ids.length - known.length;
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('匯入 ${known.length} 門課？'),
        content: Text(
          [
            for (final id in known.take(6)) '・${c.byId[id]!.name}',
            if (known.length > 6) '…還有 ${known.length - 6} 門',
            if (missing > 0) '\n有 $missing 門課已經不在課程資料裡。',
          ].join('\n'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          if (plan.isNotEmpty)
            TextButton(
              onPressed: () => Navigator.pop(context, 'merge'),
              child: const Text('加進我的試排'),
            ),
          FilledButton(
            onPressed: () => Navigator.pop(context, 'replace'),
            child: Text(plan.isEmpty ? '匯入' : '取代我的試排'),
          ),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    setState(() {
      plan = choice == 'replace'
          ? known
          : [
              ...plan,
              for (final id in known)
                if (!plan.contains(id)) id,
            ];
      tab = _Tab.plan;
    });
    await _save();
  }

  Future<void> scan() async {
    final shared = await Navigator.of(context)
        .push<({String term, List<String> ids})>(
          MaterialPageRoute(builder: (_) => const PlannerScanScreen()),
        );
    if (shared != null) await receive(shared);
  }

  void share() {
    final c = catalog!;
    final link = plannerLink(c.term, plan);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            NiuSpacing.gutter,
            0,
            NiuSpacing.gutter,
            NiuSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '分享試排',
                style: Theme.of(context).textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: NiuSpacing.xs),
              Text(
                '同學用 NIU-Life 掃描，或打開連結就能匯入這 ${plan.length} 門課。',
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: NiuSpacing.lg),
              Center(
                child: Container(
                  width: 240,
                  padding: const EdgeInsets.all(NiuSpacing.md),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(NiuRadius.md),
                  ),
                  child: ScheduleQrView('$link'),
                ),
              ),
              const SizedBox(height: NiuSpacing.lg),
              FilledButton.icon(
                icon: const Icon(Icons.ios_share_rounded),
                label: const Text('傳送連結'),
                onPressed: () => SharePlus.instance.share(
                  ShareParams(text: '我的 ${c.termLabel}試排：$link'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Adds or removes from the detail sheet: the sheet closes and a snackbar
  /// says what changed, with a way back.
  void toggleClosing(BuildContext sheet, CatalogCourse course) {
    final adding = !plan.contains(course.id);
    toggle(course);
    Navigator.pop(sheet);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('已${adding ? '加入' : '移出'}「${course.name}」'),
          action: SnackBarAction(
            label: '復原',
            onPressed: () {
              if (mounted && plan.contains(course.id) == adding) {
                toggle(course);
              }
            },
          ),
        ),
      );
  }

  void details(CatalogCourse course) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => CourseDetailSheet(
      course: course,
      catalog: catalog!,
      planned: plan.contains(course.id),
      clashes: [
        for (final p in planned)
          if (p.id != course.id &&
              p.times.intersection(course.times).isNotEmpty)
            p,
      ],
      onToggle: () => toggleClosing(sheet, course),
    ),
  );

  @override
  Widget build(BuildContext context) =>
      FutureBuilder<({CourseCatalog catalog, bool fresh})>(
        future: loading,
        builder: (context, snapshot) {
          final c = catalog;
          if (c == null) {
            return NiuScrollPage(
              title: '選課試排',
              children: [
                if (snapshot.hasError)
                  NiuError(
                    title: '暫時無法讀取課程資料',
                    onRetry: () => setState(() => loading = _load()),
                  )
                else
                  const NiuLoading(message: '正在讀取下學期課程'),
              ],
            );
          }
          final fresh = snapshot.data?.fresh ?? true;
          return NotificationListener<ScrollUpdateNotification>(
            onNotification: (n) {
              if (tab == _Tab.search &&
                  !growing &&
                  shown < c.courses.length &&
                  n.metrics.axis == Axis.vertical &&
                  n.metrics.extentAfter < 800) {
                // One page per frame, however many updates arrive.
                growing = true;
                setState(() => shown += PlannerSearch.page);
                WidgetsBinding.instance.addPostFrameCallback(
                  (_) => growing = false,
                );
              }
              return false;
            },
            child: NiuScrollPage(
              title: '選課試排',
              actions: [
                IconButton(
                  tooltip: '掃描匯入',
                  icon: const Icon(Icons.qr_code_scanner_rounded),
                  onPressed: scan,
                ),
                if (plan.isNotEmpty)
                  IconButton(
                    tooltip: '分享試排',
                    icon: const Icon(Icons.ios_share_rounded),
                    onPressed: share,
                  ),
              ],
              onRefresh: () async {
                setState(() => loading = _load());
                await loading.catchError((Object _) => snapshot.data!);
              },
              children: [
                NiuSegmented<_Tab>(
                  segments: [
                    (_Tab.plan, plan.isEmpty ? '我的試排' : '我的試排 ${plan.length}'),
                    (_Tab.search, '找課'),
                  ],
                  value: tab,
                  onChanged: (t) => setState(() => tab = t),
                ),
                const SizedBox(height: NiuSpacing.lg),
                if (!fresh) ...[
                  const NiuBanner(
                    tone: NiuTone.warning,
                    message: '目前離線，顯示上次下載的課程資料。',
                  ),
                  const SizedBox(height: NiuSpacing.md),
                ],
                if (tab == _Tab.plan)
                  PlannerOverview(
                    catalog: c,
                    plan: planned,
                    onOpen: details,
                    onRemove: toggle,
                    onSearch: () => setState(() => tab = _Tab.search),
                    onClear: () async {
                      if (await confirmNiuAction(
                        context,
                        title: '清空試排？',
                        message: '會移除試排裡的 ${plan.length} 門課。',
                        confirmLabel: '清空',
                        destructive: true,
                      )) {
                        setState(() => plan = []);
                        await _save();
                      }
                    },
                  )
                else
                  PlannerSearch(
                    catalog: c,
                    plan: planned,
                    query: query,
                    filter: filter,
                    shown: shown,
                    onQuery: (q) => setState(() {
                      query = q;
                      shown = PlannerSearch.page;
                    }),
                    onFilter: (f) => setState(() {
                      filter = f;
                      shown = PlannerSearch.page;
                    }),
                    onOpen: details,
                    onToggle: toggle,
                  ),
              ],
            ),
          );
        },
      );
}

class PlannerOverview extends StatelessWidget {
  const PlannerOverview({
    super.key,
    required this.catalog,
    required this.plan,
    required this.onOpen,
    required this.onRemove,
    required this.onSearch,
    required this.onClear,
  });
  final CourseCatalog catalog;
  final List<CatalogCourse> plan;
  final void Function(CatalogCourse) onOpen, onRemove;
  final VoidCallback onSearch, onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final clashes = plannerClashes(plan);
    final clashing = {
      for (final list in clashes.values)
        for (final c in list) c.id,
    };
    final credits = plan.fold<num>(0, (sum, c) => sum + (c.credits ?? 0));
    final updated = catalog.generatedAt?.toLocal();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NiuCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(catalog.termLabel, style: theme.textTheme.titleMedium),
              const SizedBox(height: NiuSpacing.xs),
              Text(
                plan.isEmpty
                    ? '從「找課」把想修的課加進來，會排在下面的週課表上。'
                    : '${plan.length} 門課・${_number(credits)} 學分'
                          '${clashes.isEmpty ? '' : '・${clashing.length} 門衝堂'}',
                style: theme.textTheme.bodyMedium,
              ),
              if (updated != null) ...[
                const SizedBox(height: NiuSpacing.xs),
                Text(
                  '課程資料更新於 ${updated.month}/${updated.day} '
                  '${updated.hour.toString().padLeft(2, '0')}:'
                  '${updated.minute.toString().padLeft(2, '0')}',
                  style: theme.textTheme.bodySmall,
                ),
              ],
              if (plan.isEmpty) ...[
                const SizedBox(height: NiuSpacing.md),
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.search_rounded),
                  label: const Text('去找課'),
                  onPressed: onSearch,
                ),
                const SizedBox(height: NiuSpacing.xs),
                Text(
                  '同學分享的試排，可以用右上角的掃描匯入。',
                  style: theme.textTheme.bodySmall,
                  textAlign: TextAlign.center,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: NiuSpacing.lg),
        PlannerWeek(catalog: catalog, plan: plan, onOpen: onOpen),
        if (plan.isNotEmpty)
          NiuSection(
            title: '試排的課',
            action: TextButton(onPressed: onClear, child: const Text('清空')),
            child: NiuGroup(
              insetDividers: NiuSpacing.lg,
              children: [
                for (final c in plan)
                  NiuRow(
                    title: c.name,
                    subtitle: [
                      c.teacher,
                      c.timeText(catalog.periods),
                      if (c.credits != null) '${_number(c.credits!)} 學分',
                    ].where((t) => t.isNotEmpty).join('・'),
                    trailing: clashing.contains(c.id)
                        ? const NiuBadge(label: '衝堂', tone: NiuTone.error)
                        : IconButton(
                            tooltip: '移出試排',
                            icon: const Icon(Icons.remove_circle_outline),
                            onPressed: () => onRemove(c),
                          ),
                    chevron: false,
                    onTap: () => onOpen(c),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// The plan on a week: days across, periods down, clashes outlined.
class PlannerWeek extends StatelessWidget {
  const PlannerWeek({
    super.key,
    required this.catalog,
    required this.plan,
    required this.onOpen,
  });
  final CourseCatalog catalog;
  final List<CatalogCourse> plan;
  final void Function(CatalogCourse) onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = NiuColors.of(context);
    final periods = catalog.shownPeriods(plan);
    final weekend = plan.any((c) => c.slots.any((s) => s.day > 5));
    final days = weekend ? 7 : 5;
    final at = <(int, String), List<CatalogCourse>>{};
    for (final c in plan) {
      for (final t in c.times) {
        (at[t] ??= []).add(c);
      }
    }
    Widget cell(int day, CoursePeriod p) {
      final here = at[(day, p.id)] ?? const [];
      if (here.isEmpty) {
        return Container(
          margin: const EdgeInsets.all(1),
          decoration: BoxDecoration(
            color: colors.fill,
            borderRadius: BorderRadius.circular(6),
          ),
        );
      }
      final course = here.first;
      final tint = LessonTint.hue(lessonHue(course.name));
      final clash = here.length > 1;
      return Semantics(
        button: true,
        label:
            '星期${plannerDays[day - 1]}${p.label} ${here.map((c) => c.name).join('、')}'
            '${clash ? '，衝堂' : ''}',
        child: InkWell(
          onTap: () => onOpen(course),
          child: Container(
            margin: const EdgeInsets.all(1),
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: clash
                  ? colors.error.withValues(alpha: .14)
                  : tint.background(context),
              borderRadius: BorderRadius.circular(6),
              border: clash
                  ? Border.all(color: colors.error, width: 1.5)
                  : null,
            ),
            child: Text(
              clash ? '衝堂 ${here.length}' : course.name,
              maxLines: 3,
              overflow: TextOverflow.clip,
              style: theme.textTheme.labelSmall?.copyWith(
                color: clash ? colors.error : tint.foreground(context),
                height: 1.15,
              ),
            ),
          ),
        ),
      );
    }

    return NiuCard(
      padding: const EdgeInsets.all(NiuSpacing.sm),
      child: Column(
        children: [
          Row(
            children: [
              const SizedBox(width: 28),
              for (var d = 1; d <= days; d++)
                Expanded(
                  child: Center(
                    child: Text(
                      plannerDays[d - 1],
                      style: theme.textTheme.labelMedium,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: NiuSpacing.xs),
          for (final p in periods)
            SizedBox(
              height: 52,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 28,
                    child: Center(
                      child: Text(p.short, style: theme.textTheme.labelSmall),
                    ),
                  ),
                  for (var d = 1; d <= days; d++) Expanded(child: cell(d, p)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class PlannerSearch extends StatelessWidget {
  const PlannerSearch({
    super.key,
    required this.catalog,
    required this.plan,
    required this.query,
    required this.filter,
    this.shown = page,
    required this.onQuery,
    required this.onFilter,
    required this.onOpen,
    required this.onToggle,
  });
  final CourseCatalog catalog;
  final List<CatalogCourse> plan;
  final String query;
  final PlannerFilter filter;

  /// How many results to draw; the screen adds a [page] near the end.
  final int shown;
  final ValueChanged<String> onQuery;
  final ValueChanged<PlannerFilter> onFilter;
  final void Function(CatalogCourse) onOpen, onToggle;

  static const page = 100;

  @override
  Widget build(BuildContext context) {
    final busy = {for (final c in plan) ...c.times};
    final ids = {for (final c in plan) c.id};
    final results = catalog.search(query, filter: filter, busy: busy);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NiuSearchField(hint: '課名、老師、系所或班級', onChanged: onQuery),
        const SizedBox(height: NiuSpacing.md),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final kind in const [null, '必修', '選修', '通識'])
                Padding(
                  padding: const EdgeInsets.only(right: NiuSpacing.sm),
                  child: ChoiceChip(
                    label: Text(kind ?? '全部'),
                    selected: filter.kind == kind,
                    onSelected: (_) => onFilter(filter.copyWith(kind: kind)),
                  ),
                ),
              FilterChip(
                label: const Text('不衝堂'),
                selected: filter.freeOnly,
                onSelected: (v) => onFilter(filter.copyWith(freeOnly: v)),
              ),
            ],
          ),
        ),
        const SizedBox(height: NiuSpacing.sm),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var d = 1; d <= 6; d++)
                Padding(
                  padding: const EdgeInsets.only(right: NiuSpacing.sm),
                  child: ChoiceChip(
                    label: Text('週${plannerDays[d - 1]}'),
                    selected: filter.day == d,
                    onSelected: (on) =>
                        onFilter(filter.copyWith(day: on ? d : null)),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: NiuSpacing.md),
        if (results.isEmpty)
          const NiuEmpty(title: '找不到符合的課', message: '換個關鍵字或篩選條件試試。')
        else
          NiuSection(
            first: true,
            title: '${results.length} 門課',
            subtitle: results.length > shown ? '往下滑載入更多' : null,
            child: NiuGroup(
              insetDividers: NiuSpacing.lg,
              children: [
                for (final c in results.take(shown))
                  NiuRow(
                    title: c.name,
                    subtitle: [
                      c.teacher,
                      c.timeText(catalog.periods),
                      if (c.credits != null) '${_number(c.credits!)} 學分',
                      if (c.general) '通識' else c.type,
                    ].where((t) => t.isNotEmpty).join('・'),
                    trailing: IconButton(
                      tooltip: ids.contains(c.id) ? '移出試排' : '加入試排',
                      icon: Icon(
                        ids.contains(c.id)
                            ? Icons.check_circle_rounded
                            : Icons.add_circle_outline_rounded,
                        color: ids.contains(c.id)
                            ? NiuColors.of(context).accent
                            : null,
                      ),
                      onPressed: () => onToggle(c),
                    ),
                    chevron: false,
                    onTap: () => onOpen(c),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class CourseDetailSheet extends StatelessWidget {
  const CourseDetailSheet({
    super.key,
    required this.course,
    required this.catalog,
    required this.planned,
    required this.clashes,
    required this.onToggle,
  });
  final CatalogCourse course;
  final CourseCatalog catalog;
  final bool planned;
  final List<CatalogCourse> clashes;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = course;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: .7,
      maxChildSize: .95,
      builder: (context, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(
          NiuSpacing.gutter,
          0,
          NiuSpacing.gutter,
          NiuSpacing.xxl,
        ),
        children: [
          Text(c.name, style: theme.textTheme.titleLarge),
          if (c.english.isNotEmpty)
            Text(c.english, style: theme.textTheme.bodySmall),
          const SizedBox(height: NiuSpacing.sm),
          Wrap(
            spacing: NiuSpacing.xs,
            runSpacing: NiuSpacing.xs,
            children: [
              if (c.general)
                const NiuBadge(label: '通識', tone: NiuTone.accent)
              else if (c.type.isNotEmpty)
                NiuBadge(
                  label: c.type,
                  tone: c.type == '必修' ? NiuTone.accent : NiuTone.neutral,
                ),
              if (c.credits != null)
                NiuBadge(label: '${_number(c.credits!)} 學分'),
              if (c.englishTaught) const NiuBadge(label: '全英語'),
              if (c.distance) const NiuBadge(label: '遠距'),
            ],
          ),
          if (clashes.isNotEmpty) ...[
            const SizedBox(height: NiuSpacing.md),
            NiuBanner(
              tone: NiuTone.error,
              message: '和試排裡的${clashes.map((x) => '「${x.name}」').join('、')}衝堂',
            ),
          ],
          const SizedBox(height: NiuSpacing.md),
          NiuKeyValue(label: '老師', value: c.teacher),
          if (c.coTeachers.isNotEmpty)
            NiuKeyValue(label: '合授', value: c.coTeachers),
          NiuKeyValue(label: '時間', value: c.timeText(catalog.periods)),
          NiuKeyValue(label: '教室', value: c.rooms.join('、')),
          NiuKeyValue(label: '課號', value: c.code),
          NiuKeyValue(label: '開課系所', value: c.department),
          NiuKeyValue(label: '開課班級', value: c.classes.join('、')),
          if (c.limit != null)
            NiuKeyValue(
              label: '人數',
              value: c.enrolled == null
                  ? '上限 ${c.limit} 人'
                  : '${c.enrolled} / ${c.limit} 人（資料更新時）',
            ),
          if (c.remark.isNotEmpty) NiuKeyValue(label: '備註', value: c.remark),
          if (c.prerequisite.isNotEmpty)
            NiuKeyValue(label: '先修科目', value: c.prerequisite),
          if (c.objective.isNotEmpty) ...[
            const SizedBox(height: NiuSpacing.md),
            Text('教學目標', style: theme.textTheme.titleSmall),
            const SizedBox(height: NiuSpacing.xs),
            Text(c.objective, style: theme.textTheme.bodyMedium),
          ],
          const SizedBox(height: NiuSpacing.lg),
          FilledButton.icon(
            icon: Icon(planned ? Icons.remove_rounded : Icons.add_rounded),
            label: Text(planned ? '移出試排' : '加入試排'),
            onPressed: onToggle,
          ),
          const SizedBox(height: NiuSpacing.sm),
          OutlinedButton.icon(
            icon: const Icon(Icons.open_in_new_rounded),
            label: const Text('查看完整課程大綱'),
            onPressed: () => openPublicUrl(context, syllabusAddress(c.id)),
          ),
        ],
      ),
    );
  }
}

/// The school's syllabus page, opened through outside.aspx as anyone.
Uri syllabusAddress(String id) {
  final page = '/Application/TKE/PRG/PRG1100_02.aspx?OP=Y&PKNO=$id';
  final units = <int>[];
  for (final unit in page.codeUnits) {
    units
      ..add(unit & 0xff)
      ..add(unit >> 8);
  }
  return Uri.https('acade.niu.edu.tw', '/NIU/outside.aspx', {
    'mainPage': base64Encode(units),
  });
}

String _number(num n) => n == n.roundToDouble() ? '${n.toInt()}' : '$n';
