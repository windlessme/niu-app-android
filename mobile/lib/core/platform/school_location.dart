import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import 'app_version.dart';

/// GPS check-in on M 園區 attendance pages. Only that origin may ask, and
/// Android shows its own permission prompt when the app has none yet.
Future<GeolocationPermissionShowPromptResponse> schoolLocationPrompt(
  InAppWebViewController _,
  String origin,
) async {
  final uri = Uri.tryParse(origin);
  var allow = false;
  if (uri != null &&
      uri.scheme == 'https' &&
      uri.host == 'euni.niu.edu.tw' &&
      uri.port == 443) {
    try {
      allow =
          await AppVersion.channel.invokeMethod<bool>('requestLocation') ??
          false;
    } catch (_) {}
  }
  return GeolocationPermissionShowPromptResponse(
    origin: origin,
    allow: allow,
    retain: false,
  );
}
