import 'package:dio/dio.dart';

import 'browser_fetch.dart';
import 'device_user_agent.dart';

class SchoolApiException implements Exception {
  const SchoolApiException(this.code);
  final String code;
  @override
  String toString() => 'SchoolApiException($code)';
}

/// Whether the school turned this request away as not a browser's, as SSO
/// does with 403 UNSUPPORTED_BROWSER (「您的瀏覽器版本過舊」) or 「不支援此
/// 用戶端」: the school changed what it checks, and only a newer app helps.
bool schoolRefusedClient(Object error) {
  if (error is! DioException || error.response?.statusCode != 403) {
    return false;
  }
  final body = error.response?.data;
  final text = body is Map ? '${body['code']} ${body['message']}' : '$body';
  return text.contains('UNSUPPORTED_BROWSER') ||
      text.contains('瀏覽器') ||
      text.contains('用戶端');
}

/// No global credential interceptor and no automatic mutation retries.
Dio schoolClient(String origin) {
  if (!const {
    'https://euni.niu.edu.tw',
    'https://ccsys.niu.edu.tw',
    'https://ccsys1.niu.edu.tw',
    'https://sso.niu.edu.tw',
  }.contains(origin)) {
    throw ArgumentError.value(origin, 'origin', 'Unknown school API origin');
  }
  return Dio(
    BaseOptions(
      baseUrl: origin,
      connectTimeout: const Duration(seconds: 20),
      sendTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(seconds: 30),
      followRedirects: false,
    ),
  );
}

class SsoApiClient {
  SsoApiClient(this.http, {BrowserSend? browser}) {
    if (http.options.baseUrl != 'https://ccsys1.niu.edu.tw') {
      throw ArgumentError('SSO requires its own school origin');
    }
    // The SSO API answers 403 to requests it does not take for a browser's:
    // look like one, and when the school checks something new, ask the
    // phone's real browser instead.
    http.interceptors.addAll([
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          options.headers.addAll(DeviceUserAgent.sameOriginFetch);
          options.headers['User-Agent'] = await DeviceUserAgent.current;
          handler.next(options);
        },
      ),
      BrowserFallback(send: browser),
    ]);
  }
  final Dio http;

  /// Since 2026-12 the API takes the token only as the portal's own cookie,
  /// with its Origin; a Bearer header, even alongside the cookie, gets 403.
  static Map<String, String> _auth(String token) => {
    'Cookie': 'niu_sso_at=$token',
    'Origin': 'https://ccsys1.niu.edu.tw',
    'Referer': 'https://ccsys1.niu.edu.tw/SSO/',
  };

  /// Discover identity only through the school's authenticated endpoint.
  Future<Map<String, dynamic>> info(String token) async {
    final response = await http.get<Map<String, dynamic>>(
      '/SSO/API/Authorization/info',
      options: Options(headers: _auth(token)),
    );
    final body = response.data;
    final data = body?['data'] is Map<String, dynamic> ? body!['data'] : body;
    // The school's own page reads the account from any of these.
    final account = data is Map<String, dynamic>
        ? _accountKeys
              .map((key) => data[key])
              .whereType<String>()
              .firstWhere((value) => value.trim().isNotEmpty, orElse: () => '')
        : '';
    if (account.isEmpty) {
      throw const SchoolApiException('sso_identity_missing');
    }
    return {
      ...data as Map<String, dynamic>,
      'acnt': account.trim().toLowerCase(),
    };
  }

  static const _accountKeys = [
    'acnt',
    'Account',
    'account',
    'Username',
    'username',
  ];

  Future<Map<String, dynamic>> verifyIdentity(
    String token,
    String account,
  ) async {
    final data = await info(token);
    if (data['acnt'] != account.trim().toLowerCase()) {
      throw const SchoolApiException('sso_identity_mismatch');
    }
    return data;
  }

  Future<Uri> academicEntry(String token, String account) async => Uri.https(
    'acade.niu.edu.tw',
    '/NIU/Login.aspx',
    {'GUID': await accountGuid(token, account)},
  );

  /// The one-time GUID the portal hands most of its tiles (教務系統,
  /// 教學評量…), issued per account.
  Future<String> accountGuid(String token, String account) async {
    final response = await http.get<Map<String, dynamic>>(
      '/SSO/API/GUID/${Uri.encodeComponent(account.toLowerCase())}',
      options: Options(headers: _auth(token)),
    );
    final guid = response.data?['guid'];
    if (guid is! String || guid.isEmpty) {
      throw const SchoolApiException('sso_guid_missing');
    }
    return guid;
  }

  /// A one-time GUID for a portal app that is granted per app rather than
  /// per account, as the portal's own tile does: the app is found by its
  /// address, since its id is the portal's to change.
  Future<String> grantedGuid(String token, String address) async {
    final apps = await http.get<List<dynamic>>(
      '/SSO/API/AppList/allApps',
      options: Options(headers: _auth(token)),
    );
    int? find(List<dynamic>? list) {
      for (final app in list ?? const []) {
        if (app is! Map) continue;
        if (app['GrantBound'] == true &&
            '${app['SYSURL']}'.trim().startsWith(address) &&
            app['PKID'] is int) {
          return app['PKID'] as int;
        }
        final child = find(app['Children'] as List?);
        if (child != null) return child;
      }
      return null;
    }

    final id = find(apps.data);
    if (id == null) throw const SchoolApiException('sso_app_missing');
    final response = await http.post<Map<String, dynamic>>(
      '/SSO/API/GUID/grant/$id',
      // IIS answers 411 without a length.
      data: '',
      options: Options(headers: _auth(token)),
    );
    final guid = response.data?['guid'];
    if (guid is! String || guid.isEmpty) {
      throw const SchoolApiException('sso_guid_missing');
    }
    return guid;
  }

  /// A short-lived ticket (about two minutes) the library's QRCode API takes
  /// as its Bearer token in place of the SSO token.
  Future<String> qrCodeTicket(String token) async {
    final response = await http.post<Map<String, dynamic>>(
      '/SSO/API/Authorization/qrcode-ticket',
      // IIS answers 411 without a length.
      data: '',
      options: Options(headers: _auth(token)),
    );
    final ticket = response.data?['Ticket'];
    if (ticket is! String || ticket.trim().isEmpty) {
      throw const SchoolApiException('sso_ticket_missing');
    }
    return ticket;
  }
}

