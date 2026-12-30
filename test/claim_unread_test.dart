import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arts_claims_app/models/claim.dart';
import 'package:arts_claims_app/models/claim_message.dart';
import 'package:arts_claims_app/screens/claims/claim_messages_screen.dart';
import 'package:arts_claims_app/screens/claims/claims_list_screen.dart';
import 'package:arts_claims_app/services/claim_reads.dart';
import 'package:arts_claims_app/services/claims_service.dart';
import 'package:arts_claims_app/services/message_outbox.dart';
import 'package:arts_claims_app/services/messages_repository.dart';

ClaimMessage msg(int n, {bool agent = true, bool read = false}) => ClaimMessage(
      id: 'm$n',
      authorId: agent ? 'agent' : 'u1',
      authorName: agent ? 'ARTS' : 'Carlos Mendoza',
      text: 'message $n',
      sentAt: DateTime(2026, 1, 1, 10, n),
      fromAgent: agent,
      readAt: read ? DateTime(2026, 1, 2) : null,
    );

class StubRepo implements MessagesRepository {
  StubRepo(this.messages, {this.answer});

  List<ClaimMessage> messages;

  /// Replaces the result of fetch, to keep it waiting or make it fail.
  Future<ClaimsResult<MessagePage>>? answer;
  int fetches = 0;

  @override
  bool get canSend => false;

  @override
  Future<ClaimsResult<MessagePage>> fetch(String claimId, {String? cursor}) {
    fetches++;
    return answer ??
        Future.value(
            ClaimsResult(success: true, data: MessagePage(messages)));
  }

  @override
  Future<ClaimsResult<ClaimMessage>> send(String claimId, ClaimMessage m) =>
      throw UnimplementedError();
}

const failed = ClaimsResult<MessagePage>(success: false, error: 'offline');

