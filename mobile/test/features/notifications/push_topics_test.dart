import 'package:flutter_test/flutter_test.dart';
import 'package:niu_mobile/app/deep_links.dart';
import 'package:niu_mobile/features/notifications/push_topics.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('a push opens its app link, or the notices', () {
    expect(PushTopics.destination({'link': 'niulife://calendar'}), '/calendar');
    expect(PushTopics.destination({}), '/announcements');
    expect(
      PushTopics.destination({'link': 'https://evil.example/x'}),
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
