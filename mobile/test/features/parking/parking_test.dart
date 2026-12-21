import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:niu_mobile/core/demo/demo_data.dart';
import 'package:niu_mobile/core/network/school_clients.dart';
import 'package:niu_mobile/features/parking/parking_client.dart';
import 'package:niu_mobile/features/parking/parking_data.dart';
import 'package:niu_mobile/features/parking/parking_screen.dart';
import 'package:niu_mobile/shared/shared.dart';

DateTime taipei(int y, int m, int d, [int h = 0]) =>
    DateTime.utc(y, m, d, h - 8);

/// Answers by path, with status and headers the shared WireAdapter lacks.
class ParkingWire implements HttpClientAdapter {
  ParkingWire(this.reply);
  final (int, Object?, Map<String, List<String>>) Function(RequestOptions)
  reply;
  final requests = <RequestOptions>[];
  final bodies = <String>[];
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    if (requestStream != null) {
      bodies.add(utf8.decode(await requestStream.expand((c) => c).toList()));
    }
    final (status, body, headers) = reply(options);
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
        ...headers,
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  final real = ParkingOverview(
    jsonDecode(
          File(
            'test/fixtures/parking/overview_2026-12.json',
          ).readAsStringSync(),
        )
        as Map<String, dynamic>,
  );

  test('a student with no space, as the school answered in 2026-12', () {
    final scooter = real.of(ParkingKind.scooter);
    expect(scooter.canApplyNew, isTrue);
    expect(scooter.status, '受理中');
    expect(scooter.windows, [
      (label: '學年制', period: '2026/08/01～2027/07/31'),
      (label: '學期制', period: '2027/02/01～2027/07/31'),
    ]);
    expect(scooter.rates.first, (label: '學年制', amount: 600));
    expect(scooter.rates, hasLength(6));
    expect(scooter.vehicles, isEmpty);
    expect(scooter.memo.split('\n').first, startsWith('一、停車清潔費收費如下'));
    expect(scooter.memo, contains('\n二、禁止停放腳踏車'));

    final car = real.of(ParkingKind.car);
    expect(car.canApplyNew, isFalse);
    expect(car.status, '申請已截止');
    expect(car.reason, contains('2026/08/21 截止'));
    expect(car.windows.map((w) => w.label), ['申請登記', '抽籤', '租用期間']);
    expect(car.windows[1].period, '2026/08/26');
    expect(car.rates, [
      (label: '月制', amount: 2000),
      (label: '年制', amount: 4000),
    ]);
    expect(car.memo, startsWith('1. 依據停車管理辦法'));
    expect(car.memo, isNot(contains('<')));
    expect(car.memo, isNot(contains('&quot;')));
  });

  test('a space reads its status, period, payment and buttons', () {
    final v = ParkingOverview(
      DemoData.parking,
    ).of(ParkingKind.scooter).vehicles.single;
    expect(v.plate, 'ABC-1234');
    expect(v.rentKind, '學年制');
    expect(v.amount, 600);
    expect(v.payment, 'ATM 繳款');
    expect(v.actions['voucher']!.usable, isTrue);
    expect(v.actions['renew']!.usable, isFalse);
    expect(v.actions['renew']!.reason, '尚未到續約期間');

    final card = ParkingVehicle.fromJson(ParkingKind.car, {
      'carNumber': 'XYZ-9',
      'rentKind': '年',
      'rentStartAt': '2026-09-01T00:00:00',
      'rentCloseAt': '2027-08-31T23:59:00',
      'status': 'active',
      'actions': {
        'voucher': {'enabled': true, 'url': 'https://elsewhere.test/'},
      },
      'subApplications': {
        'refund': {'statusLabel': '審核中'},
      },
    });
    expect(card.rentKind, '年制');
    expect(card.period, '2026/09/01～2027/08/31');
    expect(card.daysLeft(taipei(2027, 8, 30, 12)), '還剩 2 天');
    expect(card.daysLeft(taipei(2027, 9, 1)), '');
    expect(card.actions['voucher']!.usable, isFalse);
    expect(card.changes.single, (label: '退租申請', status: '審核中'));
    expect(
      ParkingVehicle.fromJson(ParkingKind.car, {
        'status': 'rejected',
        'memo': '行照模糊',
      }).rejection,
      '行照模糊',
    );
  });

