import 'dart:async';
import 'package:flutter/material.dart';
import '../../../shared/shared.dart';
import '../moodle_repository.dart';
import '../moodle_web_screen.dart';
import 'attendance_repository.dart';
import 'attendance_screen.dart';

class AttendanceRecords extends StatefulWidget {
  const AttendanceRecords({
    super.key,
    required this.repository,
    required this.courseId,
  });
  final MoodleRepository repository;
  final int courseId;
  @override
  State<AttendanceRecords> createState() => _AttendanceRecordsState();
}

class _AttendanceRecordsState extends State<AttendanceRecords> {
  Future<List<AttendanceSection>> load() => AttendanceRepository(
    widget.repository,
  ).course(widget.courseId).timeout(const Duration(seconds: 45));
  late Future<List<AttendanceSection>> future = load();
  Future<void> retry() async {
    setState(() => future = load());
    try {
      await future;
    } catch (_) {
      // The builder displays the retry state.
    }
  }

  @override
  void didUpdateWidget(covariant AttendanceRecords oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.repository != widget.repository ||
        oldWidget.courseId != widget.courseId) {
      future = load();
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<AttendanceSection>>(
    future: future,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Center(
          child: SingleChildScrollView(
            child: NiuError(
              title: '無法讀取點名紀錄',
              message: '檢查網路連線後再試一次。',
              onRetry: retry,
            ),
          ),
        );
      }
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Center(child: NiuLoading(message: '正在讀取點名紀錄'));
      }
      return RefreshIndicator(
        onRefresh: retry,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: NiuLayout.page(
            context,
            top: NiuSpacing.lg,
            bottom: NiuSpacing.huge,
          ),
          children: [
            AttendanceSectionList(
              repository: widget.repository,
              sections: snapshot.data!,
              onRetry: retry,
            ),
          ],
        ),
      );
    },
  );
}

/// A course's 點名 activities and their sessions. It does not scroll itself,
/// so it fits in any page's list (the course page's 出缺席 among them).
class AttendanceSectionList extends StatelessWidget {
  const AttendanceSectionList({
    super.key,
    required this.repository,
    required this.sections,
    required this.onRetry,
  });
  final MoodleRepository repository;
  final List<AttendanceSection> sections;
  final Future<void> Function() onRetry;

  static NiuTone statusTone(AttendanceStatus status) => switch (status) {
    AttendanceStatus.present => NiuTone.success,
    AttendanceStatus.late => NiuTone.warning,
    AttendanceStatus.absent => NiuTone.error,
    AttendanceStatus.leave => NiuTone.accent,
    AttendanceStatus.pending => NiuTone.neutral,
  };
  static String statusText(AttendanceStatus status) => switch (status) {
    AttendanceStatus.present => '出席',
    AttendanceStatus.late => '遲到',
    AttendanceStatus.absent => '缺席',
    AttendanceStatus.leave => '請假',
    AttendanceStatus.pending => '尚未點名',
  };

