import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arts_claims_app/models/claim.dart';
import 'package:arts_claims_app/screens/claims/claim_report_screen.dart';

/// Regression test: text typed in one step must not show up in the field
/// that sits at the same position in the next step (and vice versa).
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({
      'userName': 'Emma Test',
      'userEmail': 'emma@example.com',
      'user': jsonEncode({
        'airline': {'name': 'Test Airline A', 'code': 'QZA'}
      }),
    });
  });

  Future<void> tapContinue(WidgetTester tester) async {
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
  }

  Future<void> completeSteps1And2(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 2000));
    await tester.pumpAndSettle();

    // Step 1: name, airline and email are pre-filled; phone is not.
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Phone'), '3000000000');
    await tapContinue(tester);

    // Step 2: date, time and location.
    await tester.tap(find.byIcon(Icons.calendar_today_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.schedule));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Miami International Airport (MIA)'),
        'Test Airport');
    await tapContinue(tester);
  }

  testWidgets('Liability: third party name does not leak into the damage field',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: ClaimReportScreen(type: ClaimType.liability),
    ));
    await completeSteps1And2(tester);

    // Step 3: third party name.
    expect(find.text('Third party'), findsWidgets);
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Name'), 'Test Third Party');
    await tapContinue(tester);

    // Step 4: the damage description must start empty.
    expect(
        find.textContaining('What damage did they suffer?', findRichText: true),
        findsOneWidget);
    expect(find.text('Test Third Party'), findsNothing);

    // Type a description and go back: the name must be unchanged.
    final area = find.byWidgetPredicate(
        (w) => w is TextField && w.maxLines == 4);
    await tester.enterText(area, 'QA Liability damage description');
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();

    expect(find.text('Test Third Party'), findsOneWidget);
    expect(find.text('QA Liability damage description'), findsNothing);

    // Forward again: the description typed before is still there.
    await tapContinue(tester);
    expect(find.text('QA Liability damage description'), findsOneWidget);
    expect(find.text('Test Third Party'), findsNothing);

    await tester.binding.setSurfaceSize(null);
  });
}
