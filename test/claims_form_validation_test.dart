// Validation of the claims form (cases 1-9 of the review checklist).
//
// Safety: the app points to production (ApiConfig.isProduction = true), so
// every test runs inside http.runWithClient with a MockClient. Nothing here
// reaches the real backend, and the form tests fail if they POST anything.
// The "Submit claim" button (step 6) is never tapped.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arts_claims_app/models/claim.dart';
import 'package:arts_claims_app/screens/claims/claim_detail_screen.dart';
import 'package:arts_claims_app/screens/claims/claim_report_screen.dart';
import 'package:arts_claims_app/screens/claims/claim_type_screen.dart';
import 'package:arts_claims_app/screens/claims/claims_list_screen.dart';
import 'package:arts_claims_app/services/claims_service.dart';
import 'package:arts_claims_app/widgets/claims/claims_widgets.dart';

const _roles = ['Passenger', 'Crew', 'Ground staff', 'Third party'];

const _claimWithAircraft = <String, dynamic>{
  'id': 'c1',
  'number': 'AA-2026-0001',
  'type': 'incident',
  'status': 'open',
  'reportedAt': '2026-12-09T10:00:00Z',
  'lossDate': '2026-12-07',
  'registration': 'N723AV',
  'aircraftType': 'Boeing 737',
};

const _claimBare = <String, dynamic>{
  'id': 'c2',
  'number': 'AA-2026-0002',
  'type': 'liability',
  'status': 'open',
  'reportedAt': '2026-12-05T10:00:00Z',
};

Future<void> _loadInter() async {
  final loader = FontLoader('Inter');
  for (final f in [
    'Inter_24pt-Regular',
    'Inter_24pt-SemiBold',
    'Inter_24pt-SemiBoldItalic',
    'Inter_28pt-Bold',
  ]) {
    loader.addFont(rootBundle.load('fonts/$f.ttf'));
  }
  await loader.load();
}

/// Fake API. Any GET is answered from [claims]; any other method is recorded
/// in [posts] and answered with a fake 201. It never touches the network.
http.Client _client({
  List<Map<String, dynamic>> claims = const [],
  List<http.Request>? posts,
}) =>
    MockClient((req) async {
      if (req.method != 'GET') {
        posts?.add(req);
        return http.Response(
          jsonEncode({
            'data': {'id': 'new-1', 'number': 'AA-2026-0099', 'type': 'injuries'}
          }),
          201,
        );
      }
      final path = req.url.path;
      if (path.endsWith('/claims')) {
        return http.Response(jsonEncode({'data': claims}), 200);
      }
      final m = RegExp(r'/claims/([^/]+)$').firstMatch(path);
      if (m != null) {
        final found = claims.where((c) => c['id'] == m.group(1));
        if (found.isNotEmpty) {
          return http.Response(jsonEncode({'data': found.first}), 200);
        }
      }
      return http.Response(jsonEncode({'success': false, 'message': 'n/a'}), 404);
    });

/// Widget test wrapped in the fake API, with a fixed viewport.
void guarded(
  String name,
  Future<void> Function(WidgetTester t) body, {
  Size size = const Size(390, 2400),
  List<Map<String, dynamic>> claims = const [],
}) {
  testWidgets(name, (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    addTearDown(t.view.reset);
    final posts = <http.Request>[];
    await http.runWithClient(
      () => body(t),
      () => _client(claims: claims, posts: posts),
    );
    expect(posts, isEmpty, reason: 'a UI test tried to POST a claim');
  });
}

Future<List<String>> _overflowsDuring(Future<void> Function() body) async {
  final found = <String>[];
  final previous = FlutterError.onError;
  FlutterError.onError = (details) {
    final msg = details.exceptionAsString();
    if (msg.contains('overflowed')) {
      found.add(msg.split('\n').take(3).join(' | '));
    } else {
      previous?.call(details);
    }
  };
  try {
    await body();
  } finally {
    FlutterError.onError = previous;
  }
  return found;
}

Future<void> _pumpForm(WidgetTester t, ClaimType type, int step) async {
  await t.pumpWidget(MaterialApp(
    theme: ThemeData(fontFamily: 'Inter'),
    home: ClaimReportScreen(type: type, initialStep: step),
  ));
  await t.pumpAndSettle();
}

