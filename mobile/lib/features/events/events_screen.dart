import 'dart:async';
import 'package:flutter/material.dart';

import '../../core/session/campus_session.dart';
import '../../shared/shared.dart';
import 'event_actions.dart';
import 'event_batch.dart';
import 'event_favorites.dart';
import 'event_widgets.dart';
import 'event_models.dart';
import 'events_demo.dart';
export 'event_scripts.dart';
import 'event_sync_screen.dart';
export 'event_sync_screen.dart';
import 'event_detail_screen.dart';
export 'event_detail_screen.dart';
export 'event_registration_edit_screen.dart';

typedef EventLoaderBuilder =
    Widget Function(BuildContext context, bool applied);
typedef EventActionBuilder =
    Widget Function(BuildContext context, CampusEvent event, bool applied);

class EventsScreen extends StatefulWidget {
  const EventsScreen({
    super.key,
    this.loaderBuilder,
    this.actionBuilder,
    this.actions,
    this.session,
    this.onRegistrations,
  });
  final CampusSession? session;

  /// A fresh 「我的報名」 list, or null after a change whose list could not
  /// be read; event reminders follow it.
  final void Function(List<CampusEvent>? registrations)? onRegistrations;
  final EventLoaderBuilder? loaderBuilder;

  /// School-page fallback for register / modify / cancel.
  final EventActionBuilder? actionBuilder;

