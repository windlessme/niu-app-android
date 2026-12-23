import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../core/session/campus_session.dart';
import '../features/moodle/course_matcher.dart';
import '../features/moodle/course_presentation.dart';
import '../features/moodle/moodle_course_screen.dart';
import '../features/moodle/moodle_links.dart';
import '../features/moodle/moodle_login_service.dart';
import '../features/moodle/moodle_repository.dart';

/// The app's one M 園區 sign-in, shared by the M 園區 tab, 點名 and the
/// timetable's course links. Listeners rebuild when it signs in or out.
class MoodleHub extends ChangeNotifier {
  MoodleHub(this.session, {MoodleLoginService Function()? login})
    : _login = login ?? (() => MoodleLoginService(session));
  final CampusSession session;
  final MoodleLoginService Function() _login;

  MoodleRepository? get repository => _repository;
  MoodleRepository? _repository;

  Future<List<CoursePresentation>>? _courses;
  MoodleRepository? _coursesOwner;
  bool _opening = false;

  void signedIn(MoodleRepository repository) {
    _repository = repository;
    notifyListeners();
  }

  /// The saved M 園區 sign-in, without asking for a password.
  Future<MoodleRepository?> restore() async {
    if (_repository != null || !session.hasLocalAccount) return _repository;
    final repository = await _login().restore();
    if (repository != null) signedIn(repository);
    return repository;
  }

  /// Logout: forget the sign-in and anything loaded with it. The app
  /// registers this after leaving the account's screens.
  Future<void> clear() async {
    await _repository?.invalidate();
    _repository = null;
    _courses = null;
    _coursesOwner = null;
    notifyListeners();
  }

  /// Timetable entry → its M 園區 course. Falls back to the M 園區 tab when
  /// there is no M 園區 login or no matching course.
  Future<void> openCourse(GoRouter router, String name) async {
    if (_opening) return;
    _opening = true;
    try {
      MoodleRepository? repository;
      try {
        repository = await restore();
      } catch (_) {}
      if (repository == null) {
        router.go('/moodle');
        return;
      }
      if (!identical(_coursesOwner, repository)) {
        _coursesOwner = repository;
        _courses = null;
      }
      final load = _courses ??= repository.courses().then(
        (list) => list.map(CoursePresentation.new).toList(),
      );
      List<CoursePresentation> courses;
      try {
        courses = await load;
      } catch (_) {
        _courses = null;
        router.go('/moodle');
        return;
      }
      final match = matchMoodleCourse(courses, name);
      final context = router.routerDelegate.navigatorKey.currentContext;
      if (match == null || context == null || !context.mounted) {
        router.go('/moodle');
        return;
      }
      pushMoodle(
        context,
        MoodleCourseScreen(repository: repository, course: match.source),
      );
    } finally {
      _opening = false;
    }
  }
}
