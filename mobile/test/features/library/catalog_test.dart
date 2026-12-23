import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:niu_mobile/features/library/catalog_client.dart';
import 'package:niu_mobile/features/library/catalog_scan_screen.dart';
import 'package:niu_mobile/features/library/catalog_screen.dart';
import 'package:niu_mobile/shared/shared.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Replays the OPAC: the home page with its Next.js data, then GraphQL.
class OpacAdapter implements HttpClientAdapter {
  OpacAdapter(this.graphql);
  final Object? Function(String query, Map variables) graphql;
  final queries = <String>[];
  final variables = <Map>[];
  final tokens = <String?>[];
  int pages = 0, failOnce = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.method == 'GET') {
      pages++;
      final next = jsonEncode({
        'props': {
          'pageProps': {
            'session': {'csrfToken': 'tok-$pages'},
            'initialI18nStore': {
              'zh': {
                'common': {
                  'webpac': {
                    'tablelanguage': {'2': '中文', '3': '英文'},
                    'collectiondef': {'1': '圖書'},
                  },
                },
              },
            },
          },
        },
      });
      return ResponseBody.fromString(
        '<html><script id="__NEXT_DATA__" type="application/json">$next'
        '</script></html>',
        200,
        headers: {
          'set-cookie': ['HYSESSION=s$pages; Path=/; HttpOnly'],
        },
      );
    }
    tokens.add(options.headers['X-CSRF-Token'] as String?);
    if (failOnce > 0) {
      failOnce--;
      return ResponseBody.fromString('expired', 403);
    }
    final bytes = await requestStream!.expand((c) => c).toList();
    final body = jsonDecode(utf8.decode(bytes)) as Map;
    queries.add(body['query'] as String);
    variables.add(body['variables'] as Map);
    return ResponseBody.fromString(
      jsonEncode({
        'data': graphql(body['query'] as String, body['variables'] as Map),
      }),
      200,
    );
  }

  @override
  void close({bool force = false}) {}
}

Map<String, Object?> row(Map<String, String> fields) => {
  'ref': [
    for (final e in fields.entries) {'key': e.key, 'value': e.value},
  ],
};

Map<String, Object?> hold(String status, String room, String call) => row({
  'holdId': '$call$room',
  'keepSiteLabelName': '圖書資訊館',
  'keepRoomLabelName': room,
  'callNumber': ' $call    ',
  'bookStatusName': status == '仍在館內'
      ? 'common:webpac.book_status.1'
      : 'common:webpac.book_status.15',
  'bookStatusLabelName': status,
  'statusExpire': status == '仍在館內' ? '' : '2027-01-05',
});

const grouping = {
  'groupList': [
    {
      'index': 'LANG',
      'list': [
        {'title': 'common:webpac.tablelanguage.3', 'value': 'ENG', 'cnt': 5},
        {'title': 'common:webpac.tablelanguage.2', 'value': 'CHI', 'cnt': 3},
      ],
    },
    {
      'index': 'CLN',
      'list': [
        {'title': 'common:webpac.collectiondef.1', 'value': 'B', 'cnt': 3},
        {'title': '電子期刊', 'value': 'EB', 'cnt': 2},
      ],
    },
    {
      'index': 'LOC',
      'list': [
        {'title': 'common:webpac.keepsite.1', 'value': 'LIB', 'cnt': 8},
      ],
    },
    {
      'index': 'RangeYEAR',
      'list': [
        {'title': 'min', 'value': '0', 'cnt': 0},
      ],
    },
  ],
};

Object? opac(String query, Map variables) {
  if (query.contains('getHoldByKeepSite')) {
    return {
      for (final key in variables.keys)
        'h${(key as String).substring(1)}': {
          'list': {
            'values': key == 'f754305'
                ? [
                    hold('已被外借', '4樓中文圖書區', '312.32P97'),
                    hold('仍在館內', '4樓中文圖書區', '312.32P97 c.2'),
                  ]
                : <Object>[],
          },
        },
    };
  }
  return {
    if (query.contains('search('))
      'search': {
        'info': {'total': 2, 'pageNo': 1, 'totalPage': 1},
        'list': {
          'values': [
            row({
              'sid': '754305',
              'title': '札根學習 Python 程式設計  : 176 個範例',
              'author': '施威銘研究室',
              'pubyear2': '2019',
              'publisher': '旗標',
              'classno': '312.32P97',
              'dataType': 'common:webpac.dataType.book',
              'isCanLend': 'Y',
            }),
            row({
              'sid': '702958',
              'title': 'Python beyond python',
              'dataType':
                  'common:webpac.dataType.book,common:webpac.dataType.ebook',
              'isCanLend': 'N',
            }),
          ],
        },
      },
    if (query.contains('queryGrouping')) 'queryGrouping': grouping,
  };
}

CatalogClient client(OpacAdapter adapter) =>
    CatalogClient()..dio.httpClientAdapter = adapter;

