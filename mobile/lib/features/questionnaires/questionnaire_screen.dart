import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/session/campus_session.dart';
import '../../core/time/campus_date.dart';
import '../../shared/shared.dart';
import '../academic_calendar/calendar_providers.dart';
import '../academic_calendar/calendar_repository.dart';
import '../authentication/remember_school_login.dart';
import 'questionnaire_client.dart';
import 'questionnaire_form_screen.dart';
import 'questionnaire_kind.dart';

export 'questionnaire_kind.dart';

/// Signs in to one questionnaire and lists its courses. The test seam
/// returns ready entries and no client.
typedef QuestionnaireLoader =
    Future<(QuestionnaireClient?, List<QuestionnaireEntry>)> Function(
      Questionnaire kind, {
      String? password,
    });

/// 教學評量: the two end-of-term questionnaires, listed and filled natively.
/// 教師教學評量 signs in through the portal; the teaching-assistant one only
/// takes the account and password, from 記住登入 or typed here, never kept.
class QuestionnaireScreen extends ConsumerStatefulWidget {
  const QuestionnaireScreen({super.key, this.session, this.now, this.load});
  final CampusSession? session;
  final DateTime? now;
  final QuestionnaireLoader? load;
  @override
  ConsumerState<QuestionnaireScreen> createState() =>
      _QuestionnaireScreenState();
}

class _QuestionnaireScreenState extends ConsumerState<QuestionnaireScreen> {
  late final session = widget.session ?? CampusSession.instance;
  late final today = CampusDate.at(widget.now ?? DateTime.now());
  late final Future<CalendarEvent?> window = questionnaireWindow(
    ref.read(calendarRepositoryProvider),
    today,
  );
  var kind = Questionnaire.teaching;
  final lists = <Questionnaire, Future<List<QuestionnaireEntry>>>{};
  final clients = <Questionnaire, QuestionnaireClient>{};

  @override
  void dispose() {
    for (final c in clients.values) {
      c.close();
    }
    super.dispose();
  }

  Future<List<QuestionnaireEntry>> _load(
    Questionnaire kind, {
    String? password,
  }) async {
    final (client, entries) = await (widget.load ?? _signIn)(
      kind,
      password: password,
    );
    if (client != null) {
      clients.remove(kind)?.close();
      if (mounted) {
        clients[kind] = client;
      } else {
        client.close();
      }
    }
    return entries;
  }

  Future<(QuestionnaireClient?, List<QuestionnaireEntry>)> _signIn(
    Questionnaire kind, {
    String? password,
  }) async {
    if (session.isDemo) return (null, demoQuestionnaire(kind));
    final epoch = session.coordinator.epoch;
    final client = QuestionnaireClient(kind);
    try {
      final account = session.account;
      if (account == null) throw StateError('請先登入校務帳號');
      final known = password ?? await _remembered();
      switch (kind) {
        case Questionnaire.teaching:
          try {
            await client.signInWithGuid(await session.accountGuid());
          } on Object {
            if (known == null) rethrow;
            await client.signInWithPassword(account, known);
          }
        case Questionnaire.assistant:
          if (known == null) throw const QuestionnairePasswordNeeded();
          await client.signInWithPassword(account, known);
      }
      session.coordinator.requireCurrent(epoch);
      final entries = await client.entries();
      session.coordinator.requireCurrent(epoch);
      return (client, entries);
    } catch (_) {
      client.close();
      rethrow;
    }
  }

  Future<String?> _remembered() async {
    final saved = await RememberSchoolLogin.forSession(session).restore();
    return saved != null && saved.account == session.account
        ? saved.password
        : null;
  }

  void reload([String? password]) => setState(() {
    lists[kind] = _load(kind, password: password);
  });

