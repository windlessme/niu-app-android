import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:niu_mobile/core/session/campus_session.dart';
import 'package:niu_mobile/features/academic_portal/portal_controller.dart';
import '../../support/fakes.dart';

/// Answers the controller's scripts in order of what they ask for.
class _School implements PortalWeb {
  Object? navigation = 'ready';
  Object? value;
  final opened = <(Uri, Uri?)>[];
  @override
  Future<Object?> run(String script) async {
    if (script == 'navigate') return navigation;
    if (script.contains('EXTRACT')) {
      return value == null
          ? null
          : jsonEncode({'signature': 'doc', 'value': jsonEncode(value)});
    }
    return 'doc';
  }

  @override
  Future<void> open(Uri uri, {Uri? referer}) async =>
      opened.add((uri, referer));
  @override
  Future<void> stop() async {}
}

void main() {
  final target = Uri.parse('https://ccsys.niu.edu.tw/MvcTeam/Act');
  late CampusSession session;
  late List<String> reports;
  setUp(() {
    session = CampusSession(vault: MemoryVault(), platformCleanup: [])
      ..account = 'b123';
    reports = [];
  });
  tearDown(() => session.dispose());

  Future<PortalController> started(
    _School school, {
    Future<bool> Function(CampusSession, String, String, int)? signInAgain,
  }) async {
    final portal = PortalController(
      session: session,
      report: (_, reason) => reports.add(reason),
      page: () => PortalPage(
        title: '活動報名',
        target: target,
        bridge: false,
        navigationScript: 'navigate',
        extractScript: 'EXTRACT',
        signInAgain: signInAgain,
      ),
    );
    addTearDown(portal.dispose);
    await portal.start();
    expect(portal.entry, target);
    portal.attach(school, portal.generation);
    return portal;
  }

  test('reads the page once it is ready', () async {
    final school = _School();
    final portal = await started(school);
    await portal.poll();
    expect(portal.snapshot, isNull);
    expect(portal.loading, isTrue);
    school.value = {'rows': 2};
    await portal.poll();
    expect(portal.snapshot, {'rows': 2});
    expect(portal.loading, isFalse);
  });

  test('follows a frame only inside the school and asks once', () async {
    final next = Uri.parse('https://ccsys.niu.edu.tw/MvcTeam/Act/ApplyMe');
    final school = _School()..navigation = '$next';
    final portal = await started(school);
    await portal.poll();
    await portal.poll();
    expect(school.opened, [(next, null)]);
    school.navigation = 'https://evil.test/';
    await portal.poll();
    expect(school.opened, hasLength(1));
  });

  test('shows the school page when it wants the student', () async {
    final school = _School()..navigation = 'interaction-required';
    final portal = await started(school);
    await portal.poll();
    expect(portal.interactionRequired, isTrue);
    expect(portal.schoolPage, isTrue);
    expect(reports, ['interaction_required']);
    // Done there: reading goes on by itself.
    school
      ..navigation = 'ready'
      ..value = {'ok': true};
    await portal.poll();
    expect(portal.schoolPage, isFalse);
    expect(portal.snapshot, {'ok': true});
  });

  test(
    'without a remembered password an expired site asks to sign in',
    () async {
      final school = _School()..navigation = 'login-required';
      final portal = await started(
        school,
        signInAgain: (_, _, _, _) async => fail('no password to use'),
      );
      await portal.poll();
      expect(portal.eventLoginRequired, isTrue);
      expect(reports, ['login_required']);
    },
  );

  test(
    'stops in the background, and events of an old view are ignored',
    () async {
      final school = _School()..value = {'ok': true};
      final portal = await started(school);
      portal.setForeground(false);
      await portal.poll();
      expect(portal.snapshot, isNull);
      portal.loadFailed(_School());
      expect(portal.error, isNull);
      portal.loadFailed(school);
      expect(portal.error, isNotNull);
      expect(reports, ['network']);
    },
  );

  test('logging out drops what was read', () async {
    final school = _School()..value = {'ok': true};
    final portal = await started(school);
    await portal.poll();
    await session.logout();
    expect(portal.snapshot, isNull);
    expect(portal.error, contains('登出'));
  });
}
