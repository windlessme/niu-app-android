import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';

import '../core/analytics/app_analytics.dart';
import '../core/analytics/usage_heartbeat.dart';
import '../core/platform/play_update.dart';
import '../core/platform/schedule_gateway.dart';
import '../core/session/cached_schedule.dart';
import '../core/session/campus_session.dart';
import '../features/grades/grade_warnings.dart';
import '../features/moodle/moodle_announcements.dart';
import '../features/notifications/campus_notifications.dart';
import '../features/notifications/push_topics.dart';
import '../features/schedule/course_weeks.dart';
import '../features/schedule/custom_courses.dart';
import '../features/settings/credits_repository.dart';
import '../features/tools/campus_map_store.dart';
import 'deep_links.dart';

/// Work the app starts once and keeps running: session restore, reminders
/// and widgets following the timetable, pushes, update checks, usage pings.
class AppBootstrap {
  AppBootstrap({
    required this.session,
    required this.notifications,
    required this.messenger,
    required this.router,
    required this.credits,
  });
  final CampusSession session;
  final CampusNotifications notifications;
  final GlobalKey<ScaffoldMessengerState> messenger;
  final GoRouter router;
  final ValueNotifier<CreditsRepository?> credits;
  late final _heartbeat = UsageHeartbeatTrigger(session);

  void start() {
    session.registerCleanup(_leaveAccountScreens);
    // Per-account preferences whose screens may never have been opened.
    session.registerCleanup(AnnouncementReads.clear);
    session.registerCleanup(GradeWarningMemory.forgetDismissed);
    session.addListener(_syncNotifications);
    CustomCourseStore.instance.addListener(_customCoursesChanged);
    CourseWeekStore.instance.addListener(_customCoursesChanged);
    _heartbeat.start();
    unawaited(_openCredits());
    CampusMapStore.instance.refresh().ignore();
    session.restore().catchError((Object _) {});
    notifications.saveCalendarWidget().catchError((Object _) {});
    unawaited(_reportWidgets());
    PlayUpdate(messenger).check();
    PushTopics(
      messenger: messenger,
      open: router.push,
      resolve: campusDeepLink,
    ).start();
  }

  void dispose() {
    session.unregisterCleanup(_leaveAccountScreens);
    session.removeListener(_syncNotifications);
    CustomCourseStore.instance.removeListener(_customCoursesChanged);
    CourseWeekStore.instance.removeListener(_customCoursesChanged);
    _heartbeat.dispose();
  }

  /// Logout leaves whatever account screen is open for home.
  Future<void> _leaveAccountScreens() async => router.go('/');

  String? _notifiedAccount;
  CachedSchedule? _notifiedSchedule;

  /// Loading notifies too; one refresh follows once everything is in.
  bool _loadingCourses = false;

  /// Reschedules after sign-in, restore and timetable updates, as on iOS.
  void _syncNotifications() {
    final account = session.hasLocalAccount ? session.account : null;
    final schedule = session.cachedSchedule;
    if (account == _notifiedAccount && identical(schedule, _notifiedSchedule)) {
      return;
    }
    _notifiedAccount = account;
    _notifiedSchedule = schedule;
    // Each account's own custom courses and course weeks, loaded before the timetable is used.
    _loadingCourses = true;
    Future.wait([
      CustomCourseStore.instance.load(account),
      CourseWeekStore.instance.load(account, schedule?.fetchedAt),
    ]).whenComplete(() => _loadingCourses = false).then((_) {
      if (account != null) notifications.refresh().catchError((Object _) {});
    }, onError: (Object _) {});
  }

  /// Widgets and reminders follow custom courses and course weeks too.
  void _customCoursesChanged() {
    if (session.hasLocalAccount && !_loadingCourses) {
      notifications.refresh().catchError((Object _) {});
    }
  }

  Future<void> _openCredits() async {
    try {
      final support = await getApplicationSupportDirectory();
      credits.value = CreditsRepository(
        cacheDirectory: Directory('${support.path}/public_credits'),
      );
    } catch (_) {
      /* Public credits remain available without persistent cache. */
    }
  }

  /// Which home screen widgets are placed, as a user property.
  Future<void> _reportWidgets() async {
    try {
      final kinds = await const ScheduleGateway().widgetsInUse();
      AppAnalytics.instance.userProperty(
        'widgets',
        kinds.isEmpty ? 'none' : kinds.join(','),
      );
    } catch (_) {}
  }
}
