import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:niu_mobile/core/session/campus_session.dart';
import 'package:niu_mobile/core/session/session_coordinator.dart';
import 'package:niu_mobile/core/storage/credential_vault.dart';

/// Holds writes to one key until released.
class _SlowVault implements CredentialVault {
  _SlowVault(this.slowKey);
  final String slowKey;
  final values = <String, String>{};
  final release = Completer<void>();
  final started = Completer<void>();
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async {
    if (key == slowKey) {
      if (!started.isCompleted) started.complete();
      await release.future;
    }
    values[key] = value;
  }

  @override
  Future<void> clear() async => values.clear();
}

void main() {
  test('a write in flight at logout does not outlive it', () async {
    final vault = _SlowVault('mailSession');
    final session = CampusSession(vault: vault, platformCleanup: [])
      ..account = 'b123';
    final epoch = session.coordinator.epoch;
    final write = session.writeForAccount(epoch, 'b123', 'mailSession', 'x');
    await vault.started.future;
    final logout = session.logout();
    await Future<void>.delayed(Duration.zero);
    vault.release.complete();
    await expectLater(write, throwsA(isA<SessionChanged>()));
    await logout;
    expect(vault.values['mailSession'], isNull);
  });

  test('writes are refused once the account changed', () async {
    final session = CampusSession(
      vault: _SlowVault('none'),
      platformCleanup: [],
    )..account = 'b123';
    final epoch = session.coordinator.epoch;
    await session.writeForAccount(epoch, 'b123', 'k', 'v');
    expect(
      () => session.writeForAccount(epoch, 'b999', 'k', 'v'),
      throwsA(isA<SessionChanged>()),
    );
  });
}
