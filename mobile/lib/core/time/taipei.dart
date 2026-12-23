/// Campus time is Taipei time: UTC+8 with no daylight saving. Every
/// conversion goes through these two helpers instead of a hand-written
/// `Duration(hours: 8)`.
const taipeiOffset = Duration(hours: 8);

/// What a Taipei wall clock reads at [instant], as a UTC [DateTime] whose
/// fields are Taipei's (so `.weekday`, `.hour` are campus values on any
/// device).
DateTime taipeiWallClock(DateTime instant) => instant.toUtc().add(taipeiOffset);

/// The instant a Taipei wall clock shows this date and time.
DateTime taipeiInstant(
  int year, [
  int month = 1,
  int day = 1,
  int hour = 0,
  int minute = 0,
  int second = 0,
]) =>
    DateTime.utc(year, month, day, hour, minute, second).subtract(taipeiOffset);
