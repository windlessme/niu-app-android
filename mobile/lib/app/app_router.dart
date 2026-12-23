import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/analytics/app_analytics.dart';
import '../core/demo/demo_account.dart';
import '../core/session/campus_session.dart';
import '../features/academic_calendar/calendar_screen.dart';
import '../features/announcements/announcement_board.dart';
import '../features/announcements/announcements_screen.dart';
import '../features/authentication/login_screen.dart';
import '../features/authentication/remember_school_login.dart';
import '../features/course_planner/planner_data.dart';
import '../features/course_planner/planner_screen.dart';
import '../features/events/events_screen.dart';
import '../features/grades/grade_warnings.dart';
import '../features/grades/grades_models.dart';
import '../features/grades/grades_screen.dart';
import '../features/graduation/graduation_screen.dart';
import '../features/home/home_screen.dart';
import '../features/home/today_courses.dart';
import '../features/leave/leave_screen.dart';
import '../features/library/catalog_screen.dart';
import '../features/library/library_screen.dart';
import '../features/library/library_space_screen.dart';
import '../features/lunch/lunch_picker_screen.dart';
import '../features/mail/mail_screen.dart';
import '../features/moodle/attendance/attendance_entry.dart';
import '../features/moodle/moodle_screen.dart';
import '../features/notifications/campus_notifications.dart';
import '../features/parking/parking_screen.dart';
import '../features/postal/postal_screen.dart';
import '../features/questionnaires/questionnaire_screen.dart';
import '../features/registration/registration_screen.dart';
import '../features/schedule/custom_courses.dart';
import '../features/schedule/schedule_screen.dart';
import '../features/schedule_exchange/schedule_exchange_screen.dart';
import '../features/scholarships/scholarship_screen.dart';
import '../features/settings/credits_repository.dart';
import '../features/settings/settings_screen.dart';
import '../features/tools/building_map_screen.dart';
import '../features/tools/campus_map_screen.dart';
import '../features/tools/tools_screen.dart';
import '../features/whats_new/whats_new.dart';
import 'appearance_controller.dart';
import 'auth_gate.dart';
import 'campus_shell.dart';
import 'deep_links.dart';
import 'moodle_hub.dart';

/// Every screen reachable by path, and what each is given. Deep links and
/// pushes may open only the routes [campusDeepLink] lets through.
class AppRouter {
  AppRouter({
    required this.session,
    required this.moodle,
    required this.appearance,
    required this.credits,
    required this.notifications,
  });
  final CampusSession session;
  final MoodleHub moodle;
  final AppearanceController appearance;
  final ValueNotifier<CreditsRepository?> credits;
  final CampusNotifications notifications;

