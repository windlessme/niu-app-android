import 'package:dio/dio.dart';

import '../../core/network/device_user_agent.dart';
import '../../core/network/school_clients.dart';
import 'parking_data.dart';

/// The parking system said no, in words to show the student.
class ParkingException implements Exception {
  const ParkingException(this.message);
  final String message;
  @override
  String toString() => 'ParkingException($message)';
}

/// Reads the student's spaces from /ParkingV2/API, signed in with a GUID
/// the SSO portal grants for the parking tile. The session lives in this
/// client's own cookies (pms_auth), so nothing is shared with any WebView.
class ParkingClient {
  ParkingClient({Dio? http})
    : http = http ?? schoolClient('https://ccsys1.niu.edu.tw');
  final Dio http;
  final _cookies = <String, String>{};

  static const _api = '/ParkingV2/API';

  Future<Map<String, String>> _headers() async => {
    'User-Agent': await DeviceUserAgent.current,
    'Accept': 'application/json, text/plain, */*',
    'Origin': 'https://ccsys1.niu.edu.tw',
    'Referer': 'https://ccsys1.niu.edu.tw/ParkingV2/login',
    if (_cookies.isNotEmpty)
      'Cookie': [
        for (final e in _cookies.entries) '${e.key}=${e.value}',
      ].join('; '),
  };

  void _keep(Response<dynamic> response) {
    for (final header in response.headers['set-cookie'] ?? const []) {
      final pair = header.split(';').first;
      final at = pair.indexOf('=');
      if (at > 0) {
        _cookies[pair.substring(0, at).trim()] = pair.substring(at + 1).trim();
      }
    }
  }

  Future<void> signIn(String guid) async {
    try {
      final response = await http.post<Object?>(
        '$_api/auth/sso-exchange',
        data: {'guid': guid},
        options: Options(
          contentType: Headers.jsonContentType,
          headers: await _headers(),
        ),
      );
      _keep(response);
    } on DioException catch (error) {
      final body = error.response?.data;
      final code = body is Map ? '${body['code']}' : '';
      if (code == 'SSO_ACCOUNT_NOT_FOUND' || code == 'USER_NOT_FOUND_IN_DB') {
        throw const ParkingException('停車系統查無你的帳號');
      }
      rethrow;
    }
    if (!_cookies.containsKey('pms_auth')) {
      throw const ParkingException('停車系統沒有完成登入');
    }
  }

  Future<Map<String, dynamic>> _get(String path) async {
    final response = await http.get<Object?>(
      '$_api/$path',
      options: Options(headers: await _headers()),
    );
    _keep(response);
    final data = response.data;
    if (data is! Map) throw const FormatException('停車系統回應格式不符');
    return Map<String, dynamic>.from(data);
  }

  /// Both kinds of space with their rates and notes, read together.
  Future<ParkingOverview> overview() async {
    final [scooter, scooterInit, car, carInit] = await Future.wait([
      _get('parking/scooter-applications/me'),
      _get('parking/scooter-applications/init'),
      _get('parking/car/me'),
      _get('parking/car-applications/init'),
    ]);
    return ParkingOverview({
      'scooter': scooter,
      'scooterInit': scooterInit,
      'car': car,
      'carInit': carInit,
    });
  }

  void close() => http.close(force: true);
}
