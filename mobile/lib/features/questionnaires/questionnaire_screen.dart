import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/session/campus_session.dart';
import '../../core/time/campus_date.dart';
import '../../shared/shared.dart';
import '../academic_calendar/calendar_providers.dart';
import '../academic_calendar/calendar_repository.dart';

/// 教學評量: the two end-of-term questionnaires. Both are filled on the
/// school's own pages; 教師教學評量 opens signed in through the portal, the
/// teaching-assistant one only takes the account and password.
class QuestionnaireScreen extends ConsumerStatefulWidget {
  const QuestionnaireScreen({super.key, this.session, this.now});
  final CampusSession? session;
  final DateTime? now;
  @override
  ConsumerState<QuestionnaireScreen> createState() =>
      _QuestionnaireScreenState();
}

class _QuestionnaireScreenState extends ConsumerState<QuestionnaireScreen> {
  late final session = widget.session ?? CampusSession.instance;
  late final Future<CalendarEvent?> window = questionnaireWindow(
    ref.read(calendarRepositoryProvider),
    CampusDate.at(widget.now ?? DateTime.now()),
  );

  Future<void> open(Questionnaire kind) async {
    if (session.isDemo) {
      showNiuMessage(context, '示範模式不開啟學校問卷系統');
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => QuestionnaireWebScreen(session: session, kind: kind),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => NiuScrollPage(
    title: '教學評量',
    children: [
      FutureBuilder<CalendarEvent?>(
        future: window,
        builder: (context, snapshot) => QuestionnaireCard(
          kind: Questionnaire.teaching,
          window: snapshot.data,
          today: CampusDate.at(widget.now ?? DateTime.now()),
          onOpen: () => open(Questionnaire.teaching),
        ),
      ),
      const SizedBox(height: NiuSpacing.md),
      QuestionnaireCard(
        kind: Questionnaire.assistant,
        onOpen: () => open(Questionnaire.assistant),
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

enum Questionnaire {
  teaching(
    '教師教學評量',
    '每門課的教學反應問卷，期末依課程逐一填寫。',
    Icons.rate_review_rounded,
    NiuHue.green,
    '/qnr/',
  ),
  assistant(
    '教學助理問卷',
    '修課學生對教學助理協助教學反應問卷，只有課程有教學助理時需要填寫。登入時請輸入校務帳號密碼。',
    Icons.support_agent_rounded,
    NiuHue.teal,
    '/taqnr/',
  );

  const Questionnaire(
    this.title,
    this.description,
    this.icon,
    this.hue,
    this.prefix,
  );
  final String title, description;
  final IconData icon;
  final NiuHue hue;

  /// Lower-cased path the page lives under; the school mixes cases.
  final String prefix;

  bool allows(Uri u) =>
      u.scheme == 'https' &&
      u.port == 443 &&
      u.userInfo.isEmpty &&
      u.host == 'ccsys.niu.edu.tw' &&
      u.path.toLowerCase().startsWith(prefix);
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

class QuestionnaireCard extends StatelessWidget {
  const QuestionnaireCard({
    super.key,
    required this.kind,
    required this.onOpen,
    this.window,
    this.today,
  });
  final Questionnaire kind;
  final CalendarEvent? window;
  final CampusDate? today;
  final VoidCallback onOpen;

  static String _day(CampusDate d) => '${d.month}/${d.day}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final w = window;
    final open = w != null && today != null && w.contains(today!);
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
            NiuKeyValue(label: w.title, value: '${_day(w.start)}～${_day(w.end)}'),
          ],
          const SizedBox(height: NiuSpacing.md),
          FilledButton.icon(
            icon: const Icon(Icons.edit_note_rounded),
            label: Text('填寫${kind.title}'),
            onPressed: onOpen,
          ),
        ],
      ),
    );
  }
}

class QuestionnaireWebScreen extends StatefulWidget {
  const QuestionnaireWebScreen({
    super.key,
    required this.session,
    required this.kind,
  });
  final CampusSession session;
  final Questionnaire kind;
  @override
  State<QuestionnaireWebScreen> createState() => _QuestionnaireWebScreenState();
}

class _QuestionnaireWebScreenState extends State<QuestionnaireWebScreen> {
  late final Future<Uri> entry = _entry();
  Future<Uri> _entry() async => switch (widget.kind) {
    Questionnaire.teaching => Uri.https('ccsys.niu.edu.tw', '/qnr/sso.aspx', {
      'GUID': await widget.session.accountGuid(),
    }),
    Questionnaire.assistant => Uri.https(
      'ccsys.niu.edu.tw',
      '/TAQnr/index.aspx',
    ),
  };
  double progress = 0;
  bool failed = false;

  /// Both sign-in pages take the account without @niu.edu.tw; it is filled
  /// in so only the password is left to type.
  String get _fillAccount {
    final account = jsonEncode(widget.session.account ?? '');
    return '''
(() => {
  const field = document.getElementById('ContentPlaceHolder1_Account');
  if (field && !field.value) field.value = $account;
})();
''';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: NiuAppBar(title: widget.kind.title),
    body: SafeArea(
      top: false,
      child: FutureBuilder<Uri>(
        future: entry,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: SingleChildScrollView(
                child: NiuError(
                  title: '無法開啟問卷系統',
                  message: '返回後再試一次；若仍無法開啟，請重新登入校務帳號。',
                ),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: NiuLoading(message: '正在連線'));
          }
          return Column(
            children: [
              SizedBox(
                height: 2,
                child: progress < 1
                    ? LinearProgressIndicator(
                        value: progress,
                        minHeight: 2,
                        borderRadius: BorderRadius.zero,
                      )
                    : null,
              ),
              if (failed)
                const Padding(
                  padding: EdgeInsets.all(NiuSpacing.gutter),
                  child: NiuBanner(
                    tone: NiuTone.error,
                    message: '網頁載入失敗，返回後再試一次。',
                  ),
                ),
              Expanded(
                child: InAppWebView(
                  initialUrlRequest: URLRequest(
                    url: WebUri('${snapshot.data}'),
                  ),
                  initialSettings: InAppWebViewSettings(
                    useShouldOverrideUrlLoading: true,
                    javaScriptEnabled: true,
                    domStorageEnabled: true,
                    allowFileAccess: false,
                    supportMultipleWindows: false,
                  ),
                  shouldOverrideUrlLoading: (_, action) async =>
                      action.request.url != null &&
                          widget.kind.allows(
                            Uri.parse('${action.request.url}'),
                          )
                      ? NavigationActionPolicy.ALLOW
                      : NavigationActionPolicy.CANCEL,
                  onLoadStop: (controller, _) =>
                      controller.evaluateJavascript(source: _fillAccount),
                  onProgressChanged: (_, p) {
                    if (mounted) setState(() => progress = p / 100);
                  },
                  onReceivedError: (_, request, error) {
                    if (request.isForMainFrame == true && mounted) {
                      setState(() => failed = true);
                    }
                  },
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}
