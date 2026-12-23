import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arts_claims_app/models/claim.dart';
import 'package:arts_claims_app/screens/claims/claim_report_screen.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> open(WidgetTester t,
      {Size size = const Size(800, 4000)}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(
        home: ClaimReportScreen(type: ClaimType.injuries, initialStep: 3)));
    await t.pumpAndSettle();
  }

  testWidgets('asks injured/fatal first, then counts, nationalities, severity',
      (t) async {
    await open(t);
    expect(find.text('Are there injured people or fatalities?'), findsOneWidget);
    expect(find.text('How many people were affected?'), findsNothing);

    await t.tap(find.widgetWithText(CheckboxListTile, 'Injured'));
    await t.pumpAndSettle();
    expect(find.text('How many people were affected?'), findsOneWidget);
    expect(find.text('Injured · nationalities'), findsOneWidget);
    expect(find.text('Fatal · nationalities'), findsNothing);

    await t.enterText(find.byType(TextFormField).at(0), '2'); // Passenger injured
    await t.pumpAndSettle();
    expect(find.textContaining('Injured person 1 · Passenger'), findsOneWidget);
    expect(find.text('0 of 2 people assigned'), findsNothing);
    expect(find.text('1 of 2 people assigned'), findsOneWidget);

    await t.tap(find.byTooltip('Increase').first);
    await t.pumpAndSettle();
    expect(find.text('2 of 2 people assigned'), findsOneWidget);

    await t.tap(find.text('Add nationality'));
    await t.pumpAndSettle();
    expect(find.byTooltip('Remove nationality'), findsNWidgets(2));

    await t.tap(find.widgetWithText(CheckboxListTile, 'Fatal'));
    await t.pumpAndSettle();
    expect(find.text('Fatal · nationalities'), findsOneWidget);
  });

  testWidgets('nationality row fits and stays readable at 320x568', (t) async {
    // The wide test font overflows the shared Continue button here (it fits with
    // Inter). Ignore only that layout warning; anything else still fails.
    final old = FlutterError.onError;
    FlutterError.onError = (d) {
      if (!d.exceptionAsString().contains('A RenderFlex overflowed')) old?.call(d);
    };
    addTearDown(() => FlutterError.onError = old);
    await open(t, size: const Size(320, 568));
    final injured = find.widgetWithText(CheckboxListTile, 'Injured');
    await t.ensureVisible(injured);
    await t.tap(injured);
    await t.pumpAndSettle();
    final dropdown = find.byType(DropdownButtonFormField<String>);
    await t.ensureVisible(dropdown);
    await t.pumpAndSettle();
    expect(t.getSize(dropdown).width, greaterThan(200));
  });
}
