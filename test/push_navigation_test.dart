import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arts_claims_app/models/claim.dart';
import 'package:arts_claims_app/screens/claims/claim_messages_screen.dart';
import 'package:arts_claims_app/screens/home_hub_screen.dart';
import 'package:arts_claims_app/services/claims_service.dart';
import 'package:arts_claims_app/services/messages_repository.dart';
import 'package:arts_claims_app/services/push_navigation.dart';

const notice = "We couldn't open that conversation";

final claim = Claim(
  id: 'abc',
  number: 'IN-2026-001',
  type: ClaimType.incident,
  status: ClaimStatus.open,
  reportedAt: DateTime(2026, 11, 1),
);

/// What the fakes answer; tests change it on the fly.
class Fake {
  bool session = true;
  bool module = true;
  ClaimsResult<Claim> result = ClaimsResult(success: true, data: claim);
  int loads = 0;

  late final PushNavigator navigator = PushNavigator(
    loadClaim: (_) async {
      loads++;
      return result;
    },
    moduleEnabled: () async => module,
    hasSession: () async => session,
    repository: FakeMessagesRepository(
        currentUserId: 'u1', scenario: 'empty', delay: Duration.zero),
    home: (_) => const Scaffold(body: Text('home')),
    login: (_) => const Scaffold(body: Text('login')),
  );
}

