import 'package:flutter_test/flutter_test.dart';
import 'package:niu_mobile/features/moodle/assignment_rules.dart';

DateTime taipei(int y, int m, int d, [int h = 0, int min = 0]) =>
    DateTime.utc(y, m, d, h - 8, min);

Map<String, dynamic> assignment(
  Map<String, String> file, {
  DateTime? due,
  DateTime? cutoff,
}) => {
  'duedate': due == null ? 0 : due.millisecondsSinceEpoch ~/ 1000,
  'cutoffdate': cutoff == null ? 0 : cutoff.millisecondsSinceEpoch ~/ 1000,
  'configs': [
    for (final MapEntry(:key, :value) in file.entries)
      {
        'plugin': 'file',
        'subtype': 'assignsubmission',
        'name': key,
        'value': value,
      },
    {
      'plugin': 'comments',
      'subtype': 'assignsubmission',
      'name': 'enabled',
      'value': '1',
    },
  ],
};

void main() {
  final rules = AssignmentRules(
    assignment({
      'filetypeslist': '.pdf, .DOCX',
      'maxfilesubmissions': '2',
      'maxsubmissionsizebytes': '10485760',
    }),
  );

  test('limits read from the file submission configs', () {
    expect(rules.extensions, ['.pdf', '.docx']);
    expect(rules.summary, '可上傳 .pdf、.docx · 最多 2 個檔案 · 每個檔案 10 MB 以內');
  });

  test('wrong type, too many or too large files are caught', () {
    expect(rules.reject([(name: '報告.PDF', bytes: 100)]), isNull);
    expect(
      rules.reject([(name: 'photo.jpg', bytes: 100)]),
      'photo.jpg 不是這份作業接受的格式（.pdf、.docx）。',
    );
    expect(
      rules.reject([
        for (final n in ['a', 'b', 'c']) (name: '$n.pdf', bytes: 1),
      ]),
      '這份作業最多 2 個檔案，你選了 3 個。',
    );
    expect(
      rules.reject([(name: 'big.pdf', bytes: 20 << 20)]),
      'big.pdf 超過 10 MB。',
    );
  });

  test('type groups and no limits accept anything', () {
    expect(
      AssignmentRules(assignment({'filetypeslist': 'document'})).extensions,
      isEmpty,
    );
    expect(AssignmentRules(assignment({})).summary, isNull);
    expect(
      AssignmentRules(assignment({})).reject([(name: 'x.zip', bytes: 1)]),
      isNull,
    );
  });

  test('handing in late says so, and until when', () {
    final now = taipei(2026, 12, 21, 12);
    final late = AssignmentRules(
      assignment(
        {},
        due: taipei(2026, 12, 20, 23, 59),
        cutoff: taipei(2026, 12, 24),
      ),
    );
    expect(
      late.lateNotice(now),
      '已經超過截止時間（昨天（日）23:59），這次會記為遲交，12/23（三）24:00 之後就不能再交。',
    );
    expect(
      AssignmentRules(
        assignment({}, due: taipei(2026, 12, 22)),
      ).lateNotice(now),
      isNull,
    );
  });
}
