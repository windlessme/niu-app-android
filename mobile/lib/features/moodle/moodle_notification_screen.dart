import 'package:flutter/material.dart';
import '../../shared/shared.dart';
import 'moodle_forum_screen.dart';
import 'moodle_linked_text.dart';
import 'moodle_links.dart';
import 'moodle_notification_body.dart';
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
    final (:author, :body) = notificationContent(n);
    final time = campusTime(n['timecreated']);
    final meta = [
      if (author.isNotEmpty) author,
      if (time != '未設定') time,
    ].join(' · ');
    final related = n['contexturl'];
    final discussion = notificationDiscussion(related);
    return NiuScrollPage(
      title: '通知',
      children: [
        Text(plain(n['subject']), style: theme.textTheme.titleLarge),
        if (meta.isNotEmpty) ...[
          const SizedBox(height: NiuSpacing.xs),
          Text(meta, style: theme.textTheme.labelMedium),
        ],
        const SizedBox(height: NiuSpacing.lg),
        NiuCard(
          child: MoodleLinkedText(source: body, repository: repository),
        ),
        if (related is String && related.isNotEmpty) ...[
          const SizedBox(height: NiuSpacing.lg),
          FilledButton.icon(
            icon: Icon(
              discussion == null ? NiuIcons.external : NiuIcons.forum,
              size: 18,
            ),
            onPressed: () => discussion == null
                ? openMoodleUrl(
                    context,
                    repository,
                    related,
                    plain(n['contexturlname'] ?? n['subject']),
                  )
                : pushMoodle(
                    context,
                    MoodleDiscussionScreen(
                      repository: repository,
                      discussion: {
                        'discussion': discussion,
                        'name': n['contexturlname'] ?? n['subject'],
                      },
                    ),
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