  late final GoRouter router = GoRouter(
    observers: [libraryRouteObserver, AnalyticsRouteObserver()],
    redirect: (_, state) => campusDeepLink(state.uri),
    routes: [
      CampusShell.route([
        StatefulShellBranch(
          preload: true,
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) => ListenableBuilder(
                listenable: Listenable.merge([
                  session,
                  CustomCourseStore.instance,
                ]),
                builder: (_, _) => WhatsNewPrompt(
                  child: CampusHomeScreen(
                    name: session.hasLocalAccount ? session.displayName : null,
                    department: session.profile['facultyName']?.toString(),
                    courses: _todayCourses(),
                    onRefresh: session.retryRestore,
                    offline: session.isOffline,
                    ssoNeedsReauthentication: session.ssoNeedsReauthentication,
                    hasSchedule: session.cachedSchedule != null,
                    onOpenCourse: _openCourse,
                    demo: session.isDemo,
                    reminders: storeScreenshots
                        ? null
                        : const GradeWarningReminder(),
                    announcements: storeScreenshots
                        ? null
                        : const AnnouncementBoard(),
                  ),
                ),
              ),
            ),
          ],
        ),
        StatefulShellBranch(
          preload: true,
          routes: [
            GoRoute(
              path: '/schedule',
              builder: (_, _) => AuthGate(
                title: '課表',
                allowLocalAccount: true,
                child: ScheduleScreen(onOpenCourse: _openCourse),
              ),
            ),
          ],
        ),
        StatefulShellBranch(
          preload: true,
          routes: [
            GoRoute(
              path: '/moodle',
              builder: (_, _) => AuthGate(
                title: 'M 園區',
                allowLocalAccount: true,
                child: ListenableBuilder(
                  listenable: session,
                  builder: (_, _) => _moodleScreen(),
                ),
              ),
            ),
          ],
        ),
      ]),
      GoRoute(
        path: '/login',
        builder: (context, _) => LoginScreen(
          onSignedIn: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/');
            }
          },
        ),
      ),
      GoRoute(path: '/calendar', builder: (_, _) => const CalendarScreen()),
      GoRoute(path: '/postal', builder: (_, _) => const PostalScreen()),
      GoRoute(
        path: '/schedule-exchange',
        builder: (_, _) => const AuthGate(
          title: '課表交換',
          allowLocalAccount: true,
          child: ScheduleExchangeScreen(),
        ),
      ),
      GoRoute(path: '/tools', builder: (_, _) => const ToolsScreen()),
      GoRoute(
        path: '/tools/lunch',
        builder: (_, _) => const LunchPickerScreen(),
      ),
      GoRoute(
        path: '/tools/campus-map',
        builder: (_, _) => const CampusMapScreen(),
      ),
      GoRoute(
        path: '/tools/campus-map/:building',
        builder: (_, state) => BuildingMapScreen(
          buildingId: state.pathParameters['building']!,
          room: state.uri.queryParameters['room'],
        ),
      ),
      GoRoute(
        path: '/leave',
        builder: (_, _) => const AuthGate(
          title: '請假',
          allowLocalAccount: true,
          child: LeaveScreen(),
        ),
      ),
      GoRoute(
        path: '/registration',
        builder: (_, _) =>
            const AuthGate(title: '在學證明', child: RegistrationScreen()),
      ),
      GoRoute(
        path: '/scholarships',
        builder: (_, _) =>
            const AuthGate(title: '獎助學金', child: ScholarshipScreen()),
      ),
      GoRoute(
        path: '/announcements',
        builder: (_, _) => const AnnouncementsScreen(),
      ),
      GoRoute(
        path: '/parking',
        builder: (_, _) =>
            const AuthGate(title: '停車位申請', child: ParkingScreen()),
      ),
      GoRoute(
        path: '/course-planner',
        builder: (_, state) => CoursePlannerScreen(
          incoming: parsePlannerLink(
            Uri(path: '/plan', queryParameters: state.uri.queryParameters),
          ),
        ),
      ),
      GoRoute(
        path: '/questionnaires',
        builder: (_, _) =>
            const AuthGate(title: '教學評量', child: QuestionnaireScreen()),
      ),
      GoRoute(
        path: '/grades',
        builder: (_, state) => AuthGate(
          title: '成績',
          child: GradesScreen(
            initialMode: state.uri.queryParameters['tab'] == 'midterm'
                ? GradeMode.midterm
                : GradeMode.finalTerm,
          ),
        ),
      ),
      GoRoute(
        path: '/graduation',
        builder: (_, _) => const AuthGate(
          title: '畢業門檻',
          allowLocalAccount: true,
          child: GraduationScreen(),
        ),
      ),
      GoRoute(
        path: '/events',
        builder: (_, _) => AuthGate(
          title: '活動報名',
          allowLocalAccount: true,
          child: EventsScreen(
            onRegistrations: (list) =>
                unawaited(notifications.refreshEvents(list).catchError((_) {})),
          ),
        ),
      ),
      GoRoute(
        path: '/library',
        builder: (_, _) => AuthGate(
          title: '圖書館',
          allowLocalAccount: true,
          child: ListenableBuilder(
            listenable: session,
            builder: (_, _) => LibraryScreen(account: session.account ?? ''),
          ),
        ),
      ),
      GoRoute(
        path: '/mail',
        builder: (_, _) => const AuthGate(
          title: '校園信箱',
          allowLocalAccount: true,
          child: MailScreen(),
        ),
      ),
      GoRoute(
        path: '/library/catalog',
        builder: (_, _) => const CatalogScreen(),
      ),
      GoRoute(
        path: '/library/spaces',
        builder: (_, _) => const AuthGate(
          title: '設備預約',
          allowLocalAccount: true,
          child: LibrarySpaceScreen(),
        ),
      ),
      GoRoute(
        path: '/attendance',
        builder: (_, _) => AuthGate(
          title: '點名',
          allowLocalAccount: true,
          child: AttendanceEntry(
            restore: moodle.restore,
            signIn: (_) => ListenableBuilder(
              listenable: moodle,
              builder: (_, _) => _moodleScreen(forAttendance: true),
            ),
          ),
        ),
      ),
      GoRoute(
        path: '/settings',
        builder: (_, _) => ListenableBuilder(
          listenable: session,
          builder: (_, _) => ListenableBuilder(
            listenable: Listenable.merge([appearance, credits]),
            builder: (_, _) => SettingsScreen(
              name: session.hasLocalAccount ? session.displayName : null,
              username: session.hasLocalAccount ? session.account : null,
              offline: session.isOffline,
              ssoNeedsReauthentication: session.ssoNeedsReauthentication,
              onReconnect: session.hasLocalAccount
                  ? () => router.push('/login')
                  : null,
              department: session.profile['facultyName']?.toString(),
              grade: session.profile['grade']?.toString(),
              themeMode: appearance.value,
              creditsRepository: credits.value,
              notifications: notifications,
              onThemeModeChanged: appearance.set,
              onForgetSchoolLogin: RememberSchoolLogin.forSession(
                session,
              ).forget,
              onLogout: session.account != null || session.cleanupPending
                  ? session.logout
                  : null,
              onRefreshProfile: session.hasLocalAccount
                  ? () async {
                      await session.retryRestore();
                      if (!session.isSignedIn) {
                        throw StateError('校務連線尚未恢復');
                      }
                    }
                  : null,
            ),
          ),
        ),
      ),
    ],
  );

  Widget _moodleScreen({bool forAttendance = false}) => MoodleScreen(
    account: session.account,
    repository: moodle.repository,
    onAuthenticated: (value) {
      moodle.signedIn(value);
      if (forAttendance) router.pushReplacement('/attendance');
    },
  );

  Future<void> _openCourse(String name) => moodle.openCourse(router, name);

  List<HomeCourse> _todayCourses() => todayCourses(
    session.cachedSchedule,
    now: DateTime.now(),
    custom: CustomCourseStore.instance.coursesFor(session.account),
  );
}
