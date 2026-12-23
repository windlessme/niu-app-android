import '../core/session/credential_fanout.dart';
import '../features/events/event_login_service.dart';
import '../features/library/library_space_session.dart';
import '../features/mail/mail_session.dart';
import '../features/moodle/moodle_login_service.dart';

/// Services handed the school password after a verified login.
void registerServiceSignIns() {
  CredentialFanout.register(
    'moodle',
    (session, account, password, epoch) => MoodleLoginService(
      session,
    ).establish(account: account, password: password, epoch: epoch),
  );
  CredentialFanout.register(
    'events',
    (session, account, password, epoch) =>
        EventLoginService().establish(account, password, session, epoch),
  );
  CredentialFanout.register(
    'library',
    (session, account, password, _) =>
        LibrarySpaceSession.establishQuietly(session, account, password),
  );
  CredentialFanout.register(
    'mail',
    (session, account, password, _) =>
        MailSession.establishQuietly(session, account, password),
  );
}
