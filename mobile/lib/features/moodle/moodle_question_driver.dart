import 'dart:async';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'moodle_questions.dart';

/// Reads and drives one activity page; the school WebView, or a stand-in.
abstract class MoodleQuestionDriver {
  /// The page as JSON, or null while it cannot be read.
  Future<String?> snapshot();

  /// 'invoked', 'changed' or 'invalid' (see [moodleQuestionPerform]).
  Future<String?> perform(
    String revision,
    String actionId,
    Map<String, List<String>> answers,
  );

  /// 'staged', 'changed' or 'invalid' (see [moodleQuestionStage]).
  Future<String?> stage(String revision, Map<String, List<String>> answers);
  Future<void> focus(String questionId);
}

class WebQuestionDriver implements MoodleQuestionDriver {
  WebQuestionDriver(this.web);
  final InAppWebViewController web;

  /// Writing drag-and-drop words waits for Moodle's animations, so these
  /// resolve a promise, as WebKit's callAsyncJavaScript does on iOS.
  Future<String?> _call(String body, Map<String, dynamic> arguments) async {
    final result = await web.callAsyncJavaScript(
      functionBody: body,
      arguments: arguments,
    );
    if (result?.error case final error?) throw StateError(error);
    final value = result?.value;
    return value is String ? value : null;
  }

  @override
  Future<String?> snapshot() async {
    if (await web.isLoading()) return null;
    final value = await web.evaluateJavascript(source: moodleQuestionSnapshot);
    return value is String ? value : null;
  }

  @override
  Future<String?> perform(
    String revision,
    String actionId,
    Map<String, List<String>> answers,
  ) => _call(moodleQuestionPerform, {
    'revision': revision,
    'actionID': actionId,
    'answers': answers,
  });
  @override
  Future<String?> stage(String revision, Map<String, List<String>> answers) =>
      _call(moodleQuestionStage, {'revision': revision, 'answers': answers});
  @override
  Future<void> focus(String questionId) =>
      web.evaluateJavascript(source: moodleQuestionFocus(questionId));
}
