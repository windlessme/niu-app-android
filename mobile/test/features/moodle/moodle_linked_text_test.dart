import 'package:flutter_test/flutter_test.dart';
import 'package:niu_mobile/features/moodle/moodle_linked_text.dart';

void main() {
  test('anchors keep their address and bare addresses become links', () {
    final runs = linkedRuns(
      '<p>自評問卷，填寫網址： https://forms.gle/abc123</p>'
      '<p>文本請見<a href="https://www.dropbox.com/s/x.pdf">這裡</a>。</p>',
    );
    expect(
      [
        for (final r in runs)
          if (r.url != null) (r.text, r.url),
      ],
      [
        ('https://forms.gle/abc123', 'https://forms.gle/abc123'),
        ('這裡', 'https://www.dropbox.com/s/x.pdf'),
      ],
    );
    expect(
      runs.map((r) => r.text).join(),
      '自評問卷，填寫網址： https://forms.gle/abc123\n文本請見這裡。',
    );
  });

  test('a link stops at Chinese punctuation', () {
    final runs = linkedRuns('請到 https://euni.niu.edu.tw/mod/forum。謝謝');
    expect(
      runs.where((r) => r.url != null).single.url,
      'https://euni.niu.edu.tw/mod/forum',
    );
  });

  test('only web links are linked', () {
    final runs = linkedRuns(
      '<a href="javascript:alert(1)">x</a> <a href="mailto:a@b.c">信</a>',
    );
    expect(runs.where((r) => r.url != null), isEmpty);
  });
}
