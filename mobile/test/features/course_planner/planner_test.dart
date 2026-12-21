import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:niu_mobile/app/deep_links.dart';
import 'package:niu_mobile/features/course_planner/planner_data.dart';
import 'package:niu_mobile/features/course_planner/planner_repository.dart';
import 'package:niu_mobile/features/course_planner/planner_screen.dart';
import 'package:niu_mobile/shared/shared.dart';

Map<String, dynamic> course(
  String id,
  String name,
  List<List<Object>> slots, {
  String teacher = '王老師',
  String type = '必修',
  String department = '資訊工程學系',
  List<String> classes = const ['大學資工1'],
  num credits = 3,
}) => {
  'id': id,
  'code': 'B4CS$id',
  'name': name,
  'teacher': teacher,
  'department': department,
  'classes': classes,
  'slots': slots,
  'credits': credits,
  'type': type,
  'limit': 60,
  'enrolled': 12,
};

final catalogJson = {
  'schemaVersion': 1,
  'term': '1152',
  'generatedAt': '2026-12-21T07:00:00+00:00',
  'periods': [
    for (final (id, label) in [
      ('1', '第一節'),
      ('2', '第二節'),
      ('3', '第三節'),
      ('4', '第四節'),
      ('5', '第五節'),
      ('6', '第六節'),
      ('7', '第七節'),
      ('8', '第八節'),
      ('A', '第A節'),
    ])
      {'id': id, 'label': label, 'time': ''},
  ],
  'courses': [
    course('AAA1', '計算機程式', [
      [2, '1', '資204'],
      [2, '2', '資204'],
      [2, '3', '資204'],
      [4, '5', '資204'],
    ]),
    course('BBB2', '微積分 二', [
      [2, '3', '教104'],
      [2, '4', '教104'],
    ], teacher: '葉老師'),
    course(
      'CCC3',
      'HC在地空間與多元文化',
      [
        [3, '7', '教105'],
        [3, '8', '教105'],
      ],
      type: '選修',
      department: '通識教育中心核心必修',
      classes: ['通識核心課程(三)78'],
      credits: 2,
    ),
    course(
      'DDD4',
      '台灣開發史',
      [
        [3, 'A', '教105'],
      ],
      type: '選修',
      department: '外國語文學系',
      classes: ['大學外語2'],
    ),
  ],
};

CourseCatalog catalog() => CourseCatalog.fromJson(
  jsonDecode(jsonEncode(catalogJson)) as Map<String, dynamic>,
);

class FakeRepository extends PlannerRepository {
  FakeRepository();
  @override
  Future<({CourseCatalog catalog, bool fresh})> load() async =>
      (catalog: catalog(), fresh: true);
}

/// [count] courses, for a list longer than one page.
class ManyRepository extends PlannerRepository {
  ManyRepository(this.count);
  final int count;
  @override
  Future<({CourseCatalog catalog, bool fresh})> load() async => (
    catalog: CourseCatalog.fromJson({
      ...catalogJson,
      'courses': [
        for (var i = 0; i < count; i++)
          course('C${i.toString().padLeft(3, '0')}', '課程 $i', [
            [1 + i % 5, '${1 + i % 8}', '教101'],
          ]),
      ],
    }),
    fresh: true,
  );
}

class MemoryStore extends PlannerStore {
  MemoryStore([List<String>? ids]) : saved = ids ?? [];
  List<String> saved;
  @override
  Future<List<String>> read(String term) async => saved;
  @override
  Future<void> write(String term, List<String> ids) async =>
      saved = List.of(ids);
}

