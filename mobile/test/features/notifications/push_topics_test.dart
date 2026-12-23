import 'package:flutter_test/flutter_test.dart';
import 'package:niu_mobile/app/deep_links.dart';
import 'package:niu_mobile/features/notifications/push_topics.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('a push opens its app link, or the notices', () {
    expect(
      PushTopics.pushDestination({
        'link': 'niulife://calendar',
      }, campusDeepLink),
      '/calendar',
    );
    expect(PushTopics.pushDestination({}, campusDeepLink), '/announcements');
    expect(
      PushTopics.pushDestination({
        'link': 'https://evil.example/x',
      }, campusDeepLink),
      '/announcements',
    );
    expect(
      campusDeepLink(Uri.parse('niulife://announcements')),
      '/announcements',
    );
  });

  test('announcement pushes are on until turned off', () async {
    SharedPreferences.setMockInitialValues({});
    expect(await PushTopics.enabled(), isTrue);
    await PushTopics.setEnabled(false);
    expect(await PushTopics.enabled(), isFalse);
  });
}
