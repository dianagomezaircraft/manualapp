import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arts_claims_app/models/claim.dart';
import 'package:arts_claims_app/screens/claims/claim_detail_screen.dart';
import 'package:arts_claims_app/screens/claims/claim_messages_screen.dart';
import 'package:arts_claims_app/services/claims_service.dart';
import 'package:arts_claims_app/services/messages_repository.dart';
import 'package:arts_claims_app/widgets/claims/claim_conversation_gate.dart';

Claim claim({int unread = 0}) => Claim(
      id: 'claim-42',
      number: 'ARTS-000042',
      type: ClaimType.incident,
      status: ClaimStatus.open,
      reportedAt: DateTime(2026, 11, 1),
      unreadCount: unread,
    );

FakeMessagesRepository repo() => FakeMessagesRepository(
    currentUserId: 'u1', scenario: 'empty', delay: Duration.zero);

class CountingRepo extends FakeMessagesRepository {
  CountingRepo()
      : super(currentUserId: 'u1', scenario: 'empty', delay: Duration.zero);
  int fetches = 0;

  @override
  Future<ClaimsResult<MessagePage>> fetch(String claimId, {String? cursor}) {
    fetches++;
    return super.fetch(claimId, cursor: cursor);
  }
}

Widget detail({
  required bool Function() enabled,
  int Function()? unread,
}) =>
    MaterialApp(
      home: ClaimDetailScreen(
        claimId: 'claim-42',
        loadClaim: (_) async => ClaimsResult(
            success: true, data: claim(unread: unread?.call() ?? 0)),
        moduleEnabled: () async => enabled(),
        messages: repo(),
      ),
    );

/// Opens the conversation route directly, as a link would.
Future<void> openRoute(WidgetTester tester, ModuleCheck enabled) async {
  await tester.pumpWidget(const MaterialApp(home: Text('previous screen')));
  tester.state<NavigatorState>(find.byType(Navigator)).push(
        claimConversationRoute(
          claimId: 'claim-42',
          claimNumber: 'ARTS-000042',
          moduleEnabled: enabled,
          repository: repo(),
        ),
      );
}

