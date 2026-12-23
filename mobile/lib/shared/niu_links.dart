import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// Opens a public https link in the system browser; other schemes are ignored.
Future<void> openPublicUrl(BuildContext context, Uri url) async {
  if (url.scheme != 'https' || url.host.isEmpty || url.userInfo.isNotEmpty) {
    return;
  }
  try {
    await InAppBrowser.openWithSystemBrowser(url: WebUri.uri(url));
  } catch (_) {
    if (context.mounted) showNiuMessage(context, '無法開啟連結');
  }
}

/// One-line transient feedback.
void showNiuMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Confirmation dialog; returns true only on explicit approval.
///
/// [scrollable] lets a long [message] (terms, a form summary) scroll.
Future<bool> confirmNiuAction(
  BuildContext context, {
  required String title,
  String? message,
  required String confirmLabel,
  String cancelLabel = '取消',
  bool destructive = false,
  bool scrollable = false,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: message == null
            ? null
            : scrollable
            ? SingleChildScrollView(child: Text(message))
            : Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(cancelLabel),
          ),
          FilledButton(
            style: destructive
                ? FilledButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.error,
                    foregroundColor: Theme.of(context).colorScheme.onError,
                  )
                : null,
            onPressed: () => Navigator.pop(context, true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    ) ??
    false;
