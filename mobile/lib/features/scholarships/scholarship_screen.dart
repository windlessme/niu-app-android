import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../core/demo/demo_data.dart';
import '../../core/demo/demo_documents.dart';
import '../../core/network/school_download.dart';
import '../../core/session/campus_session.dart';
import '../../shared/shared.dart';
import '../academic_portal/academic_portal_screen.dart';
import '../moodle/moodle_upcoming.dart';
import '../registration/certificate_service.dart';
import 'scholarship_data.dart';

/// 獎助學金: the school's list, read from 獎助學金列表, with a way to the
/// student's own applications, fee waivers and student loans.
class ScholarshipScreen extends StatelessWidget {
  const ScholarshipScreen({super.key, this.session});
  final CampusSession? session;

  @override
  Widget build(BuildContext context) {
    final session = this.session ?? CampusSession.instance;
    return AcademicPortalScreen(
      title: '獎助學金',
      session: session,
      target: scholarshipListTarget,
      extractScript: scholarshipListExtract,
      cacheKey: 'scholarships',
      demoSnapshot: () => DemoData.scholarships,
      snapshotBuilder: (context, value) => ScholarshipList(
        items: [
          for (final item in (value as Map)['items'] as List? ?? const [])
            Scholarship.fromJson(Map<String, dynamic>.from(item as Map)),
        ],
        session: session,
      ),
    );
  }
}

class ScholarshipList extends StatefulWidget {
  const ScholarshipList({
    super.key,
    required this.items,
    required this.session,
    this.now,
  });
  final List<Scholarship> items;
  final CampusSession session;

  /// Test seam.
  final DateTime? now;
  @override
  State<ScholarshipList> createState() => _ScholarshipListState();
}