class MoodleApiClient {
  MoodleApiClient(this.http) {
    if (http.options.baseUrl != 'https://euni.niu.edu.tw') {
      throw ArgumentError('Moodle requires its own school origin');
    }
    http.options.headers.addAll({
      'User-Agent': 'MoodleMobile/4.5.0 (Android)',
      'Accept': 'application/json, text/plain, */*',
      'X-Requested-With': 'XMLHttpRequest',
    });
  }
  final Dio http;

  Future<String> authenticate(String username, String password) async {
    return (await authenticateSession(username, password))['token'] as String;
  }

  Future<Map<String, dynamic>> authenticateSession(
    String username,
    String password,
  ) async {
    final response = await http.post<Map<String, dynamic>>(
      '/login/token.php',
      data: {
        'username': username,
        'password': password,
        'service': 'moodle_mobile_app',
      },
      options: Options(contentType: Headers.formUrlEncodedContentType),
    );
    final data = response.data;
    if (data == null ||
        data['token'] is! String ||
        (data['token'] as String).isEmpty) {
      throw const SchoolApiException('moodle_authentication_failed');
    }
    return data;
  }

  Future<Object?> read(
    String token,
    String function,
    Map<String, Object> params,
  ) async {
    if (!const {
      'core_webservice_get_site_info',
      'core_enrol_get_users_courses',
      'core_course_get_contents',
      'core_course_get_course_module',
      'mod_forum_get_forums_by_courses',
      'mod_forum_get_forum_discussions',
      'mod_forum_get_discussion_posts',
      'mod_assign_get_assignments',
      'mod_assign_get_submission_status',
      'gradereport_user_get_grade_items',
      'mod_attendance_get_user_sessions',
      'mod_page_get_pages_by_courses',
      'core_message_get_messages',
    }.contains(function)) {
      throw ArgumentError('Unsupported read operation');
    }
    return _call(token, function, params);
  }

  /// Explicit allowlist: never retry a mutation, including draft allocation.
  Future<Object?> mutate(
    String token,
    String function,
    Map<String, Object> params,
  ) {
    if (!const {
      'core_files_get_unused_draft_itemid',
      'mod_assign_save_submission',
      'mod_assign_submit_for_grading',
      'mod_forum_mark_posts_read',
      'mod_forum_set_forum_tracking',
      'tool_mobile_get_autologin_key',
    }.contains(function)) {
      throw ArgumentError('Unsupported mutation');
    }
    return _call(token, function, params);
  }

  Future<Object?> _call(
    String token,
    String function,
    Map<String, Object> params,
  ) async {
    final response = await http.post<Object?>(
      '/webservice/rest/server.php',
      data: {
        ...params,
        'wstoken': token,
        'wsfunction': function,
        'moodlewsrestformat': 'json',
      },
      options: Options(contentType: Headers.formUrlEncodedContentType),
    );
    final data = response.data;
    if (data is Map &&
        (data.containsKey('exception') || data.containsKey('errorcode'))) {
      throw const SchoolApiException('moodle_api_rejected');
    }
    return data;
  }

  Future<Object?> upload(
    String token,
    int itemId,
    String filename,
    List<int> bytes,
  ) async {
    if (bytes.isEmpty) throw const SchoolApiException('empty_file');
    final response = await http.post<Object?>(
      '/webservice/upload.php',
      data: FormData.fromMap({
        'token': token,
        'itemid': '$itemId',
        'component': 'user',
        'filepath': '/',
        'filearea': 'draft',
        'author': 'NIU APP',
        'license': 'allrightsreserved',
        'repo_upload_file': '1',
        'file_1': MultipartFile.fromBytes(
          bytes,
          filename: filename.replaceAll(RegExp(r'[\r\n"]'), '_'),
        ),
      }),
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    final data = response.data;
    if (data is Map &&
        (data.containsKey('exception') || data.containsKey('error'))) {
      throw const SchoolApiException('moodle_upload_rejected');
    }
    return data;
  }
}
