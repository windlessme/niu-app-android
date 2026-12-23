import 'package:flutter_test/flutter_test.dart';
import 'package:niu_mobile/core/time/taipei.dart';

void main() {
  test('wall clock and instant are inverse, on any device timezone', () {
    final instant = taipeiInstant(2026, 12, 24, 0, 30);
    expect(instant, DateTime.utc(2026, 12, 23, 16, 30));
    final wall = taipeiWallClock(instant);
    expect([wall.year, wall.month, wall.day, wall.hour], [2026, 12, 24, 0]);
    expect(taipeiWallClock(instant.toLocal()), wall);
  });
}
