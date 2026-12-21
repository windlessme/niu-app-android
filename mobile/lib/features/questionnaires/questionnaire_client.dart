import 'package:dio/dio.dart';
import 'package:html/parser.dart' as html;

import '../../core/network/device_user_agent.dart';
import '../../core/network/school_clients.dart';
import 'questionnaire_form.dart';
import 'questionnaire_kind.dart';

/// The school said no, in words to show the student.
class QuestionnaireException implements Exception {
  const QuestionnaireException(this.message);
  final String message;
  @override
  String toString() => 'QuestionnaireException($message)';
}

/// One course on a questionnaire's list.
class QuestionnaireEntry {
  const QuestionnaireEntry({
    required this.title,
    required this.subtitle,
    required this.done,
    this.link,
  });
  final String title, subtitle;
  final bool done;

  /// The form to fill; none once filled.
  final Uri? link;
}

/// What a post-back led to: the next page of questions, or the end.
sealed class QuestionnaireStep {
  const QuestionnaireStep();
}

class QuestionnaireNext extends QuestionnaireStep {
  const QuestionnaireNext(this.form);
  final QuestionnaireForm form;
}

class QuestionnaireDone extends QuestionnaireStep {
  const QuestionnaireDone(this.message);
  final String? message;
}

/// Reads and fills one of ccsys's questionnaires (TAQnr, Qnr) the way its
/// pages do, keeping the ASP.NET session in this client's own cookies.
class QuestionnaireClient {
  QuestionnaireClient(this.kind, {Dio? http})
    : http = http ?? schoolClient('https://ccsys.niu.edu.tw');
  final Questionnaire kind;
  final Dio http;
  final cookies = <String, String>{};
  Uri? _list;

  static final _origin = Uri.parse('https://ccsys.niu.edu.tw');

  /// GET, or POST with [form], following redirects by hand so every
  /// cookie set along the way is kept.
  Future<({Uri address, String body})> _send(
    Uri address, {
    Map<String, String>? form,
    Uri? referer,
  }) async {
    var at = address;
    var body = form;
    for (var hop = 0; hop < 6; hop++) {
      if (at.scheme != 'https' || at.host != _origin.host) {
        throw const QuestionnaireException('問卷系統轉到了不明的網址');
      }
      final response = await http.requestUri<String>(
        at,
        data: body,
        options: Options(
          method: body == null ? 'GET' : 'POST',
          responseType: ResponseType.plain,
          contentType: body == null ? null : Headers.formUrlEncodedContentType,
          validateStatus: (s) => s != null && s < 400,
          headers: {
            'User-Agent': await DeviceUserAgent.current,
            'Referer': '${referer ?? at}',
            if (body != null) 'Origin': '$_origin',
            if (cookies.isNotEmpty)
              'Cookie': [
                for (final e in cookies.entries) '${e.key}=${e.value}',
              ].join('; '),
          },
        ),
      );
      for (final header in response.headers['set-cookie'] ?? const []) {
        final pair = header.split(';').first;
        final i = pair.indexOf('=');
        if (i > 0) {
          cookies[pair.substring(0, i).trim()] = pair.substring(i + 1).trim();
        }
      }
      final location = response.headers.value('location');
      if (response.statusCode! >= 300 && location != null) {
        referer = at;
        at = at.resolve(location);
        body = null;
        continue;
      }
      return (address: at, body: response.data ?? '');
    }
    throw const QuestionnaireException('問卷系統轉址太多次');
  }

  bool _signedIn(Uri address) =>
      !address.path.toLowerCase().endsWith('/index.aspx') &&
      !address.path.toLowerCase().endsWith('/sso.aspx');

  /// The account and password, as typed on the page's own sign-in form.
  Future<void> signInWithPassword(String account, String password) async {
    final index = _origin.resolve('${kind.root}index.aspx');
    final page = await _send(index);
    final form = QuestionnaireForm.parse(page.body, page.address);
    final button = form.buttons
        .where((b) => b.name.endsWith('ButLogin'))
        .firstOrNull;
    if (button == null) throw const QuestionnaireException('問卷系統暫停登入');
    final result = await _send(
      form.action,
      referer: page.address,
      form: {
        ...form.fields,
        r'ctl00$ContentPlaceHolder1$Account': account.trim(),
        r'ctl00$ContentPlaceHolder1$PWD': password,
        button.name: button.value,
      },
    );
    if (!_signedIn(result.address)) {
      throw QuestionnaireException(
        questionnaireAlert(result.body) ?? '帳號或密碼不正確',
      );
    }
    _list = result.address;
  }

