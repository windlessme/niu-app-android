import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:niu_mobile/core/demo/demo_data.dart';
import 'package:niu_mobile/core/session/campus_session.dart';
import 'package:niu_mobile/features/scholarships/scholarship_data.dart';
import 'package:niu_mobile/features/scholarships/scholarship_screen.dart';
import 'package:niu_mobile/shared/shared.dart';

import '../../support/fakes.dart';

DateTime taipei(int y, int m, int d, [int h = 0]) =>
    DateTime.utc(y, m, d, h - 8);

Scholarship item(String name, String period) =>
    Scholarship.fromJson({'獎助學金名稱': name, '申請期限': period});

void main() {
  test('the school scripts read its pages', () {
    final dir = Directory.systemTemp.createTempSync('scholarship');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/scripts.json')
      ..writeAsStringSync(
        jsonEncode({
          'list': scholarshipListExtract,
          'recordsPrepare': scholarshipRecordsPrepare,
          'recordsExtract': scholarshipRecordsExtract,
        }),
      );
    final result = Process.runSync('node', [
      'test/fixtures/scholarship_dom.cjs',
      file.path,
    ]);
    expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
  });

  test('the last day counts in full, in Taipei', () {
    final s = item('扶輪社', '2026/11/05 ~ 2027/02/03');
    expect(s.opens, taipei(2026, 11, 5));
    expect(s.closes, taipei(2027, 2, 4));
    expect(s.status(taipei(2026, 11, 4, 23)), ScholarshipStatus.upcoming);
    expect(s.status(taipei(2027, 2, 3, 23)), ScholarshipStatus.open);
    expect(s.status(taipei(2027, 2, 4)), ScholarshipStatus.closed);
    expect(item('', '').status(DateTime(2026)), ScholarshipStatus.unknown);
    expect(item('', '').title, '（學校未填名稱）');
    expect(scholarshipWhen(s, taipei(2026, 11, 1)), '11/5（四）開始受理');
    expect(
      scholarshipWhen(s, taipei(2027, 2, 1, 12)),
      '2/3（三）24:00 截止 · 剩 2 天',
    );
  });

  test('open first by deadline, then upcoming, then recently closed', () {
    final now = taipei(2026, 12, 21, 12);
    final sorted = sortScholarships([
      item('舊', '2026/01/01 ~ 2026/02/01'),
      item('晚截止', '2026/12/01 ~ 2027/02/01'),
      item('將開始', '2027/01/05 ~ 2027/02/01'),
      item('早截止', '2026/12/01 ~ 2026/12/25'),
      item('剛截止', '2026/11/01 ~ 2026/12/01'),
    ], now);
    expect(sorted.map((s) => s.name), ['早截止', '晚截止', '將開始', '剛截止', '舊']);
  });

  test('identities split and links are https only', () {
    final s = Scholarship.fromJson({
      '身分條件': '低收入戶,中低收入戶,',
      'links': [
        {'label': '辦法', 'url': 'https://niuosa.niu.edu.tw/a.pdf'},
        {'label': '舊', 'url': 'http://example.com'},
      ],
    });
    expect(s.identities, ['低收入戶', '中低收入戶']);
    expect(s.links.single.label, '辦法');
    expect(s.matches('中低'), isTrue);
  });

  test('records never keep the student\'s 學號 or 姓名', () {
    final records = ScholarshipRecords.fromJson({
      'rows': [
        {
          '': '詳',
          '學年期': '1151',
          '學號': 'B0000000',
          '姓名': '王小明',
          '審查狀態': '已通過',
          '備註': '',
        },
      ],
    });
    expect(records.rows.single, {'學年期': '1151', '審查狀態': '已通過'});
  });

  testWidgets('the list groups by status and opens 我的紀錄', (tester) async {
    final session = CampusSession(vault: MemoryVault(), platformCleanup: []);
    addTearDown(session.dispose);
    final items = [
      for (final i in DemoData.scholarships['items'] as List)
        Scholarship.fromJson(Map<String, dynamic>.from(i as Map)),
    ];
    await tester.pumpWidget(
      MaterialApp(
        theme: NiuTheme.light,
        home: Scaffold(
          body: ScholarshipList(items: items, session: session),
        ),
      ),
    );
    expect(find.text('受理中（1）'), findsWidgets);
    expect(find.text('示範清寒優秀獎學金'), findsOneWidget);
    expect(find.textContaining('截止 · 剩'), findsOneWidget);
    await tester.tap(find.text('已截止'));
    await tester.pump();
    expect(find.text('示範清寒優秀獎學金'), findsNothing);
    expect(find.text('示範生活助學金'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '不存在');
    await tester.pump();
    expect(find.text('找不到符合的獎助學金'), findsOneWidget);
  });

  testWidgets('a loan record shows its term and outcome', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: NiuTheme.light,
        home: Scaffold(
          body: ScholarshipRecordList(
            kind: ScholarshipRecordKind.loans,
            records: ScholarshipRecords.fromJson(
              DemoData.scholarshipRecords('loans'),
            ),
          ),
        ),
      ),
    );
    expect(find.text('115-1 就學貸款'), findsOneWidget);
    expect(find.text('已通過'), findsOneWidget);
    expect(find.text('36,582'), findsOneWidget);
  });
}
