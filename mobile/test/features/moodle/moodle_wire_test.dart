import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:niu_mobile/core/network/device_user_agent.dart';
import 'package:niu_mobile/core/network/school_clients.dart';
import 'package:niu_mobile/features/moodle/moodle_repository.dart';
import 'package:niu_mobile/features/moodle/attendance/attendance_repository.dart';
import 'package:niu_mobile/features/library/library_repository.dart';
import '../../support/fakes.dart';

void main() {
  MoodleRepository repo(WireAdapter adapter) {
    final dio = schoolClient('https://euni.niu.edu.tw')
      ..httpClientAdapter = adapter;
    return MoodleRepository(
      MoodleApiClient(dio),
      const MoodleSession(account: 'b123', token: 'secret', userId: 7),
    );
  }

  Map<String, String> form(RequestOptions r) =>
      Uri.splitQueryString(r.extra['wireBody'] as String);
  test('login form preserves plus and credentials stay out of URL', () async {
    final adapter = WireAdapter(
      (r) => r.path == '/login/token.php'
          ? {'token': 't', 'privatetoken': 'p'}
          : {'userid': 17, 'username': 'a+b'},
    );
    final api = MoodleApiClient(
      schoolClient('https://euni.niu.edu.tw')..httpClientAdapter = adapter,
    );
    final session = await MoodleRepository.login(api, 'a+b', 'p+&=密碼');
    expect(form(adapter.requests.first)['password'], 'p+&=密碼');
    expect(adapter.requests.first.uri.query, isEmpty);
    expect(session.session.userId, 17);
    expect(session.session.privateToken, 'p');
  });
  test('read uses exact Moodle array keys and user ID', () async {
    final adapter = WireAdapter((r) => {'usergrades': []});
    await repo(adapter).grades(31);
    expect(form(adapter.requests.single), containsPair('userid', '7'));
    expect(form(adapter.requests.single), containsPair('courseid', '31'));
    expect(
      form(adapter.requests.single)['wsfunction'],
      'gradereport_user_get_grade_items',
    );
    expect(adapter.requests.single.method, 'POST');
  });
  test('web autologin keeps private token in encoded POST body', () async {
    final adapter = WireAdapter((_) => {'key': 'one-time-key'});
    final repository = MoodleRepository(
      MoodleApiClient(
        schoolClient('https://euni.niu.edu.tw')..httpClientAdapter = adapter,
      ),
      const MoodleSession(
        account: 'b123',
        token: 't',
        userId: 7,
        privateToken: 'p+&=',
      ),
    );
    final target = Uri.parse(
      'https://euni.niu.edu.tw/mod/attendance/view.php?id=4',
    );
    final entry = await repository.webUri(target);
    final request = adapter.requests.single;
    expect(request.method, 'POST');
    expect(form(request)['privatetoken'], 'p+&=');
    expect(request.uri.queryParameters.containsKey('privatetoken'), false);
    expect(entry.queryParameters['urltogo'], '$target');
    expect(entry.queryParameters['key'], 'one-time-key');
    expect(entry.toString(), isNot(contains('privatetoken')));
  });
  test('save sends bracketed plugin key exactly once on rejection', () async {
    final adapter = WireAdapter(
      (r) => {'exception': 'moodle_exception', 'message': 'rejected'},
    );
    await expectLater(
      repo(adapter).save(12, 99),
      throwsA(isA<SchoolApiException>()),
    );
    expect(adapter.requests, hasLength(1));
    expect(
      form(adapter.requests.single)['plugindata[files_filemanager]'],
      '99',
    );
    expect(form(adapter.requests.single)['assignmentid'], '12');
  });
  test('uncertain submission network outcome is not retried', () async {
    final adapter = WireAdapter(
      (r) => DioException(
        requestOptions: r,
        type: DioExceptionType.receiveTimeout,
      ),
    );
    await expectLater(
      repo(adapter).submit(12, acceptStatement: true),
      throwsA(isA<DioException>()),
    );
    expect(adapter.requests, hasLength(1));
    expect(form(adapter.requests.single)['acceptsubmissionstatement'], '1');
  });
  test('draft string/map variants parsed with one allocation', () async {
    for (final value in [
      '56',
      {'itemid': '56'},
    ]) {
      final adapter = WireAdapter((_) => value);
      expect(await repo(adapter).draft(), 56);
      expect(adapter.requests, hasLength(1));
    }
  });
  test('upload uses Moodle multipart and saves only confirmed draft', () async {
    final adapter = WireAdapter((r) {
      if (r.path == '/webservice/upload.php') {
        return [
          {'itemid': 61, 'filename': 'work.txt'},
        ];
      }
      final f = form(r)['wsfunction'];
      return f == 'core_files_get_unused_draft_itemid' ? 60 : [];
    });
    await repo(adapter).uploadFiles(12, [
      (name: 'work.txt', bytes: [65, 66]),
    ]);
    expect(adapter.requests, hasLength(3));
    final upload = adapter.requests[1];
    expect(
      upload.extra['wireBody'],
      contains('name="file_1"; filename="work.txt"'),
    );
    expect(upload.extra['wireBody'], contains('name="itemid"\r\n\r\n60'));
    expect(upload.uri.query, isEmpty);
    expect(form(adapter.requests.last)['plugindata[files_filemanager]'], '61');
  });
  test('ambiguous upload never triggers second upload or save', () async {
    final adapter = WireAdapter(
      (r) => r.path == '/webservice/upload.php' ? [] : 60,
    );
    await expectLater(
      repo(adapter).uploadFiles(12, [
        (name: 'work.txt', bytes: [65]),
      ]),
      throwsFormatException,
    );
    expect(adapter.requests, hasLength(2));
  });
  test('malformed courses are not reported as empty success', () async {
    await expectLater(
      repo(WireAdapter((_) => {'unexpected': []})).courses(),
      throwsFormatException,
    );
  });
  test('logout invalidation blocks subsequent reads and mutations', () async {
    final adapter = WireAdapter((_) => []);
    final repository = repo(adapter);
    await repository.invalidate();
    await expectLater(repository.courses(), throwsStateError);
    await expectLater(
      repository.submit(12, acceptStatement: true),
      throwsStateError,
    );
    expect(adapter.requests, isEmpty);
  });
  test('warnings reject mutation success', () async {
    await expectLater(
      repo(
        WireAdapter(
          (_) => [
            {'warningcode': 'bad'},
          ],
        ),
      ).save(1, 2),
      throwsA(isA<SchoolApiException>()),
    );
  });
  test('file token is constrained to the exact HTTPS Moodle origin', () {
    final repository = repo(WireAdapter((_) => []));
    expect(
      repository.fileUri('https://euni.niu.edu.tw/pluginfile.php/3/a.pdf').path,
      '/webservice/pluginfile.php/3/a.pdf',
    );
    expect(
      () => repository.fileUri(
        'https://euni.niu.edu.tw.evil.test/pluginfile.php',
      ),
      throwsFormatException,
    );
    expect(
      () => repository.fileUri('http://euni.niu.edu.tw/pluginfile.php'),
      throwsFormatException,
    );
  });
  test('attendance legacy statusses and missing status remain pending', () {
    final records = AttendanceRepository.parseApi({
      'sessions': [
        {'id': 1, 'sessdate': 100, 'statusid': 2},
        {'id': 2, 'sessdate': 200},
      ],
      'statusses': [
        {'id': 2, 'description': '缺席', 'grade': 0},
      ],
    });
    expect(records.first.status, AttendanceStatus.pending);
    expect(records.last.status, AttendanceStatus.absent);
    expect(attendanceStatus('請假'), AttendanceStatus.leave);
    expect(
      () => AttendanceRepository.parseApi({'sessions': 'bad'}),
      throwsFormatException,
    );
  });
  test('attendance HTML login and unrelated tables are parsing errors', () {
    expect(
      () => AttendanceRepository.parseHtml(
        '<form><input name="password"></form>',
      ),
      throwsFormatException,
    );
    expect(
      () => AttendanceRepository.parseHtml(
        '<table><tr><td>hello</td></tr></table>',
      ),
      throwsFormatException,
    );
    final records = AttendanceRepository.parseHtml(
      '<table><tr><th>日期</th></tr><tr><td class="datecol">2026年9月1日</td><td>課程</td><td>尚未點名</td></tr></table>',
    );
    expect(records.single.status, AttendanceStatus.pending);
  });
  test('a shared link is found inside a classmate\'s message', () {
    const link =
        'https://euni.niu.edu.tw/mod/attendance/attendance.php?qrpass=RAjWP5gHWP6P6Jg&sessid=3032';
    for (final text in [
      link,
      '  $link\n',
      '點名連結：$link 快點',
      '「$link」',
      'euni.niu.edu.tw/mod/attendance/attendance.php?qrpass=RAjWP5gHWP6P6Jg&sessid=3032',
    ]) {
      expect('${attendanceLink(text)}', link, reason: text);
    }
    for (final text in [
      '',
      'http://euni.niu.edu.tw/mod/attendance/attendance.php?qrpass=a&sessid=1',
      'https://example.org/mod/attendance/attendance.php?qrpass=a&sessid=1',
      'https://euni.niu.edu.tw/mod/attendance/attendance.php?qrpass=a&sessid=0',
      'https://euni.niu.edu.tw/mod/attendance/attendance.php?qrpass=a&sessid=1&next=https://x',
      'https://euni.niu.edu.tw/my/',
    ]) {
      expect(attendanceLink(text), isNull, reason: text);
    }
  });
  test('QR rejects extra keys, duplicate keys and foreign origins', () {
    const url =
        'https://euni.niu.edu.tw/mod/attendance/attendance.php?qrpass=a%2Bb&sessid=5';
    expect(attendanceQr(url)!.queryParameters['qrpass'], 'a+b');
    expect(attendanceQr('$url&sessid=5'), isNull);
    expect(attendanceQr('$url&redirect=x'), isNull);
    expect(
      attendanceQr(url.replaceFirst('euni.niu.edu.tw', 'evil.test')),
      isNull,
    );
    expect(attendanceQr(url.replaceFirst('https:', 'http:')), isNull);
  });
  test('quick check-in QR links are accepted and normalized', () {
    const code =
        'niuq1.1796257233.56f561af77355f29799cd0f458ace2a9b3196e62e20cc325e6baef99ec3b6002';
    const link =
        'https://euni.niu.edu.tw/local/niuattendancequick/qrcheckin.php?sessionid=4500&code=$code';
    expect('${attendanceQr(link)}', link);
    expect(isQuickCheckIn(attendanceQr(link)!), isTrue);
    expect('${attendanceLink('掃這個 $link 。')}', link);
    expect(attendanceQr('$link&sessionid=1'), isNull);
    expect(attendanceQr(link.replaceFirst('4500', '0')), isNull);
    expect(
      attendanceQr(
        'https://euni.niu.edu.tw/local/niuattendancequick/qrdisplay.php?sessionid=4500',
      ),
      isNull,
    );
    expect(attendanceQr('$link#x'), isNull);
    expect(attendanceQr(link.replaceFirst('qrcheckin', '../x')), isNull);
    // GPS＋QR codes open the plugin's GPS page with the scanned code; the
    // GPS-only page (no code) is reached from the Attendance activity.
    expect(attendanceQr(link.replaceFirst('qrcheckin', 'checkin')), isNotNull);
    expect(
      attendanceQr(
        'https://euni.niu.edu.tw/local/niuattendancequick/checkin.php?sessionid=4500',
      ),
      isNull,
    );
    expect(attendanceQr(link.replaceFirst('euni.', 'evil.')), isNull);
  });
  test('quick check-in pages map to confirm, waiting and expired', () {
    final original = attendanceQr(
      'https://euni.niu.edu.tw/local/niuattendancequick/qrcheckin.php?sessionid=4500&code=niuq1.1.ab',
    )!;
    AttendanceOutcome page(String body) => attendanceOutcome(
      original: original,
      response: original,
      body: body,
      notifications: '',
      hasForm: false,
    );
    expect(
      page('確認 QR code 簽到\n系統已驗證您掃描的是目前有效的 QR code。請等待 3 秒後確認簽到。'),
      AttendanceOutcome.requiresAction,
    );
    expect(
      page('簽到已暫存\n您已通過本次驗證。若被抽中，畫面會自動切換至複核碼。'),
      AttendanceOutcome.pending,
    );
    expect(page('現場隨機複核\n請立即向教師出示'), AttendanceOutcome.requiresAction);
    expect(page('GPS 定位簽到\n請允許瀏覽器取得目前位置'), AttendanceOutcome.requiresAction);
    expect(
      page('此 QR code 已失效，請重新掃描教師目前顯示的 QR code。'),
      AttendanceOutcome.expired,
    );
    expect(page('簽到已暫存\n簽到已寫入 Attendance。'), AttendanceOutcome.recorded);
    expect(page('已通過 GPS 範圍驗證並完成簽到。'), AttendanceOutcome.recorded);
    expect(page('您距離教師設定位置約 120 公尺，超出允許的 50 公尺範圍。'), AttendanceOutcome.failed);
    expect(page('本次點名尚未開放、已結束，或您目前無法自助簽到。'), AttendanceOutcome.failed);
    expect(page('教師未通過本次現場複核'), AttendanceOutcome.failed);
    expect(page(''), AttendanceOutcome.unknown);
    expect(
      attendanceOutcome(
        original: original,
        response: original,
        body: '',
        notifications: '',
        hasForm: false,
        errorCodes: ['qrtokenexpired'],
      ),
      AttendanceOutcome.expired,
    );
  });
  test('attendance success requires explicit notification on module view', () {
    final original = attendanceQr(
      'https://euni.niu.edu.tw/mod/attendance/attendance.php?qrpass=abc&sessid=5',
    )!;
    final view = Uri.parse(
      'https://euni.niu.edu.tw/mod/attendance/view.php?id=17',
    );
    AttendanceOutcome classify({
      Uri? response,
      String body = '',
      String notice = '',
      bool form = false,
      List<String> codes = const [],
    }) => attendanceOutcome(
      original: original,
      response: response ?? view,
      body: body,
      notifications: notice,
      hasForm: form,
      errorCodes: codes,
    );
    const recorded = 'Your attendance in this session has been recorded';
    expect(classify(body: recorded), AttendanceOutcome.unknown);
    expect(classify(notice: recorded), AttendanceOutcome.recorded);
    expect(
      classify(notice: recorded, form: true),
      AttendanceOutcome.requiresAction,
    );
    expect(
      classify(notice: recorded, codes: ['qr_cookie_error']),
      AttendanceOutcome.expired,
    );
    expect(classify(notice: recorded, body: '密碼錯誤'), AttendanceOutcome.failed);
    expect(
      classify(response: original, body: 'attendance has already been set'),
      AttendanceOutcome.alreadyRecorded,
    );
    expect(
      classify(body: 'attendance has already been set'),
      AttendanceOutcome.unknown,
    );
    expect(
      classify(
        response: Uri.parse('https://evil.test/mod/attendance/view.php?id=1'),
        notice: recorded,
      ),
      AttendanceOutcome.unknown,
    );
  });
  test('library number endpoint JSON account is normalized', () async {
    final adapter = WireAdapter((_) => {'no': ''});
    final repository = LibraryRepository(
      schoolClient('https://sso.niu.edu.tw')..httpClientAdapter = adapter,
      token: (account) => account == 'b123' ? 'fixture-token' : null,
      ticket: (token) async => 'ticket-for-$token',
    );
    await expectLater(
      repository.image(' B123 ', LibraryCodeKind.entrance),
      throwsFormatException,
    );
    final request = adapter.requests.single;
    expect(request.path, '/QRCode/Number/');
    expect(request.headers['Authorization'], 'Bearer ticket-for-fixture-token');
    expect(jsonDecode(request.extra['wireBody'] as String), {
      'role': 'student',
      'acnt': 'b123',
    });
    expect(request.uri.query, isEmpty);
  });

  test('library codes need the SSO token of the same account', () async {
    final adapter = WireAdapter((_) => throw StateError('unexpected request'));
    final repository = LibraryRepository(
      schoolClient('https://sso.niu.edu.tw')..httpClientAdapter = adapter,
      token: (account) => account == 'other' ? 'fixture-token' : null,
      ticket: (_) async => throw StateError('unexpected ticket'),
    );
    for (final kind in LibraryCodeKind.values) {
      await expectLater(
        repository.image('b123', kind),
        throwsA(isA<LibraryLoginRequired>()),
      );
    }
    expect(adapter.requests, isEmpty);
  });
  test('a rejected library token asks for a new login', () async {
    final rejected = <String>[];
    final adapter = WireAdapter(
      (request) => DioException.badResponse(
        statusCode: 401,
        requestOptions: request,
        response: Response(requestOptions: request, statusCode: 401),
      ),
    );
    final repository = LibraryRepository(
      schoolClient('https://sso.niu.edu.tw')..httpClientAdapter = adapter,
      token: (_) => 'fixture-token',
      ticket: (_) async => 'fixture-ticket',
      onRejected: rejected.add,
    );
    await expectLater(
      repository.image('b123', LibraryCodeKind.borrowing),
      throwsA(isA<LibraryLoginRequired>()),
    );
    expect(adapter.requests.single.path, '/QRCode/Create/Barcode');
    expect(rejected, ['fixture-token']);
  });

  test('the QRCode ticket comes from the portal cookie', () async {
    final adapter = WireAdapter((_) => {'Ticket': 'fixture-ticket'});
    final sso = SsoApiClient(
      schoolClient('https://ccsys1.niu.edu.tw')..httpClientAdapter = adapter,
    );
    expect(await sso.qrCodeTicket('fixture-token'), 'fixture-ticket');
    final request = adapter.requests.single;
    expect(request.method, 'POST');
    expect(request.path, '/SSO/API/Authorization/qrcode-ticket');
    expect(request.headers['Cookie'], 'niu_sso_at=fixture-token');
    expect(request.headers['Origin'], 'https://ccsys1.niu.edu.tw');
    expect(request.headers['User-Agent'], await DeviceUserAgent.current);
    expect(request.headers.containsKey('Authorization'), false);

    final rejected = <String>[];
    final repository = LibraryRepository(
      schoolClient('https://sso.niu.edu.tw')
        ..httpClientAdapter = WireAdapter((_) => throw StateError('no call')),
      token: (_) => 'fixture-token',
      ticket: (_) async => throw DioException.badResponse(
        statusCode: 401,
        requestOptions: RequestOptions(),
        response: Response(requestOptions: RequestOptions(), statusCode: 401),
      ),
      onRejected: rejected.add,
    );
    await expectLater(
      repository.image('b123', LibraryCodeKind.entrance),
      throwsA(isA<LibraryLoginRequired>()),
    );
    expect(rejected, ['fixture-token']);
  });
}
