import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import 'school_clients.dart';
import '../web/hidden_page.dart';

/// One API request as the school's own page would send it.
typedef BrowserRequest = ({
  Uri url,
  String method,
  Map<String, String> headers,
  Map<String, String> cookies,
  String? body,
});

typedef BrowserSend =
    Future<({int status, String body})> Function(BrowserRequest request);

/// Sends a request with fetch() from a hidden WebView on the school page
/// itself, so the agent, Sec-Fetch and client-hint headers, cookies and TLS
/// are the phone's real browser's, whatever the school decides to check.
Future<({int status, String body})> browserFetch(BrowserRequest request) async {
  final origin = request.url.origin;
  final cookies = CookieManager.instance();
  for (final e in request.cookies.entries) {
    await cookies.setCookie(
      url: WebUri('$origin/'),
      name: e.key,
      value: e.value,
      path: '/',
      isSecure: true,
      isHttpOnly: true,
    );
  }
  final loaded = Completer<InAppWebViewController>();
  final page = HeadlessInAppWebView(
    initialUrlRequest: URLRequest(url: WebUri('$origin/SSO/')),
    initialSettings: hiddenPageSettings(checkNavigation: false),
    onLoadStop: (controller, _) {
      if (!loaded.isCompleted) loaded.complete(controller);
    },
    onReceivedError: (_, request, error) {
      if (request.isForMainFrame == true && !loaded.isCompleted) {
        loaded.completeError(StateError(error.description));
      }
    },
  );
  try {
    await startHiddenPage(page);
    final controller = await loaded.future.timeout(const Duration(seconds: 20));
    final result = await controller
        .callAsyncJavaScript(
          functionBody: '''
            if (location.origin !== origin) throw new Error('left ' + origin);
            const response = await fetch(url, {
              method, headers, body: method === 'GET' ? undefined : body,
              credentials: 'include',
            });
            return {status: response.status, body: await response.text()};
          ''',
          arguments: {
            'origin': origin,
            'url': '${request.url}',
            'method': request.method,
            'headers': request.headers,
            'body': request.body ?? '',
          },
        )
        .timeout(const Duration(seconds: 20));
    final value = result?.value;
    if (result?.error != null || value is! Map) {
      throw StateError(result?.error ?? 'no response');
    }
    return (status: (value['status'] as num).toInt(), body: '${value['body']}');
  } finally {
    await page.dispose();
  }
}

/// Retries a request the school turned away as not a browser's through
/// [browserFetch], and once that works sends the rest of this run's
/// requests that way, so a change on the school's side needs no update.
class BrowserFallback extends Interceptor {
  BrowserFallback({BrowserSend? send}) : send = send ?? browserFetch;
  final BrowserSend send;

  /// Set once the school has refused the plain client and the browser got
  /// through; kept for the app's run.
  static bool preferBrowser = false;

  /// Headers the browser sets itself, and must not be told.
  static const _browserOwned = {
    'cookie',
    'origin',
    'referer',
    'user-agent',
    'accept-language',
    'content-length',
  };

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (!preferBrowser) return handler.next(options);
    try {
      final response = await _viaBrowser(options);
      if (response.statusCode! >= 400) {
        return handler.reject(_failure(options, response), true);
      }
      handler.resolve(response, true);
    } catch (error) {
      handler.reject(DioException(requestOptions: options, error: error), true);
    }
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    if (preferBrowser || !schoolRefusedClient(err)) return handler.next(err);
    try {
      final response = await _viaBrowser(err.requestOptions);
      final failure = _failure(err.requestOptions, response);
      if (!schoolRefusedClient(failure)) preferBrowser = true;
      if (response.statusCode! >= 400) return handler.next(failure);
      handler.resolve(response);
    } catch (_) {
      handler.next(err);
    }
  }

  Future<Response<dynamic>> _viaBrowser(RequestOptions options) async {
    final headers = <String, String>{
      for (final e in options.headers.entries)
        if (!_browserOwned.contains(e.key.toLowerCase()) &&
            !e.key.toLowerCase().startsWith('sec-'))
          e.key: '${e.value}',
    };
    final cookies = <String, String>{
      for (final pair in '${options.headers['Cookie'] ?? ''}'.split(';'))
        if (pair.indexOf('=') case final at when at > 0)
          pair.substring(0, at).trim(): pair.substring(at + 1).trim(),
    };
    final data = options.data;
    final answer = await send((
      url: options.uri,
      method: options.method,
      headers: headers,
      cookies: cookies,
      body: data == null
          ? null
          : data is String
          ? data
          : jsonEncode(data),
    ));
    Object? body = answer.body;
    try {
      if (answer.body.isNotEmpty) body = jsonDecode(answer.body);
    } on FormatException {
      // Not JSON; left as text.
    }
    return Response<dynamic>(
      requestOptions: options,
      statusCode: answer.status,
      data: body,
    );
  }

  static DioException _failure(
    RequestOptions options,
    Response<dynamic> response,
  ) => DioException.badResponse(
    statusCode: response.statusCode ?? 0,
    requestOptions: options,
    response: response,
  );
}
