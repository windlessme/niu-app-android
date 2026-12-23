import 'campus_session.dart';

/// Signs one service in with the school password, once SSO has verified it.
typedef ServiceSignIn =
    Future<void> Function(
      CampusSession session,
      String account,
      String password,
      int epoch,
    );

/// The services (M 園區, 活動報名, library, mail) that keep their own sign-in
/// and are handed the password right after a verified school login.
///
/// The app registers them at start-up, so the login screen does not depend
/// on every feature that wants the password. Each runs in parallel, and a
/// failure stays with its service: the school login itself never fails.
abstract final class CredentialFanout {
  static final _services = <String, ServiceSignIn>{};

  static void register(String name, ServiceSignIn signIn) =>
      _services[name] = signIn;

  static Iterable<String> get registered => _services.keys;

  static Future<void> distribute(
    CampusSession session,
    String account,
    String password,
    int epoch,
  ) => Future.wait<void>([
    for (final signIn in _services.values)
      () async {
        try {
          await signIn(session, account, password, epoch);
        } catch (_) {}
      }(),
  ]);
}
