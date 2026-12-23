import 'package:flutter_test/flutter_test.dart';
import 'package:niu_mobile/core/network/public_content.dart';

void main() {
  test('shared data falls back to where older versions read it', () {
    expect(
      PublicData.legacy(PublicData.calendar.resolve('years/115.json')),
      Uri.parse(
        'https://raw.githubusercontent.com/qian403/NIU-app/main/calendar-data/years/115.json',
      ),
    );
    expect(
      PublicData.legacy(PublicData.courses.resolve('index.json')),
      Uri.parse(
        'https://raw.githubusercontent.com/windlessme/niu-app-android/main/course-data/index.json',
      ),
    );
    expect(
      PublicData.legacy(PublicData.announcements),
      Uri.parse(
        'https://raw.githubusercontent.com/windlessme/niu-app-android/main/app-content/announcements.json',
      ),
    );
    expect(PublicData.legacy(Uri.parse('https://example.test/v1/x')), isNull);
    expect(
      PublicData.legacy(PublicData.root.resolve('status/school.json')),
      isNull,
    );
  });
}
