import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../../core/network/http_client.dart';

/// Where a keyword is matched; values are the OPAC's search fields.
enum CatalogField {
  keyword('FullText', '關鍵字'),
  title('TI', '書名'),
  author('PN', '作者'),
  subject('SU', '主題'),
  isbn('ISBN', 'ISBN'),

  /// The number on the library's own label; the other fields do not find it.
  barcode('ACN', '館藏條碼');

  const CatalogField(this.code, this.label);
  final String code, label;
}

class CatalogBook {
  const CatalogBook({
    required this.id,
    required this.title,
    this.author = '',
    this.publisher = '',
    this.year = '',
    this.classNumber = '',
    this.ebookOnly = false,
  });
  final int id;
  final String title, author, publisher, year, classNumber;

  /// Only an e-book: there is no printed copy to find on a shelf.
  final bool ebookOnly;

  Uri get web => Uri.parse('${CatalogClient.origin}/bookDetail/$id');
}

class CatalogHolding {
  const CatalogHolding({
    required this.id,
    this.library = '',
    this.room = '',
    this.callNumber = '',
    this.status = '',
    this.dueDate = '',
    this.onShelf = false,
  });
  final String id, library, room, callNumber, status, dueDate;
  final bool onShelf;

  /// The room is what a reader walks to; the library when it has none.
  String get place => room.isEmpty ? library : room;
}

/// The shelf to walk to: an on-shelf copy first, otherwise any copy.
CatalogHolding? primaryHolding(List<CatalogHolding> holdings) =>
    holdings.where((h) => h.onShelf).firstOrNull ?? holdings.firstOrNull;

@immutable
class CatalogQuery {
  const CatalogQuery(
    this.keyword, {
    this.field = CatalogField.keyword,
    this.filters = const {},
    this.startYear,
    this.physicalOnly = false,
  });
  final String keyword;
  final CatalogField field;

  /// Facet index (such as `LANG`) to the chosen value; one value per facet.
  final Map<String, String> filters;
  final int? startYear;

  /// Leaves out e-books and other records without a printed copy.
  final bool physicalOnly;

  int get activeFilters =>
      filters.length + (startYear != null ? 1 : 0) + (physicalOnly ? 1 : 0);

  CatalogQuery copyWith({
    Map<String, String>? filters,
    int? Function()? startYear,
    bool? physicalOnly,
  }) => CatalogQuery(
    keyword,
    field: field,
    filters: filters ?? this.filters,
    startYear: startYear == null ? this.startYear : startYear(),
    physicalOnly: physicalOnly ?? this.physicalOnly,
  );

  @override
  bool operator ==(Object other) =>
      other is CatalogQuery &&
      other.keyword == keyword &&
      other.field == field &&
      mapEquals(other.filters, filters) &&
      other.startYear == startYear &&
      other.physicalOnly == physicalOnly;

  @override
  int get hashCode => Object.hash(
    keyword,
    field,
    Object.hashAllUnordered(filters.entries.map((e) => '${e.key}=${e.value}')),
    startYear,
    physicalOnly,
  );
}

class CatalogOption {
  const CatalogOption(this.value, this.label, this.count);
  final String value, label;
  final int count;
}

class CatalogFacet {
  const CatalogFacet(this.index, this.title, this.options);
  final String index, title;
  final List<CatalogOption> options;
}

class CatalogPage {
  const CatalogPage({
    required this.books,
    required this.total,
    required this.page,
    required this.pageCount,
    this.facets = const [],
  });
  final List<CatalogBook> books;
  final int total, page, pageCount;

  /// Only the first page asks for facets; later pages leave these empty.
  final List<CatalogFacet> facets;
}

class CatalogException implements Exception {
  const CatalogException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// The library OPAC (HyLib WebPAC at webpacx) answers GraphQL without an
/// account once a page visit has issued a HYSESSION cookie; each request
/// echoes that session's CSRF token.
class CatalogClient {
  CatalogClient({Dio? dio}) : dio = dio ?? _client();
  static const origin = 'https://webpacx.niu.edu.tw';
  static const pageSize = 20;
  final Dio dio;

  String? _session, _csrf;
  Map<String, Object?> _labels = const {};
  final _physical = <String, List<String>>{};

  static Dio _client() => niuHttp(
    HttpProfile.page,
    baseUrl: origin,
    anyStatus: true,
    responseType: ResponseType.plain,
  );

  /// Facets shown as filters, in display order. The grouping also returns
  /// RangeYEAR, which the year filter replaces.
  static const _facets = [
    ('LANG', '語言'),
    ('CLN', '資料類型'),
    ('LOC', '館別'),
    ('PN', '作者'),
    ('SU', '主題'),
    ('SE', '叢書'),
  ];