  test('renewals and new applications pass the rules page first', () {
    expect(
      ParkingKind.scooter.throughRules('/parking/scooter/application'),
      '/rules?type=S&return=%2Fparking%2Fscooter%2Fapplication',
    );
  });

  test('the portal grants the parking tile its own GUID', () async {
    final wire = ParkingWire((r) {
      if (r.path == '/SSO/API/AppList/allApps') {
        return (
          200,
          [
            {
              'PKID': 156,
              'SYSURL': '',
              'GrantBound': false,
              'Children': [
                {
                  'PKID': 157,
                  'SYSURL': 'https://ccsys1.niu.edu.tw/ParkingV2/login?',
                  'GrantBound': true,
                },
              ],
            },
          ],
          const <String, List<String>>{},
        );
      }
      return (200, {'guid': 'g-157'}, const <String, List<String>>{});
    });
    final http = schoolClient('https://ccsys1.niu.edu.tw')
      ..httpClientAdapter = wire;
    final guid = await SsoApiClient(http).grantedGuid('tok', parkingAddress);
    expect(guid, 'g-157');
    expect(wire.requests.last.method, 'POST');
    expect(wire.requests.last.path, '/SSO/API/GUID/grant/157');
    expect(wire.requests.last.headers['Cookie'], 'niu_sso_at=tok');
  });

  test('signs in with the GUID and reads with the cookie it set', () async {
    final wire = ParkingWire((r) {
      if (r.path.endsWith('/auth/sso-exchange')) {
        return (
          200,
          {'role': 'Student'},
          {
            'set-cookie': [
              'pms_auth=abc; path=/ParkingV2; httponly',
              'XSRF-TOKEN=x; path=/',
            ],
          },
        );
      }
      return (200, {'ok': r.path}, const <String, List<String>>{});
    });
    final client = ParkingClient(
      http: schoolClient('https://ccsys1.niu.edu.tw')..httpClientAdapter = wire,
    );
    await client.signIn('g');
    expect(jsonDecode(wire.bodies.single), {'guid': 'g'});
    final overview = await client.overview();
    expect(wire.requests.skip(1).map((r) => r.path), [
      '/ParkingV2/API/parking/scooter-applications/me',
      '/ParkingV2/API/parking/scooter-applications/init',
      '/ParkingV2/API/parking/car/me',
      '/ParkingV2/API/parking/car-applications/init',
    ]);
    expect(wire.requests.last.headers['Cookie'], 'pms_auth=abc; XSRF-TOKEN=x');
    expect(overview.raw['car'], {'ok': '/ParkingV2/API/parking/car/me'});
  });

  test('an account the parking system does not know says so', () async {
    final client = ParkingClient(
      http: schoolClient('https://ccsys1.niu.edu.tw')
        ..httpClientAdapter = ParkingWire(
          (_) => (
            404,
            {'code': 'SSO_ACCOUNT_NOT_FOUND'},
            const <String, List<String>>{},
          ),
        ),
    );
    expect(
      () => client.signIn('g'),
      throwsA(
        isA<ParkingException>().having(
          (e) => e.message,
          'message',
          '停車系統查無你的帳號',
        ),
      ),
    );
  });

  testWidgets('shows the space and switches to cars', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: NiuTheme.light,
        home: ParkingScreen(
          load: () async => ParkingOverview(DemoData.parking),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('ABC-1234'), findsWidgets);
    expect(find.text('使用中'), findsOneWidget);
    expect(find.text('繳費單'), findsOneWidget);
    expect(find.text('車籍變更'), findsOneWidget);
    expect(find.text('續約'), findsNothing);

    await tester.tap(find.text('汽車'));
    await tester.pumpAndSettle();
    expect(find.text('申請登記期已截止'), findsOneWidget);
    expect(find.text('目前沒有汽車車位或審核中的申請。'), findsOneWidget);
    expect(find.textContaining('申請汽車停車位'), findsNothing);
  });

  testWidgets('a new application is offered while open', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: NiuTheme.light,
        home: ParkingScreen(load: () async => real),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('申請機車停車位'), findsOneWidget);
    expect(find.text('受理中'), findsOneWidget);
  });
}
