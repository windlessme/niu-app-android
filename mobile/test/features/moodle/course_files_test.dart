import 'package:flutter_test/flutter_test.dart';
import 'package:niu_mobile/features/moodle/course_files.dart';

void main() {
  Map<String, dynamic> file(String name, int modified, {int size = 2048}) => {
    'type': 'file',
    'filename': name,
    'fileurl': 'https://euni.niu.edu.tw/webservice/pluginfile.php/1/$name',
    'filesize': size,
    'timemodified': modified,
    'mimetype': 'application/pdf',
  };

  test('files come out of folders and materials, newest first', () {
    final files = CourseFile.from([
      {
        'modules': [
          {
            'modname': 'folder',
            'name': '第一週',
            'contents': [file('week1.pdf', 100), file('notes.pdf', 300)],
          },
          {
            'modname': 'resource',
            'name': '期中考解答',
            'contents': [file('mid.pdf', 200)],
          },
          {
            'modname': 'url',
            'name': '影片',
            'contents': [
              {'type': 'url', 'fileurl': 'https://youtu.be/x'},
            ],
          },
        ],
      },
    ]);
    expect(files.map((f) => f.name), ['notes.pdf', 'mid.pdf', 'week1.pdf']);
    expect(files.first.material, '第一週');
  });

  test('new within a week, dated in Taipei', () {
    final now = DateTime.utc(2026, 12, 21, 4); // 12:00 in Taipei
    final recent = CourseFile.from([
      {
        'modules': [
          {
            'modname': 'resource',
            'name': 'x',
            'contents': [
              file('a.pdf', now.millisecondsSinceEpoch ~/ 1000 - 86400),
            ],
          },
        ],
      },
    ]).single;
    expect(recent.isNew(now), isTrue);
    expect(CourseFile.dayLabel(recent.modified!, now), '昨天');
    expect(CourseFile.dayLabel(DateTime.utc(2026, 12, 14, 4), now), '12/14');
    expect(CourseFile.sizeLabel(2048), '2 KB');
    expect(CourseFile.sizeLabel(1610612), '1.5 MB');
  });
}