  /// Native register / modify / cancel; defaults to the hidden school page.
  final EventActions? actions;
  @override
  State<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends State<EventsScreen> {
  bool applied = false;
  bool syncing = false;
  final snapshots = <bool, List<CampusEvent>>{};
  final attempted = <bool>{};
  final notices = <bool, String>{};
  late final session = widget.session ?? CampusSession.instance;
  late final EventActions actions = widget.actions ?? eventActionsFor(session);
  late final favoriteStore = EventFavorites(session);
  bool refreshingApplied = false;

  /// Starred event numbers, on this device.
  Set<String> favorites = {};
  bool favoritesOnly = false;

  /// Selection mode on 可報名活動, for 批次報名 and starring many at once.
  bool selecting = false;
  final selected = <String>{};

  Future<void> loadFavorites() async {
    final value = await favoriteStore.load();
    if (mounted) setState(() => favorites = value);
  }

  Future<void> setFavorite(Iterable<String> ids, bool favorite) async {
    try {
      final value = await favoriteStore.set(ids, favorite: favorite);
      if (mounted) setState(() => favorites = value);
    } catch (_) {
      if (mounted) showNiuMessage(context, '收藏沒有儲存，請再試一次');
    }
  }

  Future<void> batch(List<CampusEvent> events) async {
    final sent = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => EventBatchScreen(
          events: events,
          actions: actions,
          session: session,
        ),
      ),
    );
    if (!mounted) return;
    setState(() {
      selecting = false;
      selected.clear();
    });
    if (sent == true) {
      unawaited(refreshApplied());
      await sync();
    }
  }

  /// Keeps 「我的報名」 current in the background so 可報名活動 can hide
  /// events the student already joined.
  Future<void> refreshApplied() async {
    if (refreshingApplied) return;
    refreshingApplied = true;
    try {
      final result = await actions.registrations();
      widget.onRegistrations?.call(result);
      if (mounted) setState(() => snapshots[true] = result);
    } catch (_) {
      // The 我的報名 tab can still sync explicitly; reminders read it again.
      widget.onRegistrations?.call(null);
    } finally {
      refreshingApplied = false;
    }
  }

  bool registered(CampusEvent event) {
    final mine = snapshots[true];
    if (mine == null) return false;
    return mine.any(
      (e) =>
          (e.id.isNotEmpty && e.id == event.id) ||
          (e.name.trim().isNotEmpty && e.name.trim() == event.name.trim()),
    );
  }

  /// Selected 多元認證 category per tab; null shows every event.
  final credits = <bool, String?>{};

  final queries = {
    false: TextEditingController(),
    true: TextEditingController(),
  };

  @override
  void initState() {
    super.initState();
    loadFavorites();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) sync();
    });
  }

  @override
  void dispose() {
    for (final query in queries.values) {
      query.dispose();
    }
    super.dispose();
  }

  Future<void> sync() async {
    if (syncing) return;
    final tab = applied;
    setState(() {
      syncing = true;
      attempted.add(tab);
    });
    try {
      final result = await Navigator.of(context).push<List<CampusEvent>>(
        MaterialPageRoute(
          builder: (context) =>
              widget.loaderBuilder?.call(context, tab) ??
              EventSyncScreen(applied: tab),
        ),
      );
      if (!mounted) return;
      setState(() {
        if (result != null) {
          snapshots[tab] = result;
          if (tab) widget.onRegistrations?.call(result);
          notices.remove(tab);
          if (!tab && !attempted.contains(true)) unawaited(refreshApplied());
        } else {
          notices[tab] = snapshots.containsKey(tab)
              ? '同步未完成，仍顯示上次的活動資料。'
              : '還沒有取得活動資料，請再同步一次。';
        }
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => notices[tab] = snapshots.containsKey(tab)
              ? '同步失敗，仍顯示上次的活動資料。'
              : '無法取得活動資料，稍後再試一次。',
        );
      }
    } finally {
      if (mounted) setState(() => syncing = false);
    }
  }

  Future<void> openDetail(CampusEvent event) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => EventDetailScreen(
          event: event,
          applied: applied,
          actionBuilder: widget.actionBuilder,
          actions: actions,
        ),
      ),
    );
    if (mounted && changed == true) {
      // A registration change affects both lists: refresh the visible tab
      // and, in the background, 「我的報名」.
      if (!applied) unawaited(refreshApplied());
      await sync();
    }
  }

  @override
  Widget build(BuildContext context) {
    final events = snapshots[applied];
    final query = queries[applied]!.text.trim().toLowerCase();
    final visible = events
        ?.where((event) => applied || !registered(event))
        .toList();
    // Categories in the order the school lists them.
    final categories = <String>{
      for (final event in visible ?? const <CampusEvent>[])
        for (final credit in event.credits)
          if (credit.category.isNotEmpty) credit.category,
    }.toList();
    final credit = categories.contains(credits[applied])
        ? credits[applied]
        : null;
    final starredOnly = !applied && favoritesOnly;
    final filtered = visible
        ?.where((event) => event.matches(query))
        .where(
          (event) =>
              credit == null || event.credits.any((c) => c.category == credit),
        )
        .where((event) => !starredOnly || favorites.contains(event.id))
        .toList();
    final choosing = selecting && !applied;
    final chosen = [
      for (final event in filtered ?? const <CampusEvent>[])
        if (selected.contains(event.id)) event,
    ];
    return NiuScrollPage(
      key: PageStorageKey('events-$applied'),
      title: '活動報名',
      actions: [
        if (!applied && events != null)
          NiuIconButton(
            tooltip: choosing ? '取消選取' : '選取活動',
            icon: choosing ? NiuIcons.close : Icons.checklist_rounded,
            onPressed: () => setState(() {
              selecting = !choosing;
              selected.clear();
            }),
          ),
        NiuIconButton(
          tooltip: '同步活動',
          icon: NiuIcons.refresh,
          onPressed: syncing || choosing ? null : sync,
        ),
      ],
      onRefresh: choosing ? null : sync,
      bottomBar: choosing
          ? selectionBar(context, filtered ?? [], chosen)
          : null,
      children: [
        NiuSegmented<bool>(
          segments: const [(false, '可報名活動'), (true, '我的報名')],
          value: applied,
          onChanged: syncing
              ? null
              : (value) {
                  setState(() {
                    applied = value;
                    selecting = false;
                    selected.clear();
                  });
                  if (!attempted.contains(value)) sync();
                },
        ),
        const SizedBox(height: NiuSpacing.md),
        NiuSearchField(
          controller: queries[applied],
          hint: '搜尋活動名稱、編號、主辦單位或地點',
          onChanged: (_) => setState(() {}),
        ),
        if (!applied || categories.isNotEmpty) ...[
          const SizedBox(height: NiuSpacing.md),
          NiuFilterBar<String?>(
            leading: applied
                ? null
                : NiuFilterChip(
                    label: '只看收藏',
                    selected: favoritesOnly,
                    onSelected: (value) =>
                        setState(() => favoritesOnly = value),
                  ),
            options: [
              if (categories.isNotEmpty) (null, '全部認證'),
              for (final category in categories) (category, category),
            ],
            value: credit,
            onChanged: (value) => setState(() => credits[applied] = value),
          ),
        ],
        if (notices[applied] case final notice?) ...[
          const SizedBox(height: NiuSpacing.md),
          NiuBanner(tone: NiuTone.warning, message: notice),
        ],
        const SizedBox(height: NiuSpacing.lg),
        if (filtered != null && filtered.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: NiuSpacing.sm),
            child: Text(
              query.isEmpty && credit == null
                  ? '${filtered.length} 個活動'
                  : '找到 ${filtered.length} 個活動',
              style: Theme.of(context).textTheme.labelMedium,
            ),
          ),
        if (events == null)
          syncing
              ? const NiuLoading(message: '正在同步活動')
              : NiuEmpty(
                  icon: NiuIcons.events,
                  tone: NiuTone.accent,
                  title: '尚未同步活動',
                  message: '連上學校的活動系統，取得最新活動與你的報名紀錄。',
                  action: FilledButton.tonal(
                    onPressed: sync,
                    child: const Text('同步活動'),
                  ),
                ),
        if (filtered != null &&
            filtered.isEmpty &&
            starredOnly &&
            query.isEmpty)
          const NiuEmpty(
            icon: Icons.star_border_rounded,
            title: '還沒有收藏的活動',
            message: '點活動旁的星號即可收藏，或關閉「只看收藏」查看所有活動。',
          )
        else if (filtered != null && filtered.isEmpty)
          NiuEmpty(
            icon: query.isNotEmpty || credit != null
                ? NiuIcons.search
                : NiuIcons.events,
            title: query.isNotEmpty || credit != null
                ? '找不到符合的活動'
                : applied
                ? '目前沒有報名紀錄'
                : '目前沒有開放的活動',
            message: credit != null && query.isEmpty
                ? '目前沒有「$credit」的活動。'
                : query.isNotEmpty
                ? '換個活動名稱、編號、主辦單位或地點試試。'
                : applied
                ? '在學校網頁報名後，同步一下就會出現。'
                : '稍後再同步看看。',
          ),
        if (filtered != null)
          for (final event in filtered)
            Padding(
              padding: const EdgeInsets.only(bottom: NiuSpacing.md),
              child: EventListCard(
                event: event,
                favorite: applied ? null : favorites.contains(event.id),
                onFavorite: applied || event.id.isEmpty
                    ? null
                    : () => setFavorite([
                        event.id,
                      ], !favorites.contains(event.id)),
                selected: choosing ? selected.contains(event.id) : null,
                onTap: choosing
                    ? () => setState(() {
                        if (!selected.remove(event.id)) selected.add(event.id);
                      })
                    : () => openDetail(event),
              ),
            ),
      ],
    );
  }

  /// Selection actions: select every listed event, star them, or register
  /// for them together.
  Widget selectionBar(
    BuildContext context,
    List<CampusEvent> listed,
    List<CampusEvent> chosen,
  ) {
    final allStarred =
        chosen.isNotEmpty && chosen.every((e) => favorites.contains(e.id));
    return NiuBottomBar(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '已選 ${chosen.length} 個活動',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
              TextButton(
                onPressed: listed.isEmpty
                    ? null
                    : () => setState(() {
                        selected
                          ..clear()
                          ..addAll(listed.map((e) => e.id));
                      }),
                child: const Text('全選目前篩選'),
              ),
            ],
          ),
          const SizedBox(height: NiuSpacing.sm),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: chosen.isEmpty
                      ? null
                      : () => setFavorite(chosen.map((e) => e.id), !allStarred),
                  child: Text(allStarred ? '取消收藏' : '加入收藏'),
                ),
              ),
              const SizedBox(width: NiuSpacing.sm),
              Expanded(
                child: FilledButton(
                  onPressed: chosen.isEmpty ? null : () => batch(chosen),
                  child: const Text('批次報名'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
