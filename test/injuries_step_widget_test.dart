import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arts_claims_app/models/claim.dart';
import 'package:arts_claims_app/screens/claims/claim_report_screen.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> open(WidgetTester t) async {
    t.view.physicalSize = const Size(800, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(
        home: ClaimReportScreen(type: ClaimType.injuries, initialStep: 3)));
    await t.pumpAndSettle();
  }

  testWidgets('counts first, then one form per affected, data kept', (t) async {
    await open(t);
    expect(find.text('How many people were affected?'), findsOneWidget);
    expect(find.textContaining('Person 1'), findsNothing); // AC1

    final fields = find.byType(TextFormField);
    await t.enterText(fields.at(0), '2'); // Passenger injured
    await t.enterText(fields.at(1), '1'); // Passenger fatal
    await t.pumpAndSettle();
    expect(find.textContaining('Person 1 · Passenger · Injured'), findsOneWidget);
    expect(find.textContaining('Person 3 · Passenger · Fatal'), findsOneWidget);
    expect(find.text('Nationality'), findsNWidgets(3)); // AC2

    await t.enterText(find.widgetWithText(TextFormField, 'Nationality').first, 'CO');
    await t.enterText(fields.at(0), '1');
    await t.pumpAndSettle();
    expect(find.textContaining('Person 2 · Passenger · Fatal'), findsOneWidget);
    expect(find.text('CO'), findsOneWidget); // kept

    await t.enterText(fields.at(0), '0');
    await t.enterText(fields.at(1), '0');
    await t.pumpAndSettle();
    expect(find.textContaining('Person 1'), findsNothing);
  });
}
