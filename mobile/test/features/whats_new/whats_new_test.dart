import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:niu_mobile/features/whats_new/whats_new.dart';
import 'package:niu_mobile/shared/shared.dart';
import 'package:shared_preferences/shared_preferences.dart';

const catalog = [
  ReleaseNotes('1.6.0', [
    ReleaseNote(Icons.star_rounded, NiuHue.blue, '新功能', '第二版'),
  ]),
  ReleaseNotes('1.5.6', [
    ReleaseNote(Icons.qr_code_2_rounded, NiuHue.purple, '修正', '第一版'),
  ]),
];

void main() {
  Future<List<String>> load(String version, Map<String, Object> saved) async {
    SharedPreferences.setMockInitialValues(saved);
    WhatsNew.pending.value = const [];
    await WhatsNew.load(installed: Future.value(version), catalog: catalog);
    return [for (final n in WhatsNew.pending.value) n.version];
  }

  Future<String?> lastSeen() async =>
      (await SharedPreferences.getInstance()).getString(WhatsNew.lastSeenKey);

  test('a fresh install is not prompted and remembers its version', () async {
    expect(await load('1.6.0', {}), isEmpty);
    expect(await lastSeen(), '1.6.0');
  });

  test(
    'an update from before the record shows the latest notes only',
    () async {
      expect(await load('1.5.7', {'home.isNameMasked': false}), ['1.5.6']);
      expect(await load('1.6.0', {'home.isNameMasked': false}), ['1.6.0']);
      expect(await lastSeen(), isNull);
      await WhatsNew.markSeen();
      expect(WhatsNew.pending.value, isEmpty);
      expect(await lastSeen(), '1.6.0');
    },
  );

  test('every unseen version up to the installed one, newest first', () async {
    expect(await load('1.6.0', {WhatsNew.lastSeenKey: '1.5.5'}), [
      '1.6.0',
      '1.5.6',
    ]);
    expect(await load('1.5.6', {WhatsNew.lastSeenKey: '1.5.5'}), ['1.5.6']);
    expect(await load('1.6.0', {WhatsNew.lastSeenKey: '1.6.0'}), isEmpty);
  });

  test('an older build never moves the record back', () async {
    expect(await load('1.5.6', {WhatsNew.lastSeenKey: '1.6.0'}), isEmpty);
    expect(await lastSeen(), '1.6.0');
  });

  test('the version being built has notes', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final version = RegExp(
      r'^version: ([\d.]+)\+',
      multiLine: true,
    ).firstMatch(pubspec)!.group(1);
    expect(ReleaseNotes.catalog.first.version, version);
  });

  test('versions compare by number', () {
    expect(WhatsNew.isNewer('1.10.0', '1.9.2'), true);
    expect(WhatsNew.isNewer('1.5', '1.5.0'), false);
    expect(WhatsNew.isNewer('1.5.6', '1.5.6'), false);
  });

  testWidgets('home shows the notes once and 開始使用 marks them seen', (
    tester,
  ) async {
    await tester.runAsync(() => load('1.6.0', {WhatsNew.lastSeenKey: '1.5.5'}));
    await tester.pumpWidget(
      MaterialApp(
        theme: NiuTheme.light,
        home: const WhatsNewPrompt(child: Scaffold(body: Text('首頁'))),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('本次更新內容'), findsOneWidget);
    expect(find.text('NIU-Life 1.6.0'), findsOneWidget);
    expect(find.text('版本 1.5.6'), findsOneWidget);
    expect(find.text('第一版'), findsOneWidget);

    await tester.tap(find.text('開始使用'));
    await tester.pumpAndSettle();
    expect(find.text('本次更新內容'), findsNothing);
    expect(WhatsNew.pending.value, isEmpty);
    expect(await tester.runAsync(lastSeen), '1.6.0');
  });

  testWidgets('not over another tab', (tester) async {
    await tester.runAsync(() => load('1.6.0', {WhatsNew.lastSeenKey: '1.5.5'}));
    await tester.pumpWidget(
      MaterialApp(
        theme: NiuTheme.light,
        home: const TickerMode(
          enabled: false,
          child: WhatsNewPrompt(child: Scaffold(body: Text('首頁'))),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('本次更新內容'), findsNothing);
    expect(WhatsNew.pending.value, isNotEmpty);
  });
}
