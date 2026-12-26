import 'package:dio/dio.dart';

import 'http_client.dart';

/// Fetches public JSON (calendar, courses, announcements, credits,
/// campus map). Never
/// carries school credentials; injectable so tests stay offline.
typedef PublicContentFetch = Future<List<int>> Function(Uri url);

/// The shared NIU-Life data both apps read, published from the NIU-Life/data
/// repository. Paths under `v1/` keep their format for installed apps.
abstract final class PublicData {
  static final root = Uri.parse('https://api.niu-life.app/v1/');
  static final calendar = root.resolve('calendar/');
  static final courses = root.resolve('courses/');
  static final campusMap = root.resolve('campus-map/');
  static final announcements = root.resolve('announcements.json');

  /// Where the same file lived before api.niu-life.app, still kept current
  /// for older app versions; used when the new address cannot be reached.
  static Uri? legacy(Uri url) {
    if (url.host != root.host || !url.path.startsWith(root.path)) return null;
    final path = url.path.substring(root.path.length);
    String? raw;
    if (path.startsWith('calendar/')) {
      raw =
          'qian403/NIU-app/main/calendar-data/${path.substring('calendar/'.length)}';
    } else if (path.startsWith('courses/')) {
      raw =
          'windlessme/niu-app-android/main/course-data/${path.substring('courses/'.length)}';
    } else if (path == 'announcements.json') {
      raw = 'windlessme/niu-app-android/main/app-content/announcements.json';
    }
    return raw == null
        ? null
        : Uri.parse('https://raw.githubusercontent.com/$raw');
  }
}

Future<List<int>> _get(Uri url) async {
  final response = await niuHttp(
    HttpProfile.public,
    followRedirects: true,
    responseType: ResponseType.bytes,
    headers: {'Accept': 'application/json'},
  ).get<List<int>>(url.toString());
  if (response.statusCode != 200 || response.data == null) {
    throw const FormatException('HTTP response');
  }
  return response.data!;
}

/// Reads [url]; a file of [PublicData] falls back to its old address once.
Future<List<int>> fetchPublicContent(Uri url) async {
  try {
    return await _get(url);
  } catch (_) {
    final fallback = PublicData.legacy(url);
    if (fallback == null) rethrow;
    return _get(fallback);
  }
}