  /// A portal GUID, as the 期末教學反應意見調查 tile opens it.
  Future<void> signInWithGuid(String guid) async {
    final result = await _send(
      _origin.replace(path: '/qnr/sso.aspx', queryParameters: {'GUID': guid}),
      referer: Uri.parse('https://ccsys1.niu.edu.tw/SSO/'),
    );
    if (!_signedIn(result.address)) {
      throw QuestionnaireException(
        questionnaireAlert(result.body) ?? '問卷系統沒有完成登入',
      );
    }
    _list = result.address;
  }

  Future<List<QuestionnaireEntry>> entries() async {
    final list = _list;
    if (list == null) throw StateError('Sign in first');
    final page = await _send(list);
    if (!_signedIn(page.address)) {
      throw const QuestionnaireException('問卷系統的登入已過期');
    }
    return parseQuestionnaireList(page.body, page.address, kind);
  }

  Future<QuestionnaireForm> open(QuestionnaireEntry entry) async {
    final page = await _send(entry.link!, referer: _list);
    return _form(page);
  }

  QuestionnaireForm _form(({Uri address, String body}) page) {
    if (!_signedIn(page.address)) {
      throw const QuestionnaireException('問卷系統的登入已過期');
    }
    return QuestionnaireForm.parse(page.body, page.address);
  }

  /// Posts the answers with [button]. The school either shows more
  /// questions on the same form, or has taken the answers; since it answers
  /// both with the same page, the list says which.
  Future<QuestionnaireStep> submit(
    QuestionnaireEntry entry,
    QuestionnaireForm form,
    QuestionnaireAnswers answers,
    ({String name, String value}) button,
  ) async {
    final page = await _send(
      form.action,
      referer: form.address,
      form: form.payload(answers, button),
    );
    final next = _form(page);
    if (next.address.path == form.address.path &&
        next.submit != null &&
        next.questions.length > form.questions.length) {
      return QuestionnaireNext(next);
    }
    final now = await entries();
    final same = now.where(
      (e) => e.title == entry.title && e.subtitle == entry.subtitle,
    );
    if (same.isEmpty || same.every((e) => e.done)) {
      return QuestionnaireDone(next.alert);
    }
    throw QuestionnaireException(next.alert ?? '學校沒有收下這份問卷，請再送出一次');
  }

  void close() => http.close(force: true);
}

/// The RadGrid of courses: header names to cells, a link while unfilled.
List<QuestionnaireEntry> parseQuestionnaireList(
  String source,
  Uri address,
  Questionnaire kind,
) {
  final document = html.parse(source);
  final headers = [
    for (final th in document.querySelectorAll('th'))
      th.text.replaceAll(RegExp(r'\s+'), ''),
  ];
  String text(Object? e) =>
      (e is String ? e : '').replaceAll(RegExp(r'\s+'), ' ').trim();
  return [
    for (final row in document.querySelectorAll('tr.rgRow, tr.rgAltRow'))
      if (row.querySelectorAll('td') case final cells when cells.isNotEmpty)
        () {
          final values = {
            for (var i = 0; i < cells.length && i < headers.length; i++)
              headers[i]: text(cells[i].text),
          };
          final href = row.querySelector('a[href]')?.attributes['href'];
          final status = values['填寫狀況'] ?? '';
          return QuestionnaireEntry(
            title: values['課程名稱'] ?? '',
            subtitle: switch (kind) {
              Questionnaire.assistant =>
                (values['TA姓名'] ?? '').isEmpty ? '' : '教學助理 ${values['TA姓名']}',
              Questionnaire.teaching => [
                values['開課班級'] ?? '',
                values['課號'] ?? '',
              ].where((t) => t.isNotEmpty).join('・'),
            },
            done: href == null || status.contains('已填'),
            link: href == null ? null : address.resolve(href),
          );
        }(),
  ];
}