void main() {
  test('search reads books, e-books and labelled facets', () async {
    final adapter = OpacAdapter(opac);
    final page = await client(adapter).search(const CatalogQuery('python'), 1);
    expect(page.total, 2);
    expect(page.books.first.title, '札根學習 Python 程式設計 : 176 個範例');
    expect(page.books.first.ebookOnly, isFalse);
    expect(page.books.last.ebookOnly, isTrue);
    // LOC has one option and narrows nothing; RangeYEAR is not a facet.
    expect(page.facets.map((f) => f.index), ['LANG', 'CLN']);
    expect(page.facets.first.options.map((o) => o.label), ['英文', '中文']);
    expect(adapter.tokens, ['tok-1']);
    expect(adapter.variables.single['form'], {
      'searchField': ['FullText'],
      'searchInput': ['python'],
      'pageNo': 1,
      'limit': 20,
    });
  });

  test('filters, year and physical copies reach the search form', () async {
    final adapter = OpacAdapter(opac);
    final catalog = client(adapter);
    const query = CatalogQuery(
      'python',
      field: CatalogField.title,
      filters: {'LANG': 'CHI', 'CLN': 'B'},
      startYear: 2022,
      physicalOnly: true,
    );
    await catalog.search(query, 2);
    expect(adapter.queries.first, isNot(contains('search(')));
    final form = adapter.variables.last['form'] as Map;
    expect(form['searchField'], ['TI']);
    expect(form['filterField'], ['CLN', 'LANG']);
    expect(form['filterValue'], ['B', 'CHI']);
    expect(form['startYear'], '2022');
    expect(form['cln'], ['B']);
    expect(adapter.queries.last, isNot(contains('queryGrouping')));
    // The printed collections are looked up once per keyword.
    await catalog.search(query, 3);
    expect(adapter.queries, hasLength(3));
  });

  test('no printed collection means no results without searching', () async {
    final adapter = OpacAdapter(
      (query, _) => {
        'queryGrouping': {
          'groupList': [
            {
              'index': 'CLN',
              'list': [
                {'title': '電子期刊', 'value': 'EB', 'cnt': 2},
              ],
            },
          ],
        },
      },
    );
    final page = await client(
      adapter,
    ).search(const CatalogQuery('python', physicalOnly: true), 1);
    expect(page.books, isEmpty);
    expect(adapter.queries.where((q) => q.contains('search(')), isEmpty);
  });

  test('holdings for a page come in one aliased request', () async {
    final adapter = OpacAdapter(opac);
    final found = await client(adapter).holdings([754305, 1, 754305]);
    expect(adapter.queries.single, contains(r'h1: getHoldByKeepSite'));
    expect(found[1], isEmpty);
    final copies = found[754305]!;
    expect(copies.map((h) => h.callNumber), ['312.32P97', '312.32P97 c.2']);
    expect(copies.first.dueDate, '2027-01-05');
    expect(primaryHolding(copies)!.callNumber, '312.32P97 c.2');
  });

  test('an expired session is replaced once', () async {
    final adapter = OpacAdapter(opac)..failOnce = 1;
    await client(adapter).search(const CatalogQuery('python'), 1);
    expect(adapter.pages, 2);
    expect(adapter.tokens, ['tok-1', 'tok-2']);
  });

  testWidgets('search shows availability and filters apply at once', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final adapter = OpacAdapter(opac);
    await tester.pumpWidget(
      MaterialApp(
        theme: NiuTheme.light,
        home: CatalogScreen(client: () => client(adapter)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('搜尋圖書館館藏'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'python');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.text('共 2 筆'), findsOneWidget);
    expect(find.text('在館 1 本／共 2 本'), findsOneWidget);
    expect(find.text('4樓中文圖書區 · 312.32P97 c.2'), findsOneWidget);
    expect(find.text('電子書'), findsOneWidget);

    await tester.tap(find.text('語言'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('中文（3）'));
    await tester.pumpAndSettle();
    final form = adapter.variables.last['form'] as Map;
    expect(form['filterField'], ['LANG']);
    expect(form['filterValue'], ['CHI']);
    expect(find.text('中文'), findsOneWidget);

    await tester.tap(find.text('札根學習 Python 程式設計 : 176 個範例'));
    await tester.pumpAndSettle();
    expect(find.text('書目資料'), findsOneWidget);
    expect(find.text('2 本'), findsOneWidget);
    expect(find.text('已被外借'), findsOneWidget);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('library.catalog.recent'), ['python']);
  });

  test('a book barcode is an ISBN or the library\'s own label', () {
    expect(bookBarcode('9789863477303'), (
      field: CatalogField.isbn,
      code: '9789863477303',
    ));
    expect(bookBarcode('*0000170945*'), (
      field: CatalogField.barcode,
      code: '0000170945',
    ));
    // A misread ISBN, a grocery item, a magazine, a web address.
    for (final other in [
      '9789863477304',
      '4710088430205',
      '9771234567003',
      'https://niu-life.app',
      null,
    ]) {
      expect(bookBarcode(other), isNull, reason: '$other');
    }
  });

  testWidgets('scanning a book opens it; typing searches by keyword again', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final adapter = OpacAdapter((query, variables) {
      final data = opac(query, variables);
      final form = variables['form'];
      if (form is Map && form['searchField'].first == 'ACN') {
        final values = (data as Map)['search']['list']['values'] as List;
        return {
          'search': {
            'info': {'total': 1, 'pageNo': 1, 'totalPage': 1},
            'list': {
              'values': [values.first],
            },
          },
        };
      }
      return data;
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: NiuTheme.light,
        home: CatalogScreen(
          client: () => client(adapter),
          scan: () async => bookBarcode('0000170945'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('掃描書本條碼'));
    await tester.pumpAndSettle();
    final form = adapter.variables.first['form'] as Map;
    expect(form['searchField'], ['ACN']);
    expect(form['searchInput'], ['0000170945']);
    expect(find.text('書目資料'), findsOneWidget);

    await tester.tap(find.byType(NiuBackButton).last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'python');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    final typed = adapter.variables.lastWhere((v) => v['form'] != null);
    expect((typed['form'] as Map)['searchField'], ['FullText']);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('library.catalog.recent'), ['python']);
  });

  testWidgets('the scanner reads a photo too', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: CatalogScanScreen()));
    await tester.pump();
    expect(find.text('從照片選取'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
