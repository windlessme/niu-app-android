import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;
import 'moodle_repository.dart';

/// What a M 園區 notification says, without the e-mail around it.
///
/// Moodle stores the e-mail it would send: the 「課程 » 討論區 » 主題」 trail,
/// a table with the author's picture, reply and unsubscribe links, rules.
/// [author] is empty when the notification names nobody.
({String author, String body}) notificationContent(Json n) {
  String text(String key) => '${n[key] ?? ''}'.trim();
  final markup = text('fullmessagehtml');
  if (markup.isNotEmpty) {
    final cleaned = _fromHtml(markup);
    if (cleaned.body.isNotEmpty) return cleaned;
  }
  final message = _fromText(text('fullmessage'));
  if (message.isNotEmpty) return (author: '', body: message);
  final short = text('smallmessage');
  return (author: '', body: short.isEmpty ? markup : short);
}

/// The discussion a notification is about, when its link is one.
int? notificationDiscussion(Object? url) {
  final uri = Uri.tryParse('${url ?? ''}');
  if (uri == null ||
      uri.host != 'euni.niu.edu.tw' ||
      !uri.path.endsWith('/mod/forum/discuss.php')) {
    return null;
  }
  return int.tryParse(uri.queryParameters['d'] ?? '');
}

({String author, String body}) _fromHtml(String source) {
  final body = html.parse(source).body;
  if (body == null) return (author: '', body: '');
  final author = body.querySelector('.forumpost .author a')?.text.trim() ?? '';
  void drop(String selector) {
    for (final e in body.querySelectorAll(selector)) {
      e.remove();
    }
  }

  drop(
    'script, style, title, nav, .navbar, .breadcrumb, .commands, .link, '
    '.unsubscribelink, .userpicture',
  );
  for (final a in body.querySelectorAll('a[href]')) {
    if (_mailOnly.hasMatch(a.attributes['href']!)) a.remove();
  }
  for (final e in body.querySelectorAll('p, div, font, td')) {
    if (_isTrail(e)) e.remove();
  }
  // Forum mails keep the post in one cell, and digests have several posts.
  final posts = body.querySelectorAll('.forumpost td.content');
  final kept = posts.isEmpty
      ? body.innerHtml
      : posts.map((p) => '<div>${p.innerHtml}</div>').join();
  final empty = (html.parseFragment(kept).text ?? '')
      .replaceAll(_separators, '')
      .isEmpty;
  return (author: author, body: empty ? '' : kept);
}

/// Links that only make sense in the e-mail.
final _mailOnly = RegExp(
  r'/mod/forum/(subscribe|unsubscribeall|maildigest)\.php'
  r'|/message/notificationpreferences\.php',
);

final _separators = RegExp(r'[\s\u00a0»›>/|→\-–—]+');

/// 「課程 -> 作業 -> 作業一」: links joined by arrows, the first to a course.
bool _isTrail(dom.Element e) {
  final links = e.querySelectorAll('a[href]');
  if (links.length < 2 ||
      !links.first.attributes['href']!.contains('/course/view.php')) {
    return false;
  }
  var rest = e.text;
  for (final a in links) {
    rest = rest.replaceFirst(a.text, '');
  }
  return rest.replaceAll(_separators, '').isEmpty;
}

/// The plain-text mail puts the trail above a dashed rule and the mail's own
/// links below a second one.
String _fromText(String source) {
  final parts = source.split(RegExp(r'^\s*[-=]{10,}\s*$', multiLine: true));
  return (parts.length >= 3 && parts.first.contains('->') ? parts[1] : source)
      .trim();
}
