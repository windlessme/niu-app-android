import 'package:dio/dio.dart';

import 'device_user_agent.dart';

/// One download through the school's own sign-in: its own cookie jar, kept
/// per host, and redirects followed by hand so every hop stays on acade or
/// ccsys over https.
class SchoolDownload {
  SchoolDownload(this.client, {this.token, this.check});
  final Dio client;
  final CancelToken? token;
  final void Function()? check;
  final _cookies = <String, Map<String, String>>{};

  Future<Response<List<int>>> get(Uri uri) async {
    final agent = await DeviceUserAgent.current;
    for (var hop = 0; hop < 6; hop++) {
      if (uri.scheme != 'https' ||
          !const {'acade.niu.edu.tw', 'ccsys.niu.edu.tw'}.contains(uri.host)) {
        throw StateError('校方轉到了未預期的網址');
      }
      final jar = _cookies[uri.host] ?? const {};
      final response = await client.getUri<List<int>>(
        uri,
        cancelToken: token,
        options: Options(
          followRedirects: false,
          responseType: ResponseType.bytes,
          validateStatus: (status) => status != null && status < 400,
          headers: {
            'User-Agent': agent,
            if (jar.isNotEmpty)
              'Cookie': [
                for (final e in jar.entries) '${e.key}=${e.value}',
              ].join('; '),
          },
        ),
      );
      check?.call();
      for (final header in response.headers['set-cookie'] ?? const []) {
        final pair = header.split(';').first;
        final at = pair.indexOf('=');
        if (at > 0) {
          (_cookies[uri.host] ??= {})[pair.substring(0, at).trim()] = pair
              .substring(at + 1)
              .trim();
        }
      }
      final status = response.statusCode ?? 0;
      final location = response.headers.value('location');
      if (status < 300 || location == null) return response;
      uri = uri.resolve(location);
    }
    throw StateError('校方轉址次數過多');
  }
}
