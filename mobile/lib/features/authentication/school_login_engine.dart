import 'dart:async';
import 'dart:convert';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import 'school_login_capture.dart';
import 'school_login_scripts.dart';

export 'school_login_scripts.dart';

final schoolLoginUri = Uri.parse('https://ccsys1.niu.edu.tw/SSO/login');

/// The school's token from its HttpOnly cookie `niu_sso_at`, an encrypted
/// JWT (five parts) that the API still accepts as a Bearer token. Other
/// JWT-shaped cookies are a fallback, refresh tokens last. The session
/// verifies it before accepting it.
Future<String?> schoolCookieToken() async {
  final cookies = await CookieManager.instance().getCookies(
    url: WebUri('https://ccsys1.niu.edu.tw/SSO/API/Authorization/info'),
  );
  return pickSchoolCookieToken({for (final c in cookies) c.name: '${c.value}'});
}

String? pickSchoolCookieToken(Map<String, String> cookies) {
  final jwt = RegExp(
    r'^[A-Za-z0-9_-]+(\.[A-Za-z0-9_-]*){2}((\.[A-Za-z0-9_-]*){2})?$',
  );
  int rank(String name) => name == 'niu_sso_at'
      ? 0
      : name.toLowerCase().contains('refresh')
      ? 2
      : 1;
  final names =
      cookies.keys.where((name) => jwt.hasMatch(cookies[name]!)).toList()
        ..sort((a, b) => rank(a) - rank(b));
  return names.isEmpty ? null : cookies[names.first];
}

/// Polls one school login page every 500 ms until a token or a rejection.
/// Works with both visible and headless WebViews.
class SchoolLoginDriver {
  SchoolLoginDriver({
    required this.account,
    required this.password,
    this.deadline = const Duration(seconds: 120),
    this.cookieToken = schoolCookieToken,
  });
  final String account;
  final String password;
  final Duration deadline;
  final Future<String?> Function() cookieToken;
  final _result = Completer<SchoolLoginOutcome>();
  final _clock = Stopwatch();
  Duration? _signedInAt;
  InAppWebViewController? _web;
  Timer? _timer;
  bool _busy = false, _filled = false, _submitted = false;

  Future<SchoolLoginOutcome> get outcome => _result.future;
  bool get finished => _result.isCompleted;

  void attach(InAppWebViewController web) {
    _web = web;
    _clock.start();
    _timer ??= Timer.periodic(const Duration(milliseconds: 500), (_) => tick());
  }

  /// A new page load (redirect, retry) fills the form again.
  void pageStarted() {
    _filled = false;
    _submitted = false;
  }

  void finish(SchoolLoginOutcome value) {
    _timer?.cancel();
    if (!_result.isCompleted) _result.complete(value);
  }

  void cancel() => finish(
    const SchoolLoginRejected(SchoolLoginRejection.other, '已取消', '已取消登入'),
  );

  Future<void> tick() async {
    final web = _web;
    if (web == null || _busy || finished) return;
    _busy = true;
    try {
      final url = Uri.tryParse('${await web.getUrl()}');
      if (!isSchoolLoginOrigin(url)) return;
      final raw = await web.evaluateJavascript(source: schoolLoginStateScript);
      if (raw is String) {
        final state = jsonDecode(raw) as Map;
        final token = '${state['token'] ?? ''}';
        final error = '${state['error'] ?? ''}';
        if (token.isNotEmpty) return finish(SchoolLoginSucceeded(token));
        if (state['signedIn'] == true) {
          final cookie = await cookieToken();
          if (cookie != null) return finish(SchoolLoginSucceeded(cookie));
          // The cookie can land a moment after the reply.
          _signedInAt ??= _clock.elapsed;
          if (_clock.elapsed - _signedInAt! >= const Duration(seconds: 5)) {
            return finish(
              const SchoolLoginRejected(
                SchoolLoginRejection.unavailable,
                '無法取得登入憑證',
                '校方已確認帳號密碼，但 App 無法取得登入憑證。請稍後再試一次。',
              ),
            );
          }
          return;
        }
        // Human-verification notices are not a rejected password.
        if (error.isNotEmpty &&
            !error.contains('驗證') &&
            !error.toLowerCase().contains('turnstile')) {
          return finish(classifySchoolLoginError(error));
        }
      }
      if (_clock.elapsed >= deadline) {
        return finish(
          const SchoolLoginRejected(
            SchoolLoginRejection.timeout,
            '登入逾時',
            '請完成校方登入頁的人機驗證，再重新登入。',
          ),
        );
      }
      if (_submitted || !isSchoolLoginPage(url)) return;
      final status = await web.evaluateJavascript(
        source: schoolLoginFillScript(account, password, fill: !_filled),
      );
      if (status == 'waiting_verification' || status == 'submitted') {
        _filled = true;
      }
      if (status == 'submitted') _submitted = true;
      if (status == 'invalid_credentials') {
        finish(
          const SchoolLoginRejected(
            SchoolLoginRejection.credentials,
            '登入失敗',
            '學號或密碼格式不正確。',
          ),
        );
      }
    } catch (_) {
      // Navigation can briefly destroy the JavaScript context; retry.
    } finally {
      _busy = false;
    }
  }

  void dispose() => _timer?.cancel();
}
