import '../../core/session/campus_session.dart';
import '../../core/web/portal_policy.dart';
import '../authentication/remember_school_login.dart';
import '../authentication/school_reauthorization.dart';

/// How a school page is reached, apart from the screen that shows it: the
/// SSO bridge into acade, reusing an academic session already open, and
/// signing a site with its own login in again. No widget state here, so
/// each rule can be tested alone.
class PortalSessionBridge {
  const PortalSessionBridge(this.session);
  final CampusSession session;

  /// Whether [target] can open straight away on the academic session a
  /// protected page already read in this login.
  bool canReuse({
    required bool bridge,
    Uri? target,
    bool customEntry = false,
  }) =>
      bridge &&
      !customEntry &&
      target?.host == 'acade.niu.edu.tw' &&
      PortalPolicy.academic.allows(target!) &&
      session.hasAcademicSession;

  /// The first address to load. Through the bridge that is a one-time
  /// GUID link, unless [reuse]; other sites start at [target]. Restores an
  /// expired SSO login first when the password is remembered.
  Future<Uri> entry({
    required bool bridge,
    required bool reuse,
    Uri? target,
    Future<Uri> Function(CampusSession session)? entryBuilder,
  }) async {
    if (bridge && !session.isSignedIn && session.hasLocalAccount) {
      await SchoolReauthorization.restore(session);
    }
    if (entryBuilder != null) return entryBuilder(session);
    if (!bridge) return target!;
    return reuse ? target! : await session.academicEntry();
  }

  /// A site with its own login asked to sign in: try once with the
  /// remembered school password (restoring SSO first if needed).
  Future<bool> signInAgain(
    Future<bool> Function(
      CampusSession session,
      String account,
      String password,
      int epoch,
    )
    signIn,
    int epoch,
  ) async {
    final credentials = await RememberSchoolLogin.forSession(session).restore();
    if (credentials == null) return false;
    if (!session.isSignedIn && !await SchoolReauthorization.restore(session)) {
      return false;
    }
    return signIn(session, credentials.account, credentials.password, epoch);
  }
}
