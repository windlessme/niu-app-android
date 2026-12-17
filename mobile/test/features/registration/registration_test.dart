import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:niu_mobile/features/registration/certificate_service.dart';
import 'package:niu_mobile/features/registration/registration_data.dart';
import 'package:niu_mobile/features/registration/registration_screen.dart';

void main() {
  RegistrationData data({String rowOwner = 'b1234567'}) =>
      RegistrationData.fromJson({
        'student': 'B1234567',
        'printable': true,
        'rows': [
          {'學號': rowOwner, '註冊學年期': '1151', '註冊狀態': '校方原文', '學雜費': 0},
        ],
      });

  test(
    'certificate identity requires account, query identity and every row',
    () {
      expect(data().belongsTo('b1234567'), isTrue);
      expect(data().belongsTo(null), isFalse);
      expect(data().belongsTo('other'), isFalse);
      expect(data(rowOwner: 'other').belongsTo('b1234567'), isFalse);
      expect(
        RegistrationData.fromJson({
          'student': 'b1234567',
        }).belongsTo('b1234567'),
        isFalse,
      );
    },
  );

  test('the page without a query field takes the 學號 its rows agree on', () {
    String run(List<String> ids) {
      final result = Process.runSync('node', [
        '-e',
        '''
const cell=t=>({textContent:t});
const heads=['註冊學年期','學號','姓名','在學狀態','註冊狀態','註冊日期'];
const header={cells:heads.map(cell),querySelector:s=>s==='th'?{}:null};
const rows=${jsonEncode(ids)}.map(id=>({cells:['1151',id,'王同學','在學','已註冊','115/08/29'].map(cell),querySelector:()=>null}));
const grid={rows:[header,...rows]};
const doc={location:{hostname:'acade.niu.edu.tw',pathname:'/NIU/Application/ENR/ENR50/ENR5020_01.aspx'},
  getElementById:id=>id==='DataGrid'?grid:null};
global.window={document:doc,frames:[]};
console.log(eval(${jsonEncode(registrationExtractScript)}));
''',
      ]);
      expect(result.exitCode, 0, reason: result.stderr.toString());
      return result.stdout.toString().trim();
    }

    final one = RegistrationData.fromJson(jsonDecode(run(['B1234567'])));
    expect(one.belongsTo('b1234567'), isTrue);
    expect(one.printable, isTrue);
    expect(one.rows.single['註冊狀態'], '已註冊');
    final mixed = RegistrationData.fromJson(
      jsonDecode(run(['B1234567', 'B7654321'])),
    );
    expect(mixed.belongsTo('b1234567'), isFalse);
  });

  test('the certificate comes from a one-time ccsys sign-in', () async {
    final adapter = _SchoolAdapter();
    final client = Dio(BaseOptions(followRedirects: false))
      ..httpClientAdapter = adapter;
    final response = await CertificateService.download(
      client,
      Uri.parse('https://acade.niu.edu.tw/NIU/Login.aspx?GUID=entry'),
    );
    expect(isCertificatePdf(200, 'application/pdf', response.data!), isTrue);
    expect(adapter.log, [
      'acade /NIU/Login.aspx -',
      'acade /NIU/MenuRedirect.aspx .ASPXAUTH=a1',
      'ccsys /MvcTeam/AcadeExport/StudyProvedSso -',
      'ccsys /MvcTeam/Account/Sso -',
      'ccsys /MvcTeam/AcadeExport/StudyProved MvcAuth=c1',
    ]);

    adapter.menuLink = 'https://evil.test/StudyProvedSso?GUID=x';
    await expectLater(
      CertificateService.download(
        client,
        Uri.parse('https://acade.niu.edu.tw/NIU/Login.aspx?GUID=entry'),
      ),
      throwsStateError,
    );
  });

  test('missing and numeric status are not converted to success', () {
    expect(RegistrationData.display(null), '-');
    expect(RegistrationData.display('null'), '-');
    expect(RegistrationData.display('  '), '-');
    expect(RegistrationData.display(0), '0');
  });

  test('HTML login responses and redirects are never PDFs', () {
    final pdf = '%PDF-1.7'.codeUnits;
    expect(isCertificatePdf(200, 'application/pdf', pdf), isTrue);
    expect(
      isCertificatePdf(200, 'application/pdf; charset=binary', pdf),
      isTrue,
    );
    expect(isCertificatePdf(302, 'application/pdf', pdf), isFalse);
    expect(isCertificatePdf(200, 'text/html', pdf), isFalse);
    expect(
      isCertificatePdf(200, 'application/pdf', '<html>'.codeUnits),
      isFalse,
    );
    expect(isCertificatePdf(200, 'application/pdf', []), isFalse);
  });

  testWidgets('dashboard exposes both actions and raw school status', (
    tester,
  ) async {
    var viewed = false;
    var saved = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RegistrationDashboard(
            data: data(),
            onView: () => viewed = true,
            onSave: () => saved = true,
          ),
        ),
      ),
    );
    await tester.tap(find.text('瀏覽 PDF'));
    await tester.tap(find.text('下載 PDF'));
    expect(viewed, isTrue);
    expect(saved, isTrue);
    expect(find.text('校方原文'), findsOneWidget);
    expect(find.text('0'), findsOneWidget);
    expect(find.text('-'), findsWidgets);
  });
}

/// acade signs in and hands out the ccsys link; ccsys signs in by its
/// GUID, sets its own cookie and redirects to the PDF.
class _SchoolAdapter implements HttpClientAdapter {
  final log = <String>[];
  String menuLink =
      'https://ccsys.niu.edu.tw/MvcTeam/AcadeExport/StudyProvedSso?GUID=one';

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final uri = options.uri;
    log.add(
      '${uri.host.split('.').first} ${uri.path} '
      '${options.headers['Cookie'] ?? '-'}',
    );
    ResponseBody reply(
      int status, {
      String body = '',
      List<int>? bytes,
      Map<String, List<String>> headers = const {},
    }) => ResponseBody.fromBytes(
      bytes ?? utf8.encode(body),
      status,
      headers: headers,
    );
    switch (uri.path) {
      case '/NIU/Login.aspx':
        return reply(
          200,
          headers: {
            'set-cookie': ['.ASPXAUTH=a1; path=/; HttpOnly'],
          },
        );
      case '/NIU/MenuRedirect.aspx':
        return reply(200, body: "<script>window.open('$menuLink');</script>");
      case '/MvcTeam/AcadeExport/StudyProvedSso':
        return reply(
          302,
          headers: {
            'location': ['/MvcTeam/Account/Sso?guid=one'],
          },
        );
      case '/MvcTeam/Account/Sso':
        return reply(
          302,
          headers: {
            'location': ['/MvcTeam/AcadeExport/StudyProved'],
            'set-cookie': ['MvcAuth=c1; path=/'],
          },
        );
      case '/MvcTeam/AcadeExport/StudyProved':
        return reply(
          200,
          bytes: '%PDF-1.4'.codeUnits,
          headers: {
            'content-type': ['application/pdf'],
          },
        );
    }
    return reply(404);
  }

  @override
  void close({bool force = false}) {}
}