  Future<void> fill(QuestionnaireEntry entry) async {
    final client = clients[kind];
    if (client == null || entry.link == null) {
      showNiuMessage(context, '示範模式不送出問卷');
      return;
    }
    final done = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => QuestionnaireFormScreen(
          client: client,
          entry: entry,
          title: kind.title,
        ),
      ),
    );
    if (done == true && mounted) {
      setState(() => lists[kind] = client.entries());
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = lists[kind] ??= _load(kind);
    return NiuScrollPage(
      title: '教學評量',
      onRefresh: () async {
        reload();
        try {
          await lists[kind];
        } catch (_) {
          // On screen.
        }
      },
      children: [
        NiuSegmented<Questionnaire>(
          segments: [for (final k in Questionnaire.values) (k, k.title)],
          value: kind,
          onChanged: (k) => setState(() => kind = k),
        ),
        const SizedBox(height: NiuSpacing.lg),
        FutureBuilder<CalendarEvent?>(
          future: window,
          builder: (context, snapshot) => QuestionnaireIntro(
            kind: kind,
            window: snapshot.data,
            today: today,
          ),
        ),
        const SizedBox(height: NiuSpacing.lg),
        FutureBuilder<List<QuestionnaireEntry>>(
          key: ObjectKey(list),
          future: list,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const NiuLoading(message: '正在讀取問卷');
            }
            final error = snapshot.error;
            if (error is QuestionnairePasswordNeeded ||
                (kind == Questionnaire.assistant &&
                    error is QuestionnaireException)) {
              return QuestionnairePasswordCard(
                account: session.account ?? '',
                error: error is QuestionnaireException ? error.message : null,
                onSubmit: reload,
              );
            }
            if (snapshot.hasError) {
              return NiuError(
                title: error is QuestionnaireException
                    ? error.message
                    : '暫時無法讀取問卷',
                message: '檢查網路連線後再試一次；若仍無法讀取，請重新登入校務帳號。',
                onRetry: reload,
              );
            }
            return QuestionnaireList(
              entries: snapshot.data!,
              onFill: fill,
              assistant: kind == Questionnaire.assistant,
            );
          },
        ),
        const SizedBox(height: NiuSpacing.lg),
        Text(
          '問卷採匿名填答，不會影響成績。',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}

/// The teaching-assistant site takes only a password, and none was kept.
class QuestionnairePasswordNeeded implements Exception {
  const QuestionnairePasswordNeeded();
}

/// The 教學評量調查 period from the academic calendar that is open now, or
/// the next one to come.
Future<CalendarEvent?> questionnaireWindow(
  CalendarRepository calendar,
  CampusDate today,
) async {
  final events = <CalendarEvent>[];
  for (final year in {today.academicYear, today.academicYear + 1}) {
    try {
      events.addAll((await calendar.load(year)).events);
    } catch (_) {
      // A year not published yet.
    }
  }
  final open =
      events
          .where((e) => e.title.contains('教學評量') && e.end.compareTo(today) >= 0)
          .toList()
        ..sort((a, b) => a.start.compareTo(b.start));
  return open.firstOrNull;
}

class QuestionnaireIntro extends StatelessWidget {
  const QuestionnaireIntro({
    super.key,
    required this.kind,
    required this.today,
    this.window,
  });
  final Questionnaire kind;
  final CalendarEvent? window;
  final CampusDate today;

  static String _day(CampusDate d) => '${d.month}/${d.day}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final w = window;
    final open = w != null && w.contains(today);
    return NiuCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              NiuIconTile(icon: kind.icon, hue: kind.hue),
              const SizedBox(width: NiuSpacing.md),
              Expanded(
                child: Text(kind.title, style: theme.textTheme.titleMedium),
              ),
              if (w != null)
                NiuBadge(
                  label: open ? '填答中' : '尚未開始',
                  tone: open ? NiuTone.success : NiuTone.neutral,
                ),
            ],
          ),
          const SizedBox(height: NiuSpacing.sm),
          Text(kind.description, style: theme.textTheme.bodyMedium),
          if (w != null) ...[
            const SizedBox(height: NiuSpacing.sm),
            NiuKeyValue(
              label: w.title,
              value: '${_day(w.start)}～${_day(w.end)}',
            ),
          ],
        ],
      ),
    );
  }
}

