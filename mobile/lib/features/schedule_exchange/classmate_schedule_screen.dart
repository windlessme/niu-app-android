import 'package:flutter/material.dart';
import '../../core/session/campus_session.dart';
import '../../shared/shared.dart';
import '../schedule/custom_courses.dart';
import '../schedule/schedule_models.dart';
import '../schedule/schedule_week_view.dart';
import 'schedule_exchange_store.dart';
import '../../core/time/taipei.dart';
import 'schedule_exchange_screen.dart';

class ClassmateScheduleScreen extends StatefulWidget {
  const ClassmateScheduleScreen({
    super.key,
    required this.id,
    required this.session,
    required this.store,
  });
  final String id;
  final CampusSession session;
  final ScheduleExchangeStore store;
  @override
  State<ClassmateScheduleScreen> createState() =>
      _ClassmateScheduleScreenState();
}

class _ClassmateScheduleScreenState extends State<ClassmateScheduleScreen> {
  bool marksFree = true;
  ExchangedSchedule? entry;
  ClassSchedule? table;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      widget.session,
      widget.store,
      CustomCourseStore.instance,
    ]),
    builder: (context, _) {
      final found = widget.store.isReadyFor(widget.session.account)
          ? widget.store.schedules.where((e) => e.id == widget.id).firstOrNull
          : null;
      if (found == null) {
        return const NiuScrollPage(
          title: '同學的課表',
          children: [
            NiuEmpty(icon: Icons.person_off_rounded, title: '找不到這份課表'),
          ],
        );
      }
      if (!identical(found, entry)) {
        entry = found;
        table = found.payload.toClassSchedule();
      }
      final payload = found.payload;
      final now = DateTime.now();
      final shown = exchangeShownSchedule(widget.session);
      final mine = myComparison(shown, payload.term);
      final free = mine == null || !marksFree
          ? null
          : commonFreeSlots(payload, [mine]);
      final theme = Theme.of(context);
      return NiuScrollPage(
        title: '${found.displayName} 的課表',
        actions: [
          NiuIconButton(
            icon: Icons.delete_outline_rounded,
            tooltip: '刪除',
            onPressed: () async {
              final account = widget.session.account;
              if (account == null ||
                  !await confirmDeleteClassmate(context, found) ||
                  !context.mounted) {
                return;
              }
              if (await widget.store.delete(account, found.id)) {
                if (context.mounted) Navigator.pop(context);
              } else if (context.mounted) {
                showNiuMessage(context, '無法刪除，請稍後再試。');
              }
            },
          ),
        ],
        children: [
          NiuCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    ClassmateAvatar(found.displayName),
                    const SizedBox(width: NiuSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            found.displayName,
                            style: theme.textTheme.titleMedium,
                          ),
                          Text(
                            found.isExpired(now)
                                ? '${payload.term.title}・已過期'
                                : '${payload.term.title}・${payload.includedFields}',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: NiuSpacing.sm),
                if (mine != null) ...[
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: marksFree,
                    onChanged: (v) => setState(() => marksFree = v),
                    title: const Text('標出我們都沒課的時間'),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          marksFree ? '綠色是你們都沒課的時間，你的自訂課程也算在內。' : '',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () async {
                          final ids = await pickClassmates(
                            context,
                            widget.store,
                            payload.term,
                            {found.id},
                          );
                          if (ids == null || ids.isEmpty || !context.mounted) {
                            return;
                          }
                          await Navigator.of(context).pushReplacement(
                            MaterialPageRoute<void>(
                              builder: (_) => GroupCompareScreen(
                                ids: ids,
                                session: widget.session,
                                store: widget.store,
                              ),
                            ),
                          );
                        },
                        icon: const Icon(Icons.person_add_alt_rounded),
                        label: const Text('加人比對'),
                      ),
                    ],
                  ),
                ] else
                  Text(
                    shown == null
                        ? '你的課表載入後，就能標出你們都沒課的時間。'
                        : '這份課表不是本學期的，無法和你的課表比對。',
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ),
          ),
          const SizedBox(height: NiuSpacing.xl),
          ScheduleWeekView(
            schedule: table!,
            now: taipeiWallClock(now),
            height: exchangeGridHeight(context),
            freeSlots: free,
          ),
          if (free != null) FreeTimeList(lines: freeTimeLines(payload, free)),
        ],
      );
    },
  );
}
