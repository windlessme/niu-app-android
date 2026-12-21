import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;

/// One questionnaire page of the school's ASP.NET WebForms, read in document
/// order: headings, the course details, the questions with their controls,
/// and every field the page posts back as it is.
class QuestionnaireForm {
  QuestionnaireForm._({
    required this.address,
    required this.action,
    required this.fields,
    required this.details,
    required this.sections,
    required this.buttons,
    required this.alert,
  });

  factory QuestionnaireForm.parse(String source, Uri address) {
    final document = html.parse(source);
    final form = document.querySelector('form');
    final fields = <String, String>{};
    final details = <({String label, String value})>[];
    final sections = <QuestionnaireSection>[];
    final buttons = <({String name, String value})>[];
    var heading = '';
    var questions = <QuestionnaireQuestion>[];
    var prompt = '';
    String? detail;
    final seen = <String>{};

    void close() {
      if (questions.isNotEmpty) {
        sections.add(QuestionnaireSection(heading, questions));
      }
      questions = [];
    }

    String take() {
      final text = prompt;
      prompt = '';
      return text;
    }

    for (final e in form?.querySelectorAll('*') ?? const <Element>[]) {
      final name = e.attributes['name'] ?? '';
      switch (e.localName) {
        case 'span' when _bold(e) && _text(e).isNotEmpty:
          close();
          heading = _text(e);
        case 'label' when e.classes.contains('control-label'):
          detail = _text(e);
        case 'label' when !e.attributes.containsKey('for'):
          prompt = _text(e);
        case 'span' when detail != null && e.id.isNotEmpty:
          details.add((label: detail, value: _text(e)));
          detail = null;
        case 'select' when name.isNotEmpty:
          final options = [
            for (final o in e.querySelectorAll('option'))
              if (o.attributes['value'] != '9999')
                (value: o.attributes['value'] ?? '', label: _text(o)),
          ];
          final chosen = e
              .querySelectorAll('option')
              .where((o) => o.attributes.containsKey('selected'))
              .map((o) => o.attributes['value'] ?? '')
              .where((v) => v != '9999')
              .firstOrNull;
          questions.add(
            ChoiceQuestion(name, take(), options, chosen, dropdown: true),
          );
        case 'textarea' when name.isNotEmpty:
          questions.add(TextQuestion(name, take(), e.text.trim()));
        case 'input':
          final type = (e.attributes['type'] ?? 'text').toLowerCase();
          final value = e.attributes['value'] ?? '';
          switch (type) {
            case 'hidden' when name.isNotEmpty:
              fields[name] = value;
            case 'text' when name.isNotEmpty:
              fields[name] = value;
              if (detail != null) {
                details.add((label: detail, value: value));
                detail = null;
              }
            case 'submit' when name.isNotEmpty:
              buttons.add((name: name, value: value));
            case 'radio' when name.isNotEmpty && seen.add(name):
              final group = form!
                  .querySelectorAll('input[type="radio"]')
                  .where((r) => r.attributes['name'] == name);
              questions.add(
                ChoiceQuestion(
                  name,
                  take(),
                  [
                    for (final r in group)
                      (
                        value: r.attributes['value'] ?? '',
                        label: _labelFor(form, r),
                      ),
                  ],
                  group
                      .where((r) => r.attributes.containsKey('checked'))
                      .map((r) => r.attributes['value'] ?? '')
                      .firstOrNull,
                ),
              );
            case 'checkbox' when name.isNotEmpty:
              // A CheckBoxList: boxes named ...$0, ...$1 in one table.
              final group = name.contains(r'$')
                  ? name.substring(0, name.lastIndexOf(r'$'))
                  : name;
              if (!seen.add(group)) break;
              final boxes = form!
                  .querySelectorAll('input[type="checkbox"]')
                  .where(
                    (b) => (b.attributes['name'] ?? '').startsWith('$group\$'),
                  )
                  .toList();
              questions.add(
                MultiQuestion(take(), [
                  for (final b in boxes.isEmpty ? [e] : boxes)
                    (
                      name: b.attributes['name'] ?? '',
                      value: b.attributes['value'] ?? 'on',
                      label: _labelFor(form, b),
                      checked: b.attributes.containsKey('checked'),
                    ),
                ]),
              );
          }
      }
    }
    close();

    final action = form?.attributes['action'];
    return QuestionnaireForm._(
      address: address,
      action: action == null || action.isEmpty
          ? address
          : address.resolve(action),
      fields: fields,
      details: details,
      sections: sections,
      buttons: buttons,
      alert: questionnaireAlert(source),
    );
  }

  final Uri address, action;

  /// Hidden and prefilled fields, posted back unchanged.
  final Map<String, String> fields;
  final List<({String label, String value})> details;
  final List<QuestionnaireSection> sections;
  final List<({String name, String value})> buttons;

