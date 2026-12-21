import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:niu_mobile/core/network/school_clients.dart';
import 'package:niu_mobile/core/time/campus_date.dart';
import 'package:niu_mobile/features/academic_calendar/calendar_providers.dart';
import 'package:niu_mobile/features/academic_calendar/calendar_repository.dart';
import 'package:niu_mobile/features/questionnaires/questionnaire_screen.dart';
import 'package:niu_mobile/shared/shared.dart';

import '../parking/parking_test.dart' show ParkingWire;

CalendarEvent event(String id, String title, String start, String end) =>
    CalendarEvent.fromJson({
      'id': id,
      'title': title,
      'startDate': start,
      'endDate': end,
      'category': 'academic',
      'sourceText': title,
    });

class FakeCalendar implements CalendarRepository {
  @override
  Future<List<int>> years() async => [115];
  @override
  Future<CalendarSnapshot> load(int year) async {
    if (year != 115) throw StateError('not published');
    return CalendarSnapshot(115, 1, [
      event('a', '期中教師教學評量調查', '2026-10-19', '2026-11-13'),
      event('b', '期末教師教學評量調查', '2026-12-14', '2027-01-04'),
      event('c', '網路初選', '2026-12-28', '2027-01-04'),
      event('d', '期中教師教學評量調查', '2027-04-08', '2027-04-30'),
    ]);
  }
}

void main() {
  test('the open survey period, else the next one', () async {
    final now = await questionnaireWindow(
      FakeCalendar(),
      CampusDate.parse('2026-12-21'),
    );
    expect(now?.title, '期末教師教學評量調查');
    final next = await questionnaireWindow(
      FakeCalendar(),
      CampusDate.parse('2027-01-05'),
    );
    expect(next?.start, CampusDate.parse('2027-04-08'));
  });

  test('each questionnaire stays on its own pages', () {
    expect(
      Questionnaire.teaching.allows(
        Uri.parse('https://ccsys.niu.edu.tw/Qnr/Answer.aspx?c=1'),
      ),
      isTrue,
    );
    expect(
      Questionnaire.teaching.allows(
        Uri.parse('https://ccsys.niu.edu.tw/TAQnr/index.aspx'),
      ),
      isFalse,
    );
    expect(
      Questionnaire.assistant.allows(
        Uri.parse('https://ccsys.niu.edu.tw/TAQnr/index.aspx'),
      ),
      isTrue,
    );
    expect(
      Questionnaire.assistant.allows(
        Uri.parse('http://ccsys.niu.edu.tw/TAQnr/index.aspx'),
      ),
      isFalse,
    );
  });

  test('the portal GUID is issued per account', () async {
    final wire = ParkingWire(
      (_) => (200, {'guid': 'g-1'}, const <String, List<String>>{}),
    );
    final http = schoolClient('https://ccsys1.niu.edu.tw')
      ..httpClientAdapter = wire;
    expect(await SsoApiClient(http).accountGuid('tok', 'B1234567'), 'g-1');
    expect(wire.requests.single.path, '/SSO/API/GUID/b1234567');
  });

  testWidgets('shows the period and both questionnaires', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          calendarRepositoryProvider.overrideWithValue(FakeCalendar()),
        ],
        child: MaterialApp(
          theme: NiuTheme.light,
          home: QuestionnaireScreen(now: DateTime.utc(2026, 12, 21, 4)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('填答中'), findsOneWidget);
    expect(find.text('12/14～1/4'), findsOneWidget);
    expect(find.text('填寫教師教學評量'), findsOneWidget);
    expect(find.text('填寫教學助理問卷'), findsOneWidget);
  });
}
