import 'dart:typed_data';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:niu_mobile/core/network/school_clients.dart';

class FixtureAdapter implements HttpClientAdapter {
  FixtureAdapter(this.body);
  final String body;
  RequestOptions? request;
  String sentBody = '';

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    request = options;
    if (requestStream != null) {
      final bytes = await requestStream.expand((chunk) => chunk).toList();
      sentBody = utf8.decode(bytes);
    }
    return ResponseBody.fromString(
      body,
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('API clients reject untrusted origins and mixed service clients', () {
    expect(() => schoolClient('https://attacker.example'), throwsArgumentError);
    final moodle = schoolClient('https://euni.niu.edu.tw');
    expect(() => SsoApiClient(moodle), throwsArgumentError);
    moodle.close();
  });

  test('Moodle credentials use POST body and never URI query', () async {
    final http = schoolClient('https://euni.niu.edu.tw');
    final adapter = FixtureAdapter('{"token":"fixture-token"}');
    http.httpClientAdapter = adapter;
    final client = MoodleApiClient(http);
    expect(await client.authenticate('fixture', 'a+b&c'), 'fixture-token');
    expect(adapter.request!.method, 'POST');
    expect(adapter.request!.uri.query, isEmpty);
    expect(adapter.sentBody, contains('a%2Bb%26c'));
    http.close();
  });

  test('Moodle HTTP 200 error payload is not treated as success', () async {
    final http = schoolClient('https://euni.niu.edu.tw');
    http.httpClientAdapter = FixtureAdapter(
      '{"exception":"invalid_token","errorcode":"invalidtoken"}',
    );
    await expectLater(
      MoodleApiClient(
        http,
      ).read('fixture', 'core_webservice_get_site_info', {}),
      throwsA(isA<SchoolApiException>()),
    );
    http.close();
  });

  for (final body in [
    '{"data":{"acnt":" B123 "}}',
    '{"userType":"student","data":{"Account":"B123"}}',
    '{"data":{"acnt":"","username":"b123"}}',
    '{"acnt":"B123"}',
  ]) {
    test('SSO identity is read like the school page: $body', () async {
      final http = schoolClient('https://ccsys1.niu.edu.tw');
      final adapter = FixtureAdapter(body);
      http.httpClientAdapter = adapter;
      final data = await SsoApiClient(http).verifyIdentity('fixture', 'b123');
      expect(data['acnt'], 'b123');
      // Without these the API answers 403 UNSUPPORTED_BROWSER.
      expect(adapter.request!.headers['Sec-Fetch-Site'], 'same-origin');
      expect(adapter.request!.headers['Sec-Fetch-Mode'], 'cors');
      expect(adapter.request!.headers['Sec-Fetch-Dest'], 'empty');
      http.close();
    });
  }

  test('SSO identity must match the requested account', () async {
    final http = schoolClient('https://ccsys1.niu.edu.tw');
    http.httpClientAdapter = FixtureAdapter(
      '{"data":{"acnt":"other-account"}}',
    );
    await expectLater(
      SsoApiClient(http).verifyIdentity('fixture', 'expected'),
      throwsA(isA<SchoolApiException>()),
    );
    http.close();
  });

  test('a refusal of the client is told apart from other 403s', () {
    DioException refused(int status, Object? data) => DioException(
      requestOptions: RequestOptions(),
      response: Response(
        requestOptions: RequestOptions(),
        statusCode: status,
        data: data,
      ),
    );
    expect(
      schoolRefusedClient(
        refused(403, {
          'success': false,
          'code': 'UNSUPPORTED_BROWSER',
          'message': '您的瀏覽器版本過舊，請更新至最新版本後再試',
        }),
      ),
      isTrue,
    );
    expect(schoolRefusedClient(refused(403, '不支援此用戶端，請改用瀏覽器開啟校務入口網')), isTrue);
    expect(schoolRefusedClient(refused(403, {'code': 'FORBIDDEN'})), isFalse);
    expect(
      schoolRefusedClient(refused(401, {'code': 'UNSUPPORTED_BROWSER'})),
      isFalse,
    );
    expect(schoolRefusedClient(StateError('x')), isFalse);
  });
}