  /// What the page told the student in a pop-up, if anything.
  final String? alert;

  Iterable<QuestionnaireQuestion> get questions =>
      sections.expand((s) => s.questions);

  /// The page's own submit button, the last one when there are several.
  ({String name, String value})? get submit => buttons.lastOrNull;

  /// Questions still unanswered that the school requires.
  List<QuestionnaireQuestion> missing(QuestionnaireAnswers answers) => [
    for (final q in questions)
      if (q.required && !answers.answered(q)) q,
  ];

  /// The post-back body: the page's fields, the answers, and [button].
  Map<String, String> payload(
    QuestionnaireAnswers answers,
    ({String name, String value}) button,
  ) => {
    ...fields,
    '__EVENTTARGET': '',
    '__EVENTARGUMENT': '',
    for (final q in questions) ...answers.fieldsOf(q),
    button.name: button.value,
  };
}

class QuestionnaireSection {
  const QuestionnaireSection(this.title, this.questions);
  final String title;
  final List<QuestionnaireQuestion> questions;
}

sealed class QuestionnaireQuestion {
  const QuestionnaireQuestion(this.prompt);
  final String prompt;
  bool get required;

  /// Answers are kept by this key across pages of one questionnaire.
  String get key;
}

/// A radio list or a drop-down: one answer.
class ChoiceQuestion extends QuestionnaireQuestion {
  const ChoiceQuestion(
    this.name,
    super.prompt,
    this.options,
    this.initial, {
    this.dropdown = false,
  });
  final String name;
  final List<({String value, String label})> options;
  final String? initial;
  final bool dropdown;
  @override
  bool get required => true;
  @override
  String get key => name;
}

/// A CheckBoxList: any number of answers, at least one.
class MultiQuestion extends QuestionnaireQuestion {
  const MultiQuestion(super.prompt, this.options);
  final List<({String name, String value, String label, bool checked})> options;
  @override
  bool get required => true;
  @override
  String get key => options.first.name;
}

/// An open answer; optional.
class TextQuestion extends QuestionnaireQuestion {
  const TextQuestion(this.name, super.prompt, this.initial);
  final String name;
  final String initial;
  @override
  bool get required => false;
  @override
  String get key => name;
}

/// What the student has chosen, by question key.
class QuestionnaireAnswers {
  final choices = <String, String>{};
  final checked = <String, Set<String>>{};
  final texts = <String, String>{};

  /// Starts from what the page already had selected.
  void adopt(QuestionnaireForm form) {
    for (final q in form.questions) {
      switch (q) {
        case ChoiceQuestion(:final initial?):
          choices.putIfAbsent(q.key, () => initial);
        case MultiQuestion(:final options):
          checked.putIfAbsent(
            q.key,
            () => {
              for (final o in options)
                if (o.checked) o.name,
            },
          );
        case TextQuestion(:final initial):
          texts.putIfAbsent(q.key, () => initial);
        case ChoiceQuestion():
      }
    }
  }

  bool answered(QuestionnaireQuestion q) => switch (q) {
    ChoiceQuestion() => choices[q.key] != null,
    MultiQuestion() => (checked[q.key] ?? const {}).isNotEmpty,
    TextQuestion() => (texts[q.key] ?? '').trim().isNotEmpty,
  };

  Map<String, String> fieldsOf(QuestionnaireQuestion q) => switch (q) {
    ChoiceQuestion(:final name) => {
      name: choices[q.key] ?? (q.dropdown ? '9999' : ''),
    }..removeWhere((_, v) => v.isEmpty),
    MultiQuestion(:final options) => {
      for (final o in options)
        if ((checked[q.key] ?? const {}).contains(o.name)) o.name: o.value,
    },
    TextQuestion(:final name) => {name: texts[q.key] ?? ''},
  };
}

/// The message of a sweetalert or alert() call the page runs on load.
String? questionnaireAlert(String source) {
  final m = RegExp(
    r'''(?:swal|alert)\s*\(\s*(['"])((?:\\.|(?!\1).)*)\1''',
  ).firstMatch(source);
  final text = m?[2]?.replaceAll(r'\n', '\n').replaceAll(r"\'", "'").trim();
  return text == null || text.isEmpty ? null : text;
}

bool _bold(Element e) {
  final style = (e.attributes['style'] ?? '').replaceAll(' ', '');
  return style.contains('font-weight:bold');
}

String _text(Element e) => e.text.replaceAll(RegExp(r'\s+'), ' ').trim();

String _labelFor(Element form, Element input) {
  final id = input.id;
  final label = id.isEmpty
      ? null
      : form
            .querySelectorAll('label')
            .where((l) => l.attributes['for'] == id)
            .firstOrNull;
  return label == null ? (input.attributes['value'] ?? '') : _text(label);
}
