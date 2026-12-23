import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;
import '../../shared/shared.dart';
import 'moodle_links.dart';
import 'moodle_repository.dart';

/// One run of a Moodle message: plain text, or a link with its address.
typedef LinkedRun = ({String text, String? url});

/// Moodle's HTML as text runs, keeping `<a href>` links and turning bare
/// addresses in the text into links too, so a teacher's Google Form or
/// Dropbox link can be opened.
List<LinkedRun> linkedRuns(String source) {
  final runs = <LinkedRun>[];
  // In HTML a line break in the source is only a space; in plain text it is
  // the author's.
  final markup = RegExp(r'<[a-zA-Z/!]').hasMatch(source);
  void text(String value) {
    for (final part in _splitUrls(value)) {
      if (part.url == null && runs.isNotEmpty && runs.last.url == null) {
        runs.last = (text: runs.last.text + part.text, url: null);
      } else {
        runs.add(part);
      }
    }
  }

  void walk(dom.Node node) {
    if (node is dom.Text) {
      final value = node.text.replaceAll('\u00a0', ' ');
      final pre = node.parent?.localName == 'pre';
      text(
        markup && !pre ? value.replaceAll(RegExp(r'[ \t\r\n]+'), ' ') : value,
      );
      return;
    }
    if (node is! dom.Element) {
      for (final child in node.nodes) {
        walk(child);
      }
      return;
    }
    final tag = node.localName;
    if (tag == 'script' || tag == 'style') return;
    if (tag == 'br') return text('\n');
    final href = node.attributes['href'];
    if (tag == 'a' && href != null && _linkable(href)) {
      final label = node.text.trim();
      runs.add((text: label.isEmpty ? href : label, url: href));
      return;
    }
    for (final child in node.nodes) {
      walk(child);
    }
    if (const {'p', 'div', 'li', 'tr', 'h1', 'h2', 'h3', 'h4'}.contains(tag)) {
      text('\n');
    }
  }

  walk(html.parseFragment(source));
  if (markup) {
    for (final (i, run) in runs.indexed) {
      if (run.url != null) continue;
      runs[i] = (
        text: run.text
            .replaceAll(RegExp(r' *\n *'), '\n')
            .replaceAll(RegExp(r'\n{3,}'), '\n\n'),
        url: null,
      );
    }
  }
  // Trim the blank lines block elements leave at either end.
  while (runs.isNotEmpty &&
      runs.first.url == null &&
      runs.first.text.trim().isEmpty) {
    runs.removeAt(0);
  }
  while (runs.isNotEmpty &&
      runs.last.url == null &&
      runs.last.text.trim().isEmpty) {
    runs.removeLast();
  }
  if (runs.isNotEmpty && runs.first.url == null) {
    runs.first = (text: runs.first.text.trimLeft(), url: null);
  }
  if (runs.isNotEmpty && runs.last.url == null) {
    runs.last = (text: runs.last.text.trimRight(), url: null);
  }
  return runs;
}

final _url = RegExp(r'''https?://[^\s<>"'，。、）)]+''');

bool _linkable(String href) {
  final uri = Uri.tryParse(href);
  return uri != null &&
      (uri.scheme == 'https' || uri.scheme == 'http') &&
      uri.host.isNotEmpty;
}

Iterable<LinkedRun> _splitUrls(String value) sync* {
  var at = 0;
  for (final m in _url.allMatches(value)) {
    if (m.start > at) yield (text: value.substring(at, m.start), url: null);
    yield (text: m[0]!, url: m[0]!);
    at = m.end;
  }
  if (at < value.length) yield (text: value.substring(at), url: null);
}

/// Message text whose links open: M 園區 pages in the app, the rest in the
/// browser.
class MoodleLinkedText extends StatefulWidget {
  const MoodleLinkedText({
    super.key,
    required this.source,
    required this.repository,
    this.style,
  });

  /// HTML or plain text.
  final String source;
  final MoodleRepository repository;
  final TextStyle? style;
  @override
  State<MoodleLinkedText> createState() => _MoodleLinkedTextState();
}

class _MoodleLinkedTextState extends State<MoodleLinkedText> {
  final _taps = <TapGestureRecognizer>[];

  @override
  void dispose() {
    for (final t in _taps) {
      t.dispose();
    }
    super.dispose();
  }

  TapGestureRecognizer _tap(String url, String label) {
    final tap = TapGestureRecognizer()
      ..onTap = () => openMoodleUrl(context, widget.repository, url, label);
    _taps.add(tap);
    return tap;
  }

  @override
  Widget build(BuildContext context) {
    for (final t in _taps) {
      t.dispose();
    }
    _taps.clear();
    final accent = NiuColors.of(context).accent;
    return SelectableText.rich(
      TextSpan(
        style: widget.style,
        children: [
          for (final run in linkedRuns(widget.source))
            if (run.url == null)
              TextSpan(text: run.text)
            else
              TextSpan(
                text: run.text,
                style: TextStyle(
                  color: accent,
                  decoration: TextDecoration.underline,
                  decorationColor: accent,
                ),
                recognizer: _tap(run.url!, run.text),
              ),
        ],
      ),
    );
  }
}