Future<void> _pumpScreen(WidgetTester t, Widget home) async {
  await t.pumpWidget(MaterialApp(theme: ThemeData(fontFamily: 'Inter'), home: home));
  await t.pumpAndSettle();
}

/// Only steps 1-5 call this; step 6 is "Submit claim" and is never tapped.
Future<void> _continue(WidgetTester t) async {
  await t.tap(find.text('Continue'));
  await t.pumpAndSettle();
}

/// Scrolls [f] into view before tapping (needed at 320x568).
Future<void> _tapVisible(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

Future<void> _pick(WidgetTester t, Finder dropdown, String item) async {
  await t.tap(dropdown);
  await t.pumpAndSettle();
  await t.tap(find.text(item).last);
  await t.pumpAndSettle();
}

Finder _dropdowns() => find.byType(DropdownButtonFormField<String>);
Finder _fields() => find.byType(TextFormField);

Finder _label(String text, {bool? required}) => find.byWidgetPredicate(
      (w) =>
          w is FieldLabel &&
          w.text == text &&
          (required == null || w.required == required),
      description: 'FieldLabel "$text"',
    );

Finder _labelContains(String s) => find.byWidgetPredicate(
      (w) => w is FieldLabel && w.text.toLowerCase().contains(s.toLowerCase()),
      description: 'FieldLabel containing "$s"',
    );

/// Matches any rendered text (Text, FieldLabel, banners) containing [s].
Finder _textHas(String s) => find.byWidgetPredicate(
      (w) => w is RichText && w.text.toPlainText().contains(s),
      description: 'text containing "$s"',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(_loadInter);

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'accessToken': 'test-token',
      'userRole': 'VIEWER',
      'user': jsonEncode({'airlineId': 'test-airline'}),
    });
  });

  // ---------------------------------------------------------------- Case 1
  group('1. Step 1', () {
    for (final type in ClaimType.values) {
      guarded('1 ${type.name}: insurer claim number is optional, no policy number',
          (t) async {
        await _pumpForm(t, type, 1);
        expect(
          find.byWidgetPredicate((w) =>
              w is FieldLabel &&
              w.text.startsWith('Official claim number with the insurer') &&
              !w.required),
          findsOneWidget,
        );
        expect(_labelContains('policy'), findsNothing);
        expect(_textHas('olicy'), findsNothing);

        expect(_fields(), findsNWidgets(5));
        const values = [
          'Carlos Mendoza',
          'American Airlines (AA)',
          'carlos.mendoza@example.com',
          '+1 305 555 0100',
        ];
        for (var i = 0; i < 4; i++) {
          await t.enterText(_fields().at(i), values[i]);
        }
        await _continue(t); // insurer number left empty
        expect(find.text('When and where'), findsOneWidget);
      });
    }
  });

  // ---------------------------------------------------------------- Case 2
  group('2. Injuries step 3', () {
    const noneSelected =
        'Select whether there are injured people, fatalities or both.';

    guarded('2a does not advance without Injured/Fatal', (t) async {
      await _pumpForm(t, ClaimType.injuries, 3);
      await _continue(t);
      expect(find.text(noneSelected), findsOneWidget);
      expect(_label('Describe the injuries'), findsNothing);
    });

    guarded('2b only the counts of what is checked appear', (t) async {
      await _pumpForm(t, ClaimType.injuries, 3);
      expect(_fields(), findsNothing);

      await t.tap(find.widgetWithText(CheckboxListTile, 'Injured'));
      await t.pumpAndSettle();
      expect(_fields(), findsNWidgets(4));
      expect(_label('Injured'), findsNWidgets(4));
      expect(_label('Fatal'), findsNothing);
      expect(find.text('Injured · nationalities'), findsOneWidget);
      expect(find.text('Fatal · nationalities'), findsNothing);

      await t.tap(find.widgetWithText(CheckboxListTile, 'Injured')); // off
      await t.tap(find.widgetWithText(CheckboxListTile, 'Fatal')); // on
      await t.pumpAndSettle();
      expect(_fields(), findsNWidgets(4));
      expect(_label('Injured'), findsNothing);
      expect(_label('Fatal'), findsNWidgets(4));
      expect(find.text('Fatal · nationalities'), findsOneWidget);
      expect(find.text('Injured · nationalities'), findsNothing);

      await t.tap(find.widgetWithText(CheckboxListTile, 'Injured')); // both
      await t.pumpAndSettle();
      expect(_fields(), findsNWidgets(8));
    });

    guarded('2c severity only for injured, and no name field', (t) async {
      await _pumpForm(t, ClaimType.injuries, 3);
      await t.tap(find.widgetWithText(CheckboxListTile, 'Injured'));
      await t.tap(find.widgetWithText(CheckboxListTile, 'Fatal'));
      await t.pumpAndSettle();
      await t.enterText(_fields().at(0), '2'); // Passenger injured
      await t.enterText(_fields().at(3), '1'); // Crew fatal
      await t.pumpAndSettle();

      expect(_label('Severity', required: true), findsNWidgets(2));
      expect(find.text('Injured person 1 · Passenger'), findsOneWidget);
      expect(find.text('Injured person 2 · Passenger'), findsOneWidget);
      expect(_textHas('Person '), findsNothing);
      expect(_textHas('· Crew'), findsNothing); // no form for the fatal person

      expect(_labelContains('name'), findsNothing);
      expect(_textHas('Name'), findsNothing);
    });

    guarded('2d nationalities must add up to the total to advance', (t) async {
      await _pumpForm(t, ClaimType.injuries, 3);
      await t.tap(find.widgetWithText(CheckboxListTile, 'Injured'));
      await t.pumpAndSettle();
      await t.enterText(_fields().at(0), '2'); // 2 injured passengers
      await t.pumpAndSettle();
      // Dropdowns: 0 = nationality row, 1-2 = severity of each injured person.
      await _pick(t, _dropdowns().at(1), 'Minor');
      await _pick(t, _dropdowns().at(2), 'Serious');

      await _continue(t);
      expect(find.text('Choose a nationality for every row.'), findsOneWidget);

      await _pick(t, _dropdowns().at(0), 'Afghanistan'); // quantity 1 of 2
      expect(find.text('1 of 2 people assigned'), findsOneWidget);
      await _continue(t);
      expect(
        find.text('The nationalities must add up to the number of people entered.'),
        findsOneWidget,
      );
      expect(_label('Describe the injuries'), findsNothing);

      await t.tap(find.byTooltip('Increase').first); // 2 of 2
      await t.pumpAndSettle();
      expect(find.text('2 of 2 people assigned'), findsOneWidget);
      await _continue(t);
      expect(_label('Describe the injuries', required: true), findsOneWidget);
    });

    guarded('2e unchecking clears counts and nationalities', (t) async {
      await _pumpForm(t, ClaimType.injuries, 3);
      await t.tap(find.widgetWithText(CheckboxListTile, 'Injured'));
      await t.pumpAndSettle();
      await t.enterText(_fields().at(0), '2');
      await t.pumpAndSettle();
      await _pick(t, _dropdowns().at(0), 'Afghanistan');
      await t.tap(find.byTooltip('Increase').first); // quantity 2
      await t.pumpAndSettle();
      expect(find.text('Injured person 1 · Passenger'), findsOneWidget);

      await t.tap(find.widgetWithText(CheckboxListTile, 'Injured')); // off
      await t.pumpAndSettle();
      expect(find.text('Injured · nationalities'), findsNothing);
      expect(_textHas('Injured person'), findsNothing);
      expect(_fields(), findsNothing);

      await t.tap(find.widgetWithText(CheckboxListTile, 'Injured')); // on again
      await t.pumpAndSettle();
      expect(find.text('Afghanistan'), findsNothing);
      expect(_textHas('Injured person'), findsNothing);
      expect(find.text('1 of 0 people assigned'), findsOneWidget);
      for (final e in t.widgetList<EditableText>(find.byType(EditableText))) {
        expect(e.controller.text, isEmpty);
      }
    });
  });

  // ---------------------------------------------------------------- Case 3
  guarded('3 Injuries step 5: registration and aircraft type are mandatory',
      (t) async {
    await _pumpForm(t, ClaimType.injuries, 5);
    expect(_label('Registration', required: true), findsOneWidget);
    expect(_label('Aircraft type', required: true), findsOneWidget);

    await _continue(t);
    expect(find.text('Complete the required fields: Registration, Aircraft type, Were the authorities notified?'), findsOneWidget);

    await t.enterText(_fields().at(0), 'N723AV'); // registration only
    await _continue(t);
    expect(find.text('Complete the required fields: Aircraft type, Were the authorities notified?'), findsOneWidget);

    await t.tap(find.text('Yes')); // authorities, type still missing
    await t.pumpAndSettle();
    await t.enterText(_fields().at(0), ''); // type only, no registration
    await t.enterText(_fields().at(1), 'Airbus A320');
    await _continue(t);
    expect(find.text('Complete the required field: Registration.'), findsOneWidget);

    await t.enterText(_fields().at(0), 'N723AV');
    await _continue(t);
    expect(find.text('Attachments'), findsOneWidget); // step 6
  });

  // ---------------------------------------------------------------- Case 4
  group('4. Major Loss', () {
    guarded('4a step 3 has no Category nor Aircraft status', (t) async {
      await _pumpForm(t, ClaimType.majorLoss, 3);
      expect(_label('Category'), findsNothing);
      expect(_label('Aircraft status'), findsNothing);
      expect(find.text('Aircraft and category'), findsNothing);
      expect(find.text('Damaged - not airworthy'), findsNothing);
      expect(_dropdowns(), findsNWidgets(1)); // flight phase

      await _continue(t);
      expect(find.text('Complete the required fields: Registration, Aircraft type.'), findsOneWidget);
      await t.enterText(_fields().at(0), 'N723AV');
      await t.enterText(_fields().at(1), 'Boeing 737');
      await _continue(t);
      expect(_label('Describe the damage', required: true), findsOneWidget);
    });

    guarded('4b new description text in the type card and in step 1', (t) async {
      const text =
          'Serious aircraft damage and/or multiple deaths or serious injuries (accident)';
      await _pumpScreen(t, const ClaimTypeScreen());
      expect(_textHas(text), findsOneWidget);
      expect(_textHas('death and/or serious injury incident'), findsNothing);

      await _pumpForm(t, ClaimType.majorLoss, 1);
      expect(_textHas(text), findsOneWidget);
      expect(_textHas('Serious damage, death and/or serious injury?'), findsNothing);
    });
  });

  // ---------------------------------------------------------------- Case 5
  guarded('5 Incident step 3: does not advance without aircraft type', (t) async {
    await _pumpForm(t, ClaimType.incident, 3);
    expect(_label('Aircraft type', required: true), findsOneWidget);
    // Dropdowns: 0 = category, 1 = flight phase. Aircraft type is free text.
    await _pick(t, _dropdowns().at(0), 'Weather');
    await t.enterText(_fields().at(0), 'N723AV');
    await _continue(t);
    expect(find.text('Complete the required field: Aircraft type.'), findsOneWidget);
    expect(find.text('What happened'), findsNothing);

    await t.enterText(_fields().at(1), 'Boeing 737');
    await _continue(t);
    expect(find.text('What happened'), findsOneWidget); // step 4
  });

  // KAN-22 BUG-01: Name (step 3) and the damage text (step 4) must not mix.
  group('KAN-22 BUG-01 liability steps keep their own values', () {
    guarded('Name and damage stay separate going forward and back', (t) async {
      await _pumpForm(t, ClaimType.liability, 3);
      await t.enterText(_fields().first, 'Carlos Mendoza');
      await _continue(t);

      // Step 4: the damage box must start empty (not a copy of Name).
      expect(_label('What damage did they suffer?'), findsOneWidget);
      expect(find.text('Carlos Mendoza'), findsNothing);

      await t.enterText(_fields().first, 'Scratch on the left wing');
      await t.tap(find.text('Back'));
      await t.pumpAndSettle();

      // Step 3: Name keeps its own value, not the damage text.
      expect(find.text('Carlos Mendoza'), findsOneWidget);
      expect(find.text('Scratch on the left wing'), findsNothing);
    });
  });

  // ---------------------------------------------------------------- Case 6
  group('6. Liability step 5', () {
    guarded('6a third-party text, add and remove aircraft', (t) async {
      await _pumpForm(t, ClaimType.liability, 5);
      expect(
        find.text('Optional. Fill in if a third-party aircraft was involved.'),
        findsOneWidget,
      );
      expect(find.text('Aircraft 2'), findsNothing);

      await t.tap(find.text('Add another aircraft'));
      await t.pumpAndSettle();
      await t.tap(find.text('Add another aircraft'));
      await t.pumpAndSettle();
      expect(find.text('Aircraft 2'), findsOneWidget);
      expect(find.text('Aircraft 3'), findsOneWidget);

      await t.tap(find.byTooltip('Remove aircraft').first);
      await t.pumpAndSettle();
      expect(find.text('Aircraft 2'), findsOneWidget);
      expect(find.text('Aircraft 3'), findsNothing);

      await t.tap(find.byTooltip('Remove aircraft').first);
      await t.pumpAndSettle();
      expect(find.text('Aircraft 2'), findsNothing);
    });

    guarded('6b a half-filled aircraft blocks advancing', (t) async {
      await _pumpForm(t, ClaimType.liability, 5);
      await t.tap(find.text('Add another aircraft'));
      await t.pumpAndSettle();
      await t.tap(find.text('Yes')); // authorities
      await t.pumpAndSettle();
      // Text fields: 0 registration, 1 aircraft type, 2 flight number,
      // 3 extra registration, 4 extra aircraft type.
      await t.enterText(_fields().at(3), 'N724AV');
      await _continue(t);
      expect(
        find.text('Complete or remove the additional aircraft.'),
        findsOneWidget,
      );
      expect(find.text('Attachments'), findsNothing);

      await t.enterText(_fields().at(4), 'Airbus A320'); // completes it
      await _continue(t);
      expect(find.text('Attachments'), findsOneWidget); // step 6
    });
  });

  // ---------------------------------------------------------------- Case 7
  test('7 payload: new fields go out, policyNumber and injuredName do not',
      () async {
    final draft = ClaimDraft()
      ..type = ClaimType.injuries
      ..fullName = 'Carlos Mendoza'
      ..airline = 'American Airlines (AA)'
      ..email = 'carlos.mendoza@example.com'
      ..phone = '+1 305 555 0100'
      ..date = DateTime(2026, 12, 7)
      ..time = '14:30'
      ..location = 'Miami International Airport (MIA)'
      ..insurerClaimNumber = 'INS-12345'
      ..registration = 'N723AV'
      ..aircraftType = 'Boeing 737'
      ..authoritiesNotified = true
      ..description = 'Turbulence injuries'
      ..medicalAttention = false
      ..hasInjured = true
      ..hasFatal = true;
    draft.injuredCounts['Passenger'] = 2;
    draft.fatalCounts['Crew'] = 1;
    draft.injuredNationalities.addAll([
      NationalityCount(nationality: 'Afghanistan'),
      NationalityCount(nationality: 'Albania'),
    ]);
    draft.fatalNationalities.add(NationalityCount(nationality: 'Albania'));
    draft.syncAffected(_roles);
    draft.affected[0].severity = 'Minor';
    draft.affected[1].severity = 'Serious';
    draft.extraAircraft.addAll([
      ExtraAircraft()
        ..registration = 'N724AV'
        ..aircraftType = 'Airbus A320',
      ExtraAircraft()..registration = 'N725AV', // half-filled: must be dropped
    ]);

    final posts = <http.Request>[];
    final result = await http.runWithClient(
      () => ClaimsService.instance.submit(draft),
      () => _client(posts: posts),
    );

    expect(result.success, isTrue, reason: '${result.error}');
    expect(posts, hasLength(1));
    expect(posts.single.url.path, endsWith('/claims'));
    final body = jsonDecode(posts.single.body) as Map<String, dynamic>;

    expect(body['insurerClaimNumber'], 'INS-12345');
    expect(body.containsKey('policyNumber'), isFalse);
    expect(body.containsKey('injuredName'), isFalse);
    expect(body['nationalities'], [
      {'status': 'injured', 'nationality': 'Afghanistan', 'quantity': 1},
      {'status': 'injured', 'nationality': 'Albania', 'quantity': 1},
      {'status': 'fatal', 'nationality': 'Albania', 'quantity': 1},
    ]);
    expect(body['additionalAircraft'], [
      {'registration': 'N724AV', 'aircraftType': 'Airbus A320'},
    ]);
    final people = (body['affectedPeople'] as List).cast<Map>();
    expect(people.map((p) => '${p['role']}:${p['severity']}').toList(),
        ['Passenger:Minor', 'Passenger:Serious', 'Crew:Fatal']);
    expect(people.every((p) => !p.containsKey('nationality')), isTrue);
  });

  // ---------------------------------------------------------------- Case 8
  group('8. List and detail', () {
    final claims = [_claimWithAircraft, _claimBare];

    guarded('8a list shows Claim reference, AC registry and Date of loss',
        (t) async {
      await _pumpScreen(t, const ClaimsListScreen());
      expect(find.text('Claim reference AA-2026-0001'), findsOneWidget);
      expect(
        find.text('AC registry N723AV · Date of loss Dec 7, 2026'),
        findsOneWidget,
      );
      // No registration and no loss date: labels still render.
      expect(find.text('Claim reference AA-2026-0002'), findsOneWidget);
      expect(_textHas('AC registry — · Date of loss'), findsOneWidget);
    }, claims: claims);

    guarded('8b detail with registration and loss date', (t) async {
      await _pumpScreen(t, const ClaimDetailScreen(claimId: 'c1'));
      expect(find.text('Claim reference AA-2026-0001'), findsOneWidget);
      expect(_textHas('AC registry'), findsOneWidget);
      expect(_textHas('N723AV'), findsOneWidget);
      expect(_textHas('Date of loss'), findsOneWidget);
      expect(_textHas('07 Dec 2026'), findsOneWidget);
    }, claims: claims);

    guarded('8c detail without registration nor loss date', (t) async {
      await _pumpScreen(t, const ClaimDetailScreen(claimId: 'c2'));
      expect(find.text('Claim reference AA-2026-0002'), findsOneWidget);
      expect(_textHas('AC registry'), findsOneWidget);
      expect(_textHas('Date of loss'), findsOneWidget);
      expect(find.text('—'), findsWidgets);
    }, claims: claims);
  });

  // ---------------------------------------------------------------- Case 9
  group('9. No overflow at 320x568 (Inter loaded)', () {
    const small = Size(320, 568);

    for (final type in ClaimType.values) {
      for (var step = 1; step <= 6; step++) {
        guarded('9 form ${type.name} step $step', (t) async {
          final overflows = await _overflowsDuring(() async {
            await _pumpForm(t, type, step);
            if (step < 6) await _continue(t); // shows errors/banner too
          });
          expect(overflows, isEmpty, reason: overflows.join('\n'));
        }, size: small);
      }
    }

    guarded('9 injuries step 3 expanded (both kinds, counts, extra rows)',
        (t) async {
      final overflows = await _overflowsDuring(() async {
        await _pumpForm(t, ClaimType.injuries, 3);
        await t.tap(find.widgetWithText(CheckboxListTile, 'Injured'));
        await t.tap(find.widgetWithText(CheckboxListTile, 'Fatal'));
        await t.pumpAndSettle();
        await t.enterText(_fields().at(0), '2');
        await t.enterText(_fields().at(3), '1');
        await t.pumpAndSettle();
        await _tapVisible(t, find.text('Add nationality').first);
        await _tapVisible(t, find.text('Add nationality').last);
        expect(find.text('Remove nationality'), findsNothing); // tooltips only
        expect(find.byTooltip('Remove nationality'), findsNWidgets(4));
        await _continue(t);
      });
      expect(overflows, isEmpty, reason: overflows.join('\n'));
    }, size: small);

    guarded('9 liability step 5 expanded (two extra aircraft)', (t) async {
      final overflows = await _overflowsDuring(() async {
        await _pumpForm(t, ClaimType.liability, 5);
        await _tapVisible(t, find.text('Add another aircraft'));
        await _tapVisible(t, find.text('Add another aircraft'));
        expect(find.text('Aircraft 3'), findsOneWidget);
        await _continue(t);
      });
      expect(overflows, isEmpty, reason: overflows.join('\n'));
    }, size: small);

    guarded('9 type picker', (t) async {
      final overflows = await _overflowsDuring(
          () => _pumpScreen(t, const ClaimTypeScreen()));
      expect(overflows, isEmpty, reason: overflows.join('\n'));
    }, size: small);

    guarded('9 list', (t) async {
      final overflows = await _overflowsDuring(
          () => _pumpScreen(t, const ClaimsListScreen()));
      expect(overflows, isEmpty, reason: overflows.join('\n'));
    }, size: small, claims: [_claimWithAircraft, _claimBare]);

    for (final id in ['c1', 'c2']) {
      guarded('9 detail $id', (t) async {
        final overflows = await _overflowsDuring(
            () => _pumpScreen(t, ClaimDetailScreen(claimId: id)));
        expect(overflows, isEmpty, reason: overflows.join('\n'));
      }, size: small, claims: [_claimWithAircraft, _claimBare]);
    }
  });
}
