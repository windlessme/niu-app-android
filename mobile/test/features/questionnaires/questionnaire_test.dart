import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:niu_mobile/core/network/school_clients.dart';
import 'package:niu_mobile/core/time/campus_date.dart';
import 'package:niu_mobile/features/academic_calendar/calendar_providers.dart';
import 'package:niu_mobile/features/academic_calendar/calendar_repository.dart';
import 'package:niu_mobile/features/questionnaires/questionnaire_client.dart';
import 'package:niu_mobile/features/questionnaires/questionnaire_form.dart';
import 'package:niu_mobile/features/questionnaires/questionnaire_form_screen.dart';
import 'package:niu_mobile/features/questionnaires/questionnaire_screen.dart';
import 'package:niu_mobile/shared/shared.dart';

import '../parking/parking_test.dart' show ParkingWire;

String fixture(String name) =>
    File('test/fixtures/questionnaires/$name.html').readAsStringSync();

final formAddress = Uri.parse(
  'https://ccsys.niu.edu.tw/TAQnr/Q001.aspx?id=7A21E5F0',
);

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

/// Serves HTML by path, like the questionnaire site.
class SiteWire implements HttpClientAdapter {
  SiteWire(this.reply);
  final (int, String, Map<String, List<String>>) Function(
    RequestOptions request,
    String body,
  )
  reply;
  final requests = <(RequestOptions, String)>[];
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final body = requestStream == null
        ? ''
        : utf8.decode(await requestStream.expand((c) => c).toList());
    requests.add((options, body));
    final (status, html, headers) = reply(options, body);
    return ResponseBody.fromString(
      html,
      status,
      headers: {
        Headers.contentTypeHeader: ['text/html; charset=utf-8'],
        ...headers,
      },
    );
  }

  @override
  void close({bool force = false}) {}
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

  test('each questionnaire stays on its own site', () {
    expect(
      Questionnaire.teaching.allows(
        Uri.parse('https://ccsys.niu.edu.tw/qnr/sso.aspx?GUID=1'),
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

  test('the lists, as the school showed them in 2026-12', () {
    final ta = parseQuestionnaireList(
      fixture('ta_list'),
      Uri.parse('https://ccsys.niu.edu.tw/TAQnr/QnrList.aspx'),
      Questionnaire.assistant,
    );
    expect(ta, hasLength(6));
    expect(ta.first.title, '計算機概論');
    expect(ta.first.subtitle, '教學助理 助教甲');
    expect(ta.first.done, isFalse);
    expect(
      ta.first.link,
      Uri.parse('https://ccsys.niu.edu.tw/TAQnr/Q001.aspx?id=7A21E5F0'),
    );
    expect(ta[4].done, isTrue);
    expect(ta[4].link, isNull);

    final teaching = parseQuestionnaireList(
      fixture('teaching_list'),
      Uri.parse('https://ccsys.niu.edu.tw/Qnr/StdSeleList.aspx'),
      Questionnaire.teaching,
    );
    expect(teaching, hasLength(9));
    expect(teaching.first.title, '體育 一');
    expect(teaching.first.subtitle, '大學資工1・G5PH000076');
    expect(teaching.every((e) => e.done), isTrue);
  });

  test('the first page asks whether there was an assistant', () {
    final form = QuestionnaireForm.parse(fixture('ta_form_start'), formAddress);
    expect(form.details.map((d) => d.label), ['開課單位', '授課教師', '課程名稱', '助教姓名']);
    expect(form.details.last.value, '助教甲');
    final q = form.questions.single as ChoiceQuestion;
    expect(q.options.map((o) => o.value), ['1', '0']);
    expect(q.initial, isNull);
    expect(form.submit?.value, '送出');
    expect(form.action, formAddress);
  });

  test('the full form, answered and posted back', () {
    final form = QuestionnaireForm.parse(fixture('ta_form_full'), formAddress);
    expect(form.sections.map((s) => s.title), [
      '第一部分:協助情形',
      '一、教學助理(TA)教學輔導整體評估',
      '二、教學助理(TA)專業能力',
      '三、教學助理(TA)整體評估',
      '第三部分:開放式意見',
    ]);
    expect(form.questions, hasLength(11));
    final multi = form.questions.whereType<MultiQuestion>().single;
    expect(multi.options, hasLength(6));
    expect(multi.options[4].value, '社交平台');
    final scale = form.questions.whereType<ChoiceQuestion>().elementAt(1);
    expect(scale.options.first, (value: '5', label: '非常同意'));
    expect(form.submit?.value, '確認送出');

    final answers = QuestionnaireAnswers()..adopt(form);
    expect(answers.choices[r'ctl00$ContentPlaceHolder1$DP01'], '1');
    expect(form.missing(answers), hasLength(8));
    for (final q in form.questions.whereType<ChoiceQuestion>()) {
      answers.choices[q.key] = q.options.first.value;
    }
    answers.checked[multi.key] = {multi.options[2].name};
    answers.texts[r'ctl00$ContentPlaceHolder1$TB51'] = '謝謝';
    expect(form.missing(answers), isEmpty);

    final body = form.payload(answers, form.submit!);
    expect(body[r'ctl00$ContentPlaceHolder1$q7'], '5');
    expect(body[r'ctl00$ContentPlaceHolder1$pipeline$2'], '實驗或課堂練習');
    expect(body.containsKey(r'ctl00$ContentPlaceHolder1$pipeline$0'), isFalse);
    expect(body[r'ctl00$ContentPlaceHolder1$TB51'], '謝謝');
    expect(body[r'ctl00$ContentPlaceHolder1$TB_TANAME'], '助教甲');
    expect(body['__VIEWSTATE'], 'STATE');
    expect(body[r'ctl00$ContentPlaceHolder1$Button1'], '確認送出');
    expect(body.containsKey(r'ctl00$ContentPlaceHolder1$Button2'), isFalse);
  });

  test('a page alert is read for the student', () {
    expect(
      questionnaireAlert("<script>swal('密碼錯誤', '', 'error');</script>"),
      '密碼錯誤',
    );
    expect(questionnaireAlert('<p>none</p>'), isNull);
  });

  test('signs in, opens a course, and the list confirms it was sent', () async {
    var sent = false;
    final wire = SiteWire((r, body) {
      final path = r.uri.path;
      if (path == '/TAQnr/index.aspx' && r.method == 'GET') {
        return (200, fixture('ta_login'), const {});
      }
      if (path == '/TAQnr/index.aspx') {
        return (
          302,
          '',
          {
            'location': ['QnrList.aspx'],
            'set-cookie': ['ASP.NET_SessionId=s1; path=/; HttpOnly'],
          },
        );
      }
      if (path == '/TAQnr/QnrList.aspx') {
        final list = fixture('ta_list');
        return (
          200,
          sent
              ? list.replaceFirst(
                  RegExp(r'<a href=Q001\.aspx\?id=7A21E5F0>.*?</a>'),
                  '已填畢',
                )
              : list,
          const {},
        );
      }
      if (path == '/TAQnr/Q001.aspx' && r.method == 'GET') {
        return (200, fixture('ta_form_start'), const {});
      }
      if (body.contains('Button2')) {
        return (200, fixture('ta_form_full'), const {});
      }
      sent = true;
      return (200, fixture('ta_form_full'), const {});
    });
    final client = QuestionnaireClient(
      Questionnaire.assistant,
      http: schoolClient('https://ccsys.niu.edu.tw')..httpClientAdapter = wire,
    );
    await client.signInWithPassword('B0000000', 'p&w');
    final login = wire.requests[1];
    expect(login.$2, contains('PWD=p%26w'));
    expect(login.$2, contains('Account=B0000000'));
    expect(client.cookies, {'ASP.NET_SessionId': 's1'});

    final entry = (await client.entries()).first;
    final start = await client.open(entry);
    expect(
      wire.requests.last.$1.headers['Referer'],
      'https://ccsys.niu.edu.tw/TAQnr/QnrList.aspx',
    );
    final answers = QuestionnaireAnswers()..adopt(start);
    answers.choices[start.questions.single.key] = '1';
    final next = await client.submit(entry, start, answers, start.submit!);
    expect(next, isA<QuestionnaireNext>());
    final full = (next as QuestionnaireNext).form;
    answers.adopt(full);
    expect(
      await client.submit(entry, full, answers, full.submit!),
      isA<QuestionnaireDone>(),
    );
    expect(wire.requests.last.$1.headers['Cookie'], 'ASP.NET_SessionId=s1');
  });

  test('a wrong password stays on the sign-in page', () async {
    final client = QuestionnaireClient(
      Questionnaire.assistant,
      http: schoolClient('https://ccsys.niu.edu.tw')
        ..httpClientAdapter = SiteWire(
          (r, _) => (
            200,
            r.method == 'GET'
                ? fixture('ta_login')
                : "${fixture('ta_login')}<script>swal('帳號或密碼錯誤');</script>",
            const {},
          ),
        ),
    );
    await expectLater(
      () => client.signInWithPassword('B0000000', 'x'),
      throwsA(
        isA<QuestionnaireException>().having(
          (e) => e.message,
          'message',
          '帳號或密碼錯誤',
        ),
      ),
    );
  });

  Future<void> pump(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          calendarRepositoryProvider.overrideWithValue(FakeCalendar()),
        ],
        child: MaterialApp(theme: NiuTheme.light, home: child),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('lists what is left, and asks for the password once', (
    tester,
  ) async {
    String? typed;
    await pump(
      tester,
      QuestionnaireScreen(
        now: DateTime.utc(2026, 12, 21, 4),
        load: (kind, {password}) async {
          if (kind == Questionnaire.teaching) {
            return (null, demoQuestionnaire(kind));
          }
          if (password == null) throw const QuestionnairePasswordNeeded();
          typed = password;
          return (null, demoQuestionnaire(kind));
        },
      ),
    );
    expect(find.text('填答中'), findsOneWidget);
    expect(find.text('12/14～1/4'), findsOneWidget);
    expect(find.text('還有 2 門要填'), findsOneWidget);
    expect(find.text('待填寫'), findsNWidgets(2));

    await tester.tap(find.text('教學助理問卷'));
    await tester.pumpAndSettle();
    expect(find.text('輸入校務系統密碼'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'secret');
    await tester.tap(find.text('登入問卷系統'));
    await tester.pumpAndSettle();
    expect(typed, 'secret');
    expect(find.text('還有 1 門要填'), findsOneWidget);
  });

  testWidgets('draws the form and points at what is missing', (tester) async {
    await pump(
      tester,
      QuestionnaireFormScreen(
        client: QuestionnaireClient(Questionnaire.assistant),
        entry: QuestionnaireEntry(
          title: '計算機概論',
          subtitle: '',
          done: false,
          link: formAddress,
        ),
        title: '教學助理問卷',
        form: QuestionnaireForm.parse(fixture('ta_form_full'), formAddress),
      ),
    );
    expect(find.text('助教甲'), findsOneWidget);
    expect(find.text('小組討論'), findsOneWidget);
    await tester.tap(find.text('確認送出'));
    await tester.pumpAndSettle();
    expect(find.text('還有 8 題沒有選'), findsOneWidget);
    expect(find.text('這題還沒有選'), findsWidgets);
  });

  testWidgets('a scale question takes one answer', (tester) async {
    final answers = QuestionnaireAnswers();
    const q = ChoiceQuestion('q1', '1.TA工作認真且態度良好', [
      (value: '5', label: '非常同意'),
      (value: '4', label: '同意'),
      (value: '3', label: '普通'),
    ], null);
    await tester.pumpWidget(
      MaterialApp(
        theme: NiuTheme.light,
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => QuestionCard(
              question: q,
              answers: answers,
              missing: false,
              onChanged: () => setState(() {}),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('同意'));
    await tester.pump();
    expect(answers.choices['q1'], '4');
    expect(
      tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '同意')).selected,
      isTrue,
    );
    await tester.tap(find.text('非常同意'));
    await tester.pump();
    expect(answers.choices['q1'], '5');
  });
}
