import 'dart:convert';

import 'moodle_repository.dart';
import 'moodle_question_scripts.dart';
export 'moodle_question_scripts.dart';

/// Moodle activities that hold questions to answer, as on iOS
/// (`Features/Moodle/Questions`).
enum MoodleQuestionKind {
  quiz('測驗'),
  irs('即時問答'),
  choice('選擇'),
  feedback('回饋'),
  questionnaire('問卷'),
  survey('調查');

  const MoodleQuestionKind(this.title);
  final String title;

  static MoodleQuestionKind? of(Json module) {
    final name = '${module['modname']}'.toLowerCase();
    return values.where((k) => k.name == name).firstOrNull;
  }

  /// The canonical entry of a visible activity, never a replayed attempt URL.
  static Uri? entry(Json module) {
    final kind = of(module);
    final id = int.tryParse('${module['id']}') ?? 0;
    if (kind == null || id <= 0) return null;
    if (module['visible'] == 0 || module['uservisible'] == false) return null;
    // Restricted activities may still be listed with their conditions.
    final restricted = '${module['availabilityinfo'] ?? ''}'.trim().isNotEmpty;
    if (restricted && module['uservisible'] != true) return null;
    return Uri.https('euni.niu.edu.tw', '/mod/${kind.name}/view.php', {
      'id': '$id',
    });
  }
}

/// Course sections that contain question activities, each module once.
List<({String name, List<Json> modules})> moodleQuestionSections(
  List<Json> contents,
) {
  final seen = <Object?>{};
  return [
    for (final section in contents)
      if (section['visible'] != 0)
        if ([
              for (final m in objects(section['modules'] ?? []))
                if (m['visible'] != 0 &&
                    MoodleQuestionKind.of(m) != null &&
                    seen.add(m['id']))
                  m,
            ]
            case final modules when modules.isNotEmpty)
          (name: plain(section['name']), modules: modules),
  ];
}

class MoodleQuestionOption {
  MoodleQuestionOption.fromJson(Map json)
    : id = '${json['id']}',
      label = '${json['label']}',
      disabled = json['disabled'] == true,
      blank = json['blank'] == true;
  final String id, label;
  final bool disabled;

  /// Placeholder entries such as「選擇...」; choosing one clears the answer.
  final bool blank;
}

class MoodleQuestionField {
  MoodleQuestionField.fromJson(Map json)
    : id = '${json['id']}',
      kind = '${json['kind']}',
      label = '${json['label']}',
      values = [for (final v in (json['values'] as List? ?? [])) '$v'],
      options = [
        for (final o in (json['options'] as List? ?? []).whereType<Map>())
          MoodleQuestionOption.fromJson(o),
      ],
      required = json['required'] == true,
      disabled = json['disabled'] == true,
      context = json['context'] as String?,
      questionId = json['questionID'] as String?,
      part = json['part'] as String?;

  /// single, multiple, text, longText or order (ids in the chosen order).
  final String id, kind, label;
  final List<String> values;
  final List<MoodleQuestionOption> options;
  final bool required, disabled;

  /// Question sentence shown once before blanks, stems or drop places.
  final String? context;

  /// The quiz question ([MoodleQuizQuestion.id]) this field answers.
  final String? questionId;

  /// Sub-label inside a question, e.g. a matching stem or「空格 1」.
  final String? part;
  bool get isChoice => kind == 'single' || kind == 'multiple';
}

class MoodleQuestionAction {
  MoodleQuestionAction.fromJson(Map json)
    : id = '${json['id']}',
      label = '${json['label']}',
      disabled = json['disabled'] == true,
      fieldIds = [for (final f in (json['fieldIDs'] as List? ?? [])) '$f'],
      isNavigation = json['isNavigation'] == true,
      role = json['role'] as String?;

  /// An answer-card jump; Moodle's own handler saves the page first.
  MoodleQuestionAction.jump(this.id, this.label, this.fieldIds)
    : disabled = false,
      isNavigation = true,
      role = null;
  final String id, label;
  final bool disabled, isNavigation;
  final List<String> fieldIds;

  /// start, next, previous, finish, submit, resume, confirm, cancel, review
  /// or done; null for anything else.
  final String? role;
}

/// One bubble of Moodle's quiz navigation (answer card), across all pages.
class MoodleQuizNavItem {
  MoodleQuizNavItem.fromJson(Map json)
    : id = '${json['id']}',
      number = '${json['number'] ?? ''}',
      state = '${json['state'] ?? 'other'}',
      status = '${json['status'] ?? ''}',
      flagged = json['flagged'] == true,
      current = json['current'] == true;

  /// [state] is answered, unanswered, invalid or other.
  final String id, number, state, status;
  final bool flagged, current;
}

/// A question on the current attempt page; its fields carry [id].
class MoodleQuizQuestion {
  MoodleQuizQuestion.fromJson(Map json)
    : id = '${json['id']}',
      number = '${json['number'] ?? ''}',
      text = '${json['text'] ?? ''}',
      state = '${json['state'] ?? ''}';
  final String id, number, text, state;
}

class MoodleReviewChoice {
  MoodleReviewChoice.fromJson(Map json)
    : text = '${json['text'] ?? ''}',
      selected = json['selected'] == true,
      verdict = json['verdict'] as String?,
      feedback = '${json['feedback'] ?? ''}';
  final String text, feedback;
  final bool selected;
  final String? verdict;
}

