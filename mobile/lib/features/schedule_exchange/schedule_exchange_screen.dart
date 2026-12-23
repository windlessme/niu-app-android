import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/analytics/app_analytics.dart';
import '../../core/session/campus_session.dart';
import '../../shared/shared.dart';
import '../schedule/custom_courses.dart';
import 'my_schedule_code_screen.dart';
import 'schedule_exchange_store.dart';
import 'schedule_scan_screen.dart';
import 'schedule_share.dart';
import 'exchange_compare.dart';
export 'exchange_compare.dart';
import 'classmate_schedule_screen.dart';
export 'classmate_schedule_screen.dart';
import 'group_compare_screen.dart';
export 'group_compare_screen.dart';

class ScheduleExchangeScreen extends StatefulWidget {
  const ScheduleExchangeScreen({super.key, this.session, this.store});
  final CampusSession? session;
  final ScheduleExchangeStore? store;
  @override
  State<ScheduleExchangeScreen> createState() => _ScheduleExchangeScreenState();
}

class _ScheduleExchangeScreenState extends State<ScheduleExchangeScreen> {
  late final session = widget.session ?? CampusSession.instance;
  late final store = widget.store ?? ScheduleExchangeStore.instance;

  @override
  void initState() {
    super.initState();
    session.addListener(_follow);
    _follow();
  }

  void _follow() {
    store.bind(session.account);
    unawaited(CustomCourseStore.instance.load(session.account));
  }

  @override
  void dispose() {
    session.removeListener(_follow);
    super.dispose();
  }

  ScheduleShareTerm get term => ScheduleShareTerm.containing(DateTime.now());

  Future<void> scan() async {
    final saved = await Navigator.of(context).push<ExchangedSchedule>(
      MaterialPageRoute(
        builder: (_) => ScheduleScanScreen(session: session, store: store),
      ),
    );
    if (saved == null || !mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('已加入「${saved.displayName}」')));
    open(saved.id);
  }

  void open(String id) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) =>
          ClassmateScheduleScreen(id: id, session: session, store: store),
    ),
  );

  Future<void> compare([Set<String> initial = const {}]) async {
    final ids = await pickClassmates(context, store, term, initial);
    if (ids == null || ids.isEmpty || !mounted) return;
    AppAnalytics.instance.event('schedule_exchange', {
      'action': 'compare',
      'count': ids.length + 1,
    });
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            GroupCompareScreen(ids: ids, session: session, store: store),
      ),
    );
  }

  Future<void> delete(ExchangedSchedule entry) async {
    if (await confirmDeleteClassmate(context, entry) != true || !mounted) {
      return;
    }
    final account = session.account;
    if (account == null || !await store.delete(account, entry.id)) {
      if (mounted) showNiuMessage(context, '無法刪除，請稍後再試。');
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([session, store, CustomCourseStore.instance]),
    builder: (context, _) {
      final account = session.account;
      final school = exchangeSchoolSchedule(session);
      final now = DateTime.now();
      final ready = store.isReadyFor(account);
      final classmates = ready ? sortedClassmates(store.schedules, now) : [];
      final comparable = classmates.where((e) => e.payload.term == term);
      final theme = Theme.of(context);
      return NiuScrollPage(
        title: '課表交換',
        children: [
          if (store.status == ExchangeStatus.unreadable && account != null)
            NiuBanner(
              tone: NiuTone.error,
              message: '同學的課表無法開啟，可能是裝置還原或資料遺失。',
              actionLabel: '清除',
              onAction: () async {
                final ok = await confirm(
                  context,
                  title: '清除這個帳號的同學課表？',
                  message: '清除後無法復原。',
                  action: '清除',
                );
                if (ok) await store.resetUnreadable(account);
              },
            )
          else if (!ready)
            const Padding(
              padding: EdgeInsets.only(top: NiuSpacing.huge),
              child: NiuLoading(message: '正在讀取同學的課表'),
            )
          else ...[
            if (classmates.isEmpty)
              NiuCard(
                child: NiuEmpty(
                  padding: const EdgeInsets.symmetric(vertical: NiuSpacing.lg),
                  icon: Icons.people_alt_rounded,
                  title: '和同學交換課表',
                  message: '兩個人都打開「課表交換」，一個人按「掃描」，另一個人按「我的 QR Code」。',
                ),
              ),
            const SizedBox(height: NiuSpacing.lg),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: scan,
                    icon: const Icon(NiuIcons.attendance),
                    label: const Text('掃描'),
                  ),
                ),
                const SizedBox(width: NiuSpacing.md),
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: school == null
                        ? null
                        : () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => MyScheduleCodeScreen(
                                session: session,
                                store: store,
                              ),
                            ),
                          ),
                    icon: const Icon(NiuIcons.qr),
                    label: const Text('我的 QR Code'),
                  ),
                ),
              ],
            ),
            if (school == null) ...[
              const SizedBox(height: NiuSpacing.sm),
              NiuBanner(
                message: '你的課表載入後，才能產生 QR Code 和比對空堂。',
                actionLabel: '開啟課表',
                onAction: () => GoRouter.of(context).go('/schedule'),
              ),
            ],
            if (comparable.isNotEmpty && school != null) ...[
              const SizedBox(height: NiuSpacing.lg),
              NiuGroup(
                children: [
                  NiuRow(
                    icon: Icons.groups_rounded,
                    hue: NiuHue.green,
                    title: '找共同空堂',
                    subtitle: '選幾位同學，找大家都沒課的時間',
                    onTap: compare,
                  ),
                ],
              ),
            ],
            if (classmates.isNotEmpty)
              NiuSection(
                title: '同學的課表',
                child: NiuGroup(
                  children: [
                    for (final entry in classmates)
                      NiuRow(
                        leading: ClassmateAvatar(entry.displayName),
                        title: entry.displayName,
                        subtitle: classmateDetail(entry, now),
                        onTap: () => open(entry.id),
                        trailing: PopupMenuButton<void>(
                          tooltip: '更多',
                          icon: const Icon(NiuIcons.more),
                          itemBuilder: (_) => [
                            PopupMenuItem(
                              onTap: () => delete(entry),
                              child: const Text('刪除'),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: NiuSpacing.md),
            Text('同學的課表只加密存在這台裝置，不會上傳。', style: theme.textTheme.bodySmall),
            if (session.isDemo && school != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => addDemoClassmates(store, account!, school),
                  icon: const Icon(NiuIcons.add),
                  label: const Text('加入示範同學'),
                ),
              ),
          ],
        ],
      );
    },
  );
}

