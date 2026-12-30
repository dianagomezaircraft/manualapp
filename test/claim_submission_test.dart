import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arts_claims_app/models/claim.dart';
import 'package:arts_claims_app/screens/claims/claim_confirmation_screen.dart';
import 'package:arts_claims_app/screens/claims/claim_report_screen.dart';
import 'package:arts_claims_app/services/claims_service.dart';

/// KAN-62: findings of KAN-19, tests 1, 3, 4 and 8.
class FakeBackend {
  final List<Map<String, dynamic>> bodies = [];
  final List<String?> keys = [];

  /// Failures to return before the backend starts answering normally.
  final List<Object> failures = [];

  late final client = MockClient((request) async {
    bodies.add(jsonDecode(request.body) as Map<String, dynamic>);
    keys.add(request.headers['Idempotency-Key']);
    if (failures.isNotEmpty) {
      final failure = failures.removeAt(0);
      if (failure is http.Response) return failure;
      throw failure;
    }
    return http.Response(
      jsonEncode({
        'success': true,
        'data': {
          'id': 'c1',
          'number': 'ARTS-000012',
          'type': 'incident',
          'status': 'open',
        },
      }),
      201,
    );
  });
}

final offline = http.ClientException(
  "Failed host lookup: 'admin-webapp-backend.onrender.com'",
  Uri.parse('https://admin-webapp-backend.onrender.com/api/claims'),
);

