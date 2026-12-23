import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:niu_mobile/core/network/http_client.dart';

void main() {
  test('profiles set the timeouts and nothing surprising', () {
    final http = niuHttp(HttpProfile.upload, baseUrl: 'https://example.test');
    expect(http.options.baseUrl, 'https://example.test');
    expect(http.options.connectTimeout, const Duration(seconds: 15));
    expect(http.options.receiveTimeout, const Duration(seconds: 40));
    expect(http.options.sendTimeout, const Duration(seconds: 120));
    expect(http.options.followRedirects, isFalse);
    expect(http.interceptors.whereType<InterceptorsWrapper>(), isEmpty);
  });

  test('anyStatus hands error statuses to the caller', () {
    expect(
      niuHttp(HttpProfile.page, anyStatus: true).options.validateStatus(500),
      isTrue,
    );
    expect(niuHttp(HttpProfile.page).options.validateStatus(500), isFalse);
  });
}
