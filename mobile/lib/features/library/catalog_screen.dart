import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/analytics/app_analytics.dart';
import '../../shared/shared.dart';
import 'catalog_book_screen.dart';
import 'catalog_client.dart';
import 'catalog_scan_screen.dart';

/// Library catalogue search: results show on-shelf copies, floor and call
/// number. Filters apply as soon as they are picked, and recent searches
/// stay on the device. No account is needed.
class CatalogScreen extends StatefulWidget {
  const CatalogScreen({super.key, this.client, this.scan});
  final CatalogClient Function()? client;

  /// Test seam for the camera.
  final Future<({CatalogField field, String code})?> Function()? scan;
  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  static const _recentKey = 'library.catalog.recent';
  static const _physicalKey = 'library.catalog.physicalOnly';

  late final client = (widget.client ?? CatalogClient.new)();
  final keyword = TextEditingController();
  final scroll = ScrollController();
  CatalogField field = CatalogField.keyword;

  /// The field in use came from a scan, not from the student: typing goes
  /// back to a keyword search.
  bool scanned = false;

  /// The submitted search with its filters; null before the first search.
  CatalogQuery? query;
  final books = <CatalogBook>[];
  final holdings = <int, List<CatalogHolding>>{};

  /// Rows whose availability could not be fetched; they show none.
  final unknown = <int>{};
  List<CatalogFacet> facets = const [];
  int total = 0, page = 0, pageCount = 0, generation = 0;
  bool loading = false;
  Future<void> _loaded = Future.value();
  String? error;
  List<String> recents = const [];

  /// Availability is what most people search for, so it stays on between
  /// searches.
  bool physicalOnly = false;

  bool get canLoadMore => page < pageCount && !loading && error == null;

  @override
  void initState() {
    super.initState();
    scroll.addListener(() {
      if (scroll.hasClients && scroll.position.extentAfter < 600) loadMore();
    });
    unawaited(_restore());
  }

