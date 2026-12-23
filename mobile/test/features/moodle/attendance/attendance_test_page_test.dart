import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:niu_mobile/features/moodle/attendance/attendance_repository.dart';
import 'package:niu_mobile/features/moodle/attendance/attendance_result_screen.dart';
import 'package:niu_mobile/features/moodle/moodle_demo.dart';

void main() {
  const quick =
      'https://niu-life.app/attendance-test/qrcheckin?sessionid=1&code=test.1798040000.confirm';
  const classic =
      'https://niu-life.app/attendance-test/attendance?qrpass=test.1798040000.recorded&sessid=1';

  test('the scanner takes rehearsal codes and nothing else from the site', () {
    expect('${scannedAttendance(quick)}', quick);
    expect('${scannedAttendance(classic)}', classic);
    expect('${attendanceLink('試試看 $quick 。')}', quick);
    for (final other in [
      quick.replaceFirst('niu-life.app', 'niu-life.app.evil.test'),
      quick.replaceFirst('niu-life.app', 'user@niu-life.app'),
      quick.replaceFirst('https', 'http'),
      // Only the test page's own codes.
      quick.replaceFirst('test.', 'niuq1.'),
      quick.replaceFirst('qrcheckin', 'other'),
      'https://niu-life.app/attendance-test',
      'https://niu-life.app/plan?t=1152&c=A19S67YX',
    ]) {
      expect(scannedAttendance(other), isNull, reason: other);
    }
    // It is not a M 園區 link anywhere else in the app.
    expect(attendanceQr(quick), isNull);
  });

  test('test pages are judged like the pages they stand for', () {
    AttendanceOutcome on(
      String target,
      String body, {
      String? at,
      String notice = '',
      bool form = false,
    }) => attendanceOutcome(
      original: Uri.parse(target),
      response: Uri.parse(at ?? target),
      body: body,
      notifications: notice,
      hasForm: form,
    );
    // The wording of src/scripts/attendance-test/student.ts in niu-life-site.
    expect(
      on(quick, '確認 QR code 簽到 請等待 3 秒後確認簽到。 確認簽到'),
      AttendanceOutcome.requiresAction,
    );
    expect(on(quick, '簽到已暫存'), AttendanceOutcome.pending);
    expect(on(quick, '現場隨機複核 1234'), AttendanceOutcome.requiresAction);
    expect(on(quick, '簽到已寫入 Attendance（測試）'), AttendanceOutcome.recorded);
    expect(on(quick, '教師已確認現場複核，出席紀錄已完成（測試）'), AttendanceOutcome.recorded);
    expect(on(quick, '此 QR code 已失效（測試）'), AttendanceOutcome.expired);
    expect(on(quick, '本次點名尚未開放、已結束'), AttendanceOutcome.failed);
    expect(on(classic, '自我標記已被禁用（測試）'), AttendanceOutcome.failed);
    expect(on(classic, '您的出席已被標記為：出席（測試）'), AttendanceOutcome.alreadyRecorded);
    expect(on(classic, '', form: true), AttendanceOutcome.requiresAction);
    const saved = '您在此上課時段的出席已被記錄（測試）';
    const view = 'https://niu-life.app/attendance-test/view?id=1';
    expect(
      on(classic, saved, at: view, notice: saved),
      AttendanceOutcome.recorded,
    );
    // A test page can never settle a real check-in, nor the other way round.
    const real =
        'https://euni.niu.edu.tw/mod/attendance/attendance.php?qrpass=a&sessid=5';
    expect(on(real, saved, at: view, notice: saved), AttendanceOutcome.unknown);
    expect(
      on(
        classic,
        saved,
        at: 'https://euni.niu.edu.tw/mod/attendance/view.php?id=1',
        notice: saved,
      ),
      AttendanceOutcome.unknown,
    );
  });

  testWidgets('a real check-in in the review demo carries no test label', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AttendanceResultScreen(
          repository: DemoMoodleRepository(),
          target: attendanceQr(
            'https://euni.niu.edu.tw/mod/attendance/attendance.php?qrpass=a&sessid=5',
          )!,
        ),
      ),
    );
    await tester.pump();
    expect(find.text('點名結果'), findsOneWidget);
    expect(find.textContaining('這是測試'), findsNothing);
  });
}
