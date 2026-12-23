import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/analytics/app_analytics.dart';

/// Pushes sent to everyone by FCM topic, never to one account: the phone
/// subscribes to a topic and Firebase keeps its push token, nothing else.
/// Sent by .github/workflows/push.yml from app-content/announcements.json.
class PushTopics {
  PushTopics({
    required this.messenger,
    required this.open,
    required this.resolve,
  });
  final GlobalKey<ScaffoldMessengerState> messenger;

  /// The app's deep-link whitelist: an app location for a known link, else
  /// null. Passed in so this feature does not depend on the app layer.
  final String? Function(Uri link) resolve;

  /// Goes to an app location such as `/announcements`.
  final void Function(String location) open;

  static const announcements = 'announcements';
  static const preferenceKey = 'push.announcements';

  /// On unless turned off in 通知設定.
  static Future<bool> enabled() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(preferenceKey) ?? true;
    } catch (_) {
      return true;
    }
  }

  static Future<void> setEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(preferenceKey, value);
    if (AppAnalytics.instance.firebaseAvailable) await _apply(value);
  }

  static Future<void> _apply(bool on) => on
      ? FirebaseMessaging.instance.subscribeToTopic(announcements)
      : FirebaseMessaging.instance.unsubscribeFromTopic(announcements);

  /// Where a push opens: its link when the app knows it, else the notices.
  String destination(Map<String, dynamic> data) =>
      pushDestination(data, resolve);

  static String pushDestination(
    Map<String, dynamic> data,
    String? Function(Uri link) resolve,
  ) {
    final link = Uri.tryParse('${data['link'] ?? ''}');
    return (link == null ? null : resolve(link)) ?? '/announcements';
  }

  /// Every launch: the subscription is applied again, so one that failed
  /// offline takes the next time.
  Future<void> start() async {
    if (!await AppAnalytics.instance.firebaseReady) return;
    try {
      FirebaseMessaging.onMessageOpenedApp.listen(
        (m) => open(destination(m.data)),
      );
      FirebaseMessaging.onMessage.listen(_foreground);
      final initial = await FirebaseMessaging.instance.getInitialMessage();
      if (initial != null) open(destination(initial.data));
      await _apply(await enabled());
    } catch (_) {
      /* Offline or Play services missing; tried again next launch. */
    }
  }

  /// Android shows nothing for a push while the app is open.
  void _foreground(RemoteMessage message) {
    final title = message.notification?.title;
    if (title == null) return;
    messenger.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(title),
          action: SnackBarAction(
            label: '查看',
            onPressed: () => open(destination(message.data)),
          ),
        ),
      );
  }
}