  Future<void> _restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        recents = prefs.getStringList(_recentKey) ?? const [];
        physicalOnly = prefs.getBool(_physicalKey) ?? false;
      });
    } catch (_) {
      // Recents are a convenience; the search works without them.
    }
  }

  Future<void> _save(void Function(SharedPreferences prefs) write) async {
    try {
      write(await SharedPreferences.getInstance());
    } catch (_) {}
  }

  @override
  void dispose() {
    generation++;
    client.close();
    keyword.dispose();
    scroll.dispose();
    super.dispose();
  }

  void search([String? text]) {
    if (text != null) keyword.text = text;
    final words = keyword.text.trim();
    if (words.isEmpty) return;
    FocusScope.of(context).unfocus();
    _remember(words);
    facets = const [];
    _start(CatalogQuery(words, field: field, physicalOnly: physicalOnly));
  }

  /// Searches by the barcode on a book; a single match opens at once.
  Future<void> scan() async {
    FocusScope.of(context).unfocus();
    final found =
        await (widget.scan?.call() ??
            Navigator.of(context).push(
              MaterialPageRoute<({CatalogField field, String code})>(
                builder: (_) => const CatalogScanScreen(),
              ),
            ));
    if (found == null || !mounted) return;
    AppAnalytics.instance.event('catalog_scan', {'kind': found.field.name});
    keyword.text = found.code;
    field = found.field;
    scanned = true;
    facets = const [];
    // The book is in hand: whether it is an e-book does not matter, and a
    // number is not worth keeping among recent searches.
    _start(CatalogQuery(found.code, field: found.field));
    final mine = generation;
    await _loaded;
    if (mounted &&
        mine == generation &&
        books.length == 1 &&
        ModalRoute.of(context)?.isCurrent != false) {
      open(books.single);
    }
  }

  void _remember(String words) {
    recents = [words, ...recents.where((r) => r != words)].take(8).toList();
    unawaited(_save((p) => p.setStringList(_recentKey, recents)));
  }

  void _removeRecent(String words) {
    setState(() => recents = [...recents.where((r) => r != words)]);
    unawaited(_save((p) => p.setStringList(_recentKey, recents)));
  }

  void _clearRecents() {
    setState(() => recents = const []);
    unawaited(_save((p) => p.remove(_recentKey)));
  }

  void _clearResults() {
    generation++;
    setState(() {
      query = null;
      books.clear();
      facets = const [];
      total = 0;
      loading = false;
      error = null;
    });
  }

  void _update(CatalogQuery Function(CatalogQuery q) change) {
    final current = query;
    if (current == null) return;
    final next = change(current);
    if (next != current) _start(next);
  }

  void _setPhysical(bool value) {
    physicalOnly = value;
    unawaited(_save((p) => p.setBool(_physicalKey, value)));
  }

  void togglePhysical() {
    _setPhysical(!(query?.physicalOnly ?? physicalOnly));
    _update((q) => q.copyWith(physicalOnly: physicalOnly));
  }

  void clearFilters() {
    _setPhysical(false);
    _update(
      (q) => q.copyWith(
        filters: const {},
        startYear: () => null,
        physicalOnly: false,
      ),
    );
  }

  void _start(CatalogQuery next) {
    if (scroll.hasClients) scroll.jumpTo(0);
    setState(() {
      query = next;
      books.clear();
      total = page = pageCount = 0;
    });
    _loaded = _load(1);
  }

  void loadMore() {
    if (canLoadMore) _load(page + 1);
  }

  Future<void> _load(int next) async {
    final request = query;
    if (request == null) return;
    final current = ++generation;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = await client.search(request, next);
      if (!mounted || current != generation) return;
      final known = books.map((b) => b.id).toSet();
      final added = [
        for (final b in result.books)
          if (known.add(b.id)) b,
      ];
      setState(() {
        books.addAll(added);
        total = result.total;
        page = result.page;
        pageCount = result.pageCount;
        if (next == 1) facets = result.facets;
        loading = false;
      });
      await _loadHoldings(added, current);
    } on CatalogException catch (e) {
      if (!mounted || current != generation) return;
      setState(() {
        error = e.message;
        loading = false;
      });
    }
  }

  /// One request per result page; a failure only leaves the rows without
  /// availability.
  Future<void> _loadHoldings(List<CatalogBook> added, int current) async {
    final ids = [
      for (final b in added)
        if (!b.ebookOnly && !holdings.containsKey(b.id)) b.id,
    ];
    if (ids.isEmpty) return;
    try {
      final found = await client.holdings(ids);
      if (mounted) setState(() => holdings.addAll(found));
    } on CatalogException {
      if (mounted && current == generation) setState(() => unknown.addAll(ids));
    }
  }

  void open(CatalogBook book) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => CatalogBookScreen(
        book: book,
        client: client,
        holdings: holdings[book.id],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final q = query;
    return NiuScrollPage(
      title: '館藏查詢',
      controller: scroll,
      children: [
        NiuSearchField(
          controller: keyword,
          hint: field == CatalogField.keyword ? '書名、作者、ISBN' : field.label,
          onSubmitted: (_) => search(),
          action: IconButton(
            tooltip: '掃描書本條碼',
            onPressed: scan,
            icon: const Icon(Icons.qr_code_scanner_rounded),
          ),
          onChanged: (text) {
            if (scanned) {
              setState(() {
                scanned = false;
                field = CatalogField.keyword;
              });
            }
            if (text.trim().isEmpty && query != null) _clearResults();
          },
        ),
        const SizedBox(height: NiuSpacing.sm),
        NiuFilterBar<CatalogField>(
          options: [for (final f in CatalogField.values) (f, f.label)],
          value: field,
          onChanged: (value) {
            if (value == field) return;
            scanned = false;
            setState(() => field = value);
            if (query != null) search();
          },
        ),
        if (q == null)
          ..._recentSection()
        else ...[
          _FilterBar(
            query: q,
            facets: facets,
            enabled: !(loading && books.isEmpty),
            onPhysical: togglePhysical,
            onYear: (year) => _update((q) => q.copyWith(startYear: () => year)),
            onFacet: (index, value) => _update(
              (q) => q.copyWith(
                filters: {
                  for (final e in q.filters.entries)
                    if (e.key != index) e.key: e.value,
                  index: ?value,
                },
              ),
            ),
            onClear: clearFilters,
          ),
          ..._results(q),
        ],
      ],
    );
  }

  List<Widget> _recentSection() => [
    if (recents.isEmpty)
      const NiuEmpty(
        icon: Icons.menu_book_outlined,
        title: '搜尋圖書館館藏',
        message: '輸入書名、作者或 ISBN，或掃描書本條碼，查看在館數量與架上位置。',
      )
    else
      NiuSection(
        title: '最近搜尋',
        action: TextButton(onPressed: _clearRecents, child: const Text('清除')),
        child: NiuCard(
          padding: EdgeInsets.zero,
          child: NiuGroup(
            insetDividers: NiuSpacing.lg,
            children: [
              for (final words in recents)
                NiuRow(
                  title: words,
                  leading: const Icon(NiuIcons.history),
                  onTap: () => search(words),
                  trailing: IconButton(
                    tooltip: '移除「$words」',
                    onPressed: () => _removeRecent(words),
                    icon: const Icon(NiuIcons.close, size: 20),
                  ),
                ),
            ],
          ),
        ),
      ),
  ];

  List<Widget> _results(CatalogQuery q) {
    final theme = Theme.of(context);
    return [
      if (error != null) ...[
        const SizedBox(height: NiuSpacing.md),
        NiuBanner(
          tone: NiuTone.warning,
          message: error!,
          actionLabel: '再試一次',
          onAction: () => _load(page + 1),
        ),
      ],
      if (books.isNotEmpty)
        NiuSection(
          title: '搜尋結果',
          action: Text(
            '共 $total 筆',
            style: theme.textTheme.bodyMedium?.copyWith(
              fontFeatures: tabularFigures,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final book in books)
                Padding(
                  padding: const EdgeInsets.only(bottom: NiuSpacing.md),
                  child: _BookCard(
                    book: book,
                    holdings: holdings[book.id],
                    unknown: unknown.contains(book.id),
                    onTap: () => open(book),
                  ),
                ),
              if (loading) const NiuLoading(compact: true),
            ],
          ),
        )
      else if (loading)
        const NiuLoading(message: '正在搜尋館藏')
      else if (error == null)
        q.activeFilters > 0
            ? NiuEmpty(
                icon: Icons.filter_alt_off_outlined,
                title: '沒有符合篩選的館藏',
                action: OutlinedButton(
                  onPressed: clearFilters,
                  child: const Text('清除篩選'),
                ),
              )
            : NiuEmpty(
                icon: NiuIcons.search,
                title: '找不到「${q.keyword}」',
                message: '換個關鍵字，或改用書名、作者搜尋。',
              ),
    ];
  }
}