class _ScholarshipListState extends State<ScholarshipList> {
  final query = TextEditingController();
  ScholarshipStatus? status;

  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = widget.now ?? DateTime.now();
    final sorted = sortScholarships(widget.items, now);
    final shown = [
      for (final s in sorted)
        if ((status == null || s.status(now) == status) &&
            s.matches(query.text))
          s,
    ];
    final open = widget.items
        .where((s) => s.status(now) == ScholarshipStatus.open)
        .length;
    return ListView(
      padding: NiuLayout.page(
        context,
        top: NiuSpacing.sm,
        bottom: NiuSpacing.huge,
      ),
      children: [
        NiuGroup(
          children: [
            NiuRow(
              icon: NiuIcons.document,
              hue: NiuHue.teal,
              title: '我的申請與補助紀錄',
              subtitle: '獎助學金申請、學雜費減免、就學貸款',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      ScholarshipRecordsHub(session: widget.session),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: NiuSpacing.lg),
        NiuSearchField(
          controller: query,
          hint: '搜尋名稱、資格或身分',
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: NiuSpacing.md),
        NiuFilterBar<ScholarshipStatus?>(
          options: [
            (null, '全部'),
            (ScholarshipStatus.open, '受理中（$open）'),
            (ScholarshipStatus.upcoming, '即將開始'),
            (ScholarshipStatus.closed, '已截止'),
          ],
          value: status,
          onChanged: (v) => setState(() => status = v),
        ),
        const SizedBox(height: NiuSpacing.md),
        if (shown.isEmpty)
          NiuEmpty(
            icon: NiuIcons.document,
            title: widget.items.isEmpty ? '目前沒有公告的獎助學金' : '找不到符合的獎助學金',
            message: widget.items.isEmpty ? '學校公告後會列在這裡。' : '換個關鍵字或篩選試試。',
          )
        else
          for (final group in ScholarshipStatus.values)
            if ([
                  for (final s in shown)
                    if (s.status(now) == group) s,
                ]
                case final list when list.isNotEmpty)
              NiuSection(
                title: '${group.label}（${list.length}）',
                child: Column(
                  children: [
                    for (final s in list)
                      ScholarshipCard(
                        scholarship: s,
                        now: now,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => ScholarshipDetailScreen(
                              scholarship: s,
                              session: widget.session,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
      ],
    );
  }
}

/// When it can be applied for, in the words 即將截止 uses.
String scholarshipWhen(Scholarship s, DateTime now) {
  final opens = s.opens, closes = s.closes;
  return switch (s.status(now)) {
    ScholarshipStatus.open when closes != null =>
      '${UpcomingRules.when(closes, now)} 截止 · ${UpcomingRules.countdown(closes, now)}',
    ScholarshipStatus.upcoming when opens != null => '${_day(opens)}開始受理',
    ScholarshipStatus.closed => '已於 ${s.period.split('~').last.trim()} 截止',
    _ => s.period.isEmpty ? '未提供申請期限' : s.period,
  };
}

/// The Taipei date of [at], such as 12/26（六）.
String _day(DateTime at) {
  final local = at.toUtc().add(const Duration(hours: 8));
  const weekdays = ['一', '二', '三', '四', '五', '六', '日'];
  return '${local.month}/${local.day}（${weekdays[local.weekday - 1]}）';
}

class ScholarshipCard extends StatelessWidget {
  const ScholarshipCard({
    super.key,
    required this.scholarship,
    required this.now,
    required this.onTap,
  });
  final Scholarship scholarship;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = scholarship;
    final status = s.status(now);
    final soon =
        status == ScholarshipStatus.open &&
        s.closes != null &&
        s.closes!.difference(now).inDays < 7;
    return Padding(
      padding: const EdgeInsets.only(bottom: NiuSpacing.md),
      child: NiuCard(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(s.title, style: theme.textTheme.titleMedium),
                ),
                const SizedBox(width: NiuSpacing.sm),
                NiuBadge(
                  label: status.label,
                  tone: switch (status) {
                    ScholarshipStatus.open =>
                      soon ? NiuTone.warning : NiuTone.success,
                    ScholarshipStatus.upcoming => NiuTone.accent,
                    _ => NiuTone.neutral,
                  },
                ),
              ],
            ),
            const SizedBox(height: NiuSpacing.xs),
            Text(
              [
                if (s.category.isNotEmpty) s.category,
                if (s.amount.isNotEmpty) s.amount,
              ].join(' · '),
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: NiuSpacing.xs),
            Text(
              scholarshipWhen(s, now),
              style: theme.textTheme.bodySmall?.copyWith(
                color: soon ? NiuColors.of(context).warning : null,
              ),
            ),
            if (s.identities.isNotEmpty) ...[
              const SizedBox(height: NiuSpacing.sm),
              Wrap(
                spacing: NiuSpacing.xs,
                runSpacing: NiuSpacing.xs,
                children: [
                  for (final i in s.identities.take(3)) NiuTag(label: i),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class ScholarshipDetailScreen extends StatefulWidget {
  const ScholarshipDetailScreen({
    super.key,
    required this.scholarship,
    required this.session,
  });
  final Scholarship scholarship;
  final CampusSession session;
  @override
  State<ScholarshipDetailScreen> createState() =>
      _ScholarshipDetailScreenState();
}

class _ScholarshipDetailScreenState extends State<ScholarshipDetailScreen> {
  String? opening;

  /// Files on acade need the student's school sign-in; everything else is
  /// a public page for the browser.
  Future<void> open(({String label, String url}) link) async {
    final uri = Uri.parse(link.url);
    if (uri.host != 'acade.niu.edu.tw') return openPublicUrl(context, uri);
    if (opening != null) return;
    setState(() => opening = link.url);
    final client = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(seconds: 60),
      ),
    );
    try {
      final session = widget.session;
      final epoch = session.coordinator.epoch;
      void check() => session.coordinator.requireCurrent(epoch);
      final Uint8List bytes;
      if (session.isDemo) {
        bytes = demoPdf(link.label);
      } else {
        final download = SchoolDownload(client, check: check);
        await download.get(await session.academicEntry());
        final response = await download.get(uri);
        final data = response.data ?? const <int>[];
        if (!isCertificatePdf(
          response.statusCode,
          response.headers.value('content-type'),
          data,
        )) {
          throw StateError('不是 PDF');
        }
        bytes = Uint8List.fromList(data);
      }
      check();
      await CertificateService.channel.invokeMethod<bool>('viewPdf', {
        'bytes': bytes,
      });
    } catch (_) {
      if (mounted) {
        showNiuMessage(context, '無法開啟這個檔案，請到校務系統的獎助學金列表下載');
      }
    } finally {
      client.close(force: true);
      if (mounted) setState(() => opening = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = widget.scholarship;
    final now = DateTime.now();
    Widget part(String title, String text) => text.isEmpty
        ? const SizedBox.shrink()
        : NiuSection(
            title: title,
            child: NiuCard(child: SelectableText(text)),
          );
    return NiuScrollPage(
      title: '獎助學金',
      children: [
        Text(s.title, style: theme.textTheme.headlineSmall),
        const SizedBox(height: NiuSpacing.sm),
        NiuCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              NiuKeyValue(label: '狀態', value: s.status(now).label),
              NiuKeyValue(
                label: '申請期限',
                value: s.period.isEmpty ? '未提供' : s.period,
              ),
              if (s.status(now) == ScholarshipStatus.open ||
                  s.status(now) == ScholarshipStatus.upcoming)
                NiuKeyValue(label: '', value: scholarshipWhen(s, now)),
              if (s.category.isNotEmpty)
                NiuKeyValue(label: '分類', value: s.category),
              if (s.amount.isNotEmpty)
                NiuKeyValue(label: '金額', value: s.amount, emphasis: true),
              if (s.identities.isNotEmpty)
                NiuKeyValue(label: '身分條件', value: s.identities.join('、')),
            ],
          ),
        ),
        part('申請資格', s.eligibility),
        part('應繳資料', s.documents),
        part('注意事項', s.notes),
        if (s.links.isNotEmpty)
          NiuSection(
            title: '相關辦法與檔案',
            child: NiuGroup(
              children: [
                for (final link in s.links)
                  NiuRow(
                    icon:
                        Uri.parse(link.url).host == 'acade.niu.edu.tw' ||
                            link.url.toLowerCase().endsWith('.pdf')
                        ? Icons.picture_as_pdf_outlined
                        : NiuIcons.link,
                    hue: NiuHue.blue,
                    title: link.label,
                    trailing: opening == link.url
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : null,
                    onTap: () => open(link),
                  ),
              ],
            ),
          ),
        const SizedBox(height: NiuSpacing.lg),
        Text(
          '申請方式依各項辦法，多數需繳交紙本到承辦單位。',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}

/// 我的紀錄: the three school tables of the student's own records.
class ScholarshipRecordsHub extends StatelessWidget {
  const ScholarshipRecordsHub({super.key, required this.session});
  final CampusSession session;

  @override
  Widget build(BuildContext context) => NiuScrollPage(
    title: '我的紀錄',
    children: [
      NiuGroup(
        children: [
          for (final (kind, icon, hue) in [
            (
              ScholarshipRecordKind.applications,
              NiuIcons.document,
              NiuHue.teal,
            ),
            (
              ScholarshipRecordKind.waivers,
              Icons.savings_outlined,
              NiuHue.green,
            ),
            (
              ScholarshipRecordKind.loans,
              Icons.account_balance_outlined,
              NiuHue.indigo,
            ),
          ])
            NiuRow(
              icon: icon,
              hue: hue,
              title: kind.title,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      ScholarshipRecordsScreen(kind: kind, session: session),
                ),
              ),
            ),
        ],
      ),
    ],
  );
}

class ScholarshipRecordsScreen extends StatelessWidget {
  const ScholarshipRecordsScreen({
    super.key,
    required this.kind,
    required this.session,
  });
  final ScholarshipRecordKind kind;
  final CampusSession session;

  @override
  Widget build(BuildContext context) => AcademicPortalScreen(
    title: kind.title,
    session: session,
    target: kind.target,
    prepareScript: scholarshipRecordsInFrames(scholarshipRecordsPrepare),
    extractScript: scholarshipRecordsInFrames(scholarshipRecordsExtract),
    cacheKey: 'scholarships.${kind.name}',
    demoSnapshot: () => DemoData.scholarshipRecords(kind.name),
    snapshotBuilder: (context, value) => ScholarshipRecordList(
      kind: kind,
      records: ScholarshipRecords.fromJson(
        Map<String, dynamic>.from(value as Map),
      ),
    ),
  );
}

/// The columns are the school's own; the ones naming the item and its
/// outcome are pulled up, the rest listed as they come.
class ScholarshipRecordList extends StatelessWidget {
  const ScholarshipRecordList({
    super.key,
    required this.kind,
    required this.records,
  });
  final ScholarshipRecordKind kind;
  final ScholarshipRecords records;

  static const _titles = ['獎助學金名稱', '申請補助項目', '減免類別', '學年期'];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (records.rows.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          child: NiuEmpty(icon: NiuIcons.document, title: kind.empty),
        ),
      );
    }
    return ListView(
      padding: NiuLayout.page(
        context,
        top: NiuSpacing.sm,
        bottom: NiuSpacing.huge,
      ),
      children: [
        for (final row in records.rows)
          Padding(
            padding: const EdgeInsets.only(bottom: NiuSpacing.md),
            child: Builder(
              builder: (context) {
                final titleKey = _titles.firstWhere(
                  row.containsKey,
                  orElse: () => row.keys.first,
                );
                final statusKey = row.keys
                    .where((k) => k.contains('狀態') || k.contains('結果'))
                    .firstOrNull;
                return NiuCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              titleKey == '學年期'
                                  ? '${_term(row[titleKey]!)} ${kind.title}'
                                  : row[titleKey]!,
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                          if (statusKey != null)
                            NiuBadge(
                              label: row[statusKey]!,
                              tone: _tone(row[statusKey]!),
                            ),
                        ],
                      ),
                      const SizedBox(height: NiuSpacing.sm),
                      for (final e in row.entries)
                        if (e.key != titleKey && e.key != statusKey)
                          NiuKeyValue(
                            label: e.key,
                            value: e.key.contains('學年期')
                                ? _term(e.value)
                                : e.value,
                          ),
                    ],
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  /// 1151 → 115-1.
  static String _term(String value) => RegExp(r'^\d{4}$').hasMatch(value)
      ? '${value.substring(0, 3)}-${value[3]}'
      : value;

  static NiuTone _tone(String status) {
    if (RegExp('不通過|未通過|未獲|不同意|放棄|逾時').hasMatch(status)) {
      return NiuTone.error;
    }
    if (RegExp('通過|已獲|同意|核准').hasMatch(status)) return NiuTone.success;
    return NiuTone.warning;
  }
}
