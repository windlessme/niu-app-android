import 'package:flutter_test/flutter_test.dart';
import 'package:niu_mobile/core/network/device_user_agent.dart';

void main() {
  test('the WebView agent becomes the phone\'s Chrome agent', () {
    expect(
      DeviceUserAgent.chrome(
        'Mozilla/5.0 (Linux; Android 14; Pixel 8 Build/AP2A.240905.003; wv) '
        'AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 '
        'Chrome/131.0.6778.135 Mobile Safari/537.36',
      ),
      'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.6778.135 Mobile Safari/537.36',
    );
  });

  test('without a WebView the fallback is still a browser', () async {
    expect(await DeviceUserAgent.current, contains('Chrome/'));
  });
}
