import 'package:flutter/material.dart';
import '../../shared/shared.dart';
import 'moodle_linked_text.dart';
import 'moodle_links.dart';
import 'moodle_repository.dart';

/// One M 園區 notification in full, with its links working and a way to the
/// page it is about.
class MoodleNotificationScreen extends StatelessWidget {
  const MoodleNotificationScreen({
    super.key,
    required this.repository,
    required this.notification,
  });
  final MoodleRepository repository;
  final Json notification;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final n = notification;
    final body =
        '${n['fullmessagehtml'] ?? n['fullmessage'] ?? n['smallmessage'] ?? ''}';
    final time = campusTime(n['timecreated']);
    final related = n['contexturl'];
    return NiuScrollPage(
      title: '通知',
      children: [
        Text(plain(n['subject']), style: theme.textTheme.titleLarge),
        if (time != '未設定') ...[
          const SizedBox(height: NiuSpacing.xs),
          Text(time, style: theme.textTheme.labelMedium),
        ],
        const SizedBox(height: NiuSpacing.lg),
        NiuCard(
          child: MoodleLinkedText(source: body, repository: repository),
        ),
        if (related is String && related.isNotEmpty) ...[
          const SizedBox(height: NiuSpacing.lg),
          FilledButton.icon(
            icon: const Icon(NiuIcons.external, size: 18),
            onPressed: () => openMoodleUrl(
              context,
              repository,
              related,
              plain(n['contexturlname'] ?? n['subject']),
            ),
            label: Text(
              plain(n['contexturlname']).isEmpty
                  ? '開啟相關頁面'
                  : '開啟「${plain(n['contexturlname'])}」',
            ),
          ),
        ],
      ],
    );
  }
}
