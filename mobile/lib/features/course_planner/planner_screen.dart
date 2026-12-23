import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../shared/shared.dart';
import '../schedule_exchange/my_schedule_code_screen.dart' show ScheduleQrView;
import 'planner_data.dart';
import 'planner_repository.dart';
import 'planner_scan_screen.dart';
import 'planner_widgets.dart';
export 'planner_widgets.dart';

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