Future<NavigatorState> pumpApp(WidgetTester tester) async {
  await tester.pumpWidget(const MaterialApp(home: Text('previous screen')));
  return tester.state<NavigatorState>(find.byType(Navigator));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('destinationForPush', () {
    test('a claim gives its conversation', () {
      expect(destinationForPush({'claimId': 'abc'}), 'abc');
      expect(destinationForPush({'claimId': ' abc ', 'x': 1}), 'abc');
    });

    test('no claim, empty or malformed data give home (null)', () {
      for (final data in <Map<String, dynamic>?>[
        null,
        {},
        {'claim': 'abc'},
        {'claimId': null},
        {'claimId': ''},
        {'claimId': '   '},
        {'claimId': 42},
        {'claimId': '../auth/me'},
        {'claimId': 'abc?airlineId=1'},
        {'claimId': 'a' * 65},
      ]) {
        expect(destinationForPush(data), isNull, reason: '$data');
      }
    });
  });

  testWidgets('a tap with a session opens the conversation', (tester) async {
    final fake = Fake();
    final navigator = await pumpApp(tester);

    fake.navigator.open({'claimId': 'abc'}, navigator: navigator);
    await tester.pumpAndSettle();

    expect(find.byType(ClaimMessagesScreen), findsOneWidget);
    expect(find.text('IN-2026-001'), findsOneWidget);
  });

  testWidgets('a repeated tap does not open the conversation twice',
      (tester) async {
    final fake = Fake();
    final navigator = await pumpApp(tester);

    fake.navigator.open({'claimId': 'abc'}, navigator: navigator);
    fake.navigator.open({'claimId': 'abc'}, navigator: navigator);
    await tester.pumpAndSettle();
    fake.navigator.open({'claimId': 'abc'}, navigator: navigator);
    await tester.pumpAndSettle();

    expect(fake.loads, 1);
    navigator.pop();
    await tester.pumpAndSettle();
    expect(find.text('previous screen'), findsOneWidget);
  });

  testWidgets('it can be opened again after leaving', (tester) async {
    final fake = Fake();
    final navigator = await pumpApp(tester);

    fake.navigator.open({'claimId': 'abc'}, navigator: navigator);
    await tester.pumpAndSettle();
    navigator.pop();
    await tester.pumpAndSettle();
    fake.navigator.open({'claimId': 'abc'}, navigator: navigator);
    await tester.pumpAndSettle();

    expect(find.byType(ClaimMessagesScreen), findsOneWidget);
  });

  testWidgets('without a session it waits until after login, once',
      (tester) async {
    final fake = Fake()..session = false;
    final navigator = await pumpApp(tester);

    fake.navigator.open({'claimId': 'abc'}, navigator: navigator);
    await tester.pumpAndSettle();
    expect(fake.loads, 0);
    expect(find.byType(ClaimMessagesScreen), findsNothing);

    fake.session = true; // logged in; Home asks for what is pending
    fake.navigator.openPending(navigator);
    await tester.pumpAndSettle();
    expect(find.byType(ClaimMessagesScreen), findsOneWidget);

    navigator.pop();
    await tester.pumpAndSettle();
    fake.navigator.openPending(navigator);
    await tester.pumpAndSettle();
    expect(find.byType(ClaimMessagesScreen), findsNothing);
  });

  testWidgets('a tap that started the app waits for Home', (tester) async {
    final fake = Fake();
    fake.navigator.open({'claimId': 'abc'});
    final navigator = await pumpApp(tester);
    expect(fake.loads, 0);

    fake.navigator.openPending(navigator);
    await tester.pumpAndSettle();

    expect(find.byType(ClaimMessagesScreen), findsOneWidget);
  });

  testWidgets('an expired session goes to login and keeps the destination',
      (tester) async {
    final fake = Fake()
      ..result = const ClaimsResult(success: false, needsLogin: true);
    final navigator = await pumpApp(tester);

    fake.navigator.open({'claimId': 'abc'}, navigator: navigator);
    await tester.pumpAndSettle();
    expect(find.text('login'), findsOneWidget);

    fake.result = ClaimsResult(success: true, data: claim);
    fake.navigator.openPending(navigator);
    await tester.pumpAndSettle();
    expect(find.byType(ClaimMessagesScreen), findsOneWidget);
  });

  testWidgets('a session that stays rejected does not loop on login',
      (tester) async {
    final fake = Fake()
      ..result = const ClaimsResult(success: false, needsLogin: true);
    final navigator = await pumpApp(tester);

    fake.navigator.open({'claimId': 'abc'}, navigator: navigator);
    await tester.pumpAndSettle();
    fake.navigator.openPending(navigator);
    await tester.pumpAndSettle();

    expect(find.text('home'), findsOneWidget);
    expect(find.text(notice), findsOneWidget);
  });

  for (final (name, setUpFake) in <(String, void Function(Fake))>[
    (
      "someone else's claim",
      (f) => f.result = const ClaimsResult(success: false, error: 'Forbidden')
    ),
    ('module off', (f) => f.module = false),
  ]) {
    testWidgets('$name: home and a notice without claim data', (tester) async {
      final fake = Fake();
      setUpFake(fake);
      final navigator = await pumpApp(tester);

      fake.navigator.open({'claimId': 'abc'}, navigator: navigator);
      await tester.pumpAndSettle();

      expect(find.text('home'), findsOneWidget);
      expect(find.text(notice), findsOneWidget);
      expect(find.byType(ClaimMessagesScreen), findsNothing);
      expect(find.textContaining('IN-2026'), findsNothing);
      expect(find.textContaining('abc'), findsNothing);
    });
  }

  testWidgets('a notice without a claim goes home without a message',
      (tester) async {
    final fake = Fake();
    final navigator = await pumpApp(tester);

    fake.navigator.open({}, navigator: navigator);
    await tester.pumpAndSettle();

    expect(find.text('home'), findsOneWidget);
    expect(find.text(notice), findsNothing);
  });

  testWidgets('the real Home opens what is pending', (tester) async {
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final fake = Fake();
    final previous = PushNavigator.instance;
    PushNavigator.instance = fake.navigator;
    addTearDown(() => PushNavigator.instance = previous);
    fake.navigator.open({'claimId': 'abc'});

    await tester.pumpWidget(const MaterialApp(home: HomeHubScreen()));
    await tester.pumpAndSettle();

    expect(find.byType(ClaimMessagesScreen), findsOneWidget);
  });
}