  Future<void> openSchoolRecords(
    BuildContext context,
    AttendanceSection section,
  ) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MoodleWebScreen(
          repository: repository,
          target: Uri.https('euni.niu.edu.tw', '/mod/attendance/view.php', {
            'id': '${section.moduleId}',
            'view': '5',
          }),
          title: '出席紀錄',
        ),
      ),
    );
    await onRetry();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.tonalIcon(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => AttendanceScannerScreen(repository: repository),
            ),
          ),
          icon: const Icon(NiuIcons.attendance),
          label: const Text('掃描點名'),
        ),
        if (sections.isEmpty)
          const NiuEmpty(
            icon: NiuIcons.attendance,
            title: '沒有點名活動',
            message: '這門課尚未提供點名活動。',
          ),
        for (final section in sections)
          Padding(
            padding: const EdgeInsets.only(top: NiuSpacing.lg),
            child: NiuCard(
              padding: const EdgeInsets.fromLTRB(
                NiuSpacing.lg,
                NiuSpacing.lg,
                NiuSpacing.lg,
                NiuSpacing.xs,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(section.name, style: theme.textTheme.titleMedium),
                  if (section.records.isNotEmpty) ...[
                    const SizedBox(height: NiuSpacing.md),
                    Wrap(
                      spacing: NiuSpacing.sm,
                      runSpacing: NiuSpacing.sm,
                      children: [
                        for (final status in AttendanceStatus.values)
                          NiuBadge(
                            label:
                                '${statusText(status)} ${section.records.where((r) => r.status == status).length}',
                            tone: statusTone(status),
                          ),
                      ],
                    ),
                  ],
                  if (section.error != null) ...[
                    const SizedBox(height: NiuSpacing.md),
                    NiuBanner(
                      tone: NiuTone.error,
                      message: section.error!,
                      actionLabel: '再試一次',
                      onAction: onRetry,
                    ),
                  ] else if (section.records.isEmpty) ...[
                    const SizedBox(height: NiuSpacing.sm),
                    Text('這個點名活動還沒有上課紀錄。', style: theme.textTheme.bodySmall),
                  ] else if (section.pending == section.records.length) ...[
                    const SizedBox(height: NiuSpacing.md),
                    Text(
                      '所有時段都還沒點名，可以到學校網頁確認完整紀錄。',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                  if (section.records.isNotEmpty)
                    const SizedBox(height: NiuSpacing.sm),
                  for (final (i, record) in section.records.indexed) ...[
                    if (i > 0) const Divider(),
                    _RecordRow(
                      status: statusText(record.status),
                      label: record.label,
                      tone: statusTone(record.status),
                      date: attendanceDateLines(record.date),
                      description: record.description.replaceAll(
                        RegExp(r'QR code', caseSensitive: false),
                        'QR Code',
                      ),
                      remarks: record.remarks.trim() == '自行紀錄的'
                          ? '來源：自行記錄'
                          : record.remarks,
                    ),
                  ],
                  const Divider(),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      style: TextButton.styleFrom(padding: EdgeInsets.zero),
                      icon: const Icon(NiuIcons.external, size: 16),
                      onPressed: () => openSchoolRecords(context, section),
                      label: const Text('在學校網頁查看完整紀錄'),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _RecordRow extends StatelessWidget {
  const _RecordRow({
    required this.status,
    required this.label,
    required this.tone,
    required this.date,
    required this.description,
    required this.remarks,
  });
  final String status, label, description, remarks;
  final NiuTone tone;
  final List<String> date;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: NiuSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: tone.foreground(context),
                shape: BoxShape.circle,
              ),
            ),
          ),
          const SizedBox(width: NiuSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  date.first,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontFeatures: tabularFigures,
                  ),
                ),
                if (date.length > 1)
                  Text(
                    date.skip(1).join(' '),
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontFeatures: tabularFigures,
                    ),
                  ),
                if (description.trim().isNotEmpty) ...[
                  const SizedBox(height: NiuSpacing.xs),
                  Text(description, style: theme.textTheme.bodySmall),
                ],
                if (remarks.trim().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    remarks,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: NiuColors.of(context).inkTertiary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: NiuSpacing.sm),
          Text(
            label != status ? '$status（$label）' : status,
            style: theme.textTheme.titleSmall?.copyWith(
              color: tone.foreground(context),
            ),
          ),
        ],
      ),
    );
  }
}

/// Presentation only; preserve unfamiliar school date strings verbatim.
List<String> attendanceDateLines(String source) {
  final match = RegExp(
    r'^(\d{4})[/-](\d{1,2})[/-](\d{1,2})\s+(\d{1,2}:\d{2}(?:\s*[-–~]\s*\d{1,2}:\d{2})?)$',
  ).firstMatch(source.trim());
  if (match == null) return [source];
  final year = int.parse(match[1]!);
  final month = int.parse(match[2]!);
  final day = int.parse(match[3]!);
  final date = DateTime.utc(year, month, day);
  if (date.year != year || date.month != month || date.day != day) {
    return [source];
  }
  const weekdays = ['一', '二', '三', '四', '五', '六', '日'];
  return [
    '$year/${month.toString().padLeft(2, '0')}/${day.toString().padLeft(2, '0')}（週${weekdays[date.weekday - 1]}）',
    match[4]!.replaceAll(RegExp(r'\s*[-–~]\s*'), '–'),
  ];
}