/// One question on a quiz review page, read-only.
class MoodleReviewQuestion {
  MoodleReviewQuestion.fromJson(Map json)
    : id = '${json['id']}',
      title = '${json['title'] ?? ''}',
      text = '${json['text'] ?? ''}',
      prompt = '${json['prompt'] ?? ''}',
      status = '${json['status'] ?? ''}',
      verdict = json['verdict'] as String?,
      mark = '${json['mark'] ?? ''}',
      choices = [
        for (final c in (json['choices'] as List? ?? []).whereType<Map>())
          MoodleReviewChoice.fromJson(c),
      ],
      responses = [for (final r in (json['responses'] as List? ?? [])) '$r'],
      correctAnswer = '${json['correctAnswer'] ?? ''}',
      feedback = '${json['feedback'] ?? ''}',
      generalFeedback = '${json['generalFeedback'] ?? ''}',
      comment = '${json['comment'] ?? ''}',
      webReason = json['webReason'] as String?;
  final String id, title, text, prompt, status, mark;
  final String correctAnswer, feedback, generalFeedback, comment;
  final String? verdict, webReason;
  final List<MoodleReviewChoice> choices;
  final List<String> responses;
}

typedef MoodleQuestionDetail = ({String label, String value});

class MoodleQuestionResult {
  MoodleQuestionResult.fromJson(Map json)
    : grade = json['grade'] as String?,
      gradeLabel = json['gradeLabel'] as String?,
      information = _details(json['information']),
      attempts = [
        for (final a in (json['attempts'] as List? ?? []).whereType<Map>())
          (title: '${a['title'] ?? ''}', details: _details(a['details'])),
      ],
      notices = [for (final n in (json['notices'] as List? ?? [])) '$n'];
  final String? grade, gradeLabel;
  final List<MoodleQuestionDetail> information;
  final List<({String title, List<MoodleQuestionDetail> details})> attempts;
  final List<String> notices;

  static List<MoodleQuestionDetail> _details(Object? raw) => [
    for (final d in (raw as List? ?? []).whereType<Map>())
      (label: '${d['label'] ?? ''}', value: '${d['value'] ?? ''}'),
  ];
}

/// What the activity page shows now, read from its live DOM. [revision]
/// changes with the document or any question, control or action, so a
/// confirmation made on an older page is never applied to a newer one.
class MoodleQuestionPage {
  MoodleQuestionPage.fromJson(Map json)
    : revision = '${json['revision']}',
      title = '${json['title'] ?? ''}',
      text = '${json['text'] ?? ''}',
      fields = [
        for (final f in (json['fields'] as List? ?? []).whereType<Map>())
          MoodleQuestionField.fromJson(f),
      ],
      actions = [
        for (final a in (json['actions'] as List? ?? []).whereType<Map>())
          MoodleQuestionAction.fromJson(a),
      ],
      webReason = json['webReason'] as String?,
      timer = json['timer'] as String?,
      timerSeconds = (json['timerSeconds'] as num?)?.toInt(),
      stage = json['stage'] as String?,
      navigation = [
        for (final n in (json['navigation'] as List? ?? []).whereType<Map>())
          MoodleQuizNavItem.fromJson(n),
      ],
      questions = json['questions'] is List
          ? [
              for (final q in (json['questions'] as List).whereType<Map>())
                MoodleQuizQuestion.fromJson(q),
            ]
          : null,
      result = json['result'] is Map
          ? MoodleQuestionResult.fromJson(json['result'] as Map)
          : null,
      reviewQuestions = json['reviewQuestions'] is List
          ? [
              for (final q
                  in (json['reviewQuestions'] as List).whereType<Map>())
                MoodleReviewQuestion.fromJson(q),
            ]
          : null;
  final String revision, title, text;
  final List<MoodleQuestionField> fields;
  final List<MoodleQuestionAction> actions;
  final String? webReason;

  /// Visible countdown; drafts are written to the school form as they change.
  final String? timer;
  final int? timerSeconds;

  /// overview, attempt, summary, confirm, review or activity.
  final String? stage;
  final List<MoodleQuizNavItem> navigation;
  final List<MoodleQuizQuestion>? questions;
  final MoodleQuestionResult? result;
  final List<MoodleReviewQuestion>? reviewQuestions;

  Map<String, List<String>> get values => {
    for (final f in fields) f.id: f.values,
  };

  /// Moodle quiz pages get the step-by-step layout; anything needing the
  /// school UI does not.
  bool get isQuizFlow =>
      webReason == null &&
      const {
        'overview',
        'attempt',
        'summary',
        'confirm',
        'review',
      }.contains(stage);
}

/// Reads the page. Installs the reader first; it lives with the document.
const moodleQuestionSnapshot =
    '(() => { $moodleQuestionInstall; '
    'return JSON.stringify(window.__niuQuestionsV1.snapshot()); })()';

/// Clicks the school's own control for [actionId] after writing [answers]
/// (only into the fields that control submits). A function body for
/// `callAsyncJavaScript` with `revision`, `actionID` and `answers`; it
/// resolves to 'invoked', 'changed' or 'invalid'.
const moodleQuestionPerform =
    '$moodleQuestionInstall; '
    'return await window.__niuQuestionsV1.perform(revision, actionID, answers);';

/// Writes `answers` into the page without submitting: before the school page
/// is shown, and as drafts on timed quizzes. Resolves to 'staged', 'changed'
/// or 'invalid'.
const moodleQuestionStage =
    '$moodleQuestionInstall; '
    'return await window.__niuQuestionsV1.stage(revision, answers);';

String moodleQuestionFocus(String questionId) =>
    '(() => { $moodleQuestionInstall; return window.__niuQuestionsV1.focusQuestion('
    '${jsonEncode(questionId)}); })()';