/// Current-term entries first, then by name.
List<ExchangedSchedule> sortedClassmates(
  List<ExchangedSchedule> list,
  DateTime now,
) => [...list]
  ..sort((a, b) {
    final expired = (a.isExpired(now) ? 1 : 0) - (b.isExpired(now) ? 1 : 0);
    return expired != 0 ? expired : a.displayName.compareTo(b.displayName);
  });

String classmateDetail(ExchangedSchedule entry, DateTime now) {
  final payload = entry.payload;
  if (entry.isExpired(now)) return '${payload.term.title}・已過期';
  final extras = [if (payload.hasRooms) '教室', if (payload.hasTeachers) '教師'];
  return [
    '${payload.courseCount} 門課',
    if (payload.term != ScheduleShareTerm.containing(now)) payload.term.title,
    if (extras.isNotEmpty) '含${extras.join('、')}',
  ].join('・');
}

class ClassmateAvatar extends StatelessWidget {
  const ClassmateAvatar(
    this.name, {
    super.key,
    this.me = false,
    this.size = 40,
  });
  final String name;
  final bool me;
  final double size;
  @override
  Widget build(BuildContext context) {
    final hue = me ? NiuHue.blue : NiuHue.purple;
    return ExcludeSemantics(
      child: CircleAvatar(
        radius: size / 2,
        backgroundColor: hue.background(context),
        foregroundColor: hue.foreground(context),
        child: Text(
          name.characters.take(1).toString(),
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: size * .42),
        ),
      ),
    );
  }
}

/// Exchange deletions are destructive; every confirm here says so.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  String? message,
  required String action,
}) => confirmNiuAction(
  context,
  title: title,
  message: message,
  confirmLabel: action,
  destructive: true,
);

Future<bool> confirmDeleteClassmate(
  BuildContext context,
  ExchangedSchedule entry,
) => confirm(context, title: '刪除「${entry.displayName}」的課表？', action: '刪除');

/// Classmates of [term] to compare with the student's own timetable.
Future<Set<String>?> pickClassmates(
  BuildContext context,
  ScheduleExchangeStore store,
  ScheduleShareTerm term,
  Set<String> initial,
) {
  final classmates = [...store.schedules.where((e) => e.payload.term == term)]
    ..sort((a, b) => a.displayName.compareTo(b.displayName));
  final selected = {
    ...initial.where((id) => classmates.any((e) => e.id == id)),
  };
  return showModalBottomSheet<Set<String>>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheet) => StatefulBuilder(
      builder: (sheet, setSheet) {
        final all = selected.length == classmates.length;
        final theme = Theme.of(sheet);
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheet).height * .8,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: NiuSpacing.gutter,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '和誰一起比對？',
                          style: theme.textTheme.titleLarge,
                        ),
                      ),
                      TextButton(
                        onPressed: () => setSheet(() {
                          all
                              ? selected.clear()
                              : selected.addAll(classmates.map((e) => e.id));
                        }),
                        child: Text(all ? '全不選' : '全選'),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: NiuSpacing.gutter,
                  ),
                  child: Text(
                    '只能比對${term.title}的課表，你的課表一定會包含在內。',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                const SizedBox(height: NiuSpacing.sm),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final entry in classmates)
                        CheckboxListTile(
                          value: selected.contains(entry.id),
                          onChanged: (on) => setSheet(
                            () => on == true
                                ? selected.add(entry.id)
                                : selected.remove(entry.id),
                          ),
                          secondary: ClassmateAvatar(entry.displayName),
                          title: Text(entry.displayName),
                          controlAffinity: ListTileControlAffinity.trailing,
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    NiuSpacing.gutter,
                    NiuSpacing.md,
                    NiuSpacing.gutter,
                    NiuSpacing.lg,
                  ),
                  child: FilledButton(
                    onPressed: selected.isEmpty
                        ? null
                        : () => Navigator.pop(sheet, {...selected}),
                    child: Text(
                      selected.isEmpty
                          ? '請至少選一位同學'
                          : '開始比對（${selected.length + 1} 人）',
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