class QuestionnaireList extends StatelessWidget {
  const QuestionnaireList({
    super.key,
    required this.entries,
    required this.onFill,
    required this.assistant,
  });
  final List<QuestionnaireEntry> entries;
  final void Function(QuestionnaireEntry) onFill;
  final bool assistant;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) {
      return NiuEmpty(
        title: assistant ? '這學期沒有需要填的教學助理問卷' : '目前沒有需要填的問卷',
        message: assistant ? '只有課程有教學助理時才需要填寫。' : '開放填答後，課程會出現在這裡。',
      );
    }
    final left = entries.where((e) => !e.done).length;
    return NiuSection(
      first: true,
      title: left == 0 ? '全部填完了' : '還有 $left 門要填',
      subtitle: '已填 ${entries.length - left} / ${entries.length} 門',
      child: NiuGroup(
        insetDividers: NiuSpacing.lg,
        children: [
          for (final e in [
            ...entries.where((e) => !e.done),
            ...entries.where((e) => e.done),
          ])
            NiuRow(
              title: e.title,
              subtitle: e.subtitle,
              trailing: NiuBadge(
                label: e.done ? '已填畢' : '待填寫',
                tone: e.done ? NiuTone.success : NiuTone.accent,
              ),
              chevron: !e.done,
              onTap: e.done ? null : () => onFill(e),
            ),
        ],
      ),
    );
  }
}

class QuestionnairePasswordCard extends StatefulWidget {
  const QuestionnairePasswordCard({
    super.key,
    required this.account,
    required this.onSubmit,
    this.error,
  });
  final String account;
  final String? error;
  final void Function(String password) onSubmit;
  @override
  State<QuestionnairePasswordCard> createState() =>
      _QuestionnairePasswordCardState();
}

class _QuestionnairePasswordCardState extends State<QuestionnairePasswordCard> {
  final controller = TextEditingController();
  bool obscure = true;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void submit() {
    if (controller.text.isEmpty) return;
    widget.onSubmit(controller.text);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return NiuCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('輸入校務系統密碼', style: theme.textTheme.titleMedium),
          const SizedBox(height: NiuSpacing.xs),
          Text(
            '教學助理問卷沒有接上學校的單一登入，需要再輸入一次密碼。密碼只用來登入問卷系統，不會保存；登入 App 時勾選「記住登入」就不用再輸入。',
            style: theme.textTheme.bodySmall,
          ),
          if (widget.error != null) ...[
            const SizedBox(height: NiuSpacing.md),
            NiuBanner(tone: NiuTone.error, message: widget.error!),
          ],
          const SizedBox(height: NiuSpacing.md),
          NiuKeyValue(label: '學號', value: widget.account),
          const SizedBox(height: NiuSpacing.sm),
          TextField(
            controller: controller,
            obscureText: obscure,
            autofillHints: const [AutofillHints.password],
            textInputAction: TextInputAction.go,
            onSubmitted: (_) => submit(),
            decoration: InputDecoration(
              hintText: '密碼',
              suffixIcon: IconButton(
                tooltip: obscure ? '顯示密碼' : '隱藏密碼',
                icon: Icon(
                  obscure
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
                onPressed: () => setState(() => obscure = !obscure),
              ),
            ),
          ),
          const SizedBox(height: NiuSpacing.md),
          FilledButton(onPressed: submit, child: const Text('登入問卷系統')),
        ],
      ),
    );
  }
}

/// What demo mode shows: a list only, nothing to send.
List<QuestionnaireEntry> demoQuestionnaire(Questionnaire kind) =>
    switch (kind) {
      Questionnaire.teaching => const [
        QuestionnaireEntry(title: '計算機概論', subtitle: '大學資工1', done: false),
        QuestionnaireEntry(title: '微積分', subtitle: '大學資工1', done: false),
        QuestionnaireEntry(title: '英文 一', subtitle: '大學資工1', done: true),
      ],
      Questionnaire.assistant => const [
        QuestionnaireEntry(
          title: '計算機概論',
          subtitle: '教學助理 王同學',
          done: false,
        ),
      ],
    };