void resume(WidgetTester tester) {
  for (final state in [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({
        'notification_permission_answered': true,
      }));

  final button = find.text('Conversation');

  testWidgets('module on shows the button', (tester) async {
    await tester.pumpWidget(detail(enabled: () => true));
    await tester.pumpAndSettle();
    expect(button, findsOneWidget);
  });

  testWidgets('module off hides the button', (tester) async {
    await tester.pumpWidget(detail(enabled: () => false));
    await tester.pumpAndSettle();
    expect(find.text('Claim detail'), findsOneWidget);
    expect(button, findsNothing);
  });

  testWidgets('indicator only with unread messages', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(detail(enabled: () => true));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('New messages')), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(detail(enabled: () => true, unread: () => 3));
    await tester.pumpAndSettle();
    expect(find.text('3'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('New messages')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Conversation')), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('tap opens that claim, coming back reloads the indicator',
      (tester) async {
    var unread = 2;
    await tester
        .pumpWidget(detail(enabled: () => true, unread: () => unread));
    await tester.pumpAndSettle();
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    final screen = tester
        .widget<ClaimMessagesScreen>(find.byType(ClaimMessagesScreen));
    expect(screen.claimId, 'claim-42');
    expect(screen.claimNumber, 'ARTS-000042');

    unread = 0;
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(find.text('2'), findsNothing);
  });

  testWidgets('module switched off while on the detail: tap does not open',
      (tester) async {
    var on = true;
    await tester.pumpWidget(detail(enabled: () => on));
    await tester.pumpAndSettle();
    on = false;
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.byType(ClaimMessagesScreen), findsNothing);
    expect(find.byType(ClaimDetailScreen), findsOneWidget);
    expect(button, findsNothing);
  });

  testWidgets('resuming the detail reads the module again', (tester) async {
    var on = false;
    await tester.pumpWidget(detail(enabled: () => on));
    await tester.pumpAndSettle();
    on = true;
    resume(tester);
    await tester.pumpAndSettle();
    expect(button, findsOneWidget);
  });

  testWidgets('guard: direct route with module off goes back', (tester) async {
    await openRoute(tester, () async => false);
    await tester.pumpAndSettle();
    expect(find.byType(ClaimMessagesScreen), findsNothing);
    expect(find.text('previous screen'), findsOneWidget);
  });

  testWidgets('guard: nothing of the conversation while checking',
      (tester) async {
    final answer = Completer<bool>();
    await openRoute(tester, () => answer.future);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(ClaimMessagesScreen), findsNothing);
    answer.complete(true);
    await tester.pumpAndSettle();
    expect(find.byType(ClaimMessagesScreen), findsOneWidget);
  });

  testWidgets('guard: closes if switched off and the app comes back',
      (tester) async {
    var on = true;
    await openRoute(tester, () async => on);
    await tester.pumpAndSettle();
    expect(find.byType(ClaimMessagesScreen), findsOneWidget);
    on = false;
    resume(tester);
    await tester.pumpAndSettle();
    expect(find.byType(ClaimMessagesScreen), findsNothing);
    expect(find.text('previous screen'), findsOneWidget);
  });

  // Through the real GET /claims/{id}, with a fake server.
  for (final count in [0, 1, 7]) {
    testWidgets('unreadMessages $count, then 0 after pulling to refresh',
        (tester) async {
      SharedPreferences.setMockInitialValues({
        'accessToken': 't',
        'notification_permission_answered': true,
      });
      var unread = count;
      await http.runWithClient(() async {
        await tester.pumpWidget(MaterialApp(
          home: ClaimDetailScreen(
              claimId: 'claim-7', moduleEnabled: () async => true),
        ));
        await tester.pumpAndSettle();
        expect(button, findsOneWidget);
        final badge = find.bySemanticsLabel(RegExp('New messages'));
        final semantics = tester.ensureSemantics();
        await tester.pump();
        expect(badge, count == 0 ? findsNothing : findsOneWidget);
        if (count > 0) expect(find.text('$count'), findsOneWidget);

        unread = 0;
        await tester.fling(
            find.text('Claim detail'), const Offset(0, 400), 1000);
        await tester.pumpAndSettle();
        expect(badge, findsNothing);
        if (count > 0) expect(find.text('$count'), findsNothing);
        semantics.dispose();
      },
          () => MockClient((request) async => http.Response(
              request.url.path.endsWith('/claims/claim-7')
                  ? '{"data":{"id":"claim-7","number":"ARTS-000007",'
                      '"unreadMessages":$unread}}'
                  : '{}',
              200)));
    });
  }

  testWidgets('a covered conversation is not fetched when the app comes back',
      (tester) async {
    final messages = CountingRepo();
    await tester.pumpWidget(MaterialApp(
      home: ClaimMessagesScreen(
          claimId: 'claim-42',
          claimNumber: 'ARTS-000042',
          repository: messages),
    ));
    await tester.pumpAndSettle();
    resume(tester);
    await tester.pumpAndSettle();
    expect(messages.fetches, 2); // On screen: refreshes.

    tester.state<NavigatorState>(find.byType(Navigator)).push(
        MaterialPageRoute(builder: (_) => const Scaffold(body: Text('other'))));
    await tester.pumpAndSettle();
    resume(tester);
    await tester.pumpAndSettle();
    expect(messages.fetches, 2); // Covered: it would mark unseen replies read.
  });

  test('module state: last server answer, off if there was none', () async {
    SharedPreferences.setMockInitialValues({'accessToken': 't'});
    Future<bool> ask(int status, [String body = '']) => http.runWithClient(
          ClaimsService.instance.conversationEnabled,
          () => MockClient((_) async => http.Response(body, status)),
        );

    expect(await ask(500), isFalse);
    expect(await ask(200, '{"data":{"enabled":true}}'), isTrue);
    expect(await ask(500), isTrue);
    expect(await ask(200, '{"data":{"enabled":false}}'), isFalse);
    expect(await ask(500), isFalse);
  });
}
