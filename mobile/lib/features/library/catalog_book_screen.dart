import 'package:flutter/material.dart';

import '../../shared/shared.dart';
import 'catalog_client.dart';

/// One record: every copy with its shelf, status and call number.
class CatalogBookScreen extends StatefulWidget {
  const CatalogBookScreen({
    super.key,
    required this.book,
    required this.client,
    this.holdings,
  });
  final CatalogBook book;
  final CatalogClient client;

  /// Already fetched with the result page, if it got that far.
  final List<CatalogHolding>? holdings;
  @override
  State<CatalogBookScreen> createState() => _CatalogBookScreenState();
}

class _CatalogBookScreenState extends State<CatalogBookScreen> {
  late List<CatalogHolding>? holdings = widget.holdings;
  bool failed = false;

  CatalogBook get book => widget.book;

  @override
  void initState() {
    super.initState();
    if (holdings == null && !book.ebookOnly) load();
  }

  Future<void> load() async {
    setState(() => failed = false);
    try {
      final found = await widget.client.holdings([book.id]);
      if (mounted) setState(() => holdings = found[book.id] ?? const []);
    } on CatalogException {
      if (mounted) setState(() => failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final details = [
      ('出版者', book.publisher),
      ('出版年', book.year),
      ('分類號', book.classNumber),
    ].where((d) => d.$2.isNotEmpty);
    return NiuScrollPage(
      title: '書目資料',
      children: [
        NiuCard(
          child: SelectionArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(book.title, style: theme.textTheme.titleLarge),
                if (book.author.isNotEmpty) ...[
                  const SizedBox(height: NiuSpacing.xs),
                  Text(book.author, style: theme.textTheme.bodyMedium),
                ],
              ],
            ),
          ),
        ),
        if (!book.ebookOnly)
          NiuSection(
            title: '館藏',
            action: holdings == null || holdings!.isEmpty
                ? null
                : Text(
                    '${holdings!.length} 本',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontFeatures: tabularFigures,
                    ),
                  ),
            child: switch (holdings) {
              null when failed => NiuBanner(
                tone: NiuTone.warning,
                message: '無法取得館藏資料。',
                actionLabel: '重新載入',
                onAction: load,
              ),
              null => const NiuLoading(message: '正在取得館藏'),
              [] => const NiuCard(
                child: NiuEmpty(
                  padding: EdgeInsets.symmetric(vertical: NiuSpacing.lg),
                  icon: Icons.menu_book_outlined,
                  title: '沒有實體館藏',
                ),
              ),
              final list => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final h in list)
                    Padding(
                      padding: const EdgeInsets.only(bottom: NiuSpacing.md),
                      child: _HoldingCard(holding: h),
                    ),
                ],
              ),
            },
          ),
        NiuSection(
          title: '書目',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (details.isNotEmpty) ...[
                NiuCard(
                  padding: EdgeInsets.zero,
                  child: NiuGroup(
                    insetDividers: NiuSpacing.lg,
                    children: [
                      for (final (label, value) in details)
                        NiuRow(title: label, value: value),
                    ],
                  ),
                ),
                const SizedBox(height: NiuSpacing.md),
              ],
              OutlinedButton.icon(
                onPressed: () => openPublicUrl(context, book.web),
                icon: const Icon(NiuIcons.external),
                label: Text(book.ebookOnly ? '開啟電子書頁面' : '在館藏查詢系統開啟'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _HoldingCard extends StatelessWidget {
  const _HoldingCard({required this.holding});
  final CatalogHolding holding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final h = holding;
    final note = [
      if (h.room.isNotEmpty) h.library,
      if (h.dueDate.isNotEmpty) '到期 ${h.dueDate}',
    ].where((s) => s.isNotEmpty);
    return NiuCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  h.place.isEmpty ? '館藏' : h.place,
                  style: theme.textTheme.titleMedium,
                ),
              ),
              if (h.status.isNotEmpty) ...[
                const SizedBox(width: NiuSpacing.sm),
                NiuBadge(
                  label: h.status,
                  tone: h.onShelf ? NiuTone.success : NiuTone.warning,
                ),
              ],
            ],
          ),
          if (h.callNumber.isNotEmpty) ...[
            const SizedBox(height: NiuSpacing.sm),
            SelectableText(
              h.callNumber,
              semanticsLabel: '索書號 ${h.callNumber}',
              style: theme.textTheme.titleLarge?.copyWith(
                fontFamily: 'monospace',
                fontFeatures: tabularFigures,
              ),
            ),
          ],
          if (note.isNotEmpty) ...[
            const SizedBox(height: NiuSpacing.xs),
            Text(note.join(' · '), style: theme.textTheme.bodySmall),
          ],
        ],
      ),
    );
  }
}