  static const _grouping =
      'queryGrouping(Input: \$form) { groupList { index list { title value cnt } } }';

  Future<CatalogPage> search(CatalogQuery request, int page) async {
    final physical = request.physicalOnly
        ? await _physicalCodes(request)
        : null;
    if (physical != null && physical.isEmpty) {
      return const CatalogPage(books: [], total: 0, page: 1, pageCount: 0);
    }
    // The first page fetches facets in the same request; they follow the
    // active filters.
    final data = await _graphql(
      'query search(\$form: SearchForm) { search(Input: \$form) {'
      ' info { total pageNo totalPage }'
      ' list { values { ref { key value } } } }'
      ' ${page == 1 ? _grouping : ''} }',
      {'form': _form(request, page, physical)},
    );
    final result = data['search'];
    if (result is! Map) throw const CatalogException('館藏查詢系統回應格式已變更');
    final info = result['info'] as Map? ?? const {};
    final books = <CatalogBook>[];
    for (final row in _rows(result)) {
      final id = int.tryParse(row['sid'] ?? '');
      final title = row['title'] ?? '';
      if (id == null || title.isEmpty) continue;
      books.add(
        CatalogBook(
          id: id,
          title: title,
          author: row['author'] ?? '',
          publisher: row['publisher'] ?? '',
          year: row['pubyear2'] ?? '',
          classNumber: row['classno'] ?? '',
          ebookOnly:
              (row['dataType'] ?? '').contains('ebook') &&
              row['isCanLend'] != 'Y',
        ),
      );
    }
    final groups = _groups(data);
    return CatalogPage(
      books: books,
      total: _int(info['total']),
      page: _int(info['pageNo']),
      pageCount: _int(info['totalPage']),
      facets: [
        for (final (index, title) in _facets)
          if (groups[index] case final items?)
            // One option narrows nothing, unless it is the one chosen.
            if (items.length > 1 || request.filters.containsKey(index))
              CatalogFacet(index, title, [
                for (final (value, label, count) in items)
                  CatalogOption(value, _label(label), count),
              ]),
      ],
    );
  }

  Map<String, Object?> _form(
    CatalogQuery request,
    int page,
    List<String>? physical,
  ) {
    final filters = request.filters.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    return {
      'searchField': [request.field.code],
      'searchInput': [request.keyword],
      'pageNo': page,
      'limit': pageSize,
      if (filters.isNotEmpty) ...{
        'filterField': [for (final f in filters) f.key],
        'filterValue': [for (final f in filters) f.value],
      },
      if (request.startYear case final year?) 'startYear': '$year',
      'cln': ?physical,
    };
  }

  /// E-books carry no collection code, so every printed copy matches one of
  /// the codes found for this keyword; several `cln` values combine with OR.
  Future<List<String>> _physicalCodes(CatalogQuery request) async {
    final key = '${request.field.code}\u0001${request.keyword}';
    if (_physical[key] case final codes?) return codes;
    final data = await _graphql('query g(\$form: SearchForm) { $_grouping }', {
      'form': {
        'searchField': [request.field.code],
        'searchInput': [request.keyword],
      },
    });
    return _physical[key] = [
      for (final (value, _, _) in _groups(data)['CLN'] ?? const <Never>[])
        if (value != 'EB') value,
    ];
  }

  /// Holdings for several records in one request, one GraphQL alias per
  /// record, so a result page shows availability without a request per row.
  Future<Map<int, List<CatalogHolding>>> holdings(Iterable<int> ids) async {
    final sorted = ids.toSet().toList()..sort();
    if (sorted.isEmpty) return const {};
    final data = await _graphql(
      'query holdings(${sorted.map((id) => '\$f$id: HoldForm').join(', ')}) { '
      '${sorted.map((id) => 'h$id: getHoldByKeepSite(Input: \$f$id) { list { values { ref { key value } } } }').join(' ')} }',
      {
        for (final id in sorted)
          'f$id': {'marcId': id, 'pageNo': 1, 'limit': 100, 'keepSiteId': 0},
      },
    );
    return {
      for (final id in sorted)
        id: [
          for (final (i, row) in _rows(data['h$id']).indexed)
            CatalogHolding(
              id: _nonEmpty(row['holdId']) ?? _nonEmpty(row['barcode']) ?? '$i',
              library: row['keepSiteLabelName'] ?? '',
              room: row['keepRoomLabelName'] ?? '',
              callNumber: row['callNumber'] ?? '',
              status: row['bookStatusLabelName'] ?? '',
              dueDate: row['statusExpire'] ?? '',
              onShelf: row['bookStatusName'] == 'common:webpac.book_status.1',
            ),
        ],
    };
  }

