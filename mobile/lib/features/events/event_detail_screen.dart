import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/analytics/app_analytics.dart';
import '../academic_portal/academic_portal_screen.dart';
import '../../shared/shared.dart';
import 'event_portal.dart';
import 'event_actions.dart';
import 'event_login_service.dart';
import 'event_widgets.dart';
import 'event_models.dart';
import 'events_screen.dart';

class EventDetailScreen extends StatefulWidget {
  const EventDetailScreen({
    super.key,
    required this.event,
    this.applied = false,
    this.actionBuilder,
    this.actions,
  });
  final CampusEvent event;
  final bool applied;
  final EventActionBuilder? actionBuilder;
  final EventActions? actions;
  @override
  State<EventDetailScreen> createState() => _EventDetailScreenState();
}

class _EventDetailScreenState extends State<EventDetailScreen> {
  bool changed = false;
  bool busy = false;
  bool cancelled = false;
  String? busyText;
  EventActionResult? result;
  late final EventActions actions = widget.actions ?? WebEventActions();
  CampusEvent get event => widget.event;
  bool get applied => widget.applied;

  Future<void> perform(
    String progress,
    Future<EventActionResult> Function() action,
  ) async {
    if (busy) return;
    setState(() {
      busy = true;
      busyText = progress;
      result = null;
    });
    final outcome = await action();
    if (!mounted) return;
    setState(() {
      busy = false;
      result = outcome;
      if (outcome.success) changed = true;
    });
    outcome.success
        ? HapticFeedback.mediumImpact()
        : HapticFeedback.heavyImpact();
  }

  Future<void> register() async {
    final ok = await confirmNiuAction(
      context,
      title: '報名這個活動？',
      message: '「${event.name}」\n報名後可以在「我的報名」修改或取消。',
      confirmLabel: '報名',
    );
    if (!ok) return;
    await perform('正在報名', () => actions.register(event));
    AppAnalytics.instance.result('event_register', result?.success ?? false);
  }

  Future<void> cancelRegistration() async {
    final ok = await confirmNiuAction(
      context,
      title: '取消報名？',
      message: '「${event.name}」的報名會被取消，名額可能無法保留。',
      confirmLabel: '取消報名',
      destructive: true,
    );
    if (!ok) return;
    await perform('正在取消報名', () => actions.cancel(event));
    AppAnalytics.instance.result('event_cancel', result?.success ?? false);
    if (mounted && (result?.success ?? false)) setState(() => cancelled = true);
  }

  Future<void> edit() async {
    final saved = await Navigator.of(context).push<EventActionResult>(
      MaterialPageRoute(
        builder: (_) => EventRegistrationEditScreen(
          event: event,
          actions: actions,
          onOpenWeb: openAction,
        ),
      ),
    );
    if (saved != null) {
      AppAnalytics.instance.result('event_update', saved.success);
    }
    if (!mounted || saved == null) return;
    setState(() {
      result = saved;
      if (saved.success) changed = true;
    });
  }

