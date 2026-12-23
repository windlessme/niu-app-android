import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:niu_mobile/shared/shared.dart';

void main() {
  testWidgets('loading morphs, and is a plain spinner without animations', (
    tester,
  ) async {
    Widget app(bool still) => MaterialApp(
      theme: NiuTheme.light,
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: still),
        child: const Scaffold(body: NiuLoading()),
      ),
    );
    await tester.pumpWidget(app(false));
    await tester.pump(const Duration(seconds: 4));
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('載入中'), findsOneWidget);
    await tester.pumpWidget(app(true));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
