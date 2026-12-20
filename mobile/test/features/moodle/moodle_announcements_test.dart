import 'package:flutter_test/flutter_test.dart';
import 'package:niu_mobile/features/moodle/moodle_announcements.dart';
import 'package:niu_mobile/features/moodle/moodle_demo.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  CourseAnnouncement post(int id, DateTime at) => CourseAnnouncement(
    discussion: {
      'discussion': id,
      'subject': '公告 $id',
      'timemodified': at.millisecondsSinceEpoch ~/ 1000,
    },
    courseId: 1,
    courseName: '資料結構',
  );

  test('only posts since first use start unread, and reads stick', () async {
    SharedPreferences.setMockInitialValues({});
    final now = DateTime(2026, 12, 21);
    final reads = await AnnouncementReads.load(now: now);
    final old = post(1, now.subtract(const Duration(days: 30)));
    final fresh = post(2, now.subtract(const Duration(days: 1)));
    expect(reads.unread(old), isFalse);
    expect(reads.unread(fresh), isTrue);
    await reads.mark([fresh]);
    final again = await AnnouncementReads.load(now: now);
    expect(again.unread(fresh), isFalse);

    await AnnouncementReads.clear();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), isEmpty);
  });

  test('Moodle\'s unread count decides where it tracks the forum', () async {
    SharedPreferences.setMockInitialValues({});
    final now = DateTime(2026, 12, 21);
    final reads = await AnnouncementReads.load(now: now);
    CourseAnnouncement tracked(int id, int unread, DateTime at) =>
        CourseAnnouncement(
          discussion: {
            'id': id * 10,
            'discussion': id,
            'timemodified': at.millisecondsSinceEpoch ~/ 1000,
            'tracked': true,
            'numunread': unread,
          },
          courseId: 1,
          courseName: '資料結構',
        );
    final readOnWeb = tracked(3, 0, now);
    final oldButUnread = tracked(4, 2, now.subtract(const Duration(days: 30)));
    expect(reads.unread(readOnWeb), isFalse);
    expect(reads.unread(oldButUnread), isTrue);
    expect(oldButUnread.post, 40);
    await reads.mark([oldButUnread]);
    expect(reads.unread(oldButUnread), isFalse);
  });

  test('every course\'s announcements, newest first', () async {
    SharedPreferences.setMockInitialValues({});
    final controller = AnnouncementsController(DemoMoodleRepository());
    controller.show({101: '資料結構', 104: '機率與統計'});
    while (controller.loading || controller.items == null) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    final items = controller.items!;
    expect(items, isNotEmpty);
    for (var i = 1; i < items.length; i++) {
      expect(items[i - 1].seconds >= items[i].seconds, isTrue);
    }
    await controller.markAll();
    expect(controller.unread, 0);
  });
}
