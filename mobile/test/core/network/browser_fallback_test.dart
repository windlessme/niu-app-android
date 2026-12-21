import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:niu_mobile/core/network/browser_fetch.dart';
import 'package:niu_mobile/core/network/school_clients.dart';

/// Answers every request with one status and body, counting them.
class StatusAdapter implements HttpClientAdapter {
  StatusAdapter(this.status, this.body);
  final int status;
  final String body;
  int requests = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests++;
    return ResponseBody.fromString(
      body,
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

const refused =
    '{"success":false,"code":"UNSUPPORTED_BROWSER","message":"您的瀏覽器版本過舊，請更新至最新版本後再試"}';

void main() {
  setUp(() => BrowserFallback.preferBrowser = false);
  tearDown(() => BrowserFallback.preferBrowser = false);

  test(
    'a refused request is sent again by the browser, then all are',
    () async {
      final http = schoolClient('https://ccsys1.niu.edu.tw');
      final adapter = StatusAdapter(403, refused);
      http.httpClientAdapter = adapter;
      final sent = <BrowserRequest>[];
      final sso = SsoApiClient(
        http,
        browser: (request) async {
          sent.add(request);
          return (status: 200, body: '{"data":{"acnt":"B123"}}');
        },
      );

      expect((await sso.verifyIdentity('fixture', 'b123'))['acnt'], 'b123');
      expect(adapter.requests, 1);
      expect(sent.single.url.path, '/SSO/API/Authorization/info');
      expect(sent.single.cookies, {'niu_sso_at': 'fixture'});
      // The browser sets these itself.
      for (final key in sent.single.headers.keys) {
        expect(
          key.toLowerCase(),
          isNot(anyOf('cookie', 'user-agent', 'origin')),
        );
        expect(key.toLowerCase().startsWith('sec-'), isFalse);
      }
      expect(BrowserFallback.preferBrowser, isTrue);

      await sso.verifyIdentity('fixture', 'b123');
      expect(adapter.requests, 1, reason: 'no second plain attempt');
      expect(sent, hasLength(2));
      http.close();
    },
  );

  test('POST bodies and other errors reach the browser untouched', () async {
    final http = schoolClient('https://ccsys1.niu.edu.tw');
    http.httpClientAdapter = StatusAdapter(403, refused);
    BrowserRequest? sent;
    final sso = SsoApiClient(
      http,
      browser: (request) async {
        sent = request;
        return (status: 200, body: jsonEncode({'Ticket': 't', 'Exp': 1}));
      },
    );
    expect(await sso.qrCodeTicket('fixture'), 't');
    expect(sent!.method, 'POST');
    expect(sent!.body, '');
    http.close();
  });

  test('other 403s never reach the browser', () async {
    final http = schoolClient('https://ccsys1.niu.edu.tw');
    http.httpClientAdapter = StatusAdapter(403, '{"code":"FORBIDDEN"}');
    var asked = false;
    final sso = SsoApiClient(
      http,
      browser: (_) async {
        asked = true;
        return (status: 200, body: '{}');
      },
    );
    await expectLater(sso.info('fixture'), throwsA(isA<DioException>()));
    expect(asked, isFalse);
    http.close();
  });

  test('when the browser is refused too, the refusal is what fails', () async {
    final http = schoolClient('https://ccsys1.niu.edu.tw');
    http.httpClientAdapter = StatusAdapter(403, refused);
    final sso = SsoApiClient(
      http,
      browser: (_) async => (status: 403, body: refused),
    );
    Object? failure;
    try {
      await sso.info('fixture');
    } catch (error) {
      failure = error;
    }
    expect(schoolRefusedClient(failure!), isTrue);
    expect(BrowserFallback.preferBrowser, isFalse);
    http.close();
  });

  test('a browser that cannot run leaves the first refusal', () async {
    final http = schoolClient('https://ccsys1.niu.edu.tw');
    http.httpClientAdapter = StatusAdapter(403, refused);
    final sso = SsoApiClient(
      http,
      browser: (_) async => throw StateError('no WebView'),
    );
    Object? failure;
    try {
      await sso.info('fixture');
    } catch (error) {
      failure = error;
    }
    expect(schoolRefusedClient(failure!), isTrue);
    http.close();
  });
}
