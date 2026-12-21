import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../../shared/shared.dart';
import 'questionnaire_client.dart';
import 'questionnaire_form.dart';

/// One course's questionnaire, drawn natively from the school's form and
/// posted back as the page would. A page whose questions cannot be read
/// opens on the school's site instead, signed in with the same cookies.
class QuestionnaireFormScreen extends StatefulWidget {
  const QuestionnaireFormScreen({
    super.key,
    required this.client,
    required this.entry,
    required this.title,
    this.form,
  });
  final QuestionnaireClient client;

  /// Test seam: the first page, already read.
  final QuestionnaireForm? form;
  final QuestionnaireEntry entry;
  final String title;
  @override
  State<QuestionnaireFormScreen> createState() =>
      _QuestionnaireFormScreenState();
}

class _QuestionnaireFormScreenState extends State<QuestionnaireFormScreen> {
  late Future<QuestionnaireForm> page = widget.form != null
      ? Future.value(widget.form)
      : widget.client.open(widget.entry);
  final answers = QuestionnaireAnswers();
  final missing = <String>{};
  bool sending = false;

  Future<void> send(QuestionnaireForm form) async {
    final button = form.submit;
    if (button == null || sending) return;
    final unanswered = form.missing(answers);
    if (unanswered.isNotEmpty) {
      setState(
        () => missing
          ..clear()
          ..addAll(unanswered.map((q) => q.key)),
      );
      showNiuMessage(context, '還有 ${unanswered.length} 題沒有選');
      return;
    }
    if (_final(form) && !await _confirm(button.value)) return;
    setState(() {
      missing.clear();
      sending = true;
    });
    try {
      final step = await widget.client.submit(
        widget.entry,
        form,
        answers,
        button,
      );
      if (!mounted) return;
      switch (step) {
        case QuestionnaireNext(:final form):
          setState(() => page = Future.value(form));
        case QuestionnaireDone(:final message):
          showNiuMessage(context, message ?? '已送出${widget.entry.title}的問卷');
          Navigator.of(context).pop(true);
      }
    } on QuestionnaireException catch (error) {
      if (mounted) showNiuMessage(context, error.message);
    } catch (_) {
      if (mounted) showNiuMessage(context, '送出失敗，檢查網路連線後再試一次');
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  /// Whether this press ends the questionnaire: a page with the questions
  /// themselves, or the first question answered "no teaching assistant".
  bool _final(QuestionnaireForm form) =>
      form.questions.length > 1 ||
      form.questions.whereType<ChoiceQuestion>().any(
        (q) => q.options.any(
          (o) => o.value == answers.choices[q.key] && o.label.contains('毋須'),
        ),
      );

  Future<bool> _confirm(String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('$action${widget.entry.title}的問卷？'),
          content: const Text('送出後就不能再修改。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('再檢查一下'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  @override
  Widget build(BuildContext context) => FutureBuilder<QuestionnaireForm>(
    future: page,
    builder: (context, snapshot) {
      final form = snapshot.data;
      if (form == null) {
        return NiuScrollPage(
          title: widget.entry.title,
          children: [
            if (snapshot.hasError)
              NiuError(
                title: snapshot.error is QuestionnaireException
                    ? (snapshot.error as QuestionnaireException).message
                    : '暫時無法開啟問卷',
                onRetry: () =>
                    setState(() => page = widget.client.open(widget.entry)),
              )
            else
              const NiuLoading(message: '正在開啟問卷'),
          ],
        );
      }
      if (form.questions.isEmpty || form.submit == null) {
        return QuestionnaireWebScreen(
          title: widget.entry.title,
          address: form.address,
          cookies: widget.client.cookies,
        );
      }
      answers.adopt(form);
      return NiuScrollPage(
        title: widget.entry.title,
        bottomBar: FilledButton(
          onPressed: sending ? null : () => send(form),
          child: sending
              ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(form.submit!.value),
        ),
        children: [
          if (form.details.isNotEmpty)
            NiuCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final d in form.details)
                    NiuKeyValue(label: d.label, value: d.value),
                ],
              ),
            ),
          for (final section in form.sections)
            NiuSection(
              title: section.title,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final q in section.questions) ...[
                    QuestionCard(
                      question: q,
                      answers: answers,
                      missing: missing.contains(q.key),
                      onChanged: () => setState(() => missing.remove(q.key)),
                    ),
                    const SizedBox(height: NiuSpacing.md),
                  ],
                ],
              ),
            ),
        ],
      );
    },
  );
}

