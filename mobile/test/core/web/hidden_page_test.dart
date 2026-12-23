import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:niu_mobile/core/web/hidden_page.dart';

void main() {
  test('hidden pages are hardened the same way', () {
    final settings = hiddenPageSettings();
    expect(settings.allowFileAccess, isFalse);
    expect(settings.allowContentAccess, isFalse);
    expect(settings.supportMultipleWindows, isFalse);
    expect(settings.useShouldOverrideUrlLoading, isTrue);
  });

  test('navigation outside the allow list is cancelled and reported', () async {
    Uri? blocked;
    final check = allowOnly(
      (uri) => uri.host == 'euni.niu.edu.tw',
      onBlocked: (uri) => blocked = uri,
    );
    NavigationAction to(String url) => NavigationAction(
      request: URLRequest(url: WebUri(url)),
      isForMainFrame: true,
    );
    final web = _NoController();
    expect(
      await check(web, to('https://euni.niu.edu.tw/my/')),
      NavigationActionPolicy.ALLOW,
    );
    expect(
      await check(web, to('https://evil.test/')),
      NavigationActionPolicy.CANCEL,
    );
    expect(blocked?.host, 'evil.test');
  });
}

class _NoController implements InAppWebViewController {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
