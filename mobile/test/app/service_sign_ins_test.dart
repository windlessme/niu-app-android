import 'package:flutter_test/flutter_test.dart';
import 'package:niu_mobile/app/service_sign_ins.dart';
import 'package:niu_mobile/core/session/credential_fanout.dart';

void main() {
  test('every separately signed-in service gets the password', () {
    registerServiceSignIns();
    expect(
      CredentialFanout.registered,
      containsAll(['moodle', 'events', 'library', 'mail']),
    );
  });
}
