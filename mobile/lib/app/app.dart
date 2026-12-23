import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';

import '../core/session/campus_session.dart';
import '../features/academic_calendar/calendar_providers.dart';
import '../features/events/events_demo.dart';
import '../features/notifications/campus_notifications.dart';
import '../features/settings/credits_repository.dart';
import '../shared/niu_theme.dart';
import 'app_bootstrap.dart';
import 'app_router.dart';
import 'appearance_controller.dart';
import 'moodle_hub.dart';

class NiuApp extends StatefulWidget {
  const NiuApp({super.key, this.session});

  /// Test seam; the app's one session by default.
  final CampusSession? session;
  @override
  State<NiuApp> createState() => _NiuAppState();
}

/// Puts the app together; each part lives in its own file.
class _NiuAppState extends State<NiuApp> {
  late final session = widget.session ?? CampusSession.instance;
  final messenger = GlobalKey<ScaffoldMessengerState>();
  final appearance = AppearanceController();
  final credits = ValueNotifier<CreditsRepository?>(null);
  late final moodle = MoodleHub(session);
  late final notifications = CampusNotifications(
    session: session,
    moodle: moodle.restore,
    calendar: AppCalendarRepository(),
    events: () => eventActionsFor(session).registrations(),
  );
  late final routes = AppRouter(
    session: session,
    moodle: moodle,
    appearance: appearance,
    credits: credits,
    notifications: notifications,
  );
  late final GoRouter router = routes.router;
  late final bootstrap = AppBootstrap(
    session: session,
    notifications: notifications,
    messenger: messenger,
    router: router,
    credits: credits,
  );

  @override
  void initState() {
    super.initState();
    bootstrap.start();
    // After bootstrap's: logout leaves M 園區 screens before clearing them.
    session.registerCleanup(moodle.clear);
    appearance.load();
  }

  @override
  void dispose() {
    bootstrap.dispose();
    session.unregisterCleanup(moodle.clear);
    moodle.dispose();
    router.dispose();
    appearance.dispose();
    credits.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ThemeMode>(
    valueListenable: appearance,
    builder: (context, mode, _) => MaterialApp.router(
      title: 'NIU-Life',
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: messenger,
      locale: const Locale('zh', 'TW'),
      supportedLocales: const [Locale('zh', 'TW')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: NiuTheme.light,
      darkTheme: NiuTheme.dark,
      themeMode: mode,
      themeAnimationDuration:
          MediaQuery.maybeOf(context)?.disableAnimations == true
          ? Duration.zero
          : const Duration(milliseconds: 200),
      builder: (context, child) {
        final brightness = Theme.of(context).brightness;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: NiuTheme.overlay(
            brightness,
            Colors.transparent,
          ).copyWith(systemNavigationBarContrastEnforced: false),
          child: child ?? const SizedBox.shrink(),
        );
      },
      routerConfig: router,
    ),
  );
}