/// Filter pills under the search field; menus open as bottom sheets.
class _FilterBar extends StatelessWidget {
  const _FilterBar({
    required this.query,
    required this.facets,
    required this.enabled,
    required this.onPhysical,
    required this.onYear,
    required this.onFacet,
    required this.onClear,
  });
  final CatalogQuery query;
  final List<CatalogFacet> facets;
  final bool enabled;
  final VoidCallback onPhysical, onClear;
  final ValueChanged<int?> onYear;
  final void Function(String index, String? value) onFacet;

  static final _thisYear = DateTime.now().year;

  @override
  Widget build(BuildContext context) {
    final year = query.startYear;
    final chips = <Widget>[
      if (query.activeFilters > 0)
        IconButton(
          tooltip: '清除篩選',
          onPressed: enabled ? onClear : null,
          style: IconButton.styleFrom(
            backgroundColor: NiuColors.of(context).fill,
          ),
          icon: const Icon(NiuIcons.close, size: 20),
        ),
      NiuFilterChip(
        label: '實體館藏',
        selected: query.physicalOnly,
        onSelected: enabled ? (_) => onPhysical() : null,
      ),
      NiuFilterChip(
        label: year == null ? '出版年' : '近 ${_thisYear - year + 1} 年',
        selected: year != null,
        onSelected: enabled
            ? (_) async {
                final picked = await _pick<int?>(context, '出版年', year, [
                  for (final span in const [1, 3, 5, 10])
                    (_thisYear - span + 1, '近 $span 年'),
                ]);
                if (picked != null) onYear(picked.$1);
              }
            : null,
      ),
      for (final facet in facets)
        Builder(
          builder: (context) {
            final chosen = query.filters[facet.index];
            final label = facet.options
                .where((o) => o.value == chosen)
                .firstOrNull
                ?.label;
            return NiuFilterChip(
              label: label ?? facet.title,
              selected: chosen != null,
              onSelected: enabled
                  ? (_) async {
                      final picked =
                          await _pick<String?>(context, facet.title, chosen, [
                            for (final o in facet.options.take(20))
                              (o.value, '${o.label}（${o.count}）'),
                          ]);
                      if (picked != null) onFacet(facet.index, picked.$1);
                    }
                  : null,
            );
          },
        ),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: NiuSpacing.xs),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final (i, chip) in chips.indexed)
              Padding(
                padding: EdgeInsets.only(left: i == 0 ? 0 : NiuSpacing.sm),
                child: chip,
              ),
          ],
        ),
      ),
    );
  }

  /// A one-choice sheet with 不限 first; null when dismissed, else the
  /// choice wrapped so 不限 (null) can be told apart.
  static Future<(T,)?> _pick<T>(
    BuildContext context,
    String title,
    T current,
    List<(T, String)> options,
  ) => showModalBottomSheet<(T,)>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: options.length > 6 ? .6 : .45,
      maxChildSize: .9,
      builder: (context, controller) => ListView(
        controller: controller,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              NiuSpacing.xl,
              NiuSpacing.lg,
              NiuSpacing.xl,
              NiuSpacing.sm,
            ),
            child: Text(title, style: Theme.of(context).textTheme.titleLarge),
          ),
          for (final (value, label) in [(null as T, '不限'), ...options])
            ListTile(
              title: Text(label),
              selected: value == current,
              trailing: value == current
                  ? const Icon(Icons.check_rounded)
                  : null,
              onTap: () => Navigator.pop(context, (value,)),
            ),
        ],
      ),
    ),
  );
}

