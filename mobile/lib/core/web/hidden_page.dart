import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// Hidden (headless) school pages: the app signs in, reads or submits there
/// without showing them. Every one uses these settings and helpers so the
/// hardening stays the same everywhere.

/// Shared cookies and scripts; no file or content access, no pop-ups. With
/// [checkNavigation], every navigation goes through [allowOnly].
InAppWebViewSettings hiddenPageSettings({bool checkNavigation = true}) =>
    InAppWebViewSettings(
      incognito: false,
      sharedCookiesEnabled: true,
      javaScriptEnabled: true,
      useShouldOverrideUrlLoading: checkNavigation,
      allowFileAccess: false,
      allowContentAccess: false,
      supportMultipleWindows: false,
    );

/// A navigation check that lets through only addresses [allowed] accepts;
/// [onBlocked] hears about any other.
Future<NavigationActionPolicy?> Function(
  InAppWebViewController controller,
  NavigationAction action,
)
allowOnly(
  bool Function(Uri uri) allowed, {
  void Function(Uri? uri)? onBlocked,
}) => (_, action) async {
  final uri = Uri.tryParse('${action.request.url ?? ''}');
  if (uri != null && allowed(uri)) return NavigationActionPolicy.ALLOW;
  onBlocked?.call(uri);
  return NavigationActionPolicy.CANCEL;
};

/// How long a hidden page may take to start before it counts as failed.
const hiddenPageStart = Duration(seconds: 5);

/// Starts [page]; throws if it has not started within [hiddenPageStart].
Future<void> startHiddenPage(HeadlessInAppWebView page) =>
    page.run().timeout(hiddenPageStart);
