import 'package:flutter_test/flutter_test.dart';
import 'package:niu_mobile/features/events/event_widgets.dart';

void main() {
  final now = DateTime.utc(2026, 12, 24);
  test('event times are shortened, never guessed', () {
    String short(String time) => shortEventTime(time, now: now);
    expect(short('2026/12/31 13:30 ~ 2026/12/31 16:30'), '12/31（四）13:30–16:30');
    expect(
      short('2026/12/31 08:00~2027/01/03 12:00'),
      '12/31（四）08:00 – 2027/1/3（日）12:00',
    );
    for (final other in ['', '另行公告', '2026/12/31 13:30']) {
      expect(short(other), other);
    }
  });
}