class QuestionCard extends StatelessWidget {
  const QuestionCard({
    super.key,
    required this.question,
    required this.answers,
    required this.missing,
    required this.onChanged,
  });
  final QuestionnaireQuestion question;
  final QuestionnaireAnswers answers;
  final bool missing;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = NiuColors.of(context);
    final q = question;
    return NiuCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (q.prompt.isNotEmpty)
            Text(q.prompt, style: theme.textTheme.titleSmall),
          if (missing) ...[
            const SizedBox(height: NiuSpacing.xs),
            Text(
              '這題還沒有選',
              style: theme.textTheme.bodySmall?.copyWith(color: colors.error),
            ),
          ],
          const SizedBox(height: NiuSpacing.sm),
          switch (q) {
            ChoiceQuestion(:final options) when _scale(options) => Wrap(
              spacing: NiuSpacing.sm,
              runSpacing: NiuSpacing.sm,
              children: [
                for (final o in options)
                  ChoiceChip(
                    label: Text(o.label),
                    selected: answers.choices[q.key] == o.value,
                    onSelected: (_) {
                      answers.choices[q.key] = o.value;
                      onChanged();
                    },
                  ),
              ],
            ),
            ChoiceQuestion(:final options) => Column(
              children: [
                for (final o in options)
                  _Option(
                    label: o.label,
                    selected: answers.choices[q.key] == o.value,
                    radio: true,
                    onTap: () {
                      answers.choices[q.key] = o.value;
                      onChanged();
                    },
                  ),
              ],
            ),
            MultiQuestion(:final options) => Column(
              children: [
                for (final o in options)
                  _Option(
                    label: o.label,
                    selected: (answers.checked[q.key] ?? const {}).contains(
                      o.name,
                    ),
                    radio: false,
                    onTap: () {
                      final set = answers.checked.putIfAbsent(q.key, () => {});
                      if (!set.remove(o.name)) set.add(o.name);
                      onChanged();
                    },
                  ),
              ],
            ),
            TextQuestion() => TextFormField(
              initialValue: answers.texts[q.key],
              minLines: 3,
              maxLines: 8,
              decoration: const InputDecoration(hintText: '選填'),
              onChanged: (v) => answers.texts[q.key] = v,
            ),
          },
        ],
      ),
    );
  }

  /// Short labels side by side, e.g. 非常同意…非常不同意.
  static bool _scale(List<({String value, String label})> options) =>
      options.length <= 6 && options.every((o) => o.label.length <= 6);
}

class _Option extends StatelessWidget {
  const _Option({
    required this.label,
    required this.selected,
    required this.radio,
    required this.onTap,
  });
  final String label;
  final bool selected, radio;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = NiuColors.of(context);
    return Semantics(
      checked: selected,
      inMutuallyExclusiveGroup: radio,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: NiuSpacing.sm),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                radio
                    ? (selected
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_unchecked_rounded)
                    : (selected
                          ? Icons.check_box_rounded
                          : Icons.check_box_outline_blank_rounded),
                color: selected ? colors.accent : colors.inkTertiary,
              ),
              const SizedBox(width: NiuSpacing.md),
              Expanded(child: Text(label)),
            ],
          ),
        ),
      ),
    );
  }
}

/// The school's own page for a form the app cannot draw, signed in with
/// the client's cookies and kept to the questionnaire's site.
class QuestionnaireWebScreen extends StatefulWidget {
  const QuestionnaireWebScreen({
    super.key,
    required this.title,
    required this.address,
    required this.cookies,
  });
  final String title;
  final Uri address;
  final Map<String, String> cookies;
  @override
  State<QuestionnaireWebScreen> createState() => _QuestionnaireWebScreenState();
}

class _QuestionnaireWebScreenState extends State<QuestionnaireWebScreen> {
  late final Future<void> ready = _shareCookies();
  double progress = 0;

  Future<void> _shareCookies() async {
    final url = WebUri('https://ccsys.niu.edu.tw/');
    for (final e in widget.cookies.entries) {
      await CookieManager.instance().setCookie(
        url: url,
        name: e.key,
        value: e.value,
        isSecure: true,
        isHttpOnly: true,
      );
    }
  }

  bool _allowed(Uri u) =>
      u.scheme == 'https' &&
      u.port == 443 &&
      u.userInfo.isEmpty &&
      u.host == 'ccsys.niu.edu.tw' &&
      u.pathSegments.isNotEmpty &&
      u.pathSegments.first.toLowerCase() ==
          widget.address.pathSegments.first.toLowerCase();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: NiuAppBar(title: widget.title),
    body: SafeArea(
      top: false,
      child: FutureBuilder<void>(
        future: ready,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: NiuLoading(message: '正在開啟問卷'));
          }
          return Column(
            children: [
              SizedBox(
                height: 2,
                child: progress < 1
                    ? LinearProgressIndicator(value: progress, minHeight: 2)
                    : null,
              ),
              Expanded(
                child: InAppWebView(
                  initialUrlRequest: URLRequest(
                    url: WebUri('${widget.address}'),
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
                          _allowed(Uri.parse('${action.request.url}'))
                      ? NavigationActionPolicy.ALLOW
                      : NavigationActionPolicy.CANCEL,
                  onProgressChanged: (_, p) {
                    if (mounted) setState(() => progress = p / 100);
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