  Future<void> openAction() async {
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (context) =>
            widget.actionBuilder?.call(context, event, applied) ??
            AcademicPortalScreen(
              title: applied ? '修改或取消報名' : '報名',
              target: event.actionUri(applied: applied),
              bridge: false,
              signInAgain: EventLoginService.signInAgain,
              entryBuilder: (session) => eventPortalEntry(
                session,
                target: event.actionUri(applied: applied),
              ),
              navigationScript: eventNavigationScript(
                event.actionUri(applied: applied),
              ),
            ),
      ),
    );
    if (!mounted) return;
    final confirmed =
        result ??
        await confirmNiuAction(
          context,
          title: '報名有變更嗎？',
          message: '如果已在學校網頁送出報名、修改或取消，返回列表時會同步最新紀錄。',
          confirmLabel: '已送出變更',
          cancelLabel: '沒有變更',
        );
    if (mounted && confirmed == true) setState(() => changed = true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope<bool>(
      canPop: !changed,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(true);
      },
      child: NiuScrollPage(
        title: '活動詳情',
        actions: [
          if (event.shareLink case final link?)
            PopupMenuButton<bool>(
              tooltip: '分享活動',
              icon: const Icon(NiuIcons.share),
              onSelected: (full) => SharePlus.instance.share(
                full
                    ? ShareParams(text: event.shareText, subject: event.name)
                    : ShareParams(text: '$link'),
              ),
              itemBuilder: (_) => const [
                PopupMenuItem(value: true, child: Text('分享活動資訊')),
                PopupMenuItem(value: false, child: Text('只分享連結')),
              ],
            )
          else
            NiuIconButton(
              tooltip: '分享活動',
              icon: NiuIcons.share,
              onPressed: () => SharePlus.instance.share(
                ShareParams(text: event.shareText, subject: event.name),
              ),
            ),
        ],
        bottomBar: _actionBar(context),
        children: [
          NiuCard(
            padding: const EdgeInsets.all(NiuSpacing.xl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const NiuIconTile(icon: NiuIcons.events, hue: NiuHue.green),
                const SizedBox(height: NiuSpacing.md),
                SelectableText(
                  event.name.isEmpty ? '-' : event.name,
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: NiuSpacing.md),
                Wrap(
                  spacing: NiuSpacing.sm,
                  runSpacing: NiuSpacing.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    EventStatusPill(status: event.status),
                    if (event.id.isNotEmpty) EventNumberChip(id: event.id),
                  ],
                ),
              ],
            ),
          ),
          if (result != null) ...[
            const SizedBox(height: NiuSpacing.lg),
            NiuBanner(
              tone: result!.success ? NiuTone.success : NiuTone.warning,
              title: result!.success ? '完成' : '沒有完成',
              message: result!.message,
              actionLabel: result!.needsWeb ? '在學校網頁操作' : null,
              onAction: result!.needsWeb ? openAction : null,
            ),
          ],
          NiuSection(
            title: '活動資訊',
            child: EventFactGroup(
              facts: [
                ('主辦單位', event.department),
                ('活動時間', event.time),
                ('活動地點', event.location),
                (
                  '多元認證',
                  event.credits.isEmpty
                      ? event.hours
                      : event.credits.map((c) => c.label).join('\n'),
                ),
              ],
            ),
          ),
          NiuSection(
            title: '活動內容',
            child: NiuCard(
              child: SelectableText(
                event.details.trim().isEmpty ? '-' : event.details,
                style: theme.textTheme.bodyMedium,
              ),
            ),
          ),
          NiuSection(
            title: '報名資訊',
            child: EventFactGroup(
              facts: [
                ('報名時間', event.registration),
                ('參加對象', event.targets),
                ('報名人數', event.people),
              ],
            ),
          ),
          if (event.contact.trim().isNotEmpty || event.remark.trim().isNotEmpty)
            NiuSection(
              title: '聯絡與備註',
              child: EventFactGroup(
                facts: [
                  if (event.contact.trim().isNotEmpty) ('聯絡方式', event.contact),
                  if (event.remark.trim().isNotEmpty) ('備註', event.remark),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _actionBar(BuildContext context) {
    final theme = Theme.of(context);
    if (busy) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
          const SizedBox(width: NiuSpacing.md),
          Text(busyText ?? '處理中', style: theme.textTheme.titleSmall),
        ],
      );
    }
    final unavailable = event.id.isEmpty || (!applied && !event.canApply);
    final registeredNow = !applied && (result?.success ?? false);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!applied)
          FilledButton(
            onPressed: unavailable || registeredNow ? null : register,
            child: Text(registeredNow ? '已報名' : '報名'),
          )
        else if (!cancelled)
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: NiuColors.of(context).error,
                  ),
                  onPressed: unavailable ? null : cancelRegistration,
                  child: const Text('取消報名'),
                ),
              ),
              const SizedBox(width: NiuSpacing.md),
              Expanded(
                child: FilledButton(
                  onPressed: unavailable ? null : edit,
                  child: const Text('修改資料'),
                ),
              ),
            ],
          ),
        const SizedBox(height: NiuSpacing.sm),
        Text(
          unavailable && !applied ? '這個活動目前不開放報名。' : '送出後以學校報名系統的紀錄為準。',
          textAlign: TextAlign.center,
          style: theme.textTheme.labelMedium,
        ),
      ],
    );
  }
}
