import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rj_vibe/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('RJVibeApp renders splash screen and transitions cleanly', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const RJVibeApp());
    expect(find.text('RJ Video'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(seconds: 2));
  });
}
