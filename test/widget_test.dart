// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter_test/flutter_test.dart';

import 'package:smart_student_ai/main.dart';

void main() {
  testWidgets('App builds successfully', (WidgetTester tester) async {
    // Build the app and ensure it renders without throwing.
    await tester.pumpWidget(const SmartStudentApp());
    expect(find.byType(SmartStudentApp), findsOneWidget);
    // Advance the fake clock past the background-service init timeouts
    // (10s service wait, 2s timezone lookup) so no timers are left pending
    // when the widget tree is disposed.
    await tester.pump(const Duration(seconds: 11));
    await tester.pump(const Duration(seconds: 1));
  });
}