void main() {
  late FakeBackend backend;

  setUp(() {
    backend = FakeBackend();
    SharedPreferences.setMockInitialValues({
      'accessToken': 'token',
      'userName': 'Ana Test',
      'userEmail': 'ana@example.com',
      'userRole': 'VIEWER',
      'user': jsonEncode({
        'airline': {'id': 'a1', 'name': 'Test Air', 'code': 'TA'},
      }),
    });
  });

  Future<ClaimsResult<Claim>> submit(ClaimDraft draft) => http.runWithClient(
      () => ClaimsService.instance.submit(draft), () => backend.client);

  group('hidden conditional fields are not sent', () {
    test('damage description', () async {
      final draft = ClaimDraft()
        ..type = ClaimType.incident
        ..damageDescription = 'Dented radome'
        ..damageOccurred = false;
      await submit(draft);
      draft.damageOccurred = true;
      await submit(draft);

      expect(backend.bodies[0]['damageOccurred'], false);
      expect(backend.bodies[0], isNot(contains('damageDescription')));
      expect(backend.bodies[1]['damageDescription'], 'Dented radome');
    });

    test('injuries text, hospital and Major Loss third party', () async {
      final draft = ClaimDraft()
        ..type = ClaimType.majorLoss
        ..injuriesText = '2 injured'
        ..injuriesOccurred = false
        ..hospital = 'City hospital'
        ..medicalAttention = false
        ..thirdPartyName = 'Handling Co'
        ..thirdPartyInvolved = false;
      await submit(draft);
      draft
        ..injuriesOccurred = true
        ..medicalAttention = true
        ..thirdPartyInvolved = true;
      await submit(draft);

      for (final key in ['injuriesText', 'hospital', 'thirdPartyName']) {
        expect(backend.bodies[0], isNot(contains(key)));
        expect(backend.bodies[1], contains(key));
      }
    });

    test('Liability always sends its third party name', () async {
      await submit(ClaimDraft()
        ..type = ClaimType.liability
        ..thirdPartyName = 'Handling Co');
      expect(backend.bodies.single['thirdPartyName'], 'Handling Co');
    });
  });

  group('retry', () {
    test('after a lost connection reuses the idempotency key', () async {
      backend.failures.add(offline);
      final draft = ClaimDraft()..type = ClaimType.incident;
      final failed = await submit(draft);
      final retried = await submit(draft);

      expect(failed.success, false);
      expect(failed.error, isNot(contains('onrender')));
      expect(failed.error, isNot(contains('Exception')));
      expect(retried.success, true);
      expect(backend.keys[0], isNotEmpty);
      expect(backend.keys[1], backend.keys[0]);
    });

    test('after the backend rejects the data uses a new key', () async {
      backend.failures.add(http.Response('{"error":"Invalid phone"}', 400));
      final draft = ClaimDraft()..type = ClaimType.incident;
      final failed = await submit(draft);
      await submit(draft);

      expect(failed.error, 'Invalid phone');
      expect(backend.keys[1], isNot(backend.keys[0]));
    });

    test('two different claims never share a key', () async {
      await submit(ClaimDraft()..type = ClaimType.incident);
      await submit(ClaimDraft()..type = ClaimType.incident);
      expect(backend.keys[1], isNot(backend.keys[0]));
    });
  });

  test('a new claim is labelled Received', () {
    expect(ClaimStatus.open.label, 'Received');
    expect(ClaimStatus.open.p2Label, 'Received');
  });

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder field(String hint) => find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.hintText == hint);

  Future<void> open(WidgetTester tester, ClaimType type) async {
    tester.view.physicalSize = const Size(900, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: ClaimReportScreen(type: type)));
    await tester.pumpAndSettle();
  }

  Future<void> next(WidgetTester tester) => tap(tester, find.text('Continue'));

  Future<void> fillStepsOneAndTwo(WidgetTester tester) async {
    await tester.enterText(field('Phone'), '3001234567');
    await next(tester);
    await tap(tester, find.byIcon(Icons.calendar_today_outlined));
    await tap(tester, find.text('OK'));
    await tap(tester, find.byIcon(Icons.schedule));
    await tap(tester, find.text('OK'));
    await tester.enterText(field('Miami International Airport (MIA)'), 'BOG');
    await next(tester);
  }

  Future<void> choose(WidgetTester tester, int dropdown, String value) async {
    await tap(tester, find.byType(DropdownButtonFormField<String>).at(dropdown));
    await tap(tester, find.text(value).last);
  }

  Future<void> goToDetails(WidgetTester tester) async {
    await fillStepsOneAndTwo(tester);
    await choose(tester, 0, 'Bird strike');
    await tester.enterText(field('Registration'), 'HK-1234');
    // KAN-22: Aircraft type is free text and required; spaces do not count.
    await tester.enterText(field('Aircraft type'), '   ');
    await next(tester);
    expect(find.text('Complete the required field: Aircraft type.'),
        findsOneWidget);
    await tester.enterText(field('Aircraft type'), 'Embraer E190');
    await next(tester);
  }

  testWidgets('Incident: names missing fields, reviews, fails offline, retries',
      (tester) async {
    await http.runWithClient(() async {
      backend.failures.add(offline);
      await open(tester, ClaimType.incident);

      // Step 1 names the empty field.
      await next(tester);
      expect(find.text('Complete the required field: Phone.'), findsOneWidget);

      await goToDetails(tester);

      // Step 4 names every empty field.
      await next(tester);
      expect(
        find.text(
            'Complete the required fields: What happened?, Was there damage?'),
        findsOneWidget,
      );
      await tester.enterText(field('Describe the incident'), 'Bird on climb');
      await tap(tester, find.text('Yes'));
      await next(tester);
      expect(find.text('Complete the required field: Describe the damage.'),
          findsOneWidget);
      await tester.enterText(find.byType(TextField).last, 'Dented radome');
      await tap(tester, find.text('No'));
      await next(tester);

      // Step 5.
      await tap(tester, find.text('No').first);
      await tap(tester, find.text('No').last);
      await next(tester);

      // Files no longer submits: it leads to the review.
      expect(find.text('Attachments'), findsOneWidget);
      expect(find.text('Submit claim'), findsNothing);
      await next(tester);
      expect(backend.bodies, isEmpty);
      expect(find.text('Review your claim'), findsOneWidget);
      for (final value in [
        'Ana Test', '3001234567', 'BOG', 'HK-1234', 'Embraer E190', 'Bird on climb',
      ]) {
        expect(find.text(value), findsOneWidget);
      }
      expect(find.text('Dented radome'), findsNothing);

      // Offline: clear message, only on this step.
      await tap(tester, find.text('Submit claim'));
      expect(find.textContaining('internet connection'), findsOneWidget);
      expect(find.textContaining('onrender'), findsNothing);
      await tap(tester, find.text('Back'));
      expect(find.textContaining('internet connection'), findsNothing);
      await next(tester);
      expect(find.textContaining('internet connection'), findsNothing);
      expect(find.text('Bird on climb'), findsOneWidget);

      // Back online: same key, so a single claim.
      await tap(tester, find.text('Submit claim'));
      expect(backend.keys.toSet(), hasLength(1));
      expect(backend.bodies.last, isNot(contains('damageDescription')));
      expect(backend.bodies.last['aircraftType'], 'Embraer E190');
      expect(find.byType(ClaimConfirmationScreen), findsOneWidget);
      expect(find.text('ARTS-000012'), findsOneWidget);
      expect(find.text('Received'), findsOneWidget);
      expect(find.text('Open'), findsNothing);
    }, () => backend.client);
  });

  testWidgets('Liability: step 4 starts empty and names its missing fields',
      (tester) async {
    await open(tester, ClaimType.liability);
    await fillStepsOneAndTwo(tester);
    await tester.enterText(field('Name'), 'Handling Co');
    await next(tester);
    expect(find.text('Handling Co'), findsNothing);
    await next(tester);
    expect(
      find.text('Complete the required fields: What damage did they suffer?, '
          'Did you receive a written claim?, Has legal action been taken?'),
      findsOneWidget,
    );

    await tester.enterText(find.byType(TextField).first, 'Scratched truck');
    await tap(tester, find.text('Yes').first);
    await tap(tester, find.text('No').last);
    await next(tester);
    await tap(tester, find.text('No'));
    await next(tester);
    await next(tester);
    expect(find.text('Handling Co'), findsOneWidget);
    expect(find.text('Scratched truck'), findsOneWidget);

    // On a short screen the error is in view even from the end of the review.
    tester.view.physicalSize = const Size(600, 568);
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(find.text('Review your claim').hitTestable(), findsNothing);
    backend.failures.add(offline);
    await http.runWithClient(
        () => tap(tester, find.text('Submit claim')), () => backend.client);
    expect(find.textContaining('internet connection').hitTestable(),
        findsOneWidget);
  });

  testWidgets('Injuries: Hospital and Witnesses never swap their text',
      (tester) async {
    await open(tester, ClaimType.injuries);
    await fillStepsOneAndTwo(tester);
    await tap(tester, find.widgetWithText(CheckboxListTile, 'Injured'));
    await tester.enterText(field('0').first, '1');
    await tester.pumpAndSettle();
    await choose(tester, 0, 'Afghanistan'); // nationality
    await choose(tester, 1, 'Minor'); // severity
    await next(tester);

    final witnesses = field('Names and contact details of any witnesses');
    String textOf(Finder f) => tester.widget<TextField>(f).controller!.text;

    await tap(tester, find.text('Yes'));
    await tester.enterText(field('Hospital'), 'City hospital');
    await tap(tester, find.text('No'));
    expect(textOf(witnesses), isEmpty);

    await tester.enterText(witnesses, 'Luis, witness');
    await tap(tester, find.text('Yes'));
    expect(textOf(field('Hospital')), 'City hospital');
    expect(textOf(witnesses), 'Luis, witness');
  });
}