void main() {
  test('reads courses and says when they meet', () {
    final c = catalog();
    expect(c.termLabel, '115 學年度第 2 學期');
    final program = c.byId['AAA1']!;
    expect(program.timeText(c.periods), '二 1-3、四 5');
    expect(program.rooms, ['資204']);
    expect(c.byId['CCC3']!.general, isTrue);
    expect(c.byId['DDD4']!.timeText(c.periods), '三 A');
  });

  test('search by words, kind, day and free time', () {
    final c = catalog();
    expect(c.search('葉').single.id, 'BBB2');
    expect(c.search('資工 程式').single.id, 'AAA1');
    expect(
      c.search('', filter: const PlannerFilter(kind: '通識')).single.id,
      'CCC3',
    );
    expect(
      c.search('', filter: const PlannerFilter(kind: '選修')).single.id,
      'DDD4',
    );
    expect(c.search('', filter: const PlannerFilter(day: 3)), hasLength(2));
    final busy = c.byId['AAA1']!.times;
    expect(
      c
          .search('', filter: const PlannerFilter(freeOnly: true), busy: busy)
          .map((x) => x.id),
      ['AAA1', 'CCC3', 'DDD4'].where((id) => id != 'AAA1'),
    );
  });

  test('clashes are the periods two courses share', () {
    final c = catalog();
    final clashes = plannerClashes([c.byId['AAA1']!, c.byId['BBB2']!]);
    expect(clashes.keys, [(2, '3')]);
    expect(plannerClashes([c.byId['AAA1']!, c.byId['CCC3']!]), isEmpty);
  });

  test('evening periods show only when used', () {
    final c = catalog();
    expect(c.shownPeriods([c.byId['AAA1']!]).map((p) => p.id), [
      '1',
      '2',
      '3',
      '4',
      '5',
      '6',
      '7',
      '8',
    ]);
    expect(c.shownPeriods([c.byId['DDD4']!]).last.id, 'A');
  });

  test('a plan travels as a link and comes back checked', () {
    final link = plannerLink('1152', ['AAA1', 'BBB2']);
    expect('$link', 'https://niu-life.app/plan?t=1152&c=AAA1.BBB2');
    expect(parsePlannerLink(link)?.term, '1152');
    expect(parsePlannerLink(link)?.ids, ['AAA1', 'BBB2']);
    expect(
      parsePlannerLink(Uri.parse('https://evil.test/plan?t=1152&c=AAA1')),
      isNull,
    );
    expect(
      parsePlannerLink(Uri.parse('https://niu-life.app/plan?t=1152&c=a<b')),
      isNull,
    );
    expect(
      campusDeepLink(Uri.parse('https://niu-life.app/plan?t=1152&c=AAA1.BBB2')),
      '/course-planner?t=1152&c=AAA1.BBB2',
    );
    expect(campusDeepLink(Uri.parse('/course-planner?t=1152&c=AAA1')), isNull);
  });

  test('the syllabus opens through outside.aspx', () {
    final key = syllabusAddress('A19S6MQ0').queryParameters['mainPage']!;
    final units = base64Decode(key);
    final text = String.fromCharCodes([
      for (var i = 0; i < units.length; i += 2) units[i] | units[i + 1] << 8,
    ]);
    expect(text, '/Application/TKE/PRG/PRG1100_02.aspx?OP=Y&PKNO=A19S6MQ0');
  });

  Future<void> pump(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = const Size(400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(theme: NiuTheme.light, home: child));
    await tester.pumpAndSettle();
  }

  testWidgets('adds courses from search and marks the clash', (tester) async {
    final store = MemoryStore();
    await pump(
      tester,
      CoursePlannerScreen(repository: FakeRepository(), store: store),
    );
    expect(find.text('115 學年度第 2 學期'), findsOneWidget);
    await tester.tap(find.text('找課').first);
    await tester.pumpAndSettle();
    expect(find.text('4 門課'), findsOneWidget);
    await tester.tap(find.byTooltip('加入試排').at(0));
    await tester.pump();
    await tester.tap(find.byTooltip('加入試排').at(0));
    await tester.pump();
    expect(store.saved, ['AAA1', 'BBB2']);

    await tester.tap(find.text('我的試排 2'));
    await tester.pumpAndSettle();
    expect(find.text('2 門課・6 學分・2 門衝堂'), findsOneWidget);
    expect(find.text('衝堂 2'), findsOneWidget);
    expect(find.text('衝堂'), findsNWidgets(2));
  });

  testWidgets('a shared plan asks before it replaces mine', (tester) async {
    final store = MemoryStore(['DDD4']);
    await pump(
      tester,
      CoursePlannerScreen(
        repository: FakeRepository(),
        store: store,
        incoming: (term: '1152', ids: ['AAA1', 'CCC3', 'GONE9']),
      ),
    );
    expect(find.text('匯入 2 門課？'), findsOneWidget);
    expect(find.textContaining('有 1 門課已經不在課程資料裡'), findsOneWidget);
    await tester.tap(find.text('加進我的試排'));
    await tester.pumpAndSettle();
    expect(store.saved, ['DDD4', 'AAA1', 'CCC3']);
  });

  testWidgets('adding from the detail sheet closes it and can be undone', (
    tester,
  ) async {
    final store = MemoryStore();
    await pump(
      tester,
      CoursePlannerScreen(repository: FakeRepository(), store: store),
    );
    expect(find.byTooltip('分享試排'), findsNothing);
    await tester.tap(find.text('去找課'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('計算機程式'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '加入試排'));
    await tester.pumpAndSettle();
    expect(find.byType(CourseDetailSheet), findsNothing);
    expect(store.saved, ['AAA1']);
    expect(find.text('已加入「計算機程式」'), findsOneWidget);
    expect(find.byTooltip('分享試排'), findsOneWidget);

    await tester.tap(find.text('復原'));
    await tester.pumpAndSettle();
    expect(store.saved, isEmpty);
  });

  testWidgets('search draws a page at a time and more on scrolling', (
    tester,
  ) async {
    await pump(
      tester,
      CoursePlannerScreen(
        repository: ManyRepository(250),
        store: MemoryStore(),
      ),
    );
    await tester.tap(find.text('去找課'));
    await tester.pumpAndSettle();
    expect(find.text('250 門課'), findsOneWidget);
    expect(find.text('往下滑載入更多'), findsOneWidget);
    expect(find.text('課程 99', skipOffstage: false), findsOneWidget);
    expect(find.text('課程 100', skipOffstage: false), findsNothing);

    for (
      var i = 0;
      i < 40 && find.text('課程 249', skipOffstage: false).evaluate().isEmpty;
      i++
    ) {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -3000));
      await tester.pumpAndSettle();
    }
    expect(find.text('課程 249', skipOffstage: false), findsOneWidget);
    expect(find.text('往下滑載入更多', skipOffstage: false), findsNothing);
  });
}