class _BookCard extends StatelessWidget {
  const _BookCard({
    required this.book,
    required this.holdings,
    required this.unknown,
    required this.onTap,
  });
  final CatalogBook book;
  final List<CatalogHolding>? holdings;
  final bool unknown;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final byline = [book.author, book.year].where((s) => s.isNotEmpty);
    return NiuCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            book.title,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium,
          ),
          if (byline.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              byline.join(' · '),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall,
            ),
          ],
          ..._availability(context),
        ],
      ),
    );
  }

  List<Widget> _availability(BuildContext context) {
    const gap = SizedBox(height: NiuSpacing.sm);
    if (book.ebookOnly) {
      return const [
        gap,
        NiuBadge(
          label: '電子書',
          tone: NiuTone.accent,
          icon: Icons.tablet_mac_rounded,
        ),
      ];
    }
    final list = holdings;
    if (list == null) {
      return unknown ? const [] : const [gap, NiuSkeleton(width: 160)];
    }
    final first = primaryHolding(list);
    if (first == null) return const [];
    final onShelf = list.where((h) => h.onShelf).length;
    final where = [first.place, first.callNumber].where((s) => s.isNotEmpty);
    return [
      gap,
      Wrap(
        spacing: NiuSpacing.sm,
        runSpacing: NiuSpacing.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          NiuBadge(
            label: onShelf > 0
                ? '在館 $onShelf 本${list.length > onShelf ? '／共 ${list.length} 本' : ''}'
                : first.status.isEmpty
                ? '目前不在館'
                : first.status,
            tone: onShelf > 0 ? NiuTone.success : NiuTone.warning,
            icon: onShelf > 0 ? NiuIcons.success : NiuIcons.time,
          ),
          if (where.isNotEmpty)
            Text(
              where.join(' · '),
              style: Theme.of(context).textTheme.labelMedium,
            ),
        ],
      ),
    ];
  }
}
