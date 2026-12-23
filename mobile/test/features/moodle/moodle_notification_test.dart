import 'package:flutter_test/flutter_test.dart';
import 'package:niu_mobile/features/moodle/moodle_linked_text.dart';
import 'package:niu_mobile/features/moodle/moodle_notification_body.dart';

const _site = 'https://euni.niu.edu.tw';

/// The mail Moodle's forum builds around one post.
const _forum =
    '''
<html><head><title>討論區</title><style>.a{color:red}</style></head><body id="email">
<div class="navbar">
  <a target="_blank" href="$_site/course/view.php?id=9">1151_資料結構</a>
  &raquo; <a href="$_site/mod/forum/index.php?id=9">討論區</a>
  &raquo; <a href="$_site/mod/forum/view.php?f=3">公告</a>
  &raquo; <a href="$_site/mod/forum/discuss.php?d=77">期中考範圍</a>
</div>
<table border="0" class="forumpost">
  <tr class="header">
    <td class="picture left"><img class="userpicture" src="x" alt="王小明的圖片"></td>
    <td class="topic starter">
      <div class="subject">期中考範圍</div>
      <div class="author">由 <a href="$_site/user/view.php?id=5">王小明</a> 發表於 2026年 12月 20日</div>
    </td>
  </tr>
  <tr>
    <td class="left side">&nbsp;</td>
    <td class="content">
      <p>範圍是第 1 至
         第 8 週。</p><p>講義：<a href="https://example.com/notes">下載</a></p>
      <div class="commands"><a href="$_site/mod/forum/post.php?reply=1">回覆</a></div>
      <div class="link"><a href="$_site/mod/forum/discuss.php?d=77#p1">在討論區中檢視</a></div>
    </td>
  </tr>
</table>
<hr><div class="mdl-align unsubscribelink">
  <a href="$_site/mod/forum/subscribe.php?id=3">取消訂閱此討論區</a>
  <a href="$_site/mod/forum/maildigest.php?id=3">變更摘要設定</a>
</div></body></html>''';

String shown(Map<String, dynamic> n) =>
    linkedRuns(notificationContent(n).body).map((r) => r.text).join();

void main() {
  test('a forum notification is only the post and its author', () {
    final n = {'fullmessagehtml': _forum};
    expect(notificationContent(n).author, '王小明');
    expect(shown(n).trim(), '範圍是第 1 至 第 8 週。\n講義：下載');
    expect(linkedRuns(notificationContent(n).body).map((r) => r.url).nonNulls, [
      'https://example.com/notes',
    ]);
  });

  test('an assignment notification loses its course trail', () {
    final n = {
      'fullmessagehtml':
          '<p><font face="sans-serif">'
          '<a href="$_site/course/view.php?id=9">資料結構</a> -&gt;'
          '<a href="$_site/mod/assign/index.php?id=9">作業</a> -&gt;'
          '<a href="$_site/mod/assign/view.php?id=8">作業一</a></font></p><hr>'
          '<font face="sans-serif"><p>您已繳交「作業一」。</p></font><hr>',
    };
    expect(shown(n).trim(), '您已繳交「作業一」。');
  });

  test('plain mails keep only the part between the rules', () {
    final rule = '\n${'-' * 69}\n';
    expect(
      shown({
        'fullmessagehtml': '',
        'fullmessage': '資料結構 -> 作業 -> 作業一$rule第一行\n第二行$rule看更多',
      }),
      '第一行\n第二行',
    );
  });

  test('other messages are shown whole', () {
    const links =
        '<p>見 <a href="$_site/course/view.php?id=9">課程</a> 與 '
        '<a href="$_site/mod/page/view.php?id=1">講義</a></p>';
    expect(shown({'fullmessagehtml': links}).trim(), '見 課程 與 講義');
    expect(shown({'fullmessage': '你好\n再見'}), '你好\n再見');
    expect(shown({'smallmessage': '新成績'}), '新成績');
    expect(shown({}), '');
  });

  test('discussion links open natively, others do not', () {
    expect(notificationDiscussion('$_site/mod/forum/discuss.php?d=77#p1'), 77);
    for (final url in [
      null,
      '',
      '$_site/mod/assign/view.php?id=8',
      'https://example.com/mod/forum/discuss.php?d=77',
    ]) {
      expect(notificationDiscussion(url), isNull);
    }
  });
}