/// Lets the test-font overflow of the filter chips pass; see
/// claims_list_report_button_test.dart.
void ignoreOverflow() {
  final previous = FlutterError.onError;
  FlutterError.onError = (details) {
    if (details.exceptionAsString().contains('A RenderFlex overflowed')) return;
    previous?.call(details);
  };
  addTearDown(() => FlutterError.onError = previous);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({
      'accessToken': 't',
      'userId': 'u1',
      'userRole': 'VIEWER',
      'user': jsonEncode({'airlineId': 'test-airline'}),
      'notification_permission_answered': true,
    });
    ClaimReads.instance.clear();
    MessageOutbox.instance.clear();
  });

  group('countUnread', () {
    test('3 agent replies (2 unread) + 1 own message -> 2', () {
      expect(
          countUnread(
              [msg(1, read: true), msg(2), msg(3), msg(4, agent: false)]),
          2);
    });

    test('empty, all read and only own messages -> 0', () {
      expect(countUnread([]), 0);
      expect(countUnread([msg(1, read: true), msg(2, read: true)]), 0);
      expect(countUnread([msg(1, agent: false), msg(2, agent: false)]), 0);
    });

    ClaimMessage parsed(Map<String, dynamic> extra) => ClaimMessage.fromJson({
          'id': 'a1',
          'body': 'hi',
          'createdAt': '2026-11-20T10:00:00Z',
          ...extra,
        }, currentUserId: 'u1');

    test('an unknown author does not count', () {
      expect(countUnread([parsed({'readAt': null})]), 0);
      expect(countUnread([parsed({'direction': 'system', 'readAt': null})]), 0);
    });

    test('parsed: inbound counts only if the message carries readAt', () {
      expect(countUnread([parsed({'direction': 'inbound', 'readAt': null})]), 1);
      expect(
          countUnread([
            parsed({'direction': 'inbound', 'readAt': '2026-11-21T10:00:00Z'})
          ]),
          0);
      expect(countUnread([parsed({'direction': 'inbound'})]), 0);
      expect(
          countUnread([parsed({'direction': 'outbound', 'readAt': null})]), 0);
    });
  });

  test('formatUnreadBadge', () {
    expect(formatUnreadBadge(0), isNull);
    expect(formatUnreadBadge(-1), isNull);
    expect(formatUnreadBadge(1), '1');
    expect(formatUnreadBadge(99), '99');
    expect(formatUnreadBadge(100), '99+');
    expect(formatUnreadBadge(120), '99+');
  });

  test('Claim.unreadCount comes from unreadMessages and defaults to 0', () {
    int unread(Map<String, dynamic> extra) =>
        Claim.fromJson({'id': 'c1', ...extra}).unreadCount;
    expect(unread({}), 0);
    expect(unread({'unreadMessages': 3}), 3);
    expect(unread({'unreadMessages': -1}), 0);
    expect(unread({'unreadMessages': '3'}), 0);
  });

  group('API messages, which also marks them as read', () {
    Future<ClaimsResult<MessagePage>> fetch(MockClientHandler handler) =>
        http.runWithClient(
          () => ApiMessagesRepository(currentUserId: 'u1').fetch('c1'),
          () => MockClient(handler),
        );

    test('403 and 404 keep their status', () async {
      for (final status in [403, 404]) {
        final result = await fetch((_) async => http.Response('{}', status));
        expect(result.success, isFalse);
        expect(result.statusCode, status);
      }
    });

    test('network failure -> failed result, nothing thrown', () async {
      final result =
          await fetch((_) async => throw http.ClientException('offline'));
      expect(result.success, isFalse);
      expect(result.statusCode, isNull);
    });
  });

  group('My claims', () {
    late int serverUnread;

    http.Client api() => MockClient((request) async {
          final claim = {
            'id': 'c1',
            'number': 'IN-2026-0147',
            'type': 'incident',
            'unreadMessages': serverUnread,
          };
          if (request.url.path.endsWith('/claims')) {
            return http.Response(jsonEncode({'data': [claim]}), 200);
          }
          return http.Response(jsonEncode({'data': claim}), 200);
        });

    Future<void> withApi(WidgetTester t, Future<void> Function() body) async {
      ignoreOverflow();
      await http.runWithClient(body, api);
    }

    Future<void> showList(WidgetTester t) async {
      await t.pumpWidget(const MaterialApp(home: ClaimsListScreen()));
      await t.pumpAndSettle();
    }

    testWidgets('badge with 2, none with 0, 99+ with 120', (t) async {
      final semantics = t.ensureSemantics();
      await withApi(t, () async {
        for (final (count, label) in [(2, '2'), (0, null), (120, '99+')]) {
          serverUnread = count;
          await t.pumpWidget(const SizedBox());
          await showList(t);
          expect(find.byType(Badge), label == null ? findsNothing : findsOneWidget);
          if (label != null) expect(find.text(label), findsOneWidget);
        }
        serverUnread = 2;
        await t.pumpWidget(const SizedBox());
        await showList(t);
        expect(find.bySemanticsLabel(RegExp('2 unread replies')),
            findsOneWidget);
      });
      semantics.dispose();
    });

    testWidgets('pull to refresh updates the number', (t) async {
      await withApi(t, () async {
        serverUnread = 1;
        await showList(t);
        serverUnread = 4;
        await t.fling(
            find.text('CLAIM TRACKING'), const Offset(0, 400), 1000);
        await t.pumpAndSettle();
        expect(find.text('4'), findsOneWidget);
      });
    });

    /// List -> conversation and back, as the user does it through the detail.
    Future<void> readConversation(WidgetTester t, StubRepo repo) async {
      final navigator = t.state<NavigatorState>(find.byType(Navigator));
      navigator.push(MaterialPageRoute(
        builder: (_) => ClaimMessagesScreen(
            claimId: 'c1', claimNumber: 'IN-2026-0147', repository: repo),
      ));
      await t.pumpAndSettle();
      navigator.pop();
      await t.pumpAndSettle();
    }

    testWidgets('after opening the conversation the list shows 0, even while '
        'the server has not answered', (t) async {
      await withApi(t, () async {
        serverUnread = 2;
        await showList(t);
        final pending = Completer<ClaimsResult<MessagePage>>();
        final repo = StubRepo([], answer: pending.future);
        final navigator = t.state<NavigatorState>(find.byType(Navigator));
        navigator.push(MaterialPageRoute(
          builder: (_) => ClaimMessagesScreen(
              claimId: 'c1', claimNumber: 'IN-2026-0147', repository: repo),
        ));
        // No pumpAndSettle: the loading spinner never stops.
        await t.pump();
        await t.pump(const Duration(seconds: 1));
        navigator.pop();
        await t.pumpAndSettle();
        expect(repo.fetches, 1);
        expect(find.byType(Badge), findsNothing);
        pending.complete(failed);
      });
    });

    testWidgets('a failed load leaves the list with the server number',
        (t) async {
      await withApi(t, () async {
        serverUnread = 2;
        await showList(t);
        await readConversation(
            t, StubRepo([], answer: Future.value(failed)));
        expect(find.text('2'), findsOneWidget);
        expect(find.text('Claim reference IN-2026-0147'), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    });

    testWidgets('a failed reload does not bring back a number already read',
        (t) async {
      await withApi(t, () async {
        serverUnread = 2;
        await showList(t);
        await readConversation(t, StubRepo([msg(1)]));
        await readConversation(
            t, StubRepo([], answer: Future.value(failed)));
        expect(find.byType(Badge), findsNothing);
      });
    });

    testWidgets('a reply that arrives after marking shows on the next refresh',
        (t) async {
      await withApi(t, () async {
        serverUnread = 2;
        await showList(t);
        await readConversation(t, StubRepo([msg(1)]));
        serverUnread = 1;
        await t.fling(
            find.text('CLAIM TRACKING'), const Offset(0, 400), 1000);
        await t.pumpAndSettle();
        expect(find.text('1'), findsOneWidget);
      });
    });
  });

  group('conversation', () {
    testWidgets('403 or 404: leaves to My claims without a message',
        (t) async {
      ignoreOverflow();
      await http.runWithClient(() async {
        for (final status in [403, 404]) {
          await t.pumpWidget(const SizedBox());
          await t.pumpWidget(const MaterialApp(home: Text('home')));
          t.state<NavigatorState>(find.byType(Navigator)).push(
              MaterialPageRoute(
                  builder: (_) => ClaimMessagesScreen(
                      claimId: 'c1',
                      claimNumber: 'IN-2026-0147',
                      repository: StubRepo([],
                          answer: Future.value(ClaimsResult(
                              success: false, statusCode: status))))));
          await t.pumpAndSettle();
          expect(find.byType(ClaimMessagesScreen), findsNothing);
          expect(find.byType(ClaimsListScreen), findsOneWidget);
          expect(find.byType(SnackBar), findsNothing);
        }
      }, () => MockClient((_) async => http.Response('{"data":[]}', 200)));
    });
  });
}
