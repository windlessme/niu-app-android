import 'package:flutter_test/flutter_test.dart';
import 'package:niu_mobile/app/moodle_hub.dart';
import 'package:niu_mobile/core/session/campus_session.dart';
import '../support/fakes.dart';

void main() {
  test('no M 園區 sign-in without a local account; clear notifies', () async {
    final session = CampusSession(vault: MemoryVault(), platformCleanup: []);
    final hub = MoodleHub(session);
    expect(await hub.restore(), isNull);
    var notified = 0;
    hub.addListener(() => notified++);
    await hub.clear();
    expect(hub.repository, isNull);
    expect(notified, 1);
    hub.dispose();
    session.dispose();
  });
}
