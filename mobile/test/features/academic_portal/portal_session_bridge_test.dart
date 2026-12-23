import 'package:flutter_test/flutter_test.dart';
import 'package:niu_mobile/core/session/campus_session.dart';
import 'package:niu_mobile/features/academic_portal/portal_session_bridge.dart';
import '../../support/fakes.dart';

void main() {
  final acade = Uri.parse(
    'https://acade.niu.edu.tw/NIU/Application/GRD/GRD30/GRD3060_.aspx',
  );

  test('no academic session to reuse before a protected page was read', () {
    final session = CampusSession(vault: MemoryVault(), platformCleanup: []);
    final bridge = PortalSessionBridge(session);
    expect(bridge.canReuse(bridge: true, target: acade), isFalse);
    expect(bridge.canReuse(bridge: false, target: acade), isFalse);
    session.dispose();
  });

  test('a site outside the bridge opens at its own address', () async {
    final session = CampusSession(vault: MemoryVault(), platformCleanup: []);
    final target = Uri.parse('https://ccsys.niu.edu.tw/MvcTeam/Act');
    expect(
      await PortalSessionBridge(
        session,
      ).entry(bridge: false, reuse: false, target: target),
      target,
    );
    session.dispose();
  });

  test('without a remembered password nothing signs in again', () async {
    final session = CampusSession(vault: MemoryVault(), platformCleanup: [])
      ..account = 'b123';
    var called = false;
    final ok = await PortalSessionBridge(session).signInAgain((
      _,
      _,
      _,
      _,
    ) async {
      called = true;
      return true;
    }, 0);
    expect(ok, isFalse);
    expect(called, isFalse);
    session.dispose();
  });
}
