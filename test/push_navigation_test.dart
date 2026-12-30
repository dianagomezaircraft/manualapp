import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arts_claims_app/models/claim.dart';
import 'package:arts_claims_app/screens/claims/claim_messages_screen.dart';
import 'package:arts_claims_app/screens/home_hub_screen.dart';
import 'package:arts_claims_app/services/claims_service.dart';
import 'package:arts_claims_app/services/messages_repository.dart';
import 'package:arts_claims_app/services/push_navigation.dart';

const notice = 'We could not open that claim';

/// PROPOSED contract of the data FCM delivers.
const data = <String, dynamic>{
  'type': 'claim_reply',
  'claimNumber': 'IN-2026-0147',
  'claimId': 'abc',
};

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
    claimsList: (_) => const Scaffold(body: Text('claims list')),
  );
}

Future<NavigatorState> pumpApp(WidgetTester tester) async {
  await tester.pumpWidget(const MaterialApp(home: Text('previous screen')));
  return tester.state<NavigatorState>(find.byType(Navigator));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({
        'notification_permission_answered': true,
      }));

  group('parseReplyNotification', () {
    test('a reply gives the claim number and id', () {
      final reply = parseReplyNotification(data)!;
      expect(reply.claimNumber, 'IN-2026-0147');
      expect(reply.claimId, 'abc');
      expect(reply.lookup, 'abc');
    });

    test('without a usable id the claim is looked up by number', () {
      for (final id in [null, '', 42, '../auth/me']) {
        final reply = parseReplyNotification({...data, 'claimId': id})!;
        expect(reply.claimId, isNull, reason: '$id');
        expect(reply.lookup, 'IN-2026-0147');
      }
    });

    test('another type, no number or odd data give null', () {
      for (final odd in <Map<String, dynamic>?>[
        null,
        {},
        {'claimId': 'abc'},
        {...data, 'type': 'other'},
        {...data, 'type': 7},
        {...data, 'claimNumber': null},
        {...data, 'claimNumber': '   '},
        {...data, 'claimNumber': 42},
        {...data, 'claimNumber': ['IN-2026-0147']},
        {...data, 'claimNumber': 'Hello Carlos, your claim was rejected'},
        {...data, 'claimNumber': 'a' * 65},
      ]) {
        expect(parseReplyNotification(odd), isNull, reason: '$odd');
      }
    });

    test('the notice text never copies other fields of the payload', () {
      final message = 'Carlos Mendoza, here is your settlement. ' * 20;
      final text = replyNoticeText(parseReplyNotification(
          {...data, 'body': message, 'message': message, 'title': message})!);
      expect(text.title, 'Claim IN-2026-0147');
      expect(text.body, 'You have a reply');
    });
  });

  testWidgets('a claim that cannot be opened goes to the claims list',
      (tester) async {
    for (final error in ['Forbidden', 'Claim not found']) {
      final fake = Fake()
        ..result = ClaimsResult(success: false, error: error);
      final navigator = await pumpApp(tester);

      fake.navigator.open(data, navigator: navigator);
      await tester.pumpAndSettle();

      expect(find.text('claims list'), findsOneWidget, reason: error);
      expect(find.text(notice), findsOneWidget);
      expect(find.byType(ClaimMessagesScreen), findsNothing);
      expect(find.textContaining('IN-2026'), findsNothing);
      // Back from the list is home, not an empty stack.
      navigator.pop();
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('with the module off it goes home, not to the list',
      (tester) async {
    final fake = Fake()..module = false;
    final navigator = await pumpApp(tester);

    fake.navigator.open(data, navigator: navigator);
    await tester.pumpAndSettle();

    expect(find.text('home'), findsOneWidget);
    expect(find.text(notice), findsOneWidget);
    expect(find.text('claims list'), findsNothing);
  });

  testWidgets('a tap with a session opens the conversation', (tester) async {
    final fake = Fake();
    final navigator = await pumpApp(tester);

    fake.navigator.open(data, navigator: navigator);
    await tester.pumpAndSettle();

    expect(find.byType(ClaimMessagesScreen), findsOneWidget);
    expect(find.text('IN-2026-001'), findsOneWidget);
  });

  testWidgets('a repeated tap does not open the conversation twice',
      (tester) async {
    final fake = Fake();
    final navigator = await pumpApp(tester);

    fake.navigator.open(data, navigator: navigator);
    fake.navigator.open(data, navigator: navigator);
    await tester.pumpAndSettle();
    fake.navigator.open(data, navigator: navigator);
    await tester.pumpAndSettle();

    expect(fake.loads, 1);
    navigator.pop();
    await tester.pumpAndSettle();
    expect(find.text('previous screen'), findsOneWidget);
  });

  testWidgets('it can be opened again after leaving', (tester) async {
    final fake = Fake();
    final navigator = await pumpApp(tester);

    fake.navigator.open(data, navigator: navigator);
    await tester.pumpAndSettle();
    navigator.pop();
    await tester.pumpAndSettle();
    fake.navigator.open(data, navigator: navigator);
    await tester.pumpAndSettle();

    expect(find.byType(ClaimMessagesScreen), findsOneWidget);
  });

  testWidgets('without a session it waits until after login, once',
      (tester) async {
    final fake = Fake()..session = false;
    final navigator = await pumpApp(tester);

    fake.navigator.open(data, navigator: navigator);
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
    fake.navigator.open(data);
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

    fake.navigator.open(data, navigator: navigator);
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

    fake.navigator.open(data, navigator: navigator);
    await tester.pumpAndSettle();
    fake.navigator.openPending(navigator);
    await tester.pumpAndSettle();

    expect(find.text('claims list'), findsOneWidget);
    expect(find.text(notice), findsOneWidget);
  });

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
    fake.navigator.open(data);

    await tester.pumpWidget(const MaterialApp(home: HomeHubScreen()));
    await tester.pumpAndSettle();

    expect(find.byType(ClaimMessagesScreen), findsOneWidget);
  });
}
