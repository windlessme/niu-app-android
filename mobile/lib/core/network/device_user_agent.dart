import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// This phone's own Chrome user agent, like iOS's `DeviceUserAgent`: built
/// from the system WebView's, so it carries the phone's Android, model and
/// Chrome versions rather than one string every install shares. School
/// servers refuse agents they do not take for a browser.
class DeviceUserAgent {
  const DeviceUserAgent._();

  static Future<String>? _current;

  /// Read once; callers before it finishes wait for it.
  static Future<String> get current => _current ??= _load();

  /// Start reading at launch, before the first school request.
  static void load() => current;

  static Future<String> _load() async {
    try {
      final webView = await InAppWebViewController.getDefaultUserAgent()
          .timeout(const Duration(seconds: 3));
      final agent = chrome(webView);
      if (agent.contains('Chrome/')) return agent;
    } catch (_) {}
    return fallback;
  }

  /// What Chrome adds to a page's own fetch of its API, as iOS sends them.
  /// Since 2026-12-21 the SSO API answers 403 UNSUPPORTED_BROWSER without
  /// the Sec-Fetch headers, whatever the agent.
  static const sameOriginFetch = {
    'Accept': 'application/json, text/plain, */*',
    'Accept-Language': 'zh-TW,zh;q=0.9,en;q=0.8',
    'Sec-Fetch-Dest': 'empty',
    'Sec-Fetch-Mode': 'cors',
    'Sec-Fetch-Site': 'same-origin',
  };

  /// Only when the WebView cannot be asked, such as in tests.
  static const fallback =
      'Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/138.0.0.0 Mobile Safari/537.36';

  /// The WebView's agent as Chrome itself sends it: without the build id,
  /// the `wv` marker and `Version/4.0`.
  static String chrome(String webView) => webView
      .replaceAll(RegExp(r' Build/[^;)]*'), '')
      .replaceAll('; wv)', ')')
      .replaceAll(RegExp(r'Version/[\d.]+ '), '')
      .trim();
}
