import 'package:dio/dio.dart';

/// How long a kind of request may take. Every HTTP client in the app picks
/// one of these instead of its own numbers, so timeouts stay consistent.
enum HttpProfile {
  /// JSON APIs (SSO, Moodle web services).
  api(connect: 20, receive: 30, send: 20),

  /// School web pages and forms (postal, library, mail, ep).
  page(connect: 15, receive: 30),

  /// Files such as certificate and scholarship PDFs.
  download(connect: 20, receive: 60),

  /// Pages that may carry an attachment upload (NUMail).
  upload(connect: 15, receive: 40, send: 120),

  /// Public JSON from GitHub or the app's own data site.
  public(connect: 12, receive: 15),

  /// Fire-and-forget pings that must never hold anything up.
  beacon(connect: 4, receive: 4, send: 4);

  const HttpProfile({required this.connect, required this.receive, this.send});
  final int connect;
  final int receive;
  final int? send;
}

/// The one way to make a [Dio]. No cookies, credentials or retries are
/// added: each caller owns its session explicitly.
///
/// [anyStatus] hands every HTTP status to the caller instead of throwing,
/// for clients that read the school's error pages themselves.
Dio niuHttp(
  HttpProfile profile, {
  String? baseUrl,
  ResponseType? responseType,
  bool followRedirects = false,
  bool anyStatus = false,
  Map<String, Object?>? headers,
}) => Dio(
  BaseOptions(
    baseUrl: baseUrl ?? '',
    connectTimeout: Duration(seconds: profile.connect),
    receiveTimeout: Duration(seconds: profile.receive),
    sendTimeout: profile.send == null ? null : Duration(seconds: profile.send!),
    followRedirects: followRedirects,
    validateStatus: anyStatus ? (_) => true : null,
    responseType: responseType,
    headers: headers,
  ),
);
