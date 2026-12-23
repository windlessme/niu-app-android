import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:niu_mobile/features/course_planner/planner_scan_screen.dart';

void main() {
  testWidgets('a plan can be read from a photo as well as the camera', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: PlannerScanScreen()));
    await tester.pump();
    expect(find.text('從照片選取'), findsOneWidget);
    expect(find.text('對準同學的試排 QR Code'), findsOneWidget);
  });
}