  void close() => dio.close(force: true);

  // Transport

  Map<String, String> get _cookie => {
    if (_session != null) 'Cookie': 'HYSESSION=$_session',
  };

  void _takeCookie(Response<Object?> response) {
    for (final header in response.headers['set-cookie'] ?? const <String>[]) {
      final m = RegExp(r'^HYSESSION=([^;]*)').firstMatch(header);
      if (m != null && m[1]!.isNotEmpty) _session = m[1];
    }
  }

  /// The home page issues the session; its Next.js data carries the CSRF
  /// token and the Chinese text for codes like `common:webpac.keepsite.1`.
  Future<void> _start() async {
    final response = await _send(
      () => dio.get<String>('/', options: Options(headers: _cookie)),
    );
    _takeCookie(response);
    final html = response.data ?? '';
    final json = RegExp(
      r'<script id="__NEXT_DATA__" type="application/json">(.*?)</script>',
      dotAll: true,
    ).firstMatch(html)?[1];
    Object? props;
    try {
      props = (jsonDecode(json ?? '') as Map)['props']?['pageProps'];
    } on FormatException {
      props = null;
    }
    final token = props is Map ? (props['session']?['csrfToken']) : null;
    if (response.statusCode != 200 || token is! String || token.isEmpty) {
      throw const CatalogException('館藏查詢系統暫時無法使用，稍後再試。');
    }
    final common = (props as Map)['initialI18nStore']?['zh']?['common'];
    if (common is Map<String, Object?>) _labels = common;
    _csrf = token;
  }

  Future<Map<String, Object?>> _graphql(
    String query,
    Map<String, Object?> variables,
  ) async {
    if (_csrf == null) await _start();
    for (var attempt = 0; ; attempt++) {
      final response = await _send(
        () => dio.post<String>(
          '/api/HyLibWS/graphql',
          data: jsonEncode({'query': query, 'variables': variables}),
          options: Options(
            contentType: Headers.jsonContentType,
            headers: {..._cookie, 'X-CSRF-Token': _csrf, 'Origin': origin},
          ),
        ),
      );
      _takeCookie(response);
      if (response.statusCode != 200) {
        // The session may have expired; start a fresh one once.
        if (attempt == 0) {
          _session = _csrf = null;
          await _start();
          continue;
        }
        throw const CatalogException('館藏查詢系統暫時無法使用，稍後再試。');
      }
      try {
        final data = (jsonDecode(response.data ?? '') as Map)['data'];
        if (data is Map<String, Object?>) return data;
      } on FormatException {
        // Reported below.
      }
      throw const CatalogException('館藏查詢系統回應格式已變更');
    }
  }

  static Future<Response<String>> _send(
    Future<Response<String>> Function() request,
  ) async {
    try {
      return await request();
    } on DioException {
      throw const CatalogException('無法連線到館藏查詢系統，請檢查網路後再試。');
    }
  }

  /// Codes like `common:webpac.tablelanguage.2` are i18n keys.
  String _label(String key) {
    if (!key.startsWith('common:')) return key;
    Object? node = _labels;
    for (final part in key.substring('common:'.length).split('.')) {
      node = node is Map ? node[part] : null;
    }
    return node is String ? node : key;
  }

  /// Facet index to its (value, title, count) items.
  static Map<String, List<(String, String, int)>> _groups(Map data) {
    final list = data['queryGrouping']?['groupList'];
    return {
      if (list is List)
        for (final group in list.whereType<Map>())
          if (group['index'] is String)
            group['index'] as String: [
              for (final item in (group['list'] as List? ?? const []))
                if (item is Map && _nonEmpty(item['value']) != null)
                  (
                    item['value'] as String,
                    _nonEmpty(item['title']) ?? item['value'] as String,
                    _int(item['cnt']),
                  ),
            ],
    };
  }

  /// Rows arrive as key/value pairs, padded and with doubled spaces from
  /// MARC records.
  static Iterable<Map<String, String>> _rows(Object? block) sync* {
    final values = block is Map ? (block['list']?['values']) : null;
    if (values is! List) return;
    for (final row in values) {
      final pairs = row is Map ? row['ref'] : null;
      if (pairs is! List) continue;
      final fields = <String, String>{};
      for (final pair in pairs.whereType<Map>()) {
        final key = pair['key'];
        if (key is String) {
          fields.putIfAbsent(
            key,
            () =>
                '${pair['value'] ?? ''}'.trim().split(RegExp(r'\s+')).join(' '),
          );
        }
      }
      yield fields;
    }
  }

  static String? _nonEmpty(Object? text) =>
      text is String && text.isNotEmpty ? text : null;

  static int _int(Object? value) => value is int ? value : 0;
}
